extends SceneTree

# Those who fell in earlier journeys: written down, found again, laid to rest or
# raised. `--headless --path . --script workdesk/fallen_heroes_test.gd`

const FallenHeroes = preload("res://world/fallen_heroes.gd")
const Epithets = preload("res://actors/enemy/epithets.gd")
const C = MapDefinitions.CellType
const FILE := "user://fallen_heroes_test.cfg"
const SAVE := "user://fallen_heroes_save_test.cfg"

var failures = 0
var main
var heroes

func check(ok: bool, message: String):
	print("PASS " if ok else "FAIL ", message)
	if not ok: failures += 1

func _initialize(): call_deferred("run")

func run():
	Epithets.chance = 0.0
	FallenHeroes.lamp_chance = 0.0
	wipe()
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	for i in 4: await process_frame
	heroes = main.campaign.heroes
	heroes.path = FILE
	main.player.exp_to_next_level = 1 << 40

	check(heroes.remember(main.player).is_empty() and not FileAccess.file_exists(FILE), "A scene run by itself writes nobody down")
	heroes.always_open = true
	written_down()
	where_they_lie()
	await found_again()
	await a_race()
	await laid_to_rest()
	await kept_in_a_save()
	await raised()
	await struck_down()
	await possessed()
	await behind_a_door()
	await left_alone()
	the_words()
	wipe()
	print("FALLEN_HEROES_TEST failures=%d ran to its end" % failures)
	main.queue_free()
	await process_frame
	quit(failures)

func wipe():
	for path in [FILE, SAVE]: if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func gear(id: String) -> BaseItem: return ItemDatabase.get_item_by_id(id).duplicate(true)

func equip(ids: Array):
	var grid = main.player.equipment_component.equipment_data
	grid.clear()
	for id in ids:
		var item = gear(id)
		var spot = grid.find_free_space(item)
		if spot.x >= 0: grid.place_item(item, spot.x, spot.y)

func foes(id: String) -> Array: return get_nodes_in_group("enemies").filter(func(enemy): return not enemy.is_queued_for_deletion() and enemy.enemy_id == id)
func bodies() -> Array: return main.corpse_manager.corpses.filter(func(corpse): return corpse.hero != "")
func things() -> Array: return get_nodes_in_group("items").filter(func(item): return not item.is_queued_for_deletion()).map(func(item): return item.item_data.id)
func clear_things():
	for item in get_nodes_in_group("items"):
		item.remove_from_group("items")
		item.queue_free()
func clear_foes():
	for enemy in get_nodes_in_group("enemies"):
		enemy.remove_from_group("enemies")
		enemy.remove_from_group("entities")
		enemy.queue_free()
func at(node) -> Vector2i: return main.tile_map.local_to_map(node.position)

# Someone of an earlier journey, straight into the file.
func fallen(run: int, more := {}) -> Dictionary:
	var hero = heroes.describe_player(main.player, root.get_node("GameState"))
	hero.merge({"run": run, "name": "アキ", "class": 1, "level": 4, "branch": 0, "floor": 2, "cell": Vector2i(20, 20), "max_hp": 40, "attack": 12, "defense": 4,
		"skill": "", "draught": false, "cause": "大鬼", "fell_at": "石の迷宮 地下2階", "look": PackedByteArray(), "rested_by": 0}, true)
	hero.merge(more, true)
	return hero

func go(floor_number: int, branch := 0):
	main._change_floor(floor_number, branch)
	await process_frame

# Every floor made anew, as in another journey.
func new_journey(run: int):
	main.run_id = run
	heroes.places.clear()
	main._floor_caches.clear()
	main.corpse_manager.clear_all()

func written_down():
	equip(["rusty_sword", "leather_armor", "round_shield"])
	main.run_id = 101
	var hero = heroes.remember(main.player)
	check(hero.run == 101 and hero.keepsakes.size() == main.player.equipment_component.equipment_data.items.size() and hero.keepsakes.size() > 0, "Whoever falls is written down with what they wore")
	check(heroes.records().size() == 1, "The file holds them")
	hero = heroes.remember(main.player)
	check(heroes.records().size() == 1, "One journey leaves one body, however often it is taken up again")
	heroes.forget_own()
	check(heroes.records().is_empty(), "Whoever comes home after all is not among the fallen")
	for run in range(201, 201 + FallenHeroes.KEPT + 3): heroes._write(heroes.records() + [fallen(run)])
	check(heroes.records().size() == FallenHeroes.KEPT and heroes.records()[0].run == 204, "Only the last %d are kept" % FallenHeroes.KEPT)
	var file = FileAccess.open(FILE, FileAccess.WRITE)
	file.store_string("[fallen]\nheroes=[{\"name\": 3}, 7, {\"run\": 1}]\n")
	file.close()
	check(heroes.records().is_empty(), "A damaged file does no harm")
	wipe()

func where_they_lie():
	main.current_floor = 3
	main._current_branch = 2
	check(heroes._where_they_lie(5) == [2, 3, true], "They lie where they fell")
	main.current_floor = 6
	check(heroes._where_they_lie(8) == [2, 5, false], "Nobody is left lying in a village")
	main.current_floor = 1
	check(heroes._where_they_lie(5) == [2, 1, true], "A little out of depth is where they fell all the same")
	check(heroes._where_they_lie(10) == [0, 8, false], "Someone far out of their depth is taken to where they belong")
	main.current_floor = 1
	main._current_branch = 90
	check(heroes._where_they_lie(9) == [0, 7, false], "Nobody is left before the furnace")
	main.current_floor = 0
	main._current_branch = 0
	check(heroes._where_they_lie(1) == [0, 1, false], "Those who fall on the surface are taken in as well")

func found_again():
	heroes._write([fallen(300), fallen(301, {"name": "ハル", "floor": 3}), fallen(302, {"name": "ナツ"}), fallen(500, {"name": "自分", "floor": 1})])
	new_journey(500)
	await go(1)
	check(heroes.here().is_empty() and bodies().is_empty(), "One's own body is not there to be found")
	await go(2)
	check(bodies().size() == 1 and heroes.here().hero.name == "ナツ", "The last to fall on a floor lies there")
	var body = bodies()[0]
	check(Vector2(body.death_grid).distance_to(Vector2(at(main.player))) >= FallenHeroes.APART, "Not at the arrival")
	check(body.death_grid in FallenItems._reachable_ground(main), "Somewhere that can be walked to")
	check(not body.person and main.corpse_manager.part_of(body) == "", "Neither evidence of a murder nor meat")
	check(not heroes._raisers().is_empty(), "Someone who would raise them is about")
	var cell = body.death_grid
	await go(3)
	check(heroes.here().hero.name == "ハル", "Another one a floor below")
	await go(2)
	check(bodies().size() == 1 and bodies()[0].death_grid == cell and heroes.here().hero.name == "ナツ", "Still in the same place on coming back")

func a_race():
	heroes._write([fallen(310)])
	new_journey(501)
	await go(2)
	clear_foes()
	var body = bodies()[0]
	var keeper = main.campaign._spawn("gravekeeper", at(main.player))
	main.player.position = Vector2(at(main.player)) * 32
	keeper.position = Vector2(main.corpse_manager.room_by(body.death_grid + Vector2i(1, 0), false, false)) * 32
	check(main.corpse_manager.find_target(keeper).is_empty(), "At first they are left alone, even by a gravekeeper next to them")
	for i in FallenHeroes.SENSED_AFTER: heroes.advance()
	check(main.corpse_manager.find_target(keeper).get("corpse") == body, "After a while it goes looking for the remains")
	var bat = main.campaign._spawn("bat", at(main.player))
	check(not FallenHeroes.raises(bat), "Others leave them alone")
	var wisp = main.campaign._spawn("hitodama", body.death_grid)
	main.corpse_manager.add_corpse("goblin", "小鬼", Vector2(body.death_grid) * 32)
	check(main.corpse_manager.find_target(wisp).get("corpse") == body, "A wisp is after heroes only")
	clear_foes()

func laid_to_rest():
	clear_things()
	var body = bodies()[0]
	main.player.position = Vector2(body.death_grid) * 32
	main._calculate_fov()
	for corpse in main.corpse_manager.corpses.duplicate(): if corpse.hero == "": main.corpse_manager.remove_corpse(corpse)
	check(main.corpse_manager.find_butcher_target() == body and main.corpse_manager.action_name(body) == "弔い", "B is for laying them to rest")
	var stats = main.corpse_manager.get_butchery_stats(main.player, body)
	check(stats.turns == FallenHeroes.BURIAL_TURNS and stats.success == 1.0, "It takes %d turns and does not fail" % FallenHeroes.BURIAL_TURNS)
	var best = heroes.here().hero.keepsakes[0].id
	main._current_game_state = main.TurnPhase.PLAYER_TURN
	main._is_processing_action = false
	main.player.hunger = 100
	await main._handle_butcher()
	check(bodies().is_empty() and heroes.here().stage == FallenHeroes.RESTED, "Laid to rest")
	check(things() == [best], "One keepsake, the best they had (%s, found %s)" % [best, things()])
	await go(3)
	await go(2)
	check(bodies().is_empty() and foes(FallenHeroes.ID).is_empty(), "They do not come back")
	new_journey(502)
	await go(2)
	check(heroes.here().is_empty(), "Nor in any later journey")

func kept_in_a_save():
	heroes._write([fallen(320, {"look": drawn_look()})])
	new_journey(503)
	await go(2)
	for i in 5: heroes.advance()
	var cell = bodies()[0].death_grid
	var saver = root.get_node("SaveManager")
	check(saver.save_game(main.player, main, SAVE), "Saved with someone lying there")
	heroes.bury(bodies()[0])
	main.corpse_manager.clear_all()
	heroes.places.clear()
	await main._load_game(SAVE)
	await process_frame
	check(bodies().size() == 1 and bodies()[0].death_grid == cell and heroes.here().turns == 5, "A record taken up again finds them as they were")

func drawn_look() -> PackedByteArray:
	var image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(4, 4, 8, 8), Color(1, 0.5, 0.2))
	return image.save_png_to_buffer()

func raised():
	clear_foes()
	var body = bodies()[0]
	var keeper = main.campaign._spawn("gravekeeper", body.death_grid)
	var before = keeper.attack_power
	heroes.here().turns = FallenHeroes.SENSED_AFTER
	check(await main.corpse_manager.act(keeper), "A gravekeeper on the spot sets to work")
	var walking = foes(FallenHeroes.ID)
	check(walking.size() == 1 and bodies().is_empty() and heroes.here().stage == FallenHeroes.RISEN, "It has them walk again")
	check(keeper.attack_power == before, "It does not feed on heroes")
	var hero = walking[0]
	var usual = 0.0
	var kinds = EnemyDatabase.get_enemy_definitions(2, 0)
	for kind in kinds: usual += float(kind.hp) / kinds.size()
	check(hero.enemy_name == "アキの亡者" and hero.max_hp > usual and hero.max_hp <= usual * 3.7 and hero.attack_power >= 3, "Named after who they were, strong for the floor (HP %d, usual %.0f, attack %d, defence %d, exp %d)" % [hero.max_hp, usual, hero.attack_power, hero.defense, hero.exp_reward])
	check(hero.get_node("Sprite2D").texture.get_width() == 16, "In the look they had drawn for themselves")
	check(not Epithets.is_titled(hero), "Without a title of the common sort")
	# Kept in a save and on a floor left behind.
	hero.hp -= 7
	var numbers = [hero.hp, hero.max_hp, hero.attack_power, hero.defense, hero.exp_reward]
	var saver = root.get_node("SaveManager")
	saver.save_game(main.player, main, SAVE)
	await main._load_game(SAVE)
	await process_frame
	hero = foes(FallenHeroes.ID)[0]
	check(foes(FallenHeroes.ID).size() == 1 and [hero.hp, hero.max_hp, hero.attack_power, hero.defense, hero.exp_reward] == numbers and hero.enemy_name == "アキの亡者", "The same after loading")
	await go(3)
	await go(2)
	hero = foes(FallenHeroes.ID)[0]
	check(foes(FallenHeroes.ID).size() == 1 and [hero.hp, hero.max_hp, hero.attack_power, hero.defense, hero.exp_reward] == numbers and hero.enemy_name == "アキの亡者" and not hero.hero.is_empty(), "The same after leaving the floor and coming back")

func struck_down():
	clear_things()
	for corpse in main.corpse_manager.corpses.duplicate(): main.corpse_manager.remove_corpse(corpse)
	var hero = foes(FallenHeroes.ID)[0]
	hero.hero.draught = true
	hero.hp = hero.max_hp
	check(not heroes.drink(hero), "Not thirsty yet")
	hero.hp = int(hero.max_hp * 0.4)
	var low = hero.hp
	check(heroes.drink(hero) and hero.hp > low, "It drinks what it never got to drink")
	hero.hp = low
	check(not heroes.drink(hero), "Once")
	var count = heroes.here().hero.keepsakes.size()
	hero.exp_reward = 0
	FallenHeroes.lamp_chance = 1.0
	hero.take_damage(999, main.player)
	FallenHeroes.lamp_chance = 0.0
	await process_frame
	check(heroes.here().stage == FallenHeroes.RESTED and main.corpse_manager.corpses.is_empty(), "Struck down, it leaves no body to raise again")
	var lamps = things().filter(func(id): return id.begins_with("lamp_"))
	check(things().size() == count + 1 and count >= 2, "All its keepsakes are left (%s)" % [things()])
	check(lamps.size() == 1, "And one of the lamps of their trade")
	check(heroes.records().all(func(hero): return hero.rested_by == main.run_id), "And that is written down")

func possessed():
	heroes._write([fallen(330, {"skill": "arrow_shot", "swim": true})])
	new_journey(504)
	await go(2)
	clear_foes()
	var body = bodies()[0]
	var cell = body.death_grid
	var wisp = main.campaign._spawn("hitodama", cell)
	heroes.here().turns = FallenHeroes.SENSED_AFTER
	check(await main.corpse_manager.act(wisp), "A wisp on the spot")
	check(foes("hitodama").is_empty() and foes(FallenHeroes.ID).size() == 1 and at(foes(FallenHeroes.ID)[0]) == cell, "It moves in, and is gone itself")
	var archer = foes(FallenHeroes.ID)[0]
	check(archer.skill_id == "arrow_shot" and archer.attack_range == 5 and archer.can_swim, "They fight as they did in life")
	# Down a pit is not laid to rest: it is there again next time.
	archer.remove_from_group("enemies")
	archer.remove_from_group("entities")
	archer.queue_free()
	await go(3)
	await go(2)
	check(foes(FallenHeroes.ID).size() == 1, "Whoever falls down a hole climbs out again")
	# The other ways of fighting, through the turn the game gives them.
	for way in ["fireball", "lightning", "freeze", "arrow_shot", ""]:
		clear_foes()
		var risen = main.campaign._spawn(FallenHeroes.ID, at(main.player), func(made): FallenHeroes.dress(made, fallen(1, {"skill": way})))
		check(risen.skill_id == way and FallenHeroes.describe_risen(risen).contains(FallenHeroes.HOW[way]), "Its way of fighting shows: %s" % FallenHeroes.HOW[way])
	clear_foes()

# Two halls, a wall between them, one way through it.
func behind_a_door():
	heroes._write([fallen(332)])
	new_journey(506)
	await go(2)
	clear_foes()
	main.corpse_manager.clear_all()
	for x in 50: for y in 50: main._map_data[x][y] = C.FLOOR if x in range(5, 26) and y in range(5, 16) and x != 15 else C.WALL
	main._map_data[15][10] = C.DOOR_CLOSED
	main._map_data[15][7] = C.DOOR_LOCKED
	main._setup_pathfinding()
	main.player.position = Vector2(6, 14) * 32
	var entry = heroes.here()
	entry.cell = Vector2i(8, 7)
	entry.turns = FallenHeroes.SENSED_AFTER
	heroes._lay(entry)
	check(bodies()[0].death_grid == Vector2i(8, 7), "The body lies in the first hall")
	var keeper = main.campaign._spawn("gravekeeper", Vector2i(22, 7))
	var grids = [main._astar_grid, main._astar_grid_swim, main._astar_grid_fly]
	var before = grids.map(func(grid): return grid.is_point_solid(Vector2i(15, 7)))
	for grid in grids:
		var way = main.corpse_manager._way_round_locks(grid, Vector2i(22, 7), Vector2i(8, 7))
		check(Vector2i(15, 10) in way and not Vector2i(15, 7) in way, "The way leads through the door that is not locked")
	main.corpse_manager.add_corpse("goblin", "小鬼", Vector2(24, 7) * 32)
	var turns = 0
	while entry.stage == FallenHeroes.LYING and turns < 40:
		for other in main.corpse_manager.corpses.duplicate(): if other.hero == "": main.corpse_manager.remove_corpse(other)
		await main.corpse_manager.act(keeper)
		turns += 1
	check(entry.stage == FallenHeroes.RISEN and turns < 25, "A closed door does not keep a gravekeeper from the remains (%d turns)" % turns)
	check(main._map_data[15][10] == C.DOOR_OPEN and main._map_data[15][7] == C.DOOR_LOCKED, "It opens the door and goes round the locked one")
	check(grids.map(func(grid): return grid.is_point_solid(Vector2i(15, 7))) == before, "The locked door is as it was for everyone else (%s)" % [before])
	heroes.places.clear()

# The whole of it as the game plays it: nobody comes to bury them.
func left_alone():
	heroes._write([fallen(335)])
	new_journey(505)
	await go(2)
	var sent = heroes._raisers()
	check(sent.size() >= 1 and bodies().size() == 1, "A fresh floor with its raiser")
	for enemy in get_nodes_in_group("enemies"):
		if enemy in sent: continue
		enemy.remove_from_group("enemies")
		enemy.remove_from_group("entities")
		enemy.queue_free()
	var turns = 0
	while heroes.here().stage == FallenHeroes.LYING and turns < 160:
		main.player.hp = main.player.max_hp
		main.player.hunger = 100
		main._current_game_state = main.TurnPhase.ENEMY_TURN
		await main._end_player_turn(main._floor_epoch, "wait")
		turns += 1
	check(heroes.here().stage == FallenHeroes.RISEN and turns >= 2, "Left alone, they walk again after a while (%d turns)" % turns)
	heroes.places.erase(heroes._key())

func the_words():
	main.player.known_skills.assign(["fireball"])
	var known = heroes.known()
	check(known.size() >= 1 and known.any(func(line): return line[1].contains("亡骸は")), "The journal knows where they are (%s)" % [known])
	heroes.places["dungeon_0_floor_2"] = {"hero": fallen(338), "cell": Vector2i(9, 9), "stage": FallenHeroes.RISEN, "turns": 0}
	check(heroes.known().any(func(line): return line[1].contains("さまよって")), "And who walks again")
	heroes._write([fallen(340, {"floor": 4, "branch": 3})])
	check(heroes.known().any(func(line): return line[1].contains("地下4階")), "And where others are waiting")
	main.campaign.show_journal()
	check(is_instance_valid(main.campaign.modal), "The journal opens with them in it")
	main.campaign.close_journal()
	paused = false
	heroes.newest = {}
	var hero = heroes.remember(main.player)
	var screen = load("res://ui/death_screen.gd").new()
	root.add_child(screen)
	screen.present(main.player)
	var text = " ".join(screen._column.get_children().filter(func(node): return node is Label).map(func(node): return node.text))
	check(text.contains("亡骸は") and text.contains(MapDefinitions.floor_label(hero.floor, hero.branch)), "The death screen says where the remains will be")
	screen.queue_free()
