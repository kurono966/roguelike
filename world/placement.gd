extends RefCounted

# Where the inhabitants and things of a newly made floor may be put. What
# counts as ground is listed once (FallenItems.GROUND), so that no dungeon's
# own floor, ash or crystal, is left out.

const C = MapDefinitions.CellType
const GROUND = FallenItems.GROUND
const BARRIERS = [C.WALL, C.WOOD_WALL, C.WATER, C.LAVA, C.PIT, C.TREE, C.TREE_FRUIT, C.ROCK, C.FURNITURE]
const NOWHERE = Vector2i.ZERO # always wall
const LEFT_ACROSS_WATER = 0.5 # share of a cut-off room's things that stay in it

# Everything that can be walked to from where the player arrives, behind
# locked doors too: cell -> true. Empty on the surface, where the player is
# placed later and nothing is cut off; then all ground will do.
static func on_foot(main) -> Dictionary:
	if main.current_floor <= 0 or not is_instance_valid(main.player): return {}
	var start: Vector2i = main.tile_map.local_to_map(main.player.position)
	var seen = {start: true}
	var queue = [start]
	while not queue.is_empty():
		var cell = queue.pop_back()
		for step in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next = cell + step
			if seen.has(next) or not main._is_grid_in_bounds(next) or main._map_data[next.x][next.y] in BARRIERS: continue
			seen[next] = true
			queue.append(next)
	return seen

# A tile in the room for this kind of enemy. Those that swim or fly also take
# to the water; the others need ground from which they can get at someone.
static func enemy_cell(main, room: Rect2i, definition: Dictionary, walkable: Dictionary) -> Vector2i:
	var afloat = definition.get("swim", false) or definition.get("fly", false)
	var taken = _taken(main)
	var cells = []
	for cell in _cells(main, room.grow(-1)):
		var kind = main._map_data[cell.x][cell.y]
		if kind in GROUND:
			if not afloat and not walkable.is_empty() and not walkable.has(cell): continue
		elif not (afloat and kind == C.WATER): continue
		if not taken.has(cell): cells.append(cell)
	return NOWHERE if cells.is_empty() else cells.pick_random()

# A tile for something belonging to the room: where it can be walked to, if
# there is such a place. In a room cut off by water it either stays there for
# those who dare to swim, or lies on the nearest ground within reach.
static func item_cell(main, room: Rect2i, walkable: Dictionary) -> Vector2i:
	var taken = _taken(main)
	var inside = _cells(main, room).filter(func(cell): return main._map_data[cell.x][cell.y] in GROUND and not taken.has(cell))
	var within_reach = inside if walkable.is_empty() else inside.filter(func(cell): return walkable.has(cell))
	if not within_reach.is_empty(): return within_reach.pick_random()
	if not inside.is_empty() and randf() < LEFT_ACROSS_WATER: return inside.pick_random()
	var nearest = NOWHERE
	var distance = INF
	for cell in walkable:
		if not main._map_data[cell.x][cell.y] in GROUND or taken.has(cell): continue
		var d = Vector2(cell).distance_squared_to(Vector2(room.get_center()))
		if d < distance:
			distance = d
			nearest = cell
	return nearest

static func _cells(main, area: Rect2i) -> Array:
	var cells = []
	for x in range(area.position.x, area.end.x):
		for y in range(area.position.y, area.end.y):
			if main._is_grid_in_bounds(Vector2i(x, y)): cells.append(Vector2i(x, y))
	return cells

# Where someone who falls through a hole comes down: right under it, or else on
# the nearest tile that will do. Never into harm or onto somebody, nor where
# there is no way on from: only what can be walked to from where the player
# stands now, the stairs (swum to, by those who swim).
static func under(main, hole: Vector2i) -> Vector2i:
	var start: Vector2i = main.tile_map.local_to_map(main.player.position)
	var swims: bool = main.player.can_swim
	var standing = {}
	for who in main.get_tree().get_nodes_in_group("entities"):
		if is_instance_valid(who) and not who.is_queued_for_deletion() and who != main.player and not who.is_in_group("items"): standing[FallenItems.grid_of(who)] = true
	var seen = {start: true}
	var queue = [start]
	var best = start
	var least = INF
	while not queue.is_empty():
		var cell = queue.pop_back()
		var distance = Vector2(cell).distance_squared_to(Vector2(hole))
		if distance < least and main._map_data[cell.x][cell.y] != C.DOOR_CLOSED and not standing.has(cell) and not _harmful(main, cell):
			least = distance
			best = cell
		for step in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next = cell + step
			if seen.has(next) or not main._is_grid_in_bounds(next): continue
			var kind = main._map_data[next.x][next.y]
			if kind == C.DOOR_LOCKED or (kind in BARRIERS and not (swims and kind == C.WATER)): continue
			seen[next] = true
			queue.append(next)
	return best

static func _harmful(main, cell: Vector2i) -> bool:
	return main._traps.has(cell) or main._hazards.has(cell) or main._burning_grass.has(cell) or main._poison_gas_tiles.has(cell) \
		or main.terrain_features.is_cracked(cell) or main.terrain_features.is_crumbling(cell)

static func _taken(main) -> Dictionary:
	var taken = {}
	for entity in main.get_tree().get_nodes_in_group("entities"):
		if is_instance_valid(entity) and not entity.is_queued_for_deletion(): taken[FallenItems.grid_of(entity)] = true
	return taken
