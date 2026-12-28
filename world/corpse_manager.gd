extends Node2D

const Trace = preload("res://world/corpse_trace.gd")
const EnemyScene = preload("res://actors/enemy/enemy.tscn")
const FallenHeroes = preload("res://world/fallen_heroes.gd")
const OldNames = preload("res://world/old_names.gd")
const ATTACK_GAIN = 2
# Remembered (out of sight) corpses: like the remembered map they are drawn
# unshaded with a dim tint, else the scene darkness on top of the tint hides them.
const REMEMBERED_TINT = Color(0.36, 0.36, 0.42)
var _memory_material: CanvasItemMaterial
var main
var corpses: Array = []
# Bodies that fell down a pit, by the floor they wait on: they survive
# clear_all and are laid out there by FallenItems.deliver.
var fallen: Dictionary = {}
var rng = RandomNumberGenerator.new()

func setup(owner_main):
	main = owner_main
	z_index = 3 # Above vegetation, below items and actors; never blocks navigation.
	rng.randomize()

func add_corpse(enemy_id: String, enemy_name: String, death_position: Vector2):
	if main._is_on_world_map: return null
	var cell = main.tile_map.local_to_map(death_position + Vector2(16, 16))
	if not main._is_grid_in_bounds(cell): return null
	var corpse = Trace.new()
	corpse.enemy_id = enemy_id
	corpse.enemy_name = enemy_name
	corpse.death_grid = cell
	corpse.death_position = death_position
	corpse.position = Vector2(cell) * MapDefinitions.TILE_SIZE
	corpse.add_to_group("corpses")
	add_child(corpse)
	corpses.append(corpse)
	refresh_visibility()
	return corpse

func remove_corpse(corpse):
	if not corpses.has(corpse): return
	corpses.erase(corpse)
	if is_instance_valid(corpse):
		corpse.hide()
		corpse.queue_free()

func clear_all():
	for corpse in corpses.duplicate(): remove_corpse(corpse)

# A body over a pit goes down to the floor below. Where there is none it ends
# up beside the hole. Returns true when it did not stay where it was.
func settle(corpse) -> bool:
	if not is_instance_valid(corpse) or not corpses.has(corpse) or not FallenItems.is_pit(main, corpse.death_grid): return false
	var from: Vector2i = corpse.death_grid
	var below = FallenItems.floor_below(main) if corpse.hero == "" else "" # a hero stays on the floor they fell on
	if below == "":
		move_aside(corpse)
		return true
	if not fallen.has(below): fallen[below] = []
	fallen[below].append(_entry(corpse))
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui and main._visible_tiles[from.x][from.y]:
		log_ui.add_log("%s の死体は穴の底へ落ちていった。" % corpse.enemy_name, Color(0.8, 0.8, 0.7))
	remove_corpse(corpse)
	return true

# To the nearest solid ground, when it cannot stay where it is.
func move_aside(corpse):
	var spot = main.terrain_features._nearest_safe_ground(corpse.death_grid) if main.terrain_features else corpse.death_grid
	if spot == corpse.death_grid:
		remove_corpse(corpse)
		return
	corpse.death_grid = spot
	corpse.death_position = Vector2(spot) * MapDefinitions.TILE_SIZE
	corpse.position = corpse.death_position
	if corpse.hero != "": main.campaign.heroes.places[corpse.hero].cell = spot
	refresh_visibility()

func take_fallen(floor_key: String) -> Array:
	var waiting: Array = fallen.get(floor_key, [])
	fallen.erase(floor_key)
	return waiting

# A body that came down from above, not yet seen on this floor.
func lay_fallen(entry: Dictionary, cell: Vector2i):
	var corpse = add_corpse(str(entry.get("enemy_id", "")), str(entry.get("enemy_name", "残骸")), Vector2(cell) * MapDefinitions.TILE_SIZE)
	if corpse: _apply_history(corpse, entry)
	return corpse

# What only this creature's body yields, or "" for one with nothing of its own.
func part_of(corpse) -> String:
	if not is_instance_valid(corpse) or corpse.person or corpse.hero != "": return ""
	return str(EnemyDatabase.get_enemy_def(corpse.enemy_id).get("butcher_part", ""))

# What a sharp eye may find besides the meat.
func special_item(corpse) -> BaseItem:
	var part = part_of(corpse)
	return ItemDatabase.get_item_by_id(part if part != "" else "prime_meat")

func get_butchery_stats(player, corpse = null) -> Dictionary:
	var insight = player.get_total_intelligence() * 0.02
	if corpse and corpse.hero != "": return {"turns": FallenHeroes.BURIAL_TURNS, "success": 1.0, "special": 0.0}
	return {
		# Round up so the weakest (力1) takes the full 30 turns the help promises.
		"turns": clampi(ceili(31 - player.get_total_strength() * 1.5), 1, 30),
		"success": clampf(0.45 + player.get_total_dexterity() * 0.05, 0.05, 0.95),
		"special": clampf(insight, 0.0, 0.5) if part_of(corpse) == "" else clampf(0.15 + insight, 0.0, 0.6),
	}

func find_butcher_target():
	if main._is_on_world_map: return null
	var origin = main.tile_map.local_to_map(main.player.position)
	var target = null
	var best_distance = INF
	for corpse in corpses:
		var offset = corpse.death_grid - origin
		if absi(offset.x) > 1 or absi(offset.y) > 1: continue
		if not main._visible_tiles[corpse.death_grid.x][corpse.death_grid.y]: continue
		if not main._has_line_of_sight(origin, corpse.death_grid): continue
		var distance = offset.length_squared()
		if distance < best_distance:
			target = corpse
			best_distance = distance
	return target

# A person is buried, never butchered; burying hides the evidence.
func action_name(corpse) -> String:
	if is_instance_valid(corpse) and corpse.hero != "": return "弔い"
	return "埋葬" if is_instance_valid(corpse) and corpse.person else "解体"

func describe(corpse) -> String:
	return main.campaign.heroes.describe(corpse) if corpse.hero != "" else "%s の死体 / 残骸" % corpse.enemy_name

func finish_butchering(target, stats: Dictionary) -> bool:
	if not is_instance_valid(target) or not corpses.has(target): return false
	var log_ui = main.get_node_or_null("/root/LogUI")
	if target.hero != "":
		main.campaign.heroes.bury(target)
		remove_corpse(target)
		return true
	if target.person:
		if log_ui: log_ui.add_log("%s を埋葬した。" % target.enemy_name, Color(0.7, 0.7, 0.75))
		remove_corpse(target)
		return true
	if rng.randf() >= stats.success:
		if log_ui: log_ui.add_log("%s の解体に失敗し、死体を損なった。" % target.enemy_name, Color.GRAY)
		remove_corpse(target)
		return false
	var meat = ItemDatabase.get_item_by_id("butchered_meat")
	if meat == null: return false
	main.spawn_world_item(meat, Vector2(target.death_grid) * MapDefinitions.TILE_SIZE)
	if log_ui: log_ui.add_log("%s の死体を解体し、肉を取り出した。" % target.enemy_name, Color(0.8, 0.65, 0.45))
	if rng.randf() < stats.special:
		var special = special_item(target)
		if special:
			main.spawn_world_item(special, Vector2(target.death_grid) * MapDefinitions.TILE_SIZE)
			if log_ui: log_ui.add_log("%s を傷つけずに切り出した！" % special.name if part_of(target) != "" else "希少な部位を見極め、上質な肉も取り出した！", Color.GOLD)
	remove_corpse(target)
	return true

func refresh_visibility():
	for corpse in corpses:
		var pos = corpse.death_grid
		var seen = not main._is_on_world_map and main._is_grid_in_bounds(pos) and main._visible_tiles[pos.x][pos.y]
		corpse.discovered = corpse.discovered or seen
		corpse.visible = not main._is_on_world_map and corpse.discovered
		corpse.modulate = Color.WHITE if seen else REMEMBERED_TINT
		corpse.material = null if seen else _get_memory_material()

func _get_memory_material() -> CanvasItemMaterial:
	if _memory_material == null:
		_memory_material = CanvasItemMaterial.new()
		_memory_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return _memory_material

func serialize() -> Array:
	var result = []
	for corpse in corpses:
		if corpse.hero == "": result.append(_entry(corpse)) # heroes are kept by FallenHeroes
	return result

func _entry(corpse) -> Dictionary:
	return {"enemy_id": corpse.enemy_id, "enemy_name": corpse.enemy_name,
		"x": corpse.death_grid.x, "y": corpse.death_grid.y,
		"death_x": corpse.death_position.x, "death_y": corpse.death_position.y,
		"discovered": corpse.discovered,
		"person": corpse.person, "murder_turn": corpse.murder_turn, "reported": corpse.reported}

func _apply_history(corpse, entry: Dictionary):
	corpse.person = bool(entry.get("person", false))
	corpse.murder_turn = int(entry.get("murder_turn", 0))
	corpse.reported = bool(entry.get("reported", false))

func restore(entries: Array, fallen_entries: Dictionary = {}):
	clear_all()
	fallen = fallen_entries.duplicate(true)
	for floor_key in fallen:
		for entry in fallen[floor_key]: entry["enemy_name"] = OldNames.renewed(str(entry.get("enemy_name", "残骸")))
	for entry in entries:
		if str(entry.get("enemy_id", "")) == "furnace_guardian": continue # older saves: it is not dead
		var pos = Vector2(float(entry.get("death_x", int(entry.get("x", 0)) * 32)), float(entry.get("death_y", int(entry.get("y", 0)) * 32)))
		var corpse = add_corpse(str(entry.get("enemy_id", "")), OldNames.renewed(str(entry.get("enemy_name", "残骸"))), pos)
		if corpse:
			corpse.discovered = corpse.discovered or bool(entry.get("discovered", false))
			_apply_history(corpse, entry)
			settle(corpse) # older saves may hold bodies hovering over a pit
	refresh_visibility()

func find_target(actor) -> Dictionary:
	var origin = main.tile_map.local_to_map(actor.position)
	var best = {}
	var best_distance = INF
	for corpse in corpses:
		if not actor.is_gravekeeper and corpse.hero == "": continue # the others are after heroes only
		# A hero is left alone until sensed, and then found from anywhere.
		if corpse.hero != "":
			if not main.campaign.heroes.is_sensed(corpse): continue
		elif not main.turn_manager.can_actor_see(actor, corpse): continue
		var distance = Vector2(origin).distance_squared_to(Vector2(corpse.death_grid))
		if distance >= best_distance: continue
		var grid = main._astar_grid_fly if actor.is_flying else (main._astar_grid_swim if actor.can_swim else main._astar_grid)
		var path = grid.get_id_path(origin, corpse.death_grid) if corpse.hero == "" else _way_round_locks(grid, origin, corpse.death_grid)
		if path.is_empty(): continue
		best = {"corpse": corpse, "path": path}
		best_distance = distance
	return best

# Path grids count a locked door as passable, for the player who may have a key.
func _way_round_locks(grid, from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var closed: Array[Vector2i] = []
	var path: Array[Vector2i] = grid.get_id_path(from, to)
	while true:
		var locked = path.filter(func(cell): return main._map_data[cell.x][cell.y] == MapDefinitions.CellType.DOOR_LOCKED)
		if locked.is_empty(): break
		for cell in locked:
			grid.set_point_solid(cell, true)
			closed.append(cell)
		path = grid.get_id_path(from, to)
	for cell in closed: grid.set_point_solid(cell, false)
	return path

var drawn_on = null # on its way to a hero's remains: no closed door keeps it out

func act(actor) -> bool:
	if main._is_on_world_map: return false
	var target = find_target(actor)
	if target.is_empty(): return false # Normal aggressive AI handles this turn.
	var corpse = target.corpse
	if target.path.size() == 1:
		resolve_corpse(actor, corpse)
	else:
		var direction = Vector2(target.path[1] - target.path[0])
		drawn_on = actor if corpse.hero != "" else null
		await main._try_move_character(actor, direction)
		drawn_on = null
	return true

func resolve_corpse(actor, corpse):
	if not corpses.has(corpse): return
	if corpse.hero != "":
		main.campaign.heroes.raise(actor, corpse)
		return
	var seen = corpse.visible and main._visible_tiles[corpse.death_grid.x][corpse.death_grid.y]
	var revived = null
	if rng.randf() < 0.5: revived = resurrect(corpse)
	if revived == null: actor.attack_power += ATTACK_GAIN
	if seen:
		var log_ui = main.get_node_or_null("/root/LogUI")
		if log_ui:
			var text = "%s は %s を蘇生した！" % [actor.enemy_name, corpse.enemy_name] if revived else "%s は %s の残骸を取り込み、攻撃力が%d上がった！" % [actor.enemy_name, corpse.enemy_name, ATTACK_GAIN]
			log_ui.add_log(text, Color(0.75, 0.55, 0.95))
	remove_corpse(corpse)

func resurrect(corpse):
	var definition = EnemyDatabase.get_enemy_def(corpse.enemy_id)
	if definition.is_empty(): return null
	# The keeper occupies the death tile: place the revived enemy beside it.
	var cell = room_by(corpse.death_grid, definition.get("swim", false), definition.get("fly", false))
	if cell.x < 0: return null
	var enemy = EnemyScene.instantiate()
	enemy.apply_definition(definition)
	preload("res://actors/enemy/foe_strength.gd").give(enemy, main)
	enemy.enemy_name = preload("res://world/furnace_heat.gd").plain_name(preload("res://actors/enemy/epithets.gd").plain_name(corpse.enemy_name))
	enemy.position = Vector2(cell) * MapDefinitions.TILE_SIZE
	enemy.add_to_group("enemies")
	enemy.add_to_group("entities")
	main.add_child(enemy)
	main.visibility_manager.update_single_entity_visibility(enemy)
	return enemy

# The tile itself or one next to it where someone can stand, or (-1, -1).
# `leaving` is about to give up its place.
func room_by(from: Vector2i, swims: bool, flies: bool, leaving = null) -> Vector2i:
	for offset in [Vector2i.ZERO, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		var cell = from + offset
		if not main._is_grid_in_bounds(cell) or not main.can_step_height(from, cell): continue
		if main._map_data[cell.x][cell.y] in [MapDefinitions.CellType.DOOR_CLOSED, MapDefinitions.CellType.DOOR_LOCKED]: continue
		if not main.map_controller.is_walkable(cell, swims, flies): continue
		var occupied = false
		for entity in get_tree().get_nodes_in_group("entities"):
			if not is_instance_valid(entity) or entity.is_queued_for_deletion() or not entity is Node2D or entity == leaving: continue
			if entity.has_method("take_damage") and main.tile_map.local_to_map(entity.position) == cell:
				occupied = true
				break
		if not occupied: return cell
	return Vector2i(-1, -1)
