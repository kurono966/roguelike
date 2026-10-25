extends SceneTree

var failures := 0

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
	main._is_processing_action = false
	main._current_game_state = 0
	main.player.position = Vector2(25, 25) * 32
	for x in range(20, 36):
		for y in range(20, 36):
			main._map_data[x][y] = main.CellType.FLOOR
	main._burning_grass.clear()
	main._traps.clear()
	main._setup_pathfinding()
	main._calculate_fov()
	var preview = main.get_node("ActionPreview")
	preview.set_process(false)
	var target = Vector2i(27, 25)
	main._visible_tiles[27][25] = true
	preview.refresh(target)
	check(preview.route.size() == 3, "Visible route not previewed")
	main._traps[target] = {"is_revealed": false}
	preview.refresh(target)
	check(not preview.hint.text.contains("罠"), "Hidden trap leaked")
	main._traps[target]["is_revealed"] = true
	preview.refresh(target)
	check(preview.hint.text.contains("罠"), "Known hazard missing")
	main._visible_tiles[27][25] = false
	preview.refresh(target)
	check(preview.route.is_empty() and not preview.hint.visible, "Unseen target leaked route")
	main.target_manager.start_targeting(main.player.position, 5, null, {"id": "test", "mp_cost": 999, "hp_cost": 0}, false, 1)
	main.target_manager.keyboard_target_grid = target
	main.target_manager._update_visuals()
	preview.refresh()
	check(main.target_manager.range_label.text.contains("MP不足"), "Resource warning missing")
	check(not preview.marks.has(target), "Area preview leaked unseen cell")
	check(not preview.marks.is_empty(), "Visible area preview missing")
	main.target_manager.cancel_targeting()
	preview.refresh(target)
	check(preview.marks.is_empty(), "Cancellation left area preview")
	main._log_path_stopped("敵を発見")
	check(preview.notice.text == "敵を発見" and preview.notice_time > 0, "Stop reason missing")
	preview._process(3.0)
	check(not preview.notice.visible, "Stop notice did not expire")
	print("ACTION_PREVIEW_TEST failures=", failures)
	quit(1 if failures else 0)
