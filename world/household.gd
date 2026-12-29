extends RefCounted

# The comings and goings of whoever lives in a house. They open its doors and
# shut them again, see to their rooms, and by day go out for a few hours; those
# who keep a shop stay at home, and the innkeeper makes a round of the guests'
# rooms. So a house, or a bed, may be left alone for a while, and somebody comes
# back to it.
#
# What someone is about is a dictionary in their "errand": "to", the "way" there,
# and for an outing "until" when and the "home" cell they left. It is not saved:
# read back, whoever is out simply goes home.

const C = MapDefinitions.CellType
const LEAVES = 0.01         # chance each turn at home by day
const SEES_TO_ROOMS = 0.012
const MAKES_ROUND = 0.05    # the innkeeper
const OUT_FOR = [60, 130]   # turns
const STROLL = 5            # tiles around the house
const GIVES_UP = 6          # steps that did not work out
const BY_DAY = ["morning", "noon", "evening"]

static func has_house(npc) -> bool:
	return "home_rect" in npc and npc.is_npc and npc.home_rect.has_area() and not npc.is_in_group("allies")

# Out, and with nowhere in particular to go.
static func strolls(npc) -> bool: return bool(npc.get_meta("errand", {}).get("there", false))

# The doors of one's own house.
static func may_open(npc, door: Vector2i) -> bool: return has_house(npc) and npc.home_rect.has_point(door)

static func is_day(main) -> bool:
	var sky = main.campaign.open_sky
	return not sky.is_outside() or sky.phase() in BY_DAY

# A resident with nothing better to do. True when that was their turn.
static func act(main, npc) -> bool:
	if main.campaign == null or not has_house(npc): return false
	var at: Vector2i = main.tile_map.local_to_map(npc.position)
	_shut_behind(main, npc, at)
	var errand: Dictionary = npc.get_meta("errand", {})
	if errand.is_empty(): errand = _something_to_do(main, npc, at)
	elif errand.has("until") and (main.campaign.elapsed_turns >= int(errand.until) or not is_day(main)): errand = {"to": errand.home}
	if errand.is_empty(): return false
	npc.set_meta("errand", errand)
	if errand.get("there", false): return false
	if _has_come(main, npc, at, errand.to):
		if errand.has("until"): errand["there"] = true
		else: npc.remove_meta("errand")
		return true
	var way: Array = errand.get("way", [])
	if way.is_empty() or MapDefinitions.steps(at, way[0]) != 1: way = way_to(main, npc, at, errand.to)
	errand["way"] = way
	var epoch = main._floor_epoch
	if not way.is_empty() and await main._try_move_character(npc, Vector2(way[0] - at)):
		if epoch == main._floor_epoch: way.pop_front()
		return true
	if epoch != main._floor_epoch or not is_instance_valid(npc): return true
	errand["way"] = []
	errand["failed"] = int(errand.get("failed", 0)) + 1
	if errand.failed >= GIVES_UP: npc.remove_meta("errand")
	return true

static func _has_come(main, npc, at: Vector2i, to: Vector2i) -> bool:
	return at == to or MapDefinitions.steps(at, to) == 1 and TerrainTactics.creature_at(main, to, npc) != null

static func _something_to_do(main, npc, at: Vector2i) -> Dictionary:
	if not npc.home_rect.has_point(at):
		var home = _room(main, npc)
		return {"to": home} if home.x >= 0 else {}
	var role = ResidentLore.role_of(npc)
	if role in VillageTrade.SHOPKEEPERS: return {}
	if role != "innkeeper" and is_day(main) and randf() < LEAVES:
		var there = _outside(main, npc)
		if there.x >= 0: return {"to": there, "home": at, "until": main.campaign.elapsed_turns + randi_range(OUT_FOR[0], OUT_FOR[1])}
	if randf() < (MAKES_ROUND if role == "innkeeper" else SEES_TO_ROOMS):
		var room = _room(main, npc)
		if room.x >= 0 and room != at: return {"to": room}
	return {}

# Mostly where the beds are.
static func _room(main, npc) -> Vector2i:
	var beds = []
	for thing in main.world_objects.objects: if WorldObjectDefs.DEFS[thing.get_kind()].has("sleep") and npc.home_rect.has_point(thing.get_grid()): beds.append(thing.get_grid())
	var floors = _cells(npc.home_rect).filter(func(cell): return main._is_grid_in_bounds(cell) and main._map_data[cell.x][cell.y] == C.PLANK_FLOOR)
	if not beds.is_empty() and (floors.is_empty() or randf() < 0.6): return beds.pick_random()
	return floors.pick_random() if not floors.is_empty() else Vector2i(-1, -1)

static func _outside(main, npc) -> Vector2i:
	for attempt in 12:
		var area: Rect2i = npc.home_rect.grow(STROLL)
		var cell = area.position + Vector2i(randi_range(0, area.size.x - 1), randi_range(0, area.size.y - 1))
		if not main._is_grid_in_bounds(cell) or not main._is_walkable(cell) or main._astar_grid.is_point_solid(cell): continue
		if main.get_tree().get_nodes_in_group("npcs").any(func(other): return is_instance_valid(other) and other.home_rect.has_point(cell)): continue
		return cell
	return Vector2i(-1, -1)

static func _cells(rect: Rect2i) -> Array:
	var cells = []
	for x in range(rect.position.x, rect.end.x): for y in range(rect.position.y, rect.end.y): cells.append(Vector2i(x, y))
	return cells

# Step by step, through the doors of their own house as well.
static func way_to(main, npc, from: Vector2i, to: Vector2i) -> Array:
	var grid = main._astar_grid_swim if npc.can_swim else main._astar_grid
	var doors = _cells(npc.home_rect).filter(func(cell): return main._is_grid_in_bounds(cell) and main._map_data[cell.x][cell.y] == C.DOOR_CLOSED) if has_house(npc) else []
	for door in doors: grid.set_point_solid(door, false)
	var way: Array = grid.get_id_path(from, to)
	for door in doors: grid.set_point_solid(door, true)
	return way.slice(1)

# The door they opened, once they are through and nobody stands in it.
static func _shut_behind(main, npc, at: Vector2i):
	if not npc.has_meta("opened"): return
	var door: Vector2i = npc.get_meta("opened")
	if door == at: return
	npc.remove_meta("opened")
	if main._map_data[door.x][door.y] != C.DOOR_OPEN or main._burning_grass.has(door) or TerrainTactics.creature_at(main, door) != null: return
	main._map_data[door.x][door.y] = C.DOOR_CLOSED
	main._update_shadow_cell(door)
	main._update_astar_tile(door, true)
	if not main._visible_tiles[door.x][door.y]: return
	main._calculate_fov()
	main._draw_map()
