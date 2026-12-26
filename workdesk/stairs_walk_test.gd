extends SceneTree

# Z walks to the known stairs down, Shift+Z to the known stairs up.

var fails := 0
var main

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func at() -> Vector2i: return main.tile_map.local_to_map(main.player.position)

func press(shift: bool):
	var event = InputEventKey.new()
	event.keycode = KEY_Z
	event.physical_keycode = KEY_Z
	event.shift_pressed = shift
	event.pressed = true
	main.input_handler._unhandled_input(event)

func clear_foes():
	for group in ["enemies", "npcs"]:
		for n in get_nodes_in_group(group): n.queue_free()

# Walks until the auto-walk ends; returns every tile stood on.
func walk() -> Array:
	var trail = [at()]
	var started = Time.get_ticks_msec()
	while main._is_path_following and Time.get_ticks_msec() - started < 15000:
		await process_frame
		clear_foes()
		if trail.back() != at(): trail.append(at())
	while main._is_processing_action or main._current_game_state != main.TurnPhase.PLAYER_TURN:
		if Time.get_ticks_msec() - started > 16000: break
		await process_frame
	return trail

# A room with a wall across it and two gaps: up stairs west, down stairs east.
const UP = Vector2i(22, 30)
const DOWN = Vector2i(38, 30)
const MIDDLE = Vector2i(30, 30)
func room():
	clear_foes()
	for x in main.MAP_WIDTH:
		for y in main.MAP_HEIGHT:
			main._map_data[x][y] = main.CellType.WALL
			main._explored_tiles[x][y] = true
	for x in range(20, 41):
		for y in range(28, 33): main._map_data[x][y] = main.CellType.FLOOR
	for y in range(28, 33):
		if y != 30: main._map_data[26][y] = main.CellType.WALL
	main._map_data[UP.x][UP.y] = main.CellType.STAIRS_UP
	main._map_data[DOWN.x][DOWN.y] = main.CellType.STAIRS
	main._traps.clear()
	main._hazards.clear()
	main._burning_grass.clear()
	main._steam_tiles.clear()
	main.player.status_effects.clear()
	main.player.hp = main.player.max_hp
	main.player.position = Vector2(MIDDLE) * 32
	main._turn_count = 1
	main._setup_pathfinding()
	main._calculate_fov()

func run():
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 10: await process_frame
	clear_foes()
	await process_frame
	press(true)
	check("the surface has no stairs up to walk to", not main._is_path_following)

	main._change_floor(2, 0)
	for i in 8: await process_frame
	room()
	await process_frame
	press(true)
	check("Shift+Z starts walking", main._is_path_following)
	var trail = await walk()
	check("Shift+Z ends on the stairs up", at() == UP, str(trail))
	check("it stops there without climbing", main.current_floor == 2)
	press(true)
	check("already there: nothing happens", not main._is_path_following)

	press(false)
	trail = await walk()
	check("Z still ends on the stairs down", at() == DOWN and main.current_floor == 2, str(trail))

	# Stairs up in the only gap do not block the way down.
	room()
	main._map_data[UP.x][UP.y] = main.CellType.FLOOR
	main._map_data[26][30] = main.CellType.STAIRS_UP
	main.player.position = Vector2(23, 30) * 32
	check("the stairs up can be walked across", main._find_path_to_nearest_stairs(Vector2i(23, 30)).has(Vector2i(26, 30)))

	# A known trap is walked around, and named when it is in the only way.
	room()
	main._traps[Vector2i(28, 30)] = {"type": "spike", "is_revealed": true}
	var path = main._find_path_to_nearest_stairs(MIDDLE, true)
	check("a known trap is walked around", path.size() > 1 and path.back() == UP and not path.has(Vector2i(28, 30)), str(path))
	main._traps[Vector2i(28, 30)].is_revealed = false
	check("a hidden trap is not given away", main._find_path_to_nearest_stairs(MIDDLE, true).size() == 9)
	main._traps = {Vector2i(26, 30): {"type": "spike", "is_revealed": true}}
	press(true)
	check("a trap in the only gap: no walk into it", not main._is_path_following and at() == MIDDLE)

	# Stairs not seen yet are not given away.
	room()
	for x in range(20, 26):
		for y in range(28, 33): main._explored_tiles[x][y] = false
	check("unseen stairs up are not given away", main._find_path_to_nearest_stairs(MIDDLE, true).is_empty())

	# A foe in sight keeps the player where they are, as with Z.
	room()
	var foe = load("res://actors/enemy/enemy.tscn").instantiate()
	foe.apply_definition(EnemyDatabase.get_enemy_def("goblin"))
	foe.position = Vector2(32, 30) * 32
	foe.add_to_group("enemies")
	foe.add_to_group("entities")
	main.add_child(foe)
	main._calculate_fov()
	main._update_entity_visibility()
	press(true)
	check("a foe in sight stops the start", not main._is_path_following and at() == MIDDLE)
	print("STAIRS_WALK_TEST ", "passed" if fails == 0 else "FAILED %d" % fails)
	quit(1 if fails else 0)
