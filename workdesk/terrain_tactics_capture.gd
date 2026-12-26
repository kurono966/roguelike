extends SceneTree

# Lays out every terrain feature and the awareness marker in one dungeon room
# and screenshots it, for a visual check. Not a test: it needs a window, so
# open it out of the way (second monitor, unfocusable):
#   godot --screen 1 --path . --script res://workdesk/terrain_tactics_capture.gd
# SHOT_DIR (absolute path) redirects the PNGs; SHOT_TAG is appended to the names.

const TF = preload("res://world/terrain_features.gd")
const C = MapDefinitions.CellType

var main

func _initialize(): call_deferred("run")

func spawn(id: String, grid: Vector2i) -> Node2D:
	var e = load("res://actors/enemy/enemy.tscn").instantiate()
	e.position = Vector2(grid) * main.TILE_SIZE
	e.apply_definition(EnemyDatabase.get_enemy_def(id))
	e.add_to_group("enemies")
	e.add_to_group("entities")
	main.add_child(e)
	return e

func shot(name: String):
	main.visibility_manager.calculate_fov()
	main.visibility_manager.draw_map()
	main.visibility_manager.update_entity_visibility()
	main.terrain_features.refresh_visibility()
	for i in 30: await process_frame
	await RenderingServer.frame_post_draw
	var out_dir = OS.get_environment("SHOT_DIR")
	if out_dir == "": out_dir = "res://workdesk"
	var tag = OS.get_environment("SHOT_TAG")
	var path = "%s/terrain_%s%s.png" % [out_dir, name, ("_" + tag) if tag != "" else ""]
	root.get_texture().get_image().save_png(path)
	print("CAPTURE %s -> %s" % [name, path])

func run():
	root.size = Vector2i(1280, 800)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 15: await process_frame
	main._change_floor(1, 0)
	for i in 10: await process_frame
	for e in get_nodes_in_group("enemies"): e.free()
	for n in get_nodes_in_group("npcs"): n.free()
	var tf = main.terrain_features
	tf.clear_all()
	main._traps.clear()
	main._burning_grass.clear()
	# An 11x9 room around the player (P at o + (5, 4)) with a pool on the left.
	var o = Vector2i(14, 14)
	for x in range(o.x - 1, o.x + 12):
		for y in range(o.y - 1, o.y + 10):
			var edge = x == o.x - 1 or y == o.y - 1 or x == o.x + 11 or y == o.y + 9
			main._map_data[x][y] = C.WALL if edge else C.FLOOR
	for p in [Vector2i(0, 4), Vector2i(0, 5), Vector2i(1, 5), Vector2i(0, 6), Vector2i(1, 6), Vector2i(0, 7), Vector2i(1, 7), Vector2i(2, 7), Vector2i(0, 8), Vector2i(1, 8), Vector2i(2, 8)]:
		main._map_data[o.x + p.x][o.y + p.y] = C.WATER
	for p in [Vector2i(0, 3), Vector2i(1, 3), Vector2i(1, 4), Vector2i(2, 4), Vector2i(2, 5), Vector2i(2, 6), Vector2i(3, 6), Vector2i(3, 7), Vector2i(3, 8), Vector2i(4, 8)]:
		tf.add(o + p, TF.SHALLOW)
	# Cracked floor above the player; the middle tile is already giving way.
	for p in [Vector2i(4, 1), Vector2i(5, 1), Vector2i(5, 2), Vector2i(6, 2), Vector2i(4, 2), Vector2i(6, 1)]:
		tf.add(o + p, TF.CRACKED)
	tf.on_enter(main.player, o + Vector2i(5, 2))
	# One quiet slick, one already burning.
	for p in [Vector2i(7, 3), Vector2i(8, 3), Vector2i(8, 4), Vector2i(9, 4), Vector2i(7, 4)]:
		tf.add(o + p, TF.OIL)
	for p in [Vector2i(7, 6), Vector2i(8, 6), Vector2i(8, 7)]:
		tf.add(o + p, TF.OIL)
	main._ignite_grass(o + Vector2i(8, 7))
	main._setup_pathfinding()
	for x in main.MAP_WIDTH:
		for y in main.MAP_HEIGHT:
			main._explored_tiles[x][y] = true
	var p_grid = o + Vector2i(5, 4)
	main.player.position = Vector2(p_grid) * main.TILE_SIZE
	var wader = spawn("goblin", o + Vector2i(2, 6))
	wader.noticed_player = true
	var unaware = spawn("orc", o + Vector2i(8, 4))
	var bat = spawn("bat", o + Vector2i(5, 1))
	bat.noticed_player = true
	var center = Vector2(p_grid) * main.TILE_SIZE + Vector2(16, 0)
	await frame(center, 1.6)
	await shot("room")
	# The same, fully lit, to check the drawing itself.
	var modulate = main.get_node_or_null("CanvasModulate")
	if modulate: modulate.color = Color.WHITE
	await frame(center, 2.6)
	await shot("lit")
	quit(0)

func frame(center: Vector2, zoom: float):
	main._view_zoom = zoom / main.BASE_CAMERA_ZOOM
	main.camera.position = center
	main.camera.zoom = Vector2.ONE * zoom
	main.camera.reset_smoothing()
	await process_frame
