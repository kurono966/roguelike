extends SceneTree

# Stepping onto ice carries the player one extra tile in the same direction
# for a single turn, stopping short of walls, doors and creatures.

var failures := 0
var main

func _initialize(): call_deferred("run_test")

func check(label: String, ok: bool, detail := ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func carve(origin: Vector2i):
	for x in range(origin.x - 2, origin.x + 12):
		for y in range(origin.y - 3, origin.y + 4):
			main._map_data[x][y] = main.CellType.FLOOR
			main._frozen_tiles.erase(Vector2i(x, y))
			if main._height_data.size() > x and main._height_data[x].size() > y:
				main._height_data[x][y] = ElevationMap.NORMAL
	for t in main._traps.keys(): main._traps.erase(t)
	main._setup_pathfinding()

func place_player(p: Vector2i):
	main.player.position = Vector2(p) * main.TILE_SIZE
	main.player.is_moving = false

func grid() -> Vector2i:
	return main.tile_map.local_to_map(main.player.position)

func step(dir: Vector2) -> int:
	var before = main._turn_count
	var acted = await main._try_move_character(main.player, dir)
	if acted: await main._end_player_turn(main._floor_epoch)
	for i in 12: await process_frame
	return main._turn_count - before

func run_test():
	root.size = Vector2i(1152, 768)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 10: await process_frame
	main._change_floor(1, 0)
	for i in 8: await process_frame
	for e in get_nodes_in_group("enemies"): e.free()
	for n in get_nodes_in_group("npcs"): n.free()
	var o = Vector2i(20, 20)
	var ICE = main.CellType.ICE

	# 1. floor -> ice -> floor: slides one extra tile, one turn.
	carve(o); place_player(o)
	main._map_data[o.x + 1][o.y] = ICE
	var turns = await step(Vector2.RIGHT)
	check("slide onto floor", grid() == o + Vector2i(2, 0), "at %s turns=%d" % [grid(), turns])
	check("slide costs one turn", turns == 1)

	# 2. ice then wall: stops on the ice.
	carve(o); place_player(o)
	main._map_data[o.x + 1][o.y] = ICE
	main._map_data[o.x + 2][o.y] = main.CellType.WALL
	main._setup_pathfinding()
	await step(Vector2.RIGHT)
	check("wall stops slide", grid() == o + Vector2i(1, 0), "at %s" % grid())

	# 3. ice then closed door: stops, door stays shut.
	carve(o); place_player(o)
	main._map_data[o.x + 1][o.y] = ICE
	main._map_data[o.x + 2][o.y] = main.CellType.DOOR_CLOSED
	await step(Vector2.RIGHT)
	check("door stops slide", grid() == o + Vector2i(1, 0) and main._map_data[o.x + 2][o.y] == main.CellType.DOOR_CLOSED, "at %s" % grid())

	# 4. ice then a long ice run: exactly one extra tile, not a chain.
	carve(o); place_player(o)
	for x in range(1, 6): main._map_data[o.x + x][o.y] = ICE
	await step(Vector2.RIGHT)
	check("only one extra tile", grid() == o + Vector2i(2, 0), "at %s" % grid())

	# 5. diagonal slide.
	carve(o); place_player(o)
	main._map_data[o.x + 1][o.y + 1] = ICE
	await step(Vector2(1, 1))
	check("diagonal slide", grid() == o + Vector2i(2, 2), "at %s" % grid())

	# 6. a creature beyond the ice: stop, no attack.
	carve(o); place_player(o)
	main._map_data[o.x + 1][o.y] = ICE
	var dummy = Node2D.new()
	dummy.position = Vector2(o + Vector2i(2, 0)) * main.TILE_SIZE
	dummy.add_to_group("entities")
	main.add_child(dummy)
	await step(Vector2.RIGHT)
	check("creature stops slide", grid() == o + Vector2i(1, 0), "at %s" % grid())
	dummy.free()

	# 7. click path whose goal is ice with floor beyond: stops instead of oscillating.
	carve(o); place_player(o)
	main._map_data[o.x + 3][o.y] = ICE
	main._setup_pathfinding()
	main.request_move_to_tile(o + Vector2i(3, 0))
	var t = 0.0
	while t < 10.0 and (main._is_path_following or main._has_pending_path_target):
		await process_frame
		t += 1.0 / 60.0
	check("click goal on ice settles", not main._is_path_following and grid() == o + Vector2i(4, 0), "at %s after %.1fs" % [grid(), t])

	# 8. click path across ice reaches a floor goal.
	carve(o); place_player(o)
	for x in range(2, 6): main._map_data[o.x + x][o.y] = ICE
	main._setup_pathfinding()
	var goal = o + Vector2i(8, 0)
	main.request_move_to_tile(goal)
	t = 0.0
	while t < 10.0 and (main._is_path_following or main._has_pending_path_target):
		await process_frame
		t += 1.0 / 60.0
	check("click path across ice", grid() == goal, "at %s" % grid())

	print("FAILURES: ", failures)
	quit(failures)
