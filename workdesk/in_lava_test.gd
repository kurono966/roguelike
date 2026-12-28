extends "res://workdesk/staffs_test.gd"

# Whoever falls into lava stays in it until they walk out, and burns for every
# turn that ends with them inside: the player, foes and friends alike.

const InLava = preload("res://world/in_lava.gd")
const Conditions = preload("res://actors/conditions.gd")
const Scoop = preload("res://world/terrain_scoop.gd")
const C = MapDefinitions.CellType
const R = Vector2i.RIGHT
const POOL = Vector2i(26, 20) # the middle of a pool five tiles wide

func ground(at: Vector2i) -> int: return main._map_data[at.x][at.y]
func lay(at: Vector2i, what: int):
	main._map_data[at.x][at.y] = what
	main.map_controller.update_pathfinding_tile(at)
func pool(middle := POOL, half := 2):
	for x in range(-half, half + 1): for y in range(-half, half + 1): lay(middle + Vector2i(x, y), C.LAVA)
	main._calculate_fov()
func fresh():
	hall(); wear([])
	player.hp = 400; player.max_hp = 400; player.bonus_action_available = false
	main._cancel_active_auto_movement()
	main._current_game_state = 0; main._is_processing_action = false
func put(who, at: Vector2i): who.position = Vector2(at) * 32
func step(way: Vector2i) -> bool:
	player.is_moving = false
	main._current_game_state = 0; main._is_processing_action = false
	var moved = await main._try_move_character(player, Vector2(way))
	if moved: await main._end_player_turn(main._floor_epoch, "move")
	player.is_moving = false
	return moved
func conditions(who) -> Array: return (Conditions.list(player, main) if who == player else Conditions.of_creature(who, main)).filter(func(c): return c.id == "lava")

func run():
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 8: await process_frame
	main.set_process(false)
	player = main.player
	Engine.time_scale = 30.0
	preload("res://actors/enemy/epithets.gd").chance = 0.0
	player.exp_to_next_level = 1 << 40
	root.get_node("GameState").player_class = 1
	seed(17)
	await foes()
	await stuck_foes()
	await untouched()
	await you()
	await your_ways()
	await together()
	await whose_doing()
	await kept()
	words()
	dying() # last: the death screen stops the game
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)

func foes():
	fresh()
	lay(HERE + R * 2, C.LAVA)
	var e = foe(HERE + R, "goblin", 100)
	main._current_game_state = 0
	player.strength = 30
	await TerrainTactics.shove(main, R)
	for i in 3: await process_frame
	check("pushed in, it stays in", cell(e) == HERE + R * 2 and ground(cell(e)) == C.LAVA, str(cell(e)))
	check("the fall takes two fifths and sets it alight", e.hp == 60 and e.status_effects.has("burn"), str(e.hp))
	check("it stands in it up to the knees", e.has_node("LavaSkin"))
	check("it shows", conditions(e).size() == 1 and "20" in conditions(e)[0].short, str(conditions(e)))
	await wait_turn()
	check("its next turn is spent getting out", ground(cell(e)) != C.LAVA and maxi(absi(cell(e).x - HERE.x - 2), absi(cell(e).y - HERE.y)) == 1, str(cell(e)))
	check("which spares it the lava, not the burning", e.hp < 60 and e.hp >= 56, str(e.hp))
	check("and it is free of it", conditions(e).is_empty() and not e.has_node("LavaSkin") and not e.has_meta(InLava.FRESH) and not e.has_meta(InLava.MARK))
	var was = cell(e)
	check("it does not go back in by itself", not await main._try_move_character(e, Vector2(HERE + R * 2 - was)) and cell(e) == was)

	fresh(); pool()
	e = foe(POOL, "goblin", 100)
	InLava.sink(main, e)
	await wait_turn()
	check("from the middle it wades on through the lava", ground(cell(e)) == C.LAVA and cell(e) != POOL, str(cell(e)))
	check("every turn in there costs a fifth", e.hp <= 80 and e.hp >= 78, str(e.hp))
	await wait_turn()
	check("still in, burnt again", ground(cell(e)) == C.LAVA and e.hp <= 60 and e.hp >= 54, str(e.hp))
	await wait_turn()
	check("three steps and it is out", ground(cell(e)) != C.LAVA, str(cell(e)))

	fresh(); pool()
	e = foe(POOL + R * 2, "goblin", 100)
	await TerrainTactics.push(main, e, Vector2i.LEFT, 3, player, 0)
	check("shoved from lava to lava: one tile, no second fall", cell(e) == POOL + R and e.hp == 100, "%s %d" % [cell(e), e.hp])

func stuck_foes():
	fresh(); pool()
	var e = foe(POOL + R * 2, "goblin", 100)
	e.status_effects["paralyze"] = {"duration": 4}
	InLava.sink(main, e)
	await wait_turn()
	await wait_turn()
	check("one that cannot move burns where it is", cell(e) == POOL + R * 2 and e.hp <= 60 and e.hp > 40, str(e.hp))

	# Boxed in, it makes the best of it.
	fresh()
	lay(HERE + R, C.LAVA)
	for x in range(0, 3): for y in range(-1, 2):
		if HERE + Vector2i(x, y) != HERE and Vector2i(x, y) != R: lay(HERE + Vector2i(x, y), C.WALL)
	e = foe(HERE + R, "goblin", 1000)
	e.hit_rate = 5.0; e.attack_power = 30
	var hp = player.hp
	await wait_turn()
	check("with no way out it fights on from in there", cell(e) == HERE + R and player.hp < hp and e.hp <= 800, "%s %d %d" % [cell(e), player.hp, e.hp])

	fresh(); pool()
	e = foe(POOL + R * 2, "goblin", 100)
	for y in range(-1, 2): foe(POOL + Vector2i(3, y), "goblin", 100).status_effects["paralyze"] = {"duration": 9}
	check("others in the way: round them, or through the lava", InLava.way_out(main, e, HERE).size() == 2, str(InLava.way_out(main, e, HERE)))

func untouched():
	fresh(); pool()
	var crab = foe(POOL + R * 2, "goblin", 100)
	crab.fire_immune = true
	TerrainTactics.land(main, crab, cell(crab), Vector2i.LEFT)
	check("what fire cannot hurt is not hurt", crab.hp == 100 and not crab.status_effects.has("burn") and "炎が効かない" in conditions(crab)[0].short, str(crab.hp))
	await wait_turn()
	check("not by staying either", crab.hp == 100, str(crab.hp))
	fresh(); pool()
	put(player, POOL + R * 3)
	crab = foe(POOL + R * 2, "goblin", 100)
	crab.fire_immune = true; crab.hit_rate = 5.0; crab.attack_power = 40
	var hp = player.hp
	await wait_turn()
	check("and it strikes at you from in there", player.hp < hp and cell(crab) == POOL + R * 2, "%d %s" % [player.hp, cell(crab)])
	fresh(); pool()
	var bat = foe(POOL, "goblin", 100)
	bat.is_flying = true
	TerrainTactics.land(main, bat, POOL, R)
	InLava.tick(main)
	check("nobody that flies is in it", bat.hp == 100 and conditions(bat).is_empty())
	fresh()
	lay(HERE + R * 2, C.LAVA)
	var keeper = main.campaign._spawn("seal_warden_0", HERE + R)
	check("the keepers still dig in at the edge", TerrainTactics.plan_push(main, keeper, R, 3).landing == HERE + R)
	keeper.free()
	for id in ["seal_warden_0", "goblin"]:
		fresh()
		var e = main.campaign._spawn(id, HERE + R * 3)
		e.max_hp = 900; e.hp = 900
		var still = id != "goblin"
		player.scooped = {"kind": Scoop.LAVA}
		Scoop._lay(main, {"kind": Scoop.LAVA}, cell(e))
		Scoop._hit(main, Scoop.LAVA, cell(e), e, 10)
		check("lava thrown under %s %s" % [id, "sets around it" if still else "holds it"], (ground(cell(e)) == C.LAVA) != still and cell(e) == HERE + R * 3 and InLava.holds(main, e) != still)
		player.scooped = {}

func you():
	fresh(); pool()
	put(player, POOL + R * 3)
	await TerrainTactics.push(main, player, Vector2i.LEFT, 1, null, 0)
	check("you stay in it too", cell(player) == POOL + R * 2 and InLava.holds(main, player))
	check("a quarter for the fall", player.hp == 300 and player.status_effects.has("burn"), str(player.hp))
	check("it is among your conditions", conditions(player).size() == 1 and "60" in conditions(player)[0].short, str(conditions(player)))
	InLava.tick(main)
	check("no second burn before you have had a turn", player.hp == 300, str(player.hp))
	await wait_turn()
	check("waiting in there: 15% and the burning", player.hp <= 240 and player.hp >= 237, str(player.hp))
	var hp = player.hp
	check("you can move on inside", await step(Vector2i.LEFT) and cell(player) == POOL + R)
	check("which burns as well", player.hp <= hp - 60, "%d %d" % [hp, player.hp])
	await step(R)
	hp = player.hp
	check("and out you walk", await step(R) and cell(player) == POOL + R * 3 and conditions(player).is_empty())
	check("only the flames go on", player.hp < hp and player.hp >= hp - 3, "%d %d" % [hp, player.hp])
	for i in 4: await wait_turn()
	hp = player.hp
	await wait_turn()
	check("until they are out", player.hp >= hp and not player.status_effects.has("burn"), "%d %d" % [hp, player.hp])
	check("back in on foot: no", not await step(Vector2i.LEFT) and cell(player) == POOL + R * 3)

	# The burn is for turns that end in there, whoever was held.
	fresh(); pool()
	put(player, POOL + R * 2)
	player.status_effects["paralysis"] = {"duration": 2}
	InLava.sink(main, player)
	main._current_game_state = 0
	await main.turn_manager.start_player_turn()
	check("stunned in there you burn", player.hp <= 340 and cell(player) == POOL + R * 2, str(player.hp))

func your_ways():
	fresh(); pool()
	put(player, POOL)
	main._setup_pathfinding()
	var far = POOL + Vector2i(9, 3)
	var path = main._get_click_move_path(POOL, far)
	var wet = path.filter(func(at): return ground(Vector2i(at)) == C.LAVA)
	var whole = range(1, path.size()).all(func(i): return maxi(absi(path[i].x - path[i - 1].x), absi(path[i].y - path[i - 1].y)) == 1)
	check("a click leads out by the shortest way and then there", path.size() > 5 and path[0] == POOL and path.back() == far and wet.size() == 3 and whole, str(path))
	put(player, POOL + R * 2)
	var e = foe(POOL + R * 3, "goblin", 100)
	check("a click on the foe beside you is a blow", main._get_click_move_path(cell(player), cell(e)) == [cell(player), cell(e)])
	e.free()
	check("the lava itself is no goal", not main._can_click_move_to(POOL, false))
	for ask in [main._start_auto_explore, main._start_rest, main._start_auto_move_to_stairs]:
		main._current_game_state = 0; main._is_processing_action = false
		ask.call()
		check("not from in there: %s" % ask.get_method(), not main._is_auto_exploring and not main._is_resting and not main._is_path_following)
	put(player, HERE)
	check("on land nothing keeps you from it", InLava.refusal(main, "x") == "")
	# Running: out of it in one go, never on through it.
	put(player, POOL + R * 2)
	player.is_moving = false
	main._auto_move_cooldown = 0.0
	main._start_auto_move(Vector2.RIGHT)
	for i in 12: await process_frame
	check("a run starts by getting out", cell(player).x >= POOL.x + 3, str(cell(player)))
	main._cancel_active_auto_movement()
	fresh(); pool()
	put(player, POOL + R * 2)
	player.is_moving = false
	main._auto_move_cooldown = 0.0
	main._start_auto_move(Vector2.LEFT)
	for i in 12: await process_frame
	check("but does not run on through it", cell(player) == POOL + R and not main._is_auto_moving, str(cell(player)))
	main._cancel_active_auto_movement()

func together():
	# They come for you where you can be got at.
	fresh(); pool()
	put(player, POOL + R * 2)
	var e = foe(POOL + Vector2i(8, 1), "goblin", 100)
	e.last_known_player_pos = cell(player)
	for i in 5:
		player.hp = 400
		await wait_turn()
	check("foes come to the shore, not in", maxi(absi(cell(e).x - cell(player).x), absi(cell(e).y - cell(player).y)) == 1 and ground(cell(e)) != C.LAVA, str(cell(e)))

	# A friend on the way out makes room.
	fresh(); pool()
	put(player, POOL + R * 2)
	var friend = foe(POOL + R * 3, "goblin", 100)
	friend.remove_from_group("enemies"); friend.add_to_group("allies")
	check("a friend makes room", await step(R) and cell(player) == POOL + R * 3 and ground(cell(friend)) != C.LAVA and cell(friend) != cell(player), "%s %s" % [cell(player), cell(friend)])
	friend.hp = 100
	TerrainTactics.land(main, friend, cell(friend))
	put(friend, POOL + R * 2)
	TerrainTactics.land(main, friend, POOL + R * 2)
	check("friends fall in alike", friend.hp == 60, str(friend.hp))
	put(player, POOL + R * 5)
	await wait_turn()
	check("and get out alike", ground(cell(friend)) != C.LAVA, str(cell(friend)))

	# Changing places from in there.
	fresh(); pool()
	put(player, POOL + R * 2)
	e = foe(POOL + R * 4, "goblin", 100)
	await main.PlaceSwap.perform(main, {}, cell(e))
	check("you can put a foe there instead of you", cell(player) == POOL + R * 4 and cell(e) == POOL + R * 2 and e.hp == 60, "%s %s %d" % [cell(player), cell(e), e.hp])

func whose_doing():
	fresh(); pool()
	var e = foe(POOL + R * 3, "goblin", 100)
	e.exp_reward = 7
	await TerrainTactics.push(main, e, Vector2i.LEFT, 1, player, 0)
	e.hp = 5
	e.status_effects.clear(); e.status_effects["paralyze"] = {"duration": 5}
	var before = player.exp
	await wait_turn()
	check("what you pushed in and the lava kills is yours", (not is_instance_valid(e) or e.is_queued_for_deletion()) and player.exp - before == 7, str(player.exp - before))
	fresh(); pool()
	e = foe(POOL + R * 2, "goblin", 100)
	e.exp_reward = 7
	e.hp = 5
	e.status_effects["paralyze"] = {"duration": 5}
	before = player.exp
	await wait_turn()
	check("what got in by itself is not", (not is_instance_valid(e) or e.is_queued_for_deletion()) and player.exp == before, str(player.exp - before))

func kept():
	fresh(); pool()
	var e = foe(POOL + R * 2, "goblin", 100)
	var data = root.get_node("SaveManager")._serialize_enemy(e)
	e.free()
	main._deserialize_enemy(data)
	var back = get_nodes_in_group("enemies").filter(func(one): return not one.is_queued_for_deletion())
	main._settle_into_area()
	await process_frame
	check("saved in lava, there again after loading", back.size() == 1 and back[0].has_node("LavaSkin") and cell(back[0]) == POOL + R * 2 and InLava.holds(main, back[0]))
	await wait_turn()
	check("and out of it next", ground(cell(back[0])) != C.LAVA)
	fresh(); pool()
	put(player, POOL)
	InLava.dress(main, player)
	main._change_floor(3, 0)
	for i in 3: await process_frame
	check("none of it comes along to another floor", not player.has_node("LavaSkin"))

func dying():
	fresh(); pool()
	put(player, POOL + R * 2)
	player.hp = 5
	InLava.tick(main)
	check("dying of it is put down to it", player.hp <= 0 and player.last_damage_cause == "溶岩", player.last_damage_cause)

func words():
	var tip = FileAccess.get_file_as_string("res://world/main.gd")
	check("the tile says so", "動いて陸に上がるまで、中にいるターンごとに" in tip)
	check("so does the help", "溶岩に落ちると、自分で動いて陸に上がるまで" in FileAccess.get_file_as_string("res://ui/help_ui.gd"))
