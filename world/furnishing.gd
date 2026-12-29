extends RefCounted

# Sets up the furniture in the houses of a village, the first time anybody comes
# there: beds, tables, shelves, a hearth, and what the trade of the house needs.
# It is laid out on the finished village and not together with it, so that the
# villages of older journeys and the one deep underground are furnished as well.
#
# What stands there are world objects like any others: they burn, can be scooped
# up and are kept with the area. A solid piece makes its tile CellType.FURNITURE,
# and only goes where every other tile of the room can still be walked to.

const Defs = preload("res://world/world_object_defs.gd")
const Builder = preload("res://world/village_builder.gd")
const C = MapDefinitions.CellType
const TILE = MapDefinitions.TILE_SIZE
const STRAIGHT = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const WALLS = [C.WALL, C.WOOD_WALL]
const DOORS = [C.DOOR_CLOSED, C.DOOR_OPEN, C.DOOR_LOCKED]
const ALIKE = 0.85      # of a plan's tiles still being there, to know the house by it
const MOST_SOLID = 0.36 # of a room's tiles

# Where a piece goes: "back" to the wall behind it (one looks at its front), in a
# "corner", at a "side", in the "middle", or "by" the last piece of another kind.
const PLACES = {
	"bed": "corner", "hay": "side", "table": "middle", "chair": "by table", "shelf": "back", "bookshelf": "back",
	"drawers": "back", "hearth": "back", "lamp": "side", "rug": "middle", "barrel": "side", "crate": "side",
	"jar": "side", "rack": "back", "cauldron": "middle", "globe": "side", "wheel": "side", "plant": "side",
}

# Room by room what is wanted there, the most needed first; a list within the
# list means one of these. What finds no room is left out.
const HOME = ["bed", "hearth", "table", "chair", ["shelf", "drawers"], "chair", ["wheel", "jar", "barrel"], ["rug", "plant"]]
const BEDROOM = ["bed", ["drawers", "shelf"], ["lamp", "plant"], "rug"]
const PARLOUR = ["hearth", "table", "chair", "chair", ["shelf", "drawers"], ["wheel", "jar", "plant"], "barrel", "rug"]
const STORE = ["crate", "shelf", "barrel", "crate", "jar", "crate"]
const BARN = ["hay", "hay", "crate", "hay", "barrel", ["jar", "crate"]]
const SHOP = ["shelf", "shelf", "bed", "crate", "shelf", "lamp"] # behind the counter
const FRONT = ["lamp", "rug", "plant", "barrel", "chair"]
const SMITHY = ["rack", "bed", "table", "rack", "barrel", "chair", "crate"]
const HALL = ["hearth", "table", "chair", "chair", "bookshelf", "rug", "bookshelf", "plant", "lamp", "globe"]
const TAVERN = ["hearth", "table", "chair", "chair", "barrel", "table", "chair", "chair", "barrel", "plant"]
const GUEST = ["bed", ["lamp", "jar", "drawers"]]
const STUDY = ["bookshelf", "bed", "cauldron", "globe", "bookshelf", "lamp"]
const WATCH = ["rack", "bed", "table", "chair", "rack", "chair", "barrel"]
# kind of house -> [its largest room, the others]
const HOUSES = {
	"house": [HOME, BEDROOM], "house_two_room": [PARLOUR, BEDROOM], "house_l": [HOME, BEDROOM], "barn": [BARN, BARN],
	"shop": [SHOP, FRONT], "smithy": [SMITHY, STORE], "elder": [HALL, BEDROOM], "inn": [TAVERN, GUEST],
	"mage_tower": [STUDY, STUDY], "guard_post": [WATCH, STORE], "store": [STORE, STORE],
}
const UNPLANNED = ["house", "house", "house", "store", "guard_post"] # what the houses underground may be
const FORGE = ["forge", "anvil", "barrel"] # in place of the rocks in a smithy

var main
var rng := RandomNumberGenerator.new()
var taken := {}
var gaps := {} # the ways through a counter, as good as a door

func _init(main_node):
	main = main_node

# On coming to a village. True if there was anything to do.
static func see_to(main_node) -> bool:
	if main_node._furnished.has("done") or main_node.campaign == null or not main_node.campaign.works.in_village(): return false
	main_node._furnished["done"] = true
	return new(main_node).furnish()

func furnish() -> bool:
	rng.seed = hash([main.countryside().key, main.campaign.works._village()])
	var before: int = main.world_objects.objects.size()
	taken = _what_is_there()
	for room in main._rooms: _house(Rect2i(room))
	if main.world_objects.objects.size() == before: return false
	main._setup_pathfinding()
	if main.current_floor > 0 and main.shadow_manager: main.shadow_manager.rebuild(main._map_data)
	return true

func _what_is_there() -> Dictionary:
	var there = {}
	for group in ["entities", "npcs", "enemies", "allies", "items", "torches", "player"]:
		for thing in main.get_tree().get_nodes_in_group(group):
			if is_instance_valid(thing) and thing is Node2D and not thing.is_queued_for_deletion(): there[FallenItems.grid_of(thing)] = true
	for corpse in main.corpse_manager.corpses if main.corpse_manager else []: if is_instance_valid(corpse): there[corpse.death_grid] = true
	for object in main.world_objects.objects: there[object.get_grid()] = true
	for tiles in [main._traps, main._hazards, main._burning_grass]: there.merge(tiles)
	return there

func _kind(cell: Vector2i) -> int: return main._map_data[cell.x][cell.y] if main._is_grid_in_bounds(cell) else C.WALL

# ------------------------------------------------------------------ house by house

func _house(rect: Rect2i):
	var floors := {}
	for x in range(rect.position.x, rect.end.x):
		for y in range(rect.position.y, rect.end.y):
			if _kind(Vector2i(x, y)) == C.PLANK_FLOOR: floors[Vector2i(x, y)] = true
	if floors.size() < 4: return
	var plan = plan_of(rect)
	if plan == "shop": _counters(rect)
	elif plan == "smithy": _forge(rect)
	if plan == "": plan = UNPLANNED[rng.randi_range(0, UNPLANNED.size() - 1)]
	for gap in gaps: floors.erase(gap)
	var rooms = _rooms_of(floors)
	rooms.sort_custom(func(a, b): return a.size() > b.size())
	if plan == "shop": rooms.sort_custom(func(a, b): return _doors_of(a) < _doors_of(b)) # the customers come in at the front
	for i in rooms.size():
		var locked = rooms[i].any(func(cell): return STRAIGHT.any(func(way): return _kind(cell + way) == C.DOOR_LOCKED))
		_fill(rooms[i], STORE if locked and i > 0 else HOUSES[plan][mini(i, 1)])

# Which of the builder's plans this house was made from, turned whichever way; "" for none.
func plan_of(rect: Rect2i) -> String:
	var best = ""
	var most = ALIKE
	for plan in Builder.BLUEPRINTS:
		var rows: Array = Builder.BLUEPRINTS[plan].rows
		for facing in STRAIGHT:
			for mirror in [false, true]:
				var shape = Builder.transform_blueprint(rows, facing, mirror)
				if shape.size != rect.size: continue
				var alike = 0
				for tile in shape.cells: if _fits(tile.ch, _kind(rect.position + tile.pos)): alike += 1
				var share = float(alike) / shape.cells.size()
				if share > most:
					most = share
					best = plan
	return best

func _doors_of(room: Array) -> int: return room.filter(func(cell): return STRAIGHT.any(func(way): return _kind(cell + way) in DOORS)).size()

static func _fits(ch: String, kind: int) -> bool:
	match ch:
		"#", "=": return kind in WALLS
		"D", "d", "L": return kind in DOORS
		"r": return kind == C.ROCK
	return not (kind in WALLS or kind in DOORS or kind == C.ROCK)

func _rooms_of(floors: Dictionary) -> Array:
	var rooms = []
	var seen = {}
	for start in floors:
		if seen.has(start): continue
		seen[start] = true
		var room = [start]
		for cell in room: # it grows as it is gone through
			for way in STRAIGHT:
				if floors.has(cell + way) and not seen.has(cell + way):
					seen[cell + way] = true
					room.append(cell + way)
		rooms.append(room)
	return rooms

# The partition in a shop is a counter: one sees the goods and the keeper across it.
func _counters(rect: Rect2i):
	var row = []
	var inside = rect.grow(-1)
	for x in range(inside.position.x, inside.end.x):
		for y in range(inside.position.y, inside.end.y):
			if _kind(Vector2i(x, y)) == C.WOOD_WALL: row.append(Vector2i(x, y))
	for cell in row:
		_put("counter", cell, 0 if row.has(cell + Vector2i.LEFT) or row.has(cell + Vector2i.RIGHT) else 1)
		for way in [Vector2i.DOWN, Vector2i.RIGHT]:
			if _kind(cell + way) == C.PLANK_FLOOR and row.has(cell + way * 2): gaps[cell + way] = true

func _forge(rect: Rect2i):
	var rocks = []
	var inside = rect.grow(-1)
	for y in range(inside.position.y, inside.end.y):
		for x in range(inside.position.x, inside.end.x):
			if _kind(Vector2i(x, y)) == C.ROCK: rocks.append(Vector2i(x, y))
	for i in rocks.size(): _put(FORGE[mini(i, FORGE.size() - 1)], rocks[i])

# -------------------------------------------------------------------- piece by piece

func _fill(room: Array, wanted: Array):
	var open := {} # what can still be walked on
	for cell in room: open[cell] = true
	var last := {} # kind -> where the last one went
	var solid := 0
	for want in wanted:
		var kind: String = want[rng.randi_range(0, want.size() - 1)] if want is Array else want
		var heavy = Defs.is_solid(kind)
		if heavy and solid + 1 > ceili(room.size() * MOST_SOLID): continue
		var best = Vector2i(-1, -1)
		var most = 0.0
		for cell in room:
			if taken.has(cell) or not open.has(cell): continue
			var liking = _liking(kind, cell, last)
			if liking <= 0.0: continue
			if STRAIGHT.any(func(way): return _kind(cell + way) in DOORS or gaps.has(cell + way)): continue
			liking += rng.randf() * 0.9
			if liking <= most or heavy and not _leaves_ways(open, cell): continue
			most = liking
			best = cell
		if best == Vector2i(-1, -1): continue
		_put(kind, best)
		last[kind] = best
		if heavy:
			solid += 1
			open.erase(best)

# How well a piece would stand there, 0 for not at all.
func _liking(kind: String, cell: Vector2i, last: Dictionary) -> float:
	var walls = STRAIGHT.map(func(way): return _kind(cell + way) in WALLS)
	var sides = walls.count(true)
	var cornered = (walls[0] or walls[2]) and (walls[1] or walls[3])
	var place: String = PLACES[kind]
	match place:
		"back": return 2.0 if walls[0] else 0.0
		"side": return 0.0 if sides == 0 else 2.0 if cornered else 1.0
		"corner": return (3.0 if walls[0] else 2.0) if cornered else 1.0 if sides > 0 else 0.0
		"middle": return 3.0 - sides
	var other = last.get(place.trim_prefix("by "))
	if other == null: return 0.0
	if cell in [other + Vector2i.LEFT, other + Vector2i.RIGHT]: return 3.0
	return 1.0 if cell == other + Vector2i.DOWN else 0.0

# With something heavy on that tile: can one still get from any other to any other?
func _leaves_ways(open: Dictionary, cell: Vector2i) -> bool:
	var left = open.keys().filter(func(other): return other != cell)
	if left.is_empty(): return false
	var seen = {left[0]: true}
	var edge = [left[0]]
	while not edge.is_empty():
		var at = edge.pop_back()
		for way in STRAIGHT:
			var next = at + way
			if next == cell or seen.has(next) or not open.has(next): continue
			seen[next] = true
			edge.append(next)
	return seen.size() == left.size()

func _put(kind: String, cell: Vector2i, variant := -1):
	if variant < 0: variant = rng.randi_range(0, int(Defs.DEFS[kind].get("variants", 1)) - 1)
	main.world_objects._spawn({"kind": kind, "x": cell.x, "y": cell.y, "variant": variant, "discovered": false})
	if Defs.is_solid(kind): main._map_data[cell.x][cell.y] = C.FURNITURE
	taken[cell] = true

# ------------------------------------------------------------------- the residents

# Whoever goes to bed lies down in one of their own, unless that would be seen.
static func to_bed(main_node, npc):
	if main_node.world_objects == null or not npc.home_rect.has_area(): return
	var at: Vector2i = main_node.tile_map.local_to_map(npc.position)
	if main_node._visible_tiles[at.x][at.y]: return
	var beds = []
	for thing in main_node.world_objects.objects:
		if not Defs.DEFS[thing.get_kind()].has("sleep"): continue
		var bed: Vector2i = thing.get_grid()
		if bed == at: return
		if npc.home_rect.has_point(bed) and not main_node._visible_tiles[bed.x][bed.y] and TerrainTactics.creature_at(main_node, bed) == null: beds.append(bed)
	if not beds.is_empty(): npc.position = Vector2(beds[0]) * TILE
