class_name GridInventoryView
extends Control

signal item_action(item: BaseItem)
signal gear_moved(plan: Dictionary) # a drop went through (see GearSwap)
signal previewing(view) # this view is showing where a drop would land
signal item_hovered(item: BaseItem, cell: Vector2i)
signal item_quick(item: BaseItem) # double click: put on / take off
signal item_turn(item: BaseItem, cell: Vector2i) # the menu's "turn it", around the cell that was clicked
signal cursor_changed
signal item_clicked(item: BaseItem, button_index: int)
signal item_activated(item: BaseItem) # Double click (or Context Use)
signal item_throw_request(item: BaseItem) # Shift+Right Click
signal item_drop_to_floor(item: BaseItem, origin_grid)

const CELL_SIZE = 32

# ...

func on_item_clicked(item: BaseItem, button_index: int):
	item_clicked.emit(item, button_index)

func on_item_activated(item: BaseItem):
	item_activated.emit(item)
# ... (omitted)


var grid_data: InventoryGridData
var cell_size: int = CELL_SIZE # the equipment view uses larger cells
# Links of the current equipment layout and the ports that take part in them.
var _links: Array = []
var _linked_ports: Dictionary = {}
# Facing ports of different colours, and what the joined items do (LinkReactions).
var _crossings: Array = []
var _reactions: Array = []
var hint_layer: Control # marks empty cells an open port points into
var _preview_label: Label
var _preview_key: Array = [] # what the preview on show was made for
var _preview_plan: Dictionary = {}
var _links_if_turned := false
var is_equipment_view: bool = false

@onready var background_rect = $Background
@onready var item_container = $ItemContainer

# Connected group visual effects
var connected_group_overlays: Array = []
var pulse_timer: Timer
var pulse_phase: float = 0.0

# For drag and drop preview
# For drag and drop preview
var preview_container: Control

# Keyboard Cursor
var cursor_pos: Vector2i = Vector2i(-1, -1)
var cursor_rect: Panel

func _ready():
	# Ensure this control can receive mouse events for drag and drop
	mouse_filter = MOUSE_FILTER_PASS
	
	# キーボード入力を受け取れるようにする
	focus_mode = Control.FOCUS_ALL
	
	if background_rect:
		background_rect.mouse_filter = MOUSE_FILTER_IGNORE
	if item_container:
		item_container.mouse_filter = MOUSE_FILTER_IGNORE
		
	if not preview_container:
		preview_container = Control.new()
		preview_container.visible = false
		preview_container.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(preview_container)

	# Initialize pulse timer for connected group effects
	if not pulse_timer:
		pulse_timer = Timer.new()
		pulse_timer.wait_time = 0.1  # Update every 100ms for slower blinking
		pulse_timer.autostart = false
		pulse_timer.timeout.connect(_on_pulse_timer)
		add_child(pulse_timer)

	# Faint marks in empty cells that an open equipment port points into.
	if not hint_layer:
		hint_layer = Control.new()
		hint_layer.name = "PortHints"
		hint_layer.mouse_filter = MOUSE_FILTER_IGNORE
		hint_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
		hint_layer.draw.connect(_draw_port_hints)
		(item_container if item_container else self).add_child(hint_layer)

	# Cursor for keyboard navigation - using ColorRect for better visibility
	if not cursor_rect:
		# 外側の枠（境界線）
		cursor_rect = Panel.new()
		cursor_rect.visible = false
		cursor_rect.mouse_filter = MOUSE_FILTER_IGNORE
		cursor_rect.z_index = 100  # 確実に前面に表示
		
		# スタイルで枠線を作成
		var style = StyleBoxFlat.new()
		style.bg_color = Color(UiPalette.ACCENT, 0.14)
		style.border_color = UiPalette.ACCENT
		style.set_border_width_all(2)
		# 枠線を外側に描画するためにexpand_marginを設定
		style.set_expand_margin_all(2)
		style.draw_center = true
		cursor_rect.add_theme_stylebox_override("panel", style)
		
		# item_containerの子として追加（同じ座標系）
		if item_container:
			item_container.add_child(cursor_rect)
		else:
			add_child(cursor_rect)

func set_grid_data(data: InventoryGridData):
	if grid_data:
		grid_data.grid_changed.disconnect(_on_grid_changed)
		grid_data.shifted.disconnect(_on_grid_changed)
	
	grid_data = data
	if grid_data:
		grid_data.grid_changed.connect(_on_grid_changed)
		grid_data.shifted.connect(_on_grid_changed)
		_fit_to_grid()
		# Force update background size if needed, or rely on anchors
	
	queue_redraw()
	refresh_view()

func refresh_view():
	# Clear existing items (but keep cursor and hint layer)
	var holder: Control = item_container if item_container else self
	for child in holder.get_children():
		if child == cursor_rect or child == hint_layer or child == background_rect or child == preview_container:
			continue
		holder.remove_child(child)
		child.queue_free()
	_links = ConnectorRules.find_links(grid_data) if is_equipment_view and grid_data else []
	_crossings = ConnectorRules.find_crossings(grid_data) if is_equipment_view and grid_data else []
	_reactions = LinkReactions.find(grid_data) if is_equipment_view and grid_data else []
	_linked_ports = ConnectorRules.linked_port_keys(_links + _crossings)
	if hint_layer: hint_layer.queue_redraw()
	if not grid_data: return
	for item in grid_data.items:
		holder.add_child(_create_item_view(item))
	_update_connected_group_effects()

func _create_item_view(item: BaseItem) -> Control:
	# Load the draggable item script
	const DraggableItemScript = preload("res://ui/draggable_item.gd")
	
	var item_control = Control.new()
	item_control.set_script(DraggableItemScript)
	item_control.position = Vector2(item.grid_position.x * cell_size, item.grid_position.y * cell_size)
	
	var item_width = item.get_width()
	var item_height = item.get_height()
	item_control.size = Vector2(item_width * cell_size, item_height * cell_size)
	item_control.mouse_filter = MOUSE_FILTER_PASS

	var tooltip = item.name
	if item.description != "":
		tooltip += "\n" + item.description
	if item.charge_text() != "":
		tooltip += "\n残り：" + item.charge_text()
	if item.restore_text() != "":
		tooltip += "\n回復：" + item.restore_text()
	
	if item.attack > 0:
		tooltip += "\n攻撃力: " + str(item.attack)
	if item.defense > 0:
		tooltip += "\n防御力: " + str(item.defense)
	if item.strength > 0:
		tooltip += "\n筋力: +" + str(item.strength)
	if item.dexterity > 0:
		tooltip += "\n技: +" + str(item.dexterity)
	if item.intelligence > 0:
		tooltip += "\n知力: +" + str(item.intelligence)
	if item.max_hp > 0:
		tooltip += "\n最大HP: +" + str(item.max_hp)
	if item.max_mp > 0:
		tooltip += "\n最大MP: +" + str(item.max_mp)
	if item.effects.has("crit_bonus"):
		tooltip += "\n会心率: +%d%%" % int(float(item.effects.crit_bonus) * 100.0)
	if item.effects.has("hit_bonus"):
		tooltip += "\n命中率: +%d%%" % int(float(item.effects.hit_bonus) * 100.0)
	if item.effects.has("penetration_bonus"):
		tooltip += "\n防御貫通: +%d%%" % int(float(item.effects.penetration_bonus) * 100.0)
	if item.effects.has("burn"):
		tooltip += "\n攻撃時に炎上を付与"
	item.ensure_connectors()
	var nature = LinkReactions.nature_text(item)
	if nature != "":
		tooltip += "\n性質：" + nature
	if not item.connectors.is_empty():
		tooltip += "\n" + _describe_ports(item)
	for reaction in _reactions:
		if reaction.items.has(item):
			var entry = LinkReactions.info(reaction.id)
			var gear = _gear()
			tooltip += "\n◆%s：%s" % [entry.name, LinkReactions.effect_text(reaction.id, gear.get_connector_affinities() if gear else {})]
	item_control.tooltip_text = tooltip
	
	# Body, rarity edge and ports are drawn by the item control itself (ItemArt).
	item_control.cell_size = cell_size
	if is_equipment_view:
		for port in item.connectors:
			var key = ConnectorRules.port_key(item.grid_position + port.get("cell", Vector2i.ZERO), port.get("direction", Vector2i.ZERO))
			if _linked_ports.has(key): item_control.linked_ports[key] = true

	if item.texture:
		var tex_rect = TextureRect.new()
		tex_rect.texture = item.texture
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex_rect.size = item_control.size
		tex_rect.mouse_filter = MOUSE_FILTER_IGNORE
		item_control.add_child(tex_rect)
	else:
		if _is_rectangular_item(item):
			var label = Label.new()
			var fit = _fit_name_in_box(item.name, item_control.size)
			label.text = fit[0]
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.clip_text = true
			label.add_theme_font_size_override("font_size", fit[1])
			label.add_theme_constant_override("line_spacing", -2)
			_place_label(label, Rect2(Vector2.ZERO, item_control.size))
			label.mouse_filter = MOUSE_FILTER_IGNORE
			item_control.add_child(label)
		else:
			_add_shaped_name_labels(item_control, item)

	# Set item and parent_grid properties
	item_control.item = item
	item_control.parent_grid = self
	
	return item_control

func _is_connector_active(item: BaseItem, connector: Dictionary) -> bool:
	if not is_equipment_view: return false
	var cell: Vector2i = item.grid_position + connector.get("cell", Vector2i.ZERO)
	return _linked_ports.has(ConnectorRules.port_key(cell, connector.get("direction", Vector2i.ZERO)))

# Offsets, not size: off the tree a Label's minimum is still measured at the
# default font size, and `size` would be clamped up to it (37x43 for a
# two-line name), pushing the name off the bottom of a 32px cell.
func _place_label(label: Label, rect: Rect2):
	label.offset_left = rect.position.x
	label.offset_top = rect.position.y
	label.offset_right = rect.end.x
	label.offset_bottom = rect.end.y

func _is_rectangular_item(item: BaseItem) -> bool:
	return item.shape.size() == item.get_width() * item.get_height()

func _add_shaped_name_labels(item_control: Control, item: BaseItem):
	var runs = _get_shape_text_runs(item)
	if runs.is_empty():
		return
	var chunks = _split_text_for_runs(item.name, runs)
	for i in range(runs.size()):
		var chunk = chunks[i] if i < chunks.size() else ""
		if chunk == "":
			continue
		var run = runs[i]
		var label = Label.new()
		label.text = chunk
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var run_size = Vector2(run["width"] * cell_size, cell_size)
		label.clip_text = true
		label.add_theme_font_size_override("font_size", _get_fit_font_size(chunk, run_size.x))
		_place_label(label, Rect2(Vector2(run["x"] * cell_size, run["y"] * cell_size), run_size))
		label.mouse_filter = MOUSE_FILTER_IGNORE
		item_control.add_child(label)

func _get_shape_text_runs(item: BaseItem) -> Array:
	var cells_by_y = {}
	for cell in item.shape:
		if not cells_by_y.has(cell.y):
			cells_by_y[cell.y] = []
		cells_by_y[cell.y].append(cell.x)
	
	var rows = cells_by_y.keys()
	rows.sort()
	var runs = []
	for y in rows:
		var xs = cells_by_y[y]
		xs.sort()
		var start_x = xs[0]
		var prev_x = xs[0]
		for i in range(1, xs.size()):
			if xs[i] != prev_x + 1:
				runs.append({"x": start_x, "y": y, "width": prev_x - start_x + 1})
				start_x = xs[i]
			prev_x = xs[i]
		runs.append({"x": start_x, "y": y, "width": prev_x - start_x + 1})
	
	return runs # top to bottom, so that the name reads in order

func _split_text_for_runs(text: String, runs: Array) -> Array:
	var chunks = []
	chunks.resize(runs.size())
	for i in range(chunks.size()):
		chunks[i] = ""
	
	var total_width = 0
	for run in runs:
		total_width += run["width"]
	if total_width <= 0:
		return chunks
	
	var index = 0
	for i in range(runs.size()):
		var remaining_chars = text.length() - index
		var remaining_width = 0
		for j in range(i, runs.size()):
			remaining_width += runs[j]["width"]
		var target_len = int(ceil(float(remaining_chars) * float(runs[i]["width"]) / max(1.0, float(remaining_width))))
		if i == runs.size() - 1:
			target_len = remaining_chars
		target_len = clamp(target_len, 0, remaining_chars)
		chunks[i] = text.substr(index, target_len)
		index += target_len
	return chunks

func _max_font_size() -> int:
	return int(round(cell_size * 0.36)) # 12 on the bag grid, 14 on the equipment grid

func _get_fit_font_size(text: String, pixel_width: float) -> int:
	if text.length() <= 0:
		return 10
	var available_width = max(8.0, pixel_width - 4.0)
	var size_by_length = int(floor(available_width / float(text.length())))
	return clamp(size_by_length, 7, _max_font_size())

# The name broken into evenly long lines ("黄金の\n金平糖", not "黄金の金平\n糖")
# at the largest size whose lines, measured with the real font, fit the box.
# Returns [text, font_size].
func _fit_name_in_box(text: String, box_size: Vector2) -> Array:
	var font: Font = get_theme_font("font", "Label")
	if font == null or text.is_empty():
		return [text, _get_fit_font_size_for_box(text, box_size)]
	var inner = box_size - Vector2(6, 4)
	for font_size in range(_max_font_size(), 7, -1):
		var line_height = font.get_height(font_size) - 2.0
		var max_lines = maxi(1, int(floor(inner.y / line_height)))
		for line_count in range(1, mini(max_lines, text.length()) + 1):
			if line_count > 1 and font_size > 8 and text.length() <= 3 and not "の" in text: break # one short word stays whole
			var lines = _even_lines(text, line_count)
			var widest = 0.0
			for line in lines:
				widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
			if widest <= inner.x:
				return ["\n".join(lines), font_size]
	var smallest = 8
	var count = maxi(1, int(floor(inner.y / (font.get_height(smallest) - 2.0))))
	return ["\n".join(_even_lines(text, mini(count, text.length()))), smallest]

func _even_lines(text: String, count: int) -> Array:
	var after_no = text.find("の") + 1
	if count == 2 and after_no > 0 and after_no < text.length() and maxi(after_no, text.length() - after_no) <= ceili(text.length() / 2.0):
		return [text.left(after_no), text.substr(after_no)]
	var lines = []
	var index = 0
	for i in count:
		var take = int(ceil(float(text.length() - index) / float(count - i)))
		lines.append(text.substr(index, take))
		index += take
	return lines

func _get_fit_font_size_for_box(text: String, box_size: Vector2) -> int:
	if text.length() <= 0:
		return 10
	for font_size in range(_max_font_size(), 6, -1):
		var chars_per_line = max(1, int(floor((box_size.x - 4.0) / float(font_size))))
		var line_count = int(ceil(float(text.length()) / float(chars_per_line)))
		var max_lines = max(1, int(floor((box_size.y - 4.0) / float(font_size + 2))))
		if line_count <= max_lines:
			return font_size
	return 7

func on_item_right_click(item: BaseItem):
	emit_signal("item_action", item)

func _can_drop_data(at_position, data):
	if not grid_data or typeof(data) != TYPE_DICTIONARY or not data.has("item"):
		return false
	data["mouse_cell"] = local_to_grid(at_position)
	return preview_drop(data, _drop_position(at_position, data))

func _drop_data(at_position, data):
	drop_at(data, _drop_position(at_position, data))

# The cell the item's corner lands on. The part that was grabbed stays under the
# mouse, and near an edge the item slides inside instead of being refused.
func _drop_position(at_position: Vector2, data: Dictionary) -> Vector2i:
	var turns = int(data.get("rotation", 0))
	var offset: Vector2i = data.get("click_grid_offset", Vector2i.ZERO)
	var held = int(data.get("held", -1))
	if held >= 0: offset = GearSwap._turned_shape(data.item, turns)[held]
	return fit_position(data.item, turns, local_to_grid(at_position) - offset)

func fit_position(item: BaseItem, turns: int, pos: Vector2i) -> Vector2i:
	return pos.clamp(Vector2i.ZERO, last_position(item, turns))

func last_position(item: BaseItem, turns: int) -> Vector2i:
	var dims = Vector2i(item.get_width(), item.get_height())
	if turns % 2 != 0: dims = Vector2i(dims.y, dims.x)
	return (grid_data.size - dims).clamp(Vector2i.ZERO, grid_data.size)

func plan_drop(data: Dictionary, grid_pos: Vector2i) -> Dictionary:
	var origin = data.get("origin_grid")
	var from = origin.grid_data if origin else null
	var home = null if origin == null or origin.is_floor_view else from
	var gear = _gear()
	var bag = gear.bag_data if gear else (home if is_equipment_view else grid_data)
	return GearSwap.plan(data.item, int(data.get("rotation", 0)), grid_pos, from, grid_data, home, bag)

# Shows where the item would land and what that changes; returns whether it can.
# `ghost`: draw the item too (the keyboard has no drag image at the mouse).
func preview_drop(data: Dictionary, grid_pos: Vector2i, ghost := false) -> bool:
	previewing.emit(self)
	var image = data.get("preview")
	if is_floor_view:
		if is_instance_valid(image): image.promise_link(false)
		var from_here = data.get("origin_grid") == self
		var occupied = not from_here and not grid_data.items.is_empty()
		_show_floor_preview(data.item, not from_here, occupied)
		return not from_here and not occupied
	var key = [data.item, int(data.get("rotation", 0)), grid_pos, data.get("origin_grid"), data.get("mouse_cell")]
	if key != _preview_key:
		_preview_key = key
		_preview_plan = plan_drop(data, grid_pos)
		_show_drop_preview(_preview_plan)
		_links_if_turned = _would_link_turned(data, grid_pos)
	if ghost:
		image = load("res://ui/item_drag_preview.gd").new()
		image.setup(data.item, cell_size)
		image.set_turns(int(data.get("rotation", 0)))
		image.position = Vector2(grid_pos) * cell_size
		preview_container.add_child(image)
		preview_container.move_child(image, 0)
	if is_instance_valid(image): image.promise_link(_links_if_turned)
	preview_container.visible = true
	return _preview_plan.ok

# Nothing links here as the item is held, but it would the other way round,
# without anything more giving way for it.
func _would_link_turned(data: Dictionary, grid_pos: Vector2i) -> bool:
	if not is_equipment_view or not data.item.can_turn(): return false
	if _preview_plan.ok and not _links_made(_preview_plan).is_empty(): return false
	var moved = _preview_plan.displaced.map(func(d): return d.item) if _preview_plan.ok else []
	var held = int(data.get("held", -1))
	for more in [1, 2, 3]:
		var turned = data.duplicate()
		turned["rotation"] = posmod(int(data.get("rotation", 0)) + more, 4)
		var pos = grid_pos
		if held >= 0 and data.has("mouse_cell"): pos = data.mouse_cell - GearSwap._turned_shape(data.item, turned.rotation)[held]
		var plan = plan_drop(turned, fit_position(data.item, turned.rotation, pos))
		if plan.ok and plan.displaced.all(func(d): return moved.has(d.item)) and not _links_made(plan).is_empty(): return true
	return false

# The links the item would have where the plan puts it.
func _links_made(plan: Dictionary) -> Array:
	var rest = GearSwap._copy(grid_data, [plan.item] + plan.displaced.map(func(d): return d.item))
	var probe = ConnectorRules.rotated_copy(plan.item, plan.turns)
	return ConnectorRules.find_links(rest, null, probe, plan.pos).filter(func(link): return link.a == probe or link.b == probe)

func clear_preview():
	if not _preview_key.is_empty(): cursor_changed.emit() # the comparison goes back to the chosen item
	_preview_key = []
	_preview_plan = {}
	if not preview_container: return
	preview_container.visible = false
	for child in preview_container.get_children(): child.queue_free()

# Returns whether the item is where it was asked to go.
func drop_at(data: Dictionary, grid_pos: Vector2i) -> bool:
	clear_preview()
	# The floor has no places of its own: whatever is dropped lies at your feet.
	if is_floor_view:
		item_drop_to_floor.emit(data.item, data.get("origin_grid"))
		return true
	var plan = plan_drop(data, grid_pos)
	if not plan.ok: return false
	if GearSwap.changes_nothing(plan): return true
	GearSwap.apply(plan)
	gear_moved.emit(plan)
	return true

# Where the dragged item would land, what gives way for it, which ports would
# link, and what all of it changes in the end.
func _show_drop_preview(plan: Dictionary):
	for child in preview_container.get_children(): child.queue_free()
	_preview_label = null
	preview_container.visible = true
	var probe: BaseItem = ConnectorRules.rotated_copy(plan.item, plan.turns)
	var tint = Color(UiPalette.GOOD, 0.22) if plan.ok else Color(UiPalette.BAD, 0.3)
	if plan.ok and not plan.displaced.is_empty(): tint = Color(UiPalette.ACCENT, 0.3)
	for cell in probe.shape: _add_preview_cell(plan.pos + cell, tint)
	for d in plan.displaced:
		for cell in d.item.shape:
			if not probe.shape.has(d.item.grid_position + cell - plan.pos): _add_preview_cell(d.item.grid_position + cell, Color(UiPalette.ACCENT, 0.14))
	if not plan.ok:
		_add_preview_label(plan, probe, [plan.reason], UiPalette.BAD)
		return
	if is_equipment_view:
		var rest = GearSwap._copy(grid_data, [plan.item] + plan.displaced.map(func(d): return d.item))
		for link in ConnectorRules.find_links(rest, null, probe, plan.pos) + ConnectorRules.find_crossings(rest, null, probe, plan.pos):
			if link.a != probe and link.b != probe: continue
			var marker = _LinkMarker.new()
			marker.position = (Vector2(link.from) + Vector2(0.5, 0.5) + Vector2(link.direction) * 0.5) * cell_size
			var is_crossing = not link.has("color")
			marker.color = ItemArt.port_color(link.colors[0] if is_crossing else link.color)
			marker.other_color = ItemArt.port_color(link.colors[1]) if is_crossing else marker.color
			marker.facing = Vector2(link.direction)
			marker.radius = cell_size * 0.26
			preview_container.add_child(marker)
	var lines = GearSwap.displaced_lines(plan)
	var gear = _gear()
	if gear and (is_equipment_view or plan.from == gear.equipment_data):
		var player = gear.get_parent()
		if "attack_power" in player:
			var known = player.discovered_reactions if "discovered_reactions" in player else []
			var before = GearSwap.measure(player, gear.equipment_data, gear.bag_data)
			plan["changes"] = GearSwap.changes(before, GearSwap.outcome(player, plan), known)
			lines.append_array(_in_rows(plan.changes.map(func(c): return c.text)))
	if not lines.is_empty(): _add_preview_label(plan, probe, lines, UiPalette.ACCENT)

# Two short numbers to a line; a name of its own gets one to itself.
func _in_rows(texts: Array) -> Array:
	var rows = []
	for text in texts:
		if not rows.is_empty() and text.length() <= 7 and rows.back().length() <= 7: rows[-1] += "　" + text
		else: rows.append(text)
	return rows

func _add_preview_cell(cell: Vector2i, tint: Color):
	if not Rect2i(Vector2i.ZERO, grid_data.size).has_point(cell): return
	var rect = ColorRect.new()
	rect.color = tint
	rect.size = Vector2(cell_size, cell_size)
	rect.position = Vector2(cell) * cell_size
	rect.mouse_filter = MOUSE_FILTER_IGNORE
	preview_container.add_child(rect)

func _show_floor_preview(item: BaseItem, shown: bool, occupied: bool):
	for child in preview_container.get_children(): child.queue_free()
	preview_container.visible = shown
	for x in grid_data.size.x:
		for y in grid_data.size.y: _add_preview_cell(Vector2i(x, y), Color(UiPalette.BAD if occupied else UiPalette.GOOD, 0.14))
	if occupied: _add_preview_label({"pos": Vector2i.ZERO}, item, ["足元に物がある"], UiPalette.BAD)

func _add_preview_label(plan: Dictionary, probe: BaseItem, lines: Array, edge: Color):
	var label = Label.new()
	label.text = "\n".join(lines)
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", UiPalette.TEXT)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 4)
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.05, 0.88)
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_content_margin_all(4)
	label.add_theme_stylebox_override("normal", style)
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.z_index = 120
	# Beside the shape, on whichever side of the grid has room.
	var right_edge = (plan.pos.x + probe.get_width()) * cell_size
	label.position = Vector2(right_edge + 6, plan.pos.y * cell_size)
	if right_edge + 120 > size.x:
		label.position = Vector2(plan.pos.x * cell_size, (plan.pos.y + probe.get_height()) * cell_size + 6)
	preview_container.add_child(label)
	_preview_label = label

# The player's EquipmentComponent, or null (a view can be shown on its own).
func _gear():
	var player = get_tree().get_first_node_in_group("player") if is_inside_tree() else null
	var gear = player.get("equipment_component") if player else null
	return gear if gear and gear.has_method("get_connector_affinities") else null

func _describe_ports(item: BaseItem) -> String:
	var counts = {}
	for port in item.connectors:
		var color = str(port.get("color", ""))
		counts[color] = int(counts.get(color, 0)) + 1
	var parts = []
	for color in ConnectorRules.COLORS + [ConnectorRules.PRISM]:
		if counts.has(color): parts.append("%s×%d" % [ConnectorRules.NAMES[color], counts[color]])
	var text = "端子：" + "・".join(parts)
	if counts.has(ConnectorRules.PRISM):
		text += "\n虹の端子はどの色とも繋がる"
	return text

func _notification(what):
	if what == NOTIFICATION_DRAG_END: clear_preview()

func local_to_grid(pos: Vector2) -> Vector2i:
	# Simple floor division for grid coordinate
	var gx = int(floor(pos.x / cell_size))
	var gy = int(floor(pos.y / cell_size))
	# Clamp to valid range.
	if grid_data:
		gx = clamp(gx, 0, grid_data.size.x - 1)
		gy = clamp(gy, 0, grid_data.size.y - 1)
	return Vector2i(gx, gy)


func _draw():
	if not grid_data: return
	
	var rect = Rect2(0, 0, grid_data.size.x * cell_size, grid_data.size.y * cell_size)
	
	# Draw Background
	draw_rect(rect, Color(0.045, 0.044, 0.042, 0.95))
	
	# Draw Grid Lines
	var col = Color(0.21, 0.2, 0.19, 0.7)
	for x in range(grid_data.size.x + 1):
		draw_line(Vector2(x * cell_size, 0), Vector2(x * cell_size, grid_data.size.y * cell_size), col)
	for y in range(grid_data.size.y + 1):
		draw_line(Vector2(0, y * cell_size), Vector2(grid_data.size.x * cell_size, y * cell_size), col)

	# Draw Status Border
	if border_color.a > 0:
		draw_rect(rect, Color(border_color, 0.8), false, 1.5) # Quiet status outline in the UI palette

var border_color: Color = Color(0, 0, 0, 0)

func set_border_style(color: Color):
	border_color = color
	queue_redraw()

signal item_pickup_request(item: BaseItem)

var is_floor_view: bool = false

func on_item_pickup_request(item: BaseItem):
	item_pickup_request.emit(item)
	
func _draw_port_hints():
	if not is_equipment_view or not grid_data: return
	for item in grid_data.items:
		for port in item.connectors:
			var direction: Vector2i = port.get("direction", Vector2i.ZERO)
			var from: Vector2i = item.grid_position + port.get("cell", Vector2i.ZERO)
			if _linked_ports.has(ConnectorRules.port_key(from, direction)): continue
			var target = from + direction
			if target.x < 0 or target.y < 0 or target.x >= grid_data.size.x or target.y >= grid_data.size.y: continue
			if grid_data.get_item_at(target.x, target.y) != null: continue
			# The mirror of the open port, waiting for a partner.
			var center = (Vector2(from) + Vector2(0.5, 0.5) + Vector2(direction) * 0.5) * cell_size
			var tint = ItemArt.port_color(str(port.get("color", "")))
			var start = (-Vector2(direction)).angle() + PI * 0.5
			var radius = cell_size * 0.17
			hint_layer.draw_arc(center, radius, start, start + PI, 10, Color(tint, 0.45), 1.2, true)
			hint_layer.draw_circle(center + Vector2(direction) * radius * 0.45, 1.5, Color(tint, 0.5))

func _fit_to_grid():
	var room = Vector2(grid_data.size * cell_size)
	if custom_minimum_size == room: return
	custom_minimum_size = room
	size = room

func _on_grid_changed():
	_fit_to_grid() # the bag can be sewn wider
	clear_preview()
	queue_redraw()
	refresh_view()

# Cursor Logic
func set_cursor_active(active: bool):
	if active:
		if cursor_pos == Vector2i(-1, -1):
			cursor_pos = Vector2i(0, 0)
		_update_cursor_rect()
	
	cursor_rect.visible = active

func set_cursor_pos(pos: Vector2i):
	if not grid_data: return
	cursor_pos.x = clamp(pos.x, 0, grid_data.size.x - 1)
	cursor_pos.y = clamp(pos.y, 0, grid_data.size.y - 1)
	_update_cursor_rect()

# Steps to the next cell, or past the whole item the cursor is on. Returns false
# at the edge, where the caller may go on to the neighbouring grid.
func move_cursor(direction: Vector2i) -> bool:
	if not grid_data or direction == Vector2i.ZERO: return false
	var item = get_cursor_item()
	var next = cursor_pos + direction
	while item and grid_data.get_item_at(next.x, next.y) == item: next += direction
	if not Rect2i(Vector2i.ZERO, grid_data.size).has_point(next): return false
	set_cursor_pos(next)
	return true

func _update_cursor_rect():
	if not grid_data: return
	var rect_pos = Vector2(cursor_pos.x * cell_size, cursor_pos.y * cell_size)
	cursor_rect.position = rect_pos
	cursor_rect.size = Vector2(cell_size, cell_size)
	
	# Highlight larger item if cursor is on one?
	var item = get_cursor_item()
	if item:
		cursor_rect.position = Vector2(item.grid_position.x * cell_size, item.grid_position.y * cell_size)
		cursor_rect.size = Vector2(item.get_width() * cell_size, item.get_height() * cell_size)
	cursor_changed.emit()

func get_cursor_item() -> BaseItem:
	if not grid_data: return null
	return grid_data.get_item_at(cursor_pos.x, cursor_pos.y)

# Connected Group Visual Effects
func _update_connected_group_effects():
	for overlay in connected_group_overlays:
		if overlay and is_instance_valid(overlay):
			overlay.queue_free()
	connected_group_overlays.clear()
	if pulse_timer: pulse_timer.stop() # markers stay steady; nothing blinks
	if not is_equipment_view or not grid_data:
		return
	for group in ConnectorRules.groups(_links + _crossings):
		var overlay = _create_group_overlay(group)
		if overlay:
			connected_group_overlays.append(overlay)
			if item_container:
				item_container.add_child(overlay)
			else:
				add_child(overlay)

func _create_group_overlay(group: Array) -> Control:
	if group.is_empty():
		return null
	
	# Create a container for all item outlines and fills
	var container = Control.new()
	container.mouse_filter = MOUSE_FILTER_IGNORE
	container.z_index = 20  # Children stay below the keyboard cursor (100).
	
	_add_connection_bridges(container, group)
	_add_crossing_bridges(container, group)
	_add_reaction_marks(container, group)

	# Create fill for all cells in the group
	_add_group_fill(container, group)
	
	# Create outline for each item in the group
	for item in group:
		_add_item_outline(container, item, group)
	
	return container

func _add_connection_bridges(container: Control, group: Array):
	for link in _links:
		if not group.has(link.a): continue
		var direction: Vector2i = link.direction
		var seam = (Vector2(link.from) + Vector2(0.5, 0.5) + Vector2(direction) * 0.5) * cell_size
		var tint: Color = ItemArt.port_color(link.color)
		var reach = cell_size * 0.30
		# Dark casing, the link colour, then a thin light core across the seam.
		for layer in range(3):
			var bridge = Line2D.new()
			bridge.name = "ConnectionBridge" + str(layer)
			bridge.z_index = 60 + layer
			bridge.points = PackedVector2Array([seam - Vector2(direction) * reach, seam + Vector2(direction) * reach])
			bridge.width = [cell_size * 0.30, cell_size * 0.17, 1.5][layer]
			bridge.default_color = [Color(0.03, 0.03, 0.03, 0.85), tint, Color(1, 1, 1, 0.55)][layer]
			bridge.begin_cap_mode = Line2D.LINE_CAP_ROUND
			bridge.end_cap_mode = Line2D.LINE_CAP_ROUND
			container.add_child(bridge)
		var joint = Polygon2D.new()
		joint.name = "ConnectedJoint"
		joint.z_index = 63
		joint.position = seam
		var j = cell_size * 0.09
		joint.polygon = PackedVector2Array([Vector2(0, -j), Vector2(j, 0), Vector2(0, j), Vector2(-j, 0)])
		joint.color = tint.lightened(0.5)
		container.add_child(joint)

# A crossing keeps both colours: each half of the bridge has its own port's.
func _add_crossing_bridges(container: Control, group: Array):
	for crossing in _crossings:
		if not group.has(crossing.a): continue
		var direction = Vector2(crossing.direction)
		var seam = _seam_position(crossing)
		var reach = cell_size * 0.30
		var strokes = [
			[seam - direction * reach, seam + direction * reach, cell_size * 0.30, Color(0.03, 0.03, 0.03, 0.85)],
			[seam - direction * reach, seam, cell_size * 0.17, ItemArt.port_color(crossing.colors[0])],
			[seam, seam + direction * reach, cell_size * 0.17, ItemArt.port_color(crossing.colors[1])],
		]
		for i in strokes.size():
			var stroke = Line2D.new()
			stroke.name = "CrossingBridge" + str(i)
			stroke.z_index = 60 + mini(i, 1)
			stroke.points = PackedVector2Array([strokes[i][0], strokes[i][1]])
			stroke.width = strokes[i][2]
			stroke.default_color = strokes[i][3]
			if i == 0:
				stroke.begin_cap_mode = Line2D.LINE_CAP_ROUND
				stroke.end_cap_mode = Line2D.LINE_CAP_ROUND
			container.add_child(stroke)

# Seams where two natures react carry a brass diamond (steady, like all marks).
func _add_reaction_marks(container: Control, group: Array):
	var marked = {}
	for reaction in _reactions:
		if LinkReactions.info(reaction.id).kind == "circuit" or not group.has(reaction.items[0]): continue
		for seam in reaction.seams:
			if marked.has(seam.from * 10 + seam.direction): continue
			marked[seam.from * 10 + seam.direction] = true
			for layer in 2:
				var mark = Polygon2D.new()
				mark.name = "ReactionMark" + str(layer)
				mark.z_index = 64 + layer
				mark.position = _seam_position(seam)
				var r = cell_size * [0.20, 0.13][layer]
				mark.polygon = PackedVector2Array([Vector2(0, -r), Vector2(r, 0), Vector2(0, r), Vector2(-r, 0)])
				mark.color = [Color(0.04, 0.035, 0.03), UiPalette.ACCENT.lightened(0.35)][layer]
				container.add_child(mark)

func _seam_position(joint: Dictionary) -> Vector2:
	return (Vector2(joint.from) + Vector2(0.5, 0.5) + Vector2(joint.direction) * 0.5) * cell_size

func _add_group_fill(container: Control, group: Array):
	# Create a fill for all cells in the connected group
	for item in group:
		var item_pos = item.grid_position
		for cell in item.shape:
			var world_pos = item_pos + cell
			var fill = ColorRect.new()
			fill.mouse_filter = MOUSE_FILTER_IGNORE
			fill.z_index = 49  # Below outlines but above items
			fill.color = Color(UiPalette.ACCENT, 0.06)  # Keep item names legible.
			fill.position = Vector2(world_pos.x * cell_size, world_pos.y * cell_size)
			fill.size = Vector2(cell_size, cell_size)
			fill.set_meta("is_fill", true)
			container.add_child(fill)

func _add_item_outline(container: Control, item: BaseItem, group: Array):
	var item_pos = item.grid_position
	var group_cells = {}
	
	# Build a set of all cells occupied by items in the connected group
	for group_item in group:
		var group_item_pos = group_item.grid_position
		for cell in group_item.shape:
			var world_pos = group_item_pos + cell
			group_cells[world_pos] = true
	
	# Find outline edges for each cell
	var outline_edges = []  # Array of {cell_pos, edge_direction}
	for cell in item.shape:
		var world_pos = item_pos + cell
		
		# Check each direction for outer edge
		var directions = [
			{"dir": Vector2i.UP, "edge": "top"},
			{"dir": Vector2i.DOWN, "edge": "bottom"},
			{"dir": Vector2i.LEFT, "edge": "left"},
			{"dir": Vector2i.RIGHT, "edge": "right"}
		]
		
		for d in directions:
			var neighbor_pos = world_pos + d.dir
			# Only draw edge if neighbor is not occupied by any item in the connected group
			if not group_cells.has(neighbor_pos):
				outline_edges.append({"cell_pos": world_pos, "edge": d.edge})
	
	# Create individual edge lines for each outer edge
	for edge_data in outline_edges:
		var cell_pos = edge_data.cell_pos
		var edge = edge_data.edge
		
		var line = ColorRect.new()
		line.mouse_filter = MOUSE_FILTER_IGNORE
		line.z_index = 50
		line.color = Color(UiPalette.ACCENT, 0.85)  # Steady group boundary.
		# Drawn just outside the cells so each item's own edge stays visible.
		var o = Vector2(cell_pos) * cell_size
		match edge:
			"top":
				line.position = o + Vector2(-2, -3)
				line.size = Vector2(cell_size + 4, 2)
			"bottom":
				line.position = o + Vector2(-2, cell_size + 1)
				line.size = Vector2(cell_size + 4, 2)
			"left":
				line.position = o + Vector2(-3, -2)
				line.size = Vector2(2, cell_size + 4)
			"right":
				line.position = o + Vector2(cell_size + 1, -2)
				line.size = Vector2(2, cell_size + 4)
		
		# Store reference for animation
		line.set_meta("is_outline", true)
		
		container.add_child(line)

func _on_pulse_timer():
	# Retained for existing scene connections; markers no longer blink.
	pass

# A ring where a link would form if the dragged item were dropped here.
class _LinkMarker extends Node2D:
	var color := Color.WHITE
	var other_color := Color.WHITE # differs from color on a crossing
	var facing := Vector2.RIGHT
	var radius := 8.0
	func _draw():
		draw_circle(Vector2.ZERO, radius, Color(color, 0.30))
		var start = facing.angle() + PI * 0.5 # the half towards the first port
		draw_arc(Vector2.ZERO, radius, start, start + PI, 12, Color(color.lightened(0.4), 0.95), 2.0, true)
		draw_arc(Vector2.ZERO, radius, start + PI, start + TAU, 12, Color(other_color.lightened(0.4), 0.95), 2.0, true)
		draw_circle(Vector2.ZERO, radius * 0.28, Color(1, 1, 1, 0.9))
