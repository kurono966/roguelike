extends RefCounted

# What each door is made of. Wooden ones burn, and leave an open way behind;
# iron ones do not. Kept with the floor (main._doors), as nothing about a door
# that has been opened, or a house half burnt, tells any more what it was.

const C = MapDefinitions.CellType
const DOORS = [C.DOOR_CLOSED, C.DOOR_OPEN, C.DOOR_LOCKED]
const STRAIGHT = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const WOOD = "wood"
const IRON = "iron"
const NAMES = {WOOD: "木の扉", IRON: "鉄の扉"}
const FUEL = {"name": "木の扉", "turns": 6, "spread": 30}

# How many doors in a hundred are of iron, by labyrinth: none among the roots,
# most where everything else would burn. A lock is more often on an iron one.
const IRON_IN = {0: 30, 2: 40, 3: 0, 4: 80, 5: 50}
const IRON_ELSEWHERE = 35
const LOCKED_MORE = 25

static func is_door(kind: int) -> bool: return kind in DOORS

# All doors of a place one comes to that nobody has looked at yet.
static func see_to(main):
	for x in main._map_data.size():
		for y in main._map_data[x].size():
			if main._map_data[x][y] in DOORS and not main._doors.has(Vector2i(x, y)): main._doors[Vector2i(x, y)] = made_of(main, main._map_data, Vector2i(x, y))

static func of(main, cell: Vector2i) -> String:
	return str(main._doors[cell]) if main._doors.has(cell) else made_of(main, main._map_data, cell)

# In a village a wooden house has wooden doors, and a stone one iron only where
# there is a lock. Always the same for the same door, so that a village seen
# from the next area has the doors one finds there.
static func made_of(main, map_data: Array, cell: Vector2i) -> String:
	var kind = map_data[cell.x][cell.y]
	for way in STRAIGHT:
		var next = cell + way
		if next.x >= 0 and next.y >= 0 and next.x < map_data.size() and next.y < map_data[next.x].size() and map_data[next.x][next.y] == C.WOOD_WALL: return WOOD
	if main.current_floor == 0 or main.campaign != null and main.campaign.works.in_village(): return IRON if kind == C.DOOR_LOCKED else WOOD
	var share = int(IRON_IN.get(main._current_branch, IRON_ELSEWHERE))
	if share > 0 and kind == C.DOOR_LOCKED: share += LOCKED_MORE
	return IRON if posmod(hash([cell, main.current_floor, main._current_branch]), 100) < share else WOOD

static func burns(main, cell: Vector2i) -> bool: return main._map_data[cell.x][cell.y] in DOORS and of(main, cell) == WOOD

# The door is no more.
static func gone(main, cell: Vector2i):
	main._doors.erase(cell)
	main._jammed_doors.erase(cell)

# Which tile picture; for land next door with what is known of its doors.
static func picture(main, map_data: Array, cell: Vector2i, wooden: int) -> int:
	var stuff: String
	if is_same(map_data, main._map_data): stuff = of(main, cell)
	else: stuff = made_of(main, map_data, cell)
	return wooden if stuff == WOOD else MapDefinitions.IRON_DOOR_ATLAS + wooden - 36

# The same picture, once it is known what that door is made of.
static func as_known(stuff: String, picture: int) -> int:
	var iron = picture >= MapDefinitions.IRON_DOOR_ATLAS
	if stuff == "" or iron == (stuff == IRON): return picture
	return picture - MapDefinitions.IRON_DOOR_ATLAS + 36 if iron else picture - 36 + MapDefinitions.IRON_DOOR_ATLAS

static func describe(main, cell: Vector2i) -> String:
	var its_name = NAMES[of(main, cell)]
	var text = ""
	match main._map_data[cell.x][cell.y]:
		C.DOOR_CLOSED: text = "%s（閉）\n進むと開きます。" % its_name
		C.DOOR_OPEN: text = "%s（開）\n通過できます。" % its_name
		C.DOOR_LOCKED: text = "%s（鍵付き）\n%s" % [its_name, "鍵が壊れていて、もう解錠できません。" if main._jammed_doors.has(cell) else "進むと解錠を試みます。"]
	return text + ("\n炎で燃え、%dターン後に床になります。" % FUEL.turns if of(main, cell) == WOOD else "\n炎では燃えません。")
