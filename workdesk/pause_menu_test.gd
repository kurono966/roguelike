extends SceneTree

# Esc with nothing else to end opens the pause menu: the world stands still, and
# one can go on, keep the journey, read a record, change the settings or leave.

const OWN = "user://pause_menu_test.cfg"
const AUTO = "user://pause_menu_auto.cfg"
const OLD = "user://pause_menu_auto_before.cfg"

var fails := 0
var main
var gui
var menu
var saver

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func clean():
	for path in [OWN, AUTO, OLD]:
		for file in [path, path + ".new"]: if FileAccess.file_exists(file): DirAccess.remove_absolute(ProjectSettings.globalize_path(file))

func frames(n: int): for i in n: await process_frame

# As the system sends it.
func press(code: int, letter := 0):
	for down in [true, false]:
		var event = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = letter if down else 0
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
	await frames(4)

func captions() -> Array: return menu._buttons.map(func(b): return b.text)
func words() -> String: return "\n".join(menu._column.find_children("*", "Label", true, false).filter(func(l): return l.visible).map(func(l): return l.text))
func focus() -> String:
	var owner = root.gui_get_focus_owner()
	return owner.text if owner is Button else str(owner)

func choose(caption: String):
	for button in menu._buttons:
		if button.text.begins_with(caption):
			button.grab_focus()
			await press(KEY_ENTER)
			return
	check("there is a choice %s" % caption, false, str(captions()))

func start():
	main = current_scene
	main.set_process(false)

func run():
	seed(4)
	saver = root.get_node("SaveManager")
	saver.own_path = OWN; saver.auto_path = AUTO; saver.old_auto_path = OLD
	clean()
	var scene = load("res://world/main.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await frames(12)
	start()
	gui = root.get_node("GameUI")
	menu = gui.pause_menu
	var turns = main._turn_count

	# --- opening and shutting
	for code in [KEY_ESCAPE, KEY_BACKSPACE]:
		var called = OS.get_keycode_string(code)
		await press(code)
		check("%s opens it and the world stands still" % called, menu.is_open and menu.visible and paused and not gui.is_visible)
		check("beginning with going on", focus() == "つづける", focus())
		await press(code)
		check("%s shuts it" % called, not menu.is_open and not menu.visible and not paused)
	await press(KEY_ESCAPE)
	var told = words()
	check("it says where one is and how far", main.area_display_name()[0] in told and "Lv.%d" % main.player.level in told and "道しるべの星 0/3" in told, told)
	check("and that nothing is recorded yet", "まだない" in told)
	check("all the choices are there", captions() == ["つづける", "記録する", "記録を読み込む", "設定", "操作方法", "タイトルへ戻る", "ゲームを終える"], str(captions()))
	check("with nothing to read that one cannot be chosen", menu._buttons[2].disabled)
	await press(KEY_UP)
	check("up from the first is the last", focus() == "ゲームを終える", focus())
	await press(KEY_DOWN)
	await press(KEY_DOWN)
	check("the choice in focus is told of", focus() == "記録する" and "上書き" in menu._note.text, menu._note.text)
	await press(KEY_DOWN)
	check("also why one is refused", focus() == "記録を読み込む" and "ない" in menu._note.text, menu._note.text)
	await press(KEY_ENTER)
	check("which then does nothing", menu.is_open and focus() == "記録を読み込む")
	var stood = main.player.position
	for code in [KEY_I, KEY_K, KEY_J, KEY_O, KEY_H, KEY_Q, KEY_E, KEY_G, KEY_L, KEY_LEFT, KEY_1]: await press(code)
	check("no other key gets through to the game", menu.visible and not gui.is_visible and not gui.is_skill_visible and not gui.help_ui.visible and not gui.settings_ui.visible and not is_instance_valid(main.campaign.modal) and main.player.position == stood)
	await choose("つづける")
	check("going on shuts it", not menu.is_open and not paused)
	check("no turn has passed", main._turn_count == turns)

	# --- what comes first
	await press(KEY_I)
	check("I still opens the bag", gui.is_visible)
	await press(KEY_ESCAPE)
	check("Esc there shuts only the bag", not gui.is_visible and not menu.is_open)
	for walking in ["_is_auto_moving", "_is_resting", "_is_auto_exploring", "_is_path_following"]:
		main.set(walking, true)
		await press(KEY_ESCAPE)
		check("Esc first ends %s" % walking, not main.get(walking) and not menu.is_open and not paused)
	main.start_look_mode()
	await press(KEY_ESCAPE)
	check("and looking around", not main.target_manager.is_active() and not menu.is_open)

	# --- in the middle of a step
	main._is_processing_action = true
	await press(KEY_ESCAPE)
	check("it waits for the step in progress", not menu.is_open and not paused)
	main._is_processing_action = false
	await frames(3)
	check("and then opens", menu.is_open and paused and not menu._buttons[1].disabled)
	menu.shut()
	main._is_processing_action = true
	await press(KEY_ESCAPE)
	gui.show_dialog_menu("試し", ["はい"])
	main._is_processing_action = false
	await frames(4)
	check("not over something that came up meanwhile", not menu.is_open and gui.dialog_menu.visible)
	gui.dialog_menu.hide()
	main._is_processing_action = true
	await press(KEY_ESCAPE)
	await create_timer(menu.PATIENCE / 1000.0 + 0.3).timeout
	check("a step without end does not lock it out", menu.is_open)
	check("but no record is written then", menu._buttons[1].disabled and "いまは" in menu._buttons[1].get_meta("note"))
	menu.shut()
	main._is_processing_action = false
	var hp = main.player.hp
	main.player.hp = 0
	await press(KEY_ESCAPE)
	check("the fallen have no pause", not menu.is_open)
	main.player.hp = hp

	# --- the settings and the help
	await press(KEY_ESCAPE)
	await choose("設定")
	check("the settings open in its place", gui.settings_ui.visible and not menu._frame.visible and paused)
	var volume = gui.settings_ui.master_volume_slider.value
	await press(KEY_LEFT)
	check("and follow the keys", gui.settings_ui.master_volume_slider.value == volume - 1)
	await press(KEY_RIGHT)
	await press(KEY_ESCAPE)
	check("Esc goes back to the menu", not gui.settings_ui.visible and menu._frame.visible and paused and focus() == "設定", focus())
	await choose("操作方法")
	check("so does the help", gui.help_ui.visible and not menu._frame.visible and "ポーズメニュー" in gui.help_ui.rich_label.get_parsed_text())
	for i in 5: await press(KEY_DOWN)
	check("which the arrow keys turn", gui.help_ui.rich_label.get_v_scroll_bar().value > 0)
	gui.help_ui.close_button.pressed.emit()
	await frames(3)
	check("by its button too", not gui.help_ui.visible and menu._frame.visible and focus() == "操作方法", focus())
	await choose("設定")
	gui.settings_ui.close()
	await frames(3)
	check("and again", menu._frame.visible and focus() == "設定")

	# --- keeping the journey
	main.player.gold = 77
	await choose("記録する")
	check("a record is written", saver.read_summary(OWN).get("run_id", 0) == main.run_id and "記録した" in menu._note.text and focus() == "記録する", menu._note.text)
	check("and shown as the latest", "最後の記録" in words() and "自分で保存" in words(), words())
	await press(KEY_ESCAPE)
	var first_run = main.run_id
	main.run_id += 1
	main.player.gold = 5
	await press(KEY_ESCAPE)
	await choose("記録する")
	check("another journey's record is not lost unasked", "別の旅" in words() and focus() == "やめる" and saver.read_summary(OWN).run_id == first_run, words())
	await press(KEY_ENTER)
	check("one can think again", focus() == "記録する" and saver.read_summary(OWN).run_id == first_run)
	await choose("記録する")
	await press(KEY_ESCAPE)
	check("with Esc as well", menu.is_open and focus() == "つづける" and saver.read_summary(OWN).run_id == first_run)
	await choose("記録する")
	await choose("上書きする")
	check("or have it so", saver.read_summary(OWN).run_id == main.run_id and "記録した" in menu._note.text)

	# --- reading a record
	main.run_id = first_run
	main.player.gold = 77
	check("(a record to go back to)", saver.save_game(main.player, main, OWN))
	main.player.gold = 5
	await choose("記録を読み込む")
	check("the records are listed", captions().size() == 2 and "自分で保存" in captions()[0] and captions()[1] == "戻る", str(captions()))
	await press(KEY_ESCAPE)
	check("Esc goes a page back", menu.is_open and "つづける" in captions())
	await choose("記録を読み込む")
	await press(KEY_ENTER)
	check("it says what would be lost", "より後のこと" in words() and focus() == "やめる", words())
	var before = main
	await choose("やり直す")
	for i in 200:
		await process_frame
		if is_instance_valid(current_scene) and current_scene != before and not paused: break
	start()
	check("the journey goes on from the record", main != before and main.player.gold == 77 and main.run_id == first_run, str(main.player.gold))
	check("with the menu shut", not menu.is_open and not menu.visible and not paused)
	await frames(5)
	await press(KEY_ESCAPE)
	check("and it opens there too", menu.is_open and paused)

	# --- leaving
	await choose("ゲームを終える")
	check("without a record of its own the game asks first", "記録しないで終える" in words() and focus() == "やめる", words())
	await press(KEY_ENTER)
	check("back to where one was", focus() == "ゲームを終える", focus())
	saver.autosave_enabled = true
	menu._show_front()
	check("with one it says so", "記録して" in menu._buttons[-2].get_meta("note") and not FileAccess.file_exists(AUTO))
	await choose("タイトルへ戻る")
	for i in 60:
		await process_frame
		if is_instance_valid(current_scene) and current_scene.name == "StartMenu": break
	await frames(3)
	check("leaving keeps the journey", saver.read_summary(AUTO).get("run_id", 0) == first_run)
	check("and shows the title", current_scene.get_script() == load("res://ui/start_menu.gd") and not paused and not menu.is_open and not gui.visible)
	await press(KEY_ESCAPE)
	check("where Esc opens nothing", not menu.is_open)
	clean()
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
