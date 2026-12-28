extends "res://workdesk/staffs_test.gd"

# Blows that take a creature's turns away hurt every time, but take hold only
# about three times in ten, whoever strikes. And a dragon's blows can be seen:
# where they come from, and whom they strike.

const Holding = preload("res://actors/holding.gd")
const BlowEffect = preload("res://world/blow_effect.gd")
const LinkEffects = preload("res://world/link_effects.gd")

func share(of: Callable, times: int) -> float:
	var hits = 0
	for i in times: if of.call(): hits += 1
	return float(hits) / times

func held(who) -> bool: return who.status_effects.has("paralysis") or who.status_effects.has("paralyze") or who.status_effects.has(Frost.ID)

func effects() -> Array: return get_nodes_in_group("strike_effects").filter(func(e): return e.get_script() == BlowEffect and not e.is_queued_for_deletion())
func clear_effects(): for e in get_nodes_in_group("strike_effects"): e.free()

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
	player.intelligence = 10; player.dexterity = -100
	seed(11)
	check_chance()
	await check_ways()
	await check_dragon()
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)

func check_chance():
	check("three times in ten", Holding.CHANCE == 0.3 and Holding.chance == 0.3)
	var rate = share(func(): return Holding.takes(), 20000)
	check("so it comes out", absf(rate - 0.3) < 0.015, str(rate))
	rate = share(func(): return Holding.takes(0.2), 20000)
	check("a blow that promises less keeps to that", absf(rate - 0.2) < 0.015, str(rate))
	rate = share(func(): return Holding.takes(0.4), 20000)
	check("one that promised more, in an older save, does not", absf(rate - 0.3) < 0.015, str(rate))
	var over = []
	for file in DirAccess.get_files_at("res://actors/enemy/data"):
		var id = file.get_basename()
		var promised = EnemyDatabase.get_enemy_def(id).get("on_hit", {}).get("paralyze", {}).get("chance", 0.0)
		if promised > Holding.CHANCE: over.append(id)
	check("no creature promises more", over.is_empty(), str(over))
	for id in ["iceball", "freeze", "web_shot", "lightning"]: check("the text of %s says so" % id, "約3割" in SkillDatabase.get_skill_by_id(id).description)

	# Real spells on real foes, many times over.
	hall(); wear([])
	var foes = []
	for x in range(3, 6): for y in range(-1, 2): foes.append(foe(HERE + Vector2i(x, y), "goblin", 100000))
	var frozen = 0; var hurt_all = true
	for i in 60:
		for e in foes: e.status_effects.clear(); e.hp = e.max_hp
		main._apply_freeze_area(player, HERE + Vector2i(4, 0), SkillDatabase.get_skill_by_id("freeze"))
		for e in foes:
			hurt_all = hurt_all and e.hp < e.max_hp
			if held(e): frozen += 1
	check("of 540 foes under the ice about 162 freeze", absi(frozen - 162) < 45, str(frozen))
	check("and every one of them is hurt", hurt_all)
	var stunned = 0
	for i in 300:
		foes[0].status_effects.clear(); foes[0].hp = foes[0].max_hp
		main._apply_chain_lightning(player, foes[0], 5, 0, [])
		if held(foes[0]): stunned += 1
	check("lightning as before", absi(stunned - 90) < 35, str(stunned))
	clear_effects()

# Every way of holding somebody, when luck is wholly for it and wholly against it.
func check_ways():
	for luck in [0.0, 1.0]:
		Holding.chance = luck
		var takes = luck == 1.0
		var word = "holds" if takes else "does not hold"
		for id in ["iceball", "freeze", "web_shot"]:
			hall(); wear([])
			var e = foe(HERE + Vector2i(3, 0))
			await cast(id, cell(e))
			check("%s %s" % [id, word], held(e) == takes, str(e.status_effects))
			check("%s hurts all the same" % id, hurt(e) > 0 or int(SkillDatabase.get_skill_by_id(id).get("damage", 0)) == 0)
		for id in ["web_shot", "paralyze_touch", "lightning"]:
			hall()
			var e = foe(HERE + Vector2i(1, 0)); e.skill_id = id
			await main._execute_enemy_skill_v2(e, HERE)
			check("a foe's %s %s" % [id, word], held(player) == takes, str(player.status_effects))
			check("a foe's %s hurts all the same" % id, player.hp < player.max_hp)
			hall()
			e = foe(HERE + Vector2i(1, 0)); e.skill_id = id
			var other = foe(HERE + Vector2i(2, 0))
			await main._execute_enemy_skill_v2(e, HERE + Vector2i(2, 0))
			check("nor is it otherwise between two others (%s)" % id, held(other) == takes, str(other.status_effects))
		hall()
		var mushroom = foe(HERE + Vector2i(1, 0), "poison_mushroom")
		check("the mushroom still has it in it", mushroom.on_hit_effects.has("paralyze"))
		mushroom.on_hit_effects.paralyze.chance = 1.0; mushroom.hit_rate = 1.0; player.dexterity = -100
		for i in 6: if player.hp == player.max_hp: await main._handle_attack(mushroom, player)
		check("a stunning blow %s" % word, held(player) == takes, str(player.status_effects))
		hall()
		var e = foe(HERE + Vector2i(3, 0)); e.apply_effect("burn", {"duration": 5, "damage": 1})
		await cast("iceball", cell(e))
		check("ice puts out a fire either way", not e.status_effects.has("burn"))
	Holding.chance = Holding.CHANCE

func check_dragon():
	Holding.chance = 0.0
	hall(); clear_effects()
	var at = HERE + Vector2i(-4, -3)
	var dragon = foe(at, "dragon"); dragon.skill_id = "lightning"; dragon.hit_rate = 1.0
	var by = foe(HERE + Vector2i(1, 1))
	await main._execute_enemy_skill_v2(dragon, HERE)
	var seen = effects()
	check("its lightning is drawn, and leaps on to whoever stands beside", seen.size() == 2, str(seen.size()))
	var first = seen.filter(func(e): return e.source == at)
	check("from the dragon to the player", first.size() == 1 and first[0].struck == [HERE], str(first))
	if first.size() == 1:
		var squares = first[0].core.keys().map(func(s): return Vector2(s) * BlowEffect.BLOCK)
		var a = Vector2(at) * 32 + Vector2(16, 16); var b = Vector2(HERE) * 32 + Vector2(16, 16)
		var gaps = []
		for i in range(2, 18):
			var point = a.lerp(b, i / 20.0)
			gaps.append(squares.map(func(s): return s.distance_to(point)).min())
		check("without a gap on the way", gaps.max() < 16.0, str(gaps.max()))
		check("and lands beside the player, not on top of them", squares.map(func(s): return s.distance_to(b)).min() > 4.0)
	check("the other is lit as well", seen.any(func(e): return e.struck == [HERE + Vector2i(1, 1)]))
	check("both are hurt", player.hp < player.max_hp and hurt(by) > 0)
	for i in 80: if not effects().is_empty(): await process_frame
	await create_timer(1.5).timeout
	check("then it is over", effects().is_empty(), str(effects().size()))
	check("it only ever fades", range(20).all(func(i): return BlowEffect.strength(i * 0.05 + 0.05) <= BlowEffect.strength(i * 0.05)))

	hall(); clear_effects()
	dragon = foe(HERE + Vector2i(-1, 0), "dragon"); dragon.hit_rate = 1.0
	for i in 8: if player.hp == player.max_hp: await main._handle_attack(dragon, player)
	check("its claws leave marks on whoever they hit", player.hp < player.max_hp and effects().size() == 1 and effects()[0].struck == [HERE] and effects()[0].tints == BlowEffect.CLAW, str(effects().size()))
	hall(); clear_effects()
	var goblin = foe(HERE + Vector2i(-1, 0)); goblin.hit_rate = 1.0
	for i in 8: if player.hp == player.max_hp: await main._handle_attack(goblin, player)
	check("a goblin has none", player.hp < player.max_hp and effects().is_empty())

	hall(); clear_effects()
	for y in main.MAP_HEIGHT: main._map_data[30][y] = 0
	dragon = foe(Vector2i(36, 20), "dragon"); dragon.skill_id = "lightning"
	foe(Vector2i(39, 20))
	main._setup_pathfinding(); main._calculate_fov()
	await main._execute_enemy_skill_v2(dragon, Vector2i(39, 20))
	check("what happens out of sight is not shown", effects().is_empty(), str(effects().size()))
	hall(); wear([]); clear_effects()
	var target = foe(HERE + Vector2i(4, 0))
	await cast("lightning", cell(target))
	check("the player's own lightning is drawn the same way", effects().any(func(e): return e.source == HERE and e.struck == [HERE + Vector2i(4, 0)]), str(effects().size()))
	clear_effects()
	Holding.chance = Holding.CHANCE
