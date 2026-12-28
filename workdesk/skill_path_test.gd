extends SceneTree

# The 覚える page and the level-up hints: how far each skill is, the way to it
# and the goal the player has set.

const SkillPath = preload("res://skills/skill_path.gd")
const SAVE = "user://skill_path_test.cfg"
var failures := 0
var main
var player
var menu

func _initialize(): call_deferred("run_test")

func check(label: String, ok: bool, detail := ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func press(key: int):
	for down in [true, false]:
		var event = InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		root.push_input(event)
	await process_frame

func grown(level: int, stats: Array, colors: Array, known := []):
	player.level = level
	player.strength = stats[0]; player.dexterity = stats[1]; player.intelligence = stats[2]
	for i in 4: player.connector_affinity[SkillPath.COLORS[i]] = colors[i]
	player.pending_growth_choices = 0
	player.pending_connector_choices = 0
	player.base_known_skills.assign(known)

func take(pick):
	if not pick: return
	if pick in SkillPath.STATS: player.set(SkillPath.STAT_NAMES[pick], player.get(SkillPath.STAT_NAMES[pick]) + 1)
	else: player.connector_affinity[pick] += 1

func run_test():
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 10: await process_frame
	main.set_process(false)
	player = main.player
	menu = root.get_node("GameUI").skill_menu_ui
	var ids = player.SKILL_LEARNING_REQUIREMENTS.keys()

	seed(7)
	var lost = []
	var walked = 0
	for round in 12:
		for id in ids:
			grown(randi_range(1, 9), [randi_range(1, 12), randi_range(1, 12), randi_range(1, 12)], [randi_range(0, 3), randi_range(0, 3), randi_range(0, 3), randi_range(0, 3)])
			player._check_skill_learning(false)
			if player.base_known_skills.has(id): continue
			player.base_known_skills.clear()
			# What is already within reach is not part of the way.
			for other in ids:
				if SkillPath.missing(player, other).is_empty(): player.base_known_skills.append(other)
			var before = player.base_known_skills.duplicate()
			var way = SkillPath.steps(player, id)
			var others = SkillPath.on_the_way(player, id).map(func(o): return o.id)
			for step in way:
				if player.base_known_skills.has(id): lost.append("%s early" % id)
				player.level = step.level
				take(step.stat); take(step.color)
				player._check_skill_learning(false)
			var got = Array(player.base_known_skills).filter(func(s): return not before.has(s))
			got.sort(); others.append(id); others.sort()
			if got != others or not player.base_known_skills.has(id): lost.append("%s %s/%s" % [id, got, others])
			walked += 1
	check("the way shown ends with the skill, and with those named on the way", lost.is_empty() and walked > 100, "%d walks %s" % [walked, str(lost.slice(0, 3))])

	grown(4, [2, 2, 6], [1, 1, 0, 1], ["fireball", "heal"])
	var rows = SkillPath.all(player)
	check("every skill is listed, learned ones last", rows.size() == ids.size() and rows.slice(-2).map(func(row): return row.id) == ["heal", "fireball"] and rows.slice(-2).all(func(row): return row.learned))
	check("the nearest first, counted in levels", rows[0].levels == 3 and range(1, rows.size() - 2).all(func(i): return rows[i - 1].levels <= rows[i].levels), "%s %d" % [rows[0].name, rows[0].levels])
	check("ability and colour are raised together, so they do not add up", SkillPath.levels_to_go(player, "freeze") == 3 and SkillPath.missing(player, "freeze") == {"int": 3, "blue": 1})
	player.pending_growth_choices = 1
	player.pending_connector_choices = 1
	check("choices still open count as already gained", SkillPath.levels_to_go(player, "freeze") == 2 and SkillPath.steps(player, "freeze").size() == 3 and SkillPath.steps(player, "freeze")[0].level == 4)
	player.pending_growth_choices = 0
	check("a choice already made is not offered again", SkillPath.steps(player, "freeze")[0].stat == null and SkillPath.steps(player, "freeze")[0].color == "blue")
	player.pending_connector_choices = 0

	# The page, by keyboard and by mouse.
	var gui = root.get_node("GameUI")
	root.size = Vector2i(1152, 648)
	gui.toggle_skills()
	await process_frame
	check("the menu opens on the skills to use", menu.page == menu.Page.USE and menu.get_node("Panel/HBoxContainer").visible and not menu.growth_view.visible)
	await press(KEY_TAB)
	var view = menu.growth_view
	check("Tab turns to 覚える", view.visible and not menu.get_node("Panel/HBoxContainer").visible and view.has_focus())
	check("the nearest skill is chosen at first", view.selected == rows[0].id)
	for viewport in [Vector2i(1152, 648), Vector2i(1700, 950)]:
		root.size = viewport
		for i in 3: await process_frame
		var columns = view._columns()
		var last = columns["purple"] + view._longest()["purple"] * columns.block + view.SHORT_W
		check("everything fits at %s" % viewport, last <= view.size.x + 1 and view._detail_top() + 132 <= view.size.y and Rect2(Vector2.ZERO, viewport).encloses(menu.get_node("Panel").get_global_rect()), "%d/%d %d/%d" % [last, view.size.x, view._detail_top() + 132, view.size.y])
	await press(KEY_DOWN)
	check("the arrows choose", view.selected == rows[1].id)
	await press(KEY_UP); await press(KEY_UP)
	check("and go round", view.selected == rows.back().id)
	await press(KEY_ENTER)
	check("a learned skill is no goal", player.skill_goal == "" and not view.goal_button.visible)
	var click = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(30, view.HEAD + view._row_height() * 2.5)
	view._gui_input(click)
	check("a click chooses", view.selected == rows[2].id)
	await press(KEY_ENTER)
	check("Enter sets the goal and uses no skill", player.skill_goal == rows[2].id and menu.visible, player.skill_goal)
	await press(KEY_ENTER)
	check("and again takes it back", SkillPath.goal(player) == "")
	await press(KEY_LEFT)
	check("back to the skills to use", menu.page == menu.Page.USE and menu.skill_list.has_focus())
	await press(KEY_RIGHT)
	await press(KEY_ESCAPE)
	check("Esc closes", not menu.visible)

	# Levelling up with a goal.
	player.skill_goal = "gale_thrust"
	player.level = 5
	player.pending_growth_choices = 1
	player.pending_connector_choices = 1
	player._show_growth_selection()
	await process_frame
	var modal = player._growth_selection
	check("the ability the goal needs is ready to pick", modal.buttons[1].has_focus() and "烈風突き" in modal.summary.text and "技+7" in modal.summary.text, modal.summary.text.get_slice("\n", 3))
	var hint = modal.buttons[1].get_child(0)
	check("its skills are shown beside it, the goal first", hint.entries[0].id == "gale_thrust" and hint.entries.all(func(row): return row.missing.has("dex")))
	await process_frame
	check("inside the button", modal.buttons.all(func(b): return b.get_global_rect().encloses(b.get_child(0).get_global_rect())), str(hint.get_global_rect()))
	player.choose_level_growth("dexterity")
	await process_frame
	check("then the colour it needs", modal.buttons[2].has_focus() and modal.buttons[2].get_child(0).entries[0].id == "gale_thrust")
	player.choose_connector_growth("yellow")

	var saver = root.get_node("SaveManager")
	saver.save_game(player, main, SAVE)
	player.skill_goal = ""
	await main._load_game(SAVE)
	check("a save keeps the goal", player.skill_goal == "gale_thrust")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	player.base_known_skills.append("gale_thrust")
	check("a goal reached is a goal no more", SkillPath.goal(player) == "")
	gui.toggle_status()
	check("the status screen points to the page", "「覚える」" in gui.status_ui.left_rich_label.text)
	gui.toggle_status()

	print("RESULT %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(1 if failures else 0)
