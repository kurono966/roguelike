extends SceneTree

# The rune, the whirl and the return: what goes off some turns after it is set.

const C = MapDefinitions.CellType
const HERE = Vector2i(20, 20)

var fails := 0
var main
var campaign
var arts
var player

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func hall():
	for group in ["enemies", "npcs", "items", "strike_effects"]: for node in get_nodes_in_group(group): node.free()
	main._traps.clear(); main._burning_grass.clear(); main._frozen_tiles.clear(); main._liquid_state.clear()
	main.terrain_features.clear_all()
	campaign.warning_cells.clear()
	arts.clear()
	main._current_branch = 0
	main.current_floor = 2
	main._turn_count = 1
	for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT: main._map_data[x][y] = C.FLOOR if x > 5 and x < 44 and y > 5 and y < 44 else C.WALL
	player.position = Vector2(HERE) * 32
	player.hp = player.max_hp
	player.mp = player.max_mp
	player.status_effects.clear()
	player.skill_cooldowns.clear()
	main._current_game_state = main.TurnPhase.PLAYER_TURN
	main._setup_pathfinding()
	main._calculate_fov()

# A foe that stays where it is put.
func foe(cell: Vector2i, id := "goblin"):
	var enemy = campaign._spawn(id, cell)
	enemy.status_effects["paralyze"] = {"duration": 99}
	enemy.max_hp = 60; enemy.hp = 60
	main._calculate_fov()
	return enemy

func at(entity) -> Vector2i: return main.tile_map.local_to_map(entity.position)
func pass_turn(): await main._end_player_turn(main._floor_epoch, "wait")
func aim(id: String, cell: Vector2i):
	player.use_skill(id)
	await main._execute_skill(Vector2(cell) * 32 + Vector2(16, 16))
func effects(kind: String) -> int: return get_nodes_in_group("strike_effects").filter(func(e): return e.kind == kind).size()

func run():
	seed(5)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 10: await process_frame
	main.set_process(false)
	campaign = main.campaign
	arts = campaign.arts
	player = main.player
	player.exp_to_next_level = 1 << 40
	player.dexterity = 5; player.intelligence = 10
	player.max_hp = 500; player.max_mp = 100
	for id in ["rune_mark", "pull_vortex", "recall"]: if not player.known_skills.has(id): player.known_skills.append(id)

	# --- the rune
	hall()
	var target = foe(HERE + Vector2i(4, 0))
	var beside = foe(HERE + Vector2i(5, 1))
	var outside = foe(HERE + Vector2i(6, 0))
	await aim("rune_mark", HERE + Vector2i(4, 0))
	check("the rune is set for its price and hurts nobody yet", arts.find("rune_mark") != null and player.mp == 94 and target.hp == 60, str(player.mp))
	check("it says two actions are left", arts.find("rune_mark").turns == 2)
	check("the turn is over and it is the player's again", main._current_game_state == main.TurnPhase.PLAYER_TURN and not main.target_manager.is_active())
	var mp = player.mp
	await aim("rune_mark", HERE + Vector2i(2, 0))
	check("only one at a time, and trying costs nothing", arts.pending.size() == 1 and player.mp == mp and arts.pending[0].turns == 2 and main._current_game_state == main.TurnPhase.PLAYER_TURN)
	main.target_manager.cancel_targeting()
	await pass_turn()
	check("after one action, one is left", arts.find("rune_mark") != null and arts.find("rune_mark").turns == 1 and target.hp == 60)
	await pass_turn()
	var dealt = 60 - target.hp
	check("after the second it bursts on its nine tiles and no further", arts.pending.is_empty() and dealt in [50, 100] and beside.hp == 60 - dealt and outside.hp == 60, "%d %d %d" % [target.hp, beside.hp, outside.hp])
	check("and is seen", effects("rune") == 1)

	hall()
	await aim("rune_mark", HERE)
	await pass_turn()
	await pass_turn()
	check("it spares nobody, not even who set it", player.hp < player.max_hp)

	hall()
	main._map_data[HERE.x + 3][HERE.y] = C.GRASS
	await aim("rune_mark", HERE + Vector2i(4, 0))
	await pass_turn()
	await pass_turn()
	check("grass under it burns", main._burning_grass.has(HERE + Vector2i(3, 0)))

	# Somebody chasing the player runs into it.
	hall()
	var hunter = campaign._spawn("goblin", HERE + Vector2i(5, 0))
	hunter.max_hp = 200; hunter.hp = 200
	main._calculate_fov()
	await aim("rune_mark", HERE + Vector2i(2, 0))
	await pass_turn(); await pass_turn()
	check("a pursuer walks onto it", hunter.hp < 200, str(at(hunter)))

	# --- where they can be set
	hall()
	main._map_data[HERE.x + 2][HERE.y] = C.WALL
	main._calculate_fov()
	var rune = SkillDatabase.get_skill_by_id("rune_mark")
	check("not in a wall, out of sight or too far", arts.refusal(rune, HERE + Vector2i(2, 0)) != "" and arts.refusal(rune, HERE + Vector2i(4, 0)) != "" and arts.refusal(rune, HERE + Vector2i(0, 8)) != "" and arts.refusal(rune, HERE + Vector2i(0, 4)) == "")

	# --- the whirl
	hall()
	var middle = HERE + Vector2i(4, 0)
	var crowd = [foe(middle + Vector2i(2, 0)), foe(middle + Vector2i(-2, -2)), foe(middle + Vector2i(0, 2)), foe(middle + Vector2i(1, -2))]
	var away = foe(middle + Vector2i(3, 0))
	player.mp = 50
	await aim("pull_vortex", middle)
	check("the whirl waits for one more action", at(crowd[0]) == middle + Vector2i(2, 0) and player.mp in [46, 47], str([at(crowd[0]), player.mp])) # a point may come back by itself
	await pass_turn()
	var spots = crowd.map(at)
	check("then draws everyone within two tiles in", spots.has(middle) and spots.all(func(cell): return maxi(absi(cell.x - middle.x), absi(cell.y - middle.y)) <= 1), str(spots))
	check("one to a tile, unhurt", spots.all(func(cell): return spots.count(cell) == 1) and crowd.all(func(e): return e.hp == 60))
	check("whoever is further off stays", at(away) == middle + Vector2i(3, 0))
	check("the whirl is seen", effects("vortex") == 1)

	hall()
	main._map_data[middle.x][middle.y] = C.PIT
	crowd = [foe(middle + Vector2i(2, 0)), foe(middle + Vector2i(-1, 1)), foe(middle + Vector2i(0, -2))]
	var heavy = foe(middle + Vector2i(1, 2)); heavy.max_hp = arts.pull_limit() + 1
	var flyer = foe(middle + Vector2i(-2, 0)); flyer.is_flying = true
	var tree = foe(middle + Vector2i(2, 2)); tree.status_effects["rooted"] = {"duration": 9}
	await aim("pull_vortex", middle)
	await pass_turn()
	check("over a pit it swallows them one after another", crowd.all(func(e): return not is_instance_valid(e) or e.is_queued_for_deletion()))
	check("but not the heavy, the rooted or those that fly", at(heavy) == middle + Vector2i(1, 2) and at(tree) == middle + Vector2i(2, 2) and at(flyer) == middle and not flyer.is_queued_for_deletion(), str([at(heavy), at(tree), at(flyer)]))

	hall()
	main._map_data[middle.x][middle.y] = C.LAVA
	crowd = [foe(middle + Vector2i(2, 0)), foe(middle + Vector2i(2, 1))]
	await aim("pull_vortex", middle)
	await pass_turn()
	spots = crowd.map(at)
	check("into lava goes whoever comes first, and stays in", crowd[0].hp < 60 and spots[0] == middle and spots[1] != middle, str([spots, crowd.map(func(e): return e.hp)]))
	crowd[0].status_effects.clear(); crowd[0].hp = 60
	await pass_turn()
	check("until it walks out", at(crowd[0]) != middle, str(at(crowd[0])))

	hall()
	for y in range(15, 26): main._map_data[middle.x + 1][y] = C.WALL
	var behind = foe(middle + Vector2i(2, 0))
	await aim("pull_vortex", middle)
	await pass_turn()
	check("walls hold", at(behind) == middle + Vector2i(2, 0))

	hall()
	main._current_branch = 0
	var keeper = campaign._spawn("seal_warden_0", middle + Vector2i(1, 0))
	keeper.status_effects["paralyze"] = {"duration": 99}
	check("a seal keeper is not moved", arts.holds_fast(keeper))

	# Whirl and rune together: gathered first, then burst.
	hall()
	crowd = [foe(middle + Vector2i(2, 0)), foe(middle + Vector2i(0, 2)), foe(middle + Vector2i(2, 2))]
	await aim("rune_mark", middle)
	await aim("pull_vortex", middle)
	await pass_turn()
	check("the whirl brings them onto the rune before it bursts", arts.pending.is_empty() and crowd.all(func(e): return e.hp < 60), str(crowd.map(func(e): return e.hp)))

	# --- the return
	hall()
	player.hp = 300
	player.use_skill("recall")
	for i in 30: await process_frame
	check("the return is set where the player stands", arts.find("recall") != null and arts.find("recall").cell == HERE and arts.find("recall").turns == 3 and player.mp == 95)
	var there = HERE + Vector2i(5, 3)
	player.position = Vector2(there) * 32
	await pass_turn(); await pass_turn()
	check("not before its time", at(player) == there and arts.find("recall").turns == 1)
	player.hp = 200
	await pass_turn()
	check("three actions later the player is back, wounds and all", at(player) == HERE and player.hp <= 210 and arts.pending.is_empty(), "%s %d" % [at(player), player.hp])
	check("the return is seen", effects("recall") == 1)
	mp = player.mp
	player.use_skill("recall")
	check("and needs a rest before the next", arts.pending.is_empty() and player.mp == mp and player.skill_cooldowns.get("recall", 0) > 0)

	# On foot, the way it is played: three steps out and back again.
	hall()
	player.use_skill("recall")
	for i in 30: await process_frame
	for i in 3:
		if i == 2: check("two steps out", at(player) == HERE + Vector2i(2, 0), str(at(player)))
		await main._try_move_character(player, Vector2(1, 0))
		await main._end_player_turn(main._floor_epoch)
		for k in 20: await process_frame
	for i in 40: await process_frame
	check("the third step ends where it began, sprite and all", at(player) == HERE and not player.is_moving and player.get_node("Sprite2D").position.is_equal_approx(player.sprite_offset if "sprite_offset" in player else Vector2(16, 16)), "%s %s" % [at(player), player.get_node("Sprite2D").position])
	check("and the next move is the player's", main._current_game_state == main.TurnPhase.PLAYER_TURN)

	hall()
	arts.cast(SkillDatabase.get_skill_by_id("recall"), HERE)
	arts.pending[0].turns = 1; arts.pending[0].fresh = false
	var squatter = foe(HERE + Vector2i(1, 0)); squatter.position = Vector2(HERE) * 32
	player.position = Vector2(there) * 32
	await pass_turn()
	check("beside it when somebody stands there", at(player) != HERE and (at(player) - HERE).length() < 1.5, str(at(player)))

	hall()
	arts.cast(SkillDatabase.get_skill_by_id("recall"), HERE)
	arts.pending[0].turns = 1; arts.pending[0].fresh = false
	player.position = Vector2(there) * 32
	player.status_effects["rooted"] = {"duration": 5}
	await pass_turn()
	check("roots hold the player", at(player) == there and arts.pending.is_empty())

	# Bait: back home before the rune goes off underfoot.
	hall()
	player.use_skill("recall")
	for i in 30: await process_frame
	player.position = Vector2(HERE + Vector2i(4, 0)) * 32
	await aim("rune_mark", HERE + Vector2i(4, 0))
	await pass_turn(); await pass_turn()
	check("taken back before the rune bursts", at(player) == HERE and player.hp == player.max_hp and effects("rune") == 1 and arts.pending.is_empty(), "%s %d" % [at(player), player.hp])

	# --- saves and other floors
	hall()
	await aim("rune_mark", HERE + Vector2i(3, 0))
	await pass_turn()
	var saved = campaign.serialize()
	arts.clear()
	campaign.restore(saved)
	check("a save keeps it, with the turns left", arts.pending.size() == 1 and arts.pending[0].id == "rune_mark" and arts.pending[0].turns == 1 and arts.pending[0].cell == HERE + Vector2i(3, 0))
	saved.arts = [{"id": "nonsense", "cell": HERE}, "x", {"id": "recall"}]
	campaign.restore(saved)
	check("a broken one is left out", arts.pending.is_empty())
	saved.erase("arts")
	campaign.restore(saved)
	check("an older save has none", arts.pending.is_empty())
	arts.cast(rune, HERE + Vector2i(3, 0))
	main._change_floor(3, 0)
	for i in 5: await process_frame
	check("they do not follow to another floor", arts.pending.is_empty())

	# --- learning
	player.base_known_skills.clear()
	player.level = 4; player.strength = 1; player.dexterity = 5; player.intelligence = 5
	for color in ["red", "blue", "yellow", "purple"]: player.connector_affinity[color] = 0
	player.connector_affinity.yellow = 1; player.connector_affinity.purple = 1
	player._check_skill_learning(false)
	check("the whirl is learnt by a bit of both", Array(player.base_known_skills) == ["blank_shot", "pull_vortex"], str(player.base_known_skills)) # the shot asks for less of the same
	player.dexterity = 8; player.connector_affinity.blue = 1
	player._check_skill_learning(false)
	check("the return by skill of hand", player.base_known_skills.has("recall") and not player.base_known_skills.has("rune_mark"))
	player.intelligence = 10; player.connector_affinity.red = 1
	player._check_skill_learning(false)
	check("the rune by wits", player.base_known_skills.has("rune_mark"))
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)
