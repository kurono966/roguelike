class_name FallenItems
extends RefCounted

# Things that go into a pit land on the floor below. They wait in
# main._fallen_items (floor key -> [{item, grid}]) until the player gets
# there, then turn up as close to the hole as solid ground allows. Bodies do
# the same; they wait in the corpse manager.

const C = MapDefinitions.CellType
const TILE = MapDefinitions.TILE_SIZE
const GROUND = [C.FLOOR, C.GRASS, C.ASH, C.VOLCANIC_ASH, C.CRYSTAL_FLOOR, C.PLANK_FLOOR]
const BLOCKED = [C.WALL, C.WOOD_WALL, C.DOOR_LOCKED, C.WATER, C.LAVA, C.PIT, C.TREE, C.TREE_FRUIT, C.ROCK, C.FURNITURE]

# The tile a thing lies on. In older saves dropped things lie a few pixels
# higher, where their bare position would already count as the tile above.
static func grid_of(node: Node2D) -> Vector2i:
	return Vector2i(((node.position + Vector2.ONE * TILE / 4.0) / TILE).floor())

static func is_pit(main, grid: Vector2i) -> bool:
	return main._is_grid_in_bounds(grid) and main._map_data[grid.x][grid.y] == C.PIT

# Where a pit here leads, or "" at the bottom: the same limits as for a
# falling player (main._change_floor).
static func floor_below(main) -> String:
	if main._is_on_world_map or main._current_branch == 90: return ""
	if main._current_branch == 10 and main.current_floor >= 3: return ""
	if main._current_branch == MapDefinitions.TOWER and main.current_floor <= 1: return ""
	var below = main.floor_beneath()
	return main._floor_key(below[0], below[1])

# Returns false when there is no floor below; the thing has to stay up here.
static func drop(main, item: BaseItem, grid: Vector2i, quiet := false) -> bool:
	var below = floor_below(main)
	if below == "" or item == null: return false
	if not main._fallen_items.has(below): main._fallen_items[below] = []
	main._fallen_items[below].append({"item": item, "grid": grid})
	if not quiet and main._visible_tiles[grid.x][grid.y]:
		_log(main, "%s は穴の底へ落ちていった。" % item.name, Color(0.8, 0.8, 0.7))
	return true

# On arrival at a floor, whether it is new or known.
static func deliver(main):
	var key = main._floor_key(main.current_floor, main._current_branch)
	var waiting: Array = main._fallen_items.get(key, [])
	main._fallen_items.erase(key)
	var bodies: Array = main.corpse_manager.take_fallen(key) if main.corpse_manager else []
	if waiting.is_empty() and bodies.is_empty(): return
	var ground = _reachable_ground(main)
	for entry in waiting: _place(main, entry.item, _take_nearest(main, ground, entry.grid))
	for entry in bodies: main.corpse_manager.lay_fallen(entry, _take_nearest(main, ground, Vector2i(int(entry.x), int(entry.y))))
	main._calculate_fov()
	var names = []
	if not waiting.is_empty(): names.append(waiting[0].item.name + (" など%d個" % waiting.size() if waiting.size() > 1 else ""))
	if not bodies.is_empty(): names.append(str(bodies[0].enemy_name) + (" など%d体の死体" % bodies.size() if bodies.size() > 1 else " の死体"))
	_log(main, "上から落ちた %s が、この階のどこかにある。" % "と、".join(names), UiPalette.INFO)

# The free tile closest to the hole; each is given out once.
static func _take_nearest(main, ground: Array, hole: Vector2i) -> Vector2i:
	var spot: Vector2i = main.tile_map.local_to_map(main.player.position)
	var nearest = INF
	for cell in ground:
		var distance = Vector2(cell).distance_squared_to(Vector2(hole))
		if distance < nearest:
			nearest = distance
			spot = cell
	ground.erase(spot)
	return spot

static func _place(main, item: BaseItem, grid: Vector2i):
	var node = main.WorldItemScene.instantiate()
	node.position = Vector2(grid) * TILE
	node.set_item(item)
	node.add_to_group("items")
	node.add_to_group("entities")
	node.visible = false
	main.add_child(node)

# Free, safe tiles the player can walk to from where they stand.
static func _reachable_ground(main) -> Array:
	var taken = {}
	for node in main.get_tree().get_nodes_in_group("items"):
		if is_instance_valid(node) and not node.is_queued_for_deletion(): taken[grid_of(node)] = true
	var start: Vector2i = main.tile_map.local_to_map(main.player.position)
	var seen = {start: true}
	var queue = [start]
	var result = []
	while not queue.is_empty():
		var cell = queue.pop_back()
		var safe = not main._traps.has(cell) and not (main.terrain_features and main.terrain_features.is_cracked(cell))
		if cell != start and safe and not taken.has(cell) and main._map_data[cell.x][cell.y] in GROUND: result.append(cell)
		for step in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next = cell + step
			if seen.has(next) or not main._is_grid_in_bounds(next) or main._map_data[next.x][next.y] in BLOCKED: continue
			seen[next] = true
			queue.append(next)
	return result

# ---------------------------------------------------------------- persistence

static func serialize(main, saver) -> Array:
	var out = []
	for key in main._fallen_items:
		for entry in main._fallen_items[key]:
			out.append({"floor": key, "x": entry.grid.x, "y": entry.grid.y, "item": saver._serialize_item(entry.item)})
	return out

static func restore(main, data):
	main._fallen_items.clear()
	if not data is Array: return
	for entry in data:
		var key = str(entry.get("floor", ""))
		if key == "": continue
		if not main._fallen_items.has(key): main._fallen_items[key] = []
		main._fallen_items[key].append({"item": main._deserialize_item(entry.get("item", {})), "grid": Vector2i(int(entry.get("x", 0)), int(entry.get("y", 0)))})

static func _log(main, text: String, color: Color):
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, color)
