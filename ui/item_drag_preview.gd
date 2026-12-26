extends Control

# What follows the mouse while an item is dragged: the item as it will land,
# turned by `turns` quarter turns (R or the mouse wheel during the drag). A note
# above it says that it can be turned, and when doing so would make a link here.

var item: BaseItem
var cell_size := 32
var turns := 0
var _shown: BaseItem
var _held := -1 # the shape cell under the mouse, or -1 to hang from the corner
var note: Label

func setup(source: BaseItem, cs: int, held := -1):
	item = source
	_held = held
	cell_size = cs
	mouse_filter = MOUSE_FILTER_IGNORE
	if item.can_turn(): _add_note()
	set_turns(0)

func set_turns(value: int):
	turns = posmod(value, 4)
	_shown = ConnectorRules.rotated_copy(item, turns)
	size = Vector2(_shown.get_width(), _shown.get_height()) * cell_size
	if note: note.position = _corner() - Vector2(0, note.get_combined_minimum_size().y + cell_size * 0.25)
	queue_redraw()

func _add_note():
	note = Label.new()
	note.add_theme_font_size_override("font_size", 13)
	note.mouse_filter = MOUSE_FILTER_IGNORE
	note.z_index = 121
	add_child(note)
	promise_link(false)

# `yes`: nothing links here as it is held now, but something would if turned.
func promise_link(yes: bool):
	if note == null: return
	var keys = "R / ホイール" if _held >= 0 else "R"
	note.text = "回すと接続（%s）" % keys if yes else keys + "で回す"
	note.add_theme_color_override("font_color", UiPalette.GOOD if yes else UiPalette.TEXT)
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.05, 0.88)
	style.border_color = UiPalette.GOOD if yes else UiPalette.TEXT_DIM
	style.set_border_width_all(1)
	style.set_content_margin_all(4)
	note.add_theme_stylebox_override("normal", style)
	note.reset_size()

# Where the item's own corner is drawn.
func _corner() -> Vector2:
	return -(Vector2(_shown.shape[_held]) + Vector2(0.5, 0.5)) * cell_size if _held >= 0 else Vector2.ZERO

func _draw():
	if _shown == null: return
	draw_set_transform(_corner())
	ItemArt.draw_body(self, _shown, cell_size, 0.72)
	ItemArt.draw_ports(self, _shown, cell_size, {}, Vector2i.ZERO, 0.9)
