class_name AreaTitle
extends Node

# Arriving somewhere: the view comes up out of black and the place's name
# settles in the middle of the screen for a moment, then fades. Purely visual
# and never blocks input or the turn order. The veil lives in the world canvas
# (under the HUD, which stays readable); the name sits on its own layer.

const VEIL_SECONDS := 0.55
const HOLD_SECONDS := 1.5
const NAME_FADE_IN := 0.35
const NAME_FADE_OUT := 0.9

var main: Node2D
var _veil: _Veil
var _layer: CanvasLayer
var _box: VBoxContainer
var _kicker: Label
var _name: Label
var _rule: ColorRect
var _tween: Tween
var _veil_tween: Tween
var last_title := "" # for tests and for not repeating the same card

func setup(owner_main: Node2D):
	main = owner_main
	name = "AreaTitle"
	_veil = _Veil.new()
	_veil.z_index = 4000
	_veil.z_as_relative = false
	_veil.light_mask = 0
	var mat = CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_veil.material = mat
	_veil.visible = false
	main.add_child(_veil)

	_layer = CanvasLayer.new()
	_layer.layer = 2 # over the map and the status panels, under the log and menus
	add_child(_layer)
	var root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(root)
	_box = VBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_box.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_box.anchor_top = 0.18
	_box.anchor_bottom = 0.18
	_box.add_theme_constant_override("separation", 6)
	root.add_child(_box)
	_kicker = Label.new()
	_kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiPalette.style_heading(_kicker, "", 13)
	_box.add_child(_kicker)
	_name = Label.new()
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.add_theme_font_size_override("font_size", 34)
	_name.add_theme_color_override("font_color", UiPalette.TEXT)
	_name.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_name.add_theme_constant_override("shadow_offset_x", 0)
	_name.add_theme_constant_override("shadow_offset_y", 2)
	_name.add_theme_constant_override("shadow_outline_size", 6)
	_box.add_child(_name)
	var rule_holder = CenterContainer.new()
	rule_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(rule_holder)
	_rule = ColorRect.new()
	_rule.color = UiPalette.ACCENT
	_rule.custom_minimum_size = Vector2(48, 1)
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule_holder.add_child(_rule)
	_box.modulate.a = 0.0

# title: the place's name; kicker: a small line above it (floor, region).
# veil: whether the view should come up out of black (false for a name only).
func announce(title: String, kicker: String = "", veil: bool = true):
	if veil: fade_in_view()
	if _tween and _tween.is_valid(): _tween.kill()
	if title == "":
		# Somewhere without a name (the world map): let any old card go.
		_tween = create_tween()
		_tween.tween_property(_box, "modulate:a", 0.0, 0.25)
		return
	last_title = title
	_kicker.text = kicker
	_kicker.visible = kicker != ""
	_name.text = title
	_box.modulate.a = 0.0
	_rule.custom_minimum_size.x = 24
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(_box, "modulate:a", 1.0, NAME_FADE_IN).set_delay(VEIL_SECONDS * 0.45)
	_tween.tween_property(_rule, "custom_minimum_size:x", 72.0, NAME_FADE_IN + 0.4).set_delay(VEIL_SECONDS * 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.chain().tween_property(_box, "modulate:a", 0.0, NAME_FADE_OUT).set_delay(HOLD_SECONDS)

func fade_in_view():
	if _veil_tween and _veil_tween.is_valid(): _veil_tween.kill()
	_veil.visible = true
	_veil.modulate.a = 1.0
	_veil.queue_redraw()
	_veil_tween = create_tween()
	_veil_tween.tween_property(_veil, "modulate:a", 0.0, VEIL_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_veil_tween.tween_callback(func(): _veil.visible = false)

# Clear the card and the veil at once (death, menus that pause the game).
func dismiss():
	if _tween and _tween.is_valid(): _tween.kill()
	if _veil_tween and _veil_tween.is_valid(): _veil_tween.kill()
	_box.modulate.a = 0.0
	_veil.visible = false

func is_showing() -> bool:
	return _box.modulate.a > 0.01 or _veil.visible

# A black sheet that always covers the camera's view.
class _Veil extends Node2D:
	func _process(_delta):
		if visible: queue_redraw()
	func _draw():
		var vp = get_viewport()
		if vp == null: return
		var cam = vp.get_camera_2d()
		var size = vp.get_visible_rect().size
		var center = Vector2.ZERO
		var zoom = Vector2.ONE
		if cam:
			center = cam.get_screen_center_position()
			zoom = cam.zoom
		var half = size / zoom / 2.0 + Vector2(64, 64)
		draw_rect(Rect2(center - half, half * 2.0), Color(0.012, 0.012, 0.016))
