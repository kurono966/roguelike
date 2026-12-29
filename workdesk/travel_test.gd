extends SceneTree

# Going far on foot (world/travel.gd): the world map only takes the wish where to
# go; the way there is walked through the land itself, turn by turn.

const W = MapDefinitions.WorldCell
const SIZE = MapDefinitions.MAP_WIDTH
const SAVE = "user://travel_test.cfg"
const HALF = Vector2(16, 16)

var fails := 0
var main
var player
var travel
var tm
var ih

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func key(code: int, shift := false):
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.shift_pressed = shift
	ev.pressed = true
	ih._unhandled_input(ev)

func wait(n := 3): for i in n: await process_frame
# Until the others have had their turn and a key counts again.
func rest():
	await process_frame
	for i in 600:
		if main.is_at_rest(): return
		await process_frame
func here() -> Vector2i: return main.tile_map.local_to_map(player.position)
func place() -> Vector2i: return main._world_player_pos * SIZE + here() # in the wide world
func said(text: String, lines := 6) -> bool: return text in str(root.get_node("LogUI").log_history.slice(-lines))
func times(text: String) -> int: return str(root.get_node("LogUI").log_history).count(text)
func calm(): # nobody comes along
	main._turn_count = 1
	for foe in get_nodes_in_group("enemies"): foe.free()

# Until the walk ends; what became of it on the way.
func walk(frames := 4000) -> Dictionary:
	var at = place()
	var longest = 0
	var lands = [main._world_player_pos]
	var disturbed := false
	var stops = 0
	for i in frames:
		if not travel.walking:
			if travel.goal == null or stops > 12: break
			stops += 1 # something by the road
			travel.resume()
		calm()
		await process_frame
		if not lands.has(main._world_player_pos): lands.append(main._world_player_pos)
		var now = place()
		longest = maxi(longest, maxi(absi(now.x - at.x), absi(now.y - at.y)))
		at = now
		disturbed = disturbed or main._is_on_world_map
	return {"longest": longest, "lands": lands, "map": disturbed}

# A land of the wanted kind, so many lands off.
func some_land(kinds: Array, least: int, most: int):
	for x in SIZE:
		for y in SIZE:
			var area = Vector2i(x, y)
			if not main._world_map_data[x][y] in kinds: continue
			var way = travel.way_to(area)
			if way.is_empty() or way.areas.size() < least or way.areas.size() > most: continue
			return area
	return null

func run():
	seed(11)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	await wait(12)
	player = main.player
	travel = main.travel
	tm = main.target_manager
	ih = main.input_handler
	player.exp_to_next_level = 1 << 40
	var ui = root.get_node("GameUI")
	var home: Vector2i = main._world_player_pos
	var spot = here()

	# --- choosing
	await rest()
	key(KEY_M, true)
	check("without a goal there is nothing to go on with", not travel.walking and said("行き先が決まっていない"))
	key(KEY_M)
	await wait()
	check("M opens the map to choose on", main._is_on_world_map and travel.is_choosing())
	check("nobody walks about on it", not main._try_move_character(player, Vector2.RIGHT) and main._world_player_pos == home)
	var sea = Vector2i.ZERO # not every world has one
	main._world_map_data[0][0] = W.SEA
	tm.point_at(sea)
	key(KEY_ENTER)
	await wait()
	check("the sea is no place to walk to", main._is_on_world_map and travel.goal == null and said("海へは歩いて行けない"))
	var near = some_land([W.GRASS, W.FOREST, W.ROAD, W.FOREST_EDGE, W.GRASSLAND_EDGE], 2, 3)
	tm.update_cursor_mouse(Vector2(near) * 32 + HALF)
	main._update_tooltip()
	var words = main._world_cell_tooltip(near)
	check("the map tells how far it is", ui.tooltip_panel.visible and "歩いて約" in words and "満腹度" in words, words)
	check("the way there is shown", travel.way_to(near).areas.back() == near)
	var about = travel.way_to(near).steps
	var turns = main._turn_count
	key(KEY_ENTER)
	check("Enter folds the map and sets out from the same tile", not main._is_on_world_map and travel.walking and here() == spot and travel.goal == near and main._turn_count == turns)

	# --- the walk
	var count = player.turn_counter
	var went = await walk()
	var steps = player.turn_counter - count
	check("it goes on foot, no tile left out", went.longest <= 2 and not went.map, str(went)) # two steps to a frame at the most
	check("from land to land", went.lands.size() >= 3 and went.lands.back() == near and range(1, went.lands.size()).all(func(i): return (went.lands[i] - went.lands[i - 1]).length_squared() == 1), str(went.lands))
	check("every step a turn", steps > 60, str(steps))
	check("about as far as the map said", steps > about * 0.6 and steps < about * 1.6, "%d for %d" % [steps, about])
	check("and there one is", main._world_player_pos == near and travel.goal == null and said("に着いた"))
	check("in the midst of the land", Vector2(place()).distance_to(main.countryside().hub(near)) < 7.0, str(Vector2(place()) - main.countryside().hub(near)))

	# --- stopping, going on
	main._zoom_out_to_world_map()
	travel.choose(home)
	for i in 400:
		calm()
		await process_frame
		if not travel.walking: travel.resume()
		if player.turn_counter > count + steps + 12: break
	key(KEY_X)
	check("any key stops it", not travel.walking and travel.goal == home and said("Shift+M"))
	await rest()
	var held = place()
	await wait(20)
	check("and it stays stopped", place() == held)
	key(KEY_X)
	key(KEY_ESCAPE)
	key(KEY_M)
	await wait()
	check("the map opens with the cursor on the goal", travel.is_choosing() and tm.keyboard_target_grid == home)
	key(KEY_M)
	await wait()
	check("putting it away does not set out", not travel.walking and travel.goal == home and place() == held)
	await rest()
	key(KEY_M, true)
	check("Shift+M goes on", travel.walking)
	await wait(4)

	# --- what stops it
	main.world_objects._spawn({"kind": "chest", "x": here().x, "y": here().y})
	var chest = main.world_objects.objects.back()
	main.world_objects.discover(chest)
	for i in 60:
		if not travel.walking: break
		calm()
		await process_frame
	check("something rare by the road stops it", not travel.walking and said("古びた宝箱を見つけて、足を止めた"), str(root.get_node("LogUI").log_history.slice(-3)))
	main.world_objects.remove_object(chest)
	await wait(4)
	await rest()
	key(KEY_M, true)
	await wait(2)
	main.travel._due = 0.0
	calm()
	var inwards = 1 if here().y < SIZE / 2 else -1
	for i in range(1, 5): main._map_data[here().x][here().y + i * inwards] = MapDefinitions.CellType.FLOOR
	var foe = main.campaign._spawn("zakomushi", here() + Vector2i(0, 4 * inwards))
	main._calculate_fov()
	main.visibility_manager.update_entity_visibility()
	foe.attack_power = 0
	for i in 60:
		if not travel.walking: break
		await process_frame
	check("a foe in sight stops it", not travel.walking and said("現れて、足を止めた"))
	var gone = player.turn_counter
	var before = times("現れて、足を止めた")
	await rest()
	key(KEY_M, true)
	for i in 60:
		if player.turn_counter > gone + 1 or not travel.walking: break
		await process_frame
	check("but the same one only once", player.turn_counter > gone and times("現れて、足を止めた") == before, "%d turns" % (player.turn_counter - gone))
	main._cancel_active_auto_movement()
	await rest()
	check("the turn has come round again", main.is_at_rest())
	calm()
	main._calculate_fov()
	await rest()
	key(KEY_M, true)
	await wait(3)
	player.apply_status_effect("poison", 3)
	for i in 60:
		if not travel.walking: break
		calm()
		await process_frame
	check("so does poison", not travel.walking and (said("傷を受けて") or said("体の具合が変わって")), str(root.get_node("LogUI").log_history.slice(-3)))
	player.status_effects.clear()
	player.hunger = player.HUNGER_WARNING_LEVEL + 1
	player.road_steps = 0
	await rest()
	key(KEY_M, true)
	for i in 200:
		if not travel.walking: break
		calm()
		await process_frame
	check("so does hunger", not travel.walking and player.hunger == player.HUNGER_WARNING_LEVEL and said("お腹がすいて"), str(player.hunger))
	player.hunger = 100

	# --- a save
	var saver = root.get_node("SaveManager")
	saver.save_game(player, main, SAVE)
	travel.goal = null
	await main._load_game(SAVE)
	await wait()
	player = main.player
	check("a save keeps the goal", travel.goal == home and not travel.walking)
	key(KEY_M)
	await wait()
	saver.save_game(player, main, SAVE)
	travel.close()
	await wait()
	await main._load_game(SAVE)
	await wait()
	player = main.player
	check("one made over the open map opens it again", main._is_on_world_map and travel.is_choosing() and tm.keyboard_target_grid == home)
	key(KEY_ENTER)
	await wait()
	went = await walk()
	check("and the way home is found", main._world_player_pos == home and travel.goal == null, str(went.lands))

	# --- what it costs
	await rest()
	calm()
	player.hunger = 100
	player.road_steps = 0
	player.turn_counter = 0
	for i in 100:
		calm()
		await main._end_player_turn(-1, "move")
	check("a hundred steps over land are five meal points", player.hunger == 95 and player.turn_counter == 100, str(player.hunger))
	for i in 100:
		calm()
		await main._end_player_turn(-1, "wait")
	check("a hundred turns of standing about are twenty-five", player.hunger == 70, str(player.hunger))

	# --- to a dungeon, with a companion
	var ally = main.campaign._spawn("goblin", here() + Vector2i(1, 0))
	ally.add_to_group("allies")
	ally.remove_from_group("enemies")
	var site = main._dungeon_sites.values().filter(func(at): return not travel.way_to(at).is_empty())
	site.sort_custom(func(a, b): return travel.way_to(a).areas.size() < travel.way_to(b).areas.size())
	main._zoom_out_to_world_map()
	tm.point_at(site[0])
	key(KEY_ENTER)
	await wait()
	went = await walk(9000)
	check("to a dungeon it goes right onto the stairs", main._world_player_pos == site[0] and main._is_stairs_cell(main._map_data[here().x][here().y]) and said("Enter で中へ入る"), str(went.lands))
	var friends = get_nodes_in_group("allies").filter(func(one): return not one.is_queued_for_deletion())
	check("the companion has come along", friends.size() == 1 and friends[0].position.distance_to(player.position) < 32 * 12, str(friends.map(func(one): return (one.position - player.position) / 32)))
	travel.goal = home
	await wait(4)
	main.take_stairs(main._map_data[here().x][here().y])
	await rest()
	key(KEY_M, true)
	check("inside it one does not travel", main.current_floor == 1 and not travel.walking and said("地上に出てから"))
	main._change_floor(0, main._current_branch, true)
	await rest()

	# --- the ground at a border
	var beside = main._world_player_pos
	var over = travel.RING.filter(func(step): return main.countryside().is_passable(beside + step))[0]
	var ground = travel._inland(beside + over)
	check("the middle of the next land is open ground", not ground.grid.is_point_solid(ground.middle))
	travel._next = {}

	# --- a way that is closed
	var from: Vector2i = main._world_player_pos
	var next = travel.way_to(home).areas[0] - from
	calm()
	for i in SIZE:
		var edge = Vector2i(SIZE - 1 if next.x > 0 else 0, i) if next.x != 0 else Vector2i(i, SIZE - 1 if next.y > 0 else 0)
		main._map_data[edge.x][edge.y] = MapDefinitions.CellType.WALL
	main._setup_pathfinding()
	await rest()
	key(KEY_M, true)
	await wait(2)
	var others = travel.RING.filter(func(step): return step != next and main.countryside().is_passable(from + step))
	check("where the border is closed it goes round", (travel.walking and travel._leg_step != next) if not others.is_empty() else not travel.walking, "%s %s %s" % [others, next, travel._leg_step])
	main._cancel_active_auto_movement()
	await rest()
	if here().x < 3 or here().y < 3 or here().x > SIZE - 4 or here().y > SIZE - 4: player.position = Vector2(SIZE / 2, SIZE / 2) * 32
	for x in range(here().x - 2, here().x + 3): for y in range(here().y - 2, here().y + 3):
		if maxi(absi(x - here().x), absi(y - here().y)) == 2: main._map_data[x][y] = MapDefinitions.CellType.WALL
	main._setup_pathfinding()
	calm()
	key(KEY_M, true)
	await wait(3)
	check("walled in it says so", not travel.walking and said("ふさがって"), "walking %s at %s of %s: %s" % [travel.walking, here(), main._world_player_pos, root.get_node("LogUI").log_history.slice(-3).map(func(line): return line.raw)])

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
