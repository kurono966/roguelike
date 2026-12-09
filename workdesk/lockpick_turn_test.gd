extends SceneTree

# Bumping a locked door must consume a turn whether the lockpick succeeds or
# fails; bumping an already-jammed door must not.

func _initialize(): call_deferred("run_test")

func bump(main, dir: Vector2) -> Array:
	var before = main._turn_count
	var acted = await main._try_move_character(main.player, dir)
	if acted: await main._end_player_turn(main._floor_epoch)
	return [acted, main._turn_count - before]

func run_test():
	root.size = Vector2i(1152, 768)
	var main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 10: await process_frame
	main._change_floor(1, 0)
	for i in 8: await process_frame
	for e in get_nodes_in_group("enemies"): e.free()
	var p: Vector2i = main.tile_map.local_to_map(main.player.position)
	var door = p + Vector2i.RIGHT
	var fails = 0
	var results = {"fail": [], "success": [], "jammed": []}
	main.player.dexterity = 0 # 5% success: mostly failures
	for attempt in 60:
		main._map_data[door.x][door.y] = main.CellType.DOOR_LOCKED
		main._jammed_doors.erase(door)
		var r = await bump(main, Vector2.RIGHT)
		var opened = main._map_data[door.x][door.y] == main.CellType.DOOR_OPEN
		results["success" if opened else "fail"].append(r)
		if main.tile_map.local_to_map(main.player.position) != p:
			print("FAIL: player moved"); quit(1); return
	main._map_data[door.x][door.y] = main.CellType.DOOR_LOCKED
	main._jammed_doors[door] = true
	results["jammed"].append(await bump(main, Vector2.RIGHT))
	var bad = 0
	for r in results["fail"] + results["success"]:
		if not r[0] or r[1] != 1: bad += 1
	for r in results["jammed"]:
		if r[0] or r[1] != 0: bad += 1
	print("failed attempts=%d success=%d jammed=%s  bad=%d" % [results["fail"].size(), results["success"].size(), results["jammed"], bad])
	print("RESULT: ", "PASS" if bad == 0 and results["fail"].size() > 0 else "FAIL")
	quit(bad)
