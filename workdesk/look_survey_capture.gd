extends SceneTree

# A broad look at the game as a player sees it (normal lighting and fog, no
# map reveal), for reviewing whether the pieces look like one game: title,
# character creation, the village, the world map, each dungeon, a fight, and
# the main panels. Not a test: it needs a window, so open it out of the way
# (second monitor, unfocusable):
#   godot --screen 1 --path . --script res://workdesk/look_survey_capture.gd
# SHOT_DIR (absolute path) redirects the PNGs; SHOT_TAG is appended to the names.
# SHOT_ONLY (comma separated names) limits the run to some shots.

var main
var out_dir := ""
var tag := ""
var only := []

func _initialize(): call_deferred("run")

func wanted(name: String) -> bool:
	return only.is_empty() or only.has(name)

func shot(name: String, frames: int = 30):
	for i in frames: await process_frame
	await RenderingServer.frame_post_draw
	var path = "%s/look_%s%s.png" % [out_dir, name, ("_" + tag) if tag != "" else ""]
	root.get_texture().get_image().save_png(path)
	print("CAPTURE %s -> %s" % [name, path])

func refresh():
	main.visibility_manager.calculate_fov()
	main.visibility_manager.draw_map()
	main.visibility_manager.update_entity_visibility()

func bring_enemies_near(count: int):
	var pg = main.tile_map.local_to_map(main.player.position)
	var k = 0
	for e in get_nodes_in_group("enemies"):
		if e.is_in_group("allies"): continue
		var spot = main.find_nearest_empty_cell(pg + Vector2i(2 + k % 3, -1 + k / 3))
		e.position = Vector2(spot) * main.TILE_SIZE
		k += 1
		if k >= count: break

func run():
	root.size = Vector2i(1280, 800)
	out_dir = OS.get_environment("SHOT_DIR")
	if out_dir == "": out_dir = "res://workdesk"
	tag = OS.get_environment("SHOT_TAG")
	var only_env = OS.get_environment("SHOT_ONLY")
	if only_env != "": only = Array(only_env.split(","))

	if wanted("title"):
		var title = load("res://ui/start_menu.tscn").instantiate()
		root.add_child(title)
		await shot("title", 40)
		title.queue_free()
		await process_frame
	if wanted("creation") and ResourceLoader.exists("res://ui/character_creation.tscn"):
		var creation = load("res://ui/character_creation.tscn").instantiate()
		root.add_child(creation)
		await shot("creation", 40)
		creation.queue_free()
		await process_frame

	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 15: await process_frame
	refresh()
	if wanted("village"): await shot("village", 40)

	var gui = root.get_node("GameUI")
	if wanted("inventory"):
		gui.toggle_ui(); await shot("inventory", 8); gui.toggle_ui()
	if wanted("skills"):
		gui.toggle_skills(); await shot("skills", 8); gui.toggle_skills()
	if wanted("status"):
		gui.toggle_status(); await shot("status", 8); gui.toggle_status()
	if wanted("help"):
		gui.toggle_help(); await shot("help", 8); gui.toggle_help()
	if wanted("dialog"):
		gui.show_dialog_menu("村の長老", ["話す", "取引", "立ち去る"]); await shot("dialog", 8)
		gui.dialog_menu.visible = false
	if wanted("journal") and main.campaign:
		main.campaign.show_journal(); await shot("journal", 8); main.campaign.close_journal()

	if wanted("worldmap"):
		main._zoom_out_to_world_map()
		for i in 10: await process_frame
		await shot("worldmap", 30)
		main._zoom_in_to_local_map()
		for i in 10: await process_frame

	var floors = [["stone", 1, 0], ["danger", 3, 1], ["water", 3, 2], ["forest", 3, 3], ["volcano", 3, 4], ["crystal", 3, 5], ["start", 2, 10]]
	for f in floors:
		if not wanted(f[0]): continue
		main._change_floor(f[1], f[2])
		for i in 10: await process_frame
		bring_enemies_near(3)
		refresh()
		await shot(f[0], 40)

	if wanted("fight"):
		main._change_floor(2, 0)
		for i in 10: await process_frame
		bring_enemies_near(2)
		refresh()
		var target = null
		var pg = main.tile_map.local_to_map(main.player.position)
		for e in get_nodes_in_group("enemies"):
			if e.is_in_group("allies"): continue
			target = e
			break
		if target:
			target.position = Vector2(main.find_nearest_empty_cell(pg + Vector2i(1, 0))) * main.TILE_SIZE
			refresh()
			for i in 5: await process_frame
			main.combat_manager.handle_attack(main.player, target)
			for i in 6: await process_frame
			await shot("fight", 4)

	if wanted("trap"):
		var pg = main.tile_map.local_to_map(main.player.position)
		for offset in [Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 2)]:
			var cell = main.find_nearest_empty_cell(pg + offset)
			main._traps[cell] = {"type": "spike", "is_revealed": true}
		refresh()
		await shot("trap", 6)

	if wanted("numbers"):
		# Damage numbers near the light and out in the dark.
		var pp = main.player.position
		var samples = [[Vector2(48, -8), "7", Color(1, 0.3, 0.3), false], [Vector2(-40, -10), "+4", Color(0.3, 1, 0.3), false],
			[Vector2(160, -40), "12 (会心!)", Color(1, 0.85, 0.3), true], [Vector2(-170, 60), "3", Color(1, 1, 1), false]]
		for s in samples:
			var ft = load("res://ui/floating_text.tscn").instantiate()
			ft.position = pp + s[0]
			ft.set_text(s[1], s[2], s[3])
			ft.set_process(false)
			main.add_child(ft)
		for i in 16: await process_frame
		await shot("numbers", 2)

	if wanted("death"):
		var killer = null
		for e in get_nodes_in_group("enemies"):
			if not e.is_in_group("allies"):
				killer = e
				break
		main.player.take_damage(9999, killer)
		await shot("death", 200)
	quit(0)
