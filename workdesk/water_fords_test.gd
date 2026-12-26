extends SceneTree

# The water dungeon can be explored on foot: shoals and banks lead from room
# to room, a room or two stay islands, and deep water is still everywhere.

const C = MapDefinitions.CellType
const Features = preload("res://world/terrain_features.gd")
const GROUND = FallenItems.GROUND
const BARRIERS = [C.WALL, C.WOOD_WALL, C.WATER, C.LAVA, C.PIT, C.TREE, C.TREE_FRUIT, C.ROCK]

var fails := 0
var generator

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

# Every tile that can be walked to from the stairs up without stepping on a crack.
func on_foot(made: Dictionary) -> Dictionary:
	var map = made.map_data
	var cracked = {}
	for f in made.terrain_features:
		if f.kind == Features.CRACKED: cracked[Vector2i(f.x, f.y)] = true
	var start = Vector2i(-1, -1)
	for x in map.size(): for y in map[x].size():
		if map[x][y] == C.STAIRS_UP: start = Vector2i(x, y)
	var seen = {start: true}
	var queue = [start]
	while not queue.is_empty():
		var cell = queue.pop_back()
		for step in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next = cell + step
			if seen.has(next) or cracked.has(next) or map[next.x][next.y] in BARRIERS: continue
			seen[next] = true
			queue.append(next)
	return seen

func survey(branch: int, floors: Array) -> Dictionary:
	var t = {"rooms": 0, "reached": 0, "most_cut_off": 0, "no_stairs": 0, "deep": 0, "ground": 0, "shallow": 0, "bare_islands": 0}
	for f in floors:
		var made = generator.generate_map(f, branch)
		var map = made.map_data
		var walk = on_foot(made)
		var cut_off = 0
		for room in made.rooms:
			var reached = false
			var ground = 0
			for x in range(room.position.x, room.end.x): for y in range(room.position.y, room.end.y):
				if map[x][y] == C.WATER: t.deep += 1
				if not map[x][y] in GROUND: continue
				ground += 1
				if walk.has(Vector2i(x, y)): reached = true
			t.ground += ground
			t.rooms += 1
			if reached or room == made.rooms[0] or room == made.rooms.back(): t.reached += 1
			else:
				cut_off += 1
				if ground == 0: t.bare_islands += 1
		t.most_cut_off = maxi(t.most_cut_off, cut_off)
		t.shallow += made.terrain_features.filter(func(e): return e.kind == Features.SHALLOW).size()
		var arrived = false
		for cell in walk: if map[cell.x][cell.y] == C.STAIRS: arrived = true
		if not arrived: t.no_stairs += 1
	return t

func run():
	seed(12)
	generator = load("res://world/dungeon_generator.gd").new()
	var floors = []
	for i in 10: floors.append_array([1, 2, 3, 4])
	var t = survey(2, floors)
	var text = str(t)
	check("most rooms can be walked to", t.reached >= t.rooms * 0.8, text)
	check("no more than two a floor are left across the water", t.most_cut_off <= generator.ROOMS_ACROSS_WATER, text)
	check("but some are, for swimmers", t.reached < t.rooms, text)
	check("an island has something to stand on", t.bare_islands == 0, text)
	check("the stairs down can always be walked to", t.no_stairs == 0, text)
	var deep = float(t.deep) / (t.deep + t.ground)
	check("deep water still takes up a third to a good half of the rooms", deep > 0.33 and deep < 0.6, "%.2f" % deep)
	check("much of the ground is shallows", t.shallow > 40 * floors.size(), text)
	var deeper = survey(2, [5, 7, 8, 9, 10])
	check("deeper down it is the same", deeper.reached >= deeper.rooms * 0.8 and deeper.no_stairs == 0, str(deeper))
	var stone = survey(0, [1, 2, 3, 4])
	check("the stone dungeon stays dry", float(stone.deep) / (stone.deep + stone.ground) < 0.15, str(stone))

	# The way between the stairs, when a pit and a lock lie on the only dry one
	# and the short cut leads through water.
	var map = []
	for x in MapDefinitions.MAP_WIDTH:
		map.append([])
		for y in MapDefinitions.MAP_HEIGHT: map[x].append(C.WALL)
	for x in range(5, 12): map[x][5] = C.WATER
	for y in range(5, 30): for x in [5, 11]: map[x][y] = C.FLOOR
	for x in range(5, 12): map[x][29] = C.FLOOR
	map[5][20] = C.DOOR_LOCKED
	generator._clear_main_path(map, Vector2i(5, 5), Vector2i(11, 5))
	check("the lock on the dry way is opened, the short cut stays wet", map[5][20] == C.DOOR_CLOSED and map[8][5] == C.WATER)
	map[8][29] = C.PIT
	generator._clear_main_path(map, Vector2i(5, 5), Vector2i(11, 5))
	check("with a pit in the only dry way one of the two is bridged", map[8][29] == C.FLOOR or map[8][5] == C.FLOOR)
	generator.free()
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
