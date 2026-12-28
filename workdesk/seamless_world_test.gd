extends SceneTree

var failures = 0
func check(ok: bool, message: String):
	if not ok:
		failures += 1
		push_error(message)

func _initialize():
	call_deferred("run_test")

func run_test():
	var main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	main._is_on_world_map = false
	main.current_floor = 0
	var origin = Vector2i(20, 20)
	main._world_player_pos = origin
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			main._world_map_data[origin.x + dx][origin.y + dy] = main.WorldCell.GRASS
	main._map_data = make_map(main.CellType.GRASS)
	main._setup_pathfinding()
	for entity in get_nodes_in_group("entities"):
		if entity != main.player:
			entity.queue_free()
	await process_frame
	var width = main.MAP_WIDTH
	var key = "local_overworld_21_20"
	main._overworld_preview_maps[key] = {"map_data": make_map(main.CellType.GRASS), "rooms": [], "height_data": [], "explored_cells": {Vector2i(3, 20): true}}
	main.player.position = Vector2(width - 1, 20) * main.TILE_SIZE
	main.camera.position = main.player.position + Vector2(16, 16)
	main.camera.reset_smoothing()
	main._overworld_preview_maps[key]["map_data"][0][20] = main.CellType.ROCK
	check(not main._try_move_character(main.player, Vector2.RIGHT), "Blocked border accepted")
	check(main._world_player_pos == origin, "Blocked crossing changed chunk")
	check(not main._floor_caches.has("local_overworld_20_20"), "Blocked crossing saved state")
	main._overworld_preview_maps[key]["map_data"][0][20] = main.CellType.GRASS
	var previous_center = main.camera.get_screen_center_position()
	check(main._try_move_character(main.player, Vector2.RIGHT), "East crossing failed")
	check(main.camera.get_screen_center_position().is_equal_approx(previous_center - Vector2(width * main.TILE_SIZE, 0)), "Camera jumped during rebase")
	check(main._world_player_pos == origin + Vector2i.RIGHT, "Wrong east chunk")
	check(main.player.position == Vector2(0, 20) * main.TILE_SIZE, "Crossing changed entry row")
	check(main.player.is_moving, "Border skipped movement animation")
	check(main.player.get_node("Sprite2D").position.is_equal_approx(Vector2(-16, 16)), "Border animation is not one tile")
	check(main._explored_tiles[3][20], "Preview exploration lost on entry")
	await create_timer(0.16).timeout
	check(main._try_move_character(main.player, Vector2.LEFT), "Return crossing failed")
	check(main.player.position == Vector2(width - 1, 20) * main.TILE_SIZE, "Return changed entry position")
	await create_timer(0.16).timeout
	main.player.position = Vector2(width - 1, main.MAP_HEIGHT - 1) * main.TILE_SIZE
	# That land is laid out anew each time, and now and then has a pond in this very corner.
	main._get_overworld_preview_map(origin + Vector2i(1, 1))["map_data"][0][0] = main.CellType.GRASS
	check(main._try_move_character(main.player, Vector2(1, 1)), "Diagonal chunk crossing rejected")
	check(main._world_player_pos == origin + Vector2i(1, 1), "Wrong diagonal chunk")
	check(main.player.position == Vector2.ZERO, "Diagonal crossing did not preserve tile")
	# A visited neighboring chunk retains memory outside the current FOV.
	var old_key = "local_overworld_20_20"
	main._floor_caches[old_key]["explored_tiles"][1][1] = true
	main._draw_overworld_neighbor_previews()
	var memory_pos = Vector2i(1 - width, 1 - main.MAP_HEIGHT)
	check(main.memory_tile_map.get_cell_source_id(0, memory_pos) != -1, "Neighbor exploration disappeared from memory")
	# Exercise the actual click request and follower through both chunk borders.
	for direction in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN, Vector2i(1, 1), Vector2i(-1, -1)]:
		main._world_player_pos = origin
		main._map_data = make_map(main.CellType.GRASS)
		main._height_data = []
		main._setup_pathfinding()
		main._floor_caches.clear()
		main._overworld_preview_maps.clear()
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var pos = origin + Vector2i(dx, dy)
				main._overworld_preview_maps["local_overworld_%d_%d" % [pos.x, pos.y]] = {"map_data": make_map(main.CellType.GRASS), "rooms": [], "height_data": []}
		for entity in get_nodes_in_group("entities"):
			if entity != main.player:
				entity.queue_free()
		await process_frame
		var start_tile = Vector2i(width - 2 if direction.x > 0 else (1 if direction.x < 0 else 20), main.MAP_HEIGHT - 2 if direction.y > 0 else (1 if direction.y < 0 else 20))
		var target = start_tile + direction * 3
		main.player.position = Vector2(start_tile) * main.TILE_SIZE
		await create_timer(0.16).timeout
		main._auto_move_cooldown = 0.0
		main._is_processing_action = false
		main._current_game_state = main.TurnPhase.PLAYER_TURN
		main.request_move_to_tile(target)
		check(main._is_path_following, "Neighbor click did not start a route: %s" % direction)
		main._path_stop_on_new_enemy = false
		for step in range(12):
			main._auto_move_cooldown = 0.0
			if main._is_path_following:
				await main._continue_path_following()
			await create_timer(0.08).timeout
		check(main._world_player_pos == origin + direction, "Click did not cross border: %s" % direction)
		var expected = target - direction * Vector2i(width, main.MAP_HEIGHT)
		check(main.player.position == Vector2(expected) * main.TILE_SIZE, "Click lost destination after rebase: %s" % direction)
		check(not main._is_path_following, "Click did not finish: %s" % direction)
	print("SEAMLESS_WORLD_TEST failures=", failures)
	main.queue_free()
	await process_frame
	quit(failures)

func make_map(cell: int) -> Array:
	var data: Array = []
	for x in range(MapDefinitions.MAP_WIDTH):
		var column: Array = []
		column.resize(MapDefinitions.MAP_HEIGHT)
		column.fill(cell)
		data.append(column)
	return data
