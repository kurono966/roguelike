extends Control

# The nameless star is given its name. The world is held still and dark; the
# player writes a name, is asked once more, and the star answers. Nothing has
# happened until the last words have been read (`named`): going back at any
# point before the second yes leaves everything as it was (`left`).

signal named(star_name: String)
signal left

const NamedStars = preload("res://world/named_stars.gd")
const LINES := ["――%s。", "星は、はじめて返事をした。", "引き寄せられていた星が、ひとつずつ昇っていく。"]
const DARK := Color(0.008, 0.008, 0.016)
const WIDTH := 460.0
const AFTER_WRITING := 200 # ms in which an Enter still belongs to the Japanese input just settled
const RISING := 34
enum {WRITING, ASKING, ANSWERED}

var stage := WRITING
var star_name := ""
var field: LineEdit
var decide: Button
var pace := 1.0 # 0 in tests: no waiting
var step := -1  # which of LINES was said last

var _column: VBoxContainer
var _count: Label
var _said: Array[Label] = []
var _hint: Label
var _look: Texture2D
var _warmth := 0.0  # how far the star has lit up again
var _risen := -1.0  # seconds since the others began to rise
var _said_at := 0
var _composed_at := -100000
var _was_composing := false
var _silenced := []

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_look = AsciiArtGenerator.create_ascii_sprite("U", Color("ffb77a").lightened(0.25), false)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_silence_the_rest()
	var center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 96 # the star is above
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_column = VBoxContainer.new()
	_column.custom_minimum_size = Vector2(WIDTH, 230)
	_column.add_theme_constant_override("separation", 12)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_column)
	_show_writing()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.9 * pace)

# Every other screen listens while the world is paused (L, I, K, @ ...); not now.
func _silence_the_rest():
	for screen in ["GameUI", "LogUI", "PlayerUi"]:
		var node = get_node_or_null("/root/" + screen)
		if node: _silenced.append([node, node.process_mode])
	for entry in _silenced: entry[0].process_mode = Node.PROCESS_MODE_DISABLED

func _exit_tree():
	for entry in _silenced: if is_instance_valid(entry[0]): entry[0].process_mode = entry[1]
	_silenced.clear()

# ----------------------------------------------------------------- the pages

func _clear():
	for child in _column.get_children():
		_column.remove_child(child)
		child.queue_free()

func _show_writing():
	stage = WRITING
	_clear()
	_words("この星には、まだ名前がない。", 24, UiPalette.TEXT)
	field = LineEdit.new()
	field.max_length = NamedStars.LONGEST
	field.text = star_name
	field.keep_editing_on_text_submit = true
	field.context_menu_enabled = false
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.custom_minimum_size.y = 50
	field.add_theme_font_size_override("font_size", 26)
	field.add_theme_color_override("font_color", UiPalette.TEXT)
	for state in ["normal", "focus"]:
		var line = StyleBoxFlat.new()
		line.bg_color = Color(1, 1, 1, 0.03)
		line.border_width_bottom = 1
		line.border_color = UiPalette.ACCENT if state == "focus" else UiPalette.TEXT_FAINT
		field.add_theme_stylebox_override(state, line)
	field.text_changed.connect(func(_text): _weigh())
	field.focus_entered.connect(func(): if not field.is_editing(): field.edit())
	_column.add_child(field)
	_count = _words("", 13, UiPalette.TEXT_DIM)
	decide = _option("この名前で呼ぶ", _ask)
	_option("まだ考える", leave)
	_weigh()
	field.grab_focus()
	field.caret_column = field.text.length()

func _weigh():
	var name = NamedStars.clean(field.text)
	decide.disabled = name == ""
	decide.focus_mode = Control.FOCUS_NONE if decide.disabled else Control.FOCUS_ALL
	_count.text = "%d / %d文字" % [name.length(), NamedStars.LONGEST]

func _ask():
	if field.has_ime_text(): field.apply_ime()
	star_name = NamedStars.clean(field.text)
	if stage != WRITING or star_name == "": return
	stage = ASKING
	_clear()
	_words("この星を「%s」と呼ぶ。" % star_name, 24, UiPalette.TEXT)
	_words("この旅のあいだ、名前は変えられない。", 15, UiPalette.TEXT_DIM)
	_option("そう呼ぶ", _answer)
	_option("もう一度考える", _show_writing).grab_focus() # a hurried second Enter decides nothing

func _answer():
	if stage != ASKING: return
	stage = ANSWERED
	_clear()
	_said.clear()
	for i in LINES.size():
		var label = _words(LINES[i] % star_name if i == 0 else LINES[i], 32 if i == 0 else 20, UiPalette.TEXT)
		label.modulate.a = 0.0
		_said.append(label)
	_hint = _words("Enter / クリック", 12, UiPalette.TEXT_DIM)
	_hint.modulate.a = 0.0
	step = -1
	_say_next()

func _say_next():
	step += 1
	_said_at = Time.get_ticks_msec()
	if step >= LINES.size():
		stage = -1
		var out = create_tween()
		out.tween_property(self, "modulate:a", 0.0, 1.0 * pace)
		out.tween_callback(func(): named.emit(star_name))
		return
	_hint.modulate.a = 0.0
	var words = create_tween()
	words.tween_property(_said[step], "modulate:a", 1.0, 1.2 * pace)
	words.tween_property(_hint, "modulate:a", 0.7, 0.4 * pace)
	if step == 1: create_tween().tween_property(self, "_warmth", 1.0, 2.4 * pace)
	if step == 2: _risen = 0.0

func leave():
	if stage == WRITING or stage == ASKING: left.emit()

# ------------------------------------------------------------------ the keys

# Letters are being turned into others, or were until just now. The Enter that
# settles them, or the Esc that takes them back, is not meant for the page.
func is_composing() -> bool:
	return (is_instance_valid(field) and field.has_ime_text()) or Time.get_ticks_msec() - _composed_at < AFTER_WRITING

func _notification(what):
	if what == MainLoop.NOTIFICATION_OS_IME_UPDATE: _watch_composing()

func _watch_composing():
	var now = is_instance_valid(field) and stage == WRITING and (field.has_ime_text() or (DisplayServer.has_feature(DisplayServer.FEATURE_IME) and DisplayServer.ime_get_text() != ""))
	if now or _was_composing: _composed_at = Time.get_ticks_msec()
	_was_composing = now

func _process(delta):
	if stage == WRITING and _was_composing: _watch_composing()
	if _risen >= 0.0: _risen += delta
	queue_redraw()

func _input(event):
	if stage == ANSWERED:
		if event is InputEventKey or event is InputEventMouseButton: get_viewport().set_input_as_handled()
		var on = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT or event is InputEventKey and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]
		if on and event.pressed and not event.is_echo() and Time.get_ticks_msec() - _said_at >= 900 * pace: _say_next()
		return
	if not event is InputEventKey or not event.pressed: return
	if stage < 0:
		get_viewport().set_input_as_handled()
		return
	var writing = stage == WRITING and field.has_focus()
	if event.keycode == KEY_ESCAPE:
		if writing and is_composing(): return
		get_viewport().set_input_as_handled()
		if event.is_echo(): return
		if stage == ASKING: _show_writing()
		else: leave()
	elif writing and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		# In the field Enter only ever leads on to the choice, never makes it.
		get_viewport().set_input_as_handled()
		if not event.is_echo() and not is_composing() and not decide.disabled: decide.grab_focus()

# ----------------------------------------------------------------- the looks

func _words(text: String, size: int, color: Color) -> Label:
	var label = Label.new()
	label.text = text
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	_column.add_child(label)
	return label

func _option(text: String, action: Callable) -> Button:
	var button = Button.new()
	button.text = text
	button.custom_minimum_size.y = 38
	button.add_theme_font_size_override("font_size", 17)
	UiPalette.style_option(button)
	if stage == WRITING: button.mouse_entered.disconnect(button.grab_focus) # a resting mouse does not take the pen away
	button.pressed.connect(action)
	_column.add_child(button)
	return button

func _draw():
	draw_rect(Rect2(Vector2.ZERO, size), DARK)
	# The others, one after another, slowly.
	if _risen >= 0.0:
		for i in RISING:
			var since = _risen - i * 0.45
			if since <= 0.0: break
			var x = fposmod(i * 0.618034 + 0.13, 1.0) * size.x
			var y = size.y - since * (26.0 + fposmod(i * 0.37, 1.0) * 16.0)
			if y < -4.0: continue
			var light = minf(1.0, since / 2.0) * clampf(y / (size.y * 0.25), 0.0, 1.0) * 0.75
			draw_rect(Rect2(Vector2(x, y).round(), Vector2.ONE * (3 if i % 4 == 0 else 2)), Color(1.0, 0.95, 0.8, light))
	var side = 96.0
	var middle = Vector2(size.x / 2.0, size.y / 2.0 - 124.0)
	for ring in 14: draw_circle(middle, 118.0 - ring * 7.0, Color(1.0, 0.85, 0.6, 0.012 * _warmth))
	draw_texture_rect(_look, Rect2((middle - Vector2.ONE * side / 2.0).round(), Vector2.ONE * side), false, Color(0.46, 0.48, 0.56).lerp(Color.WHITE, _warmth))
