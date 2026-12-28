class_name TerrainTactics
extends RefCounted

# Moves that use the ground as a weapon: shoving, being slammed into walls
# and creatures, sliding over ice, dropping into pits, lava and water, and
# striking enemies that have not noticed you yet. Every forced movement
# (shoves, knockback, charge, gale thrust) goes through push(), so the same
# ground behaves the same way whoever is moved and whoever moves them.

const C = MapDefinitions.CellType
const TILE = MapDefinitions.TILE_SIZE
const GridVisualMotion = preload("res://actors/grid_visual_motion.gd")

const SOLID = [C.WALL, C.WOOD_WALL, C.DOOR_CLOSED, C.DOOR_LOCKED, C.TREE, C.TREE_FRUIT, C.ROCK]
const SLAM_BASE = 3
const MAX_SLIDE = 12
const AMBUSH_MULTIPLIER = 1.5
const FORGET_TURNS = 8 # turns out of sight before an enemy stops hunting you
const DEEP_WATER_HIT_PENALTY = 0.25
const IMMOBILE_AI = 3

# ---------------------------------------------------------------- awareness

static func is_unaware(entity) -> bool:
	if not is_instance_valid(entity) or not ("noticed_player" in entity): return false
	if not entity.is_in_group("enemies") or entity.is_in_group("allies"): return false
	if "is_npc" in entity and entity.is_npc: return false
	return not entity.noticed_player

static func notice(entity, main = null):
	if not is_instance_valid(entity) or not ("noticed_player" in entity): return
	entity.noticed_player = true
	entity.unseen_turns = 0
	if main and is_instance_valid(main.player) and "last_known_player_pos" in entity:
		entity.last_known_player_pos = main.tile_map.local_to_map(main.player.position)

# Called at the start of a monster's turn.
static func update_awareness(enemy, sees_player: bool):
	if not ("noticed_player" in enemy): return
	if sees_player:
		if not enemy.noticed_player: enemy.noticed_player = true
		enemy.unseen_turns = 0
	elif enemy.noticed_player:
		enemy.unseen_turns += 1
		if enemy.unseen_turns >= FORGET_TURNS: enemy.noticed_player = false

# Guardians the campaign needs to see defeated: never lost to a pit or lava.
static func is_key_enemy(entity) -> bool:
	if not is_instance_valid(entity) or not ("enemy_id" in entity): return false
	var id = str(entity.enemy_id)
	return id.begins_with("seal_warden_") or id == "furnace_guardian"

static func ambush_damage(damage: int) -> int:
	return maxi(1, int(round(float(damage) * AMBUSH_MULTIPLIER)))

# ---------------------------------------------------------------- footing

static func footing_penalty(main, entity) -> float:
	if not is_instance_valid(entity) or main == null or not main.has_method("_is_grid_in_bounds"): return 0.0
	if "is_flying" in entity and entity.is_flying: return 0.0
	var pos = main.tile_map.local_to_map(entity.position)
	if not main._is_grid_in_bounds(pos): return 0.0
	if main._map_data[pos.x][pos.y] == C.WATER and not main._frozen_tiles.has(pos):
		if "can_swim" in entity and entity.can_swim: return 0.0
		return DEEP_WATER_HIT_PENALTY
	if main.terrain_features: return main.terrain_features.footing_penalty(entity)
	return 0.0

# ---------------------------------------------------------------- shoving

static func shove_resistance(main, target) -> String:
	if not is_instance_valid(target): return "押せる相手がいない。"
	var target_name = _name_of(main, target)
	if (target.has_method("has_status_effect") and target.has_status_effect("rooted")) or ("status_effects" in target and target.status_effects.has("rooted")):
		return "%s は根を張っていて動かない。" % target_name
	if is_key_enemy(target) or ("ai_type" in target and int(target.ai_type) == IMMOBILE_AI):
		return "%s はびくともしない。" % target_name
	if int(target.max_hp) > shove_limit(main):
		return "%s は重すぎて押せない（力が足りない）。" % target_name
	return ""

# Heaviest creature (by max HP) the player can shove.
static func shove_limit(main) -> int:
	return 40 + strength_of(main.player) * 6

static func strength_of(actor) -> int:
	if actor.has_method("get_total_strength"): return int(actor.get_total_strength())
	return int(actor.strength) if "strength" in actor else 1

static func shove_target(main, direction: Vector2i):
	var at = main.tile_map.local_to_map(main.player.position) + direction
	for entity in main.get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(entity) or entity.is_queued_for_deletion() or entity.hp <= 0: continue
		if entity.is_in_group("allies") or entity.disguised or not main._is_hostile(main.player, entity): continue
		if main.tile_map.local_to_map(entity.position) == at: return entity
	return null

static func adjacent_shove_targets(main) -> Array:
	var out = []
	for dir in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
		var target = shove_target(main, dir)
		if target: out.append({"target": target, "dir": dir})
	return out

# The player's shove. Returns true when it used the turn.
static func shove(main, direction: Vector2i) -> bool:
	var target = shove_target(main, direction)
	if target == null:
		_log(main, "その方向に押せる相手がいない。", Color(0.6, 0.6, 0.6))
		return false
	var resist = shove_resistance(main, target)
	if resist != "":
		_log(main, resist, Color(0.75, 0.7, 0.6))
		return false
	var player = main.player
	player.gaze = direction
	var bump = GridVisualMotion.bump(player, Vector2(direction), 12.0, 0.06, 0.06)
	_log(main, ("%s を突き飛ばした！" if Might.of(player) > 0 else "%s を押した！") % _name_of(main, target), Color(0.95, 0.85, 0.55))
	await bump.finished
	notice(target, main)
	await push(main, target, direction, Might.shove_distance(player), player, SLAM_BASE + strength_of(player))
	player.set_pending_action("shove")
	return true

# Where a push would end, without moving anything (for previews and tests).
static func plan_push(main, entity, direction: Vector2i, distance: int) -> Dictionary:
	var start: Vector2i = main.tile_map.local_to_map(entity.position)
	var pos = start
	var blocker = null
	var remaining = distance
	var slid = 0
	var flying = "is_flying" in entity and entity.is_flying
	var swims = "can_swim" in entity and entity.can_swim
	while remaining > 0:
		var next = pos + direction
		if not main._is_grid_in_bounds(next):
			blocker = "wall"
			break
		var cell = main._map_data[next.x][next.y]
		if cell in SOLID:
			blocker = "wall"
			break
		var other = creature_at(main, next, entity)
		if other:
			blocker = other
			break
		if is_key_enemy(entity) and not flying and cell in [C.PIT, C.LAVA]: break # digs in at the edge
		pos = next
		remaining -= 1
		if not flying:
			if cell in [C.PIT, C.LAVA]: break
			if cell == C.WATER and not main._frozen_tiles.has(next) and not swims: break
			# Ice keeps you going until you are off it.
			if remaining == 0 and cell == C.ICE and slid < MAX_SLIDE:
				remaining = 1
				slid += 1
	return {"start": start, "landing": pos, "blocker": blocker, "slid": slid}

# Moves entity up to distance tiles along direction and resolves what it
# runs into and where it lands. slam_damage is dealt to the pushed creature
# when something stops it early (and to the creature it hits).
static func push(main, entity, direction: Vector2i, distance: int, source, slam_damage: int) -> Dictionary:
	var epoch = main._floor_epoch
	var plan = plan_push(main, entity, direction, distance)
	var landing: Vector2i = plan.landing
	var moved = landing != plan.start
	if moved:
		var steps = maxi(1, absi(landing.x - plan.start.x) + absi(landing.y - plan.start.y))
		var tween = GridVisualMotion.slide(entity, Vector2(landing) * TILE, minf(0.45, 0.08 + 0.05 * steps))
		if plan.slid > 0 and main._visible_tiles[landing.x][landing.y]:
			_log(main, "%s は氷の上を滑っていった！" % _name_of(main, entity), Color(0.6, 0.9, 1.0))
		await tween.finished
		if epoch != main._floor_epoch or not is_instance_valid(entity): return plan
	var result = plan.duplicate()
	result["fell"] = false
	if plan.blocker != null and slam_damage > 0:
		_slam(main, entity, plan.blocker, slam_damage, source)
	if moved and is_instance_valid(entity) and entity.hp > 0:
		result.fell = land(main, entity, landing, direction)
	if is_instance_valid(entity) and entity == main.player and not result.fell:
		main._calculate_fov()
		main._draw_map()
	elif is_instance_valid(entity) and main.visibility_manager:
		main.visibility_manager.update_single_entity_visibility(entity)
	return result

# Armour takes half a slam's force off (attacks lose all of the defence).
static func slam_damage_against(target, raw: int) -> int:
	var defence = 0
	if "defense_power" in target: defence = int(target.defense_power)
	elif "defense" in target: defence = int(target.defense)
	return maxi(1, raw - defence / 2)

static func _slam(main, entity, blocker, damage: int, source):
	var hit_name = "壁" if typeof(blocker) == TYPE_STRING else _name_of(main, blocker)
	var dealt = slam_damage_against(entity, damage)
	_log(main, "%s は%sに激突した！ (%d)" % [_name_of(main, entity), hit_name, dealt], Color(1.0, 0.6, 0.3))
	if entity.has_method("take_damage"):
		entity.take_damage(dealt, source if is_instance_valid(source) else null, ["blunt"])
	if typeof(blocker) != TYPE_STRING and is_instance_valid(blocker) and blocker.has_method("take_damage"):
		blocker.take_damage(slam_damage_against(blocker, damage), source if is_instance_valid(source) else null, ["blunt"])
	if main.has_method("shake_camera") and (entity == main.player or blocker is Object and blocker == main.player):
		main.shake_camera(3.0, 0.15)

# What the ground does to someone who was put down on it. Returns true when
# they dropped through the floor.
static func land(main, entity, pos: Vector2i, direction: Vector2i = Vector2i.ZERO) -> bool:
	if not is_instance_valid(entity) or not main._is_grid_in_bounds(pos): return false
	var flying = "is_flying" in entity and entity.is_flying
	var cell = main._map_data[pos.x][pos.y]
	if cell == C.PIT:
		return main._resolve_forced_landing(entity, pos)
	if flying:
		return false
	if cell == C.LAVA:
		var back = pos - direction
		if main._is_fire_immune(entity):
			_log(main, "%s は溶岩から平然と這い出した。" % _name_of(main, entity), Color(0.9, 0.6, 0.4))
		else:
			var is_player = entity == main.player
			var dmg = maxi(5, int(entity.max_hp * 0.25)) if is_player else maxi(8, int(entity.max_hp * 0.4))
			_log(main, "%s は溶岩に落ちた！ (%d)" % [_name_of(main, entity), dmg], Color.ORANGE_RED)
			entity.take_damage(dmg, null, ["fire"])
			if is_instance_valid(entity) and entity.has_method("apply_effect"):
				entity.apply_effect("burn", {"duration": 3, "damage": 1 if is_player else 2})
		if is_instance_valid(entity) and entity.hp > 0 and direction != Vector2i.ZERO and main._is_grid_in_bounds(back):
			GridVisualMotion.slide(entity, Vector2(back) * TILE, 0.12)
		return false
	if cell == C.WATER and not main._frozen_tiles.has(pos):
		if entity.has_method("remove_effect"): entity.remove_effect("burn")
		if entity != main.player and not ("can_swim" in entity and entity.can_swim) and "status_effects" in entity:
			# Two ticks: the first is spent before the turn it costs.
			entity.status_effects["floundering"] = {"duration": 2}
			if entity.has_method("_update_status_visuals"): entity._update_status_visuals()
			_log(main, "%s は水に落ちてもがいている！" % _name_of(main, entity), Color(0.5, 0.75, 1.0))
	if main._burning_grass.has(pos) and not main._is_fire_immune(entity) and entity.has_method("apply_effect") and not main.CrystalWard.keeps_off(main, entity, "炎"):
		entity.apply_effect("burn", {"duration": 3, "damage": 1})
	if main._traps.has(pos) and main.hazard_manager:
		main.hazard_manager.trigger_trap(pos, entity)
	if main.terrain_features:
		main.terrain_features.on_enter(entity, pos)
	if entity == main.player and main.player.has_method("update_terrain_info"):
		var landed = main._map_data[pos.x][pos.y]
		main.player.update_terrain_info(landed == C.GRASS, landed == C.WATER, landed == C.CRYSTAL_FLOOR)
	return false

static func creature_at(main, pos: Vector2i, except = null):
	for other in main.get_tree().get_nodes_in_group("entities"):
		if other == except or not is_instance_valid(other) or other.is_queued_for_deletion(): continue
		if not ("hp" in other) or other.hp <= 0 or other.is_in_group("items"): continue
		if main.tile_map.local_to_map(other.position) == pos: return other
	return null

static func _name_of(main, entity) -> String:
	if entity == main.player: return "あなた"
	return entity.enemy_name if "enemy_name" in entity else str(entity.name)

static func _log(main, text: String, color: Color):
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, color)
