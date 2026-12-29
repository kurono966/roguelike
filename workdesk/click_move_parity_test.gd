extends SceneTree

# Every tile the player can reach with numpad steps must also be reachable by
# clicking — including pockets only enterable by slipping past a wall corner.

var failures := 0

func _initialize(): call_deferred("run_test")

func _open(main, p: Vector2i) -> bool:
	var c = main._map_data[p.x][p.y]
	return MapController._can_path_through(c, main._frozen_tiles.has(p), main.player.can_swim, false) and not main._is_revealed_trap(p)

func keyboard_can_step(main, from: Vector2i, to: Vector2i, corner_cut: bool) -> bool:
	if not main.can_step_height(from, to): return false
	if not corner_cut and from.x != to.x and from.y != to.y:
		if not _open(main, Vector2i(to.x, from.y)) or not _open(main, Vector2i(from.x, to.y)): return false
	var cell = main._map_data[to.x][to.y]
	if cell in [main.CellType.WALL, main.CellType.WOOD_WALL, main.CellType.LAVA, main.CellType.PIT, main.CellType.TREE, main.CellType.ROCK, main.CellType.DOOR_LOCKED, main.CellType.TREE_FRUIT, main.CellType.FURNITURE]:
		return false
	if cell == main.CellType.WATER and not main._frozen_tiles.has(to) and not main.player.can_swim:
		return false
	return true

func reachable(main, start: Vector2i, corner_cut: bool) -> Dictionary:
	var seen = {start: true}
	var queue = [start]
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				var n = cur + Vector2i(dx, dy)
				if n == cur or seen.has(n): continue
				if n.x < 0 or n.y < 0 or n.x >= main.MAP_WIDTH or n.y >= main.MAP_HEIGHT: continue
				if keyboard_can_step(main, cur, n, corner_cut):
					seen[n] = true
					queue.append(n)
	return seen

func check_floor(main, label: String):
	# This test is about corner-cutting parity. Traps add random noise: click paths
	# deliberately avoid a revealed one, and a hidden one (or poison carried from an
	# earlier floor) hurts the player, which correctly stops the walk. Same for hazards.
	main._traps.clear()
	main._hazards.clear()
	main._burning_grass.clear()
	main._steam_tiles.clear()
	main.player.status_effects.clear()
	main.player.hp = main.player.max_hp
	var start: Vector2i = main.tile_map.local_to_map(main.player.position)
	var numpad = reachable(main, start, true)
	var strict = reachable(main, start, false)
	main._setup_pathfinding()
	var misses = 0
	for pos in numpad:
		if pos != start and main._get_click_move_path(start, pos).size() <= 1:
			misses += 1
	var corner_only = []
	for pos in numpad:
		if not strict.has(pos): corner_only.append(pos)
	print("[%s] numpad-reachable=%d corner-only=%d click-misses=%d" % [label, numpad.size(), corner_only.size(), misses])
	if misses > 0: failures += 1
	# Walk to one corner-only tile for real, through the normal click path.
	if not corner_only.is_empty():
		var target: Vector2i = corner_only[0]
		for e in get_nodes_in_group("enemies"): e.queue_free()
		await process_frame
		# A periodic spawn mid-walk would (correctly) stop it; keep the floor empty.
		main._turn_count = 1
		main.request_move_to_tile(target)
		# Real time, not frames: headless frames are uncapped, while steps animate in real time.
		var started = Time.get_ticks_msec()
		while Time.get_ticks_msec() - started < 20000 and main.tile_map.local_to_map(main.player.position) != target:
			await process_frame
			for e in get_nodes_in_group("enemies"): e.queue_free()
			if Time.get_ticks_msec() - started > 1000 and not main._is_path_following and not main._has_pending_path_target: break
		var ok = main.tile_map.local_to_map(main.player.position) == target
		print("  click-walk into corner pocket %s: %s" % [target, "reached" if ok else "FAILED at %s" % main.tile_map.local_to_map(main.player.position)])
		if not ok: failures += 1

func run_test():
	root.size = Vector2i(1152, 768)
	var main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 10: await process_frame
	await check_floor(main, "village")
	for f in [1, 2, 3, 4]:
		main._change_floor(f, 0)
		for i in 8: await process_frame
		await check_floor(main, "floor %d" % f)
	print("FAILURES: ", failures)
	quit(failures)
