extends SceneTree

# One dungeon, one entrance: the five sealed dungeons each open once on the
# world map, and stairs and pits only lead up and down inside the same one.
#   godot --headless --path . --script res://workdesk/dungeon_sites_test.gd

const SAVE = "user://dungeon_sites_test.cfg"
const W = MapDefinitions.WorldCell
var C = MapDefinitions.CellType
var failures := 0
var main

func _initialize(): call_deferred("run_test")

func check(label: String, ok: bool, detail := ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func under_player() -> int:
	var at = main.tile_map.local_to_map(main.player.position)
	return main._map_data[at.x][at.y]

func count(cells: Array) -> int:
	var n = 0
	for column in main._map_data:
		for cell in column: n += int(cell in cells)
	return n

func where() -> Array: return [main.current_floor, main._current_branch]

func first_village(world: Array) -> Vector2i:
	for x in 50:
		for y in 50:
			if world[x][y] == W.VILLAGE: return Vector2i(x, y)
	return Vector2i(-1, -1)

# Every cell that can be walked to from home, and in how many steps.
func walk(world: Array, home: Vector2i) -> Dictionary:
	var steps = {home: 0}
	var queue = [home]
	while not queue.is_empty():
		var cell = queue.pop_front()
		for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next = cell + d
			if steps.has(next) or next.x < 0 or next.y < 0 or next.x > 49 or next.y > 49 or world[next.x][next.y] in DungeonSites.BLOCKED: continue
			steps[next] = steps[cell] + 1
			queue.append(next)
	return steps

func dungeon_cells(world: Array) -> Array:
	var out = []
	for x in 50:
		for y in 50:
			if world[x][y] == W.DUNGEON: out.append(Vector2i(x, y))
	return out

func check_worlds():
	var generator = DungeonGenerator.new()
	var bad = []
	var few_villages = 0
	var close = 0
	var tower_steps = []
	for i in 24:
		seed(7000 + i)
		var world = generator.generate_world_map()
		var home = first_village(world)
		if home.x < 0: continue
		# every third one as an older save would have it: too few entrances
		if i % 3 == 0:
			for cell in dungeon_cells(world).slice(i % 5): world[cell.x][cell.y] = W.GRASS
		var sites = DungeonSites.settle(world, home)
		var cells = dungeon_cells(world)
		var steps = walk(world, home)
		if sites.size() != 6 or cells.size() != 6 or not cells.all(func(c): return sites.values().has(c)): bad.append("%d: %s" % [i, sites])
		if not sites.values().all(func(c): return steps.has(c)): bad.append("%d: out of reach" % i)
		elif sites.values().any(func(c): return steps[c] < steps[sites[0]]): bad.append("%d: stone is not nearest" % i)
		var villages = 0
		for column in world: villages += column.count(W.VILLAGE)
		few_villages += int(villages < 2)
		close += int(sites.values().any(func(a): return sites.values().any(func(b): return a != b and a.distance_to(b) < 4)))
		if i % 3 and sites.values().any(func(c): return DungeonSites._steps(home, c) > DungeonSites.FARTHEST or DungeonSites._steps(home, c) < 4): bad.append("%d: too far or too near" % i)
		tower_steps.append(DungeonSites._steps(home, sites[DungeonSites.TOWER]))
		# As in a save from before the tower: the five stay where they are.
		var tower = sites[DungeonSites.TOWER]
		world[tower.x][tower.y] = W.GRASS
		var again = DungeonSites.settle(world, home)
		if DungeonSites.LANDS.keys().any(func(b): return again[b] != sites[b]) or again[0] != sites[0]: bad.append("%d: settling twice moves them" % i)
	generator.free()
	check("24 worlds: five entrances and the tower, all within reach, stone nearest", bad.is_empty(), str(bad))
	check("the tower stands near home", tower_steps.filter(func(n): return n <= 16).size() >= 20, str(tower_steps))
	print("INFO worlds with a single village: %d, with entrances side by side: %d" % [few_villages, close])

func run_test():
	root.size = Vector2i(1152, 768)
	check_worlds()
	randomize()
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	var home = main._starting_village_pos
	var joining = [C.STAIRS_BLUE, C.STAIRS_GREEN, C.STAIRS_RED, C.STAIRS_PURPLE]
	check("the world starts with five sites and the tower", main._dungeon_sites.size() == 6 and main._dungeon_sites.keys().all(func(b): return main.campaign.DOMAINS.has(b) or b == DungeonSites.TOWER))

	# The beginner dungeon, from the village and back.
	check("the village leads to the beginner dungeon", main.take_stairs(C.STAIRS_GOLD) and where() == [1, 10])
	main.take_stairs(C.STAIRS)
	main.take_stairs(C.STAIRS)
	check("its bottom has the way out", where() == [3, 10] and count([C.STAIRS_GOLD]) == 1 and "地上へ" in main._get_stairs_tooltip(C.STAIRS_GOLD))
	main.take_stairs(C.STAIRS_GOLD)
	check("which leads home", where() == [0, 0] and main._world_player_pos == home)

	# Each sealed dungeon: in by its own entrance, down, and back up the same way.
	for branch in main.campaign.DOMAINS: # the tower has a test of its own
		var name = MapDefinitions.dungeon_name(branch)
		var site = main._dungeon_sites[branch]
		var preview = main._get_overworld_preview_map(site)
		main._change_floor(0, 0, false, false, site)
		var stairs = DungeonSites.STAIRS[branch]
		check("%s: entrance in its own colour" % name, count([stairs]) == 1 and count(joining + [C.STAIRS]) == 1 and preview.map_data == main._map_data, main.area_display_name()[0])
		check("%s: named above ground" % name, main.area_display_name()[0] == name + "の入口" and main._get_stairs_tooltip(stairs).begins_with(name) and main._world_cell_tooltip(site).begins_with(name))
		main.player.position = Vector2(25, 25) * 32
		check("%s: stairs lead into it" % name, under_player() == stairs and main.take_stairs(under_player()) and where() == [1, branch])
		var clean = count(joining) == 0
		main.take_stairs(C.STAIRS)
		clean = clean and count(joining) == 0
		main.take_stairs(C.STAIRS)
		clean = clean and count(joining) == 0
		check("%s: no way into another dungeon, only down" % name, clean and where() == [3, branch] and name in main._get_stairs_tooltip(C.STAIRS))
		var known = true
		for level in [2, 1]:
			known = known and main._floor_caches.has(main._floor_key(level, branch))
			main.take_stairs(C.STAIRS_UP)
			known = known and where() == [level, branch] and under_player() == C.STAIRS
		check("%s: the way up is the way you came" % name, known)
		main.take_stairs(C.STAIRS_UP)
		check("%s: and out at its entrance" % name, where() == [0, 0] and main._world_player_pos == site and under_player() == stairs)

	# However you get there it is the same dungeon.
	main._change_floor(0, 0, true, false, home)
	main.campaign.travel(4)
	check("the journal leads to the first floor you know", where() == [1, 4] and main._world_player_pos == main._dungeon_sites[4] and main._floor_caches.has(main._floor_key(1, 4)))
	main._floor_caches.erase("local_overworld_%d_%d" % [main._dungeon_sites[4].x, main._dungeon_sites[4].y])
	main.take_stairs(C.STAIRS_UP)
	check("climbing out where you never stood: on the stairs", main._world_player_pos == main._dungeon_sites[4] and under_player() == C.STAIRS_RED)

	# A hole in the open country.
	main._world_player_pos = main._dungeon_sites[5] + Vector2i(1, 0)
	check("a hole on the surface opens into the nearest dungeon", main.floor_beneath() == [1, 5] and FallenItems.floor_below(main) == main._floor_key(1, 5))
	main._fall_to_floor_below()
	check("falling there leaves you in that dungeon", where() == [1, 5] and main._world_player_pos == main._dungeon_sites[5])
	check("inside, a pit leads to the next floor", main.floor_beneath() == [2, 5])

	# Saving keeps the sites.
	var sites = main._dungeon_sites.duplicate()
	var saver = root.get_node("SaveManager")
	saver.save_game(main.player, main, SAVE)
	main._dungeon_sites = {}
	await main._load_game(SAVE)
	check("a save keeps them", main._dungeon_sites == sites and where() == [1, 5])

	# An older save: no sites, copies of the stone dungeon, joining stairs.
	main._change_floor(3, 2)
	var up = main.tile_map.local_to_map(main.player.position)
	main._map_data[up.x + 1][up.y] = C.STAIRS_RED
	main._world_player_pos = Vector2i(20, 20)
	var old_tower = main._dungeon_sites[DungeonSites.TOWER]
	main._world_map_data[old_tower.x][old_tower.y] = W.GRASS
	saver.save_game(main.player, main, SAVE)
	var file = ConfigFile.new()
	file.load(SAVE)
	file.erase_section_key("world", "dungeon_sites")
	var old_campaign = file.get_value("world", "campaign")
	old_campaign.visited_destinations = {"0": {"world_pos": Vector2i(9, 9), "floor": 1}, "2": {"world_pos": Vector2i(20, 20), "floor": 3}, "7": {"world_pos": Vector2i(1, 1), "floor": 1}}
	file.set_value("world", "campaign", old_campaign)
	file.save(SAVE)
	await main._load_game(SAVE)
	check("an older save gets its five sites and the tower", main._dungeon_sites.size() == 6 and where() == [3, 2] and main._world_player_pos == main._dungeon_sites[2])
	check("its joining stairs are gone, its own stay", count(joining) == 0 and count([C.STAIRS]) == 1 and count([C.STAIRS_UP]) == 1)
	check("known dungeons stay known", main.campaign.visited_destinations.keys() == ["0", "2"])
	for i in 3: main.take_stairs(C.STAIRS_UP)
	check("and it is left by the water entrance", where() == [0, 0] and main._world_player_pos == main._dungeon_sites[2] and under_player() == C.STAIRS_BLUE)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))

	# The journal says where they are.
	main._change_floor(0, 0, true, false, home)
	main.campaign.show_journal()
	var text = " ".join(main.campaign.modal.find_children("*", "Label", true, false).map(func(l): return l.text))
	check("the journal gives directions", text.count("入口：見上げの里から") == 6 and not "色付き階段" in text)
	main.campaign.close_journal()

	print("DUNGEON_SITES_TEST failures=", failures)
	main.queue_free()
	await process_frame
	quit(1 if failures else 0)
