extends SceneTree

# Things that must not lie across one another: the goal over the full screens,
# the IN SIGHT list over the map, and the log's first line over its own edge.

var fails := 0
var main

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func run():
	root.size = Vector2i(1152, 648)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 10: await process_frame
	main.set_process(false)
	var game_ui = root.get_node("GameUI")
	var log_ui = root.get_node("LogUI")

	# --- the goal
	var goal = main.campaign.objective.get_parent().get_parent()
	check("the goal is in view while walking", goal.visible)
	for screen in ["unified_ui", "help_ui", "status_ui", "skill_menu_ui", "settings_ui", "trade_ui"]:
		game_ui.get(screen).visible = true
		var hidden = not goal.visible
		game_ui.get(screen).visible = false
		check("it makes way for %s and comes back" % screen, hidden and goal.visible)

	# --- the log
	for i in 40: log_ui.add_log("%d番目の知らせ%s" % [i, "。長いので折り返すはずの一文が、ここからまだまだ続いていき、端まで届いて次の行へと移っていく" if i % 7 == 0 else ""])
	for mode in 3:
		for i in 4: await process_frame
		var label = log_ui.log_rich_label
		if log_ui.log_panel.visible:
			var line = label.get_line_offset(1) - label.get_line_offset(0)
			var bar = label.get_v_scroll_bar()
			check("log view %d shows whole lines" % mode, is_zero_approx(fmod(label.size.y, line)) and is_zero_approx(fmod(bar.value, line)), "%s / %s, %s" % [label.size.y, line, bar.value])
			check("log view %d ends with the newest" % mode, bar.value >= bar.max_value - bar.page - 0.5 and not label.text.ends_with("\n"))
			check("log view %d stays inside its panel" % mode, label.position.y >= log_ui.TEXT_TOP and label.position.y + label.size.y <= log_ui.log_panel.size.y)
		log_ui.toggle_visibility()

	# --- the list
	var ui = game_ui.entity_list_ui
	for group in ["enemies", "items", "npcs"]: for node in get_nodes_in_group(group): node.free()
	main._is_on_world_map = false
	main.current_floor = 3
	main._traps.clear(); main.terrain_features.clear_all(); main._burning_grass.clear()
	for x in 50: for y in 50: main._map_data[x][y] = 1 if x > 5 and x < 44 and y > 5 and y < 44 else 0
	main.player.position = Vector2(20, 20) * 32
	var spots = [Vector2i(1, 0), Vector2i(3, 0), Vector2i(0, 3), Vector2i(-3, 0), Vector2i(3, 2), Vector2i(2, 3), Vector2i(-2, 3), Vector2i(-3, -1), Vector2i(3, -3), Vector2i(-1, -3), Vector2i(-3, 2), Vector2i(1, 3)]
	var map_foot = main.minimap_controller.panel_rect().end.y
	check("the map is there to be covered", map_foot > 100)
	var worst = INF
	var shown = []
	for i in spots.size():
		var foe = main.campaign._spawn(["orc", "skeleton", "crystal_golem", "goblin"][i % 4], Vector2i(20, 20) + spots[i])
		if i in [1, 2, 6]: for id in ["burn", "poison", "blind"]: foe.add_effect(id, 9, {"damage": 1})
		main._calculate_fov()
		ui.refresh_list()
		for frame in 3: await process_frame
		worst = minf(worst, ui.panel.get_global_rect().position.y)
		var rows = ui.list_container.get_children()
		var rest = rows.filter(func(row): return row.has_meta("rest"))
		var hidden = int(rest[0].get_meta("rest")) if not rest.is_empty() else 0
		shown.append(rows.size() - rest.size() + hidden == i + 1)
	check("a crowd never grows over the map", worst >= map_foot, "%s over %s" % [worst, map_foot])
	check("everyone is listed or counted", shown.all(func(ok): return ok), str(shown))
	check("several are named", ui.list_container.get_child_count() >= 5, str(ui.list_container.get_child_count()))
	check("whoever stands next to you keeps every line", ui.list_container.get_child(0).get_child_count() == 3)
	for foe in get_nodes_in_group("enemies").slice(2): foe.free()
	ui.refresh_list()
	for frame in 3: await process_frame
	check("a pair is told in full", ui.list_container.get_children().all(func(row): return row.get_child_count() >= 2) and ui.list_container.get_child_count() == 2)
	print("failures=%d" % fails)
	quit(1 if fails else 0)
