extends SceneTree

var failures := 0
func check(ok: bool, msg: String):
	if not ok:
		failures += 1
		push_error(msg)
	else:
		print("ok: ", msg)

func _initialize(): call_deferred("run_test")

func press(keycode: int):
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = true
	root.push_input(ev)
	await process_frame

func run_test():
	root.size = Vector2i(1152, 768)
	var main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 10: await process_frame
	main.set_process(false)
	var gui = root.get_node("GameUI")
	gui.toggle_ui()
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://workdesk/ui_inventory_after.png")
	var inv = gui.unified_ui
	var E = inv.ActiveView.EQUIPMENT; var B = inv.ActiveView.BAG; var F = inv.ActiveView.FLOOR
	var bag_rect: Rect2 = inv._bag_panel.get_global_rect()
	var eq_rect: Rect2 = inv.equipment_view.get_parent().get_parent().get_global_rect()
	var floor_rect: Rect2 = inv.floor_view.get_parent().get_parent().get_global_rect()
	check(bag_rect.position.y > eq_rect.end.y, "bag is below equipment")
	check(absf(floor_rect.position.y - bag_rect.position.y) < 1.0, "floor and bag share the bottom row")
	check(floor_rect.position.x < bag_rect.position.x, "floor is left of bag")
	var vp := Rect2(Vector2.ZERO, Vector2(root.size))
	check(vp.encloses(eq_rect) and vp.encloses(bag_rect) and vp.encloses(floor_rect), "panels fit on screen")
	inv._set_active_view(B)
	inv.bag_view.set_cursor_pos(Vector2i(0, 0))
	inv._switch_view_toward("left"); check(inv.active_view_mode == F, "bag left -> floor")
	inv._switch_view_toward("right"); check(inv.active_view_mode == B, "floor right -> bag")
	inv._switch_view_toward("up"); check(inv.active_view_mode == E, "bag up -> equipment")
	inv._switch_view_toward("down"); check(inv.active_view_mode == B, "equipment down -> bag")
	inv._set_active_view(F)
	inv._switch_view_toward("up"); check(inv.active_view_mode == E, "floor up -> equipment")
	print("FAILURES: ", failures)
	quit(failures)
