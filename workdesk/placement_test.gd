extends SceneTree

# Where a new floor's enemies and things are put: on every dungeon's own
# ground, swimmers in the water, and things mostly where one can walk.

const Placement = preload("res://world/placement.gd")
const Mimic = preload("res://actors/enemy/mimic.gd")
const C = MapDefinitions.CellType
const ROOM = Rect2i(24, 24, 8, 8)

var fails := 0
var main

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func clear():
	for group in ["enemies", "npcs", "allies", "items"]:
		for n in get_nodes_in_group(group): n.free()

# One room of a single kind of floor, joined by a corridor to where the player stands.
func room_of(kind: int, corridor: int = C.FLOOR):
	clear()
	for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT: main._map_data[x][y] = C.WALL
	for x in range(ROOM.position.x, ROOM.end.x): for y in range(ROOM.position.y, ROOM.end.y): main._map_data[x][y] = kind
	for x in range(14, 24): main._map_data[x][28] = corridor
	main._map_data[14][28] = C.FLOOR
	main.player.position = Vector2(14, 28) * 32
	main._rooms.assign([Rect2i(13, 27, 3, 3), ROOM])

func def(id: String) -> Dictionary: return EnemyDatabase.get_enemy_def(id)

func cells(id: String) -> Array:
	var walkable = Placement.on_foot(main)
	return range(40).map(func(_i): return Placement.enemy_cell(main, ROOM, def(id), walkable))

func things() -> Array:
	var walkable = Placement.on_foot(main)
	return range(60).map(func(_i): return Placement.item_cell(main, ROOM, walkable))

func in_room(cell) -> bool: return ROOM.has_point(cell)

func run():
	seed(4)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	main.set_process(false)
	main._is_on_world_map = false
	main.current_floor = 2
	main._current_branch = 4

	for kind in ["FLOOR", "GRASS", "ASH", "VOLCANIC_ASH", "CRYSTAL_FLOOR", "PLANK_FLOOR"]:
		room_of(C[kind])
		check("%s holds enemies and things" % kind, cells("goblin").all(in_room) and things().all(in_room))
	room_of(C.LAVA)
	check("nobody is put into lava", cells("goblin").all(func(c): return c == Placement.NOWHERE) and cells("bat").all(func(c): return c == Placement.NOWHERE))

	room_of(C.WATER)
	check("swimmers and flyers take to the water", cells("merman").all(in_room) and cells("bat").all(in_room))
	check("the others do not", cells("goblin").all(func(c): return c == Placement.NOWHERE))
	var lying = things()
	check("things for a flooded room lie on the nearest ground in reach", lying.all(func(c): return c == Vector2i(23, 28)), str(lying.slice(0, 4)))
	main._map_data[28][28] = C.FLOOR
	check("a patch cut off by water is no place for those who cannot swim", cells("goblin").all(func(c): return c == Placement.NOWHERE))
	lying = things()
	var across = lying.count(Vector2i(28, 28))
	check("things are left on it about half the time", across in range(15, 46) and across + lying.count(Vector2i(23, 28)) == 60, str(across))
	for x in range(24, 28): main._map_data[x][28] = C.FLOOR
	check("once a way leads there it is a place like any other", cells("goblin").all(in_room) and things().all(in_room))
	main._map_data[23][28] = C.DOOR_LOCKED
	check("a locked door does not count as cut off", things().all(in_room))
	room_of(C.FLOOR, C.WATER)
	main.current_floor = 0
	check("on the surface any ground will do", Placement.on_foot(main).is_empty() and things().all(in_room))
	main.current_floor = 2

	# A room that suits few of the kinds that live here still gets its enemies.
	main._current_branch = 2
	room_of(C.WATER)
	main.enemy_manager.current_floor = 5
	main.enemy_manager.current_branch = 2
	main.enemy_manager._walkable = Placement.on_foot(main)
	for i in 30: main.enemy_manager._spawn_enemy_in_room(ROOM)
	var found = get_nodes_in_group("enemies")
	var spots = {}
	for e in found: spots[main.tile_map.local_to_map(e.position)] = true
	check("a flooded room draws again until someone fits", found.size() >= 28, str(found.size()))
	check("never two on one tile", spots.size() == found.size())
	check("all of them can live there", found.all(func(e): return e.can_swim or e.is_flying))
	clear()

	# Whole floors as the game makes them.
	var total = {}
	for branch in [0, 2, 3, 4, 5]:
		var t = {"enemies": 0, "wet": 0, "wrong": 0, "things": 0, "badly": 0, "beyond": 0, "same": 0}
		for sample in 2:
			for f in range(1, 5):
				main._floor_caches.clear()
				main._change_floor(f, branch)
				for i in 2: await process_frame
				var walkable = Placement.on_foot(main)
				for e in get_nodes_in_group("enemies"):
					if e.is_queued_for_deletion() or e.enemy_id.begins_with("seal_warden"): continue
					var at = main.tile_map.local_to_map(e.position)
					var kind = main._map_data[at.x][at.y]
					t.enemies += 1
					if kind == C.WATER: t.wet += 1
					if not (kind in Placement.GROUND or kind == C.WATER and (e.can_swim or e.is_flying)): t.wrong += 1
				var used = {}
				for w in get_nodes_in_group("items"):
					if w.is_queued_for_deletion(): continue
					var at = FallenItems.grid_of(w)
					t.things += 1
					if not main._map_data[at.x][at.y] in Placement.GROUND: t.badly += 1
					if not walkable.has(at): t.beyond += 1
					if used.has(at): t.same += 1
					used[at] = true
		total[branch] = t
	for branch in total:
		var t = total[branch]
		check("dungeon %d is peopled" % branch, t.enemies >= 90 and t.wrong == 0, str(t))
		# Every room has an even chance: 54 on average over eight floors, 33 once in a while.
		check("dungeon %d has its things, each on its own tile" % branch, t.things >= 25 and t.badly == 0 and t.same == 0, str(t))
		check("dungeon %d: %s" % [branch, "most things can be walked to"], t.beyond * (2 if branch == 2 else 8) < t.things, str(t))
	check("in the water dungeon a good part live in the water", total[2].wet * 6 > total[2].enemies, str(total[2]))

	# The false item turns up on these grounds too.
	main._current_branch = 4
	main.current_floor = 3
	room_of(C.VOLCANIC_ASH)
	main._rooms.append(ROOM)
	var seen = 0
	for i in 60:
		Mimic.place(main)
		for e in get_nodes_in_group("enemies"):
			if in_room(main.tile_map.local_to_map(e.position)): seen += 1
			e.free()
	check("a false item lies on ash as well", seen >= 6, str(seen))

	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
