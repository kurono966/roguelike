extends Control

const CURSOR_SOUND = preload("res://assets/sounds/movecursor.mp3")
const GroundShadow = preload("res://actors/ground_shadow.gd")

@onready var content: VBoxContainer = $Content
@onready var menu: VBoxContainer = $Content/Menu
@onready var buttons: Array[Button] = [
	$Content/Menu/QuickStartButton,
	$Content/Menu/CharacterCreateButton,
	$Content/Menu/QuitButton,
]

var _time := 0.0
var _flicker := 1.0
var _leaving := false
var _cursor_player: AudioStreamPlayer
var _ready_for_sound := false
var _floor: ColorRect
var _hero: Node2D
var _records: Array = [] # what can be gone on from, the latest first
var _continue: Button
var _detail: Label # says which record 「つづきから」 would open
var _picker: VBoxContainer


func _ready():
	UiPalette.push_hud_hidden(get_tree())
	_add_floor()
	_add_continue()
	_style_text()
	_style_buttons()
	_cursor_player = AudioStreamPlayer.new()
	_cursor_player.stream = CURSOR_SOUND
	_cursor_player.volume_db = -14.0
	add_child(_cursor_player)

	buttons[0].grab_focus()
	_intro()
	_ready_for_sound = true


func _exit_tree():
	UiPalette.pop_hud_hidden(get_tree())


func _process(delta: float):
	_time += delta
	# Slow, low-amplitude flicker for the torch glow: alive, not flashy.
	_flicker = 0.94 + 0.04 * sin(_time * 1.7) + 0.02 * sin(_time * 4.3 + 1.1)
	queue_redraw()


func _draw():
	var view := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, view), UiPalette.BG)

	# A lantern on the right, on the dungeon's own flagstones (see _add_floor).
	var center := Vector2(view.x * 0.72, view.y * 0.5).snapped(Vector2(4, 4))
	_floor.material.set_shader_parameter("lantern", center)
	_floor.material.set_shader_parameter("radius", minf(view.x, view.y) * 0.56)
	_floor.material.set_shader_parameter("flicker", _flicker)
	_hero.position = center - Vector2(16, 16)
	_hero.modulate = Color(_flicker, _flicker, _flicker)


# The floor, the adventurer on it, and the frame over both.
func _add_floor():
	_floor = ColorRect.new()
	_floor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_floor.set_anchors_preset(Control.PRESET_FULL_RECT)
	var look := ShaderMaterial.new()
	look.shader = preload("res://assets/shaders/title_floor.gdshader")
	_floor.material = look
	add_child(_floor)
	move_child(_floor, 0)
	_hero = Node2D.new()
	_hero.scale = Vector2.ONE
	var glyph := Sprite2D.new()
	glyph.texture = AsciiArtGenerator.create_ascii_sprite("@", Color(1.0, 0.80, 0.50), true)
	glyph.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	glyph.position = Vector2(16, 16)
	GroundShadow.under(glyph)
	_hero.add_child(glyph)
	add_child(_hero)
	move_child(_hero, 1)
	var rim := Control.new()
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rim.set_anchors_preset(Control.PRESET_FULL_RECT)
	rim.draw.connect(_draw_rim.bind(rim))
	add_child(rim)
	move_child(rim, 2)


func _draw_rim(rim: Control):
	# Hairline frame inset from the screen edge.
	var inset := 24.0
	var area := Rect2(Vector2(inset, inset), rim.size - Vector2(inset, inset) * 2.0)
	rim.draw_rect(area, Color(UiPalette.LINE, 0.6), false, 1.0)
	rim.draw_rect(area.grow(-4.0), Color(UiPalette.LINE, 0.25), false, 1.0)
	# Brass at the corners, like the frames in the game.
	for corner in [[area.position, Vector2(1, 1)], [Vector2(area.end.x, area.position.y), Vector2(-1, 1)], [area.end, Vector2(-1, -1)], [Vector2(area.position.x, area.end.y), Vector2(1, -1)]]:
		rim.draw_line(corner[0], corner[0] + Vector2(28 * corner[1].x, 0), Color(UiPalette.ACCENT, 0.6), 1.0)
		rim.draw_line(corner[0], corner[0] + Vector2(0, 28 * corner[1].y), Color(UiPalette.ACCENT, 0.6), 1.0)


func _style_text():
	var eyebrow: Label = $Content/Eyebrow
	UiPalette.style_heading(eyebrow, eyebrow.text, 13)
	eyebrow.add_theme_color_override("font_color", UiPalette.TEXT_DIM)

	var title: Label = $Content/TitleLabel
	# Not the project's name, which also says where the saves are kept.
	get_window().title = title.text
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", UiPalette.TEXT)
	var title_font := FontVariation.new()
	title_font.base_font = get_theme_default_font()
	title_font.spacing_glyph = 3
	title.add_theme_font_override("font", title_font)

	var subtitle: Label = $Content/Subtitle
	subtitle.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	subtitle.add_theme_font_size_override("font_size", 16)

	var rule: ColorRect = $Content/Rule
	rule.color = UiPalette.ACCENT
	# A little air between subtitle and rule.
	rule.get_parent().add_theme_constant_override("separation", 0)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 20)
	content.add_child(gap)
	content.move_child(gap, rule.get_index())

	var footer: Label = $Footer
	footer.add_theme_color_override("font_color", UiPalette.TEXT_FAINT)
	footer.add_theme_font_size_override("font_size", 13)


# 「つづきから」 comes first when there is something to go on with.
func _add_continue():
	var saver = get_node_or_null("/root/SaveManager")
	_records = saver.records() if saver else []
	if _records.is_empty(): return
	_continue = Button.new()
	_continue.text = "つづきから"
	_continue.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_continue.custom_minimum_size = buttons[0].custom_minimum_size
	_continue.pressed.connect(_on_continue_pressed)
	menu.add_child(_continue)
	menu.move_child(_continue, 0)
	_detail = Label.new()
	_detail.add_theme_font_size_override("font_size", 13)
	_detail.add_theme_color_override("font_color", UiPalette.TEXT_FAINT)
	_detail.text = "　 %s" % saver.describe(_records[0])[0]
	menu.add_child(_detail)
	menu.move_child(_detail, 1)
	buttons.push_front(_continue)


func _on_continue_pressed():
	if _records.size() == 1: _resume(_records[0].path)
	else: _show_records()


func _show_records():
	if _leaving or _picker: return
	menu.hide()
	_picker = VBoxContainer.new()
	_picker.add_theme_constant_override("separation", 6)
	content.add_child(_picker)
	var added: Array[Button] = []
	for record in _records:
		var lines = get_node("/root/SaveManager").describe(record)
		var b := Button.new()
		b.text = "%s\n%s" % lines
		b.pressed.connect(_resume.bind(record.path))
		added.append(b)
	var back := Button.new()
	back.text = "戻る"
	back.pressed.connect(_hide_records)
	added.append(back)
	for b in added:
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_picker.add_child(b)
		_dress(b, 16)
	added[0].grab_focus()


func _hide_records():
	if _picker == null: return
	_picker.queue_free()
	_picker = null
	menu.show()
	_continue.grab_focus()


func _unhandled_input(event):
	if _picker and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_hide_records()


func _resume(path: String):
	_leave(func():
		get_node("/root/GameState").resume_path = path
		get_node("/root/SaveManager").begin_journey()
		get_tree().change_scene_to_file("res://world/main.tscn"))


func _style_buttons():
	for b in buttons: _dress(b, 22)


func _dress(b: Button, size: int):
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.content_margin_left = 16
	normal.content_margin_right = 16
	var active := StyleBoxFlat.new()
	active.bg_color = Color(UiPalette.ACCENT, 0.06)
	active.border_width_left = 2
	active.border_color = UiPalette.ACCENT
	active.content_margin_left = 22
	active.content_margin_right = 16
	var empty := StyleBoxEmpty.new()

	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", active)
	b.add_theme_stylebox_override("pressed", active)
	b.add_theme_stylebox_override("hover_pressed", active)
	b.add_theme_stylebox_override("focus", empty)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	b.add_theme_color_override("font_hover_color", UiPalette.TEXT)
	b.add_theme_color_override("font_focus_color", UiPalette.TEXT)
	b.add_theme_color_override("font_pressed_color", UiPalette.ACCENT)
	b.add_theme_color_override("font_hover_pressed_color", UiPalette.ACCENT)
	b.mouse_entered.connect(b.grab_focus)
	b.focus_entered.connect(_on_button_focus.bind(b))
	b.focus_exited.connect(_on_button_unfocus.bind(b))


func _on_button_focus(b: Button):
	# Focused item uses the same marker as hover, so keyboard and mouse read alike.
	b.add_theme_stylebox_override("normal", b.get_theme_stylebox("hover"))
	b.add_theme_color_override("font_color", UiPalette.TEXT)
	if _ready_for_sound and _cursor_player:
		_cursor_player.play()


func _on_button_unfocus(b: Button):
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.content_margin_left = 16
	normal.content_margin_right = 16
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_color_override("font_color", UiPalette.TEXT_DIM)


func _intro():
	modulate.a = 0.0
	content.position.y += 12
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "modulate:a", 1.0, 0.9)
	tw.tween_property(content, "position:y", content.position.y - 12, 1.1)


func _leave(callback: Callable):
	if _leaving:
		return
	_leaving = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "modulate:a", 0.0, 0.35)
	tw.tween_callback(callback)


func _go_to_creation(detailed: bool):
	var gs = get_node_or_null("/root/GameState")
	if gs:
		gs.detailed_character_creation = detailed
	if get_tree():
		get_tree().change_scene_to_file("res://ui/character_creation.tscn")


func _on_quick_start_pressed():
	_leave(_go_to_creation.bind(false))


func _on_character_create_pressed():
	_leave(_go_to_creation.bind(true))


func _on_quit_pressed():
	_leave(func(): get_tree().quit())
