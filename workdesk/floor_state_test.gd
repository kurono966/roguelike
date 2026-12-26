extends SceneTree

# Traps, gas, puddles, fire, ice, steam and broken locks belong to the floor they
# are on: they stay there, wait for the player to return and survive a save.

const SAVE = "user://floor_state_test.cfg"
const LEFT = ["_traps", "_poison_gas_tiles", "_hazards", "_jammed_doors", "_burning_grass", "_frozen_tiles", "_steam_tiles"]
const MARK = Vector2i(1, 1)
var failures := 0
var main
var C = MapDefinitions.CellType

func _initialize(): call_deferred("run_test")

func check(label: String, ok: bool, detail := ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func go(level: int, up := false):
	main._change_floor(level, 0, up)
	await process_frame

# Leaves one of everything in a corner, where the game itself puts nothing.
func litter():
	main._traps[MARK] = {"type": "poison_gas", "is_revealed": false}
	main._poison_gas_tiles[MARK] = {"turns_remaining": 9, "density": 2}
	main._jammed_doors[MARK] = true
	for key in ["_burning_grass", "_frozen_tiles", "_steam_tiles"]: main.get(key)[MARK] = {"turns_remaining": 9}
	main.create_hazard("acid_puddle", Vector2(MARK) * 32 + Vector2(16, 16))

func here() -> Array: return LEFT.filter(func(key): return main.get(key).has(MARK))
func puddles() -> int: return get_nodes_in_group("hazard_visuals").filter(func(n): return not n.is_queued_for_deletion()).size()
# Traps lie on the ground of a room of this very map.
func in_place(cell: Vector2i) -> bool:
	return main._map_data[cell.x][cell.y] in [C.FLOOR, C.GRASS] and main._rooms.any(func(r): return r.has_point(cell))

func meadow() -> Array:
	var map = []
	for x in main.MAP_WIDTH:
		map.append([])
		for y in main.MAP_HEIGHT: map[x].append(C.GRASS)
	return map

func run_test():
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	main.set_process(false)

	# Down eight floors and back up again.
	var totals = []
	var astray = 0
	var known = {}
	for level in range(1, 9):
		await go(level)
		totals.append(main._traps.size())
		if main._traps.size() > main._rooms.size() - 1: failures += 1
		astray += main._traps.keys().filter(func(cell): return not in_place(cell)).size()
		known[level] = main._traps.duplicate(true)
	check("no floor has more than a trap a room, all on its own ground", astray == 0 and failures == 0, "traps by floor %s" % str(totals))
	var same = true
	for level in range(7, 0, -1):
		await go(level, true)
		same = same and main._traps == known[level]
	check("a floor has the same traps on the way back", same)
	await go(0, true)
	check("none follow the player to the surface", main._traps.is_empty(), str(main._traps.size()))

	# One of everything.
	await go(1)
	litter()
	check("(all of it lies there)", here() == LEFT and puddles() == 1)
	main._floor_caches.erase(main._floor_key(2, 0))
	await go(2)
	check("a new floor starts clean", here().is_empty() and puddles() == 0, str(here()))
	await go(1, true)
	check("it waits on the floor it was left on", here() == LEFT and puddles() == 1, str(here()))
	await go(2)
	check("a known floor stays clean", here().is_empty() and puddles() == 0, str(here()))

	# A trap still works, and a found one is walked around.
	await go(1, true)
	for key in LEFT: main.get(key).clear()
	var cell = main._rooms[0].get_center()
	for x in range(cell.x - 1, cell.x + 2): main._map_data[x][cell.y] = C.FLOOR
	main.hazard_manager.spawn_trap(cell, "poison_gas")
	await go(2)
	await go(1, true)
	check("a hidden trap stays hidden", main._traps.has(cell) and not main._is_revealed_trap(cell) and not main._astar_grid.is_point_solid(cell))
	main.hazard_manager.trigger_trap(cell, main.player)
	check("and goes off", main._is_revealed_trap(cell) and main._poison_gas_tiles.has(cell))
	await go(2)
	check("its gas stays behind", main._poison_gas_tiles.is_empty())
	await go(1, true)
	check("a found trap stays found and paths avoid it", main._is_revealed_trap(cell) and main._astar_grid.is_point_solid(cell))

	# Saved and loaded, over a game that has moved on.
	for key in LEFT: main.get(key).erase(MARK)
	litter()
	var before = main._traps.duplicate(true)
	var saver = root.get_node("SaveManager")
	check("(saved)", saver.save_game(main.player, main, SAVE))
	main._traps[Vector2i(2, 2)] = {"type": "poison_gas", "is_revealed": true}
	main._traps.erase(cell)
	await main._load_game(SAVE)
	for i in 3: await process_frame
	check("a save keeps the traps, found or not", main._traps == before, "%d traps" % main._traps.size())
	check("and everything else", here() == LEFT and puddles() == 1, str(here()))
	check("paths avoid the found trap after loading", main._astar_grid.is_point_solid(cell))

	# Saves from before this carried puddles only.
	var old = ConfigFile.new()
	old.load(SAVE)
	old.erase_section_key("world", "floor_state")
	old.set_value("world", "hazards", [{"x": 3, "y": 3, "type": "acid_puddle", "duration": 5, "damage": 2}])
	old.save(SAVE)
	await main._load_game(SAVE)
	for i in 3: await process_frame
	check("an older save still loads", main._traps.is_empty() and main._hazards == {Vector2i(3, 3): {"type": "acid_puddle", "duration": 5, "damage": 2}} and puddles() == 1, str(main._hazards))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))

	# On the surface: out to the world map and back, then across to the next area.
	await go(0, true)
	for key in LEFT: main.get(key).clear()
	litter()
	main._zoom_out_to_world_map()
	await process_frame
	check("the world map is clean", here().is_empty() and puddles() == 0, str(here()))
	main._zoom_in_to_local_map()
	await process_frame
	check("the area is as it was left", here() == LEFT and puddles() == 1, str(here()))
	# On foot over the border, and back.
	for step in [Vector2i.ZERO, Vector2i.RIGHT]:
		var place = Vector2i(20, 20) + step
		main._world_map_data[place.x][place.y] = main.WorldCell.GRASS
	main._world_player_pos = Vector2i(20, 20)
	main._map_data = meadow()
	main._setup_pathfinding()
	main._overworld_preview_maps["local_overworld_21_20"] = {"map_data": meadow(), "rooms": [], "height_data": []}
	for node in get_nodes_in_group("entities"):
		if node != main.player: node.free()
	main.player.position = Vector2(main.MAP_WIDTH - 1, 20) * 32
	check("(over the border)", main._try_move_character(main.player, Vector2.RIGHT) and main._world_player_pos == Vector2i(21, 20))
	while main.player.is_moving: await process_frame
	check("the next area is clean", here().is_empty() and puddles() == 0, str(here()))
	check("(and back)", main._try_move_character(main.player, Vector2.LEFT) and main._world_player_pos == Vector2i(20, 20))
	while main.player.is_moving: await process_frame
	check("the area behind is as it was left", here() == LEFT and puddles() == 1, str(here()))

	print("RESULT %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(1 if failures else 0)
