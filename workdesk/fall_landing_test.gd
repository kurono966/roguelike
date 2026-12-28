extends SceneTree

# Whoever falls through a hole comes out right under it on the floor below, or
# on the nearest tile that will do; the stairs still lead to the stairs.

const C = MapDefinitions.CellType
const Placement = preload("res://world/placement.gd")
const TerrainTactics = preload("res://world/terrain_tactics.gd")
const HOLE := Vector2i(30, 30)

var fails := 0
var main
var player

func _initialize(): call_deferred("run")

func check(what: String, ok: bool, seen := ""):
	print("%s %s%s" % ["PASS" if ok else "FAIL", what, "" if ok or seen == "" else " -> " + seen])
	if not ok: fails += 1

func at() -> Vector2i: return main.tile_map.local_to_map(player.position)
func kind(cell: Vector2i) -> int: return main._map_data[cell.x][cell.y]
func off(cell: Vector2i) -> int: return maxi(absi(cell.x - HOLE.x), absi(cell.y - HOLE.y))

func clear():
	for group in ["enemies", "npcs", "items", "allies"]: for node in get_nodes_in_group(group): node.free()
	main.terrain_features.clear_all(); main._traps.clear(); main._hazards.clear(); main._burning_grass.clear(); main._poison_gas_tiles.clear()

# Floor 3 as one bare hall with the stairs in its corner, changed by `shape`,
# then back up to floor 2 and down through a hole at HOLE.
func fall_onto(shape: Callable, floor_number := 3):
	if main.current_floor != floor_number: main._change_floor(floor_number, 0)
	clear()
	for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT: main._map_data[x][y] = C.FLOOR if x in range(8, 42) and y in range(8, 42) else C.WALL
	main._map_data[10][10] = C.STAIRS_UP; main._map_data[12][10] = C.STAIRS
	main._setup_pathfinding()
	shape.call()
	main._change_floor(floor_number - 1, 0, true)
	clear()
	player.position = Vector2(HOLE) * 32
	main._fall_to_floor_below()

func ground(kind_there: int, reach := 0): return func():
	for x in range(-reach, reach + 1): for y in range(-reach, reach + 1): main._map_data[HOLE.x + x][HOLE.y + y] = kind_there

func foe(cell: Vector2i, id := "goblin"):
	var enemy = main.campaign._spawn(id, cell)
	enemy.hp = 500; enemy.max_hp = 500
	return enemy

func run():
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main); current_scene = main
	for i in 8: await process_frame
	main.set_process(false)
	player = main.player
	player.max_hp = 400; player.hp = 400; player._base_can_swim = false
	player.equipment_component.equipment_data.items.clear()
	main._is_on_world_map = false

	# --- floors nobody has seen, as they come
	var exact := 0
	var astray := []
	var bad := []
	var farthest := 0.0
	for round in 14:
		seed(100 + round)
		var branch = [0, 2, 3, 4, 5][round % 5]
		main._floor_caches.clear()
		main._change_floor(2, branch)
		var hole = Vector2i(randi_range(6, 43), randi_range(6, 43))
		player.position = Vector2(hole) * 32
		player.hp = 400
		main._fall_to_floor_below()
		if main.current_floor != 3 or main._current_branch != branch: bad.append("%d: not on the floor below" % round)
		var land = at()
		if land == hole: exact += 1
		farthest = maxf(farthest, Vector2(land - hole).length())
		var others = get_nodes_in_group("entities").filter(func(e): return e != player and not e.is_queued_for_deletion() and not e.is_in_group("items") and FallenItems.grid_of(e) == land)
		if not others.is_empty() or Placement._harmful(main, land): bad.append("%d: onto something" % round)
		var stairs = []
		for x in 50: for y in 50: if main._map_data[x][y] == C.STAIRS_UP: stairs.append(Vector2i(x, y))
		if stairs.is_empty() or not Placement.on_foot(main).has(stairs[0]): bad.append("%d: no way back to the stairs" % round)
		# Had anything nearer been good enough?
		player.position = Vector2(stairs[0]) * 32
		var reach = Placement.on_foot(main)
		player.position = Vector2(land) * 32
		if kind(hole) in FallenItems.GROUND and reach.has(hole) and land != hole and not Placement._harmful(main, hole) \
			and not get_nodes_in_group("entities").any(func(e): return e != player and FallenItems.grid_of(e) == hole): astray.append(round)
		if not main._visible_tiles[land.x][land.y] or main._last_player_grid_pos != land or main.camera.position != player.position: bad.append("%d: eyes elsewhere" % round)
	check("new floors: safe, unoccupied, with a way to the stairs", bad.is_empty(), str(bad))
	check("right under the hole wherever one can stand there", astray.is_empty() and exact > 0, "%s exact %d" % [astray, exact])
	print("  exact %d of 14, at most %.1f tiles off" % [exact, farthest])

	# --- a known floor
	main._floor_caches.clear()
	main._change_floor(3, 0)
	fall_onto(func(): pass)
	check("a known floor: the same tile", main.current_floor == 3 and at() == HOLE, str(at()))
	check("seen from there", main._visible_tiles[HOLE.x][HOLE.y] and not main._visible_tiles[10][10])
	for solid in [C.WALL, C.WATER, C.LAVA, C.PIT, C.TREE, C.ROCK, C.DOOR_CLOSED]:
		fall_onto(ground(solid))
		check("%s there: beside it" % C.find_key(solid), off(at()) == 1 and kind(at()) == C.FLOOR, str(at()))
	fall_onto(ground(C.WALL, 3))
	check("rock all round: the nearest floor", off(at()) == 4 and kind(at()) == C.FLOOR, str(at()))
	for soft in [C.GRASS, C.ICE, C.PLANK_FLOOR, C.CRYSTAL_FLOOR, C.VOLCANIC_ASH, C.DOOR_OPEN, C.STAIRS]:
		fall_onto(ground(soft))
		check("%s will do" % C.find_key(soft), at() == HOLE, str(at()))
	fall_onto(ground(C.GRASS))
	check("and one knows one is in the grass", player.is_in_grass)
	fall_onto(func(): foe(HOLE))
	check("not onto somebody", off(at()) == 1, str(at()))
	fall_onto(func(): main._traps[HOLE] = {"type": "poison_gas", "is_revealed": false})
	check("not into a trap", off(at()) == 1, str(at()))
	fall_onto(func(): main.terrain_features.add(HOLE, "cracked"))
	check("not onto a floor about to give", off(at()) == 1 and main.current_floor == 3, str(at()))
	fall_onto(func(): main._burning_grass[HOLE] = {"turns_remaining": 5})
	check("not into a fire", off(at()) == 1, str(at()))
	fall_onto(func(): main.spawn_world_item(ItemDatabase.get_item_by_id("potion"), Vector2(HOLE) * 32))
	check("a thing lying there is no hindrance", at() == HOLE, str(at()))

	# --- closed off
	var cell_block = func(gate: int): return func():
		for x in range(-3, 4): for y in range(-3, 4): if maxi(absi(x), absi(y)) == 3: main._map_data[HOLE.x + x][HOLE.y + y] = C.WALL
		if gate >= 0: main._map_data[HOLE.x + 3][HOLE.y] = gate
	fall_onto(cell_block.call(-1))
	check("never into a room without a way out", off(at()) == 4, str(at()))
	fall_onto(cell_block.call(C.DOOR_LOCKED))
	check("nor a locked one", off(at()) == 4, str(at()))
	fall_onto(cell_block.call(C.DOOR_CLOSED))
	check("one with a door is fine", at() == HOLE, str(at()))
	var island = func(): for x in range(-3, 4): for y in range(-3, 4): if maxi(absi(x), absi(y)) in [2, 3]: main._map_data[HOLE.x + x][HOLE.y + y] = C.WATER
	fall_onto(island)
	check("not onto an island for who cannot swim", off(at()) == 4, str(at()))
	player._base_can_swim = true
	fall_onto(island)
	check("but for who can", at() == HOLE, str(at()))
	fall_onto(ground(C.WATER, 2))
	check("who swims may land in the water", at() == HOLE and player.is_on_water, str(at()))
	player._base_can_swim = false

	# --- every way of falling
	main._change_floor(2, 0, true)
	var down = func():
		if main.current_floor != 2: main._change_floor(2, 0, true)
		clear()
		for x in range(-3, 4): for y in range(-3, 4): main._map_data[HOLE.x + x][HOLE.y + y] = C.FLOOR
		main._floor_caches[main._floor_key(3, 0)]["map_data"][HOLE.x][HOLE.y] = C.FLOOR
		for x in range(-2, 3): for y in range(-2, 3): main._floor_caches[main._floor_key(3, 0)]["map_data"][HOLE.x + x][HOLE.y + y] = C.FLOOR
		main._setup_pathfinding()
		main._current_game_state = 0; main._is_processing_action = false
		player.hp = 400
	down.call()
	main._map_data[HOLE.x][HOLE.y] = C.PIT
	player.position = Vector2(HOLE + Vector2i.LEFT) * 32
	main._pending_pit_warning_grid = HOLE
	await main._try_move_character(player, Vector2.RIGHT)
	check("walking into it", main.current_floor == 3 and at() == HOLE, "%d %s" % [main.current_floor, at()])
	down.call()
	main._map_data[HOLE.x][HOLE.y] = C.PIT
	player.position = Vector2(HOLE) * 32
	TerrainTactics.land(main, player, HOLE)
	check("being thrown into it", main.current_floor == 3 and at() == HOLE, "%d %s" % [main.current_floor, at()])
	down.call()
	player.position = Vector2(HOLE) * 32
	main.terrain_features.add(HOLE, "cracked")
	main.terrain_features.on_enter(player, HOLE)
	for i in 3: if main.current_floor == 2: await main._end_player_turn(main._floor_epoch, "wait")
	check("the floor giving way", main.current_floor == 3 and at() == HOLE, "%d %s" % [main.current_floor, at()])

	# --- company and belongings
	down.call()
	main._spawn_ally_near_player({"enemy_id": "goblin", "enemy_name": "小鬼", "hp": 20, "max_hp": 20, "is_ally": true})
	FallenItems.drop(main, ItemDatabase.get_item_by_id("long_sword"), HOLE, true)
	player.position = Vector2(HOLE) * 32
	main._fall_to_floor_below()
	var friends = get_nodes_in_group("allies").filter(func(a): return not a.is_queued_for_deletion())
	check("a companion comes down beside you", friends.size() == 1 and off(FallenItems.grid_of(friends[0])) <= 2, str(friends.map(func(a): return FallenItems.grid_of(a))))
	var swords = get_nodes_in_group("items").filter(func(i): return not i.is_queued_for_deletion() and i.item_data.id == "long_sword")
	check("and what fell before you lies close by", swords.size() == 1 and off(FallenItems.grid_of(swords[0])) <= 2, str(swords.map(func(i): return FallenItems.grid_of(i))))

	# --- the stairs are as they were
	main._change_floor(2, 0, true)
	check("up the stairs one stands on stairs", main._is_stairs_cell(kind(at())), str(kind(at())))
	main._change_floor(3, 0)
	check("and down them too", kind(at()) == C.STAIRS_UP and at() == Vector2i(10, 10), str(at()))

	# --- where a star is kept
	bad = []
	for round in 5:
		seed(300 + round)
		var branch = [0, 2, 3, 4, 5][round]
		main._floor_caches.clear()
		main._change_floor(3, branch)
		player.position = Vector2(randi_range(8, 40), randi_range(8, 40)) * 32
		player.hp = 400
		main._fall_to_floor_below()
		var keeper = main.campaign._find_enemy("seal_warden_%d" % branch)
		if keeper == null: bad.append("%d: nobody" % branch); continue
		var its = FallenItems.grid_of(keeper)
		if kind(its) == C.STAIRS_UP or Vector2(its - at()).length() < 8.0: bad.append("%d: %s, player %s" % [branch, its, at()])
	check("its keeper is far from who falls in, and not on the stairs", bad.is_empty(), str(bad))

	# --- the tower, and a hole in the open country
	main._change_floor(1, MapDefinitions.TOWER)
	main._change_floor(2, MapDefinitions.TOWER)
	var hall = main._floor_caches[main._floor_key(1, MapDefinitions.TOWER)].map_data
	var spot = Vector2i(-1, -1)
	for x in range(5, 45): for y in range(5, 45): if hall[x][y] == C.FLOOR and spot.x < 0 and x > 20: spot = Vector2i(x, y)
	player.position = Vector2(spot) * 32
	main._fall_to_floor_below()
	check("in the tower one falls to the floor beneath", main.current_floor == 1 and main.in_tower() and Vector2(at() - spot).length() <= 1.5, "%d %s %s" % [main.current_floor, at(), spot])
	main._floor_caches.clear()
	main._change_floor(0, 0, true, false, main._starting_village_pos)
	player.position = Vector2(25, 20) * 32
	main._fall_to_floor_below()
	check("from the open country into the dungeon, near the same place", main.current_floor == 1 and Vector2(at() - Vector2i(25, 20)).length() < 15.0, "%d %s" % [main.current_floor, at()])
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
