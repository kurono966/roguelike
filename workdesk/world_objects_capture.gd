extends SceneTree

# Renders one revealed surface area per biome family in the real game view, for a
# visual check of the wilderness and its objects. Not a test: it needs a window,
# so open it out of the way (second monitor, unfocusable):
#   godot --screen 1 --path . --script res://workdesk/world_objects_capture.gd
# SHOT_DIR (absolute path) redirects the PNGs; SHOT_TAG is appended to the names.

const WorldCell = MapDefinitions.WorldCell
const FAMILIES = [
	["meadow", [WorldCell.GRASS, WorldCell.GRASSLAND_EDGE]],
	["forest", [WorldCell.FOREST, WorldCell.DEEP_FOREST, WorldCell.CONIFER_FOREST, WorldCell.FOREST_EDGE]],
	["dry", [WorldCell.DESERT, WorldCell.DRYLAND, WorldCell.WASTELAND, WorldCell.DESERT_EDGE]],
	["rock", [WorldCell.ROCKLAND, WorldCell.HIGHLAND, WorldCell.MOUNTAIN]],
	["wet", [WorldCell.SWAMP, WorldCell.WETLAND, WorldCell.SWAMP_EDGE]],
	["cold", [WorldCell.SNOWLAND, WorldCell.FROZEN_LAND, WorldCell.SNOWLAND_EDGE]],
	["road", [WorldCell.ROAD]],
]

func _initialize(): call_deferred("run")

func _find_cell(main, types: Array) -> Vector2i:
	for wanted in types:
		for x in main.MAP_WIDTH:
			for y in main.MAP_HEIGHT:
				if main._world_map_data[x][y] == wanted:
					return Vector2i(x, y)
	return Vector2i(-1, -1)

func run():
	root.size = Vector2i(1280, 800)
	var main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 15: await process_frame
	var out_dir = OS.get_environment("SHOT_DIR")
	if out_dir == "": out_dir = "res://workdesk"
	var tag = OS.get_environment("SHOT_TAG")
	for family in FAMILIES:
		var cell = _find_cell(main, family[1])
		if cell.x < 0:
			print("CAPTURE skip %s: no such biome in this world" % family[0])
			continue
		main._is_on_world_map = true
		main._world_player_pos = cell
		main._zoom_in_to_local_map()
		for e in get_nodes_in_group("enemies"): e.queue_free()
		for x in main.MAP_WIDTH:
			for y in main.MAP_HEIGHT:
				main._explored_tiles[x][y] = true
		main.visibility_manager.calculate_fov()
		main.visibility_manager.draw_map()
		main.visibility_manager.update_entity_visibility()
		for obj in main.world_objects.objects: obj.entry["discovered"] = true
		main.world_objects.refresh_visibility()
		main._view_zoom = 0.5
		main.camera.position = Vector2(25, 25) * main.TILE_SIZE
		main.camera.reset_smoothing()
		for i in 40: await process_frame
		await RenderingServer.frame_post_draw
		var path = "%s/world_%s%s.png" % [out_dir, family[0], ("_" + tag) if tag != "" else ""]
		root.get_texture().get_image().save_png(path)
		print("CAPTURE %s -> %s" % [family[0], path])
		# Close-up: stand beside a usable object, in sight and lit.
		var spot = _close_up_spot(main)
		if spot.x < 0: continue
		main.player.position = Vector2(spot) * main.TILE_SIZE
		main.visibility_manager.calculate_fov()
		main.visibility_manager.draw_map()
		main.visibility_manager.update_entity_visibility()
		main.world_objects.refresh_visibility()
		main._view_zoom = 1.6
		main.camera.position = main.player.position + Vector2(16, 16)
		main.camera.reset_smoothing()
		for i in 40: await process_frame
		await RenderingServer.frame_post_draw
		path = path.replace(".png", "_close.png")
		root.get_texture().get_image().save_png(path)
		print("CAPTURE %s close -> %s" % [family[0], path])
	quit(0)

# A walkable tile beside the usable object with the most objects around it.
func _close_up_spot(main) -> Vector2i:
	var best = Vector2i(-1, -1)
	var best_score = -1
	for obj in main.world_objects.objects:
		if not WorldObjectDefs.is_interactive(obj.get_kind()): continue
		var around = 0
		for other in main.world_objects.objects:
			if (other.get_grid() - obj.get_grid()).length() <= 6: around += 1
		for d in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
			var cell = obj.get_grid() + d
			if main._map_data[cell.x][cell.y] in [MapDefinitions.CellType.GRASS, MapDefinitions.CellType.FLOOR, MapDefinitions.CellType.ASH] and main.world_objects.object_at(cell) == null:
				if around > best_score:
					best_score = around
					best = cell
				break
	return best
