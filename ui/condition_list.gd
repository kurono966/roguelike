extends VBoxContainer

# The rows under the STATUS panel's numbers: one per active effect, with its
# icon, name, what it does and how long it lasts. Empty when nothing is active.
# Rows are rebuilt only when something changed, and nothing here moves or blinks.

signal rows_changed

const FONT_SIZE = 14

var _shown := ""

func _ready():
	name = "ConditionList"
	add_theme_constant_override("separation", 3)
	visible = false

func set_conditions(conditions: Array):
	var signature = str(conditions)
	if signature == _shown: return
	_shown = signature
	for child in get_children():
		remove_child(child)
		child.queue_free()
	visible = not conditions.is_empty()
	if visible:
		var line = ColorRect.new()
		line.color = Color(0.21, 0.2, 0.19, 0.6)
		line.custom_minimum_size = Vector2(0, 1)
		add_child(line)
		var gap = Control.new()
		gap.custom_minimum_size = Vector2(0, 2)
		add_child(gap)
	for condition in conditions: add_child(_row(condition))
	rows_changed.emit()

func _row(condition: Dictionary) -> Control:
	var color = Conditions.color_of(condition.kind)
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.tooltip_text = "%s%s\n%s" % [condition.name, "（あと%dターン）" % condition.turns if condition.turns >= 0 else "", condition.detail]
	row.set_meta("condition", condition.id)
	var icon = TextureRect.new()
	icon.texture = Conditions.icon_texture(condition.icon, color)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	row.add_child(_label(condition.name, color))
	var effect = _label(condition.short, UiPalette.TEXT_DIM)
	effect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(effect)
	if condition.turns >= 0: row.add_child(_label("あと%d" % condition.turns, UiPalette.TEXT))
	return row

func _label(text: String, color: Color) -> Label:
	var label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
