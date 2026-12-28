extends SceneTree

# Backspace does whatever Esc does, since a browser keeps Esc for itself.

var fails := 0
var main
var gui

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

# As the system sends it, before the game has seen anything of it.
func press(code: int, letter := 0):
	for down in [true, false]:
		var event = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = letter if down else 0
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
	for i in 3: await process_frame

# Opens something, presses the key and says whether it was open and then shut.
func shuts(open: Callable, is_open: Callable, code: int) -> bool:
	open.call()
	for i in 4: await process_frame
	var was_open = is_open.call()
	await press(code)
	var shut = not is_open.call()
	return was_open and shut

func run():
	seed(3)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 10: await process_frame
	main.set_process(false)
	gui = root.get_node("GameUI")
	main.player.equipment_component.bag_data.clear()
	var potion = ItemDatabase.get_item_by_id("potion")
	main.player.equipment_component.bag_data.add_item(potion)
	var tm = main.target_manager
	var screens = {
		"the journal": [func(): main.campaign.show_journal(), func(): return is_instance_valid(main.campaign.modal) and not main.campaign.modal.is_queued_for_deletion()],
		"help": [func(): gui.toggle_help(), func(): return gui.help_ui.visible],
		"the status page": [func(): gui.toggle_status(), func(): return gui.status_ui.visible],
		"settings": [func(): gui.toggle_settings(), func(): return gui.settings_ui.visible],
		"the skills": [func(): gui.toggle_skills(), func(): return gui.skill_menu_ui.visible],
		"the bag": [func(): gui.toggle_ui(), func(): return gui.unified_ui.visible],
		"a conversation": [func(): gui.show_dialog_menu("試し", ["はい", "いいえ"]), func(): return gui.dialog_menu.visible],
		"looking around": [func(): main.start_look_mode(), func(): return tm.is_active()],
		"aiming": [func(): main.start_skill_targeting({"id": "test", "name": "試し", "range": 5}), func(): return tm.is_active()],
		"choosing where to shove": [func(): main.input_handler._waiting_for_shove_direction = true, func(): return main.input_handler._waiting_for_shove_direction],
		"choosing where to dig": [func(): main.input_handler._waiting_for_dig_direction = true, func(): return main.input_handler._waiting_for_dig_direction],
		"butchering": [func(): main._is_butchering = true, func(): return main._is_butchering],
	}
	var turns = main._turn_count
	for code in [KEY_ESCAPE, KEY_BACKSPACE]:
		for screen in screens:
			var ok = await shuts(screens[screen][0], screens[screen][1], code)
			check("%s ends %s" % [OS.get_keycode_string(code), screen], ok and not paused)
		# A menu over the bag shuts by itself; the bag stays.
		gui.toggle_ui()
		for i in 4: await process_frame
		var bag = gui.unified_ui
		bag._show_context_menu(potion, Vector2(300, 300), false, bag.bag_view)
		for i in 4: await process_frame
		var had_menu = is_instance_valid(bag.current_menu)
		await press(code)
		check("%s shuts a menu but not the bag beneath" % OS.get_keycode_string(code), had_menu and bag.current_menu == null and bag.visible)
		await press(code)
		check("and then the bag", not bag.visible)
		await press(code)
		check("with nothing to end it opens the pause menu", gui.pause_menu.is_open and paused and not bag.visible)
		await press(code)
	check("no turn has passed", main._turn_count == turns)

	# --- the space bar keeps its own work
	var waited = main._turn_count
	await press(KEY_SPACE, 32)
	for i in 30: await process_frame
	check("on the map Space still waits", main._turn_count > waited)

	# --- writing a name
	var line = LineEdit.new()
	gui.add_child(line)
	line.text = "旅人X"
	line.grab_focus()
	line.edit()
	line.caret_column = 3
	await process_frame
	await press(KEY_BACKSPACE)
	check("in a text field it deletes a letter", line.text == "旅人" and line.has_focus() and not gui.unified_ui.visible, line.text)
	line.free()

	check("on a computer the screens say Esc", root.get_node("InputManager").cancel_key() == "Esc" and "(Esc)" in gui.help_ui.close_button.text)
	check("the help tells of it", "Backspace" in gui.help_ui.find_children("*", "RichTextLabel", true, false)[0].text and not "{cancel}" in gui.help_ui.find_children("*", "RichTextLabel", true, false)[0].text)
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)
