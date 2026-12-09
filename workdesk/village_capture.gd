extends SceneTree

# Renders the starting village in the real game view, standing by a resident's
# home with the map revealed, for a visual check of buildings and belongings.

func _initialize(): call_deferred("run")

func run():
	root.size = Vector2i(1280, 800)
	var main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 15: await process_frame
	var resident = null
	for n in get_nodes_in_group("npcs"):
		if n.owner_tag != "":
			resident = n
			break
	if resident:
		var home: Rect2i = resident.home_rect
		main.player.position = Vector2(home.get_center()) * main.TILE_SIZE
	for x in 50:
		for y in 50:
			main._explored_tiles[x][y] = true
	main.visibility_manager.calculate_fov()
	main.visibility_manager.draw_map()
	main.visibility_manager.update_entity_visibility()
	main._view_zoom = 0.6
	main.camera.position = main.player.position
	main.camera.reset_smoothing()
	for i in 40: await process_frame
	root.get_texture().get_image().save_png("res://workdesk/village_capture.png")
	quit(0)
