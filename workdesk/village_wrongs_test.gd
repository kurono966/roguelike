extends "res://workdesk/furnishing_test.gd"

# What doors are made of and whether they burn, and what the village makes of
# those who set fire to it, break it or carry it off.

const Doors = preload("res://world/doors.gd")
const Credit = preload("res://world/credit.gd")

var home: Rect2i
var owner_npc
var sky

func run():
	seed(4)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 10: await process_frame
	main.set_process(false)
	player = main.player
	player.exp_to_next_level = 1 << 40
	sky = main.campaign.open_sky
	made_of()
	burning_doors()
	await carried()
	await everywhere()
	arson()
	spreading()
	await breaking()
	harmed()
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)

# ------------------------------------------------------------------------ doors

const DOOR = Vector2i(23, 20)

func door(kind: int, stuff: String):
	room()
	for y in range(16, 26): main._map_data[DOOR.x][y] = C.WALL
	main._map_data[DOOR.x][DOOR.y] = kind
	main._doors = {DOOR: stuff}
	main._jammed_doors.clear()
	main._setup_pathfinding()
	main.shadow_manager.rebuild(main._map_data)
	main._calculate_fov()

func burn(cell: Vector2i) -> int:
	for i in 20:
		if not main._burning_grass.has(cell): return i
		main.hazard_manager.process_burning_grass()
		for other in main._burning_grass.keys(): if other != cell: main._burning_grass.erase(other)
	return 20

func made_of():
	room()
	main._map_data[DOOR.x][DOOR.y] = C.DOOR_LOCKED
	main._map_data[DOOR.x][DOOR.y - 1] = C.WOOD_WALL
	main._current_branch = 4
	check("a wooden house has wooden doors, locked or not", Doors.made_of(main, main._map_data, DOOR) == Doors.WOOD)
	var shares = {}
	for branch in [0, 2, 3, 4, 5]:
		main._current_branch = branch
		for kind in [C.DOOR_CLOSED, C.DOOR_LOCKED]:
			var iron = 0
			for x in range(1, 49): for y in range(1, 49):
				var was = main._map_data[x][y]
				if main._map_data[x][y] == C.WOOD_WALL or Vector2i(x, y).distance_squared_to(DOOR) < 9: continue
				main._map_data[x][y] = kind
				if Doors.made_of(main, main._map_data, Vector2i(x, y)) == Doors.IRON: iron += 1
				main._map_data[x][y] = was
			shares[[branch, kind]] = iron / 2280.0
	check("among the roots all are of wood, in the volcano most of iron", shares[[3, C.DOOR_CLOSED]] == 0.0 and shares[[3, C.DOOR_LOCKED]] == 0.0 and shares[[4, C.DOOR_CLOSED]] > 0.7, str(shares))
	check("locked ones are of iron more often", [0, 2, 4, 5].all(func(branch): return shares[[branch, C.DOOR_LOCKED]] > shares[[branch, C.DOOR_CLOSED]] + 0.1), str(shares))
	check("elsewhere there are both", [0, 2, 5].all(func(branch): return shares[[branch, C.DOOR_CLOSED]] > 0.2 and shares[[branch, C.DOOR_CLOSED]] < 0.6), str(shares))
	main._current_branch = 0

func burning_doors():
	for kind in [C.DOOR_CLOSED, C.DOOR_OPEN, C.DOOR_LOCKED]:
		door(kind, Doors.WOOD)
		main._jammed_doors[DOOR] = true
		var shut = kind != C.DOOR_OPEN
		var told = main._get_map_cell_atlas_coords(main._map_data, DOOR.x, DOOR.y).x
		check("a wooden door says that it burns", "木の扉" in Doors.describe(main, DOOR) and "炎で燃え" in Doors.describe(main, DOOR), Doors.describe(main, DOOR))
		main.hazard_manager.land_fire(DOOR)
		var caught = main._burning_grass.has(DOOR)
		var held = main._has_line_of_sight(HOME, DOOR + Vector2i(1, 0)) != shut
		var turns = burn(DOOR)
		check("it burns down and leaves the way open", caught and held and kind_of(DOOR) == C.FLOOR and main._is_walkable(DOOR) and turns == Doors.FUEL.turns + 1 and main._has_line_of_sight(HOME, DOOR + Vector2i(1, 0)), "%s %s %d" % [caught, held, turns])
		check("nothing is left of it", not main._doors.has(DOOR) and not main._jammed_doors.has(DOOR) and not main.shadow_manager._occluders.has(DOOR))
		door(kind, Doors.IRON)
		main.hazard_manager.land_fire(DOOR)
		main.hazard_manager.ignite_grass(DOOR)
		check("an iron one does not burn, and says so", not main._burning_grass.has(DOOR) and not main._is_flammable_tile(DOOR) and "鉄の扉" in Doors.describe(main, DOOR) and "燃えません" in Doors.describe(main, DOOR))
		var iron = main._get_map_cell_atlas_coords(main._map_data, DOOR.x, DOOR.y).x
		check("and one can tell them apart", iron != told and iron >= MapDefinitions.IRON_DOOR_ATLAS and iron < MapDefinitions.TILE_ATLAS_COUNT)
	var reached = 0
	for i in 40:
		door(C.DOOR_CLOSED, Doors.WOOD)
		main._map_data[DOOR.x][DOOR.y - 1] = C.WOOD_WALL
		main.hazard_manager.land_fire(DOOR + Vector2i.UP)
		for t in 12: main.hazard_manager.process_burning_grass()
		if kind_of(DOOR) == C.FLOOR: reached += 1
	check("fire goes from the wall to the door", reached > 15 and reached < 40, str(reached))

func carried():
	var Scoop = main.TerrainScoop
	for stuff in [Doors.IRON, Doors.WOOD]:
		door(C.DOOR_LOCKED, stuff)
		player.position = Vector2(DOOR + Vector2i.LEFT) * 32
		var thing = Scoop.things_at(main, DOOR)[0]
		Scoop._take(main, DOOR, thing)
		var named = Doors.NAMES[stuff] in Scoop.name_of(player.scooped)
		var goal = HOME + Vector2i(-2, 0)
		Scoop._stand(main, player.scooped, goal, null, 0)
		check("a door carried elsewhere stays what it was", named and not main._doors.has(DOOR) and kind_of(goal) == C.DOOR_LOCKED and Doors.of(main, goal) == stuff, str(player.scooped))
	player.scooped = {}
	var kept = main._pack_floor_state()
	main._doors = {}
	main._restore_floor_state(kept)
	check("that is kept with the floor", main._doors.has(HOME + Vector2i(-2, 0)))

func everywhere():
	var missing = 0
	var count = {}
	for spot in [[2, 0], [3, 4], [6, 0]]:
		main._current_branch = 0
		main.current_floor = 99
		main._change_floor(spot[0], spot[1])
		for i in 2: await process_frame
		if spot[0] == 6: check("the village deep below has its furniture on arrival", main.campaign.works.in_village() and first("bed") != null and main._furnished.has("done"), str(things().size()))
		for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT:
			if not Doors.is_door(main._map_data[x][y]): continue
			if not main._doors.has(Vector2i(x, y)): missing += 1
			else: count[main._doors[Vector2i(x, y)]] = count.get(main._doors[Vector2i(x, y)], 0) + 1
	check("every door one comes to is made of something", missing == 0 and count.size() == 2, "%d %s" % [missing, count])

# ---------------------------------------------------------------- the village sees

# The player in somebody's house, that somebody beside them, all others away.
func at_home(anger := 0.5):
	sky.held = {"hour": 12.0, "weather": "clear"}
	main._world_player_pos = main._starting_village_pos
	main._current_branch = 0
	village("farm")
	main._burning_grass.clear()
	main._doors.clear()
	Doors.see_to(main)
	player.hp = player.max_hp
	player.scooped = {}
	player.turn_counter += 100
	Credit.end_world_turn(main)
	for npc in get_nodes_in_group("npcs"):
		npc.set_meta("cell", main.tile_map.local_to_map(npc.position))
		npc.affection = 0; npc.fear = 0; npc.theft_anger = anger
	var living = get_nodes_in_group("npcs").filter(func(npc): return npc.home_rect.has_area() and str(npc.enemy_id) == "villager" and ResidentLore.role_of(npc) != "innkeeper")
	owner_npc = living[0]
	home = owner_npc.home_rect
	var floors = []
	for x in range(home.position.x, home.end.x): for y in range(home.position.y, home.end.y): if kind_of(Vector2i(x, y)) == C.PLANK_FLOOR: floors.append(Vector2i(x, y))
	for cell in floors:
		if WAYS.any(func(way): return cell + way in floors):
			player.position = Vector2(cell) * 32
			owner_npc.position = Vector2(floors.filter(func(other): return other - cell in WAYS)[0]) * 32
			break
	for npc in get_nodes_in_group("npcs"): if npc != owner_npc: npc.position = Vector2(1, 1) * 32
	main._calculate_fov()

func wall() -> Vector2i:
	for x in range(home.position.x, home.end.x): for y in range(home.position.y, home.end.y): if kind_of(Vector2i(x, y)) in [C.WALL, C.WOOD_WALL]:
		main._map_data[x][y] = C.WOOD_WALL
		return Vector2i(x, y)
	return Vector2i(-1, -1)

func other(id: String, cell: Vector2i):
	var npc = main._spawn_single_npc(EnemyDatabase.get_enemy_def(id), Vector2(cell) * 32)
	npc.affection = 0; npc.fear = 0; npc.theft_anger = 0.5
	return npc

func arson():
	at_home(1.0)
	main.hazard_manager.land_fire(wall())
	check("whoever sees their house set alight turns on the player", not owner_npc.is_npc and owner_npc.is_hostile_to_player_only and owner_npc.affection <= -50)
	at_home(-1.0)
	main.hazard_manager.land_fire(wall())
	check("or lets them off, this once", owner_npc.is_npc and owner_npc.affection == -40 and owner_npc.get_meta("thefts_seen") == 1, "%s %d" % [owner_npc.is_npc, owner_npc.affection])
	main.hazard_manager.land_fire(wall() + Vector2i.RIGHT)
	check("one blaze is one matter", owner_npc.get_meta("thefts_seen") == 1)
	at_home(0.5)
	var passer = other("villager", main.tile_map.local_to_map(player.position))
	var far = get_nodes_in_group("npcs").filter(func(npc): return npc != owner_npc and npc != passer)[0]
	main.hazard_manager.land_fire(wall())
	check("others who see it are afraid", passer.is_npc and passer.affection == -40 and passer.fear >= 40, "%d %d" % [passer.affection, passer.fear])
	check("and the whole village hears of it", far.affection == -20, str(far.affection))
	at_home(1.0)
	owner_npc.position = Vector2(1, 1) * 32
	main.hazard_manager.land_fire(wall())
	check("unseen, nobody knows", get_nodes_in_group("npcs").all(func(npc): return npc.affection == 0) and main._burning_grass.size() == 1)
	at_home(1.0)
	Credit.begin_world_turn(main)
	main.hazard_manager.land_fire(wall())
	Credit.end_world_turn(main)
	check("a fire of somebody else's is not laid at the player's door", owner_npc.is_npc and owner_npc.affection == 0)
	at_home(1.0)
	var grass = main.tile_map.local_to_map(player.position)
	main._map_data[grass.x][grass.y] = C.GRASS
	main.hazard_manager.ignite_grass(grass)
	check("nor does anyone mind a tuft of grass", main._burning_grass.has(grass) and owner_npc.affection == 0)
	at_home(1.0)
	var foe = main.campaign._spawn("goblin", main.tile_map.local_to_map(player.position))
	foe.visible = true
	main.hazard_manager.land_fire(wall())
	check("in the middle of a fight it is excused", owner_npc.is_npc and owner_npc.affection == -10, str(owner_npc.affection))
	foe.free()
	at_home(-1.0)
	sky.held = {"hour": 23.5, "weather": "clear"}
	owner_npc.hp = owner_npc.max_hp
	var slept = sky.is_abed(owner_npc)
	main.hazard_manager.land_fire(wall())
	check("nobody sleeps on in a burning house", slept and not sky.is_abed(owner_npc))
	sky.held = {"hour": 12.0, "weather": "clear"}
	at_home(1.0)
	main.current_floor = 2
	main.hazard_manager.land_fire(wall())
	check("in the wilds it is nobody's business", owner_npc.is_npc and owner_npc.affection == 0)
	main.current_floor = 0

func spreading():
	for near in [true, false]:
		at_home(1.0)
		var goal = wall()
		if not near: main.player.position = Vector2(goal + Vector2i(9, 0)) * 32
		main.hazard_manager._creeps = true
		main.hazard_manager.ignite_grass(goal, true)
		main.hazard_manager._creeps = false
		var sees = main.turn_manager.can_actor_see(owner_npc, player) and main._has_line_of_sight(main.tile_map.local_to_map(owner_npc.position), goal)
		check("a fire that spreads to a house throws suspicion on who stands near it" if near else "but not on who is far off", owner_npc.is_npc and owner_npc.affection == (-25 if near and sees else 0) and (sees or not near), "%s %d" % [sees, owner_npc.affection])
	check("the fire hands itself on in just that way", FileAccess.get_file_as_string("res://world/hazard_manager.gd").count("_creeps = ") == 2)

func breaking():
	at_home(-1.0)
	await main._handle_dig(wall())
	check("breaking down a wall is seen", owner_npc.affection == -20 and owner_npc.get_meta("thefts_seen", 0) == 1, str(owner_npc.affection))
	at_home(1.0)
	var table = home.position + Vector2i(1, 1)
	for x in range(home.position.x, home.end.x): for y in range(home.position.y, home.end.y): if kind_of(Vector2i(x, y)) == C.PLANK_FLOOR and TerrainTactics.creature_at(main, Vector2i(x, y)) == null and Vector2i(x, y) != main.tile_map.local_to_map(player.position) and main._visible_tiles[x][y]: table = Vector2i(x, y)
	Furnishing.new(main)._put("table", table, 0)
	var Scoop = main.TerrainScoop
	Scoop._take(main, table, Scoop.things_at(main, table).filter(func(thing): return thing.kind == Scoop.OBJECT)[0])
	check("carrying off the table is, too", not owner_npc.is_npc and not player.scooped.is_empty())
	at_home(-1.0)
	var passer = other("villager", main.tile_map.local_to_map(player.position))
	var guard = other("guard", main.tile_map.local_to_map(player.position))
	guard.theft_anger = 0.0
	var here: Vector2i = main.tile_map.local_to_map(player.position)
	var lock = here + Vector2i(WAYS.filter(func(way): return main.tile_map.local_to_map(owner_npc.position) != here + way)[0])
	main._map_data[lock.x][lock.y] = C.DOOR_LOCKED
	main._current_game_state = main.TurnPhase.PLAYER_TURN
	await main._try_move_character(player, Vector2(lock - here))
	check("so is forcing a lock, by those who live there and the guards", owner_npc.affection == -20 and guard.affection == -20 and passer.affection == 0, "%d %d %d" % [owner_npc.affection, guard.affection, passer.affection])
	at_home(1.0)
	main._map_data[25][22] = C.WALL
	NpcCrime.on_house_harmed(main, Vector2i(25, 22), "壁を壊す")
	check("a rock on the green is nobody's", owner_npc.affection == 0)

func harmed():
	at_home(0.5)
	owner_npc.max_hp = 100; owner_npc.hp = 100
	owner_npc.take_damage(2, null, ["fire"])
	var once = owner_npc.affection
	owner_npc.take_damage(2, null, ["fire"])
	check("whoever is burnt by the player's fire holds it against them", once == -30 and owner_npc.affection == -30 and owner_npc.is_npc, str(once))
	player.turn_counter += 6
	owner_npc.take_damage(2, null, ["fire"])
	check("and does not put up with it for long", not owner_npc.is_npc)
	at_home(0.5)
	owner_npc.max_hp = 100; owner_npc.hp = 100
	Credit.begin_world_turn(main)
	owner_npc.take_damage(2, null, ["fire"])
	Credit.end_world_turn(main)
	check("not for a fire of somebody else's", owner_npc.affection == 0)
