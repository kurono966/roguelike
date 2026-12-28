extends "res://workdesk/delayed_arts_test.gd"

# 位置替え and 地形すくい: trading places, and carrying ground about.

const Scoop = preload("res://world/terrain_scoop.gd")
const Swap = preload("res://world/place_swap.gd")
const Conditions = preload("res://actors/conditions.gd")
const SkillPath = preload("res://skills/skill_path.gd")

const EAST = HERE + Vector2i(1, 0)
const FAR = HERE + Vector2i(3, 0)

func ground(cell: Vector2i) -> int: return main._map_data[cell.x][cell.y]
func lay(cell: Vector2i, what: int):
	main._map_data[cell.x][cell.y] = what
	main._setup_pathfinding(); main._calculate_fov()
func ready_again():
	# What the hall leaves lying from the place it is laid over.
	main.world_objects.clear_all()
	main.corpse_manager.clear_all()
	for group in ["torches", "allies"]: for node in get_nodes_in_group(group): node.free()
	for tiles in [main._hazards, main._poison_gas_tiles, main._steam_tiles, main._jammed_doors, main._fallen_items]: tiles.clear()
	player.skill_cooldowns.clear()
	player.mp = player.max_mp
	player.turn_counter = 0 # no MP comes back by itself on the first turn
	player.scooped = ""
func throw(kind: String, cell: Vector2i):
	player.scooped = kind
	await aim(Scoop.ID, cell)
func idle() -> bool: return main._current_game_state == main.TurnPhase.PLAYER_TURN and not main.target_manager.is_active()
func log_text() -> String:
	var log_ui = root.get_node_or_null("LogUI")
	return str(log_ui.log_history) if log_ui and "log_history" in log_ui else ""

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
	for id in [Swap.ID, Scoop.ID, "rune_mark"]: if not player.known_skills.has(id): player.known_skills.append(id)
	await swapping()
	await scooping()
	await throwing()
	await meeting()
	await keeping()
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)

func grass_in_the_face():
	hall(); ready_again()
	var enemy = foe(FAR)
	enemy.status_effects.clear()
	enemy.attack_power = 0
	var sees = func(): return main.turn_manager.can_actor_see(enemy, player)
	var left = func(who): return Conditions.of_creature(who, main).filter(func(c): return c.id == "blind").map(func(c): return c.turns)
	check("the foe sees the player at first", sees.call())
	player.scooped = Scoop.GRASS
	var skill = Scoop.stage(player, player.SkillDatabase.get_skill_by_id(Scoop.ID))
	player.mp = player.max_mp
	await Scoop.perform(main, skill, FAR)
	check("grass in the face hurts nobody but takes their sight", enemy.hp == 60 and not sees.call(), str(enemy.status_effects))
	check("for three of their turns", left.call(enemy) == [3], str(left.call(enemy)))
	check("it does not grow there, and the player keeps them in view", ground(FAR) == C.FLOOR and main._can_player_recognize_entity(enemy))
	check("and is spent", Scoop.held(player) == "")
	var blind_turns = 0
	for i in 6:
		enemy.process_turn_effects()
		if not sees.call(): blind_turns += 1
	check("three turns it is, no more", blind_turns == 3 and sees.call(), str(blind_turns))
	for i in 2:
		player.scooped = Scoop.GRASS
		await Scoop.perform(main, skill, FAR)
		if i == 0: enemy.process_turn_effects()
	check("another handful starts the count anew", left.call(enemy) == [3], str(left.call(enemy)))

	# Whatever they stand on, as long as they can be seen.
	hall(); ready_again()
	var near = HERE + Vector2i(1, 1)
	enemy = foe(near)
	lay(near, C.GRASS)
	check("empty hands throw nothing", Scoop.refusal(main, skill, near) != "")
	player.scooped = Scoop.GRASS
	check("somebody in the grass can be thrown at", Scoop.refusal(main, skill, near) == "")
	lay(near, C.PLANK_FLOOR)
	check("or on planks", Scoop.refusal(main, skill, near) == "")
	enemy.free()
	check("but it cannot be laid there", Scoop.refusal(main, skill, near) != "")

	hall(); ready_again()
	enemy = foe(FAR, "furnace_guardian")
	player.scooped = Scoop.GRASS
	await Scoop.perform(main, skill, FAR)
	check("the guardian does not mind", not enemy.status_effects.has("blind") and ground(FAR) == C.FLOOR, str(enemy.status_effects))

	# In play: it comes for the place it was struck from, and the player is not there.
	hall(); ready_again()
	enemy = foe(HERE + Vector2i(4, 0))
	enemy.status_effects.clear()
	await throw(Scoop.GRASS, HERE + Vector2i(4, 0))
	check("the throw costs no MP and ends the turn", player.mp == player.max_mp and idle(), str(player.mp))
	check("and one of the three is gone", left.call(enemy) == [2], str(left.call(enemy)))

func swapping():
	hall(); ready_again()
	var enemy = foe(FAR)
	await aim(Swap.ID, FAR)
	check("the two trade places", at(player) == FAR and at(enemy) == HERE, "%s %s" % [at(player), at(enemy)])
	check("for its price, with a rest after it", player.mp == 96 and player.skill_cooldowns.get(Swap.ID, 0) > 0, "%d %s" % [player.mp, player.skill_cooldowns])
	check("the turn is over and it is the player's again", idle())
	check("it is seen", effects("swap") == 1)
	check("it hurts nobody, and the other knows where the player is", enemy.hp == 60 and enemy.noticed_player)

	hall(); ready_again()
	enemy = foe(HERE + Vector2i(4, 0))
	await aim("rune_mark", HERE)
	await aim(Swap.ID, HERE + Vector2i(4, 0))
	await pass_turn()
	check("who is put on the player's rune takes it", enemy.hp < 60 and player.hp == player.max_hp, "%d %d" % [enemy.hp, player.hp])

	hall(); ready_again()
	player._base_can_swim = true
	lay(HERE, C.WATER)
	enemy = foe(FAR)
	enemy.can_swim = false
	enemy.status_effects.clear()
	await aim(Swap.ID, FAR)
	check("who cannot swim flounders where the player swam", at(enemy) == HERE or enemy.status_effects.has("floundering"), str(enemy.status_effects))
	player._base_can_swim = false

	hall(); ready_again()
	var refused = func(cell: Vector2i): return Swap.refusal(main, player.SkillDatabase.get_skill_by_id(Swap.ID), cell) != ""
	check("an empty tile, the player's own and one too far off are refused", refused.call(FAR) and refused.call(HERE) and refused.call(HERE + Vector2i(7, 0)))
	await aim(Swap.ID, FAR)
	check("trying costs nothing", player.mp == 100 and main._current_game_state == main.TurnPhase.PLAYER_TURN and at(player) == HERE)
	main.target_manager.cancel_targeting()
	enemy = foe(FAR)
	lay(FAR, C.LAVA)
	enemy.is_flying = true
	check("nor where the player could not stand", refused.call(FAR))
	lay(FAR, C.WATER)
	check("nor into deep water without knowing how to swim", refused.call(FAR))
	lay(FAR, C.FLOOR)
	check("but otherwise yes", not refused.call(FAR), Swap.refusal(main, player.SkillDatabase.get_skill_by_id(Swap.ID), FAR))
	enemy.status_effects["rooted"] = {"duration": 5}
	check("the rooted stay where they are", refused.call(FAR))
	enemy.status_effects.erase("rooted")
	lay(HERE + Vector2i(2, 0), C.WALL)
	check("and it needs sight", refused.call(FAR))
	hall(); ready_again()
	enemy = foe(HERE + Vector2i(3, 1))
	lay(HERE + Vector2i(3, 1), C.GRASS)
	if not main._can_player_recognize_entity(enemy): check("who hides in the grass is not given away", Swap.refusal(main, player.SkillDatabase.get_skill_by_id(Swap.ID), HERE + Vector2i(3, 1)) == "入れ替わる相手がいない。")
	var friend = foe(HERE + Vector2i(0, 3))
	friend.remove_from_group("enemies"); friend.add_to_group("allies")
	await aim(Swap.ID, HERE + Vector2i(0, 3))
	check("a companion can be fetched out of trouble", at(friend) == HERE and at(player) == HERE + Vector2i(0, 3), "%s %s" % [at(friend), at(player)])
	hall(); ready_again()
	var hidden = foe(FAR, "mimic")
	hidden.disguised = true
	check("a false thing is not given away", Swap.refusal(main, player.SkillDatabase.get_skill_by_id(Swap.ID), FAR) == "入れ替わる相手がいない。")
	hall(); ready_again()
	var guardian = foe(FAR, "furnace_guardian")
	check("the great ones do not budge", refused.call(FAR), guardian.enemy_id)

func scooping():
	for pair in [[C.LAVA, Scoop.LAVA], [C.WATER, Scoop.WATER], [C.ICE, Scoop.ICE], [C.GRASS, Scoop.GRASS]]:
		hall(); ready_again()
		lay(EAST, pair[0])
		await aim(Scoop.ID, EAST)
		check("%s is taken up and leaves a floor" % pair[1], Scoop.held(player) == pair[1] and ground(EAST) == C.FLOOR and player.mp == 97 and idle(), "%s %d %d" % [Scoop.held(player), ground(EAST), player.mp])
		check("which can be walked on", main._is_walkable(EAST) and not main._astar_grid.is_point_solid(EAST))
	for kind in ["oil", "shallow"]:
		hall(); ready_again()
		main.terrain_features.add(EAST, kind)
		await aim(Scoop.ID, EAST)
		check("%s is taken up" % kind, Scoop.held(player) == kind and main.terrain_features.kind_at(EAST) == "")
	hall(); ready_again()
	lay(EAST, C.GRASS)
	main._ignite_grass(EAST)
	await aim(Scoop.ID, EAST)
	check("fire is taken off the grass, which is spared", Scoop.held(player) == Scoop.FIRE and not main._burning_grass.has(EAST) and ground(EAST) == C.GRASS)
	hall(); ready_again()
	lay(HERE, C.GRASS)
	await aim(Scoop.ID, HERE)
	check("underfoot counts too", Scoop.held(player) == Scoop.GRASS and ground(HERE) == C.FLOOR)
	hall(); ready_again()
	for step in [Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, -1), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1)]: main._map_data[HERE.x + step.x][HERE.y + step.y] = C.VOLCANIC_ASH
	lay(EAST, C.LAVA)
	await aim(Scoop.ID, EAST)
	check("the ground beneath is like that around it", ground(EAST) == C.VOLCANIC_ASH, str(ground(EAST)))

	hall(); ready_again()
	for x in range(-1, 2): for y in range(-1, 2): if x != 0 or y != 0: main._map_data[HERE.x + x][HERE.y + y] = C.PIT
	player.use_skill(Scoop.ID)
	check("with nothing around there is nothing to aim at", not main.target_manager.is_active() and idle())
	hall(); ready_again()
	lay(HERE + Vector2i(2, 0), C.WATER)
	lay(HERE + Vector2i(-1, -1), C.WATER)
	player.gaze = Vector2i.ZERO
	player.use_skill(Scoop.ID)
	check("the cursor starts on what can be taken", main.target_manager.keyboard_target_grid == HERE + Vector2i(-1, -1), str(main.target_manager.keyboard_target_grid))
	check("a corner is within reach", not main.target_manager.is_target_out_of_range() and "水をすくう" in main.target_manager.range_label.text, main.target_manager.range_label.text)
	var preview = main.get_children().filter(func(node): return node.get_script() and node.get_script().resource_path.ends_with("action_preview.gd"))[0]
	preview.refresh()
	check("and is marked, what is two steps off is not", preview.marks == [HERE + Vector2i(-1, -1)], str(preview.marks))
	await main._execute_skill(Vector2(HERE + Vector2i(2, 0)) * 32 + Vector2(16, 16))
	check("two steps off it cannot be reached", Scoop.held(player) == "" and player.mp == 100 and ground(HERE + Vector2i(2, 0)) == C.WATER)
	main.target_manager.cancel_targeting()

func throwing():
	hall(); ready_again()
	var enemy = foe(FAR)
	enemy.weaknesses = []
	await throw(Scoop.LAVA, FAR)
	check("lava burns whoever it hits", enemy.hp < 60 and enemy.hp > 0 and enemy.status_effects.has("burn"), str(enemy.hp))
	check("they are in it until they walk out", at(enemy) == FAR and main.InLava.holds(main, enemy), str(at(enemy)))
	enemy.status_effects.clear(); enemy.hp = 60 # here every foe is stunned to begin with
	await main._end_player_turn(main._floor_epoch, "wait")
	check("which is what they do next", at(enemy) != FAR and not main.InLava.holds(main, enemy), str(at(enemy)))
	check("and the lava stays", ground(FAR) == C.LAVA and main._astar_grid.is_point_solid(FAR))
	check("throwing is free, takes the turn and empties the hands", player.mp == 100 and Scoop.held(player) == "" and idle(), str(player.mp))

	hall(); ready_again()
	enemy = foe(FAR)
	for x in range(-1, 2): for y in range(-1, 2): if x != 0 or y != 0: main._map_data[FAR.x + x][FAR.y + y] = C.WALL
	main._map_data[FAR.x - 1][FAR.y] = C.WATER
	lay(FAR, C.FLOOR)
	enemy.can_swim = false; enemy.weaknesses = []
	await throw(Scoop.LAVA, FAR)
	check("with no way out they stay in it", at(enemy) == FAR and ground(FAR) == C.LAVA and enemy.hp < 60 and enemy.hp > 0, "%s %d" % [at(enemy), ground(FAR)])

	hall(); ready_again()
	lay(FAR + Vector2i(0, 1), C.GRASS)
	await throw(Scoop.LAVA, FAR)
	check("lava lights the grass beside it", main._burning_grass.has(FAR + Vector2i(0, 1)))

	hall(); ready_again()
	enemy = foe(FAR)
	enemy.can_swim = false
	enemy.status_effects["burn"] = {"duration": 9, "damage": 1}
	player.scooped = Scoop.WATER
	var staged = Scoop.stage(player, player.SkillDatabase.get_skill_by_id(Scoop.ID))
	await Scoop.perform(main, staged, FAR)
	check("water puts them out and leaves them floundering", ground(FAR) == C.WATER and enemy.status_effects.has("floundering") and not enemy.status_effects.has("burn") and enemy.hp == 60, str(enemy.status_effects))
	hall(); ready_again()
	enemy = foe(FAR, "furnace_guardian")
	enemy.can_swim = false
	await throw(Scoop.WATER, FAR)
	check("the great ones keep their feet", not enemy.status_effects.has("floundering"))

	hall(); ready_again()
	enemy = foe(FAR)
	await throw(Scoop.FIRE, FAR)
	check("fire burns whoever it hits, and bare ground stays bare", enemy.hp < 60 and enemy.status_effects.has("burn") and not main._burning_grass.has(FAR) and ground(FAR) == C.FLOOR)
	hall(); ready_again()
	lay(FAR, C.GRASS)
	await throw(Scoop.FIRE, FAR)
	check("fire takes hold of grass", main._burning_grass.has(FAR))
	hall(); ready_again()
	await throw(Scoop.FIRE, FAR)
	check("it is not wasted on nothing", Scoop.held(player) == Scoop.FIRE and main._current_game_state == main.TurnPhase.PLAYER_TURN)
	main.target_manager.cancel_targeting()

	hall(); ready_again()
	enemy = foe(FAR)
	await throw(Scoop.ICE, FAR)
	check("ice strikes and stays as ice", enemy.hp < 60 and ground(FAR) == C.ICE)
	hall(); ready_again()
	await throw(Scoop.GRASS, FAR)
	check("grass is laid", ground(FAR) == C.GRASS)
	await grass_in_the_face()
	hall(); ready_again()
	await throw(Scoop.OIL, HERE + Vector2i(2, 1))
	check("oil is laid", main.terrain_features.is_oil(HERE + Vector2i(2, 1)))
	await throw(Scoop.SHALLOW, HERE + Vector2i(2, -1))
	check("shallows are laid", main.terrain_features.is_shallow(HERE + Vector2i(2, -1)))
	hall(); ready_again()
	enemy = foe(FAR)
	enemy.status_effects["burn"] = {"duration": 9, "damage": 1}
	await throw(Scoop.OIL, FAR)
	check("oil goes up under someone who burns", main._burning_grass.has(FAR))

	hall(); ready_again()
	player.scooped = Scoop.LAVA
	staged = Scoop.stage(player, player.SkillDatabase.get_skill_by_id(Scoop.ID))
	var no = func(cell: Vector2i): return Scoop.refusal(main, staged, cell) != ""
	for ground_kind in [C.WALL, C.STAIRS, C.STAIRS_UP, C.STAIRS_BLUE, C.DOOR_OPEN, C.DOOR_CLOSED, C.PIT, C.PLANK_FLOOR, C.TREE]:
		lay(FAR, ground_kind)
		check("ground %d is not covered" % ground_kind, no.call(FAR))
	lay(FAR, C.FLOOR)
	check("nor the player, nor what is too far", no.call(HERE) and no.call(HERE + Vector2i(5, 0)) and not no.call(HERE + Vector2i(4, 0)))

# One thing thrown onto another.
func meeting():
	hall(); ready_again()
	lay(FAR, C.LAVA)
	await throw(Scoop.WATER, FAR)
	check("water on lava: solid ground, and steam", ground(FAR) == C.FLOOR and main._steam_tiles.has(FAR) and main._is_walkable(FAR))
	main._steam_tiles.clear()
	hall(); ready_again()
	lay(FAR, C.WATER)
	await throw(Scoop.LAVA, FAR)
	check("lava on water: the same", ground(FAR) == C.FLOOR and main._steam_tiles.has(FAR))
	main._steam_tiles.clear()
	hall(); ready_again()
	lay(FAR, C.GRASS)
	main._ignite_grass(FAR)
	await throw(Scoop.WATER, FAR)
	check("water puts out a fire", not main._burning_grass.has(FAR) and ground(FAR) == C.WATER)
	hall(); ready_again()
	for x in 3: main.terrain_features.add(FAR + Vector2i(x, 0), "oil")
	await throw(Scoop.LAVA, FAR)
	check("lava on oil sets the slick ablaze", ground(FAR) == C.LAVA and not main._burning_grass.has(FAR) and (main._burning_grass.has(FAR + Vector2i(1, 0)) or not main.terrain_features.is_oil(FAR + Vector2i(1, 0))))
	hall(); ready_again()
	await throw(Scoop.ICE, FAR)
	await throw(Scoop.FIRE, FAR)
	check("fire melts laid ice to water", ground(FAR) == C.WATER and not main._frozen_tiles.has(FAR))

	hall(); ready_again()
	main.spawn_world_item(load("res://items/item_database.gd").get_item_by_id("potion"), Vector2(FAR) * 32)
	main.corpse_manager.clear_all()
	main.corpse_manager.add_corpse("goblin", "小鬼", Vector2(FAR) * 32)
	main._traps[FAR] = {"type": "poison", "is_revealed": true}
	var lying = get_nodes_in_group("items").filter(func(item): return FallenItems.grid_of(item) == FAR).size()
	await throw(Scoop.LAVA, FAR)
	check("things and bodies are washed aside, a trap is buried", lying == 1 and get_nodes_in_group("items").filter(func(item): return FallenItems.grid_of(item) == FAR).is_empty() and get_nodes_in_group("items").size() == 1 and main.corpse_manager.corpses.size() == 1 and main.corpse_manager.corpses[0].death_grid != FAR and not main._traps.has(FAR), str(lying))
	main.corpse_manager.clear_all()

# What is carried is shown, and kept.
func keeping():
	hall(); ready_again()
	var base = player.SkillDatabase.get_skill_by_id(Scoop.ID)
	check("empty hands: the skill as it is", Scoop.stage(player, base).name == "地形すくい" and Conditions.list(player, main).filter(func(c): return c.id == "scooped").is_empty())
	player.scooped = Scoop.LAVA
	check("full hands: it is the throwing", Scoop.stage(player, base).name == "溶岩を投げる" and Scoop.stage(player, base).mp_cost == 0 and base.mp_cost == 3)
	check("and it is in the list of conditions", Conditions.list(player, main).any(func(c): return c.id == "scooped" and "溶岩" in c.name))
	player.mp = 0
	player.use_skill(Scoop.ID)
	check("throwing needs no MP", main.target_manager.is_active() and main.target_manager.targeting_skill.get("throws", "") == Scoop.LAVA)
	main.target_manager.cancel_targeting()
	var kept = root.get_node("SaveManager").player_data(player)
	check("it is saved", kept.get("scooped", {}).get("kind", "") == Scoop.LAVA)
	player.scooped = ""
	main._deserialize_player(player, kept)
	check("and there again after loading", Scoop.held(player) == Scoop.LAVA)
	kept.erase("scooped")
	main._deserialize_player(player, kept)
	check("an older save has empty hands", Scoop.held(player) == "")
	player.scooped = "nonsense"
	check("something unknown counts as nothing", Scoop.held(player) == "")
	player.scooped = ""
	var rows = SkillPath.all(player).map(func(row): return row.id)
	check("both can be learnt by growing", Swap.ID in rows and Scoop.ID in rows)
	player.base_known_skills.clear()
	player.level = 5; player.strength = 1; player.dexterity = 9; player.intelligence = 7
	player.connector_affinity = {"red": 1, "blue": 1, "yellow": 1, "purple": 1}
	player._check_skill_learning(false)
	check("and are, when the time comes", Swap.ID in player.base_known_skills and Scoop.ID in player.base_known_skills)
