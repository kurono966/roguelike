extends Control

# The menu Esc opens when there is nothing else for it to end. The world stands
# still behind it: go on, keep the journey or go back to a record of it, the
# settings, how to play, or leave.

const InputManager = preload("res://autoloads/input_manager.gd")
const WIDTH := 500.0
const PATIENCE := 2000 # ms a step in progress gets to finish before it opens all the same

var is_open := false # also while the settings or the help lie over it
var _main
var _asked := false # waiting for the step in progress
var _away: Control # the screen opened from here, until that is shut again
var _on_front := true # false on the pages behind the first
var _frame: PanelContainer
var _column: VBoxContainer
var _note: Label
var _buttons: Array[Button] = []

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()
	var dim = ColorRect.new()
	dim.color = UiPalette.DIM
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_frame = PanelContainer.new()
	_frame.add_theme_stylebox_override("panel", UiPalette.modal_style(28))
	center.add_child(_frame)

# Half a step is no place to stop, nor to write a record of.
func open(main):
	if is_open or _asked: return
	_asked = true
	var since = Time.get_ticks_msec()
	while is_instance_valid(main) and not main.is_at_rest() and Time.get_ticks_msec() - since < PATIENCE:
		await get_tree().process_frame
	_asked = false
	# Something else may have come up meanwhile: a level gained, a death, a talk.
	if not is_instance_valid(main) or not main.is_inside_tree() or get_tree().paused or main.player.hp <= 0 or get_parent()._modal_open(): return
	_main = main
	is_open = true
	get_tree().paused = true
	get_parent().hide_tooltip()
	show()
	_show_front()

func shut():
	if not is_open: return
	is_open = false
	_away = null
	hide()
	get_tree().paused = false

func _input(event):
	if not is_open or _away: return
	if event.is_action_pressed("ui_cancel"):
		if _on_front: shut()
		else: _show_front()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed:
		# Moving about and choosing is left to the buttons; no other key reaches the game.
		for action in ["ui_up", "ui_down", "ui_accept", "ui_focus_next", "ui_focus_prev", "toggle_fullscreen"]:
			if event.is_action(action): return
		get_viewport().set_input_as_handled()

# --- pages

func _show_front(chosen := "つづける"):
	_begin_page("PAUSE")
	_on_front = true
	var saver = _saver()
	var now: Dictionary = saver._summarize(_main.player, _main, get_node_or_null("/root/GameState"))
	_add_text(now.place, 26, UiPalette.TEXT)
	_add_text("%s　　%s" % [saver.who(now), saver.progress(now)], 15, UiPalette.TEXT_DIM)
	var last = _last_record()
	_add_text("最後の記録：%s（%s）" % [saver.when(last.summary), last.kind] if not last.is_empty() else "この旅の記録は、まだない", 14, UiPalette.TEXT_DIM)
	_add_rule()
	_add_option("つづける", "旅に戻る。", shut, InputManager.cancel_key())
	var keep = _add_option("記録する", "いまの旅を記録する。自分で保存した記録は1つだけで、前のものに上書きする。", _keep, "F5")
	var records = saver.records()
	var read = _add_option("記録を読み込む", "記録を選んで、そこからやり直す。", _show_records)
	_add_option("設定", "音量を変える。", _visit.bind("settings_ui"), "O")
	_add_option("操作方法", "キーの一覧と、遊び方の説明。", _visit.bind("help_ui"), "H")
	var parting = "ここまでの旅を記録して、" if _keeps_itself() else "記録していない分は残らない。"
	_add_option("タイトルへ戻る", parting + "タイトル画面に戻る。", _leave.bind(false))
	if not OS.has_feature("web"): _add_option("ゲームを終える", parting + "ゲームを閉じる。", _leave.bind(true))
	if not _main.is_at_rest(): _refuse(keep, "いまは記録できない。行動が終わってから、もう一度開く。")
	if records.is_empty(): _refuse(read, "読み込める記録がない。")
	_end_page(chosen)

func _show_records():
	_begin_page("LOAD")
	_add_text("どの記録からやり直す？", 20, UiPalette.TEXT)
	_add_rule()
	for record in _saver().records():
		var button = _add_option("%s\n%s" % _saver().describe(record), "", _ask_to_read.bind(record))
		button.custom_minimum_size.y = 60
	_add_option("戻る", "", _show_front.bind("記録を読み込む"))
	_end_page()

func _ask_to_read(record: Dictionary):
	var last = _last_record()
	var lost = "いまの旅は、%s" % ("%s の記録より後のことが失われる。" % _saver().when(last.summary) if not last.is_empty() else "まだ記録がないので、すべて失われる。")
	_ask("この記録からやり直す？", "%s\n%s\n\n%s" % (_saver().describe(record) + [lost]), "やり直す", _read.bind(record.path), "記録を読み込む")

func _ask(title: String, words: String, yes: String, action: Callable, from: String):
	_begin_page("CONFIRM")
	_add_text(title, 20, UiPalette.TEXT)
	_add_text(words, 15, UiPalette.TEXT_DIM)
	_add_rule()
	_add_option(yes, "", action)
	_add_option("やめる", "", _show_front.bind(from))
	_end_page("やめる")

# --- what the choices do

func _keep():
	var saver = _saver()
	var there = saver.read_summary(saver.own_path) if saver.save_exists(saver.own_path) else {}
	if not there.is_empty() and int(there.get("run_id", 0)) != _main.run_id:
		_ask("別の旅の記録に上書きする？", "%s\n%s\n\n自分で保存した記録は1つだけ。上書きすると、上の記録は失われる。" % saver.describe({"kind": "自分で保存", "summary": there}), "上書きする", _write, "記録する")
	else: _write()

func _write():
	var kept = _saver().save_game(_main.player, _main, _saver().own_path)
	_show_front("記録する")
	_note.text = "ここまでの旅を記録した。" if kept else "記録できなかった。"
	_note.add_theme_color_override("font_color", UiPalette.GOOD if kept else UiPalette.BAD)

func _read(path: String):
	get_node("/root/GameState").resume_path = path
	_go_to("res://world/main.tscn")

# The settings and the help lie over this menu and give way to it again.
func _visit(screen_name: String):
	_away = get_parent().get(screen_name)
	var from = "設定" if screen_name == "settings_ui" else "操作方法"
	_frame.hide()
	_away.open()
	_away.visibility_changed.connect(_come_back.bind(from), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	if screen_name == "settings_ui": _away.master_volume_slider.grab_focus()

func _come_back(from: String):
	if not is_open: return
	_away = null
	_show_front(from)

func _leave(quitting: bool):
	if _keeps_itself() and _saver().autosave(_main): _part(quitting)
	else: _ask("記録しないで%s？" % ("終える" if quitting else "タイトルへ戻る"), "最後の記録より後のことは失われる。", "終える" if quitting else "タイトルへ戻る", _part.bind(quitting), "ゲームを終える" if quitting else "タイトルへ戻る")

func _part(quitting: bool):
	if quitting: get_tree().quit()
	else: _go_to("res://ui/start_menu.tscn")

func _go_to(scene: String):
	shut()
	get_tree().change_scene_to_file(scene)

# --- pieces

func _saver(): return get_node("/root/SaveManager")

# Leaving writes a record by itself, as closing the window does.
func _keeps_itself() -> bool: return _saver().autosave_enabled and _main.is_at_rest()

# The latest record of this very journey; {} if there is none.
func _last_record() -> Dictionary:
	for record in _saver().records():
		if int(record.summary.get("run_id", 0)) == _main.run_id: return record
	return {}

func _begin_page(heading: String):
	if _column:
		_column.hide() # so that the frame no longer makes room for it
		_column.queue_free()
	_on_front = false
	_buttons.clear()
	_column = VBoxContainer.new()
	_column.custom_minimum_size.x = WIDTH
	_column.add_theme_constant_override("separation", 6)
	_frame.add_child(_column)
	var eyebrow = Label.new()
	UiPalette.style_heading(eyebrow, heading, 12)
	eyebrow.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	_column.add_child(eyebrow)
	_note = _add_text("", 14, UiPalette.TEXT_DIM)
	_note.custom_minimum_size.y = 44 # two lines, so that the frame keeps its size

func _end_page(chosen := ""):
	_note.visible = _on_front
	_column.move_child(_note, -1)
	_frame.show()
	var first = _buttons[0]
	for i in _buttons.size():
		var button = _buttons[i]
		button.focus_neighbor_top = button.get_path_to(_buttons[i - 1])
		button.focus_previous = button.focus_neighbor_top
		button.focus_neighbor_bottom = button.get_path_to(_buttons[(i + 1) % _buttons.size()])
		button.focus_next = button.focus_neighbor_bottom
		if button.text == chosen: first = button
	first.grab_focus()

func _add_text(text: String, size: int, color: Color) -> Label:
	var label = Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = WIDTH
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	_column.add_child(label)
	return label

func _add_rule():
	var rule = ColorRect.new()
	rule.color = UiPalette.LINE_SOFT
	rule.custom_minimum_size.y = 1
	var space = MarginContainer.new()
	space.add_theme_constant_override("margin_top", 6)
	space.add_theme_constant_override("margin_bottom", 6)
	space.add_child(rule)
	_column.add_child(space)

# `note` is told below while the choice is in focus, `key` does the same in play.
func _add_option(text: String, note: String, action: Callable, key := "") -> Button:
	var button = Button.new()
	button.text = text
	button.custom_minimum_size.y = 38
	button.add_theme_font_size_override("font_size", 17 if note != "" else 15)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UiPalette.style_option(button)
	button.set_meta("note", note)
	button.focus_entered.connect(_tell.bind(button))
	button.pressed.connect(action)
	_column.add_child(button)
	_buttons.append(button)
	if key != "":
		var hint = Label.new()
		hint.text = key
		hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hint.add_theme_font_size_override("font_size", 13)
		hint.add_theme_color_override("font_color", UiPalette.TEXT_FAINT)
		button.add_child(hint)
		hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hint.offset_right = -14
	return button

# It stays in the list and says why it cannot be chosen now.
func _refuse(button: Button, why: String):
	button.disabled = true
	button.set_meta("note", why)

func _tell(button: Button):
	_note.text = button.get_meta("note")
	_note.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
