extends SceneTree

# The furniture in the houses: what it looks like, where it is put, that it
# leaves the ways free, and what can be done with it.

const C = MapDefinitions.CellType
const Defs = preload("res://world/world_object_defs.gd")
const Furnishing = preload("res://world/furnishing.gd")
const Builder = preload("res://world/village_builder.gd")
const DOORS = [C.DOOR_CLOSED, C.DOOR_OPEN, C.DOOR_LOCKED]
const WAYS = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var fails := 0
var main
var player

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func things() -> Array: return main.world_objects.objects
func there(cell: Vector2i): return main.world_objects.object_at(cell)
func kind_of(cell: Vector2i) -> int: return main._map_data[cell.x][cell.y]
func first(kind: String):
	for thing in things(): if thing.get_kind() == kind: return thing
	return null

# Another village in place of this one.
func village(style: String, with_people := true):
	for group in ["npcs", "items", "enemies"]: for who in get_nodes_in_group(group): who.free()
	main.world_objects.clear_all()
	main.current_floor = 0
	var land = []
	for x in main.MAP_WIDTH:
		land.append([])
		for y in main.MAP_HEIGHT: land[x].append(C.FLOOR)
	var square = Rect2i(22, 22, 6, 6)
	var rooms = [square]
	var roads = []
	for x in range(4, 46): roads.append(Vector2i(x, 25))
	for y in range(4, 46): roads.append(Vector2i(25, y))
	for road in roads: land[road.x][road.y] = C.ASH
	var made = Builder.build(land, rooms, roads, [], style, 4)
	main._map_data = land
	main.map_controller.map_data = land
	main._rooms = rooms
	main._furnished = {}
	player.position = Vector2(25, 25) * 32
	main._setup_pathfinding()
	if with_people: VillageLife.populate(main, made)
	return made

func run():
	seed(11)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 10: await process_frame
	main.set_process(false)
	player = main.player
	check("the first village is furnished from the start", main._furnished.has("done") and things().size() >= 15, str(things().size()))
	check("with beds to sleep in", first("bed") != null)
	looks()
	houses()
	plans()
	once()
	underground()
	await ways()
	await using()
	await scooping()
	await keeping()
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)

func looks():
	var furniture = Defs.DEFS.keys().filter(Defs.is_furniture)
	check("there is a good deal of it", furniture.size() >= 20, str(furniture.size()))
	check("each has a place it goes to", furniture.all(func(kind): return Furnishing.PLACES.has(kind) or kind in Furnishing.FORGE or kind == "counter"), str(furniture.filter(func(kind): return not Furnishing.PLACES.has(kind))))
	var seen = {}
	var same = []
	for kind in furniture:
		for variant in int(Defs.DEFS[kind].get("variants", 1)):
			var image = Defs.get_texture(kind, variant).get_image()
			var key = hash(image.get_data())
			if seen.has(key): same.append("%s %d" % [kind, variant])
			seen[key] = true
	check("no two pieces look the same", same.is_empty(), str(same))
	var used = {}
	for plan in Furnishing.HOUSES.values(): for room in plan: for want in room: for kind in (want if want is Array else [want]): used[kind] = true
	for kind in Furnishing.FORGE + ["counter"]: used[kind] = true
	check("every piece is used in some house", furniture.all(func(kind): return used.has(kind)), str(furniture.filter(func(kind): return not used.has(kind))))
	check("and no list asks for one there is none of", used.keys().all(func(kind): return Defs.DEFS.has(kind)))

# Every style a few times over: nothing in the way, nothing cut off.
func houses():
	var cut := []
	var wrong := []
	var bare := []
	var on_top := []
	for style in Builder.STYLES:
		for round in 3:
			var made = village(style)
			main.world_objects.rng.seed = round
			main._world_player_pos = main._starting_village_pos
			main.countryside().key += 1
			Furnishing.see_to(main)
			var taken = {}
			for group in ["npcs", "items"]: for one in get_nodes_in_group(group): taken[FallenItems.grid_of(one)] = true
			for thing in things():
				var cell = thing.get_grid()
				if Defs.is_solid(thing.get_kind()) != (kind_of(cell) == C.FURNITURE): wrong.append(thing.get_kind())
				if taken.has(cell): on_top.append(thing.get_kind())
				if WAYS.any(func(way): return kind_of(cell + way) in DOORS) and not thing.get_kind() in ["forge", "anvil", "counter"]: wrong.append(thing.get_kind() + " at a door")
				if thing.get_kind() in ["shelf", "bookshelf", "drawers", "hearth", "rack"] and not kind_of(cell + Vector2i.UP) in [C.WALL, C.WOOD_WALL]: wrong.append(thing.get_kind() + " off the wall")
			for house in made.buildings:
				var rect: Rect2i = house.rect
				var open := {}
				var pieces = 0
				for x in range(rect.position.x, rect.end.x): for y in range(rect.position.y, rect.end.y):
					var cell = Vector2i(x, y)
					if there(cell): pieces += 1
					if kind_of(cell) == C.PLANK_FLOOR or kind_of(cell) in DOORS: open[cell] = true
				if pieces < 3: bare.append(house.kind)
				var seen = {open.keys()[0]: true}
				var edge = [open.keys()[0]]
				while not edge.is_empty():
					var cell = edge.pop_back()
					for way in WAYS:
						if not open.has(cell + way) or seen.has(cell + way): continue
						seen[cell + way] = true
						edge.append(cell + way)
				if seen.size() != open.size(): cut.append(house.kind)
	check("a solid piece is in the way, and nothing else is", wrong.is_empty(), str(wrong.slice(0, 5)))
	check("nothing stands on people or belongings", on_top.is_empty(), str(on_top.slice(0, 5)))
	check("every tile of every house can still be reached", cut.is_empty(), str(cut))
	check("no house stays bare", bare.is_empty(), str(bare))

# The house is known by its walls, however it was turned.
func plans():
	var known := {}
	var mistaken := []
	for style in Builder.STYLES:
		var made = village(style, false)
		var by = Furnishing.new(main)
		for house in made.buildings:
			var plan = by.plan_of(house.rect)
			known[plan] = true
			if plan != house.kind: mistaken.append("%s for %s" % [plan, house.kind])
		Furnishing.see_to(main)
		for house in made.buildings:
			var here = things().filter(func(thing): return house.rect.has_point(thing.get_grid())).map(func(thing): return thing.get_kind())
			match house.kind:
				"inn": if here.count("bed") < 4: mistaken.append("%d beds at the inn" % here.count("bed"))
				"smithy": if not ("forge" in here and "anvil" in here): mistaken.append("smithy without a forge")
				"shop": if here.count("counter") < 4: mistaken.append("shop without a counter")
				"barn": if not "hay" in here: mistaken.append("barn without hay")
				"mage_tower": if not "bookshelf" in here: mistaken.append("mage without books")
	check("the houses are known for what they are", mistaken.is_empty(), str(mistaken))
	check("the builder's plans are all known to the furnisher", Builder.BLUEPRINTS.keys().all(func(plan): return Furnishing.HOUSES.has(plan)))

func once():
	village("farm")
	Furnishing.see_to(main)
	var first_time = things().map(func(thing): return [thing.get_kind(), thing.get_grid(), thing.entry.variant])
	check("it is done once", not Furnishing.see_to(main) and things().size() == first_time.size())
	check("and that is kept with the place", main._pack_floor_state()._furnished.has("done"))
	main._restore_floor_state({})
	check("a place never furnished says so", main._furnished.is_empty())
	main._world_map_data[main._world_player_pos.x][main._world_player_pos.y] = MapDefinitions.WorldCell.GRASS
	check("only villages have houses", not Furnishing.see_to(main))
	main._world_map_data[main._world_player_pos.x][main._world_player_pos.y] = MapDefinitions.WorldCell.VILLAGE

func underground():
	for group in ["npcs", "items", "enemies"]: for who in get_nodes_in_group(group): who.free()
	main.world_objects.clear_all()
	main.current_floor = main.campaign.VILLAGE_FLOOR
	main._current_branch = 0
	var generator = DungeonGenerator.new()
	var made = generator.generate_map(main.current_floor, 0, MapDefinitions.WorldCell.VILLAGE, main, false)
	generator.free()
	main._map_data = made.map_data
	main.map_controller.map_data = made.map_data
	main._rooms = made.rooms
	main._furnished = {}
	check("the village deep below is furnished as well", Furnishing.see_to(main) and first("bed") != null, str(things().size()))
	main.current_floor = 0

# --- what one meets in a room of one's own
const HOME = Vector2i(20, 20)

func room():
	for group in ["npcs", "items", "enemies"]: for who in get_nodes_in_group(group): who.free()
	main.world_objects.clear_all()
	main._burning_grass.clear()
	main.current_floor = 2
	for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT: main._map_data[x][y] = C.PLANK_FLOOR if x > 15 and x < 26 and y > 15 and y < 26 else C.WALL
	main.map_controller.map_data = main._map_data
	player.position = Vector2(HOME) * 32
	player.scooped = {}
	player.status_effects.clear()
	player.hp = player.max_hp
	main._current_game_state = main.TurnPhase.PLAYER_TURN
	main._is_processing_action = false
	main._setup_pathfinding()
	main._calculate_fov()

func put(kind: String, cell: Vector2i):
	Furnishing.new(main)._put(kind, cell, 0)
	main._setup_pathfinding()
	main._calculate_fov()
	return there(cell)

func ways():
	room()
	put("table", HOME + Vector2i.RIGHT)
	put("chair", HOME + Vector2i.DOWN)
	check("nobody walks through a table", not main._is_walkable(HOME + Vector2i.RIGHT) and not await main._try_move_character(player, Vector2.RIGHT))
	check("the way goes round it", not HOME + Vector2i.RIGHT in main._astar_grid.get_id_path(HOME, HOME + Vector2i(3, 0)))
	check("one sees over it", main._visible_tiles[HOME.x + 3][HOME.y] == true)
	check("and shoots over it", main._has_line_of_sight(HOME, HOME + Vector2i(3, 0)))
	check("nothing is dropped onto it", main.find_nearest_empty_cell(HOME + Vector2i.RIGHT) != HOME + Vector2i.RIGHT)
	check("nobody is thrown onto it", not main._can_throw_target_to(player, HOME + Vector2i.RIGHT))
	check("the ground tells what it is", "通過できません" in main._get_terrain_tooltip(C.FURNITURE))
	check("a chair can be stepped over", await main._try_move_character(player, Vector2.DOWN) and main.tile_map.local_to_map(player.position) == HOME + Vector2i.DOWN)

func using():
	room()
	var table = put("table", HOME + Vector2i(2, 0))
	main.hazard_manager.land_fire(HOME + Vector2i(2, 0))
	check("a wooden table catches fire", main._burning_grass.has(HOME + Vector2i(2, 0)))
	for i in 12:
		main.hazard_manager.process_burning_grass()
		for cell in main._burning_grass.keys(): if cell != HOME + Vector2i(2, 0): main._burning_grass.erase(cell)
	check("burnt down, it leaves floorboards one can walk on", there(HOME + Vector2i(2, 0)) == null and kind_of(HOME + Vector2i(2, 0)) == C.PLANK_FLOOR and main._is_walkable(HOME + Vector2i(2, 0)))
	put("hearth", HOME + Vector2i(-2, 0))
	main.hazard_manager.land_fire(HOME + Vector2i(-2, 0))
	check("a stone hearth does not burn", not main._burning_grass.has(HOME + Vector2i(-2, 0)))
	var books = put("bookshelf", HOME + Vector2i.UP)
	var turns = player.turn_counter
	check("a book can be read beside its shelf, at no cost of time", main.world_objects.find_interaction_target() == books and not await main.world_objects.interact(books) and player.turn_counter == turns)
	check("no page is empty", Defs.BOOKS.all(func(page): return page.length() > 8 and page.length() <= 45), str(Defs.BOOKS.map(func(page): return page.length())))
	put("bookshelf", HOME + Vector2i(4, 0))
	check("only what is within reach is on the list of things in sight", main.world_objects.get_visible_usable() == [books])

func scooping():
	room()
	var Scoop = main.TerrainScoop
	put("table", HOME + Vector2i.RIGHT)
	var lots = Scoop.things_at(main, HOME + Vector2i.RIGHT)
	Scoop._take(main, HOME + Vector2i.RIGHT, lots[0])
	check("a table can be picked up, and leaves the floor free", player.scooped.get("kind") == Scoop.OBJECT and kind_of(HOME + Vector2i.RIGHT) == C.PLANK_FLOOR and main._is_walkable(HOME + Vector2i.RIGHT))
	var goal = HOME + Vector2i(3, 1)
	check("and be set down in the house again", Scoop._takes(main, player.scooped, goal))
	Scoop._set_down(main, player.scooped, goal)
	check("where it is in the way as before", there(goal) != null and kind_of(goal) == C.FURNITURE)

func keeping():
	room()
	put("table", HOME + Vector2i.RIGHT)
	put("bed", HOME + Vector2i.LEFT)
	var kept = main.world_objects.serialize().duplicate(true)
	main.world_objects.restore(kept)
	check("what stood there is there again", there(HOME + Vector2i.RIGHT).get_kind() == "table" and there(HOME + Vector2i.LEFT).get_kind() == "bed" and kind_of(HOME + Vector2i.RIGHT) == C.FURNITURE)
	# --- at night they lie in their own beds
	village("farm")
	Furnishing.see_to(main)
	main._world_player_pos = main._starting_village_pos
	main.campaign.open_sky.held = {"hour": 23.5, "weather": "clear"}
	player.position = Vector2(25, 25) * 32
	main._calculate_fov()
	main.campaign.open_sky.tell()
	var asleep = get_nodes_in_group("npcs").filter(func(npc): return npc.dozing)
	var in_bed = asleep.filter(func(npc):
		var under = there(main.tile_map.local_to_map(npc.position))
		return under != null and Defs.DEFS[under.get_kind()].has("sleep"))
	check("the residents asleep lie in bed", asleep.size() >= 2 and in_bed.size() == asleep.size(), "%d of %d" % [in_bed.size(), asleep.size()])
	main.campaign.open_sky.held = {}
