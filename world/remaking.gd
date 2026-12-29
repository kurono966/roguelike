extends RefCounted

# 観測の巻物: the ground the player can see turns into other lands, a few of them
# side by side, whatever the place is otherwise like: a wood and a lake of lava
# in a cellar, ice and crystal in a meadow. It reaches a little into the rock
# behind the walls, else a room would keep its outline.
#
# Whoever and whatever stands or lies somewhere keeps the ground under it, and
# so do stairs and doors with their frames. Places one could walk between before
# can be walked between afterwards, and nobody ends up walled in.

const StrikeEffect = preload("res://world/strike_effect.gd")
const C = MapDefinitions.CellType

const REACH = 8 # as far as the player can see
const DEPTH = 2 # into the rock behind the walls in view
const MARGIN = 3 # the edge of the area stays: the next one begins there
const TRIES = 4 # the one that differs the most is taken
const GRAIN = 0.19 # the smaller, the wider the halls and the thicker the walls
const FEWEST = 2 # lands at once
const MOST = 5
const SPACE = 22 # tiles a land needs at least
const POCKET = 3 # a hollow this big is opened up, a smaller one filled in
const COST = {"open": 1, "dug": 3, "filled": 6, "corner": 4}

const SOLID = [C.WALL, C.WOOD_WALL, C.TREE, C.TREE_FRUIT, C.ROCK, C.FURNITURE]
const DEEP = [C.WATER, C.LAVA, C.PIT]
const GROUND = [C.FLOOR, C.GRASS, C.ASH, C.VOLCANIC_ASH, C.CRYSTAL_FLOOR, C.PLANK_FLOOR, C.ICE]
const DOORS = [C.DOOR_CLOSED, C.DOOR_OPEN, C.DOOR_LOCKED]
const STRAIGHT = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const AROUND = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]

# What it may all turn into. `rock` and `deep`: the share of the land that is
# solid and that nobody can stand on; `lies`: what is laid over the ground, and
# on how much of it. Things in a mixture are as frequent as they are listed.
const LANDS = [
	{"name": "石窟", "solid": [C.WALL], "ground": [C.FLOOR], "deep": [C.PIT], "rock": 0.42, "deeps": 0.04, "lies": {"cracked": 0.08}},
	{"name": "森", "solid": [C.TREE, C.TREE, C.TREE, C.TREE, C.TREE, C.TREE, C.TREE_FRUIT], "ground": [C.GRASS], "deep": [C.WATER], "rock": 0.34, "deeps": 0.04, "lies": {}},
	{"name": "草原", "solid": [C.TREE, C.ROCK], "ground": [C.GRASS], "deep": [], "rock": 0.10, "deeps": 0.0, "lies": {}},
	{"name": "湖", "solid": [C.ROCK, C.TREE], "ground": [C.FLOOR, C.GRASS], "deep": [C.WATER], "rock": 0.10, "deeps": 0.32, "lies": {"shallow": 0.45}},
	{"name": "火山", "solid": [C.ROCK, C.WALL], "ground": [C.VOLCANIC_ASH], "deep": [C.LAVA], "rock": 0.28, "deeps": 0.22, "lies": {}},
	{"name": "氷原", "solid": [C.ROCK], "ground": [C.FLOOR, C.ICE], "deep": [C.WATER], "rock": 0.18, "deeps": 0.06, "lies": {}},
	{"name": "結晶", "solid": [C.WALL, C.ROCK], "ground": [C.CRYSTAL_FLOOR], "deep": [], "rock": 0.30, "deeps": 0.0, "lies": {}},
	{"name": "奈落", "solid": [C.WALL], "ground": [C.FLOOR], "deep": [C.PIT], "rock": 0.16, "deeps": 0.26, "lies": {"cracked": 0.20}},
	{"name": "廃屋", "solid": [C.WOOD_WALL], "ground": [C.PLANK_FLOOR], "deep": [], "rock": 0.36, "deeps": 0.0, "lies": {}},
	{"name": "油田", "solid": [C.WALL, C.ROCK], "ground": [C.FLOOR], "deep": [], "rock": 0.30, "deeps": 0.0, "lies": {"oil": 0.35}},
	{"name": "旧街道", "solid": [C.WALL, C.ROCK], "ground": [C.ASH, C.GRASS], "deep": [], "rock": 0.22, "deeps": 0.0, "lies": {}},
]

var main
var here: Vector2i
var free := {} # the tiles that are remade -> what they are now
var someone := {} # tiles with a creature on them
var by_side: Land # for foes and for the ways the game finds, which do not squeeze past corners
var by_corner: Land # for the player, who does
var rim := {} # tiles that stay, can be walked on and border on those
var made := {} # tile -> what it is to be
var lies := {} # tile -> what is laid over the ground there (TerrainFeatures)
var land_of := {} # tile -> which of the LANDS it falls to
var may_fall := false # is there a floor below for holes to lead to?

# The land that stays, as it falls into pieces once the tiles that are remade
# are taken out, for one manner of walking.
class Land:
	var ways: Array
	var piece_of := {} # tile of the rim -> piece
	var pieces := {} # piece -> its tiles of the rim
	var parts: Array = [] # the pieces that hang together as things are now

# Why it does nothing here; "" where it works.
static func refusal(main_node) -> String:
	if main_node._current_branch == main_node.campaign.FINAL_BRANCH: return "名なし星に引き寄せられて、ここの地形は組み替わらない。"
	var village = main_node.current_floor == main_node.campaign.VILLAGE_FLOOR and not main_node.in_tower()
	if main_node.current_floor == 0: village = main_node._world_map_data[main_node._world_player_pos.x][main_node._world_player_pos.y] == MapDefinitions.WorldCell.VILLAGE
	return "人の暮らす村の地形は組み替わらない。" if village else ""

# Does it. Returns the tiles that are something else now.
static func remake(main_node) -> Array[Vector2i]:
	var work = new()
	work.main = main_node
	return work._run()

func _run() -> Array[Vector2i]:
	var changed: Array[Vector2i] = []
	here = _cell(main.player)
	_find_free()
	if free.is_empty(): return changed
	by_side = _find_land(STRAIGHT)
	by_corner = _find_land(AROUND)
	rim = by_side.piece_of
	may_fall = FallenItems.floor_below(main) != ""
	var best = {}
	var laid = {}
	var most = -1
	for i in TRIES:
		_lay_out()
		if not _join(): continue # better none than one that cuts somebody off
		var other = free.keys().filter(func(cell): return made[cell] != free[cell]).size()
		if other > most:
			most = other
			best = made
			laid = lies
	if best.is_empty(): return changed
	for cell in free: if best[cell] != free[cell]: changed.append(cell)
	_put(best, laid, changed)
	return changed

func _cell(who) -> Vector2i: return main.tile_map.local_to_map(who.position)
func _inside(cell: Vector2i) -> bool: return cell.x >= MARGIN and cell.y >= MARGIN and cell.x < main.MAP_WIDTH - MARGIN and cell.y < main.MAP_HEIGHT - MARGIN
func _kind(cell: Vector2i) -> int: return C.WATER if main._frozen_tiles.has(cell) else main._map_data[cell.x][cell.y]

# ---------------------------------------------------------------- what is there

func _find_free():
	var stays = {}
	for group in ["entities", "enemies", "npcs", "allies", "shadow_clones", "player"]:
		for who in main.get_tree().get_nodes_in_group(group):
			if is_instance_valid(who) and not who.is_queued_for_deletion() and who is Node2D and not who.is_in_group("items"): someone[_cell(who)] = true
	stays.merge(someone)
	for group in ["items", "torches"]:
		for thing in main.get_tree().get_nodes_in_group(group):
			if not is_instance_valid(thing) or thing.is_queued_for_deletion(): continue
			stays[_cell(thing)] = true
			if group == "items": stays[FallenItems.grid_of(thing)] = true # they may lie a little askew
	for corpse in main.corpse_manager.corpses if main.corpse_manager else []: if is_instance_valid(corpse): stays[corpse.death_grid] = true
	for object in main.world_objects.objects if main.world_objects else []: if is_instance_valid(object): stays[object.get_grid()] = true
	var reached = {}
	for x in range(here.x - REACH, here.x + REACH + 1):
		for y in range(here.y - REACH, here.y + REACH + 1):
			var cell = Vector2i(x, y)
			if _inside(cell) and main._visible_tiles[x][y] and Vector2(cell).distance_to(here) <= REACH: reached[cell] = true
	var edge = reached.keys()
	for i in DEPTH:
		var next = []
		for cell in edge:
			for way in AROUND:
				var beyond = cell + way
				if reached.has(beyond) or not _inside(beyond) or main._map_data[beyond.x][beyond.y] != C.WALL: continue
				reached[beyond] = true
				next.append(beyond)
		edge = next
	for cell in reached:
		var kind = _kind(cell)
		if stays.has(cell) or not (kind in SOLID or kind in DEEP or kind in GROUND): continue
		if kind in SOLID and STRAIGHT.any(func(way): return main._map_data[cell.x + way.x][cell.y + way.y] in DOORS): continue
		free[cell] = kind

# Can it be walked on, as things are?
func _walked(cell: Vector2i) -> bool:
	var kind = _kind(cell)
	return not (kind in SOLID or kind in DEEP) or main._frozen_tiles.has(cell)

# Which pieces hung together through what is remade has to be known afterwards.
func _find_land(ways: Array) -> Land:
	var land = Land.new()
	land.ways = ways
	var alone = {}
	var whole = {}
	for x in main.MAP_WIDTH:
		for y in main.MAP_HEIGHT:
			var cell = Vector2i(x, y)
			if not _walked(cell): continue
			if not free.has(cell): _spread(cell, alone, ways, true)
			_spread(cell, whole, ways, false)
	for cell in free:
		for way in AROUND:
			var next = cell + way
			if land.piece_of.has(next) or free.has(next) or not alone.has(next): continue
			var piece = alone[next]
			land.piece_of[next] = piece
			if not land.pieces.has(piece): land.pieces[piece] = []
			land.pieces[piece].append(next)
	var together = {}
	for piece in land.pieces:
		var label = whole[land.pieces[piece][0]]
		if not together.has(label): together[label] = []
		together[label].append(piece)
	land.parts = together.values()
	return land

func _spread(from: Vector2i, labels: Dictionary, ways: Array, without_free: bool):
	if labels.has(from): return
	var label = labels.size()
	labels[from] = label
	var queue = [from]
	while not queue.is_empty():
		var cell = queue.pop_back()
		for way in ways:
			var next = cell + way
			if labels.has(next) or not main._is_grid_in_bounds(next) or (without_free and free.has(next)) or not _walked(next): continue
			labels[next] = label
			queue.append(next)

# ---------------------------------------------------------------- another shape

func _noise() -> Dictionary:
	var noise = FastNoiseLite.new()
	noise.seed = randi()
	noise.frequency = GRAIN
	var values = {}
	for cell in free: values[cell] = noise.get_noise_2d(cell.x, cell.y) + randf() * 0.08
	return values

func _sorted(cells: Array) -> Array:
	var values = _noise()
	var order = cells.duplicate()
	order.sort_custom(func(a, b): return values[a] < values[b])
	return order

# A few lands, each around a middle of its own, with a ragged border between them.
func _share_out() -> Dictionary:
	var cells = free.keys()
	var kinds = range(LANDS.size())
	kinds.shuffle()
	var number = clampi(cells.size() / SPACE, 1, randi_range(FEWEST, MOST))
	var middles = []
	for i in number:
		# As far from the others as one of a handful happens to be.
		var best = cells.pick_random()
		for j in 6:
			var other = cells.pick_random()
			if _nearest(other, middles) > _nearest(best, middles): best = other
		middles.append(best)
	var ragged = _noise()
	var fields = {}
	land_of = {}
	for cell in cells:
		var nearest = 0
		var least = INF
		for i in number:
			var gap = Vector2(cell).distance_to(Vector2(middles[i])) + ragged[cell] * 3.0 * (1 if i % 2 == 0 else -1)
			if gap < least:
				least = gap
				nearest = i
		land_of[cell] = LANDS[kinds[nearest]]
		if not fields.has(nearest): fields[nearest] = []
		fields[nearest].append(cell)
	return fields

func _nearest(cell: Vector2i, middles: Array) -> float:
	var least = INF
	for middle in middles: least = minf(least, Vector2(cell).distance_to(Vector2(middle)))
	return least

# Sorting by a noise puts like next to like: rock with rock, water with water.
func _lay_out():
	made = {}
	lies = {}
	var fields = _share_out()
	for field in fields.values():
		var land: Dictionary = land_of[field[0]]
		var order = _sorted(field)
		var rocks = roundi(order.size() * land.rock)
		for cell in order.slice(order.size() - rocks): made[cell] = land.solid.pick_random()
		var hollow = _sorted(order.slice(0, order.size() - rocks))
		var deeps = roundi(order.size() * land.deeps)
		for cell in hollow:
			if deeps <= 0: break
			var deep = land.deep.pick_random()
			if deep == C.PIT and not may_fall: break
			# Nothing to drown or fall in opens right beside anybody.
			if AROUND.any(func(way): return someone.has(cell + way)): continue
			made[cell] = deep
			deeps -= 1
		hollow = _sorted(hollow.filter(func(cell): return not made.has(cell)))
		for i in hollow.size(): made[hollow[i]] = land.ground[i * land.ground.size() / hollow.size()]
		for kind in land.lies:
			if kind == "cracked" and not may_fall: continue
			var covered = _sorted(hollow.filter(func(cell): return made[cell] in main.terrain_features.BASE[kind]))
			for cell in covered.slice(0, roundi(hollow.size() * land.lies[kind])): lies[cell] = kind

# ---------------------------------------------------------------- and a way through

# A way to rely on. Ice and cracked floor are none, though they can be walked on:
# one slides past the turning, the other is gone behind whoever crosses it.
func _is_open(cell: Vector2i) -> bool: return made[cell] in GROUND and made[cell] != C.ICE and lies.get(cell, "") != "cracked" if made.has(cell) else rim.has(cell)

# Makes a tile a sure way, of whatever the land there is made of.
func _open(cell: Vector2i):
	if not made.has(cell) or _is_open(cell): return
	made[cell] = land_of[cell].ground[0]
	lies.erase(cell)

# Everything to be got to from there. A piece of the land that stays is got to as a whole.
func _reached(from: Array, land: Land = by_side) -> Dictionary:
	var seen = {}
	var queue = []
	for cell in from:
		if not seen.has(cell):
			seen[cell] = true
			queue.append(cell)
	while not queue.is_empty():
		var cell = queue.pop_back()
		var next_ones = land.ways.map(func(way): return cell + way)
		if rim.has(cell): next_ones.append_array(land.pieces[land.piece_of[cell]])
		for next in next_ones:
			if seen.has(next) or not _is_open(next): continue
			seen[next] = true
			queue.append(next)
	return seen

# The cheapest way from what is reached to the goal, opened up.
func _dig(reached: Dictionary, goal: Vector2i, land: Land = by_side):
	var cost = {}
	var back = {}
	var waiting = {0: []}
	for cell in reached:
		cost[cell] = 0
		waiting[0].append(cell)
	var now = 0
	var last = 0
	while now <= last and not (cost.has(goal) and cost[goal] <= now):
		for cell in waiting.get(now, []):
			if cost[cell] < now: continue
			for way in land.ways:
				var next = cell + way
				if not free.has(next) and not rim.has(next): continue
				var total = now + (COST.open if _is_open(next) else COST.filled if made[next] in DEEP else COST.dug) + (COST.corner if way.x != 0 and way.y != 0 else 0)
				if cost.has(next) and cost[next] <= total: continue
				cost[next] = total
				back[next] = cell
				if not waiting.has(total): waiting[total] = []
				waiting[total].append(next)
				last = maxi(last, total)
		now += 1
	var step = goal
	while back.has(step):
		_open(step)
		step = back[step]
	_open(goal)

# Where the player is, or a tile next to them if they are swimming.
func _home() -> Vector2i:
	if rim.has(here): return here
	for tiles in [rim, free]:
		for way in AROUND: if tiles.has(here + way): return here + way
	return rim.keys()[0] if not rim.is_empty() else free.keys()[0]

# False if some of it could not be joined again.
func _join_parts(land: Land) -> bool:
	var whole = true
	for part in land.parts:
		var start = land.pieces[part[0]][0]
		var reached = _reached([start], land)
		# One may be got at only from another, round about outside of what is
		# remade: those that cannot be reached yet wait for the next turn.
		var missing = part.filter(func(piece): return not reached.has(land.pieces[piece][0]))
		while not missing.is_empty():
			var before = missing.size()
			for piece in missing:
				if reached.has(land.pieces[piece][0]): continue
				_dig(reached, land.pieces[piece][0], land)
				reached = _reached([start], land)
			missing = missing.filter(func(piece): return not reached.has(land.pieces[piece][0]))
			if missing.size() == before:
				whole = false
				break
	return whole

func _join() -> bool:
	var whole = _join_parts(by_side)
	# Nobody in view is left where there is no way to anybody else, not those
	# swimming or in the air either, whose own tile is none to walk on.
	var home = _home()
	_open(home)
	var reached = _reached([home])
	if not rim.is_empty() and not rim.keys().any(func(cell): return reached.has(cell)):
		var shore = rim.keys()
		shore.sort_custom(func(a, b): return a.distance_squared_to(here) < b.distance_squared_to(here))
		_dig(reached, shore[0])
		reached = _reached([home])
	for cell in someone:
		if not main._visible_tiles[cell.x][cell.y]: continue
		var doors = [cell] if rim.has(cell) else AROUND.map(func(way): return cell + way).filter(func(next): return free.has(next) or rim.has(next))
		if doors.is_empty() or doors.any(func(next): return reached.has(next)): continue
		_dig(reached, doors[0])
		reached = _reached([home])
	_open_corners()
	var known = _reached(rim.keys() + [home])
	for cell in made.keys():
		if known.has(cell) or not _is_open(cell): continue
		var pocket = _reached([cell])
		if pocket.size() >= POCKET and not reached.is_empty():
			_dig(reached, cell)
			known.merge(pocket)
			reached.merge(pocket)
		else:
			for tile in pocket:
				made[tile] = land_of[tile].solid[0]
				lies.erase(tile)
	whole = _join_parts(by_corner) and whole
	_open_corners()
	return whole

# Two tiles that touch by a corner only are no way for most: one more is opened.
func _open_corners():
	for cell in made.keys() + rim.keys():
		for way in [Vector2i(1, 1), Vector2i(1, -1)]:
			var beyond = cell + way
			var sides = [cell + Vector2i(way.x, 0), cell + Vector2i(0, way.y)]
			if _is_open(cell) and _is_open(beyond) and not sides.any(_is_open):
				var side = sides.filter(func(tile): return made.has(tile))
				if side.size() > 1 and made[side[0]] in DEEP: side.reverse()
				if not side.is_empty(): _open(side[0])

# ---------------------------------------------------------------- making it so

func _put(layout: Dictionary, laid: Dictionary, changed: Array[Vector2i]):
	for cell in free:
		main.terrain_features.remove(cell)
		if main.campaign: main.campaign.lamps.bridges.erase(cell) # what bore the light is gone
		for tiles in [main._burning_grass, main._frozen_tiles, main._liquid_state, main._traps]: tiles.erase(cell)
		if main._hazards.erase(cell): main._remove_hazard_visual(cell)
		if layout[cell] in SOLID: for cloud in [main._steam_tiles, main._poison_gas_tiles]: cloud.erase(cell)
		main._map_data[cell.x][cell.y] = layout[cell]
	for cell in laid: main.terrain_features.add(cell, laid[cell])
	for group in ["blood_decals", "persistent_blood_decals"]:
		for stain in main.get_tree().get_nodes_in_group(group):
			if layout.get(_cell(stain), C.FLOOR) in SOLID: stain.queue_free()
	main._setup_pathfinding()
	main.terrain_features.queue_refresh()
	if main.shadow_manager: main.shadow_manager.rebuild(main._map_data)
	main._calculate_fov()
	main._draw_map()
	StrikeEffect.strike(main, changed, "stone")
