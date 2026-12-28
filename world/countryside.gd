extends RefCounted

# The lay of the land. What lies on a tile of the surface follows from where the
# tile is in the wide world, not from which area it belongs to: an area is only
# the 50 x 50 tiles being walked just now, cut out of one country. Woods thin
# out into meadows, a coast or a river runs on from one area into the next, and
# a road leaves an area exactly where it enters the other.
#
# Everything here is worked out from the world map and one number (the seed), so
# either side of a border can be made first, alone, and still fit.

const C = MapDefinitions.CellType
const W = MapDefinitions.WorldCell
const SIZE = MapDefinitions.MAP_WIDTH # an area is square
const WORLD = MapDefinitions.MAP_WIDTH # and so is the world, in areas
const HALF = SIZE / 2.0

# What each land is made of, as shares from 0 to 1.
enum { GRASS, TREE, ROCK, POND, ICE, CRYSTAL, PIT, PARTS }
const LANDS = {
	W.GRASS: [0.93, 0.05, 0.02, 0.03, 0.0, 0.0, 0.0],
	W.GRASSLAND_EDGE: [0.92, 0.11, 0.015, 0.03, 0.0, 0.0, 0.0],
	W.FOREST_EDGE: [0.9, 0.18, 0.02, 0.03, 0.0, 0.0, 0.0],
	W.FOREST: [0.86, 0.34, 0.02, 0.035, 0.0, 0.0, 0.0],
	W.DEEP_FOREST: [0.8, 0.5, 0.02, 0.035, 0.0, 0.0, 0.0],
	W.CONIFER_FOREST: [0.6, 0.4, 0.05, 0.02, 0.02, 0.0, 0.0],
	W.DRYLAND: [0.42, 0.03, 0.05, 0.0, 0.0, 0.0, 0.0],
	W.DESERT_EDGE: [0.15, 0.015, 0.05, 0.0, 0.0, 0.0, 0.0],
	W.DESERT: [0.03, 0.008, 0.05, 0.004, 0.0, 0.0, 0.0],
	W.ROCKLAND: [0.36, 0.03, 0.27, 0.01, 0.0, 0.0, 0.0],
	W.HIGHLAND: [0.66, 0.05, 0.16, 0.01, 0.0, 0.0, 0.0],
	W.MOUNTAIN: [0.20, 0.02, 0.60, 0.0, 0.0, 0.0, 0.0],
	W.WETLAND: [0.9, 0.1, 0.01, 0.22, 0.0, 0.0, 0.0],
	W.SWAMP_EDGE: [0.86, 0.14, 0.01, 0.19, 0.0, 0.0, 0.0],
	W.SWAMP: [0.78, 0.18, 0.01, 0.32, 0.0, 0.0, 0.0],
	W.SNOWLAND_EDGE: [0.26, 0.10, 0.06, 0.01, 0.10, 0.0, 0.0],
	W.SNOWLAND: [0.08, 0.07, 0.05, 0.01, 0.24, 0.0, 0.0],
	W.FROZEN_LAND: [0.03, 0.02, 0.06, 0.05, 0.52, 0.0, 0.0],
	W.COAST: [0.26, 0.04, 0.04, 0.0, 0.0, 0.0, 0.0],
	W.RIVERBANK: [0.9, 0.15, 0.02, 0.02, 0.0, 0.0, 0.0],
	W.LAKESHORE: [0.88, 0.13, 0.02, 0.04, 0.0, 0.0, 0.0],
	W.WASTELAND: [0.07, 0.01, 0.13, 0.0, 0.0, 0.0, 0.0],
	W.ANOMALY_ZONE: [0.05, 0.02, 0.09, 0.04, 0.0, 0.34, 0.05],
	W.SEA: [0.30, 0.03, 0.03, 0.0, 0.0, 0.0, 0.0],
}
# People and their works stand on some land or other: that of the lands around.
# What the soil looks like, against common earth: sand, snow, peat ...
const SOIL = {
	W.DEEP_FOREST: Color(0.84, 0.94, 0.82), W.CONIFER_FOREST: Color(0.92, 1.0, 1.04),
	W.DRYLAND: Color(1.20, 1.06, 0.82), W.DESERT_EDGE: Color(1.42, 1.20, 0.86), W.DESERT: Color(1.70, 1.40, 0.92),
	W.ROCKLAND: Color(1.06, 1.08, 1.14), W.HIGHLAND: Color(1.04, 1.04, 1.0), W.MOUNTAIN: Color(1.06, 1.10, 1.18),
	W.WETLAND: Color(0.80, 0.90, 0.84), W.SWAMP_EDGE: Color(0.76, 0.86, 0.78), W.SWAMP: Color(0.64, 0.76, 0.68),
	W.SNOWLAND_EDGE: Color(1.40, 1.55, 1.90), W.SNOWLAND: Color(1.90, 2.15, 2.75), W.FROZEN_LAND: Color(1.80, 2.20, 2.95),
	W.COAST: Color(1.45, 1.28, 0.98), W.SEA: Color(1.45, 1.28, 0.98),
	W.WASTELAND: Color(0.86, 0.78, 0.76), W.ANOMALY_ZONE: Color(0.90, 0.84, 1.25),
}
const CLIMATE_NODE = 10 # tiles from one node of the climate to the next
const CLIMATE_NODES = SIZE * 3 / CLIMATE_NODE + 1
const WORKS = [W.ROAD, W.VILLAGE, W.DUNGEON]
const NO_WAY = [W.SEA, W.MOUNTAIN] # nobody walks into these areas
const IN_THE_WAY = [C.TREE, C.TREE_FRUIT, C.ROCK, C.WATER, C.PIT]
const STEPS = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]

const NODE = 5 # the mix of lands is worked out every so many tiles and evened out between
const BLEND = 0.24 # half the width of the change from one land to the next, in areas
const SHORE = [10.0, 9.0] # how far the sea reaches into the land beside it, and how much that wavers
const CLIFF = [9.0, 8.0]
const ROAD_HALF = 1.45
const WAY_HALF = 1.35 # kept free of whatever blocks the way, though nothing shows it
const RIVER_HALF = 2.1
const BROOK = 0.030 # brooks run where a very broad noise is this close to nothing

var world: Array # the world map, as it is now
var key := 0
var claims := {} # areas to be taken for another land than the map says (trials)
var _begun := {} # areas being laid out in portions: area -> what there is of it
var _ford := false # the tile just worked out lies under shallow water
var _lay := FastNoiseLite.new() # broad: which land, how the coast runs
var _patch := FastNoiseLite.new() # grass and bare ground
var _wood := FastNoiseLite.new() # clumps of trees
var _crag := FastNoiseLite.new() # outcrops
var _pool := FastNoiseLite.new() # standing water, ice
var _sway := FastNoiseLite.new() # how lines drawn straight bend in truth
var _brook := FastNoiseLite.new() # small running waters

func _init(world_map: Array, seed_number: int):
	world = world_map
	key = seed_number
	for one in [[_lay, 0.021, 3], [_patch, 0.075, 3], [_wood, 0.085, 2], [_crag, 0.095, 2], [_pool, 0.042, 3], [_sway, 0.020, 1], [_brook, 0.0075, 2]]:
		var noise: FastNoiseLite = one[0]
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = one[1]
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = one[2]
		noise.seed = absi(hash([key, one[1]])) % 1000000

# ------------------------------------------------------------ the world map

func cell(area: Vector2i) -> int:
	if claims.has(area): return claims[area]
	# The world ends in the sea.
	if area.x < 0 or area.y < 0 or area.x >= world.size() or area.y >= world[area.x].size(): return W.SEA
	return world[area.x][area.y]

func is_passable(area: Vector2i) -> bool: return not cell(area) in NO_WAY

# The land itself, under roads and houses.
func land(area: Vector2i) -> int:
	var here = cell(area)
	if not here in WORKS: return here
	var counts := {}
	for reach in [1, 2]:
		for dx in range(-reach, reach + 1):
			for dy in range(-reach, reach + 1):
				var other = cell(area + Vector2i(dx, dy))
				if other in WORKS or other in NO_WAY: continue
				counts[other] = int(counts.get(other, 0)) + 1
		if not counts.is_empty(): break
	var best = W.GRASS
	var most = 0
	for kind in counts:
		if counts[kind] > most or (counts[kind] == most and kind < best):
			most = counts[kind]
			best = kind
	return best

# A number from 0 to 1 that belongs to a place, always the same one.
func _chance(place: Vector2i, salt: int) -> float:
	return float(absi(hash(Vector4i(place.x, place.y, salt, key))) % 100003) / 100003.0

# Where the ways through an area meet, in tiles of the wide world. Villages and
# dungeons have it in the middle, elsewhere it lies anywhere around there.
func heart(area: Vector2i) -> Vector2:
	var middle = (Vector2(area) + Vector2(0.5, 0.5)) * SIZE + Vector2.ONE
	if cell(area) in [W.VILLAGE, W.DUNGEON]: return middle
	return middle + Vector2(_chance(area, 1) - 0.5, _chance(area, 2) - 0.5) * 20.0

# Where the way between two neighbouring areas crosses their border: on the
# straight line between their hearts, so that it goes on without a corner.
func gate(area: Vector2i, step: Vector2i) -> Vector2:
	var here = heart(area)
	var there = heart(area + step)
	var middle = (Vector2(area) + Vector2(0.5, 0.5)) * SIZE
	var border = middle + Vector2(step) * HALF
	if W.VILLAGE in [cell(area), cell(area + step)]: return border + Vector2(absi(step.y), absi(step.x))
	var t = (border.x - here.x) / (there.x - here.x) if step.x != 0 else (border.y - here.y) / (there.y - here.y)
	return here.lerp(there, clampf(t, 0.0, 1.0))

func _road_steps(area: Vector2i) -> Array:
	if not cell(area) in WORKS: return []
	return STEPS.filter(func(step): return cell(area + step) in WORKS)

# A road that only passes through takes the corner in a bow; everything else
# meets at the heart. Either way this is the place all ways of an area lead to.
func hub(area: Vector2i) -> Vector2:
	var roads = _road_steps(area)
	if cell(area) != W.ROAD or roads.size() != 2: return heart(area)
	return _bow(gate(area, roads[0]), heart(area), gate(area, roads[1]), 0.5)

static func _bow(from: Vector2, by: Vector2, to: Vector2, t: float) -> Vector2:
	return from.lerp(by, t).lerp(by.lerp(to, t), t)

# Where a river turns within an area: clear of the middle.
func _bend(area: Vector2i) -> Vector2:
	var turn = _chance(area, 7) * TAU
	return (Vector2(area) + Vector2(0.5, 0.5)) * SIZE + Vector2.from_angle(turn) * (12.0 + 4.0 * _chance(area, 8))

# ------------------------------------------------------------ one area

# {map_data, ways, fords}: ways holds the tiles that must stay open (nothing may
# be built there), fords those under water shallow enough to wade.
func lay_out(area: Vector2i) -> Dictionary:
	var work = _begin(area)
	while work.map_data.size() < SIZE: _next_column(work)
	_begun.erase(area)
	return {"map_data": work.map_data, "ways": work.ways, "fords": work.fords}

# The same a few columns at a time, for an area that will soon be wanted, so that
# nobody has to wait at its border. True while there is something left to do.
func prepare(area: Vector2i, columns: int) -> bool:
	if _begun.size() > 12 and not _begun.has(area): _begun.clear() # long passed by
	var work = _begin(area)
	for i in columns:
		if work.map_data.size() < SIZE: _next_column(work)
	return work.map_data.size() < SIZE

func _begin(area: Vector2i) -> Dictionary:
	if claims.is_empty() and _begun.has(area): return _begun[area]
	var work := {"area": area, "map_data": [], "ways": {}, "fords": [], "mix": [], "lines": {}, "near": {}}
	if is_passable(area):
		work.mix = _mix(area)
		work.lines = _lines(area)
		work.near = _surroundings(area)
	if claims.is_empty(): _begun[area] = work
	return work

func _next_column(work: Dictionary):
	var x: int = work.map_data.size()
	var from: Vector2i = work.area * SIZE
	var column := []
	column.resize(SIZE)
	work.map_data.append(column)
	if work.mix.is_empty():
		column.fill(C.WATER if cell(work.area) == W.SEA else C.ROCK)
		return
	for y in SIZE:
		_ford = false
		var found = _tile(Vector2(from.x + x + 0.5, from.y + y + 0.5), Vector2i(from.x + x, from.y + y), x, y, work.mix, work.lines, work.near)
		if _ford: work.fords.append(Vector2i(x, y))
		if found < 0:
			found = -found - 1
			work.ways[Vector2i(x, y)] = true
		column[y] = found

# What lies on one tile; on a way it comes back as -1 - cell.
func _tile(at: Vector2, tile: Vector2i, x: int, y: int, mix: Array, lines: Dictionary, near: Dictionary) -> int:
	# The mix of lands here, between the four nodes around.
	var nx = x / NODE
	var ny = y / NODE
	var fx = (x % NODE + 0.5) / NODE
	var fy = (y % NODE + 0.5) / NODE
	var a: PackedFloat32Array = mix[nx][ny]
	var b: PackedFloat32Array = mix[nx + 1][ny]
	var c: PackedFloat32Array = mix[nx][ny + 1]
	var d: PackedFloat32Array = mix[nx + 1][ny + 1]
	var ka = (1.0 - fx) * (1.0 - fy)
	var kb = fx * (1.0 - fy)
	var kc = (1.0 - fx) * fy
	var kd = fx * fy

	# How near people live: there the land is tame and the roads run straight.
	var wild = 1.0
	for rect in near.villages: wild = minf(wild, clampf(_apart(at, rect) / 14.0, 0.0, 1.0))

	var speck = float(hash(tile) % 1009) / 1009.0
	var bend = Vector2(_sway.get_noise_2d(at.x + 900.0, at.y), _sway.get_noise_2d(at.x, at.y + 900.0))
	var on_way = false
	var paved = false
	var walker = at + bend * 7.0 * wild
	for line in lines.roads:
		if _off(walker, line) < ROAD_HALF: paved = true
	if not paved:
		for line in lines.ways:
			if _off(walker, line) < WAY_HALF:
				on_way = true
				break

	# Ground, before anything stands on it.
	var ground = C.FLOOR
	var share = a[GRASS] * ka + b[GRASS] * kb + c[GRASS] * kc + d[GRASS] * kd
	var ragged = (speck - 0.5) * 0.10
	var broad = _lay.get_noise_2d(at.x * 1.4 + 4000.0, at.y * 1.4)
	if _rank(_patch.get_noise_2dv(at) * 0.6 + broad * 0.8, 0.27) + ragged < share: ground = C.GRASS

	var water = false
	var beach = 99.0
	var waver = 0.0
	if not near.sea.is_empty() or not near.cliffs.is_empty(): waver = _lay.get_noise_2d(at.x * 1.5, at.y * 1.5) * 2.2 + _patch.get_noise_2dv(at) * 0.30
	if not near.sea.is_empty():
		var gap = _apart_from(at, near.sea)
		var reach = lerpf(2.5, SHORE[0] + SHORE[1] * clampf(waver, -1.0, 1.0), wild)
		beach = gap - reach
		if beach < 0.0: water = true
		elif beach < 1.0 + 2.5 * wild: ground = C.FLOOR
	if not water:
		for line in lines.rivers:
			var bank = _off(at + bend * 13.0, line) - RIVER_HALF - bend.x * 1.2 - line[2]
			if bank < 0.0: water = true
			elif bank < 1.0 and speck < 0.55: ground = C.FLOOR
			beach = minf(beach, bank)
	var brook = false
	if not water and share > 0.5:
		# A brook: narrow, and here and there so shallow that one simply walks on.
		var run = absf(_brook.get_noise_2dv(at))
		var width = BROOK * wild * minf(1.0, (share - 0.5) * 4.0)
		if run < width * (0.75 + 1.6 * _sway.get_noise_2d(at.x * 1.7 + 50.0, at.y * 1.7)): water = true
		elif run < width * 0.5: brook = true
		beach = minf(beach, (run - width) * 90.0)
	var frozen = false
	var ice = a[ICE] * ka + b[ICE] * kb + c[ICE] * kc + d[ICE] * kd
	var pond = (a[POND] * ka + b[POND] * kb + c[POND] * kc + d[POND] * kd) * wild
	if not water and (pond > 0.001 or ice > 0.01):
		var hollow = _rank(_pool.get_noise_2dv(at), 0.27)
		if hollow < pond: water = true
		elif hollow < pond + ice: frozen = true
		beach = minf(beach, (hollow - pond) * 14.0)

	if paved: return -1 - (C.PLANK_FLOOR if water else C.ASH)
	if on_way:
		_ford = water or brook
		return -1 - (C.FLOOR if water else ground)

	# Cliffs beside the mountains nobody can enter.
	if not near.cliffs.is_empty() and not water:
		var gap = _apart_from(at, near.cliffs)
		var foot = gap - lerpf(2.5, CLIFF[0] + CLIFF[1] * clampf(waver, -1.0, 1.0), wild)
		if foot < 0.0: return C.ROCK
		if foot < 6.0 and speck < 0.55 * (1.0 - foot / 6.0) * (1.0 - foot / 6.0): return C.ROCK
	if water: return C.WATER
	if brook:
		_ford = true
		return ground

	var void_ = a[PIT] * ka + b[PIT] * kb + c[PIT] * kc + d[PIT] * kd
	if void_ > 0.001 and _rank(_crag.get_noise_2d(at.x + 500.0, at.y), 0.30) < void_: return C.PIT
	var gems = a[CRYSTAL] * ka + b[CRYSTAL] * kb + c[CRYSTAL] * kc + d[CRYSTAL] * kd
	if gems > 0.001 and _rank(_patch.get_noise_2d(at.x, at.y + 500.0), 0.27) + ragged < gems: ground = C.CRYSTAL_FLOOR
	if frozen: ground = C.ICE

	var luck = float(hash(Vector2i(tile.y, tile.x + 7919)) % 1009) / 1009.0
	var stone = (a[ROCK] * ka + b[ROCK] * kb + c[ROCK] * kc + d[ROCK] * kd) * (0.35 + 0.65 * wild)
	if _rank(_crag.get_noise_2dv(at), 0.30) + ragged < stone * 0.75: return C.ROCK
	if luck < stone * 0.12: return C.ROCK
	if beach > 1.2 and not frozen:
		var trees = (a[TREE] * ka + b[TREE] * kb + c[TREE] * kc + d[TREE] * kd) * (0.3 + 0.7 * wild)
		var clump = _rank(_wood.get_noise_2dv(at) * 0.6 + _lay.get_noise_2d(at.x * 1.3, at.y * 1.3 + 4000.0) * 0.9, 0.31)
		# Woods stand in clumps with glades between; single trees anywhere.
		if speck < minf(0.74, trees * (0.06 + 2.7 * clump * clump)):
			return C.TREE_FRUIT if luck > 0.90 else C.TREE
	return ground

# A noise value as its place among all values it takes, 0 to 1.
static func _rank(value: float, spread: float) -> float: return 1.0 / (1.0 + exp(-1.7 * value / spread))

static func _apart(at: Vector2, rect: Rect2) -> float:
	var gap = Vector2(maxf(maxf(rect.position.x - at.x, at.x - rect.end.x), 0.0), maxf(maxf(rect.position.y - at.y, at.y - rect.end.y), 0.0))
	return gap.length()

# Distance to the nearest of several areas, the corners between them filled in.
static func _apart_from(at: Vector2, rects: Array) -> float:
	var sum = 0.0
	for rect in rects: sum += exp(-_apart(at, rect) / 5.0)
	return maxf(0.0, -5.0 * log(maxf(sum, 0.000001)))

static func _off(at: Vector2, line: Array) -> float:
	return at.distance_to(Geometry2D.get_closest_point_to_segment(at, line[0], line[1]))

static func _rect(area: Vector2i) -> Rect2: return Rect2(Vector2(area) * SIZE, Vector2(SIZE, SIZE))

# ------------------------------------------------------------ what lies around

func _surroundings(area: Vector2i) -> Dictionary:
	var near := {"sea": [], "cliffs": [], "villages": []}
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var other = area + Vector2i(dx, dy)
			match cell(other):
				W.SEA: near.sea.append(_rect(other))
				W.MOUNTAIN: near.cliffs.append(_rect(other))
				W.VILLAGE: near.villages.append(_rect(other))
	return near

# Roads, the ways that stay open and rivers, as [from, to, extra width]. Those of
# the areas around count too, as they may stray over the border.
func _lines(area: Vector2i) -> Dictionary:
	var lines := {"roads": [], "ways": [], "rivers": []}
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var one = area + Vector2i(dx, dy)
			var here = cell(one)
			if here == W.RIVERBANK: _add_river(lines.rivers, one)
			if here in NO_WAY: continue
			var middle = hub(one)
			var roads = _road_steps(one)
			var passes = here == W.ROAD and roads.size() == 2
			for step in STEPS:
				if not is_passable(one + step): continue
				if not step in roads: lines.ways.append([middle, gate(one, step), 0.0])
				elif not passes: lines.roads.append([middle, gate(one, step), 0.0])
			if passes:
				var last = gate(one, roads[0])
				for i in range(1, 9):
					var next = _bow(gate(one, roads[0]), heart(one), gate(one, roads[1]), i / 8.0)
					lines.roads.append([last, next, 0.0])
					last = next
	# Only what can reach this area at all.
	var reach = _rect(area).grow(12.0)
	for kind in lines:
		lines[kind] = lines[kind].filter(func(line): return Rect2(line[0], Vector2.ZERO).expand(line[1]).grow(0.1).intersects(reach))
	return lines

func _add_river(rivers: Array, area: Vector2i):
	var here = _bend(area)
	var joined = 0
	for step in STEPS:
		var other = area + step
		if cell(other) == W.RIVERBANK:
			rivers.append([here, (here + _bend(other)) / 2.0, 0.0])
			joined += 1
	if joined <= 1: # its end: the sea if that is near, else a pool
		for step in STEPS:
			if cell(area + step) == W.SEA:
				rivers.append([here, here + Vector2(step) * SIZE * 0.8, 0.6])
				return
		rivers.append([here, here + Vector2(0.1, 0.0), 3.2])

# The mix of lands at the nodes of an area: [nx][ny] -> shares.
func _mix(area: Vector2i) -> Array:
	var lands := {}
	for dx in range(-1, 2):
		for dy in range(-1, 2): lands[area + Vector2i(dx, dy)] = land(area + Vector2i(dx, dy))
	var rows := []
	for nx in SIZE / NODE + 1:
		var row := []
		for ny in SIZE / NODE + 1:
			var parts := PackedFloat32Array()
			parts.resize(PARTS)
			for pair in weights(Vector2(area * SIZE) + Vector2(nx, ny) * NODE):
				var stuff: Array = LANDS.get(lands[pair[0]] if lands.has(pair[0]) else land(pair[0]), LANDS[W.GRASS])
				for i in PARTS: parts[i] += stuff[i] * pair[1]
			row.append(parts)
		rows.append(row)
	return rows

# Which areas' lands a point of the wide world partakes of: [[area, share], ...].
# The line between two lands wanders, so that it never runs along a border.
func weights(at: Vector2) -> Array:
	var stray = Vector2(_lay.get_noise_2d(at.x, at.y + 300.0), _lay.get_noise_2d(at.x + 300.0, at.y)) * 34.0
	var p = (at + stray) / SIZE - Vector2(0.5, 0.5)
	var first = Vector2i(p.floor())
	var tx = smoothstep(0.5 - BLEND, 0.5 + BLEND, p.x - first.x)
	var ty = smoothstep(0.5 - BLEND, 0.5 + BLEND, p.y - first.y)
	return [[first, (1.0 - tx) * (1.0 - ty)], [first + Vector2i(1, 0), tx * (1.0 - ty)],
		[first + Vector2i(0, 1), (1.0 - tx) * ty], [first + Vector2i(1, 1), tx * ty]]

# The colour of the soil over an area and the eight around it, one pixel for
# every node of CLIMATE_NODE tiles; between them it changes evenly.
func climate(area: Vector2i) -> Image:
	var image = Image.create(CLIMATE_NODES, CLIMATE_NODES, false, Image.FORMAT_RGBH) # half floats: a browser can blend those
	var soil := {} # area -> colour
	var shores := []
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			var other = area + Vector2i(dx, dy)
			soil[other] = SOIL.get(land(other), Color.WHITE)
			if cell(other) == W.SEA: shores.append(_rect(other))
	for nx in CLIMATE_NODES:
		for ny in CLIMATE_NODES:
			var at = Vector2((area - Vector2i.ONE) * SIZE) + Vector2(nx, ny) * CLIMATE_NODE
			var color = Color(0, 0, 0)
			for pair in weights(at): color += soil.get(pair[0], Color.WHITE) * pair[1]
			if not shores.is_empty(): color = color.lerp(SOIL[W.COAST], 0.8 * clampf(1.0 - (_apart_from(at, shores) - SHORE[0]) / 14.0, 0.0, 1.0))
			image.set_pixel(nx, ny, color)
	return image
