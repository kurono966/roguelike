class_name DungeonSites
extends RefCounted

# Where the five sealed dungeons lie. One rule: a dungeon has one way in, on
# the surface, and stairs only ever lead up and down inside it. main keeps the
# result as _dungeon_sites (branch -> world map cell).

const W = MapDefinitions.WorldCell
const C = MapDefinitions.CellType

# The stone dungeon is the gentlest and lies nearest home; the others sit
# where the land around them fits.
const FIRST = 0
const LANDS = {
	2: {W.WETLAND: 1.0, W.SWAMP: 1.0, W.SWAMP_EDGE: 1.0, W.COAST: 1.0, W.RIVERBANK: 1.0, W.LAKESHORE: 1.0, W.SEA: 0.6},
	3: {W.FOREST: 1.0, W.DEEP_FOREST: 1.0, W.CONIFER_FOREST: 1.0, W.FOREST_EDGE: 1.0, W.GRASS: 0.2, W.GRASSLAND_EDGE: 0.2},
	4: {W.ROCKLAND: 1.0, W.WASTELAND: 1.0, W.DRYLAND: 1.0, W.DESERT: 0.8, W.DESERT_EDGE: 0.8, W.MOUNTAIN: 0.7},
	5: {W.SNOWLAND: 1.0, W.FROZEN_LAND: 1.0, W.SNOWLAND_EDGE: 1.0, W.HIGHLAND: 1.0, W.ANOMALY_ZONE: 1.0, W.MOUNTAIN: 0.3},
}
const BLOCKED = [W.SEA, W.MOUNTAIN]
const COUNT = 5
# The tower stands apart from the five: a detour near home for whoever likes.
const TOWER = MapDefinitions.TOWER
const TOWER_WITHIN = 12
# Lands from home. To walk through one takes about fifty steps and a fortieth of a full stomach (Travel).
const NEAREST = 7
const FIRST_WITHIN = 13
const FARTHEST = 26

# The stairs at each entrance, and the colour its name is written in.
const STAIRS = {0: C.STAIRS, 2: C.STAIRS_BLUE, 3: C.STAIRS_GREEN, 4: C.STAIRS_RED, 5: C.STAIRS_PURPLE, 10: C.STAIRS_GOLD, TOWER: C.STAIRS}
const COLORS = {0: Color("d8cdb8"), 2: Color("7db4ff"), 3: Color("8fd68a"), 4: Color("ff9a7a"), 5: Color("c9a2ff"), 10: Color("f0cf7a"), TOWER: Color("e6c9ff")}
const ABOUT = {
	0: "石造りの古い迷宮。最初に挑むならここから。",
	2: "水場が多いが、浅瀬伝いに歩いて回れる。水に棲む魔物が出る。",
	3: "草木が茂り、木の壁や草に火が回りやすい。",
	4: "溶岩と火山灰。火の攻撃と延焼に注意。",
	5: "結晶の床が魔法を強め、上にいる者への魔法を跳ね返す。硬い敵が多い。",
	10: "三階までの浅い迷宮。腕試しにちょうどいい。",
	TOWER: "見知らぬ魔物ばかりが棲む、五階建ての塔。寄り道なので、登らなくても星に名前はつけられる。",
}

# Picks the entrances of a new world, before its roads are drawn: the first
# close to home, the others wherever within a day's walk the land suits them.
static func choose(world: Array, villages: Array) -> Array:
	var home = Vector2i(world.size(), 0)
	for village in villages: # the starting village: main takes the first one in this order
		if village < home: home = village
	if villages.is_empty(): home = Vector2i(world.size() / 2, world[0].size() / 2)
	var spots = []
	for x in range(3, world.size() - 3):
		for y in range(3, world[x].size() - 3):
			var cell = Vector2i(x, y)
			if world[x][y] in BLOCKED or world[x][y] in [W.VILLAGE, W.ANOMALY_ZONE] or _steps(cell, home) < NEAREST or _steps(cell, home) > FARTHEST: continue
			if villages.any(func(v): return cell.distance_to(v) < 6): continue
			spots.append(cell)
	spots.shuffle()
	var chosen = []
	for cell in spots:
		if _steps(cell, home) <= FIRST_WITHIN:
			chosen.append(cell)
			break
	var branches = LANDS.keys()
	branches.shuffle()
	for branch in branches:
		for apart in [9, 6, 3]:
			var best = null
			var best_fit = -1.0
			for cell in spots:
				if chosen.any(func(other): return cell.distance_to(other) < apart): continue
				var fit = _fit(world, cell, LANDS[branch])
				if fit > best_fit:
					best_fit = fit
					best = cell
			if best != null:
				chosen.append(best)
				break
	for cell in chosen: world[cell.x][cell.y] = W.DUNGEON
	return chosen

static func _steps(a: Vector2i, b: Vector2i) -> int: return maxi(absi(a.x - b.x), absi(a.y - b.y))

# Settles the five sites on a world map, new or from an older save. Changes
# the map where it must: adds missing entrances and cuts a road to any that
# mountains or water shut off or leave a long way round.
static func settle(world: Array, home: Vector2i) -> Dictionary:
	if world.is_empty(): return {}
	var cells: Array[Vector2i] = []
	for x in world.size():
		for y in world[x].size():
			if world[x][y] != W.DUNGEON: continue
			if cells.size() < COUNT: cells.append(Vector2i(x, y))
			else: world[x][y] = W.GRASS
	while cells.size() < COUNT:
		var spot = free_spot(world, home, cells)
		world[spot.x][spot.y] = W.DUNGEON
		cells.append(spot)
	for cell in cells: _open_road(world, home, cell)
	var sites = _assign(world, home, cells)
	sites[TOWER] = _raise_tower(world, home, cells)
	return sites

static func _band(cell: Vector2i, home: Vector2i, bands: Array) -> int:
	return bands.filter(func(within): return _steps(cell, home) > within).size()

# Somewhere near home, away from the others and from ground that is `taken`,
# but no nearer than the nearest of the five: that is where to go first.
static func _raise_tower(world: Array, home: Vector2i, others: Array[Vector2i], taken: Array = []) -> Vector2i:
	var paths = _grid(world, true)
	var nearest = others.map(func(other): return paths.get_id_path(home, other).size()).min()
	var spots = []
	for x in range(3, world.size() - 3):
		for y in range(3, world[x].size() - 3):
			var cell = Vector2i(x, y)
			if world[x][y] in BLOCKED or world[x][y] in [W.VILLAGE, W.DUNGEON, W.ANOMALY_ZONE] or cell in taken: continue
			if _steps(cell, home) < 4 or others.any(func(other): return _steps(cell, other) < 4): continue
			spots.append(cell)
	spots.shuffle()
	# Close by if the land allows, else as close as it does.
	var bands = range(TOWER_WITHIN, FARTHEST + 1, 4)
	spots.sort_custom(func(a, b): return _band(a, home, bands) < _band(b, home, bands))
	var spot = null
	for cell in spots:
		if paths.get_id_path(home, cell).size() < nearest: continue
		spot = cell
		break
	if spot == null: spot = free_spot(world, home, others)
	world[spot.x][spot.y] = W.DUNGEON
	_open_road(world, home, spot)
	return spot

static func _assign(world: Array, home: Vector2i, cells: Array[Vector2i]) -> Dictionary:
	var paths = _grid(world, true)
	var rest = cells.duplicate()
	var steps = {}
	for cell in cells: steps[cell] = paths.get_id_path(home, cell).size()
	rest.sort_custom(func(a, b): return steps[a] < steps[b] if steps[a] != steps[b] else a < b)
	var sites = {FIRST: rest.pop_front()}
	var best = {}
	var best_score = -1.0
	for order in _orders(LANDS.keys()):
		var score = 0.0
		for i in order.size(): score += _fit(world, rest[i], LANDS[order[i]])
		if score <= best_score: continue
		best_score = score
		best = {}
		for i in order.size(): best[order[i]] = rest[i]
	sites.merge(best)
	return sites

# How much of the land within three cells suits the dungeon.
static func _fit(world: Array, cell: Vector2i, lands: Dictionary) -> float:
	var total = 0.0
	for x in range(maxi(0, cell.x - 3), mini(world.size(), cell.x + 4)):
		for y in range(maxi(0, cell.y - 3), mini(world[x].size(), cell.y + 4)):
			total += lands.get(world[x][y], 0.0)
	return total

static func _orders(items: Array) -> Array:
	if items.size() <= 1: return [items]
	var out = []
	for item in items:
		var others = items.duplicate()
		others.erase(item)
		for tail in _orders(others): out.append([item] + tail)
	return out

# A walkable cell with room around it, away from home and the given cells.
static func free_spot(world: Array, home: Vector2i, cells: Array[Vector2i]) -> Vector2i:
	var paths = _grid(world, true)
	for apart in [10, 7, 4, 2]:
		var spots = []
		for x in range(3, world.size() - 3):
			for y in range(3, world[x].size() - 3):
				var cell = Vector2i(x, y)
				if world[x][y] in BLOCKED or world[x][y] in [W.VILLAGE, W.DUNGEON, W.ANOMALY_ZONE] or cell.distance_to(home) < apart or _steps(cell, home) > FARTHEST: continue
				if cells.any(func(other): return cell.distance_to(other) < apart): continue
				spots.append(cell)
		spots.shuffle()
		for cell in spots:
			if not paths.get_id_path(home, cell).is_empty(): return cell
	# A home shut in on all sides: anywhere will do, the road is cut later.
	while true:
		var cell = Vector2i(randi_range(3, world.size() - 4), randi_range(3, world[0].size() - 4))
		if cell != home and not cells.has(cell): return cell
	return home

# Steps go four ways here, as when walking from area to area on foot.
static func _open_road(world: Array, home: Vector2i, cell: Vector2i):
	var way = _grid(world, true)
	if not way.get_id_path(home, cell).is_empty():
		way.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ALWAYS
		if way.get_id_path(home, cell).size() <= _steps(home, cell) * 1.4 + 6: return
	for step in _grid(world, false).get_id_path(home, cell):
		if world[step.x][step.y] in BLOCKED: world[step.x][step.y] = W.ROAD

static func _grid(world: Array, closed: bool) -> AStarGrid2D:
	var grid = AStarGrid2D.new()
	grid.region = Rect2i(0, 0, world.size(), world[0].size())
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	for x in world.size():
		for y in world[x].size():
			if not world[x][y] in BLOCKED: continue
			if closed: grid.set_point_solid(Vector2i(x, y))
			else: grid.set_point_weight_scale(Vector2i(x, y), 3.0 if world[x][y] == W.MOUNTAIN else 6.0)
	return grid

# ---------------------------------------------------------------- persistence

static func serialize(sites: Dictionary) -> Array:
	return sites.keys().map(func(branch): return {"branch": branch, "x": sites[branch].x, "y": sites[branch].y})

# Older saves have no sites, and may hold coloured stairs that used to join
# one dungeon to another: those become plain floor.
static func restore(main, data):
	main._dungeon_sites = {}
	if data is Array:
		for entry in data: main._dungeon_sites[int(entry.branch)] = Vector2i(int(entry.x), int(entry.y))
	if main._dungeon_sites.size() > COUNT: return
	if main._dungeon_sites.size() == COUNT: # from before there was a tower: put it where nobody has been
		var others: Array[Vector2i] = []
		others.assign(main._dungeon_sites.values())
		var known = [main._world_player_pos]
		for key in main._floor_caches:
			if str(key).begins_with("local_overworld_"): known.append(Vector2i(int(str(key).split("_")[2]), int(str(key).split("_")[3])))
		main._dungeon_sites[TOWER] = _raise_tower(main._world_map_data, main._starting_village_pos, others, known)
		return
	main._dungeon_sites = settle(main._world_map_data, main._starting_village_pos)
	if main.current_floor > 0: main._world_player_pos = main.dungeon_entrance(main._current_branch)
	var plain = STAIRS.get(main.dungeon_at(main._world_player_pos), C.FLOOR) if main.current_floor == 0 else C.FLOOR
	var joining = [C.STAIRS_BLUE, C.STAIRS_GREEN, C.STAIRS_RED, C.STAIRS_PURPLE]
	if main.current_floor == 0: joining.append(C.STAIRS)
	for x in main._map_data.size():
		for y in main._map_data[x].size():
			if main._map_data[x][y] in joining: main._map_data[x][y] = plain
