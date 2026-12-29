class_name VillageBuilder
extends RefCounted

# Lays out an overworld village: a style picks the kind of settlement, and each
# building comes from a small text blueprint that is rotated so its front door
# faces the nearest road. The result lists every building with the spots where
# its owner stands and its belongings lie; VillageLife populates them.

const CellType = MapDefinitions.CellType
const MAP_WIDTH = MapDefinitions.MAP_WIDTH
const MAP_HEIGHT = MapDefinitions.MAP_HEIGHT

# Blueprint legend (front door on the bottom row; rotated at placement):
#   '#' outer wall (stone or wood)   '=' wooden partition / counter
#   '.' floor   'D' front door   'd' inner door   'L' locked door
#   'i' a spot for a belonging   'o' where the owner stands
#   'r' rock (anvil, hearth)     ' ' outside: left as it is
const BLUEPRINTS = {
	"house": {
		"label": "民家", "material": "any",
		"owner": "villager", "owner_name": "村人", "anger": 0.5,
		"items": ["berry", "gummy", "potion", "ring", "berry"], "count": [1, 2],
		"rows": [
			"######",
			"#i..o#",
			"#....#",
			"#i..i#",
			"##D###",
		],
	},
	"house_two_room": {
		"label": "二間の家", "material": "any",
		"owner": "villager", "owner_name": "村人", "anger": 0.5,
		"items": ["berry", "gummy", "potion", "silver_gummy", "scroll_mapping"], "count": [2, 3],
		"rows": [
			"########",
			"#i.=..i#",
			"#..d...#",
			"#i.=.o.#",
			"#..=...#",
			"####D###",
		],
	},
	"house_l": {
		"label": "鉤の手の家", "material": "any",
		"owner": "villager", "owner_name": "村人", "anger": 0.5,
		"items": ["berry", "gummy", "potion", "ether", "ring"], "count": [2, 3],
		"rows": [
			"#####    ",
			"#i.i#    ",
			"#...#####",
			"#......o#",
			"#...=...#",
			"#i..=..i#",
			"######D##",
		],
	},
	"barn": {
		"label": "納屋", "material": "wood",
		"owner": "villager", "owner_name": "農夫", "anger": 0.45,
		"items": ["berry", "berry", "gummy", "warp_grass"], "count": [2, 4],
		"rows": [
			"########",
			"#i....i#",
			"#......#",
			"#o....i#",
			"#i.....#",
			"##DD####",
		],
	},
	"shop": {
		"label": "よろず屋", "material": "any",
		"owner": "merchant", "owner_name": "商人", "anger": 0.75,
		"items": ["potion", "ether", "gummy", "high_potion", "scroll_teleport"], "count": [3, 4],
		"rows": [
			"#########",
			"#i.i.i.i#",
			"#...o...#",
			"#===.===#",
			"#.......#",
			"#.......#",
			"##D###D##",
		],
	},
	"smithy": {
		"label": "鍛冶場", "material": "stone",
		"owner": "guard", "owner_name": "鍛冶屋", "anger": 0.8,
		"items": ["rusty_sword", "long_sword", "round_shield", "leather_armor", "plate_armor"], "count": [2, 3],
		"rows": [
			"########",
			"#rr.i.i#",
			"#r..o..#",
			"#......#",
			"#i....i#",
			"###D####",
		],
	},
	"elder": {
		"label": "長老の館", "material": "stone",
		"owner": "elder", "owner_name": "村の長老", "anger": 0.35,
		"items": ["life_ring", "golden_gummy", "ring", "high_potion", "scroll_observation", "silver_gummy"], "count": [3, 5],
		"rows": [
			"###########",
			"#ii.#.....#",
			"#i..L..o..#",
			"#####.....#",
			"#...#.....#",
			"#i..d.....#",
			"#..i#.....#",
			"#####.....#",
			"#####D#####",
		],
	},
	"inn": {
		"label": "宿屋", "material": "wood",
		"owner": "villager", "owner_name": "宿の主人", "anger": 0.55,
		"items": ["berry", "potion", "ether", "gummy", "scroll_teleport"], "count": [3, 4],
		"rows": [
			"#############",
			"#i.=..=i.=.i#",
			"#..=..=..=..#",
			"#=d==d==d==d#",
			"#...o.......#",
			"#.i.......i.#",
			"######D######",
		],
	},
	"mage_tower": {
		"label": "魔道士の塔", "material": "stone",
		"owner": "stray_mage", "owner_name": "村の魔道士", "anger": 0.65,
		"items": ["ether", "high_ether", "scroll_teleport", "scroll_mapping", "mage_robe", "fire_staff", "ice_staff", "thunder_staff"], "count": [2, 3],
		"rows": [
			"  ###  ",
			" ##i## ",
			"##...##",
			"#i.o.i#",
			"##...##",
			" ##.## ",
			"  #D#  ",
		],
	},
	"guard_post": {
		"label": "詰所", "material": "stone",
		"owner": "guard", "owner_name": "村の守備隊", "anger": 0.9,
		"items": ["wooden_bow", "round_shield", "long_sword", "leather_armor", "potion"], "count": [2, 3],
		"rows": [
			"#######",
			"#i.i..#",
			"#..o.i#",
			"#i....#",
			"###D###",
		],
	},
}

# Each style: the buildings it always has (an inn first of all: every traveller
# needs a bed for the night), a pool to add a few more from, and what shapes the
# land around them.
const STYLES = {
	"farm": {
		"name": "のどかな農村", "required": ["inn", "house_two_room", "barn", "house"],
		"optional": ["house", "house_l", "barn"], "optional_count": [1, 2],
		"ponds": [1, 2], "big_pond": false, "square": 6,
	},
	"market": {
		"name": "にぎやかな市場町", "required": ["inn", "shop", "shop", "elder"],
		"optional": ["house", "house_l", "house_two_room"], "optional_count": [1, 2],
		"ponds": [0, 1], "big_pond": false, "square": 8,
	},
	"fortified": {
		"name": "木柵に囲まれた砦村", "required": ["inn", "guard_post", "guard_post", "smithy", "elder"],
		"optional": ["house", "house_two_room"], "optional_count": [1, 2],
		"ponds": [0, 1], "big_pond": false, "square": 6,
	},
	"lake": {
		"name": "湖のほとりの村", "required": ["inn", "house", "house_two_room", "shop"],
		"optional": ["mage_tower", "house_l", "barn"], "optional_count": [1, 2],
		"ponds": [1, 1], "big_pond": true, "square": 6,
	},
	"forest": {
		"name": "森に抱かれた集落", "required": ["inn", "mage_tower", "house_l", "house"],
		"optional": ["barn", "house_two_room", "house"], "optional_count": [1, 2],
		"ponds": [1, 2], "big_pond": false, "square": 6,
	},
}

static func pick_style() -> String:
	return STYLES.keys().pick_random()

static func style_name(style_id: String) -> String:
	return STYLES.get(style_id, {}).get("name", "村")

# Pond centres and radii for the style. The caller digs them before roads.
static func plan_ponds(style_id: String, margin: int) -> Array:
	var style = STYLES.get(style_id, STYLES["farm"])
	var ponds = []
	if style.big_pond:
		# One wide lake in a corner quadrant, away from the central square.
		var qx = [12, MAP_WIDTH - 13].pick_random()
		var qy = [12, MAP_HEIGHT - 13].pick_random()
		ponds.append({"center": Vector2i(qx + randi_range(-2, 2), qy + randi_range(-2, 2)), "radius": randi_range(6, 8)})
	var count = randi_range(style.ponds[0], style.ponds[1])
	for i in range(count):
		var px = randi_range(margin + 4, MAP_WIDTH - margin - 5)
		var py = randi_range(margin + 4, MAP_HEIGHT - margin - 5)
		ponds.append({"center": Vector2i(px, py), "radius": randi_range(2, 3)})
	return ponds

static func square_size(style_id: String) -> int:
	return int(STYLES.get(style_id, STYLES["farm"]).square)

# Lays out the village on map_data. rooms gets each building rect appended.
# Returns {"style", "name", "buildings": [...]} for VillageLife.
static func build(map_data: Array, rooms: Array, road_tiles: Array, keep_clear: Array, style_id: String, margin: int) -> Dictionary:
	var style = STYLES.get(style_id, STYLES["farm"])
	var bounds = Rect2i(margin + 1, margin + 1, MAP_WIDTH - 2 * margin - 2, MAP_HEIGHT - 2 * margin - 2)
	if style_id == "fortified":
		var ring = Rect2i(5, 5, MAP_WIDTH - 10, MAP_HEIGHT - 10)
		_build_palisade(map_data, ring, road_tiles)
		bounds = ring.grow(-2)

	var kinds: Array = style.required.duplicate()
	var extra_pool: Array = style.optional.duplicate()
	extra_pool.shuffle()
	for i in range(randi_range(style.optional_count[0], style.optional_count[1])):
		if i < extra_pool.size():
			kinds.append(extra_pool[i])

	var road_set = {}
	for t in road_tiles:
		road_set[t] = true
	var buildings = []
	for kind in kinds:
		var placed = _place_building(map_data, rooms, road_set, keep_clear, bounds, kind)
		if not placed.is_empty():
			buildings.append(placed)
			_lay_path(map_data, rooms, placed.door_fronts)

	match style_id:
		"farm":
			for i in range(randi_range(2, 3)):
				_place_field(map_data, rooms, keep_clear, bounds)
			_place_orchard(map_data, rooms, keep_clear, bounds)
		"forest":
			_scatter_trees(map_data, rooms, keep_clear, 0.11)
		"market":
			_place_well(map_data, rooms)
		"lake":
			_scatter_trees(map_data, rooms, keep_clear, 0.02)
	return {"style": style_id, "name": style.name, "buildings": buildings}

# --- Blueprints ---

# The blueprint as a list of {pos, ch} after mirroring and rotating so that
# the front door faces `facing` (one of the four unit vectors).
static func transform_blueprint(rows: Array, facing: Vector2i, mirror: bool) -> Dictionary:
	var h = rows.size()
	var w = 0
	for r in rows:
		w = maxi(w, r.length())
	var cells = []
	for y in range(h):
		var row: String = rows[y]
		for x in range(w):
			var ch = row[x] if x < row.length() else " "
			if ch == " ":
				continue
			var lx = (w - 1 - x) if mirror else x
			cells.append({"pos": _rotate(Vector2i(lx, y), w, h, facing), "ch": ch})
	var size = Vector2i(w, h) if facing.y != 0 else Vector2i(h, w)
	return {"cells": cells, "size": size}

static func _rotate(p: Vector2i, w: int, h: int, facing: Vector2i) -> Vector2i:
	if facing == Vector2i.DOWN:
		return p
	if facing == Vector2i.UP:
		return Vector2i(w - 1 - p.x, h - 1 - p.y)
	if facing == Vector2i.LEFT:
		# Rotate clockwise: the bottom row becomes the left column.
		return Vector2i(h - 1 - p.y, p.x)
	# RIGHT: rotate anticlockwise, the bottom row becomes the right column.
	return Vector2i(p.y, w - 1 - p.x)

static func _place_building(map_data: Array, rooms: Array, road_set: Dictionary, keep_clear: Array, bounds: Rect2i, kind: String) -> Dictionary:
	var bp = BLUEPRINTS[kind]
	var best = {}
	var best_score = INF
	var found = 0
	for attempt in range(220):
		if found >= 10:
			break
		var center = Vector2i(randi_range(bounds.position.x, bounds.end.x - 1), randi_range(bounds.position.y, bounds.end.y - 1))
		var road = _nearest(road_set, center)
		if road == Vector2i(-1, -1):
			continue
		var delta = road - center
		var facing: Vector2i
		if absi(delta.x) > absi(delta.y):
			facing = Vector2i(signi(delta.x), 0)
		else:
			facing = Vector2i(0, signi(delta.y) if delta.y != 0 else 1)
		var shape = transform_blueprint(bp.rows, facing, randf() < 0.5)
		var origin = center - shape.size / 2
		var rect = Rect2i(origin, shape.size)
		if not bounds.encloses(rect):
			continue
		if not _footprint_is_free(map_data, rooms, keep_clear, shape.cells, origin, rect):
			continue
		var fronts = []
		var ok = true
		for c in shape.cells:
			if c.ch == "D":
				var front = origin + c.pos + facing
				if not _is_open_ground(map_data, front) or _inside_any(rooms, front):
					ok = false
					break
				fronts.append(front)
		if not ok or fronts.is_empty():
			continue
		var score = Vector2(fronts[0]).distance_to(Vector2(_nearest(road_set, fronts[0])))
		found += 1
		if score < best_score:
			best_score = score
			best = {"shape": shape, "origin": origin, "rect": rect, "fronts": fronts}
	if best.is_empty():
		return {}

	var material = bp.material
	if material == "any":
		material = ["stone", "wood"].pick_random()
	var wall = CellType.WALL if material == "stone" else CellType.WOOD_WALL
	var item_cells = []
	var owner_cell = Vector2i(-1, -1)
	var floor_cells = []
	for c in best.shape.cells:
		var p: Vector2i = best.origin + c.pos
		match c.ch:
			"#": map_data[p.x][p.y] = wall
			"=": map_data[p.x][p.y] = CellType.WOOD_WALL
			"D", "d": map_data[p.x][p.y] = CellType.DOOR_CLOSED
			"L": map_data[p.x][p.y] = CellType.DOOR_LOCKED
			"r": map_data[p.x][p.y] = CellType.ROCK
			_:
				map_data[p.x][p.y] = CellType.PLANK_FLOOR
				floor_cells.append(p)
				if c.ch == "i":
					item_cells.append(p)
				elif c.ch == "o":
					owner_cell = p
	rooms.append(best.rect)
	return {
		"kind": kind,
		"label": bp.label,
		"rect": best.rect,
		"door_fronts": best.fronts,
		"owner": bp.owner,
		"owner_name": bp.owner_name,
		"owner_cell": owner_cell,
		"item_cells": item_cells,
		"floor_cells": floor_cells,
		"items": bp["items"].duplicate(),
		"count": bp["count"].duplicate(),
		"anger": bp.anger,
	}

static func _footprint_is_free(map_data: Array, rooms: Array, keep_clear: Array, cells: Array, origin: Vector2i, rect: Rect2i) -> bool:
	for other in rooms:
		if rect.intersects(other.grow(1)):
			return false
	for p in keep_clear:
		if rect.grow(2).has_point(p):
			return false
	for c in cells:
		var p: Vector2i = origin + c.pos
		if not _is_open_ground(map_data, p) or map_data[p.x][p.y] == CellType.ASH:
			return false
	return true

static func _is_open_ground(map_data: Array, p: Vector2i) -> bool:
	if p.x < 0 or p.y < 0 or p.x >= MAP_WIDTH or p.y >= MAP_HEIGHT:
		return false
	var cell = map_data[p.x][p.y]
	return cell == CellType.FLOOR or cell == CellType.GRASS or cell == CellType.ASH

static func _inside_any(rooms: Array, p: Vector2i) -> bool:
	for r in rooms:
		if r.has_point(p):
			return true
	return false

static func _nearest(points: Dictionary, from: Vector2i) -> Vector2i:
	var best = Vector2i(-1, -1)
	var best_d = INF
	for p in points:
		var d = (p - from).length_squared()
		if d < best_d:
			best_d = d
			best = p
	return best

# A stone path from the front door to the nearest paved tile.
static func _lay_path(map_data: Array, rooms: Array, fronts: Array) -> void:
	for start in fronts:
		var came = {start: start}
		var queue = [start]
		var goal = Vector2i(-1, -1)
		var head = 0
		while head < queue.size() and head < 900:
			var p: Vector2i = queue[head]
			head += 1
			if p != start and map_data[p.x][p.y] == CellType.ASH:
				goal = p
				break
			for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
				var n = p + d
				if came.has(n) or not _is_open_ground(map_data, n) or _inside_any(rooms, n):
					continue
				came[n] = p
				queue.append(n)
		if goal == Vector2i(-1, -1):
			continue
		var p = came[goal]
		var steps = 0
		while steps < 30:
			map_data[p.x][p.y] = CellType.ASH
			if p == start:
				break
			p = came[p]
			steps += 1

# --- Style features ---

static func _build_palisade(map_data: Array, ring: Rect2i, road_tiles: Array) -> void:
	var gates = {}
	for t in road_tiles:
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				gates[t + Vector2i(dx, dy)] = true
	for x in range(ring.position.x, ring.end.x):
		for y in range(ring.position.y, ring.end.y):
			var on_edge = x == ring.position.x or y == ring.position.y or x == ring.end.x - 1 or y == ring.end.y - 1
			if not on_edge or gates.has(Vector2i(x, y)):
				continue
			var cell = map_data[x][y]
			if cell == CellType.FLOOR or cell == CellType.GRASS:
				map_data[x][y] = CellType.WOOD_WALL

static func _free_area(map_data: Array, rooms: Array, keep_clear: Array, bounds: Rect2i, size: Vector2i) -> Rect2i:
	for attempt in range(80):
		var pos = Vector2i(randi_range(bounds.position.x, bounds.end.x - size.x), randi_range(bounds.position.y, bounds.end.y - size.y))
		var rect = Rect2i(pos, size)
		if not bounds.encloses(rect):
			continue
		var ok = true
		for other in rooms:
			if rect.intersects(other.grow(1)):
				ok = false
				break
		for p in keep_clear:
			if rect.grow(2).has_point(p):
				ok = false
		if not ok:
			continue
		for x in range(rect.position.x, rect.end.x):
			for y in range(rect.position.y, rect.end.y):
				var cell = map_data[x][y]
				if cell != CellType.FLOOR and cell != CellType.GRASS:
					ok = false
		if ok:
			return rect
	return Rect2i()

# A fenced crop field: rows of fruiting plants with walkable furrows, and a gate.
static func _place_field(map_data: Array, rooms: Array, keep_clear: Array, bounds: Rect2i) -> void:
	var rect = _free_area(map_data, rooms, keep_clear, bounds, Vector2i(randi_range(7, 9), randi_range(5, 7)))
	if rect.size == Vector2i.ZERO:
		return
	var center = Vector2i(MAP_WIDTH / 2, MAP_HEIGHT / 2)
	var mid = rect.get_center()
	var gate: Vector2i
	if absi(center.x - mid.x) > absi(center.y - mid.y):
		gate = Vector2i(rect.end.x - 1 if center.x > mid.x else rect.position.x, mid.y)
	else:
		gate = Vector2i(mid.x, rect.end.y - 1 if center.y > mid.y else rect.position.y)
	for x in range(rect.position.x, rect.end.x):
		for y in range(rect.position.y, rect.end.y):
			var edge = x == rect.position.x or y == rect.position.y or x == rect.end.x - 1 or y == rect.end.y - 1
			if edge:
				map_data[x][y] = CellType.GRASS if Vector2i(x, y) == gate else CellType.WOOD_WALL
			elif (y - rect.position.y) % 2 == 1 and (x - rect.position.x) % 2 == 1:
				map_data[x][y] = CellType.TREE_FRUIT
			else:
				map_data[x][y] = CellType.GRASS
	rooms.append(rect)

static func _place_orchard(map_data: Array, rooms: Array, keep_clear: Array, bounds: Rect2i) -> void:
	var rect = _free_area(map_data, rooms, keep_clear, bounds, Vector2i(7, 7))
	if rect.size == Vector2i.ZERO:
		return
	for x in range(rect.position.x, rect.end.x):
		for y in range(rect.position.y, rect.end.y):
			var lx = x - rect.position.x
			var ly = y - rect.position.y
			if lx % 3 == 0 and ly % 3 == 0:
				map_data[x][y] = CellType.TREE_FRUIT
			else:
				map_data[x][y] = CellType.GRASS

static func _scatter_trees(map_data: Array, rooms: Array, keep_clear: Array, chance: float) -> void:
	var center = Vector2i(MAP_WIDTH / 2, MAP_HEIGHT / 2)
	for x in range(3, MAP_WIDTH - 3):
		for y in range(3, MAP_HEIGHT - 3):
			var p = Vector2i(x, y)
			if map_data[x][y] != CellType.FLOOR and map_data[x][y] != CellType.GRASS:
				continue
			if absi(x - center.x) < 4 and absi(y - center.y) < 4:
				continue
			if randf() >= chance:
				continue
			var blocked = false
			for r in rooms:
				if r.grow(2).has_point(p):
					blocked = true
					break
			for k in keep_clear:
				if (k - p).length_squared() <= 4:
					blocked = true
			if not blocked:
				for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
					var n = p + d
					if map_data[n.x][n.y] == CellType.ASH:
						blocked = true
						break
			if not blocked:
				map_data[x][y] = CellType.TREE_FRUIT if randf() < 0.2 else CellType.TREE

# A small well at a corner of the market square.
static func _place_well(map_data: Array, rooms: Array) -> void:
	if rooms.is_empty():
		return
	var square: Rect2i = rooms[0]
	var spot = Vector2i(square.end.x - 2, square.end.y - 2)
	if map_data[spot.x][spot.y] == CellType.ASH:
		map_data[spot.x][spot.y] = CellType.WATER
