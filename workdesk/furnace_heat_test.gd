extends SceneTree

# 夜の深さ: a degree every 1000 turns, whatever cores are taken, and one new
# rule per degree; felt only by foes met from then on, never in the villages
# or the beginner dungeon.

const Heat = preload("res://world/furnace_heat.gd")
const SAVE = "user://furnace_heat_test.cfg"
const C = MapDefinitions.CellType

var fails := 0
var main
var campaign
var heat

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func foes() -> Array:
	return get_nodes_in_group("enemies").filter(func(e): return is_instance_valid(e) and not e.is_queued_for_deletion())

func go(floor_number: int, branch: int):
	main._change_floor(floor_number, branch)
	for i in 4: await process_frame

func clear_foes():
	for enemy in foes(): enemy.free()

func log_has(text: String) -> bool:
	for label in root.get_node("LogUI").find_children("*", "RichTextLabel", true, false):
		if label.get_parsed_text().contains(text): return true
	return false

func make(id: String, cell: Vector2i):
	var enemy = load("res://actors/enemy/enemy.tscn").instantiate()
	enemy.apply_definition(EnemyDatabase.get_enemy_def(id))
	enemy.position = Vector2(cell) * 32
	enemy.add_to_group("enemies")
	enemy.add_to_group("entities")
	main.add_child(enemy)
	return enemy

# A bare hall to stand in.
func hall():
	clear_foes()
	main._traps.clear()
	main._burning_grass.clear()
	for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT:
		main._map_data[x][y] = C.FLOOR if x > 5 and x < 44 and y > 5 and y < 44 else C.WALL
	main.player.position = Vector2(20, 20) * 32
	main._setup_pathfinding()
	main._calculate_fov()

func wait_turn():
	main._current_game_state = 0
	await main._end_player_turn(-1, "wait")

func run():
	preload("res://actors/enemy/foe_strength.gd").on = false # counted with the kinds' own numbers; foe_strength_test has the rest
	seed(11)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	main.set_process(false)
	main._is_on_world_map = false
	campaign = main.campaign
	heat = campaign.heat
	main.player.exp_to_next_level = 1 << 40 # no choices to make on the way
	main.player.max_hp = 500
	main.player.hp = 500

	# --- the count
	var steps = []
	for turns in [0, 999, 1000, 5430, 10000, 25000]:
		heat.turns = turns
		steps.append(heat.degree())
	check("a degree every 1000 turns, ten at most", steps == [0, 0, 1, 5, 10, 10], str(steps))
	heat.turns = 5430
	campaign.cores.assign([0, 2, 3])
	check("three cores change nothing about it", heat.degree() == 5 and heat.turns_to_next() == 570, "%d, %d" % [heat.degree(), heat.turns_to_next()])
	campaign.cores.clear()

	# --- where it is felt
	heat.turns = 3000
	check("not in the village", main.current_floor == 0 and heat.felt() == 0)
	await go(1, 10)
	check("nor in the beginner dungeon", heat.felt() == 0 and heat.degree() == 3)
	check("whose foes keep their numbers", foes().all(func(e): return e.max_hp == int(EnemyDatabase.get_enemy_def(e.enemy_id).hp)))
	await go(0, 0) # the only way out of it
	await go(1, 0)
	check("but in the others", heat.felt() == 3, "floor %d of %d" % [main.current_floor, main._current_branch])

	# --- the foes' numbers
	hall()
	var bones = make("skeleton", Vector2i(10, 10))
	heat.warm(bones, false)
	check("degree 3: a skeleton of 50 HP and attack 14", bones.max_hp == 50 and bones.hp == 50 and bones.attack_power == 14 and bones.exp_reward == 13, "%d %d %d" % [bones.max_hp, bones.attack_power, bones.exp_reward])
	heat.turns = 5000
	bones = make("skeleton", Vector2i(12, 10))
	heat.warm(bones, false)
	check("degree 5: 56 HP and attack 15", bones.max_hp == 56 and bones.attack_power == 15, "%d %d" % [bones.max_hp, bones.attack_power])

	# --- armour
	var sturdy = make("goblin", Vector2i(15, 10))
	sturdy.defense = 99
	sturdy.max_hp = 9999
	var worst = {}
	for by in [0, 5]:
		bones.heat = by
		bones.attack_power = 15
		bones.penetration_rate = 0.0
		worst[by] = 0
		for i in 12:
			sturdy.hp = 9999
			await main.combat_manager.handle_attack(bones, sturdy)
			worst[by] = maxi(worst[by], 9999 - sturdy.hp)
	check("a quarter of a blow goes through any armour, and a little more with heat", worst == {0: 4, 5: 5}, str(worst))

	# --- a floor already visited stays as it was
	heat.turns = 0
	main._floor_caches.clear()
	await go(3, 0)
	var before = foes().map(func(enemy): return str([enemy.enemy_name, enemy.max_hp, enemy.attack_power, enemy.exp_reward]))
	await go(2, 0)
	heat.turns = 6000
	await go(3, 0)
	var same = foes().size() > 0
	for enemy in foes():
		if not str([enemy.enemy_name, enemy.max_hp, enemy.attack_power, enemy.exp_reward]) in before: same = false
	check("foes on a floor seen before stay as they were, experience included", same)

	# --- deeper kinds and fevers on new floors
	var strangers = 0
	var others = 0
	var early = 0
	var fevered = 0
	for branch in [0, 2, 4, 5]:
		main._current_branch = branch
		main.current_floor = 4
		var native = EnemyDatabase.get_enemy_definitions(4, branch).map(func(kind): return kind.id)
		for i in 400:
			var id = heat.draw_kind(EnemyDatabase.get_enemy_definitions(4, branch)).id
			if id in native: others += 1
			else: strangers += 1
			if id in Heat.NEVER_EARLY and id not in native: early += 1
	check("about one in four comes from further down", absf(float(strangers) / (strangers + others) - 0.25) < 0.05, "%d of %d" % [strangers, strangers + others])
	check("but never a dragon or a golem", early == 0)
	heat.turns = 2999
	check("none before degree 3", range(300).all(func(_i): return heat.draw_kind([{"id": "only"}]).id == "only"))
	main._current_branch = 0
	main.current_floor = 3
	heat.turns = 4000
	hall()
	var ill = null
	for i in 1000:
		var probe = make("goblin", Vector2i(10, 10))
		heat.warm(probe)
		if probe.fevered:
			fevered += 1
			if ill: ill.free()
			ill = probe
		else: probe.free()
	check("a few have a fever from degree 4", fevered > 35 and fevered < 90, str(fevered))
	check("they are stronger and say so", ill.enemy_name == "星を呑んだ小鬼" and ill.max_hp == roundi(25 * 1.32 * 1.5) and ill.attack_power == roundi(4 * 1.2 * 1.2), "%s %d %d" % [ill.enemy_name, ill.max_hp, ill.attack_power])
	var worth = 0
	for i in 40: worth += Heat.prize(main).rarity
	check("and leave gear better than what lies about", worth / 40.0 > 1.0, str(worth / 40.0))
	var lying = get_nodes_in_group("items").size()
	ill.take_damage(9999, main.player)
	await process_frame
	check("on the floor where they fall", get_nodes_in_group("items").size() > lying)

	# --- newcomers
	for state in [[0, 50, false], [1000, 40, false], [2000, 40, true]]:
		heat.turns = state[0]
		hall()
		main.player.position = Vector2(8, 8) * 32
		main._calculate_fov()
		main._turn_count = state[1] - 1
		await wait_turn()
		var come = foes()
		check("at degree %d one comes after %d turns%s" % [state[0] / 1000, state[1], ", looking for you" if state[2] else ""], come.size() == 1 and come[0].hunting == state[2], "%d" % come.size())
	heat.turns = 1000
	hall()
	main._turn_count = 49
	await wait_turn()
	check("and no longer after 50", foes().is_empty())

	heat.turns = 2000
	hall()
	# Walls between them: it has to know the way, not see it.
	for y in range(6, 40): main._map_data[26][y] = C.WALL
	main._setup_pathfinding()
	main._calculate_fov()
	var hunter = make("goblin", Vector2i(34, 20))
	heat.send(hunter)
	var twin = make("goblin", Vector2i(34, 24)) # one that was not sent
	main._turn_count = 1
	for i in 25: await wait_turn()
	var hunter_cell: Vector2i = main.tile_map.local_to_map(hunter.position)
	check("it comes round the wall to where you are", hunter_cell.y >= 38 or hunter_cell.x < 26, str(hunter_cell))
	check("while others wander about", main.tile_map.local_to_map(twin.position).x > 26)
	check("it can still be ambushed until it sees you", hunter.hunting != hunter.noticed_player)
	for i in 30:
		if hunter.noticed_player: break
		await wait_turn()
	await wait_turn()
	check("and hunts like any other once it has seen you", hunter.noticed_player and not hunter.hunting)

	# --- the wave
	heat.turns = 5099
	hall()
	main._turn_count = 1
	main._is_auto_exploring = true
	var hp = main.player.hp
	var victim = make("slime_giant", Vector2i(20, 21))
	victim.apply_effect("paralyze", {"duration": 9})
	main._map_data[19][20] = C.FLOOR
	await wait_turn()
	var marks = campaign.warning_cells.duplicate()
	check("degree 5: every 100 turns five tiles turn red", marks.size() == 5 and marks.has(Vector2i(20, 20)), str(marks))
	check("walking on by itself stops", not main._is_auto_exploring)
	check("nothing burns yet", main.player.hp >= hp and heat.turns == 5100)
	hp = main.player.hp
	var out = Heat.AROUND.map(func(way): return Vector2i(20, 20) + way).filter(func(cell): return not marks.has(cell) and cell != Vector2i(20, 21))
	main.player.position = Vector2(out[0]) * 32
	victim.position = Vector2(marks[0] if marks[0] != out[0] else marks[1]) * 32
	var victim_hp = victim.hp
	await wait_turn()
	check("one step out of it is enough", campaign.warning_cells.is_empty() and main.player.hp >= hp, "%d -> %d" % [hp, main.player.hp])
	check("it burns foes as well", not is_instance_valid(victim) or victim.hp < victim_hp)
	heat.turns = 5199
	hall()
	await wait_turn()
	hp = main.player.hp
	await wait_turn()
	check("staying put hurts", main.player.hp <= hp - 4, "%d -> %d" % [hp, main.player.hp])
	heat.turns = 5299
	hall()
	for way in Heat.AROUND: main._map_data[20 + way.x][20 + way.y] = C.WALL
	main._setup_pathfinding()
	await wait_turn()
	check("no wave where there is no way out", campaign.warning_cells.is_empty())
	heat.turns = 5399
	hall()
	for y in range(6, 44): if y != 20: for x in range(6, 44): main._map_data[x][y] = C.WALL
	main._setup_pathfinding()
	await wait_turn()
	check("in a corridor it lies across it", campaign.warning_cells == [Vector2i(20, 20)], str(campaign.warning_cells))
	campaign.warning_cells.clear()
	heat.turns = 5499
	hall()
	main.player.apply_status_effect("sleep", 5)
	await wait_turn()
	check("nor against someone who cannot move", campaign.warning_cells.is_empty())
	main.player.status_effects.clear()
	heat.turns = 4999 - 100
	hall()
	await wait_turn()
	check("none before degree 5", campaign.warning_cells.is_empty())

	# --- announcements and the line on the screen
	heat.turns = 899
	heat._announced = 0
	await wait_turn()
	check("100 turns ahead there is a warning", log_has("あと100ターンで夜が深まる。（夜の深さ 1）"))
	heat.turns = 999
	await wait_turn()
	check("and a line when it rises", log_has("夜がまた一段、深くなった。（夜の深さ 1）"))
	check("the screen shows it", campaign.heat_line.visible and campaign.heat_line.get_child(1).text == "夜の深さ 1" and campaign.heat_line.get_child(2).text == "次まで 1000", campaign.heat_line.get_child(2).text)

	# --- keepers and their cores
	campaign.cores.clear()
	main._floor_caches.clear()
	heat.turns = 2100
	await go(4, 0)
	var keeper = campaign._find_enemy("seal_warden_0")
	check("the keeper of a core grows too, without a fever", keeper.max_hp == roundi(campaign.SealWardens.HP * 1.16) and not keeper.fevered, str(keeper.max_hp))
	var so_far = heat.turns
	keeper.take_damage(9999, main.player)
	check("its core does not cool the furnace", campaign.cores == [0] and heat.degree() == 2 and heat.turns == so_far and not log_has("下がった"), "%s %d %d" % [campaign.cores, heat.degree(), heat.turns])
	check("and nothing says that it would", not log_has("道しるべの星を取れば"))

	# --- out on the road (Travel)
	await go(0, 0)
	for foe in get_nodes_in_group("enemies"): foe.free()
	var elapsed = campaign.elapsed_turns
	var counted = heat.turns
	main.player.road_steps = 0
	for i in 100:
		main._turn_count = 1 # nobody comes
		await main._end_player_turn(-1, "move")
	check("a step over open country is a turn to the night as well", heat.turns == counted + 100 and campaign.elapsed_turns == elapsed + 100, "%d %d" % [heat.turns - counted, campaign.elapsed_turns - elapsed])
	for i in 5: await main._end_player_turn(-1, "wait")
	check("and so is standing about there", heat.turns == counted + 105)
	heat.turns = 2999
	main.travel.walking = true
	main._turn_count = 1
	await main._end_player_turn(-1, "move")
	check("a deeper night stops a walk, and says how to go on", heat.degree() == 3 and not main.travel.walking and log_has("Shift+M で旅を続ける"))

	# --- saving
	heat.turns = 5099
	campaign.cores.clear()
	await go(3, 0)
	hall()
	var kept = make("goblin", Vector2i(35, 35))
	while not kept.fevered:
		kept.free()
		kept = make("goblin", Vector2i(35, 35))
		heat.warm(kept)
	kept.hunting = true
	var strength = kept.heat
	var numbers = [kept.enemy_name, kept.max_hp, kept.attack_power, kept.exp_reward]
	heat.threaten()
	var pending = campaign.warning_cells.duplicate()
	var saver = root.get_node("SaveManager")
	check("a game in the middle of it can be saved", saver.save_game(main.player, main, SAVE) and pending.size() == 5)
	heat.turns = 0
	campaign.warning_cells.clear()
	await main._load_game(SAVE)
	for i in 6: await process_frame
	var again = foes().filter(func(e): return e.fevered)
	check("loading brings back the heat and the wave", heat.turns == 5099 and campaign.warning_cells == pending, "%d %s" % [heat.turns, campaign.warning_cells])
	check("and the foe with its fever", again.size() == 1 and [again[0].enemy_name, again[0].max_hp, again[0].attack_power, again[0].exp_reward] == numbers and again[0].hunting and again[0].heat == strength and strength == 5, str(numbers))
	await go(2, 0)
	check("leaving the floor puts the wave out", campaign.warning_cells.is_empty())
	await go(3, 0)
	again = foes().filter(func(e): return e.fevered)
	check("coming back finds the same foe", again.size() == 1 and [again[0].enemy_name, again[0].max_hp, again[0].attack_power, again[0].exp_reward] == numbers, str(again.size()))
	var data = campaign.serialize()
	data.erase("heat_turns")
	data["elapsed_turns"] = 1234
	campaign.restore(data)
	check("an older save counts the turns it has", heat.turns == 1234)
	data["heat_turns"] = 5430
	data["cores"] = [0, 2, 3]
	campaign.restore(data)
	check("three cores in a save of today take nothing off", heat.turns == 5430, str(heat.turns))
	data.erase("cores_cool")
	campaign.restore(data)
	check("one from when they cooled is no hotter for being loaded", heat.turns == 3930 and heat.degree() == 3, str(heat.turns))
	data = campaign.serialize()
	campaign.restore(data)
	check("and only the first time", heat.turns == 3930, str(heat.turns))
	campaign.cores.clear()

	# --- the end
	heat.turns = 7000
	campaign.furnace_quiet = true
	campaign.refresh_objective()
	check("once the furnace is quiet the heat is gone", heat.degree() == 0 and not campaign.heat_line.visible)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
