extends SceneTree

# Lava in the volcano: pools in about half of its rooms, never in a corridor,
# a doorway or beside the stairs, and never between the player and any ground.

const C = MapDefinitions.CellType
const Features = preload("res://world/terrain_features.gd")
const SIDES = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const STAIRS = [C.STAIRS, C.STAIRS_UP]
const DOORS = [C.DOOR_CLOSED, C.DOOR_OPEN, C.DOOR_LOCKED]

var fails := 0
var generator

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func find(map: Array, kind: int) -> Array:
	var cells = []
	for x in map.size(): for y in map[x].size(): if map[x][y] == kind: cells.append(Vector2i(x, y))
	return cells

func walk(map: Array, barriers: Array, holes := {}) -> Dictionary:
	var start = find(map, C.STAIRS_UP)[0]
	var seen = {start: true}
	var queue = [start]
	while not queue.is_empty():
		var cell = queue.pop_back()
		for step in SIDES:
			var next = cell + step
			if seen.has(next) or holes.has(next) or map[next.x][next.y] in barriers: continue
			seen[next] = true
			queue.append(next)
	return seen

func run():
	seed(21)
	generator = load("res://world/dungeon_generator.gd").new()
	var t = {"floors": 0, "without": 0, "lava": 0, "ground": 0, "rooms": 0, "pools": 0, "outside": 0, "mouths": 0, "stairs": 0, "cut_off": 0, "no_way_down": 0}
	for i in 60:
		var made = generator.generate_map([1, 2, 3, 4, 5, 7, 8, 10][i % 8], 4)
		var map = made.map_data
		var lava = find(map, C.LAVA)
		t.floors += 1
		t.without += int(lava.is_empty())
		t.lava += lava.size()
		t.rooms += made.rooms.size()
		t.pools += made.rooms.filter(func(room): return lava.any(func(cell): return room.has_point(cell))).size()
		for cell in lava:
			if not made.rooms.any(func(room): return room.has_point(cell)): t.outside += 1
			for dx in range(-1, 2): for dy in range(-1, 2):
				var near = map[cell.x + dx][cell.y + dy]
				if near in STAIRS: t.stairs += 1
				if near in DOORS: t.mouths += 1
		# Lava alone, pits aside, must cut nothing off.
		var with_lava = walk(map, [C.WALL, C.WOOD_WALL])
		t.ground += with_lava.size()
		t.cut_off += with_lava.size() - lava.size() - walk(map, [C.WALL, C.WOOD_WALL, C.LAVA]).size()
		var cracked = {}
		for f in made.terrain_features: if f.kind == Features.CRACKED: cracked[Vector2i(f.x, f.y)] = true
		if not walk(map, [C.WALL, C.WOOD_WALL, C.LAVA, C.PIT, C.DOOR_LOCKED], cracked).has(find(map, C.STAIRS)[0]): t.no_way_down += 1
	var text = str(t)
	check("nearly every floor of the volcano has lava", t.without <= 2, text)
	check("it takes up about a tenth of the ground", t.lava > t.ground * 0.06 and t.lava < t.ground * 0.14, text)
	check("a third to two thirds of the rooms have some", t.pools > t.rooms * 0.33 and t.pools < t.rooms * 0.66, text)
	check("none in a corridor", t.outside == 0, text)
	check("none beside a door", t.mouths == 0, text)
	check("none beside the stairs", t.stairs == 0, text)
	check("no ground is cut off by it", t.cut_off == 0, text)
	check("the stairs down can always be walked to", t.no_way_down == 0, text)
	var elsewhere = 0
	for branch in [0, 2, 3, 5, 10]:
		for f in [1, 2, 3]: elsewhere += find(generator.generate_map(f, branch).map_data, C.LAVA).size()
	elsewhere += find(generator.generate_map(6, 4).map_data, C.LAVA).size()
	check("no lava in the other dungeons or the village", elsewhere == 0, str(elsewhere))
	generator.free()

	# In the game.
	var main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	main.set_process(false)
	main._is_on_world_map = false
	var on_lava = 0
	var others = 0
	for f in [1, 2, 3, 4, 5]:
		main._floor_caches.clear()
		main._change_floor(f, 4)
		for i in 3: await process_frame
		for node in get_nodes_in_group("entities"):
			if node.is_queued_for_deletion(): continue
			var at = main.tile_map.local_to_map(node.position)
			others += 1
			if main._map_data[at.x][at.y] == C.LAVA: on_lava += 1
	check("nobody and nothing starts out in it", others > 60 and on_lava == 0, "%d of %d" % [on_lava, others])
	for group in ["enemies", "npcs", "items"]:
		for n in get_nodes_in_group(group): n.free()
	var here = Vector2i.ZERO
	for x in range(20, 29): for y in range(20, 29): main._map_data[x][y] = C.VOLCANIC_ASH
	for y in range(20, 29): main._map_data[24][y] = C.LAVA
	main._map_data[24][28] = C.VOLCANIC_ASH
	main._traps.clear()
	main.terrain_features.clear_all()
	here = Vector2i(23, 24)
	main.player.position = Vector2(here) * main.TILE_SIZE
	main._setup_pathfinding()
	var hp = main.player.hp
	var moved = await main._try_move_character(main.player, Vector2.RIGHT)
	check("walking into it does nothing", not moved and main.player.hp == hp and main.tile_map.local_to_map(main.player.position) == here)
	var path = main._astar_grid.get_point_path(here, Vector2i(25, 24))
	check("paths lead round it", path.size() > 5 and Array(path).all(func(p): return main._map_data[int(p.x)][int(p.y)] != C.LAVA), str(path))
	check("exploring by itself keeps out", not main._is_auto_explore_walkable(Vector2i(24, 24)))
	var minimap = main.minimap_controller
	check("the minimap tells it from ground", minimap._get_minimap_tile_color(C.LAVA, true) != minimap._get_minimap_tile_color(C.VOLCANIC_ASH, true))

	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
