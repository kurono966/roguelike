extends SceneTree

# One country, whichever area of it is walked: the land fits together across
# every border, the ways through it join up, what stands next door is seen before
# one gets there, and M opens and closes the world map without moving anything.

const Countryside = preload("res://world/countryside.gd")
const C = MapDefinitions.CellType
const W = MapDefinitions.WorldCell
const SIZE = 50
const SAVE = "user://countryside_test.cfg"
const STOPS = [C.TREE, C.TREE_FRUIT, C.ROCK, C.WATER, C.PIT, C.WALL, C.WOOD_WALL, C.LAVA]

var failures := 0
var main

func _initialize(): call_deferred("run")

func check(label: String, ok: bool, detail := ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func press(key: int):
	for down in [true, false]:
		var event = InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		await process_frame
	for i in 3: await process_frame

func here() -> Vector2i: return main.tile_map.local_to_map(main.player.position)

func run():
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	check_land()
	check_ways()
	await check_next_door()
	await check_map_key()
	await check_save()
	main.queue_free()
	await process_frame
	print("FAILURES: ", failures)
	quit(failures)

func check_land():
	var country = Countryside.new(main._world_map_data, 4711)
	var again = Countryside.new(main._world_map_data, 4711)
	var areas := []
	for x in range(3, 47, 3):
		for y in range(4, 47, 4):
			if country.is_passable(Vector2i(x, y)) and country.is_passable(Vector2i(x + 1, y)): areas.append(Vector2i(x, y))
	seed(hash(main._world_map_data))
	areas.shuffle()
	areas = areas.slice(0, 40)
	var same = true
	var across := [0, 0]
	var inside := [0, 0]
	for area in areas:
		var left: Array = country.lay_out(area).map_data
		var right: Array = country.lay_out(area + Vector2i.RIGHT).map_data
		# The other one makes them the other way round, and in portions.
		if areas.find(area) < 6:
			while again.prepare(area + Vector2i.RIGHT, 7): pass
			same = same and again.lay_out(area + Vector2i.RIGHT).map_data == right and again.lay_out(area).map_data == left
		for y in SIZE:
			across[0] += int(left[SIZE - 1][y] != right[0][y])
			across[1] += 1
			for x in [9, 19, 29, 39]:
				inside[0] += int(left[x][y] != left[x + 1][y]) + int(right[x][y] != right[x + 1][y])
				inside[1] += 2
	check("the land is the same whichever area is made first", same)
	var over = float(across[0]) / across[1]
	var within = float(inside[0]) / inside[1]
	check("a border is no more of a change than any other step", areas.size() >= 6 and over < within + 0.05, "%.3f over borders, %.3f within, %d borders" % [over, within, areas.size()])
	var other = Countryside.new(main._world_map_data, 4712)
	check("another journey has another land", other.lay_out(areas[0]).map_data != country.lay_out(areas[0]).map_data)

# Across the areas around the start, just as the game makes them, houses and all:
# from the middle of each one walks to the middle of every neighbour.
func check_ways():
	var from: Vector2i = main._starting_village_pos
	var span = Rect2i(from - Vector2i(2, 2), Vector2i(5, 5)).intersection(Rect2i(0, 0, SIZE, SIZE))
	var hubs := {}
	var open := {}
	for x in range(span.position.x, span.end.x):
		for y in range(span.position.y, span.end.y):
			var area = Vector2i(x, y)
			var closed: bool = main._world_map_data[x][y] in [W.SEA, W.MOUNTAIN]
			var land = {"map_data": main._map_data, "rooms": main._rooms} if area == from else main._get_overworld_preview_map(area)
			var hub = area * SIZE + (Vector2i(25, 25) if main._world_map_data[x][y] == W.VILLAGE else land.rooms[0].get_center())
			if not closed: hubs[area] = hub
			for lx in SIZE:
				for ly in SIZE:
					if not land.map_data[lx][ly] in STOPS: open[area * SIZE + Vector2i(lx, ly)] = true
					elif closed: open.erase(area * SIZE + Vector2i(lx, ly))
	var start: Vector2i = hubs[from]
	if not open.has(start): start = open.keys().reduce(func(a, b): return a if Vector2(a).distance_to(Vector2(start)) <= Vector2(b).distance_to(Vector2(start)) else b)
	var reached = {start: true}
	var queue := [start]
	while not queue.is_empty():
		var at = queue.pop_back()
		for step in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if open.has(at + step) and not reached.has(at + step):
				reached[at + step] = true
				queue.append(at + step)
	# Areas joined to the start on the world map itself.
	var joined = {from: true}
	queue = [from]
	while not queue.is_empty():
		var at = queue.pop_back()
		for step in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if hubs.has(at + step) and not joined.has(at + step):
				joined[at + step] = true
				queue.append(at + step)
	var cut_off = joined.keys().filter(func(area):
		var slack = 2 if main._world_map_data[area.x][area.y] == W.VILLAGE else 0
		for dx in range(-slack, slack + 1):
			for dy in range(-slack, slack + 1):
				if reached.has(hubs[area] + Vector2i(dx, dy)): return false
		return true)
	check("every area can be walked to from its neighbours", joined.size() >= 5 and cut_off.is_empty(), "%d areas, cut off: %s" % [joined.size(), cut_off])
	var stray = reached.keys().filter(func(at): return main._world_map_data[at.x / SIZE][at.y / SIZE] in [W.SEA, W.MOUNTAIN])
	check("nobody walks into the sea or the mountains", stray.is_empty(), str(stray.slice(0, 3)))

# A neighbour to the east or west one can walk into, else none.
func side() -> Vector2i:
	for step in [Vector2i.RIGHT, Vector2i.LEFT]:
		var area = main._world_player_pos + step
		if area.x >= 0 and area.x < SIZE and not main._world_map_data[area.x][area.y] in [W.SEA, W.MOUNTAIN]: return step
	return Vector2i.ZERO

func look():
	main.visibility_manager.calculate_fov()
	main.visibility_manager.draw_map()

func check_next_door():
	var step = side()
	check("(there is a neighbour to walk to)", step != Vector2i.ZERO)
	if step == Vector2i.ZERO: return
	var area: Vector2i = main._world_player_pos + step
	var land: Dictionary = main._get_overworld_preview_map(area)
	var edge = 0 if step.x > 0 else SIZE - 1
	# Open ground on both sides, with a chest, a sword and a shallow over there.
	for x in 9:
		for y in range(12, 29):
			main._map_data[SIZE - 1 - x if step.x > 0 else x][y] = C.FLOOR
			land.map_data[x if step.x > 0 else SIZE - 1 - x][y] = C.FLOOR
	main._setup_pathfinding()
	var inward = 1 if step.x > 0 else -1
	var chest = Vector2i(edge + inward * 3, 20)
	var pool = Vector2i(edge + inward * 2, 22)
	land.world_objects = [{"kind": "chest", "x": chest.x, "y": chest.y, "variant": 0}]
	land.terrain_features = [{"x": pool.x, "y": pool.y, "kind": "shallow", "fuse": 0}]
	main.player.position = Vector2(SIZE - 1 if step.x > 0 else 0, 20) * 32
	look()
	await process_frame
	var beyond = chest + step * SIZE
	var things: Array = main.next_door._areas[step].things
	check("what stands next door is seen from here", things.size() == 1 and things[0].at == beyond and things[0].node.is_visible_in_tree())
	check("... on its own tile", things.size() == 1 and things[0].node.global_position == Vector2(beyond) * 32, str(things[0].node.global_position))
	check("... and is not taken for something on this side", main.world_objects.object_at(chest) == null and not things[0].node.is_in_group("world_objects"))
	check("shallow water too", main.next_door.features.has(pool + step * SIZE))
	var kinds = main.terrain_look.map_image
	check("... painted as such", int(round(kinds.get_pixelv(pool + step * SIZE + Vector2i(SIZE, SIZE)).r * 255)) == main.terrain_look.SHALLOW)
	var map_image: Image = main.minimap_controller._minimap_image
	check("the small map goes along with the player", map_image.get_pixel(25, 25).is_equal_approx(Color(1, 0.2, 0.2)))
	var ground: Color = main.minimap_controller._get_minimap_tile_color(C.FLOOR, true)
	check("... and shows what is known next door", absf(map_image.get_pixel(25 + step.x * 2, 25).r - ground.r) < 0.01 and main._explored_tiles[here().x][here().y], str(map_image.get_pixel(25 + step.x * 2, 25)))

	main._current_game_state = main.TurnPhase.PLAYER_TURN
	check("(across the border)", main._try_move_character(main.player, Vector2(step)))
	await create_timer(0.3).timeout
	check("the chest is where it was seen", main.world_objects.object_at(chest) != null and main.world_objects.object_at(chest).visible)
	var near = get_nodes_in_group("npcs").filter(func(n): return not n.is_queued_for_deletion() and (Vector2(main.tile_map.local_to_map(n.position)) - Vector2(edge, 20)).length() <= 8)
	check("nobody turns up out of nothing", near.is_empty(), str(near.size()))

	# Whoever stays behind is still to be seen from over there.
	main._spawn_single_npc(EnemyDatabase.get_enemy_def("villager"), Vector2(edge, 23) * 32)
	main._current_game_state = main.TurnPhase.PLAYER_TURN
	check("(and back)", main._try_move_character(main.player, Vector2(-step)))
	await create_timer(0.3).timeout
	var people = main.next_door._areas[step].things.filter(func(t): return t.at == Vector2i(edge, 23) + step * SIZE)
	check("someone left behind stays in sight", people.size() == 1 and people[0].node.is_visible_in_tree() and people[0].node.is_npc)
	check("... as a picture only", people.size() == 1 and people[0].node.get_groups().filter(func(g): return not str(g).begins_with("_")).is_empty())

func check_map_key():
	main._current_game_state = main.TurnPhase.PLAYER_TURN
	var spot = here()
	var area: Vector2i = main._world_player_pos
	main._spawn_ally_near_player({"enemy_id": "villager", "enemy_name": "連れ", "hp": 7, "max_hp": 9, "affection": 42})
	var ally = get_nodes_in_group("allies").filter(func(a): return not a.is_queued_for_deletion())[0]
	var ally_at = main.tile_map.local_to_map(ally.position)
	main.corpse_manager.add_corpse("zakomushi", "ザコムシ", Vector2(spot + Vector2i(0, 2)) * 32)
	var burning = main._spawn_single_npc(EnemyDatabase.get_enemy_def("villager"), Vector2(spot + Vector2i(0, -3)) * 32)
	burning.add_effect("paralyze", 4)
	var turns = [main._turn_count, main.player.turn_counter]
	await press(KEY_M)
	check("M opens the world map", main._is_on_world_map and here() == area)
	check("nothing of the land next door lies about on it", not main.next_door.visible)
	await press(KEY_M)
	check("M closes it again", not main._is_on_world_map)
	check("... on the very same tile", here() == spot and main._world_player_pos == area, "%s, was %s" % [here(), spot])
	check("... without a turn going by", turns == [main._turn_count, main.player.turn_counter])
	var allies = get_nodes_in_group("allies").filter(func(a): return not a.is_queued_for_deletion())
	check("... the companion still in place", allies.size() == 1 and main.tile_map.local_to_map(allies[0].position) == ally_at and allies[0].affection == 42 and allies[0].hp == 7)
	check("... the dead still lying there", main.corpse_manager.corpses.any(func(c): return c.death_grid == spot + Vector2i(0, 2)))
	var held = get_nodes_in_group("npcs").filter(func(n): return not n.is_queued_for_deletion() and main.tile_map.local_to_map(n.position) == spot + Vector2i(0, -3))
	check("... and whoever could not move still held", held.size() == 1 and held[0].status_effects.has("paralyze"))

	await press(KEY_M)
	var there = Vector2i.ZERO
	for step in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
		if main._try_move_character(main.player, Vector2(step)):
			there = area + step
			break
	await create_timer(0.3).timeout
	await press(KEY_M)
	check("after travelling it opens onto the land arrived at", not main._is_on_world_map and main._world_player_pos == there)
	check("... in its midst, on open ground", not main._map_data[here().x][here().y] in STOPS and Vector2(here()).distance_to(Vector2(main._rooms[0].get_center())) < 6)

	main.current_floor = 2
	await press(KEY_M)
	check("in a dungeon there is nothing to open", not main._is_on_world_map)
	main.current_floor = 0

func check_save():
	var saver = root.get_node("SaveManager")
	var before: int = main.land_seed
	var area: Vector2i = main._world_player_pos + Vector2i(2, 0)
	var land = main.countryside().lay_out(area).map_data
	check("(saved)", saver.save_game(main.player, main, SAVE))
	main.land_seed = 5
	await main._load_game(SAVE)
	check("a save keeps the lay of the land", main.land_seed == before and main.countryside().lay_out(area).map_data == land)
	var config = ConfigFile.new()
	config.load(SAVE)
	config.erase_section_key("world", "land_seed")
	config.save(SAVE)
	await main._load_game(SAVE)
	var made_up: int = main.countryside().key
	await main._load_game(SAVE)
	check("an older save always finds the same one", made_up != 0 and main.countryside().key == made_up)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
