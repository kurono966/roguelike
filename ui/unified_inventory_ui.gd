extends Control

const Traits = preload("res://actors/traits.gd")
const GridViewScene = preload("res://ui/grid_inventory_view.tscn")
const ItemContextMenuScript = preload("res://ui/item_context_menu.gd")
const ConnectorSummary = preload("res://ui/connector_summary.gd")
const GearCompare = preload("res://ui/gear_compare.gd")
const BagPacking = preload("res://items/bag_packing.gd")
const NOTICE_ROOM = 224.0 # kept free on the right for the "learned" cards
const EQUIPMENT_CELL_SIZE = 40 # connectors are the point of this grid: give them room

@onready var equipment_view_container = $HBoxContainer/EquipmentPanel/VBoxContainer
@onready var bag_view_container = $HBoxContainer/BagPanel/VBoxContainer

@onready var attack_label = $HBoxContainer/EquipmentPanel/VBoxContainer/StatsContainer/AttackLabel
@onready var defense_label = $HBoxContainer/EquipmentPanel/VBoxContainer/StatsContainer/DefenseLabel

@onready var detailed_stats_label = $HBoxContainer/DetailedStatsPanel/VBoxContainer/DetailedStatsLabel

var equipment_view
var connector_summary
var bag_view
var floor_view
var floor_grid_data: InventoryGridData

enum ActiveView { EQUIPMENT, BAG, FLOOR }
var active_view_mode = ActiveView.BAG

var context_menu_source_view
var current_menu # Can be Control (custom menu) or PopupMenu (Window)

var player
var _bag_panel: PanelContainer
var _bag_label: Label
var _bottom_row: HBoxContainer
var _layout: HBoxContainer
var compare: GearCompare
var _compare_due := false
var _shift_buttons := {} # way -> Button, beside the heading of the equipment
# The item being moved with the keyboard, in the form of a mouse drag's data.
var carried: Dictionary = {}
# Turned in place and paid for: until another turn passes, turning it on is free.
var _turned_item: BaseItem

func _input(event):
	if not visible:
		return

	# If context menu is open, pass specific navigation/cancel inputs to it and block the rest
	if current_menu:
		var pass_to_menu = false
		if event is InputEventKey and event.pressed:
			match event.keycode:
				KEY_UP, KEY_DOWN, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE, KEY_SPACE:
					pass_to_menu = true
			if event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down") or event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel"):
				pass_to_menu = true
		
		if pass_to_menu:
			return # Let the child context menu handle it
		else:
			if event is InputEventKey:
				get_viewport().set_input_as_handled()
			return

	# An item in hand takes the keys until it is put down.
	if not carried.is_empty():
		if event is InputEventMouseButton and event.pressed: stop_carrying()
		elif event is InputEventKey:
			if event.pressed: _carry_key(event)
			get_viewport().set_input_as_handled()
			return

	# Turn the dragged item with R or the mouse wheel.
	if get_viewport().gui_is_dragging():
		var step = 0
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
			step = -1 if event.shift_pressed else 1
		elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			step = 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
		if step != 0 and rotate_dragged(step):
			get_viewport().set_input_as_handled()
			return

	# Close UI on escape, cancel action or toggle_inventory
	if event.is_action_pressed("toggle_inventory") or event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE):
		GameUI.toggle_ui()
		get_viewport().set_input_as_handled()
		return

	if event is InputEventKey and event.pressed and _shift_key(event):
		get_viewport().set_input_as_handled()
		return

	if event is InputEventKey and event.pressed:
		var target_view = _get_active_view()
		if target_view:
			var dir = _direction_of(event)
			if dir != Vector2i.ZERO:
				if not target_view.move_cursor(dir) and (dir.x == 0 or dir.y == 0):
					_switch_view_toward({Vector2i.LEFT: "left", Vector2i.RIGHT: "right", Vector2i.UP: "up", Vector2i.DOWN: "down"}[dir])
				get_viewport().set_input_as_handled()
				return
			
			# Accept Action (Show context menu)
			if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
				var item = target_view.get_cursor_item()
				if item:
					var cursor_screen_pos = _get_cursor_screen_position(target_view)
					var is_equipped = (active_view_mode == ActiveView.EQUIPMENT)
					var is_floor_item = (active_view_mode == ActiveView.FLOOR)
					_show_context_menu(item, cursor_screen_pos, is_equipped, target_view, is_floor_item)
				get_viewport().set_input_as_handled()
				return
				
			# R turns the item under the cursor, around the cursor cell.
			if event.keycode == KEY_R and not event.echo:
				rotate_cursor_item(-1 if event.shift_pressed else 1)
				get_viewport().set_input_as_handled()
				return

			# E puts the item on or takes it off; the numbers pick another way.
			if event.keycode in [KEY_E, KEY_1, KEY_2, KEY_3] and not event.echo:
				if not is_throw_mode:
					quick_move(target_view.get_cursor_item(), target_view, maxi(0, event.keycode - KEY_1) if event.keycode != KEY_E else 0)
				get_viewport().set_input_as_handled()
				return

			if event.keycode == KEY_T and not event.echo:
				tidy_bag()
				get_viewport().set_input_as_handled()
				return

			if event.keycode == KEY_M and not event.echo:
				if not is_throw_mode: pick_up_cursor_item()
				get_viewport().set_input_as_handled()
				return

			# Space key handles toggle close
			if event.keycode == KEY_SPACE:
				GameUI.toggle_ui()
				get_viewport().set_input_as_handled()
				return
				
			# Delete / Backspace key to drop?
			if event.keycode == KEY_DELETE or event.is_action_pressed("ui_text_delete"):
				pass
		
		# Consume all other key inputs when inventory is active
		get_viewport().set_input_as_handled()

# ------------------------------------------------- putting on and taking off

# Puts the bag's things close together. Costs no time, like moving them by hand.
func tidy_bag():
	if player == null or player.equipment_component == null: return
	_say("鞄の中を整えた。" if BagPacking.tidy(player.equipment_component.bag_data) else "鞄の中はもう整っている。", Color(0.8, 0.8, 0.8))

# All that is worn, moved as one: to make room at a side without taking the links
# apart. Nothing changes by it, so it costs no time either.
func shift_equipment(by: Vector2i) -> bool:
	if player == null or player.equipment_component == null: return false
	var item = equipment_view.get_cursor_item()
	if not player.equipment_component.equipment_data.shift(by): return false
	if item != null and carried.is_empty(): equipment_view.set_cursor_pos(equipment_view.cursor_pos + by)
	if not carried.is_empty(): _show_carried()
	_update_shift_buttons()
	_queue_compare()
	return true

# Shift with a direction, whichever of the grids the cursor is in.
func _shift_key(event: InputEventKey) -> bool:
	if not event.shift_pressed: return false
	var way = _direction_of(event)
	if way == Vector2i.ZERO: return false
	if get_viewport().gui_is_dragging(): return true # it would pull the item from under the mouse
	if not shift_equipment(way) and not event.echo and player and player.equipment_component:
		_say("ずらす装備がない。" if player.equipment_component.equipment_data.items.is_empty() else "これ以上は、そちらへずらせない。", Color.GRAY)
	return true

func _build_shift_buttons():
	var heading: Label = equipment_view_container.get_node("Label")
	var row = HBoxContainer.new()
	row.name = "Heading"
	row.add_theme_constant_override("separation", 2)
	equipment_view_container.add_child(row)
	equipment_view_container.move_child(row, 0)
	heading.reparent(row)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title = Label.new()
	title.text = "ずらす"
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	row.add_child(title)
	for entry in [["←", Vector2i.LEFT, "左"], ["↑", Vector2i.UP, "上"], ["↓", Vector2i.DOWN, "下"], ["→", Vector2i.RIGHT, "右"]]:
		var button = Button.new()
		button.text = entry[0]
		button.focus_mode = Control.FOCUS_NONE # the keys belong to the grids
		button.custom_minimum_size = Vector2(24, 20)
		button.tooltip_text = "装備をまとめて%sへずらす（Shift＋%s）\n並びも接続もそのまま。ターンはかからない" % [entry[2], entry[0]]
		button.add_theme_font_size_override("font_size", 13)
		UiPalette.style_button(button)
		for look in ["normal", "hover", "pressed", "disabled"]:
			var box = button.get_theme_stylebox("normal" if look == "disabled" else look).duplicate()
			box.content_margin_left = 4; box.content_margin_right = 4; box.content_margin_top = 0; box.content_margin_bottom = 0
			button.add_theme_stylebox_override(look, box)
		button.add_theme_color_override("font_disabled_color", UiPalette.TEXT_FAINT)
		button.pressed.connect(shift_equipment.bind(entry[1]))
		row.add_child(button)
		_shift_buttons[entry[1]] = button

func _update_shift_buttons():
	var worn = player.equipment_component.equipment_data if player and player.equipment_component else null
	for way in _shift_buttons: _shift_buttons[way].disabled = worn == null or not worn.can_shift(way)

# One key, one turn: on (into free room, or in exchange for what is worn) or
# off. `choice` is the line of the comparison to follow.
func quick_move(item: BaseItem, view, choice := 0) -> bool:
	if item == null or view == null or not _may_act(): return false
	var gear = player.equipment_component
	if not item.is_equippable():
		_say("%sは装備できない。" % item.name)
		return false
	var plan: Dictionary
	if view == equipment_view:
		if choice > 0: return false
		plan = GearSwap.take_off(item, gear.equipment_data, gear.bag_data)
	else:
		var from = view.grid_data
		var options = GearSwap.options(player, item, from, null if view.is_floor_view else from)
		if options.is_empty():
			_say("%sを装備できる場所がない。" % item.name)
			return false
		if choice >= options.size(): return false
		plan = options[choice].plan
	if not plan.ok:
		_say("%s。" % plan.reason)
		return false
	GearSwap.apply(plan)
	_on_gear_moved(plan)
	return true

func _may_act() -> bool:
	if not player or not player.equipment_component: return false
	var main = player.get_parent()
	return not (main and "_current_game_state" in main and main._current_game_state != main.TurnPhase.PLAYER_TURN)

func _say(text: String, color := Color(1.0, 0.6, 0.3)):
	if has_node("/root/LogUI"): get_node("/root/LogUI").add_log(text, color)

# After any move: settle what came from or goes to the floor, then a turn passes.
func _on_gear_moved(plan: Dictionary):
	var item: BaseItem = plan.item
	var from_floor = item.has_meta("world_item_ref")
	if from_floor:
		_remove_world_item_of(item)
		item.remove_meta("world_item_ref")
		_say(("%s を装備した" if plan.to.equipment_only else "%s を拾った") % item.name, Color(0.5, 1.0, 1.0))
		# A villager's belongings: the owner may see the theft, as when picked up.
		if VillageLife.is_owned(item): VillageLife.on_item_taken(player.get_parent(), item)
	for d in plan.displaced:
		if d.to != null: continue
		player.get_parent().place_item_at_player(d.item)
		_say("鞄がいっぱいなので %s を足元に置いた" % d.item.name, Color(0.8, 0.8, 0.8))
	_refresh_floor_items()
	_update_stats()
	if player and player.has_method("trigger_turn_end"):
		player.trigger_turn_end("equip" if from_floor and plan.to.equipment_only else "inventory_move")

# ---------------------------------------------------- moving with the keyboard

func pick_up_cursor_item() -> bool:
	var view = _get_active_view()
	var item: BaseItem = view.get_cursor_item() if view else null
	if item == null: return false
	carried = {"item": item, "origin_grid": view, "click_grid_offset": Vector2i.ZERO, "rotation": 0}
	view.cursor_pos = item.grid_position
	compare.show_hints(true)
	_show_carried()
	return true

func _show_carried():
	for view in [equipment_view, bag_view, floor_view]:
		view.clear_preview()
		view.set_cursor_active(false)
	var view = _get_active_view()
	view.cursor_pos = view.fit_position(carried.item, carried.rotation, view.cursor_pos)
	view.preview_drop(carried, view.cursor_pos, true)

# Letting go without putting it down: the cursor goes back to where it lies.
func stop_carrying(go_back := true):
	if carried.is_empty(): return
	var item: BaseItem = carried.item
	var origin = carried.origin_grid
	carried = {}
	if go_back and origin.grid_data and item in origin.grid_data.items:
		_set_active_view([equipment_view, bag_view, floor_view].find(origin))
		origin.cursor_pos = item.grid_position + item.shape[0]
	for view in [equipment_view, bag_view, floor_view]: view.clear_preview()
	compare.show_hints(false)
	var view = _get_active_view()
	view.set_cursor_active(true)
	view.set_cursor_pos(view.cursor_pos)

func put_down() -> bool:
	if carried.is_empty() or not _may_act(): return false
	var view = _get_active_view()
	if view == floor_view:
		if carried.origin_grid == floor_view:
			stop_carrying()
			return true
		if player.get_parent().get_item_at_player_position():
			_say("このマスには既にアイテムがあります", Color.GRAY)
			return false
	else:
		var plan = view.plan_drop(carried, view.cursor_pos)
		if not plan.ok:
			_say("%s。" % plan.reason)
			return false
	var data = carried
	stop_carrying(false)
	return view.drop_at(data, view.cursor_pos)

func _carry_key(event: InputEventKey):
	if event.is_action_pressed("toggle_inventory") or event.is_action_pressed("ui_cancel") or event.keycode == KEY_ESCAPE:
		stop_carrying()
		return
	if event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_M] and not event.echo:
		put_down()
		return
	if event.keycode == KEY_R and not event.echo:
		carried.rotation = posmod(carried.rotation + (-1 if event.shift_pressed else 1), 4)
		_show_carried()
		return
	if _shift_key(event): return
	var dir = _direction_of(event)
	if dir != Vector2i.ZERO: _move_carried(dir)

func _move_carried(dir: Vector2i):
	var view = _get_active_view()
	var last: Vector2i = view.last_position(carried.item, carried.rotation)
	var pos: Vector2i = view.cursor_pos
	var toward = ""
	if dir.y == 0 and (pos.x == 0 if dir.x < 0 else pos.x == last.x): toward = "left" if dir.x < 0 else "right"
	elif dir.x == 0 and (pos.y == 0 if dir.y < 0 else pos.y == last.y): toward = "up" if dir.y < 0 else "down"
	if toward == "":
		view.cursor_pos = view.fit_position(carried.item, carried.rotation, pos + dir)
	else:
		var before = active_view_mode
		_switch_view_toward(toward)
		if active_view_mode == before: return
		# Come in at the side that was left, as if the grids were one.
		view = _get_active_view()
		last = view.last_position(carried.item, carried.rotation)
		view.cursor_pos = Vector2i(
			last.x if toward == "left" else (0 if toward == "right" else mini(pos.x, last.x)),
			last.y if toward == "up" else (0 if toward == "down" else mini(pos.y, last.y)))
	_show_carried()

func _direction_of(event: InputEvent) -> Vector2i:
	var numpad_dir = InputHandler._get_numpad_direction(event)
	if numpad_dir != Vector2.ZERO: return Vector2i(numpad_dir)
	for action in [["ui_up", Vector2i.UP], ["ui_down", Vector2i.DOWN], ["ui_left", Vector2i.LEFT], ["ui_right", Vector2i.RIGHT],
			["ui_up_left", Vector2i(-1, -1)], ["ui_up_right", Vector2i(1, -1)], ["ui_down_left", Vector2i(-1, 1)], ["ui_down_right", Vector2i(1, 1)]]:
		if event.is_action_pressed(action[0], true): return action[1]
	return Vector2i.ZERO

# ------------------------------------------------------------- the comparison

func _queue_compare():
	if _compare_due: return
	_compare_due = true
	_refresh_compare.call_deferred()

func _refresh_compare():
	_compare_due = false
	if not is_visible_in_tree() or compare == null: return
	for held_over in [equipment_view, bag_view]:
		if held_over._preview_plan.is_empty(): continue
		compare.show_placement(held_over._preview_plan)
		return
	# Over the floor an item in hand is still the one to look at.
	var view = _get_active_view() if carried.is_empty() else carried.origin_grid
	var item = carried.get("item", view.get_cursor_item() if view else null)
	compare.show_item(player, item, view, view == equipment_view)

# The mouse chooses too: what it moves over is what the keys act on.
func _on_item_hovered(item: BaseItem, cell: Vector2i, view):
	if current_menu or not carried.is_empty() or view.get_cursor_item() == item and view == _get_active_view(): return
	_set_active_view([equipment_view, bag_view, floor_view].find(view))
	view.set_cursor_pos(item.grid_position + cell)

func _on_view_previewing(view):
	for other in [equipment_view, bag_view, floor_view]:
		if other != view: other.clear_preview()
	_queue_compare()

func rotate_dragged(step: int) -> bool:
	var data = get_viewport().gui_get_drag_data()
	if typeof(data) != TYPE_DICTIONARY or not data.has("item"): return false
	data["rotation"] = posmod(int(data.get("rotation", 0)) + step, 4)
	var preview = data.get("preview")
	if is_instance_valid(preview): preview.set_turns(data.rotation)
	# Re-evaluate the drop under the mouse without waiting for it to move.
	var mouse = get_viewport().get_mouse_position()
	for view in [equipment_view, bag_view, floor_view]:
		if is_instance_valid(view) and view.get_global_rect().has_point(mouse):
			view._can_drop_data(view.get_local_mouse_position(), data)
	return true

# Turns the item under the keyboard cursor. Returns whether it turned.
func rotate_cursor_item(step: int = 1) -> bool:
	var view = _get_active_view()
	return view != null and turn_in_place(view, view.get_cursor_item(), view.cursor_pos, step)

# Turns an item where it lies, keeping the pivot cell inside it. Costs one turn
# like any rearrangement, however many times it is turned before anything else.
func turn_in_place(view, item: BaseItem, pivot: Vector2i, step: int = 1) -> bool:
	if view == floor_view or item == null or not item.can_turn() or not item in view.grid_data.items: return false
	var paid = item == _turned_item
	if not paid and not _may_act(): return false
	var grid: InventoryGridData = view.grid_data
	var origin = item.grid_position
	# rotate() keeps the order of shape cells, so the cell under the cursor can
	# be followed through the turn and kept under the cursor.
	var held = item.shape.find(pivot - origin)
	grid.remove_item(item)
	var turns = posmod(step, 4)
	for i in turns: item.rotate()
	var spots = []
	if held >= 0: spots.append(pivot - item.shape[held])
	for cell in item.shape: spots.append(pivot - cell)
	spots.append(origin)
	for spot in spots:
		if grid.can_place_item(item, spot.x, spot.y):
			grid.place_item(item, spot.x, spot.y)
			# Where it could not be turned about the pivot, the cursor goes along.
			var kept = item.shape.has(pivot - spot)
			view.set_cursor_pos(pivot if kept else spot + item.shape[maxi(0, held)])
			_update_stats()
			if not paid and player.has_method("trigger_turn_end"):
				if not player.turn_end_triggered.is_connected(_on_turn_spent): player.turn_end_triggered.connect(_on_turn_spent)
				player.trigger_turn_end("inventory_move")
				_turned_item = item
			return true
	for i in 4 - turns: item.rotate()
	grid.place_item(item, origin.x, origin.y)
	if has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("回転させる隙間がない。", Color.GRAY)
	return false

func _on_turn_spent(): _turned_item = null

func _get_active_view() -> Control:
	match active_view_mode:
		ActiveView.EQUIPMENT: return equipment_view
		ActiveView.BAG: return bag_view
		ActiveView.FLOOR: return floor_view
	return null

# Edge navigation follows the two-row layout:
#   EQUIPMENT  STATS
#   FLOOR      BAG
const VIEW_NEIGHBORS = {
	ActiveView.EQUIPMENT: {"right": ActiveView.BAG, "down": ActiveView.BAG},
	ActiveView.FLOOR: {"right": ActiveView.BAG, "up": ActiveView.EQUIPMENT},
	ActiveView.BAG: {"left": ActiveView.FLOOR, "up": ActiveView.EQUIPMENT},
}

func _switch_view_toward(direction: String):
	var next = VIEW_NEIGHBORS.get(active_view_mode, {}).get(direction, -1)
	if next != -1 and next != active_view_mode:
		_set_active_view(next)


func _set_active_view(mode: int):
	# Deactivate old cursor
	var old_view = _get_active_view()
	if old_view: old_view.set_cursor_active(false)
	
	active_view_mode = mode
	
	# Activate new cursor
	var new_view = _get_active_view()
	if new_view: 
		new_view.set_cursor_active(true)
		# Ensure cursor is in valid pos?
		if new_view.cursor_pos.x == -1:
			new_view.set_cursor_pos(Vector2i(0, 0))


func _apply_style():
	var dim := StyleBoxFlat.new()
	dim.bg_color = UiPalette.DIM
	$Panel.add_theme_stylebox_override("panel", dim)
	for panel_name in ["EquipmentPanel", "DetailedStatsPanel", "BagPanel"]:
		var p: PanelContainer = $HBoxContainer.get_node(panel_name)
		p.add_theme_stylebox_override("panel", UiPalette.modal_style(14))
		p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	UiPalette.style_heading($HBoxContainer/EquipmentPanel/VBoxContainer/Label, "EQUIPMENT")
	UiPalette.style_heading($HBoxContainer/DetailedStatsPanel/VBoxContainer/Label, "STATS")
	UiPalette.style_heading($HBoxContainer/BagPanel/VBoxContainer/Label, "BAG")
	for l in [$HBoxContainer/EquipmentPanel/VBoxContainer/Label, $HBoxContainer/DetailedStatsPanel/VBoxContainer/Label, $HBoxContainer/BagPanel/VBoxContainer/Label]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	attack_label.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	defense_label.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	$HBoxContainer/EquipmentPanel/VBoxContainer/StatsContainer.alignment = BoxContainer.ALIGNMENT_BEGIN
	_build_two_row_layout()
	detailed_stats_label.fit_content = true
	detailed_stats_label.bbcode_enabled = true
	detailed_stats_label.add_theme_color_override("default_color", UiPalette.TEXT)


## Two rows: equipment + stats on top, floor + bag below.
func _build_two_row_layout():
	var top_row: HBoxContainer = $HBoxContainer
	_bag_panel = top_row.get_node("BagPanel")
	_bag_label = _bag_panel.get_node("VBoxContainer/Label")

	_layout = HBoxContainer.new()
	_layout.name = "Layout"
	_layout.add_theme_constant_override("separation", 12)
	_layout.set_anchors_preset(Control.PRESET_CENTER)
	_layout.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_layout.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_layout)
	var layout := VBoxContainer.new()
	layout.name = "Grids"
	layout.add_theme_constant_override("separation", 12)
	_layout.add_child(layout)
	compare = GearCompare.new()
	_layout.add_child(compare)
	_layout.resized.connect(_place_layout)
	resized.connect(_place_layout)

	remove_child(top_row)
	layout.add_child(top_row)
	top_row.set_anchors_preset(Control.PRESET_TOP_LEFT)
	top_row.add_theme_constant_override("separation", 12)

	_bottom_row = HBoxContainer.new()
	_bottom_row.name = "BottomRow"
	_bottom_row.add_theme_constant_override("separation", 12)
	layout.add_child(_bottom_row)
	top_row.remove_child(_bag_panel)
	_bottom_row.add_child(_bag_panel)

	# Equipment hugs its grid; stats takes the spare width of the top row.
	top_row.get_node("EquipmentPanel").size_flags_horizontal = Control.SIZE_FILL
	top_row.get_node("DetailedStatsPanel").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bag_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

# Centred, but never so far right that a notice has nowhere to go.
func _place_layout():
	var spare = size.x - _layout.size.x
	var shift = clampf(NOTICE_ROOM - spare * 0.5, 0.0, maxf(0.0, spare * 0.5 - 12.0))
	_layout.offset_left = -_layout.size.x * 0.5 - shift
	_layout.offset_right = _layout.size.x * 0.5 - shift

func _ready():
	_apply_style()
	_build_shift_buttons()
	# Create views
	equipment_view = GridViewScene.instantiate()
	equipment_view.is_equipment_view = true
	equipment_view.cell_size = EQUIPMENT_CELL_SIZE
	equipment_view_container.add_child(equipment_view)
	connector_summary = ConnectorSummary.new()
	connector_summary.name = "ConnectorSummary"
	equipment_view_container.add_child(connector_summary)
	
	bag_view = GridViewScene.instantiate()
	bag_view.is_equipment_view = false
	bag_view_container.add_child(bag_view)
	
	# Create Floor Panel dynamically
	var floor_panel = PanelContainer.new()
	floor_panel.name = "FloorPanel"
	floor_panel.custom_minimum_size = Vector2(250, 0) # Similar width to others
	
	# Add Label
	var vbox = VBoxContainer.new()
	var label = Label.new()
	UiPalette.style_heading(label, "FLOOR")
	floor_panel.add_theme_stylebox_override("panel", UiPalette.modal_style(14))
	floor_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	vbox.add_child(label)
	floor_panel.add_child(vbox)
	
	# Bottom row: floor first, then bag.
	floor_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bottom_row.add_child(floor_panel)
	_bottom_row.move_child(floor_panel, 0)
	
	floor_view = GridViewScene.instantiate()
	floor_view.is_floor_view = true
	vbox.add_child(floor_view)
	
	# Connect signals
	equipment_view.connect("item_action", _on_item_action)
	bag_view.connect("item_action", _on_item_action)
	floor_view.connect("item_action", _on_floor_item_action) # Right click (Use/Equip) on floor
	
	equipment_view.connect("item_throw_request", _on_item_throw_request)
	bag_view.connect("item_throw_request", _on_item_throw_request)
	floor_view.connect("item_throw_request", _on_item_throw_request) # Can throw from floor? Maybe.

	# Pickup signal
	floor_view.connect("item_pickup_request", _on_floor_item_pickup)
	
	# Connect activate (Use) - Pass view info for context menu
	equipment_view.connect("item_activated", _on_view_item_activated.bind(equipment_view, true))
	bag_view.connect("item_activated", _on_view_item_activated.bind(bag_view, false))
	floor_view.connect("item_activated", _on_view_item_activated.bind(floor_view, false))

	# Connect clicked (Selection / Throw Mode)
	equipment_view.connect("item_clicked", _on_view_item_clicked.bind(equipment_view, true))
	bag_view.connect("item_clicked", _on_view_item_clicked.bind(bag_view, false))
	floor_view.connect("item_clicked", _on_view_item_clicked.bind(floor_view, false))

	for view in [equipment_view, bag_view, floor_view]:
		view.gear_moved.connect(_on_gear_moved)
		view.previewing.connect(_on_view_previewing)
		view.cursor_changed.connect(_queue_compare)
		view.item_hovered.connect(_on_item_hovered.bind(view))
		view.item_quick.connect(func(item): if not is_throw_mode: quick_move(item, view))
		view.item_turn.connect(func(item, cell): if not is_throw_mode: turn_in_place(view, item, cell))
	visibility_changed.connect(func():
		if not visible:
			stop_carrying()
			_turned_item = null)
	

func initialize(p_player):
	player = p_player
	if not player:
		print("UnifiedUI: Initialize called with null player!")
		return
		
	var eq_comp = player.get_node_or_null("EquipmentComponent")
	if eq_comp:
		print("UnifiedUI: Initializing with player data. Bag items: ", eq_comp.bag_data.items.size())
		equipment_view.set_grid_data(eq_comp.equipment_data)
		bag_view.set_grid_data(eq_comp.bag_data)
		
		if not eq_comp.equipment_data.grid_changed.is_connected(_update_stats):
			eq_comp.equipment_data.grid_changed.connect(_update_stats)

		if not player.inventory_bonus_changed.is_connected(_on_inventory_bonus_changed):
			player.inventory_bonus_changed.connect(_on_inventory_bonus_changed)

		_update_stats()
		var bonus = player.get_inventory_bonus_state()
		_on_inventory_bonus_changed(bonus)
		
		if not eq_comp.bag_data.grid_changed.is_connected(_queue_compare):
			eq_comp.bag_data.grid_changed.connect(_queue_compare)
		# Connect floor drop signal
		if not floor_view.item_drop_to_floor.is_connected(_on_item_drop_to_floor):
			floor_view.item_drop_to_floor.connect(_on_item_drop_to_floor)
		
		# キーボード操作を有効にするためにフォーカスを設定
		call_deferred("_set_initial_focus")
			
	else:
		print("UnifiedUI: Player has no equipment component!")

	_refresh_floor_items()
	
	# Activate Cursor
	_set_active_view(active_view_mode)

func _set_initial_focus():
	# アクティブなビューにフォーカスを設定
	var active = _get_active_view()
	if active:
		active.grab_focus()
		# カーソルを初期位置に設定して表示
		active.set_cursor_pos(Vector2i(0, 0))
		active.set_cursor_active(true)
		print("UnifiedUI: Focus set to active view, cursor visible")
	else:
		print("UnifiedUI: No active view to focus")

func _refresh_floor_items():
	# Find items at player position
	if not player: return
	
	var found_items = []
	var world_items = get_tree().get_nodes_in_group("items")
	
	# Snap player pos to grid for comparison (assuming world items are also snapped or close)
	# WorldItem.position is usually centered/snapped. _spawn_enemies loops snaped it?
	# main.gd usually sets position = grid * TILE_SIZE.
	# player.gd sets position = grid * TILE_SIZE.
	# So exact match should work? Or distance check.
	var p_pos = player.position
	
	for wi in world_items:
		if not is_instance_valid(wi) or wi.is_queued_for_deletion():
			continue
		if wi is Node2D:
			if wi.position.distance_to(p_pos) < 16.0: # Half tile tolerance
				if "item_data" in wi and wi.item_data:
					# Attach reference to WorldItem node for removal later
					wi.item_data.set_meta("world_item_ref", wi)
					found_items.append(wi.item_data)
	
	# Create temporary grid data
	# Calculate required size
	var total_area = 0
	for item in found_items:
		total_area += item.get_width() * item.get_height()
	
	var grid_width = 8
	var min_height = ceil(float(total_area) / grid_width)
	var grid_height = max(4, int(min_height) + 2) # Base 4, plus buffer for packing efficiency
	
	# Attempt to fit. If fails, we might need a retry loop or just big enough buffer.
	# For now, generous buffer.
	
	floor_grid_data = InventoryGridData.new(Vector2i(grid_width, grid_height))
	
	var placed_items = []
	for item in found_items:
		var pos = floor_grid_data.find_free_space(item)
		if pos != Vector2i(-1, -1):
			floor_grid_data.place_item(item, pos.x, pos.y)
			placed_items.append(item)
		else:
			print("UnifiedUI: Failed to place floor item ", item.name, " in grid size ", grid_width, "x", grid_height)
			# Fallback: Expansion or just ignore for now (User request implies they want to see ALL)
			# Recalculate with larger height? for simple case, let's just make it huge if needed or depend on buffer.
			# With +2 rows buffer, usually fits unless very large items.
			pass
			
	floor_view.set_grid_data(floor_grid_data)

# The packing state as a frame in the UI's own colours (brass for perfect).
const PACKING_BORDER = {"perfect": UiPalette.ACCENT, "good": UiPalette.GOOD, "average": UiPalette.LINE, "bad": UiPalette.BAD}

func _on_inventory_bonus_changed(bonus_data):
	equipment_view.set_border_style(PACKING_BORDER.get(bonus_data.get("state", "average"), UiPalette.LINE))
	_update_stats()

var is_throw_mode = false

func set_throw_mode(enabled: bool):
	is_throw_mode = enabled
	# Optional: Visual indicator?
	var label = _bag_label
	if not label: return

	if is_throw_mode:
		label.text = "THROW — 投げるアイテムを選択"
		label.add_theme_color_override("font_color", UiPalette.BAD)
	else:
		label.text = "BAG"
		label.add_theme_color_override("font_color", UiPalette.ACCENT)

func _on_view_item_clicked(item, button_index, source_view, is_equipped):
	if button_index == MOUSE_BUTTON_LEFT:
		if is_throw_mode:
			print("UnifiedUI: Clicked in throw mode -> Throwing ", item.name)
			_throw_item(item)
			set_throw_mode(false)
			return

func _on_view_item_activated(item, source_view, is_equipped):
	print("UnifiedUI: Executing item action ", item.name)
	
	if is_throw_mode:
		_throw_item(item)
		set_throw_mode(false) # Reset after selection
		return
	
	# シグナル経由（ダブルクリックやメニューからの実行）はアクションを実行する
	
	if is_equipped:
		# 装備中なら外す
		quick_move(item, equipment_view)
	elif source_view == floor_view:
		# 床アイテムのデフォルトアクション
		if item.is_equippable():
			quick_move(item, floor_view)
		else:
			# 消費アイテム等はそのまま使用（拾わずに使用）
			_use_off_floor(item)
	else:
		# バッグ内
		if item.is_equippable():
			quick_move(item, bag_view)
		else:
			_use_item(item)

func _on_floor_item_pickup(item):
	print("UnifiedUI: Pickup request ", item.name)
	var eq_comp = player.equipment_component
	if eq_comp and eq_comp.add_to_bag(item):
		_remove_world_item_of(item)
		_refresh_floor_items()
		_update_stats()
		# Add log? "Picked up X"
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("%s を拾った" % item.name, Color(0.5, 1.0, 1.0))
		player.trigger_turn_end("pickup")
	else:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("インベントリがいっぱいです", Color(1, 0.5, 0.5))

func _on_floor_item_action(item):
	quick_move(item, floor_view)

func _remove_world_item_of(item: BaseItem):
	if item.has_meta("world_item_ref"):
		var wi = item.get_meta("world_item_ref")
		if is_instance_valid(wi):
			# Gone at once: something else may be put down here this very moment.
			for group in wi.get_groups(): wi.remove_from_group(group)
			wi.queue_free()
	# Taking a villager's belongings from the floor may be seen by them.
	if player and VillageLife.is_owned(item):
		VillageLife.on_item_taken(player.get_parent(), item)

func _update_stats():
	if not player: return
	attack_label.text = "攻撃 %d" % player.attack_power
	defense_label.text = "防御 %d" % player.defense_power
	var eq = player.equipment_component
	var counts = eq.get_connector_bonus() if eq else {}
	var affinity = eq.get_connector_affinities() if eq else {}
	if connector_summary: connector_summary.refresh(counts, affinity)
	_update_shift_buttons()
	detailed_stats_label.text = _stats_text(counts, affinity)
	_queue_compare()

func _stats_text(counts: Dictionary, affinity: Dictionary) -> String:
	var dim = UiPalette.TEXT_DIM.to_html(false)
	var head = UiPalette.ACCENT.to_html(false)
	var lines = []
	lines.append("[color=#%s]能力[/color]" % head)
	lines.append("力 %d　技 %d　知力 %d" % [player.get_total_strength(), player.get_total_dexterity(), player.get_total_intelligence()])
	lines.append("命中 %.1f%%　会心 %.1f%%　貫通 %.1f%%" % [clamp(player.hit_rate, 0.0, 1.0) * 100.0, clamp(player.crit_rate, 0.0, 1.0) * 100.0, clamp(player.penetration_rate, 0.0, 1.0) * 100.0])
	var hp_line = "最大HP %d　最大MP %d　Lv %d" % [player.max_hp, player.max_mp, player.level]
	if player.initial_hp_bonus > 0: hp_line += "（初期HP+%d）" % player.initial_hp_bonus
	lines.append(hp_line)
	var traits = Traits.lent(player).map(func(id): return Traits.KINDS[id].name)
	if not traits.is_empty(): lines.append("[color=#%s]特性　%s[/color]" % [dim, "・".join(traits)])
	var reactions = player.equipment_component.get_link_reactions() if player.equipment_component else []
	if not reactions.is_empty():
		lines.append("")
		lines.append("[color=#%s]星座[/color]" % head)
		for reaction in reactions:
			var entry = LinkReactions.info(reaction.id)
			lines.append("◆%s　[color=#%s]%s[/color]" % [entry.name, dim, LinkReactions.effect_text(reaction.id, affinity)])
	lines.append("")
	lines.append("[color=#%s]接続[/color]" % head)
	if int(counts.get("total", 0)) == 0:
		lines.append("[color=#%s]同じ色の端子を向かい合わせると接続（R / ホイールで回転）[/color]" % dim)
	for color in ConnectorRules.COLORS:
		var n = int(counts.get(color, 0))
		if n == 0 or not reactions.is_empty(): continue
		var tint = ItemArt.port_color(color).to_html(false)
		var info = ConnectorRules.describe_color(color, n, int(affinity.get(color, 0)))
		var line = "[color=#%s]%s[/color] %d本（適性%d）　%s" % [tint, ConnectorRules.NAMES[color], n, int(affinity.get(color, 0)), ConnectorRules.format_stats(ConnectorRules.effects({color: n}, affinity))]
		lines.append(line)
		# The strip under the grid shows the next step too: give way to reactions.
		if info.next != "": lines.append("　[color=#%s]%s[/color]" % [dim, info.next])
	var missing = []
	for color in ConnectorRules.COLORS:
		if int(counts.get(color, 0)) == 0: missing.append(ConnectorRules.NAMES[color])
	if missing.is_empty():
		lines.append("[color=#%s]四色調和[/color]　%s" % [head, ConnectorRules.format_stats(ConnectorRules.HARMONY)])
	elif int(counts.get("total", 0)) > 0:
		lines.append("[color=#%s]四色調和まで：%s[/color]" % [dim, "・".join(missing)])
	var bonus = player.get_inventory_bonus_state()
	if bonus.message != "":
		lines.append("")
		lines.append("[color=#%s]整頓[/color]" % head)
		lines.append(bonus.message.strip_edges())
	return "\n".join(lines)

func _on_item_action(item):
	var gear = player.equipment_component
	quick_move(item, equipment_view if gear and item in gear.equipment_data.items else bag_view)

func _on_item_throw_request(item):
	print("UnifiedUI: Throw request for ", item.name)
	
	# If item is on FLOOR, we need to pick it up logically or create temp?
	# Main targeting expects item.
	# If thrown from floor, we should remove WorldItem upon actual throw execution?
	# But targeting is async.
	# We'll handle removal in Main if we implement "throw from floor".
	# For now, let's treat it same. But we need to know source.
	
	GameUI.toggle_ui() # Hide UI
	var main_scene = get_tree().current_scene
	if main_scene.has_method("start_throw_targeting"):
		main_scene.start_throw_targeting(item) 

func _on_item_drop_to_floor(item: BaseItem, origin_grid):
	print("UnifiedUI: Dropping item to floor: ", item.name)
	
	if origin_grid == floor_view:
		# Dragged from floor and dropped on floor: do nothing, just refresh
		_refresh_floor_items()
		return
		
	# Check if there's already an item at player's position
	var main_scene = player.get_parent() if player else null
	if not main_scene or not main_scene.has_method("get_item_at_player_position"):
		print("UnifiedUI: Cannot access main scene")
		return
	
	var existing_item = main_scene.get_item_at_player_position()
	if existing_item:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("このマスには既にアイテムがあります", Color.GRAY)
		return
	
	# Remove from origin inventory
	if origin_grid and origin_grid.grid_data:
		origin_grid.grid_data.remove_item(item)
	
	# Place item at player position
	if main_scene.has_method("place_item_at_player"):
		main_scene.place_item_at_player(item)
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("%s を地面に置いた" % item.name, Color(0.8, 0.8, 0.8))
		
		# Refresh floor view
		_refresh_floor_items()
		_update_stats()

		if player and player.has_method("trigger_turn_end"):
			player.trigger_turn_end("drop:" + item.id)
 
		# If item is floor item, Main needs to know to remove it. 
		# BaseItem metadata "world_item_ref" can be used by Main!

# コンテキストメニュー関連
func _show_context_menu(item: BaseItem, screen_pos: Vector2, is_equipped: bool, source_view, is_floor_item: bool = false):
	var menu_res = load("res://ui/context_menu.tscn")
	if not menu_res:
		print("UnifiedUI: Failed to load context menu scene")
		return
		
	var menu = menu_res.instantiate()
	get_tree().root.add_child(menu)
	current_menu = menu
	
	# Connect signals
	menu.item_context_action.connect(func(action, action_item): _on_context_menu_action(action, action_item))
	
	var context_type = "inventory"
	if is_floor_item:
		context_type = "floor"
	elif is_equipped:
		context_type = "equipment"
		
	menu.show_context_menu(item, screen_pos, context_type)
	menu.popup_hide.connect(func():
		current_menu = null
		menu.queue_free()
	)
	context_menu_source_view = source_view

func _get_cursor_screen_position(view: Control) -> Vector2:
	if not view or not view.has_method("get_cursor_item"):
		return Vector2.ZERO
	
	var cursor_pos = view.cursor_pos if "cursor_pos" in view else Vector2i.ZERO
	var cell_size = view.cell_size
	var local_pos = Vector2(cursor_pos.x * cell_size, cursor_pos.y * cell_size)
	# Center of the cell
	return view.global_position + local_pos + Vector2(cell_size / 2, cell_size / 2)

func _on_context_menu_action(action: String, item: BaseItem):
	match action:
		"use":
			if context_menu_source_view == floor_view: _use_off_floor(item)
			else: _use_item(item)
		"throw":
			_throw_item(item)
		"equip":
			quick_move(item, context_menu_source_view)
		"unequip":
			quick_move(item, equipment_view)
		"turn":
			rotate_cursor_item()
		"pickup":
			_on_floor_item_pickup(item)
	
	context_menu_source_view = null

# Uses up what lies on the floor without picking it up first.
func _use_off_floor(item: BaseItem):
	if not player or not player.has_method("use_item"): return
	if item.effects.has("lamp"):
		_say("星灯は、拾ってから使おう。", Color.GRAY)
		return
	var goes_home = item.id == "scroll_return"
	if goes_home and not player.get_parent().campaign.may_read_home(): return
	# Off the floor first: the reader may leave that floor.
	_remove_world_item_of(item)
	player.use_item(item)
	_refresh_floor_items()
	_update_stats()
	if not goes_home: player.trigger_turn_end("item:" + item.id)

func _use_item(item: BaseItem):
	# バッグから消費アイテムを使用
	print("UnifiedUI: Using item: ", item.name)
	# プレイヤーのuse_itemメソッドに委譲
	if player and player.has_method("use_item"):
		player.use_item(item)
		_update_stats()

func _throw_item(item: BaseItem):
	# 投げる処理
	print("Throwing item: ", item.name)
	# item_throw_requestシグナルを発火
	if context_menu_source_view and context_menu_source_view.has_signal("item_throw_request"):
		context_menu_source_view.emit_signal("item_throw_request", item)
