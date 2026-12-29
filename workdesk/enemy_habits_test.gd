extends SceneTree

# Every kind of foe fights in its own way: those who shoot keep away, and the
# others flit, lie in wait, charge, call for help ... (Habits).

const Habits = preload("res://actors/enemy/habits.gd")
const Epithets = preload("res://actors/enemy/epithets.gd")
const FurnaceHeat = preload("res://world/furnace_heat.gd")
const SAVE = "user://enemy_habits_test.cfg"
const HOME := Vector2i(20, 20)
var fails := 0
var main
var P

func _initialize(): call_deferred("run")

func check(what: String, ok: bool, detail = ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok else " -> " + str(detail)))
	if not ok: fails += 1

func log_text() -> String: return root.get_node("LogUI").log_rich_label.get_parsed_text()
func cell(who) -> Vector2i: return main.tile_map.local_to_map(who.position)
func gap(who) -> int: return Habits._gap(cell(who), cell(P))

# One big empty room.
func arena():
	for group in ["enemies", "npcs", "items"]:
		for one in get_nodes_in_group(group): one.free()
	main.corpse_manager.clear_all()
	for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT:
		main._map_data[x][y] = main.CellType.FLOOR if x > 2 and y > 2 and x < 47 and y < 47 else main.CellType.WALL
	main._traps.clear()
	main._hazards.clear()
	main.terrain_features.clear_all()
	main._setup_pathfinding()
	stand(HOME)

func fill(box: Rect2i, kind: int):
	for x in range(box.position.x, box.end.x): for y in range(box.position.y, box.end.y): main._map_data[x][y] = kind
	main._setup_pathfinding()
	stand(cell(P))

func stand(at: Vector2i):
	P.position = Vector2(at) * 32
	P.max_hp = 9000; P.hp = 9000
	P.status_effects.clear()
	main._calculate_fov()
	main._draw_map()

func foe(id: String, off: Vector2i, awake := true):
	var one = main.EnemyScene.instantiate()
	one.apply_definition(EnemyDatabase.get_enemy_def(id))
	one.position = Vector2(HOME + off) * 32
	one.hit_rate = 1.0
	one.noticed_player = awake
	one.add_to_group("enemies"); one.add_to_group("entities")
	main.add_child(one)
	main.visibility_manager.update_single_entity_visibility(one)
	return one

func turn(who = null) -> int: # what the player lost by it
	P.hp = 9000; P.hunger = 100; P.status_effects.clear()
	await main._end_player_turn(-1, "wait")
	return 9000 - P.hp

func run():
	seed(5)
	Epithets.chance = 0.0
	preload("res://actors/holding.gd").chance = 0.0 # or a web may cost you turns
	root.get_node("GameState").set_class_stats(0)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main); current_scene = main
	for i in 12: await process_frame
	main.set_process(false)
	main._change_floor(3, 0)
	for i in 3: await process_frame
	P = main.player

	check("every kind in the list exists, and every habit has its words", Habits.OF_KIND.keys().all(func(id): return EnemyDatabase.get_enemy_def(id).get("hp", 0) > 0) and Habits.OF_KIND.values().all(func(habit): return Habits.ABOUT.has(habit)))
	await shooters()
	await flitters()
	await slow_ones()
	await stayers()
	await rushers()
	await company()
	await others()
	await kept()
	print("failures=", fails)
	quit(1 if fails else 0)

# ------------------------------------------------------------ those who shoot

func shooters():
	for id in ["skeleton_archer", "ice_spirit", "spark_slime", "squid_deep", "flame_scatterer", "ember_drake"]:
		arena()
		var one = foe(id, Vector2i(3, 0))
		check(id + " keeps away", Habits.of(one) == Habits.AWAY, Habits.of(one))
		one.skill_cooldown = 9
		var nearest = 9
		var blows = 0
		if id != "flame_scatterer":
			for i in 6:
				blows += await turn()
				nearest = mini(nearest, gap(one))
			check(id + " waits for its next shot at a distance", nearest >= 3 and gap(one) <= one.attack_range and blows == 0, [nearest, gap(one), blows])
		one.position = Vector2(HOME + Vector2i(1, 0)) * 32
		one.skill_cooldown = 9
		one.habit.clear()
		await turn()
		check(id + " gives ground when it is stood next to", gap(one) == 2, gap(one))

	arena()
	var one = foe("skeleton_archer", Vector2i(4, 0))
	var lost = await turn()
	check("with an arrow ready it shoots", lost > 0 and gap(one) == 4 and one.skill_cooldown == one.max_skill_cooldown, [lost, gap(one), one.skill_cooldown])

	# Chased by one who is always at its heels: two steps, then it has to stand.
	arena()
	one = foe("skeleton_archer", Vector2i(1, 0))
	var ran = []
	for i in 9:
		one.skill_cooldown = 9
		var before = cell(one)
		await turn()
		ran.append(cell(one) != before)
		if gap(one) > 1:
			P.position += Vector2((cell(one) - cell(P)).sign()) * 32
			main._calculate_fov()
	check("chased, it runs two steps and then stands for a while", ran == [true, true, false, false, false, false, false, false, true], ran)

	# Its back to the wall it fights.
	arena()
	fill(Rect2i(HOME.x + 2, HOME.y - 3, 1, 7), main.CellType.WALL)
	fill(Rect2i(HOME.x + 1, HOME.y - 1, 1, 1), main.CellType.WALL)
	fill(Rect2i(HOME.x + 1, HOME.y + 1, 1, 1), main.CellType.WALL)
	one = foe("skeleton_archer", Vector2i(1, 0))
	one.skill_cooldown = 9
	lost = await turn()
	check("cornered, it strikes", cell(one) == HOME + Vector2i(1, 0) and lost > 0, [cell(one), lost])
	var full = one.attack_power
	one.attack_power = 101
	P.defense_power = 0
	lost = await turn()
	check("but with half its strength", lost > 0 and lost <= 51 and one.attack_power == 101, [lost, one.attack_power])
	one.attack_power = full

	# No arrow in a fellow's back.
	arena()
	one = foe("skeleton_archer", Vector2i(4, 0))
	var fellow = foe("goblin", Vector2i(2, 0))
	fellow.status_effects["rooted"] = {"duration": 99}
	var whole = fellow.hp
	lost = 0
	for i in 5: lost += await turn()
	check("it looks for a clear line instead of hitting its own", fellow.hp == whole and lost > 0 and cell(one).y != HOME.y, [fellow.hp, whole, lost, cell(one)])

	arena()
	one = foe("skeleton_archer", Vector2i(9, 0))
	for i in 4: await turn()
	check("from too far it comes nearer, but no nearer than it must", gap(one) == 5, gap(one))

	arena()
	fill(Rect2i(HOME.x - 3, HOME.y - 3, 7, 7), main.CellType.FLOOR)
	one = foe("skeleton_archer", Vector2i(1, 0))
	for way in Habits.AROUND: if gap_at(HOME + Vector2i(1, 0) + way) == 2 and way != Vector2i(1, 1): main._traps[HOME + Vector2i(1, 0) + way] = {"type": "spike", "is_revealed": true}
	main._setup_pathfinding()
	one.skill_cooldown = 9
	await turn()
	check("it does not step back onto a trap that shows", cell(one) == HOME + Vector2i(2, 1), cell(one))

	arena()
	var mage = main._spawn_single_npc(EnemyDatabase.get_enemy_def("stray_mage"), Vector2(HOME + Vector2i(6, 0)) * 32)
	check("a stray mage keeps away too; the villagers have no such ways", Habits.of(mage) == Habits.AWAY and Habits.of(main._spawn_single_npc(EnemyDatabase.get_enemy_def("guard"), Vector2(HOME + Vector2i(9, 9)) * 32)) == "")

func gap_at(at: Vector2i) -> int: return Habits._gap(at, HOME)

# --------------------------------------------------------- those who come and go

func flitters():
	for id in ["bat", "crystal_shard", "ember_lizard", "blood_bat"]:
		arena()
		var one = foe(id, Vector2i(1, 0))
		var steps = 2 if id == "blood_bat" else 1
		var bites = []
		var gaps = []
		for i in 6:
			bites.append(await turn() > 0)
			gaps.append(gap(one))
		if steps == 1: check(id + " bites, starts back and bites as it returns", bites == [true, false, true, false, true, false] and gaps == [1, 2, 1, 2, 1, 2], [bites, gaps])
		else: check(id + " goes two steps back", bites == [true, false, false, true, false, false] and gaps == [1, 2, 3, 1, 2, 3], [bites, gaps])
	arena()
	var one = foe("bat", Vector2i(2, 0))
	var lost = await turn()
	check("the first time it only comes up to you", gap(one) == 1 and lost == 0, [gap(one), lost])

	arena()
	one = foe("prankster_imp", Vector2i(1, 0))
	await turn()
	var after = []
	for i in 3:
		await turn()
		after.append(gap(one))
	check("the imp plays its trick and is off", after == [2, 3, 4], after)

func slow_ones():
	for id in ["slime_giant", "leaf_slime", "poison_mushroom"]:
		arena()
		var one = foe(id, Vector2i(7, 0))
		for i in 6: await turn()
		check(id + " takes a step every second turn", gap(one) == 4, gap(one))
	arena()
	var one = foe("slime_giant", Vector2i(1, 0))
	var hits = 0
	for i in 4: hits += int(await turn() > 0)
	check("but it strikes every turn", hits == 4, hits)
	arena()
	var straight = 0
	for n in 12:
		one = foe("hitodama", Vector2i(8, 0))
		for i in 6: await turn()
		straight += int(gap(one) <= 2)
		one.free()
	check("a drifter seldom comes by the straightest way", straight < 9, straight)

# ---------------------------------------------------------- those who stay put

func stayers():
	arena()
	var one = foe("animated_armor", Vector2i(9, 0))
	for i in 3: await turn()
	check("a guard lets you be when you are far from its post", cell(one) == HOME + Vector2i(9, 0), cell(one))
	stand(HOME + Vector2i(4, 0))
	for i in 2: await turn()
	check("comes at you within its ground", cell(one) == HOME + Vector2i(7, 0), cell(one))
	stand(HOME)
	for i in 4: await turn()
	check("and goes back to its post", cell(one) == HOME + Vector2i(9, 0), cell(one))
	one.take_damage(3, P, ["normal"])
	for i in 5: await turn()
	check("wounded from afar, it comes after you", gap(one) <= 4, gap(one))

	arena()
	one = foe("animated_armor", Vector2i(13, 0), false)
	one.hunting = true
	for i in 8: await turn()
	check("one that was drawn here comes, post or not", gap(one) <= 5, gap(one))

	arena()
	one = foe("spider", Vector2i(7, 0))
	for i in 4: await turn()
	check("a spider waits", cell(one) == HOME + Vector2i(7, 0), cell(one))
	stand(HOME + Vector2i(3, 0))
	await turn()
	check("until you are within its web's reach", one.skill_cooldown == 10 and log_text().contains("土蜘蛛 は糸を吐いた！"), one.skill_cooldown)
	for i in 3: await turn()
	check("then it comes to bite", gap(one) == 1, gap(one))

# --------------------------------------------------------- those who rush at you

func rushers():
	arena()
	var one = foe("red_orc", Vector2i(4, 0))
	var lost = await turn()
	var aim = one.habit.get("aim", [])
	check("a red ogre braces itself first", lost == 0 and gap(one) == 4 and aim.size() == Habits.CHARGE_RUN and aim.has(HOME), [lost, gap(one), aim])
	check("and it is said and shown", log_text().contains("赤鬼が身構えた！") and Habits.mark(one) == "突進！")
	lost = await turn()
	check("then it runs you down and throws you back", lost > 0 and cell(P) == HOME + Vector2i(-2, 0) and cell(one) == HOME + Vector2i(1, 0), [lost, cell(P), cell(one)])
	check("and does not do it again at once", int(one.habit.wait) == Habits.CHARGE_EVERY and not one.habit.has("aim"))

	arena()
	fill(Rect2i(HOME.x - 2, HOME.y, 1, 1), main.CellType.WALL)
	one = foe("minotaur", Vector2i(3, 0))
	await turn()
	stand(HOME + Vector2i(0, 1))
	lost = await turn()
	check("sidestepped, it runs into the wall and is dazed", lost == 0 and cell(one) == HOME + Vector2i(-1, 0) and int(one.habit.get("dazed", 0)) == 2 and Habits.mark(one) == "目を回している", [lost, cell(one), one.habit])
	lost = await turn() + await turn()
	check("for two turns", lost == 0 and int(one.habit.dazed) == 0)
	lost = await turn()
	check("and then it fights again", lost > 0, lost)

	arena()
	one = foe("minotaur", Vector2i(4, 0))
	foe("skeleton", Vector2i(2, 0)).status_effects["rooted"] = {"duration": 9}
	await turn()
	check("it does not set out through its own", not one.habit.has("aim"))
	arena()
	one = foe("minotaur", Vector2i(4, 1))
	await turn()
	check("nor when you are not in line", not one.habit.has("aim"))

	arena()
	one = foe("giant_mantis", Vector2i(3, 1))
	lost = await turn()
	check("a mantis raises its sickles", lost == 0 and gap(one) == 3 and Habits.mark(one) == "構え！" and log_text().contains("大カマキリが鎌を構えた！"), [lost, gap(one)])
	lost = await turn()
	check("and leaps and strikes in one", lost > 0 and gap(one) == 1, [lost, gap(one)])
	arena()
	one = foe("giant_mantis", Vector2i(3, 0))
	await turn()
	stand(HOME + Vector2i(-2, 0))
	lost = await turn()
	check("out of its reach nothing comes of it", lost == 0 and gap(one) >= 4 and Habits.mark(one) == "", [lost, gap(one)])

	arena()
	one = foe("merman", Vector2i(3, 0))
	await turn()
	check("a merman on land just walks up", gap(one) == 2 and Habits.mark(one) == "", gap(one))
	arena()
	fill(Rect2i(HOME.x + 2, HOME.y - 2, 5, 5), main.CellType.WATER)
	one = foe("merman", Vector2i(3, 0))
	await turn()
	lost = await turn()
	check("from the water it leaps", lost > 0 and gap(one) == 1, [lost, gap(one)])

# ----------------------------------------------------- those who are not alone

func company():
	arena()
	var one = foe("goblin", Vector2i(1, 0))
	var fellow = foe("orc", Vector2i(11, 0), false)
	fill(Rect2i(HOME.x + 7, HOME.y - 6, 1, 6), main.CellType.WALL)
	fill(Rect2i(HOME.x + 7, HOME.y + 1, 1, 6), main.CellType.WALL)
	fellow.habit["hp"] = fellow.hp
	fellow.status_effects["rooted"] = {"duration": 99}
	one.hp = one.max_hp / 2
	await turn()
	check("a wounded goblin runs for help", gap(one) == 2 and log_text().contains("小鬼が、仲間を呼びに走りだした！"), gap(one))
	for i in 9: if not one.habit.get("called", false): await turn()
	check("and brings it", one.habit.get("called", false) and fellow.noticed_player and log_text().contains("仲間が1匹こちらに気づいた！"), [one.habit, fellow.noticed_player])
	arena()
	one = foe("goblin", Vector2i(1, 0))
	one.hp = 3
	check("with nobody to call it fights on", await turn() > 0 and gap(one) == 1)

	arena()
	fill(Rect2i(HOME.x + 1, HOME.y - 1, 8, 1), main.CellType.WALL)
	fill(Rect2i(HOME.x + 1, HOME.y + 1, 8, 1), main.CellType.WALL)
	var small = foe("zakomushi", Vector2i(3, 0))
	one = foe("orc", Vector2i(4, 0))
	small.status_effects["paralyze"] = {"duration": 5}
	await turn()
	check("an ogre shoves a weaker one aside in a passage", cell(one) == HOME + Vector2i(3, 0) and cell(small) == HOME + Vector2i(4, 0), [cell(one), cell(small)])

	arena()
	var archer = foe("skeleton_archer", Vector2i(5, 0))
	one = foe("skeleton", Vector2i(8, 1))
	for i in 5: await turn()
	check("a skeleton stands by an archer, out of its line", Habits._gap(cell(one), cell(archer)) == 1 and not cell(one) in main._get_line_points(cell(archer), HOME), [cell(one), cell(archer)])
	one.take_damage(1, P, ["normal"])
	for i in 6: await turn()
	check("until it is hurt", gap(one) == 1, gap(one))
	arena()
	one = foe("skeleton", Vector2i(6, 0))
	for i in 5: await turn()
	check("by itself it comes straight at you", gap(one) == 1, gap(one))

func others():
	arena()
	var one = foe("shadow", Vector2i(1, 0))
	var lost = await turn()
	check("a shadow strikes and is behind you", lost > 0 and cell(one) == HOME + Vector2i(-1, 0), [lost, cell(one)])
	arena()
	fill(Rect2i(HOME.x - 1, HOME.y - 1, 1, 3), main.CellType.WALL)
	one = foe("shadow", Vector2i(1, 0))
	await turn()
	check("with a wall at your back it finds no such place", cell(one).x >= HOME.x, cell(one))

	arena()
	one = foe("grim_reaper", Vector2i(7, 0))
	var nearest = 9
	for i in 9:
		lost += await turn()
		nearest = mini(nearest, gap(one))
	check("a reaper keeps its distance while you are well", nearest == 4 and gap(one) in [3, 4], [nearest, gap(one)])
	P.max_hp = 20000
	await main._end_player_turn(-1, "wait")
	check("it makes up its mind when you are weak", one.habit.get("roused", false) and Habits.hurries(one) and log_text().contains("死神が鎌を振り上げた！"))
	one.position = Vector2(HOME + Vector2i(6, 0)) * 32
	await main._end_player_turn(-1, "wait")
	check("and then takes two steps a turn", gap(one) == 4, gap(one))
	P.max_hp = 9000

	arena()
	one = foe("root_eater", Vector2i(1, 0))
	fill(Rect2i(HOME.x + 5, HOME.y, 1, 1), main.CellType.GRASS)
	one.hp = 8
	for i in 5: await turn()
	check("a wounded root eater goes to eat", one.hp > 8 and main._map_data[HOME.x + 5][HOME.y] == main.CellType.FLOOR, [one.hp, cell(one)])

	arena()
	one = foe("dragon", Vector2i(1, 0))
	one.skill_cooldown = 8
	one.hp = one.max_hp / 2
	for i in 3: await turn()
	check("a wounded dragon takes off", gap(one) == 4 and one.skill_cooldown <= 0, [gap(one), one.skill_cooldown])
	lost = await turn()
	check("and calls down lightning", lost > 0 and one.skill_cooldown == 8, [lost, one.skill_cooldown])

	# In terror nobody keeps to a plan.
	arena()
	one = foe("red_orc", Vector2i(4, 0))
	await turn()
	one.fear = 90
	await turn()
	check("fear makes it forget the charge", not one.habit.has("aim") and gap(one) == 5, [one.habit, gap(one)])

	arena()
	one = foe("skeleton_archer", Vector2i(3, 0))
	one.status_effects["rooted"] = {"duration": 9}
	one.position = Vector2(HOME + Vector2i(1, 0)) * 32
	one.skill_cooldown = 9
	check("one that is held fast fights where it is", await turn() > 0 and gap(one) == 1)

	arena()
	one = foe("bat", Vector2i(1, 0))
	Epithets.unpack(one, {"prefix": "swift", "suffix": "", "raging": false, "told": true})
	var bites = 0
	for i in 6: bites += int(await turn() > 0)
	check("a quick bat does not bite more often than others", bites == 3, bites)

# ------------------------------------------------------ saves, looks and words

func kept():
	arena()
	var one = foe("red_orc", Vector2i(4, 0))
	await turn()
	var state = FurnaceHeat.pack(one)
	var other = foe("red_orc", Vector2i(9, 9))
	FurnaceHeat.unpack(other, state)
	check("what it is about to do is kept", other.habit == one.habit and other.habit.aim.size() == Habits.CHARGE_RUN)
	FurnaceHeat.unpack(other, {"heat": 0})
	check("and older saves know nothing of it", other.habit == {})
	root.get_node("SaveManager").save_game(P, main, SAVE)
	await main._load_game(SAVE)
	for i in 6: await process_frame
	P = main.player
	var back = get_nodes_in_group("enemies").filter(func(e): return e.habit.has("aim"))
	check("a saved game keeps the charge", back.size() == 1 and back[0].habit.aim.has(HOME), back.size())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	arena()
	one = foe("bat", Vector2i(2, 0))
	check("looking at it tells its ways", Habits.describe(one).begins_with("動き：噛みついては"))
	check("those with ways of their own are left alone", ["mimic", "turnback_statue", "candle_eater", "gravekeeper", "seal_warden_0", "furnace_guardian", "heavy_star"].all(func(id): return Habits.of(foe(id, Vector2i(12, 12))) == ""))
