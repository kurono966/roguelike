extends SceneTree

# The numpad must behave the same with NumLock on or off. With NumLock on a
# numpad key arrives as KP_<n> (with its digit); off, the same physical key
# arrives as an arrow / Home / PageUp / Clear / Insert. Both carry the same
# physical keycode.

var failures := 0
var main

const OFF_KEY = {
	KEY_KP_8: KEY_UP, KEY_KP_2: KEY_DOWN, KEY_KP_4: KEY_LEFT, KEY_KP_6: KEY_RIGHT,
	KEY_KP_7: KEY_HOME, KEY_KP_9: KEY_PAGEUP, KEY_KP_1: KEY_END, KEY_KP_3: KEY_PAGEDOWN,
	KEY_KP_5: KEY_CLEAR, KEY_KP_0: KEY_INSERT,
}
const DIRS = {
	KEY_KP_8: Vector2i(0, -1), KEY_KP_2: Vector2i(0, 1), KEY_KP_4: Vector2i(-1, 0), KEY_KP_6: Vector2i(1, 0),
	KEY_KP_7: Vector2i(-1, -1), KEY_KP_9: Vector2i(1, -1), KEY_KP_1: Vector2i(-1, 1), KEY_KP_3: Vector2i(1, 1),
}
const ACTION_FOR = {
	KEY_KP_8: "ui_up", KEY_KP_2: "ui_down", KEY_KP_4: "ui_left", KEY_KP_6: "ui_right",
	KEY_KP_7: "ui_up_left", KEY_KP_9: "ui_up_right", KEY_KP_1: "ui_down_left", KEY_KP_3: "ui_down_right",
}

func _initialize(): call_deferred("run_test")

func check(label: String, ok: bool, detail := ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func key(kp: int, numlock_on: bool, pressed := true) -> InputEventKey:
	var e = InputEventKey.new()
	e.physical_keycode = kp
	e.keycode = kp if numlock_on else OFF_KEY[kp]
	e.unicode = (48 + kp - KEY_KP_0) if numlock_on else 0
	e.pressed = pressed
	return e

func run_test():
	root.size = Vector2i(1152, 768)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 10: await process_frame

	# 1. Direction and action mapping agree in both states.
	var ih = main.input_handler
	for kp in DIRS:
		var on = key(kp, true)
		var off = key(kp, false)
		var d_on = Vector2i(ih._get_numpad_direction(on))
		var d_off = Vector2i(ih._get_numpad_direction(off))
		check("direction %s" % OS.get_keycode_string(kp), d_on == DIRS[kp] and d_off == DIRS[kp], "%s / %s" % [d_on, d_off])
		var action = ACTION_FOR[kp]
		check("action %s on/off" % action, on.is_action(action) and off.is_action(action))

	# 2. Numpad 0 resets the view zoom either way.
	check("numpad 0 resets zoom (on)", ih._get_view_zoom_factor(key(KEY_KP_0, true)) == 0.0)
	check("numpad 0 resets zoom (off)", ih._get_view_zoom_factor(key(KEY_KP_0, false)) == 0.0)
	check("numpad 5 waits either way", ih._is_numpad_wait_key(key(KEY_KP_5, true)) and ih._is_numpad_wait_key(key(KEY_KP_5, false)))

	# 3. Real moves through the input pipeline: the same step in both states.
	for e in get_nodes_in_group("enemies"): e.free()
	for n in get_nodes_in_group("npcs"): n.free()
	var C = MapDefinitions.CellType
	for x in range(10, 30):
		for y in range(10, 30):
			main._map_data[x][y] = C.FLOOR
			main._height_data[x][y] = ElevationMap.NORMAL
	main._setup_pathfinding()
	for numlock_on in [true, false]:
		for kp in DIRS:
			var start = Vector2i(20, 20)
			main.player.position = Vector2(start) * main.TILE_SIZE
			main._last_player_grid_pos = start
			for i in 3: await process_frame
			Input.parse_input_event(key(kp, numlock_on, true))
			for i in 4: await process_frame
			Input.parse_input_event(key(kp, numlock_on, false))
			var t = 0
			while t < 120 and (main._is_processing_action or ("is_moving" in main.player and main.player.is_moving)):
				await process_frame
				t += 1
			for i in 3: await process_frame
			var moved = main.tile_map.local_to_map(main.player.position) - start
			check("move %s (NumLock %s)" % [OS.get_keycode_string(kp), "on" if numlock_on else "off"], moved == DIRS[kp], str(moved))
		var turns = main.player.turn_counter
		Input.parse_input_event(key(KEY_KP_5, numlock_on, true))
		for i in 4: await process_frame
		Input.parse_input_event(key(KEY_KP_5, numlock_on, false))
		for i in 30: await process_frame
		check("numpad 5 passes a turn (NumLock %s)" % ("on" if numlock_on else "off"), main.player.turn_counter > turns, "%d -> %d" % [turns, main.player.turn_counter])

	print("FAILURES: ", failures)
	quit(failures)
