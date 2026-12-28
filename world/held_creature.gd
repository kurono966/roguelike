extends RefCounted

# A living thing in the player's arms (地形すくい). It is packed away the way a
# save keeps it, so it goes along over stairs and into the record, and unpacked
# when it is thrown. It will not stay: HOLD_TURNS actions after it was picked up
# it breaks loose, strikes the player as hard as it can and stands beside them.

const TerrainTactics = preload("res://world/terrain_tactics.gd")
const GridVisualMotion = preload("res://actors/grid_visual_motion.gd")
const StrikeEffect = preload("res://world/strike_effect.gd")
const Mimic = preload("res://actors/enemy/mimic.gd")
const C = MapDefinitions.CellType
const TILE = MapDefinitions.TILE_SIZE

const HOLD_TURNS = 3 # of the player's own, after the one it took to pick it up
const NOWHERE = Vector2i(-1, -1)

# Why that one cannot be picked up; "" when it can.
static func why_not(main, who) -> String:
	if not (who.is_in_group("enemies") or who.is_in_group("npcs") or who.is_in_group("allies")): return "影はつかめない。"
	# The keepers and those who walk again belong to their floor.
	if TerrainTactics.is_key_enemy(who) or who.enemy_id == "fallen_hero": return "%s はびくともしない。" % TerrainTactics._name_of(main, who)
	return ""

static func take(main, who) -> Dictionary:
	if Mimic.is_hidden(who): Mimic.touch(who, main)
	if who.is_in_group("enemies"): TerrainTactics.notice(who, main)
	GridVisualMotion.reset(who)
	var burden = {"kind": "creature", "name": TerrainTactics._name_of(main, who), "turns": HOLD_TURNS + 1,
		"creature": main.get_node("/root/SaveManager")._serialize_enemy(who), "floor": main._floor_key(main.current_floor, main._current_branch)}
	for group in ["enemies", "npcs", "allies", "entities"]: if who.is_in_group(group): who.remove_from_group(group)
	who.hide()
	who.queue_free()
	return burden

# Back on the map, at that tile.
static func release(main, burden: Dictionary, cell: Vector2i):
	var data = burden.creature.duplicate(true)
	data["position_x"] = cell.x * TILE
	data["position_y"] = cell.y * TILE
	# Far from home there is no house to go back to.
	if burden.get("floor", "") != main._floor_key(main.current_floor, main._current_branch): data["home_rect"] = Rect2i()
	var who = main._deserialize_enemy(data)
	who._update_status_visuals()
	if main.visibility_manager: main.visibility_manager.update_single_entity_visibility(who)
	return who

# The nearest free tile to put it, no farther than `reach` from there: safe
# ground before any other, then towards the player. NOWHERE if there is none.
static func room(main, burden: Dictionary, around: Vector2i, reach: int) -> Vector2i:
	var here: Vector2i = main.tile_map.local_to_map(main.player.position)
	var nature = EnemyDatabase.get_enemy_def(str(burden.creature.get("enemy_id", "")))
	var flies = bool(nature.get("fly", false))
	var swims = flies or bool(nature.get("swim", false))
	var best = NOWHERE
	var least = INF
	for x in range(-reach, reach + 1):
		for y in range(-reach, reach + 1):
			var cell = around + Vector2i(x, y)
			if cell == around or cell == here or not main._is_grid_in_bounds(cell): continue
			var ground = main._map_data[cell.x][cell.y]
			if ground in TerrainTactics.SOLID or not (main._is_walkable(cell, swims) or flies and ground in [C.PIT, C.LAVA]): continue
			if TerrainTactics.creature_at(main, cell) != null or not main._has_line_of_sight(around, cell): continue
			var risky = main._traps.has(cell) or main._hazards.has(cell) or main._burning_grass.has(cell) or main._poison_gas_tiles.has(cell) or main.terrain_features.is_cracked(cell) or ground in [C.PIT, C.LAVA]
			var rank = maxi(absi(x), absi(y)) * 1000 + (500 if risky else 0) + cell.distance_squared_to(here) + (0.5 if x != 0 and y != 0 else 0.0)
			if rank < least:
				least = rank
				best = cell
	return best

# At the end of every turn, when everybody has moved.
static func tick(main):
	var player = main.player
	var burden: Dictionary = player.scooped
	if burden.get("kind", "") != "creature" or player.hp <= 0: return
	burden.turns = int(burden.turns) - 1
	if burden.turns <= 0: _break_loose(main, burden)
	elif burden.turns < HOLD_TURNS: # it has only just been picked up otherwise
		TerrainTactics._log(main, "%s が腕の中で暴れている。（あと%dターン）" % [burden.name, burden.turns], UiPalette.ACCENT)

static func _break_loose(main, burden: Dictionary):
	var player = main.player
	var here: Vector2i = main.tile_map.local_to_map(player.position)
	var spot = room(main, burden, here, 1)
	if spot == NOWHERE: spot = room(main, burden, here, 4) # walled in, or in a crowd
	if spot == NOWHERE:
		burden.turns = 1
		return
	player.scooped = {}
	main._cancel_active_auto_movement()
	var who = release(main, burden, here)
	GridVisualMotion.slide(who, Vector2(spot) * TILE, 0.16)
	if who.is_in_group("enemies"): TerrainTactics.notice(who, main)
	StrikeEffect.strike(main, [here], "stone")
	TerrainTactics._log(main, "%s が腕を振りほどいて飛び出した！" % TerrainTactics._name_of(main, who), UiPalette.BAD)
	var before = player.hp
	if who.attack_power > 0: player.take_damage(int(who.attack_power), who, ["normal"])
	# What it came to, after whatever takes some of it off.
	if player.hp < before: TerrainTactics._log(main, "あなたは %d のダメージを受けた！" % (before - player.hp), UiPalette.BAD)
	if player.has_method("_update_skill_ui"): player._update_skill_ui()
	main._calculate_fov()
	main._draw_map()
