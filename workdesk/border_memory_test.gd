extends SceneTree

# What the player remembers of the land must have been seen from somewhere they
# really stood. Every remembered tile, on both sides of every border, is held
# against the places the player has been, in coordinates that do not change when
# one area gives way to the next.

const SIZE = Vector2i(MapDefinitions.MAP_WIDTH, MapDefinitions.MAP_HEIGHT)
const REACH = 8
const WAYS = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]

const SAVE = "user://border_memory_test.cfg"

var failures = 0
var main
var stood = {} # places in the wide world the player has been

func check(ok: bool, message: String):
	print("PASS " if ok else "FAIL ", message)
	if not ok: failures += 1

func _initialize(): call_deferred("run")

func here() -> Vector2i: return main.tile_map.local_to_map(main.player.position + Vector2(16, 16))

func wide(area: Vector2i, cell: Vector2i) -> Vector2i: return area * SIZE + cell

func stand(): stood[wide(main._world_player_pos, here())] = true

# Every remembered tile of the surface: place in the wide world -> area.
func remembered() -> Dictionary:
	var found = {}
	for x in SIZE.x:
		for y in SIZE.y:
			if main._explored_tiles[x][y]: found[wide(main._world_player_pos, Vector2i(x, y))] = main._world_player_pos
	for source in [main._floor_caches, main._overworld_preview_maps]:
		for key in source:
			if not str(key).begins_with("local_overworld_"): continue
			var parts = str(key).trim_prefix("local_overworld_").split("_")
			var area = Vector2i(int(parts[0]), int(parts[1]))
			if area == main._world_player_pos: continue # its live memory is the one above
			for cell in source[key].get("explored_cells", {}): found[wide(area, cell)] = area
			var tiles = source[key].get("explored_tiles", [])
			for x in tiles.size():
				for y in tiles[x].size():
					if tiles[x][y]: found[wide(area, Vector2i(x, y))] = area
	return found

# Remembered tiles nobody ever stood close enough to see.
func unseen() -> Array:
	var found = []
	for tile in remembered():
		var near = false
		for place in stood:
			if Vector2(place).distance_to(Vector2(tile)) <= REACH:
				near = true
				break
		if not near: found.append(tile)
	return found

# Tiles shown beyond the border that are not remembered: the picture and the
# memory have to tell the same story.
func shown_but_unknown() -> int:
	var known = remembered()
	var odd = 0
	for map in [main.tile_map, main.memory_tile_map]:
		if not is_instance_valid(map): continue
		for layer in map.get_layers_count():
			for cell in map.get_used_cells(layer):
				if not known.has(wide(main._world_player_pos, cell)): odd += 1
	return odd

func report(what: String):
	var wrong = unseen()
	var areas = {}
	for tile in wrong:
		var area = Vector2i((Vector2(tile) / Vector2(SIZE)).floor())
		areas[area - main._world_player_pos] = int(areas.get(area - main._world_player_pos, 0)) + 1
	check(wrong.is_empty(), "%s: nothing is remembered that was never in sight (%d tiles, by area from here: %s)" % [what, wrong.size(), areas])
	check(shown_but_unknown() == 0, "%s: what is drawn is what is remembered" % what)

func ground(cell: int = MapDefinitions.CellType.FLOOR) -> Array:
	var data = []
	for x in SIZE.x:
		var column = []
		column.resize(SIZE.y)
		column.fill(cell)
		data.append(column)
	return data

func forget_everything():
	main._floor_caches.clear()
	main._overworld_preview_maps.clear()
	for x in SIZE.x:
		for y in SIZE.y:
			main._explored_tiles[x][y] = false
			main._visible_tiles[x][y] = false
	stood.clear()

func clear_entities():
	for group in ["enemies", "npcs", "items", "torches"]:
		for node in get_nodes_in_group(group):
			node.remove_from_group(group)
			node.queue_free()

func put(cell: Vector2i):
	main.player.position = Vector2(cell) * 32
	main.player.is_moving = false
	main._calculate_fov()
	main._draw_map()
	stand()

func step(way: Vector2i) -> bool:
	main.player.is_moving = false
	var moved = await main._try_move_character(main.player, Vector2(way))
	main.player.is_moving = false
	stand()
	return moved == true

# Where the player stands before stepping over a border: off the corners, so a
# half circle cannot hide in a neighbour that was seen from elsewhere.
func edge_cell(way: Vector2i) -> Vector2i:
	return Vector2i(SIZE.x - 1 if way.x > 0 else 0 if way.x < 0 else 14, SIZE.y - 1 if way.y > 0 else 0 if way.y < 0 else 36)

func run():
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	await process_frame
	await process_frame
	stand()
	report("A new journey")

	var origin = Vector2i(20, 20)
	for x in range(-3, 4):
		for y in range(-3, 4): main._world_map_data[origin.x + x][origin.y + y] = main.WorldCell.GRASS
	for way in WAYS:
		clear_entities()
		main._is_on_world_map = false
		main._world_player_pos = origin
		main._map_data = ground()
		main._height_data = []
		main._setup_pathfinding()
		main.visibility_manager.map_data = main._map_data
		forget_everything()
		for x in range(-2, 3):
			for y in range(-2, 3):
				if x == 0 and y == 0: continue
				main._overworld_preview_maps["local_overworld_%d_%d" % [origin.x + x, origin.y + y]] = {"map_data": ground(), "rooms": [Rect2i(5, 5, 6, 6)], "height_data": []}
		put(edge_cell(way))
		await step(way)
		check(main._world_player_pos == origin + way, "%s: the border was crossed" % way)
		report("Into new land %s" % way)
		var seen_ahead = here() + way * 4
		if main._is_grid_in_bounds(seen_ahead): check(main._explored_tiles[seen_ahead.x][seen_ahead.y], "%s: what was in sight before the border is still known after it" % way)
		check(main._floor_caches["local_overworld_20_20"].explored_tiles[edge_cell(way).x][edge_cell(way).y], "%s: the land left behind is still known" % way)
		await step(-way)
		report("Back again %s" % way)
		await step(way)
		report("Into known land %s" % way)

	# Steam at the border hides what lies beyond it as it does what lies before it.
	clear_entities()
	main._world_player_pos = origin
	main._map_data = ground()
	main._height_data = []
	main._setup_pathfinding()
	main.visibility_manager.map_data = main._map_data
	forget_everything()
	main._overworld_preview_maps["local_overworld_20_19"] = {"map_data": ground(), "rooms": [], "height_data": []}
	main._steam_tiles[Vector2i(14, 0)] = {"turns_remaining": 5, "density": 1}
	main.visibility_manager.steam_tiles = main._steam_tiles
	put(Vector2i(14, 0))
	var beyond = remembered().keys().filter(func(tile): return tile.y < origin.y * SIZE.y)
	check(not beyond.is_empty() and beyond.all(func(tile): return Vector2(tile).distance_to(Vector2(wide(origin, Vector2i(14, 0)))) <= 3.0), "Steam shortens sight across the border as well (%d tiles)" % beyond.size())
	main._steam_tiles.clear()

	# Drawing alone teaches nothing, from wherever it is called.
	forget_everything()
	put(Vector2i(14, 20))
	var before = remembered().size()
	main.player.position = Vector2(14, 0) * 32
	main._draw_map()
	main.visibility_manager.draw_map()
	check(remembered().size() == before, "Drawing the map does not add to what is remembered")

	await walk_the_real_world(origin)
	print("BORDER_MEMORY_TEST failures=%d ran to its end" % failures)
	main.queue_free()
	await process_frame
	quit(failures)

# Land as the game makes it, entered in every way the game offers.
func walk_the_real_world(origin: Vector2i):
	forget_everything()
	clear_entities()
	main._zoom_out_to_world_map()
	for cell in [Vector2i(3, 2), Vector2i(main.MAP_WIDTH - 4, 3)]: # near the rim, where the marker on the world map is also near an edge
		forget_everything()
		main._world_map_data[cell.x][cell.y] = main.WorldCell.GRASS
		main._is_on_world_map = true
		main._world_player_pos = cell
		main.player.position = Vector2(cell) * 32
		main._zoom_in_to_local_map()
		stand()
		report("Down from the world map at %s" % cell)
		main._zoom_out_to_world_map()
		main._zoom_in_to_local_map()
		stand()
		report("Down again at %s" % cell)
		main._zoom_out_to_world_map()
	forget_everything()
	main._world_player_pos = origin
	main.player.position = Vector2(origin) * 32
	main._zoom_in_to_local_map()
	stand()
	var crossings = 0
	seed(7)
	for leg in 10:
		var way: Vector2i = WAYS[randi() % 4]
		var next = main._world_player_pos + way
		main._world_map_data[next.x][next.y] = main.WorldCell.GRASS
		# Along the border, looking for a way over.
		for along in range(4, 46):
			var cell = Vector2i(SIZE.x - 1 if way.x > 0 else 0 if way.x < 0 else along, SIZE.y - 1 if way.y > 0 else 0 if way.y < 0 else along)
			if main._map_data[cell.x][cell.y] in [main.CellType.WALL, main.CellType.WATER, main.CellType.TREE, main.CellType.ROCK]: continue
			put(cell)
			var area = main._world_player_pos
			await step(way)
			if main._world_player_pos != area:
				crossings += 1
				break
	check(crossings >= 6, "Real land was crossed (%d times)" % crossings)
	report("After a walk through real land")
	await keep_it_in_a_save()

func keep_it_in_a_save():
	var saver = root.get_node("SaveManager")
	check(saver.save_game(main.player, main, SAVE), "The journey is saved")
	# Seen after the first save, from this side of a border already crossed.
	var other = ""
	for key in main._floor_caches:
		if str(key).begins_with("local_overworld_") and key != main._floor_key(0, 0): other = key
	check(other != "" and main._floor_caches[other].has("packed"), "Land left behind was put ready for the save")
	var parts = other.trim_prefix("local_overworld_").split("_")
	var apart = Vector2i(int(parts[0]), int(parts[1])) - main._world_player_pos
	for x in SIZE.x:
		for y in SIZE.y: main._floor_caches[other].explored_tiles[x][y] = false
	main._remember_beyond_border(apart * SIZE + Vector2i(20, 20))
	var glimpsed = main._overworld_preview_maps.values().filter(func(land): return not land.get("explored_cells", {}).is_empty()).size()
	check(glimpsed > 0, "Some land has only been glimpsed (%d areas)" % glimpsed)
	main._calculate_fov() # what is in sight right now is seen anew on loading, too
	var before = remembered().keys()
	var maps = {}
	for key in main._overworld_preview_maps: maps[key] = main._overworld_preview_maps[key].map_data.duplicate(true)
	check(saver.save_game(main.player, main, SAVE), "The journey is saved again")
	# The journey the record is opened from has seen other things in other places.
	main._overworld_preview_maps["local_overworld_1_1"] = {"map_data": ground(), "rooms": [], "height_data": [], "explored_cells": {Vector2i(3, 3): true}}
	for key in main._overworld_preview_maps: main._overworld_preview_maps[key]["explored_cells"] = {Vector2i(49, 49): true}
	await main._load_game(SAVE)
	var after = remembered().keys()
	var gained = after.filter(func(tile): return not before.has(tile))
	var lost = before.filter(func(tile): return not after.has(tile))
	check(gained.is_empty() and lost.is_empty(), "A loaded journey remembers what was seen and nothing else (%d tiles, gained %s, lost %s)" % [after.size(), gained.slice(0, 6), lost.slice(0, 6)])
	var same = true
	for key in main._overworld_preview_maps:
		if maps.has(key) and not main._overworld_preview_maps[key].get("explored_cells", {}).is_empty(): same = same and main._overworld_preview_maps[key].map_data == maps[key]
	check(same, "The land glimpsed beyond a border is still the same land")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
