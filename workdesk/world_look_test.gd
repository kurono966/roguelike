extends SceneTree

# X looks over the world map as it does everywhere else: the cursor names the
# land, the view goes along with it to the edges, and no turn passes.

const W = MapDefinitions.WorldCell
const HALF = Vector2(16, 16)

var fails := 0
var main
var ih
var tm
var ui

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func key(code: int, echo := false):
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	ev.echo = echo
	ih._unhandled_input(ev)

func center(cell: Vector2i) -> Vector2: return Vector2(cell) * 32 + HALF

func title() -> String: return ui.tooltip_title_label.text

func run():
	seed(6)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	ih = main.input_handler
	tm = main.target_manager
	ui = root.get_node("GameUI")
	main._zoom_out_to_world_map()
	for i in 5: await process_frame
	check("the world map is open", main._is_on_world_map)
	var home: Vector2i = main._world_player_pos
	var turns = main._turn_count
	var counted = main.player.turn_counter

	check("and one looks around on it at once", tm.targeting_look and tm.targeting_travel and tm.keyboard_target_grid == home)
	check("beginning with where one stands", ui.tooltip_panel.visible and title().contains("見上げの里"), title())
	var step = KEY_RIGHT if home.x < 40 else KEY_LEFT
	var way = Vector2i.RIGHT if home.x < 40 else Vector2i.LEFT
	key(step)
	check("an arrow key moves the cursor, not the player", tm.keyboard_target_grid == home + way and main._world_player_pos == home and main.player.position == Vector2(home) * 32)
	for i in 4: key(step, true)
	check("holding it goes on", tm.keyboard_target_grid == home + way * 5, str(tm.keyboard_target_grid - home))
	await process_frame
	check("the view goes along", main.camera.position == center(tm.keyboard_target_grid), str(main.camera.position))
	var named = BiomeDefinitions.get_biome_name(main._world_map_data[tm.keyboard_target_grid.x][tm.keyboard_target_grid.y])
	check("the land there is named", title() != "" and main._world_cell_about(tm.keyboard_target_grid).begins_with(title()), "%s / %s" % [title(), named])

	for corner in [[KEY_LEFT, KEY_UP, Vector2i.ZERO], [KEY_RIGHT, KEY_DOWN, Vector2i(main.MAP_WIDTH - 1, main.MAP_HEIGHT - 1)]]:
		for i in 60: key(corner[0], i > 0)
		for i in 60: key(corner[1], i > 0)
		check("it stops at the edge %s" % corner[2], tm.keyboard_target_grid == corner[2] and ui.tooltip_panel.visible, str(tm.keyboard_target_grid))
	await process_frame
	check("and the edge is in the middle of the view", main.camera.position == center(tm.keyboard_target_grid))

	var sites = 0
	for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT:
		if main._world_map_data[x][y] != W.DUNGEON: continue
		tm.update_cursor_mouse(center(Vector2i(x, y)))
		if title() == MapDefinitions.dungeon_name(main.dungeon_at(Vector2i(x, y))) + "の入口": sites += 1
	check("every dungeon's entrance can be looked at", sites == main._dungeon_sites.size() and sites > 0, "%d of %d" % [sites, main._dungeon_sites.size()])
	var view = main.camera.position
	tm.update_cursor_mouse(center(home))
	await process_frame
	check("the mouse points without moving the view", tm.keyboard_target_grid == home and main.camera.position == view)
	tm.update_cursor_mouse(Vector2(-500, 99999))
	check("nor does it leave the map", tm.keyboard_target_grid == Vector2i(0, main.MAP_HEIGHT - 1), str(tm.keyboard_target_grid))

	key(KEY_F)
	check("what needs a place to stand is refused there", main._is_on_world_map and tm.targeting_travel)
	for by in [KEY_X, KEY_ESCAPE, KEY_SPACE, KEY_M]:
		if not main._is_on_world_map: main._zoom_out_to_world_map()
		key(step)
		key(by)
		for i in 3: await process_frame
		check("%s puts the map away" % OS.get_keycode_string(by), not main._is_on_world_map and not tm.is_active() and main._current_game_state == 0 and not tm.cursor_sprite.visible and not ui.is_visible and not ui.pause_menu.is_open)
	check("and the view returns", main.camera.position == main.player.position + HALF)
	check("no turn has passed", main._turn_count == turns and main.player.turn_counter == counted and main._world_player_pos == home and main.travel.goal == null)

	# Inside a place it works as before.
	for i in 5: await process_frame
	key(KEY_X)
	for i in 3: key(KEY_RIGHT)
	await process_frame
	check("in a village the view stays with the player", tm.targeting_look and main.camera.position == main.player.position + HALF)
	key(KEY_ESCAPE)
	check("Esc ends it there too, without opening the inventory", not tm.is_active() and not ui.is_visible)
	main.start_skill_targeting({"id": "test", "name": "試し", "range": 5})
	key(KEY_ESCAPE)
	check("and aiming", not tm.is_active() and not ui.is_visible)
	key(KEY_ESCAPE)
	check("with nothing to end Esc opens the pause menu", ui.pause_menu.is_open and paused and not ui.is_visible)
	ui.pause_menu.shut()
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
