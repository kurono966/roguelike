class_name PixelSpriteEditor
extends Control

## In-game pixel editor for the player's look.
## Left button paints with the current tool, right button erases,
## Ctrl+Z undoes, Esc cancels. Resolution is selectable (16-64), presets
## can be loaded, and drawings can be kept in a named library.
## Emits `closed(saved)` when it goes away.

signal closed(saved: bool)

enum Tool { PEN, ERASER, FILL, PICKER }

const InputManager = preload("res://autoloads/input_manager.gd")
const CANVAS_PX := 448 # On-screen side of the drawing area.
const UNDO_LIMIT := 60
const THUMB := 52
const PALETTE := [
	Color(0.23, 0.13, 0.20), Color(0.10, 0.10, 0.12), Color(0.36, 0.36, 0.40), Color(0.68, 0.68, 0.70), Color(0.97, 0.96, 0.98),
	Color(1.0, 0.89, 0.80), Color(0.96, 0.74, 0.68), Color(0.93, 0.78, 0.62), Color(0.72, 0.52, 0.38), Color(0.45, 0.30, 0.18),
	Color(1.0, 0.62, 0.66), Color(1.0, 0.58, 0.76), Color(0.98, 0.32, 0.45), Color(0.78, 0.26, 0.24), Color(1.0, 0.66, 0.32),
	Color(1.0, 0.86, 0.40), Color(0.62, 0.48, 0.24), Color(0.36, 0.78, 0.46), Color(0.22, 0.40, 0.30), Color(0.50, 0.88, 0.80),
	Color(0.55, 0.78, 1.0), Color(0.32, 0.44, 0.62), Color(0.62, 0.40, 0.92), Color(0.58, 0.44, 0.82), Color(0.80, 0.50, 0.68),
]

var image: Image
var current_color: Color = PALETTE[21]
var tool: Tool = Tool.PEN
var mirror := false
var cell := 28 # On-screen pixels per painted pixel; follows the resolution.

var _undo: Array[Image] = []
var _canvas: PixelCanvas
var _previews: Array[TextureRect] = []
var _tool_buttons := {}
var _color_picker: ColorPickerButton
var _current_swatch: ColorRect
var _mirror_check: CheckBox
var _size_option: OptionButton
var _status: Label
var _name_edit: LineEdit
var _library_grid: GridContainer
var _library_empty: Label
var _delete_button: Button

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var existing := PlayerAppearance.load_image()
	image = existing if existing != null else PlayerAppearance.make_template()
	_build_ui()
	_refresh()
	_rebuild_library()

func get_resolution() -> int:
	return image.get_width()

# ---------------------------------------------------------------- editing

func paint_at(at: Vector2i, erase: bool) -> void:
	if not _in_bounds(at):
		return
	var effective := Tool.ERASER if erase else tool
	match effective:
		Tool.PEN:
			_set_pixel_mirrored(at, current_color)
		Tool.ERASER:
			_set_pixel_mirrored(at, Color(0, 0, 0, 0))
		Tool.FILL:
			_flood_fill(at, current_color)
			if mirror:
				_flood_fill(_mirror_cell(at), current_color)
		Tool.PICKER:
			var picked := image.get_pixelv(at)
			if picked.a > 0.0:
				set_color(picked)
				set_tool(Tool.PEN)
	_refresh()

func begin_stroke() -> void:
	_undo.append(image.duplicate() as Image)
	if _undo.size() > UNDO_LIMIT:
		_undo.pop_front()

func undo() -> void:
	if _undo.is_empty():
		return
	image = _undo.pop_back()
	_refresh()

## Replace the whole drawing (preset, saved drawing, resolution change); undoable.
func load_drawing(img: Image) -> void:
	begin_stroke()
	image = img.duplicate() as Image
	image.convert(Image.FORMAT_RGBA8)
	_refresh()

## Resample the drawing to another canvas size. Enlarging keeps every pixel
## sharp (each one becomes a block); shrinking merges pixels.
func set_resolution(side: int) -> void:
	if side == get_resolution():
		return
	var resized := image.duplicate() as Image
	resized.resize(side, side, Image.INTERPOLATE_NEAREST)
	load_drawing(resized)

func set_tool(t: Tool) -> void:
	tool = t
	for key in _tool_buttons:
		_tool_buttons[key].set_pressed_no_signal(key == t)

func set_color(c: Color) -> void:
	current_color = Color(c.r, c.g, c.b, 1.0)
	if _color_picker:
		_color_picker.color = current_color
	if _current_swatch:
		_current_swatch.color = current_color
	if tool == Tool.ERASER or tool == Tool.PICKER:
		set_tool(Tool.PEN)

func _set_pixel_mirrored(at: Vector2i, c: Color) -> void:
	image.set_pixelv(at, c)
	if mirror:
		image.set_pixelv(_mirror_cell(at), c)

func _mirror_cell(at: Vector2i) -> Vector2i:
	return Vector2i(get_resolution() - 1 - at.x, at.y)

func _flood_fill(start: Vector2i, c: Color) -> void:
	var target := image.get_pixelv(start)
	if target.is_equal_approx(c):
		return
	var stack: Array[Vector2i] = [start]
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		if not _in_bounds(p) or not image.get_pixelv(p).is_equal_approx(target):
			continue
		image.set_pixelv(p, c)
		stack.append_array([p + Vector2i.LEFT, p + Vector2i.RIGHT, p + Vector2i.UP, p + Vector2i.DOWN])

func _in_bounds(at: Vector2i) -> bool:
	var n := get_resolution()
	return at.x >= 0 and at.y >= 0 and at.x < n and at.y < n

func _refresh() -> void:
	var n := get_resolution()
	cell = maxi(1, CANVAS_PX / n)
	if _canvas:
		_canvas.custom_minimum_size = Vector2(n * cell, n * cell)
		_canvas.queue_redraw()
	if _size_option:
		var idx := PlayerAppearance.SIZES.find(n)
		if idx >= 0 and _size_option.selected != idx:
			_size_option.select(idx)
	var tex := PlayerAppearance.make_texture(image)
	for p in _previews:
		p.texture = tex

# ---------------------------------------------------------------- library

func save_to_library(name: String) -> bool:
	name = name.strip_edges()
	if not PlayerAppearance.is_valid_name(name):
		_set_status("名前を入れてください。", true)
		return false
	var existed := PlayerAppearance.library_has(name)
	if PlayerAppearance.save_to_library(name, image) != OK:
		_set_status("保存できませんでした。", true)
		return false
	_set_status("「%s」を%sしました。" % [name, "上書き保存" if existed else "保存"], false)
	_rebuild_library()
	return true

func load_from_library(name: String) -> bool:
	var img := PlayerAppearance.load_from_library(name)
	if img == null:
		return false
	load_drawing(img)
	_name_edit.text = name
	_update_delete_button()
	_set_status("「%s」を読み込みました。" % name, false)
	return true

func delete_from_library(name: String) -> void:
	if not PlayerAppearance.library_has(name):
		return
	PlayerAppearance.delete_from_library(name)
	_set_status("「%s」を削除しました。" % name, false)
	_rebuild_library()

func _rebuild_library() -> void:
	if _library_grid == null:
		return
	for child in _library_grid.get_children():
		child.queue_free()
	var names := PlayerAppearance.list_library()
	for n in names:
		var img := PlayerAppearance.load_from_library(n)
		if img == null:
			continue
		var b := _thumb_button(img, n)
		b.pressed.connect(load_from_library.bind(n))
		_library_grid.add_child(b)
	_library_empty.visible = names.is_empty()
	_update_delete_button()

func _update_delete_button() -> void:
	if _delete_button and _name_edit:
		_delete_button.disabled = not PlayerAppearance.library_has(_name_edit.text)

func _set_status(text: String, bad: bool) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", UiPalette.BAD if bad else UiPalette.TEXT_DIM)

# ---------------------------------------------------------------- actions

func _on_save() -> void:
	if PlayerAppearance.is_blank(image):
		PlayerAppearance.clear()
	elif PlayerAppearance.save_image(image) != OK:
		_set_status("保存できませんでした。", true)
		return
	_close(true)

func _on_reset_default() -> void:
	PlayerAppearance.clear()
	_close(true)

func _on_clear() -> void:
	begin_stroke()
	image.fill(Color(0, 0, 0, 0))
	_refresh()

func _close(saved: bool) -> void:
	closed.emit(saved)
	queue_free()

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed):
		return
	if get_viewport().gui_get_focus_owner() is LineEdit and event.keycode != KEY_ESCAPE:
		return # Typing a name: letters are text, not tool shortcuts.
	if event.keycode == KEY_ESCAPE:
		_close(false)
	elif event.keycode == KEY_Z and event.ctrl_pressed:
		undo()
	elif event.keycode == KEY_B and not event.echo:
		set_tool(Tool.PEN)
	elif event.keycode == KEY_E and not event.echo:
		set_tool(Tool.ERASER)
	elif event.keycode == KEY_G and not event.echo:
		set_tool(Tool.FILL)
	elif event.keycode == KEY_I and not event.echo:
		set_tool(Tool.PICKER)
	else:
		return
	get_viewport().set_input_as_handled()

# ---------------------------------------------------------------- layout

func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	var panel_style := UiPalette.panel_style(22, true)
	panel_style.bg_color.a = 1.0 # Opaque: the creation screen must not show through.
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	panel.add_child(root)

	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 4)
	root.add_child(titles)
	var eyebrow := Label.new()
	UiPalette.style_heading(eyebrow, "APPEARANCE", 12)
	titles.add_child(eyebrow)
	var title := Label.new()
	title.text = "見た目を描く"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", UiPalette.TEXT)
	titles.add_child(title)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	root.add_child(body)

	# Canvas column: the grid sits in a fixed square so its size changes don't jolt the layout.
	var canvas_box := CenterContainer.new()
	canvas_box.custom_minimum_size = Vector2(CANVAS_PX, CANVAS_PX)
	canvas_box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body.add_child(canvas_box)
	_canvas = PixelCanvas.new()
	_canvas.editor = self
	canvas_box.add_child(_canvas)

	body.add_child(_build_tool_column())
	body.add_child(_build_library_column())

	var hint := Label.new()
	hint.text = "左クリック: 描く　右クリック: 消す　Ctrl+Z: 元に戻す　%s: やめる" % InputManager.cancel_key()
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	root.add_child(hint)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	root.add_child(footer)
	var reset := Button.new()
	reset.text = "既定の @ に戻す"
	reset.pressed.connect(_on_reset_default)
	footer.add_child(reset)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_child(_status)
	var cancel := Button.new()
	cancel.text = "やめる"
	cancel.custom_minimum_size = Vector2(110, 38)
	cancel.pressed.connect(func(): _close(false))
	footer.add_child(cancel)
	var save := Button.new()
	save.text = "この見た目にする"
	save.custom_minimum_size = Vector2(170, 38)
	UiPalette.style_button(save, true)
	save.pressed.connect(_on_save)
	footer.add_child(save)
	save.grab_focus.call_deferred()

	set_tool(Tool.PEN)
	set_color(current_color)

func _build_tool_column() -> Control:
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 10)
	side.custom_minimum_size.x = 232

	side.add_child(_section("RESOLUTION"))
	_size_option = OptionButton.new()
	for s in PlayerAppearance.SIZES:
		_size_option.add_item("%d × %d" % [s, s])
	_size_option.focus_mode = Control.FOCUS_NONE
	_size_option.item_selected.connect(func(i): set_resolution(PlayerAppearance.SIZES[i]))
	side.add_child(_size_option)

	side.add_child(_section("TOOL"))
	var tools := GridContainer.new()
	tools.columns = 2
	tools.add_theme_constant_override("h_separation", 6)
	tools.add_theme_constant_override("v_separation", 6)
	side.add_child(tools)
	for entry in [[Tool.PEN, "ペン  B"], [Tool.ERASER, "消しゴム  E"], [Tool.FILL, "塗りつぶし  G"], [Tool.PICKER, "スポイト  I"]]:
		var b := Button.new()
		b.text = entry[1]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(113, 30)
		b.focus_mode = Control.FOCUS_NONE
		var t: Tool = entry[0]
		b.pressed.connect(func(): set_tool(t))
		tools.add_child(b)
		_tool_buttons[t] = b
	_mirror_check = CheckBox.new()
	_mirror_check.text = "左右対称に描く"
	_mirror_check.focus_mode = Control.FOCUS_NONE
	_mirror_check.toggled.connect(_on_mirror_toggled)
	side.add_child(_mirror_check)

	side.add_child(_section("COLOR"))
	var current_row := HBoxContainer.new()
	current_row.add_theme_constant_override("separation", 8)
	side.add_child(current_row)
	_current_swatch = ColorRect.new()
	_current_swatch.custom_minimum_size = Vector2(30, 30)
	current_row.add_child(_current_swatch)
	_color_picker = ColorPickerButton.new()
	_color_picker.tooltip_text = "好きな色を選ぶ"
	_color_picker.edit_alpha = false
	_color_picker.custom_minimum_size = Vector2(0, 30)
	_color_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_color_picker.focus_mode = Control.FOCUS_NONE
	_color_picker.color_changed.connect(set_color)
	current_row.add_child(_color_picker)
	var palette := GridContainer.new()
	palette.columns = 5
	palette.add_theme_constant_override("h_separation", 4)
	palette.add_theme_constant_override("v_separation", 4)
	side.add_child(palette)
	for c in PALETTE:
		var sw := Button.new()
		sw.custom_minimum_size = Vector2(42, 22)
		sw.focus_mode = Control.FOCUS_NONE
		sw.tooltip_text = "#" + c.to_html(false)
		for state in ["normal", "hover", "pressed"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = c
			sb.set_corner_radius_all(2)
			if state != "normal":
				sb.set_border_width_all(2)
				sb.border_color = UiPalette.TEXT
			sw.add_theme_stylebox_override(state, sb)
		var col: Color = c
		sw.pressed.connect(func(): set_color(col))
		palette.add_child(sw)

	side.add_child(_section("PREVIEW"))
	var preview_row := HBoxContainer.new()
	preview_row.add_theme_constant_override("separation", 10)
	side.add_child(preview_row)
	for scale in [1, 2]:
		var frame := PanelContainer.new()
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.02, 0.02, 0.025) # Dungeon floor tone.
		bg.border_color = UiPalette.LINE_SOFT
		bg.set_border_width_all(1)
		bg.set_content_margin_all(5)
		frame.add_theme_stylebox_override("panel", bg)
		var tr := TextureRect.new()
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.custom_minimum_size = Vector2(32, 32) * scale
		frame.add_child(tr)
		frame.size_flags_vertical = Control.SIZE_SHRINK_END
		frame.tooltip_text = "マップ上の実寸" if scale == 1 else "2倍"
		preview_row.add_child(frame)
		_previews.append(tr)

	var edit_row := HBoxContainer.new()
	edit_row.add_theme_constant_override("separation", 6)
	side.add_child(edit_row)
	for entry in [["元に戻す", undo], ["全部消す", _on_clear]]:
		var b := Button.new()
		b.text = entry[0]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(entry[1])
		edit_row.add_child(b)
	return side

func _build_library_column() -> Control:
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 10)
	side.custom_minimum_size.x = 244

	side.add_child(_section("PRESET"))
	var presets := GridContainer.new()
	presets.columns = 4
	presets.add_theme_constant_override("h_separation", 6)
	presets.add_theme_constant_override("v_separation", 6)
	side.add_child(presets)
	var entries: Array = [{"name": "シンプル", "image": PlayerAppearance.make_template()}]
	entries.append_array(AppearancePresets.list())
	for p in entries:
		var b := _thumb_button(p["image"], p["name"])
		var img: Image = p["image"]
		var label: String = p["name"]
		b.pressed.connect(func():
			load_drawing(img)
			_set_status("プリセット「%s」を読み込みました。" % label, false))
		presets.add_child(b)

	side.add_child(_section("SAVED"))
	var save_row := HBoxContainer.new()
	save_row.add_theme_constant_override("separation", 6)
	side.add_child(save_row)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "名前"
	_name_edit.max_length = 24
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.text_changed.connect(func(_t): _update_delete_button())
	_name_edit.text_submitted.connect(func(t): save_to_library(t))
	save_row.add_child(_name_edit)
	var keep := Button.new()
	keep.text = "保存"
	keep.tooltip_text = "今の絵をこの名前で保存（同じ名前なら上書き）"
	keep.pressed.connect(func(): save_to_library(_name_edit.text))
	save_row.add_child(keep)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 200)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(scroll)
	var holder := VBoxContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(holder)
	_library_empty = Label.new()
	_library_empty.text = "まだ保存した絵はありません。\n名前を入れて「保存」すると\nここから呼び出せます。"
	_library_empty.add_theme_font_size_override("font_size", 12)
	_library_empty.add_theme_color_override("font_color", UiPalette.TEXT_FAINT)
	holder.add_child(_library_empty)
	_library_grid = GridContainer.new()
	_library_grid.columns = 4
	_library_grid.add_theme_constant_override("h_separation", 6)
	_library_grid.add_theme_constant_override("v_separation", 6)
	holder.add_child(_library_grid)

	_delete_button = Button.new()
	_delete_button.text = "名前の絵を削除"
	_delete_button.tooltip_text = "上の欄に入っている名前の絵を一覧から消します"
	_delete_button.pressed.connect(func(): delete_from_library(_name_edit.text))
	side.add_child(_delete_button)
	return side

func _thumb_button(img: Image, label: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(THUMB, THUMB)
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = "%s（%d×%d）" % [label, img.get_width(), img.get_height()]
	b.icon = PlayerAppearance.make_texture(img)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	b.add_theme_constant_override("icon_max_width", THUMB - 8)
	return b

func _on_mirror_toggled(on: bool) -> void:
	mirror = on
	_canvas.queue_redraw()

func _section(text: String) -> Label:
	var l := Label.new()
	UiPalette.style_heading(l, text, 11)
	l.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	return l


## The paintable grid.
class PixelCanvas extends Control:
	var editor: PixelSpriteEditor
	var _stroke_button := MOUSE_BUTTON_NONE
	var _last_cell := Vector2i(-1, -1)

	func _ready():
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_CROSS

	func _cell_at(pos: Vector2) -> Vector2i:
		return Vector2i(floori(pos.x / editor.cell), floori(pos.y / editor.cell))

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			if event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and _stroke_button == MOUSE_BUTTON_NONE:
				_stroke_button = event.button_index
				editor.begin_stroke()
				_last_cell = _cell_at(event.position)
				editor.paint_at(_last_cell, _stroke_button == MOUSE_BUTTON_RIGHT)
				accept_event()
			elif not event.pressed and event.button_index == _stroke_button:
				_stroke_button = MOUSE_BUTTON_NONE
				accept_event()
		elif event is InputEventMouseMotion:
			queue_redraw()
			if _stroke_button == MOUSE_BUTTON_NONE:
				return
			# Fill and picker act once per click; pen/eraser follow the drag.
			var erase := _stroke_button == MOUSE_BUTTON_RIGHT
			if not erase and editor.tool in [PixelSpriteEditor.Tool.FILL, PixelSpriteEditor.Tool.PICKER]:
				return
			var at := _cell_at(event.position)
			if at == _last_cell:
				return
			# Interpolate so fast drags leave no gaps.
			var steps := maxi(absi(at.x - _last_cell.x), absi(at.y - _last_cell.y))
			for i in range(1, steps + 1):
				editor.paint_at(Vector2i(Vector2(_last_cell).lerp(Vector2(at), float(i) / steps).round()), erase)
			_last_cell = at
			accept_event()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_EXIT:
			queue_redraw()

	func _draw() -> void:
		var n := editor.get_resolution()
		var c := editor.cell
		# Checkerboard marks transparent pixels.
		for x in range(n):
			for y in range(n):
				var checker := Color(0.13, 0.13, 0.14) if (x + y) % 2 == 0 else Color(0.10, 0.10, 0.11)
				draw_rect(Rect2(x * c, y * c, c, c), checker)
				var px := editor.image.get_pixel(x, y)
				if px.a > 0.0:
					draw_rect(Rect2(x * c, y * c, c, c), px)
		# Fine grid only while cells are large enough to read; guides every 8 (or 4).
		var major := 4 if n <= 16 else 8
		for i in range(n + 1):
			var col := Color(1, 1, 1, 0.11) if i % major == 0 else Color(1, 1, 1, 0.05)
			if i % major != 0 and c < 10:
				continue
			draw_line(Vector2(i * c, 0), Vector2(i * c, n * c), col, 1.0)
			draw_line(Vector2(0, i * c), Vector2(n * c, i * c), col, 1.0)
		if editor.mirror:
			draw_line(Vector2(n * c / 2.0, 0), Vector2(n * c / 2.0, n * c), Color(UiPalette.ACCENT, 0.7), 1.0)
		draw_rect(Rect2(Vector2.ZERO, Vector2(n * c, n * c)), UiPalette.LINE, false, 1.0)
		# Hover cell outline.
		var mouse := get_local_mouse_position()
		if Rect2(Vector2.ZERO, size).has_point(mouse):
			var at := _cell_at(mouse)
			draw_rect(Rect2(at * c, Vector2(c, c)), Color(UiPalette.ACCENT, 0.9), false, 1.0)
			if editor.mirror:
				var m := editor._mirror_cell(at)
				draw_rect(Rect2(m * c, Vector2(c, c)), Color(UiPalette.ACCENT, 0.4), false, 1.0)
