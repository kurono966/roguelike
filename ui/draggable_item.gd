extends Control

var item: BaseItem
var parent_grid: GridInventoryView

var _pressed_time = 0
var _is_dragging = false
const LONG_PRESS_THRESHOLD = 300 # ms (Slightly shorter than 500 for better feel)

const CELL_SIZE = 32

const DragPreview = preload("res://ui/item_drag_preview.gd")

var cell_size := CELL_SIZE
var _menu_cell := Vector2i.ZERO # of its shape, where the menu was called up
var linked_ports := {} # ports of this item that are part of a link (equipment only)

func _get_drag_data(at_position):
	if not item:
		return null
	_is_dragging = true
	# The preview shows the item itself and can be turned with R / the wheel.
	var preview = DragPreview.new()
	var cell = Vector2i((at_position / cell_size).floor())
	var held = maxi(0, item.shape.find(cell))
	preview.setup(item, cell_size, held)
	set_drag_preview(preview)
	return {
		"item": item,
		"origin_grid": parent_grid,
		"click_grid_offset": Vector2i.ZERO,
		"held": held, # which cell of its shape the mouse has hold of
		"rotation": 0,
		"preview": preview,
	}

func _draw():
	if not item: return
	ItemArt.draw_body(self, item, cell_size)
	if not item.connectors.is_empty():
		ItemArt.draw_ports(self, item, cell_size, linked_ports, item.grid_position)

func _can_drop_data(at_position, data):
	if not parent_grid:
		return false
	# Convert to parent grid's local position
	# global_position is the global position of this control
	# at_position is relative to this control
	var global_pos = global_position + at_position
	var parent_local_pos = global_pos - parent_grid.global_position
	return parent_grid._can_drop_data(parent_local_pos, data)

func _drop_data(at_position, data):
	if not parent_grid:
		return
	# Convert to parent grid's local position
	var global_pos = global_position + at_position
	var parent_local_pos = global_pos - parent_grid.global_position
	parent_grid._drop_data(parent_local_pos, data)

func _has_point(point: Vector2) -> bool:
	if not item: return false
	
	var grid_x = int(floor(point.x / cell_size))
	var grid_y = int(floor(point.y / cell_size))
	
	for cell in item.shape:
		if cell.x == grid_x and cell.y == grid_y:
			return true
	return false

func _gui_input(event):
	# Only real movement: a grid redrawn under a resting mouse is not a choice.
	if event is InputEventMouseMotion and event.relative != Vector2.ZERO and parent_grid:
		parent_grid.item_hovered.emit(item, Vector2i((event.position / cell_size).floor()))
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and event.double_click and parent_grid and item.is_equippable():
		accept_event()
		parent_grid.item_quick.emit(item)
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_menu_cell = Vector2i((event.position / cell_size).floor())
			_show_context_menu()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pressed_time = Time.get_ticks_msec()
				_is_dragging = false
			elif not event.pressed: # Released
				# If duration is short and we haven't started a full drag operation
				# Godot's _get_drag_data fires when threshold is met.
				var duration = Time.get_ticks_msec() - _pressed_time
				if duration < 300 and not _is_dragging:
					# This is a click
					print("DraggableItem: Clicked (Time: ", duration, "ms) ", item.name)
					if parent_grid and parent_grid.has_method("on_item_clicked"):
						parent_grid.on_item_clicked(item, event.button_index)
				_is_dragging = false

func _show_context_menu():
	var menu_res = load("res://ui/context_menu.tscn")
	if menu_res:
		var menu = menu_res.instantiate()
		get_tree().root.add_child(menu)
		menu.item_context_action.connect(_on_context_action)
		
		var context_type = "inventory"
		if parent_grid:
			if "is_floor_view" in parent_grid and parent_grid.is_floor_view:
				context_type = "floor"
			elif "is_equipment_view" in parent_grid and parent_grid.is_equipment_view:
				context_type = "equipment"
			
		# Use viewport mouse position for proper coordinate system
		var mouse_pos = get_viewport().get_mouse_position()
		menu.show_context_menu(item, mouse_pos, context_type)
		menu.popup_hide.connect(func(): menu.queue_free())

func _on_context_action(action: String, action_item: BaseItem):
	if action_item != item: return
	
	if action == "use":
		print("ContextMenu: Use ", item.name)
		if parent_grid and parent_grid.has_method("on_item_activated"):
			parent_grid.on_item_activated(item)
	elif action == "throw":
		print("ContextMenu: Throw ", item.name)
		if parent_grid:
			parent_grid.emit_signal("item_throw_request", item)
	elif action == "equip" or action == "unequip":
		print("ContextMenu: ", action, " ", item.name)
		if parent_grid and parent_grid.has_method("on_item_right_click"):
			parent_grid.on_item_right_click(item)
	elif action == "turn":
		if parent_grid: parent_grid.item_turn.emit(item, item.grid_position + _menu_cell)
	elif action == "pickup":
		print("ContextMenu: Pickup ", item.name)
		if parent_grid and parent_grid.has_method("on_item_pickup_request"):
			parent_grid.on_item_pickup_request(item)
