class_name EnemyManager
extends Node

var main_node: Node2D
var tile_map: TileMap
var map_controller: MapController

const EnemyScene = preload("res://actors/enemy/enemy.tscn")
const EnemyDatabase = preload("res://actors/enemy/enemy_database.gd")
const Placement = preload("res://world/placement.gd")
const FurnaceHeat = preload("res://world/furnace_heat.gd")
const Epithets = preload("res://actors/enemy/epithets.gd")
const TrialMonsters = preload("res://actors/enemy/trial_monsters.gd")

# Enemy spawning
const MAX_ENEMIES_PER_ROOM = 2
const SPAWN_INTERVAL = 50
const MAX_ACTIVE_ENEMIES = 105
# What lives in the volcanic and the crystal dungeon is tougher, so there is
# less of it: clearing any dungeon should be about the same amount of trouble.
const CROWD = {4: 0.75, 5: 0.7}
const DRAWS = 6 # other kinds to try when a room has no place for the one drawn

# Enemy state
var current_floor: int = 0
var current_branch: int = 0
var _walkable: Dictionary = {} # ground within reach on this floor (Placement.on_foot)

const CellType = MapDefinitions.CellType
const MAP_WIDTH = MapDefinitions.MAP_WIDTH
const MAP_HEIGHT = MapDefinitions.MAP_HEIGHT
const TILE_SIZE = MapDefinitions.TILE_SIZE

func setup(main: Node2D):
	main_node = main
	tile_map = main.tile_map
	map_controller = main.map_controller

func spawn_enemies_for_floor(floor: int, branch: int, rooms: Array):
	current_floor = floor
	current_branch = branch
	if floor == 6:
		main_node._spawn_village_npcs()
		return
	
	if floor == 0:
		_spawn_country_folk()
		return
	
	_walkable = Placement.on_foot(main_node)
	for room in rooms:
		var enemies_in_room = randi() % (MAX_ENEMIES_PER_ROOM + 1)
		
		# More enemies in deeper floors
		var depth_bonus = floor / 3
		enemies_in_room += depth_bonus
		
		for i in range(enemies_in_room):
			if randf() < CROWD.get(branch, 1.0):
				_spawn_enemy_in_room(room)
	if branch == MapDefinitions.TOWER: _spawn_newcomers(rooms)

# Whatever is on trial on this floor of the tower is there to be met.
func _spawn_newcomers(rooms: Array):
	if rooms.is_empty(): return
	var here = main_node.get_tree().get_nodes_in_group("enemies").filter(func(e): return not e.is_queued_for_deletion()).map(func(e): return e.get("enemy_id"))
	for id in TrialMonsters.newcomers(current_floor):
		if id in here: continue
		for draw in DRAWS:
			if _spawn_enemy_in_room(rooms[randi_range(mini(1, rooms.size() - 1), rooms.size() - 1)], EnemyDatabase.get_enemy_def(id)): break

# True when somebody came of it. `kind`: that one, else whatever lives here.
func _spawn_enemy_in_room(room: Rect2i, kind := {}) -> bool:
	if current_floor == 6: return false
	var enemy_data = {}
	var spawn_pos = Vector2i.ZERO
	for draw in DRAWS:
		enemy_data = kind if not kind.is_empty() else _get_random_enemy_data()
		if enemy_data.is_empty():
			return false
		spawn_pos = _get_random_position_in_room(room, enemy_data)
		if spawn_pos != Vector2i.ZERO: break
	if spawn_pos == Vector2i.ZERO:
		return false
	
	var enemy = EnemyScene.instantiate()
	enemy.position = Vector2(spawn_pos) * TILE_SIZE
	
	enemy.apply_definition(enemy_data)
	var heat = FurnaceHeat.of(main_node)
	if heat: heat.warm(enemy)
	Epithets.maybe(enemy, main_node)
	
	enemy.add_to_group("enemies")
	enemy.add_to_group("entities")
	
	main_node.add_child(enemy)
	return true

func _get_random_enemy_data() -> Dictionary:
	var depth = FurnaceHeat.depth_of(main_node)
	var all_enemies = FurnaceHeat.kinds_at(main_node)
	if all_enemies.is_empty():
		return {}
	
	# Filter enemies by floor/branch requirements
	var available_enemies = []
	for enemy_data in all_enemies:
		var min_floor = enemy_data.get("min_floor", 1)
		var max_floor = enemy_data.get("max_floor", 99)
		var allowed_branches = enemy_data.get("branches", [])
		
		if depth < min_floor or depth > max_floor:
			continue
		
		if not allowed_branches.is_empty() and not allowed_branches.has(current_branch):
			continue
		
		available_enemies.append(enemy_data)
	
	if available_enemies.is_empty():
		return all_enemies.pick_random()
	
	var heat = FurnaceHeat.of(main_node)
	return heat.draw_kind(available_enemies) if heat else available_enemies.pick_random()

func _get_random_position_in_room(room: Rect2i, enemy_data: Dictionary = {}) -> Vector2i:
	if not main_node or not main_node.get_tree():
		return Vector2i.ZERO
	return Placement.enemy_cell(main_node, room, enemy_data, _walkable)

# Out in the country a few people are about, by the houses if there are any and
# else somewhere along the ways. They are never just there all of a sudden: not
# within sight of where the player enters.
const FOLK = 3

func _spawn_country_folk():
	var rooms: Array = main_node._rooms
	if rooms.is_empty(): return
	var seen_from: Vector2i = main_node.tile_map.local_to_map(main_node.player.position) if is_instance_valid(main_node.player) else Vector2i(-99, -99)
	var taken = Placement._taken(main_node)
	var out_of_sight = main_node.campaign.open_sky.unseen_from()
	for i in FOLK:
		var around: Rect2i = rooms[randi_range(1, rooms.size() - 1)].grow(2) if rooms.size() > 1 else rooms[0].grow(12)
		var cells = Placement._cells(main_node, around).filter(func(at): return main_node._map_data[at.x][at.y] in Placement.GROUND \
			and not taken.has(at) and Vector2(at).distance_to(Vector2(seen_from)) >= out_of_sight)
		if cells.is_empty(): continue
		var pos: Vector2i = cells.pick_random()
		taken[pos] = true
		var npc = EnemyScene.instantiate()
		npc.position = Vector2(pos) * TILE_SIZE
		npc.enemy_id = "villager"
		npc.enemy_name = "村人"
		npc.is_npc = true
		npc.hp = 10
		npc.max_hp = 10
		npc.attack_power = 0
		npc.defense = 0
		npc.trade_items = [
			{"id": "potion", "price": 15},
			{"id": "gummy", "price": 12}
		]
		
		npc.add_to_group("npcs")
		npc.add_to_group("entities")
		
		main_node.add_child(npc)
		print("Spawned NPC: ", npc.enemy_name, " at ", pos)

func try_spawn_periodic_enemy():
	if current_floor == 0 or current_floor == 6:
		return
	
	if not main_node or not main_node.get_tree():
		return
	var current_enemies = main_node.get_tree().get_nodes_in_group("enemies").size()
	if current_enemies >= MAX_ACTIVE_ENEMIES:
		return
	
	# Spawn near player but not in view
	var player_grid = tile_map.local_to_map(main_node.player.position)
	var spawn_positions = []
	
	for x in range(MAP_WIDTH):
		for y in range(MAP_HEIGHT):
			var pos = Vector2i(x, y)
			var dist = player_grid.distance_to(pos)
			
			if dist >= 10 and dist <= 20:
				if map_controller.is_walkable(pos, false):
					var cell = map_controller.map_data[pos.x][pos.y]
					if cell == CellType.FLOOR or cell == CellType.GRASS:
						spawn_positions.append(pos)
	
	if spawn_positions.is_empty():
		return
	
	var spawn_pos = spawn_positions.pick_random()
	var enemy_data = _get_random_enemy_data()
	
	if not enemy_data.is_empty():
		var enemy = EnemyScene.instantiate()
		enemy.position = Vector2(spawn_pos) * TILE_SIZE
		
		enemy.apply_definition(enemy_data)
		
		enemy.add_to_group("enemies")
		enemy.add_to_group("entities")
		
		main_node.add_child(enemy)
		print("Periodic Spawn: ", enemy.enemy_name, " at ", spawn_pos)

func get_visible_enemies() -> Array:
	var visible_enemies = []
	if not main_node or not main_node.get_tree():
		return visible_enemies
	var enemies = main_node.get_tree().get_nodes_in_group("enemies")
	
	for enemy in enemies:
		if main_node.visibility_manager and main_node.visibility_manager.is_entity_visible_to_player(enemy):
			visible_enemies.append(enemy)
	
	return visible_enemies

func get_hostile_entities(actor: Node2D) -> Array:
	var hostiles = []
	
	if "fear" in actor and actor.fear >= 50:
		hostiles.append(main_node.player)
		return hostiles
	
	if "is_hostile_to_player_only" in actor and actor.is_hostile_to_player_only:
		hostiles.append(main_node.player)
		return hostiles
	
	if not main_node or not main_node.get_tree():
		return hostiles
	if actor.is_in_group("enemies"):
		hostiles.append_array(main_node.get_tree().get_nodes_in_group("npcs"))
		hostiles.append(main_node.player)
	elif actor.is_in_group("npcs"):
		for enemy in main_node.get_tree().get_nodes_in_group("enemies"):
			if "is_hostile_to_player_only" in enemy and enemy.is_hostile_to_player_only:
				continue
			hostiles.append(enemy)
	
	return hostiles

func get_closest_hostile(actor: Node2D) -> Node2D:
	var hostiles = get_hostile_entities(actor)
	
	var closest = null
	var min_dist = INF
	
	for h in hostiles:
		if not is_instance_valid(h) or h.is_queued_for_deletion():
			continue
		if "hp" in h and h.hp <= 0:
			continue
		
		var d = actor.position.distance_to(h.position)
		if d < min_dist:
			min_dist = d
			closest = h
	
	return closest

func remove_all_enemies():
	if not main_node or not main_node.get_tree():
		return
	for enemy in main_node.get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy):
			enemy.queue_free()
	
	for npc in main_node.get_tree().get_nodes_in_group("npcs"):
		if is_instance_valid(npc):
			npc.queue_free()
	
	for ally in main_node.get_tree().get_nodes_in_group("allies"):
		if is_instance_valid(ally):
			ally.queue_free()

func get_enemy_at_grid(grid_pos: Vector2i) -> Node2D:
	if not main_node or not main_node.get_tree():
		return null
	for enemy in main_node.get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
			continue
		
		var enemy_grid = tile_map.local_to_map(enemy.position)
		if enemy_grid == grid_pos:
			return enemy
	
	return null

func get_npc_at_grid(grid_pos: Vector2i) -> Node2D:
	if not main_node or not main_node.get_tree():
		return null
	for npc in main_node.get_tree().get_nodes_in_group("npcs"):
		if not is_instance_valid(npc) or npc.is_queued_for_deletion():
			continue
		
		var npc_grid = tile_map.local_to_map(npc.position)
		if npc_grid == grid_pos:
			return npc
	
	return null
