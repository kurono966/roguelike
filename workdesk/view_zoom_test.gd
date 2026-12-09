extends SceneTree

# Wheel / numpad +- zoom the map view, 0 / middle click restore it; the
# choice survives floor changes and costs no turn.

var failures := 0
var main
var ih

func _initialize(): call_deferred("run_test")

func check(label: String, ok: bool, detail := ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func wheel(button: int):
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	ih._unhandled_input(ev)

func key(code: int):
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	ih._unhandled_input(ev)

func settle():
	for i in 90: await process_frame

func run_test():
	root.size = Vector2i(1152, 768)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	await settle()
	ih = main.input_handler if "input_handler" in main and main.input_handler else main.get_node("InputHandler")
	var base: float = main.camera.zoom.x
	var turns: int = main._turn_count

	wheel(MOUSE_BUTTON_WHEEL_UP); wheel(MOUSE_BUTTON_WHEEL_UP)
	await settle()
	check("wheel up zooms in", main.camera.zoom.x > base * 1.25, "%.3f -> %.3f" % [base, main.camera.zoom.x])
	await root.get_texture().get_image().save_png("res://workdesk/view_zoom_in.png")

	key(KEY_0)
	await settle()
	check("0 restores", is_equal_approx(main._view_zoom, 1.0) and absf(main.camera.zoom.x - base) < 0.01, "zoom %.3f" % main.camera.zoom.x)

	key(KEY_KP_SUBTRACT); key(KEY_MINUS); wheel(MOUSE_BUTTON_WHEEL_DOWN)
	await settle()
	check("minus / wheel down zoom out", main.camera.zoom.x < base * 0.7, "zoom %.3f" % main.camera.zoom.x)
	await root.get_texture().get_image().save_png("res://workdesk/view_zoom_out.png")

	for i in 30: key(KEY_KP_ADD)
	check("zoom in is capped", is_equal_approx(main._view_zoom, main.VIEW_ZOOM_MAX), "%.2f" % main._view_zoom)
	for i in 30: wheel(MOUSE_BUTTON_WHEEL_DOWN)
	check("zoom out is capped", is_equal_approx(main._view_zoom, main.VIEW_ZOOM_MIN), "%.2f" % main._view_zoom)

	wheel(MOUSE_BUTTON_MIDDLE)
	check("middle click restores", is_equal_approx(main._view_zoom, 1.0))

	key(KEY_KP_ADD); key(KEY_KP_ADD)
	var chosen: float = main._view_zoom
	main._change_floor(1, 0)
	await settle()
	check("zoom kept across floors", is_equal_approx(main._view_zoom, chosen) and main.camera.zoom.x > base * 1.2, "view %.2f cam %.3f" % [main._view_zoom, main.camera.zoom.x])
	check("no turn spent", main._turn_count == turns, "%d -> %d" % [turns, main._turn_count])
	key(KEY_0)
	print("FAILURES: ", failures)
	quit(failures)
