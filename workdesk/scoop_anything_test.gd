extends "res://workdesk/place_arts_test.gd"

# 地形すくい on everything that is not ground: things, bodies, walls, vapours and
# the living, the choice between several, and what the living do about it.

const Held = preload("res://world/held_creature.gd")
const Placed = preload("res://world/world_object_defs.gd")
const NEAR = HERE + Vector2i(1, 0)

func skill() -> Dictionary: return Scoop.stage(player, player.SkillDatabase.get_skill_by_id(Scoop.ID))
func names(cell: Vector2i) -> Array: return Scoop.things_at(main, cell).map(func(thing): return Scoop.name_of(thing))
func why(cell: Vector2i) -> String: return Scoop.refusal(main, skill(), cell)
func item(id: String): return load("res://items/item_database.gd").get_item_by_id(id)
func drop(id: String, cell: Vector2i): main.spawn_world_item(item(id), Vector2(cell) * 32)
func items_on(cell: Vector2i) -> Array: return get_nodes_in_group("items").filter(func(i): return not i.is_queued_for_deletion() and FallenItems.grid_of(i) == cell).map(func(i): return i.item_data.id)
func object(kind: String, cell: Vector2i, ground := -1):
	if ground >= 0: lay(cell, ground)
	main.world_objects._spawn({"kind": kind, "x": cell.x, "y": cell.y, "variant": 0, "discovered": true})
func bodies() -> Array: return main.corpse_manager.corpses.map(func(c): return c.death_grid)
func living(id := "goblin") -> Array: return get_nodes_in_group("entities").filter(func(e): return "enemy_id" in e and e.enemy_id == id and not e.is_queued_for_deletion())
func anew():
	hall(); ready_again()
	player.deep_wound = 0
	player.gaze = Vector2i.ZERO
func up(cell := NEAR): await aim(Scoop.ID, cell)

# Aims, and answers the question that comes up with that line.
func pick(cell: Vector2i, answer: String):
	aim(Scoop.ID, cell)
	await process_frame
	var menu = root.get_node("GameUI").dialog_menu
	check("several things: it asks", menu.visible and menu.options.any(func(o): return answer in o), str(menu.options))
	for option in menu.options: if answer in option: menu._on_option_pressed(option); break
	for i in 60:
		await process_frame
		if main._current_game_state != main.TurnPhase.ENEMY_TURN: break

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
	player.dexterity = 5; player.intelligence = 10; player.strength = 6
	player.max_hp = 500; player.max_mp = 100
	if not player.known_skills.has(Scoop.ID): player.known_skills.append(Scoop.ID)
	await ground_itself()
	await lying_about()
	await vapours()
	await choosing()
	await lifting()
	await hurling()
	await breaking_loose()
	await travelling()
	await dying_of_it()
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)

# Walls, doors, trees and the floor.
func ground_itself():
	for what in Scoop.STANDING:
		anew()
		lay(NEAR, what)
		await up()
		check("%s comes up and leaves a way" % Scoop.STANDING[what], Scoop.held(player) == Scoop.WALL and ground(NEAR) == C.FLOOR and main._is_walkable(NEAR) and not main._astar_grid.is_point_solid(NEAR) and player.mp == 97, "%s %d" % [player.scooped, ground(NEAR)])
		await aim(Scoop.ID, FAR)
		check("and stands where it is thrown", ground(FAR) == what and Scoop.held(player) == "" and player.mp == 97, str(ground(FAR)))
	anew()
	lay(NEAR, C.WALL)
	await up()
	var enemy = foe(FAR)
	drop("potion", FAR)
	var hurt_by = player.get_total_intelligence()
	await aim(Scoop.ID, FAR)
	check("a wall strikes whoever is there and pushes them out", enemy.hp < 60 and at(enemy) != FAR and ground(FAR) == C.WALL, "%d %s" % [enemy.hp, at(enemy)])
	check("what lay there is not walled in", items_on(FAR).is_empty() and get_nodes_in_group("items").size() == 1, str(hurt_by))
	anew()
	enemy = foe(FAR, "furnace_guardian")
	player.scooped = {"kind": Scoop.WALL, "name": "壁", "cell": C.WALL}
	await aim(Scoop.ID, FAR)
	check("on one that does not budge it breaks", ground(FAR) == C.FLOOR and at(enemy) == FAR and Scoop.held(player) == "")
	for hollow in [C.PIT, C.WATER, C.LAVA]:
		for piece in [{"kind": Scoop.WALL, "name": "壁", "cell": C.WALL}, {"kind": Scoop.FLOOR, "name": "床", "cell": C.FLOOR}]:
			anew()
			lay(FAR, hollow)
			player.scooped = piece
			await aim(Scoop.ID, FAR)
			check("%s fills ground %d" % [piece.name, hollow], ground(FAR) == C.FLOOR and main._is_walkable(FAR), str(ground(FAR)))
	anew()
	lay(NEAR, C.DOOR_LOCKED)
	main._jammed_doors[NEAR] = true
	await up()
	check("a jammed door leaves nothing jammed behind", not main._jammed_doors.has(NEAR))
	await aim(Scoop.ID, FAR)
	check("and is as jammed as before", main._jammed_doors.has(FAR) and ground(FAR) == C.DOOR_LOCKED)

	anew()
	check("the cursor warns of the hole", "穴" in Scoop.promise(main, skill(), NEAR), Scoop.promise(main, skill(), NEAR))
	await up()
	check("the floor comes up and leaves a hole", Scoop.held(player) == Scoop.FLOOR and ground(NEAR) == C.PIT, "%s %d" % [player.scooped, ground(NEAR)])
	check("a hole has nothing to take", "穴" in Scoop.refusal(main, player.SkillDatabase.get_skill_by_id(Scoop.ID), NEAR))
	await aim(Scoop.ID, NEAR)
	check("and can be closed again", ground(NEAR) == C.FLOOR and Scoop.held(player) == "")
	check("not the floor one stands on", why(HERE) != "" and Scoop.things_at(main, HERE).is_empty(), why(HERE))
	for stairs in [C.STAIRS, C.STAIRS_UP, C.STAIRS_BLUE, C.STAIRS_GOLD]:
		lay(NEAR, stairs)
		check("stairs %d stay" % stairs, "階段" in why(NEAR), why(NEAR))
	for cover in [C.ASH, C.PLANK_FLOOR]:
		lay(NEAR, cover)
		await up()
		check("what covers the ground leaves no hole", ground(NEAR) == C.FLOOR and Scoop.held(player) == Scoop.FLOOR)
		player.scooped = {}
	anew()
	main._current_branch = 90
	check("where nothing is below the floor holds", "厚くて" in why(NEAR), why(NEAR))
	main._current_branch = 0
	player.position = Vector2(6, HERE.y) * 32
	main._calculate_fov()
	check("a wall further in comes up", Scoop.things_at(main, Vector2i(5, HERE.y)).size() == 1)
	for x in range(0, 6): main._map_data[x][HERE.y] = C.FLOOR
	player.position = Vector2(1, HERE.y) * 32
	main._map_data[0][HERE.y] = C.WALL
	main._calculate_fov()
	check("the edge of the world does not", "外周" in why(Vector2i(0, HERE.y)), why(Vector2i(0, HERE.y)))

	# Ash, for the eyes.
	anew()
	lay(NEAR, C.VOLCANIC_ASH)
	await up()
	check("ash comes up", Scoop.held(player) == Scoop.ASH and ground(NEAR) == C.FLOOR)
	enemy = foe(FAR)
	await aim(Scoop.ID, FAR)
	check("and blinds like grass does", enemy.status_effects.has("blind") and ground(FAR) == C.FLOOR and enemy.hp == 60)
	player.scooped = Scoop.ASH
	await aim(Scoop.ID, HERE + Vector2i(0, 2))
	check("or lies where it falls", ground(HERE + Vector2i(0, 2)) == C.VOLCANIC_ASH)

# Things, bodies, placed objects, traps and torches.
func lying_about():
	anew()
	drop("wooden_bow", NEAR)
	var id = items_on(NEAR)[0]
	var sword = get_nodes_in_group("items")[0].item_data
	sword.rarity = 2
	sword.attack = 9
	await up()
	check("a thing comes up", Scoop.held(player) == Scoop.ITEM and items_on(NEAR).is_empty() and Scoop.name_of(player.scooped) == sword.name)
	var enemy = foe(FAR)
	await aim(Scoop.ID, HERE + Vector2i(0, 2))
	var lies = get_nodes_in_group("items")
	check("and comes down as it was", items_on(HERE + Vector2i(0, 2)) == [id] and lies[0].item_data.attack == 9 and lies[0].item_data.rarity == 2)
	await up(HERE + Vector2i(0, 1)); player.scooped = {}
	player.position = Vector2(HERE + Vector2i(0, 1)) * 32
	main._calculate_fov()
	await up(HERE + Vector2i(0, 2))
	await aim(Scoop.ID, at(enemy) if at(enemy).distance_to(at(player)) <= 4 else FAR)
	check("thrown at someone it hits as a thrown thing does", enemy.hp < 60 and get_nodes_in_group("items").is_empty(), str(enemy.hp))
	anew()
	drop("potion", NEAR)
	await up()
	lay(FAR, C.LAVA)
	check("things are not thrown away into lava", why(FAR) != "")
	lay(FAR, C.PIT)
	await aim(Scoop.ID, FAR)
	check("down a hole they go to the floor below", get_nodes_in_group("items").is_empty() and not main._fallen_items.is_empty())
	anew()
	var owned = item("potion")
	preload("res://world/village_life.gd").mark_owned(owned, "someone", "だれか")
	main.spawn_world_item(owned, Vector2(NEAR) * 32)
	await up()
	check("somebody's belongings are stolen by it", str(player.scooped.item.get("stolen_at", "")) != "" and str(player.scooped.item.get("owner_tag", "")) == "")

	anew()
	var body = main.corpse_manager.add_corpse("goblin", "小鬼", Vector2(NEAR) * 32)
	body.person = true; body.murder_turn = 7
	await up()
	check("a body comes up", Scoop.held(player) == Scoop.CORPSE and bodies().is_empty() and "小鬼" in Scoop.name_of(player.scooped))
	await aim(Scoop.ID, FAR)
	check("and is laid down, with its story", bodies() == [FAR] and main.corpse_manager.corpses[0].person and main.corpse_manager.corpses[0].murder_turn == 7)
	for hollow in [C.LAVA, C.PIT]:
		anew()
		main.corpse_manager.fallen.clear()
		main.corpse_manager.add_corpse("goblin", "小鬼", Vector2(NEAR) * 32)
		await up()
		lay(FAR, hollow)
		await aim(Scoop.ID, FAR)
		check("ground %d takes the body" % hollow, bodies().is_empty() and main.corpse_manager.fallen.is_empty() == (hollow == C.LAVA))
	anew()
	body = main.corpse_manager.add_corpse("fallen_hero", "先人", Vector2(NEAR) * 32)
	body.hero = "somewhere"
	check("one who fell before is laid to rest, not carried", names(NEAR).is_empty() == false and "先人" not in "".join(names(NEAR)), str(names(NEAR)))
	body.hero = ""

	anew()
	object("shrine", NEAR)
	main.world_objects.objects[0].entry["ready_turn"] = 4321
	await up()
	check("a placed thing comes up", Scoop.held(player) == Scoop.OBJECT and main.world_objects.objects.is_empty() and ground(NEAR) == C.FLOOR)
	await aim(Scoop.ID, FAR)
	var stands = main.world_objects.object_at(FAR)
	check("and stands elsewhere just as it was, below ground too", stands != null and int(stands.entry.ready_turn) == 4321 and stands.visible)
	player.position = Vector2(FAR + Vector2i(-1, 0)) * 32
	check("where it can be used", main.world_objects.find_interaction_target() == stands)
	for pair in [["ore", C.ROCK], ["well", C.WATER]]:
		anew()
		object(pair[0], NEAR, pair[1])
		check("%s is one thing with what it stands in" % pair[0], Scoop.things_at(main, NEAR).size() == (1 if pair[1] == C.ROCK else 2), str(names(NEAR)))
		player.scooped = {}
		Scoop._take(main, NEAR, Scoop.things_at(main, NEAR)[0])
		check("%s leaves a way" % pair[0], ground(NEAR) == C.FLOOR)
		await aim(Scoop.ID, FAR)
		check("%s stands in it again" % pair[0], ground(FAR) == pair[1] and main.world_objects.object_at(FAR) != null)
	anew()
	object("chest", NEAR)
	await up()
	enemy = foe(FAR)
	await aim(Scoop.ID, FAR)
	check("on a head it breaks", enemy.hp < 60 and main.world_objects.objects.is_empty() and Scoop.held(player) == "")

	anew()
	main._traps[NEAR] = {"type": "poison_gas", "is_revealed": false}
	check("an unknown trap is not given away", Scoop.TRAP not in Scoop.things_at(main, NEAR).map(func(t): return t.kind))
	main._traps[NEAR].is_revealed = true
	await up()
	check("a trap comes up", Scoop.held(player) == Scoop.TRAP and not main._traps.has(NEAR))
	await aim(Scoop.ID, FAR)
	check("and lies in wait in plain sight", main._traps.has(FAR) and main._traps[FAR].is_revealed and main._poison_gas_tiles.is_empty())
	anew()
	enemy = foe(FAR)
	player.scooped = {"kind": Scoop.TRAP, "trap": "poison_gas"}
	await aim(Scoop.ID, FAR)
	check("thrown at someone it goes off", main._poison_gas_tiles.has(FAR))
	anew()
	var torch = main.TorchScene.instantiate()
	torch.position = Vector2(NEAR) * 32 + Vector2(16, 16)
	torch.add_to_group("torches"); main.add_child(torch)
	lay(NEAR, C.WALL)
	await up()
	check("the torch comes off the wall, which stays", Scoop.held(player) == Scoop.TORCH and get_nodes_in_group("torches").is_empty() and ground(NEAR) == C.WALL)
	await aim(Scoop.ID, HERE + Vector2i(0, 2))
	check("it lights the place it is thrown to", get_nodes_in_group("torches").size() == 1)
	player.scooped = Scoop.TORCH
	lay(HERE + Vector2i(0, 3), C.GRASS)
	await aim(Scoop.ID, HERE + Vector2i(0, 3))
	check("and sets grass alight", main._burning_grass.has(HERE + Vector2i(0, 3)) and get_nodes_in_group("torches").size() == 1)
	anew()
	enemy = foe(FAR)
	player.scooped = Scoop.TORCH
	await aim(Scoop.ID, FAR)
	check("and whoever it hits", enemy.status_effects.has("burn") and enemy.hp < 60)

func vapours():
	for pair in [[Scoop.GAS, "_poison_gas_tiles"], [Scoop.STEAM, "_steam_tiles"]]:
		anew()
		main.get(pair[1])[NEAR] = {"turns_remaining": 2, "density": 2}
		var burden = Scoop.things_at(main, NEAR)
		check("%s is there to take" % pair[0], burden.size() == 1 and burden[0].kind == pair[0], str(burden))
		player.mp = player.max_mp
		Scoop._take(main, NEAR, burden[0])
		check("%s comes up" % pair[0], Scoop.held(player) == pair[0] and not main.get(pair[1]).has(NEAR))
		await Scoop.perform(main, skill(), FAR)
		check("%s hangs where it is thrown, the player's doing" % pair[0], main.get(pair[1]).has(FAR) and main.get(pair[1])[FAR].get("by_player", false) and int(main.get(pair[1])[FAR].turns_remaining) >= 3)
	anew()
	main.hazard_manager.create_hazard("acid_puddle", Vector2(NEAR) * 32 + Vector2(16, 16))
	Scoop._take(main, NEAR, Scoop.things_at(main, NEAR)[0])
	check("acid comes up", Scoop.held(player) == Scoop.ACID and not main._hazards.has(NEAR))
	var enemy = foe(FAR)
	await Scoop.perform(main, skill(), FAR)
	check("and eats at whoever it hits", main._hazards.has(FAR) and enemy.hp < 60)

func choosing():
	anew()
	var enemy = foe(NEAR)
	lay(NEAR, C.GRASS)
	main._calculate_fov()
	drop("potion", NEAR)
	main.corpse_manager.add_corpse("goblin", "小鬼", Vector2(NEAR) * 32)
	enemy.enemy_name = "見本の敵"
	check("everything on the tile is on the list, uppermost first", names(NEAR).size() == 4 and names(NEAR)[0] == "見本の敵" and names(NEAR)[-1] == "草", str(names(NEAR)))
	await pick(NEAR, "死体")
	check("what was picked comes up, the rest stays", Scoop.held(player) == Scoop.CORPSE and items_on(NEAR).size() == 1 and ground(NEAR) == C.GRASS and is_instance_valid(enemy) and at(enemy) == NEAR, str(player.scooped))
	check("for one price and one turn", player.mp == 97 and idle(), str(player.mp))
	player.scooped = {}
	await pick(NEAR, "やめる")
	check("thinking better of it costs nothing and goes back to aiming", Scoop.held(player) == "" and player.mp == 97 and main.target_manager.is_active() and main.target_manager.range_label.visible, str(player.mp))
	main.target_manager.cancel_targeting()
	aim(Scoop.ID, NEAR)
	await process_frame
	var menu = root.get_node("GameUI").dialog_menu
	var key = InputEventKey.new()
	key.keycode = KEY_2; key.unicode = 50; key.pressed = true
	menu._input(key)
	for i in 60:
		await process_frame
		if main._current_game_state != main.TurnPhase.ENEMY_TURN: break
	check("the number keys answer too", Scoop.held(player) == Scoop.ITEM and not menu.visible, str(player.scooped))
	anew()
	drop("potion", NEAR)
	await up()
	check("one thing alone is not asked about", Scoop.held(player) == Scoop.ITEM)

func lifting():
	anew()
	var enemy = foe(NEAR)
	enemy.status_effects.clear()
	enemy.hp = 41; enemy.attack_power = 13; enemy.exp_reward = 77
	await up()
	check("a foe comes up and is off the map", Scoop.held(player) == Scoop.CREATURE and living().is_empty() and ground(NEAR) == C.FLOOR and player.mp == 97)
	check("three turns are left after the one it took", int(player.scooped.turns) == 3, str(player.scooped.turns))
	var shown = Conditions.list(player, main).filter(func(c): return c.id == "scooped")
	check("and shown", shown.size() == 1 and shown[0].turns == 3, str(shown))
	await aim(Scoop.ID, HERE + Vector2i(0, 3))
	var again = living()
	check("it lands where it is thrown, hurt, the same one", again.size() == 1 and again[0].hp < 41 and again[0].hp > 0 and again[0].attack_power == 13 and again[0].exp_reward == 77 and again[0].noticed_player, str(again.map(func(e): return [at(e), e.hp, e.exp_reward])))
	check("the hands are free and it was the player who hurt it", Scoop.held(player) == "" and again[0].hurt_by_player)

	anew()
	for id in ["furnace_guardian", "seal_warden_0"]:
		var great = foe(NEAR, id) if not load("res://actors/enemy/enemy_database.gd").get_enemy_def(id).is_empty() else null
		if great:
			check("%s does not budge" % id, "びくとも" in why(NEAR) and Scoop.things_at(main, NEAR).is_empty(), why(NEAR))
			great.free()
	anew()
	enemy = foe(NEAR, "mimic")
	enemy.inventory_items.assign([item("potion")]); enemy._inventory_initialized = true
	enemy.disguised = true
	main._calculate_fov()
	check("a false thing passes for one", names(NEAR).size() == 1 and "品まね" not in names(NEAR)[0] and "抱え" not in Scoop.promise(main, skill(), NEAR), str(names(NEAR)))
	await up()
	check("until it is in the player's arms", Scoop.held(player) == Scoop.CREATURE and "品まね" in Scoop.name_of(player.scooped), str(player.scooped.get("name")))
	player.scooped = {}
	anew()
	enemy = foe(HERE + Vector2i(1, 1))
	lay(HERE + Vector2i(1, 1), C.GRASS)
	if not main._can_player_recognize_entity(enemy): check("who hides in the grass is not given away", names(HERE + Vector2i(1, 1)) == ["草"])
	anew()
	enemy = foe(NEAR)
	player.use_skill(Scoop.ID)
	check("the cursor starts on it, and says so", main.target_manager.keyboard_target_grid == NEAR and "抱え上げる" in main.target_manager.range_label.text, main.target_manager.range_label.text)
	main.target_manager.cancel_targeting()

func hurling():
	anew()
	foe(NEAR)
	var other = foe(FAR, "bat")
	await up()
	await aim(Scoop.ID, FAR)
	var thrown = living()
	check("thrown at another, both are hurt", other.hp < 60 and thrown.size() == 1 and thrown[0].hp < 60, "%d %s" % [other.hp, thrown.map(func(e): return e.hp)])
	check("and it comes down beside", at(thrown[0]) != at(other) and at(thrown[0]).distance_to(FAR) < 2.0, str(at(thrown[0])))
	anew()
	foe(NEAR)
	await up()
	lay(FAR, C.PIT)
	await aim(Scoop.ID, FAR)
	check("down a hole it is gone", living().is_empty() and Scoop.held(player) == "")
	anew()
	foe(NEAR).can_swim = false
	await up()
	lay(FAR, C.WATER)
	await aim(Scoop.ID, FAR)
	check("in the water it flounders or gets its breath back", living().size() == 1 and at(living()[0]) == FAR)
	anew()
	foe(NEAR)
	await up()
	lay(FAR, C.LAVA)
	await aim(Scoop.ID, FAR)
	thrown = living()
	check("lava burns it and it gets out", thrown.is_empty() or thrown[0].hp < 45 and ground(at(thrown[0])) != C.LAVA, str(thrown.map(func(e): return [at(e), e.hp])))
	anew()
	foe(NEAR)
	await up()
	lay(FAR, C.WALL)
	check("not into a wall", why(FAR) != "")
	player.scooped = {}
	anew()
	var friend = foe(NEAR)
	friend.remove_from_group("enemies"); friend.add_to_group("allies"); friend.add_to_group("npcs"); friend.is_npc = true
	friend.owner_tag = "kin"
	await up()
	await aim(Scoop.ID, FAR)
	var kept = get_nodes_in_group("allies").filter(func(e): return not e.is_queued_for_deletion())
	check("a companion lands on their feet, still a companion", kept.size() == 1 and kept[0].hp == 60 and kept[0].is_npc and kept[0].owner_tag == "kin", str(kept.map(func(e): return [at(e), e.hp])))
	anew()
	var villager = foe(NEAR)
	villager.remove_from_group("enemies"); villager.add_to_group("npcs"); villager.is_npc = true; villager.enemy_name = "鍛冶屋"
	await up()
	await aim(Scoop.ID, HERE + Vector2i(0, 1))
	var people = get_nodes_in_group("npcs").filter(func(e): return not e.is_queued_for_deletion())
	check("anybody can be set down gently", people.size() == 1 and people[0].hp == 60 and people[0].enemy_name == "鍛冶屋" and at(people[0]) == HERE + Vector2i(0, 1), str(people.map(func(e): return [at(e), e.hp])))

func breaking_loose():
	anew()
	var enemy = foe(NEAR)
	enemy.attack_power = 17
	player.defense_power = 9 if "defense_power" in player else 0
	await up()
	var before = player.hp
	await pass_turn()
	await pass_turn()
	check("for two turns it only struggles", int(player.scooped.get("turns", 0)) == 1 and player.hp >= before and living().is_empty(), str(player.scooped.get("turns")))
	before = player.hp
	await pass_turn()
	var loose = living()
	check("at the end of the third it breaks loose, beside the player", Scoop.held(player) == "" and loose.size() == 1 and maxi(absi(at(loose[0]).x - HERE.x), absi(at(loose[0]).y - HERE.y)) == 1, str(loose.map(func(e): return at(e))))
	check("and does its attack power in damage", before - player.hp == 17, "%d" % (before - player.hp))
	check("the turn is the player's again", main._current_game_state == main.TurnPhase.PLAYER_TURN)
	anew()
	foe(NEAR).attack_power = 5
	await up()
	for x in range(-1, 2): for y in range(-1, 2): if x != 0 or y != 0: main._map_data[HERE.x + x][HERE.y + y] = C.PIT
	main._map_data[HERE.x][HERE.y + 1] = C.FLOOR
	lay(HERE + Vector2i(0, 2), C.FLOOR)
	for i in 3: await pass_turn()
	check("on the only tile there is", living().size() == 1 and at(living()[0]) == HERE + Vector2i(0, 1), str(living().map(func(e): return at(e))))
	anew()
	foe(NEAR).attack_power = 5
	await up()
	for x in range(-5, 6): for y in range(-5, 6): if x != 0 or y != 0: main._map_data[HERE.x + x][HERE.y + y] = C.WALL
	main._setup_pathfinding(); main._calculate_fov()
	for i in 4: await pass_turn()
	check("walled in on all sides it is not lost", Scoop.held(player) == Scoop.CREATURE and living().is_empty())
	lay(NEAR, C.FLOOR)
	await pass_turn()
	check("and takes the first way out", Scoop.held(player) == "" and living().size() == 1)

# Saves, and other places.
func travelling():
	anew()
	var saver = root.get_node("SaveManager")
	var enemy = foe(NEAR)
	enemy.attack_power = 11
	enemy.status_effects = {"poison": {"duration": 6, "damage": 2, "by_player": true}}
	await up()
	var kept = str_to_var(var_to_str(saver.player_data(player)))
	player.scooped = {}
	main._deserialize_player(player, kept)
	check("what is held is in the record, with its turns", Scoop.held(player) == Scoop.CREATURE and int(player.scooped.turns) == 3 and int(player.scooped.creature.attack) == 11, str(player.scooped).left(200))
	if not player.known_skills.has(Scoop.ID): player.known_skills.append(Scoop.ID)
	await aim(Scoop.ID, FAR)
	check("and comes out of it whole", living().size() == 1 and living()[0].status_effects.has("poison"), str(living().map(func(e): return e.status_effects)))
	for thing in [{"kind": Scoop.ITEM, "name": "霊薬", "item": saver._serialize_item(item("potion"))}, {"kind": Scoop.WALL, "name": "壁", "cell": C.WALL}]:
		player.scooped = thing
		kept = str_to_var(var_to_str(saver.player_data(player)))
		player.scooped = {}
		main._deserialize_player(player, kept)
		check("%s too" % thing.kind, Scoop.held(player) == thing.kind)
	for odd in [null, 5, "wall", {"kind": "wall"}, {"kind": "nonsense"}, {}, ""]:
		player.scooped = odd
		check("nothing comes of %s" % str(odd), player.scooped == {} and Scoop.held(player) == "")

	anew()
	if not player.known_skills.has(Scoop.ID): player.known_skills.append(Scoop.ID)
	enemy = foe(NEAR)
	enemy.home_rect = Rect2i(3, 3, 4, 4)
	await up()
	main.current_floor = 0
	main._zoom_out_to_world_map()
	check("nobody travels with someone in their arms", not main._is_on_world_map)
	main.current_floor = 3
	await aim(Scoop.ID, FAR)
	check("a creature let go elsewhere has no home there", living().size() == 1 and living()[0].home_rect == Rect2i())

# The last thing that happens: the world stands still after it.
func dying_of_it():
	anew()
	foe(NEAR).attack_power = 50
	await up()
	player.hp = 3
	for i in 3: if player.hp > 0: await pass_turn()
	check("it can kill", player.hp <= 0, str(player.hp))
