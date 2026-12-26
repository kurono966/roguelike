extends SceneTree

# Renders the inventory with a fixed equipment layout and a drag preview, for a
# visual check of the connector look. Not a test: it needs a window, so open it
# out of the way (second monitor, unfocusable):
#   godot --screen 1 --path . --script res://workdesk/connector_capture.gd
# SHOT_DIR (absolute path) redirects the PNGs; SHOT_TAG is appended to the names.

const T = EquipmentSlot.EquipmentType

func _initialize(): call_deferred("run")

func gear(id: String, connectors: Array) -> BaseItem:
	var item: BaseItem = ItemDatabase.get_item_by_id(id)
	item.connectors.clear()
	for c in connectors:
		item.connectors.append({"cell": c[0], "direction": c[1], "color": c[2]})
	item.connectors_initialized = true
	return item

func run():
	root.size = Vector2i(1280, 800)
	var main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	main.set_process(false)
	var eq: EquipmentComponent = main.player.equipment_component
	for item in eq.equipment_data.items.duplicate(): eq.equipment_data.remove_item(item)
	for item in eq.bag_data.items.duplicate(): eq.bag_data.remove_item(item)
	var R = Vector2i.RIGHT; var L = Vector2i.LEFT; var U = Vector2i.UP; var D = Vector2i.DOWN
	var layout = [
		[gear("long_sword", [[Vector2i(0, 1), R, "red"], [Vector2i(0, 3), R, "blue"]]), Vector2i(0, 0)],
		[gear("magnum", [[Vector2i(0, 0), L, "red"], [Vector2i(1, 0), R, "red"]]), Vector2i(1, 1)],
		[gear("pistol", [[Vector2i(0, 0), L, "red"], [Vector2i(0, 0), D, "yellow"], [Vector2i(0, 0), R, "red"]]), Vector2i(3, 1)],
		[gear("leather_armor", [[Vector2i(0, 1), L, "blue"], [Vector2i(1, 0), R, "purple"]]), Vector2i(1, 2)],
		[gear("hunter_ring", [[Vector2i(0, 0), L, "purple"], [Vector2i(0, 0), U, "yellow"]]), Vector2i(3, 2)],
		[gear("round_shield", [[Vector2i(0, 0), L, "blue"], [Vector2i(1, 0), U, "yellow"]]), Vector2i(4, 3)],
		[gear("life_ring", [[Vector2i(0, 0), D, "purple"]]), Vector2i(5, 0)],
	]
	for entry in layout:
		eq.equipment_data.place_item(entry[0], entry[1].x, entry[1].y)
	var horn = gear("minotaur_horn", [[Vector2i(0, 1), L, "red"], [Vector2i(0, 0), U, "prism"]])
	eq.bag_data.place_item(horn, 0, 0)
	eq.bag_data.place_item(ItemDatabase.get_item_by_id("potion"), 2, 0)
	var gui = root.get_node("GameUI")
	gui.toggle_ui()
	for i in 6: await process_frame
	var out_dir = OS.get_environment("SHOT_DIR")
	if out_dir == "": out_dir = "res://workdesk"
	var tag = OS.get_environment("SHOT_TAG")
	var suffix = ("_" + tag) if tag != "" else ""
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/connector%s.png" % [out_dir, suffix])
	print("CAPTURE inventory")
	# A drag in progress: the horn hovering where it would link to the pistol.
	var view = gui.unified_ui.equipment_view
	var drag = {"item": horn, "origin_grid": gui.unified_ui.bag_view, "click_grid_offset": Vector2i.ZERO}
	view._can_drop_data(Vector2(4.5, 0.5) * view.cell_size, drag)
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/connector_drag%s.png" % [out_dir, suffix])
	print("CAPTURE drag")
	quit(0)
