extends SceneTree

# Captures a few dungeon floors in the real view (map revealed around the
# player) for a visual review: tiles, glyph colours, HUD.

func _initialize(): call_deferred("run")

func shot(name: String):
	for i in 30: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://workdesk/brushup_%s_%s.png" % [name, OS.get_environment("SHOT_TAG")])

func run():
	root.size = Vector2i(1280, 800)
	var main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	var floors = [[1, 0], [4, 0], [3, 2], [3, 4]]
	for f in floors:
		main._change_floor(f[0], f[1])
		for i in 10: await process_frame
		# Bring a few enemies into view so their glyphs show.
		var pg = main.tile_map.local_to_map(main.player.position)
		var k = 0
		for e in get_nodes_in_group("enemies"):
			var spot = main.find_nearest_empty_cell(pg + Vector2i(2 + k % 3, -1 + k / 3))
			e.position = Vector2(spot) * main.TILE_SIZE
			k += 1
			if k >= 6: break
		main.visibility_manager.calculate_fov()
		main.visibility_manager.draw_map()
		main.visibility_manager.update_entity_visibility()
		await shot("f%d_b%d" % [f[0], f[1]])
	quit(0)
