extends SceneTree

# Foes that evolve: by eating the dead for thirty turns, or by killing a person;
# what becomes of them, how the player hears of it, and that it is all kept.

const Evolution = preload("res://actors/enemy/evolution.gd")
const Epithets = preload("res://actors/enemy/epithets.gd")
const SAVE = "user://evolution_test.cfg"
var fails := 0
var main
var P

func _initialize(): call_deferred("run")

func check(what: String, ok: bool, detail = ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok else " -> " + str(detail)))
	if not ok: fails += 1

func log_text() -> String: return root.get_node("LogUI").log_rich_label.get_parsed_text()
func cell(who) -> Vector2i: return main.tile_map.local_to_map(who.position)

# One big empty room, with a wall down the middle: the player to the left of it.
func arena():
	for group in ["enemies", "npcs", "items"]:
		for one in get_nodes_in_group(group): one.free()
	main.corpse_manager.clear_all()
	for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT:
		main._map_data[x][y] = main.CellType.FLOOR if x > 2 and y > 2 and x < 47 and y < 47 and (x != 24 or y > 44) else main.CellType.WALL
	main._traps.clear()
	main._hazards.clear()
	main._setup_pathfinding()
	stand(Vector2i(10, 20))

func stand(at: Vector2i):
	P.position = Vector2(at) * 32
	P.hp = P.max_hp
	main._calculate_fov()
	main._draw_map()

func foe(id: String, at: Vector2i):
	var one = main.EnemyScene.instantiate()
	one.apply_definition(EnemyDatabase.get_enemy_def(id))
	main.campaign.heat.warm(one, false)
	one.position = Vector2(at) * 32
	one.add_to_group("enemies"); one.add_to_group("entities")
	main.add_child(one)
	return one

func person(id: String, at: Vector2i): return main._spawn_single_npc(EnemyDatabase.get_enemy_def(id), Vector2(at) * 32)
func body(at: Vector2i, id := "goblin", name := "小鬼"): return main.corpse_manager.add_corpse(id, name, Vector2(at) * 32)
func turns(n: int):
	for i in n:
		P.hp = P.max_hp
		P.hunger = 100
		await main._end_player_turn(-1, "wait")

func run():
	seed(11)
	Epithets.chance = 0.0
	root.get_node("GameState").set_class_stats(0)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main); current_scene = main
	for i in 12: await process_frame
	P = main.player

	# --- who becomes what
	var all = Evolution.BY_EATING.merged(Evolution.BY_KILLING)
	check("every kind and every form is known", all.keys().all(func(id): return EnemyDatabase.get_enemy_def(id).get("hp", 0) > 0) and all.values().all(func(id): return EnemyDatabase.get_enemy_def(id).get("hp", 0) > 0))
	check("one way to a kind", Evolution.BY_EATING.keys().all(func(id): return not Evolution.BY_KILLING.has(id)))
	check("no kind goes round in circles", all.keys().all(func(id):
		var seen = [id]
		while all.has(seen.back()):
			if all[seen.back()] in seen: return false
			seen.append(all[seen.back()])
		return true))
	var born = {}
	for branch in EnemyDatabase.SPAWN_TABLES: for part in EnemyDatabase.SPAWN_TABLES[branch]: for id in part.pool: born[id] = true
	check("the new forms are met by evolution alone", Evolution.FORMS.keys().all(func(id): return not born.has(id) and id in all.values()))
	for branch in [0, 1, 2, 3, 4, 5]: for floor_number in [1, 3, 5]:
		var here = EnemyDatabase.get_enemy_definitions(floor_number, branch).map(func(kind): return kind.id)
		check("branch %d floor %d has some that evolve" % [branch, floor_number], here.any(func(id): return all.has(id)), here)
	var looks = {}
	for id in EnemyDatabase._get_enemy_map():
		if EnemyDatabase.get_enemy_def(id).get("is_npc", false) or id == "fallen_hero": continue
		var one = foe(id, Vector2i(5, 5))
		looks[id] = one.get_node("Sprite2D").texture.get_image().get_data().hex_encode()
		one.free()
	check("each new form has a look of its own", Evolution.FORMS.keys().all(func(id): return looks.values().count(looks[id]) == 1))
	var font: Font = load("res://assets/fonts/WDXLLubrifontJPN-Regular.ttf")
	check("the font can write their names", Evolution.FORMS.values().all(func(form): return range(form.name.length()).all(func(i): return font.has_char(form.name.unicode_at(i)))))

	# --- the meal, unseen
	main._change_floor(3, 0, false)
	for i in 6: await process_frame
	arena()
	var bug = foe("zakomushi", Vector2i(26, 20))
	var dead = body(Vector2i(29, 20))
	var old = [bug.max_hp, bug.attack_power, bug.exp_reward]
	await turns(3)
	check("the smell draws it", cell(bug) == Vector2i(29, 20), cell(bug))
	await turns(1)
	check("it begins its meal", Evolution.is_eating(bug) and Evolution.turns_left(bug) == 29, bug.growth)
	check("the player hears it from afar", "死体をかじる音がする" in log_text())
	await turns(28)
	check("not before thirty turns", bug.enemy_id == "zakomushi" and main.corpse_manager.corpses.has(dead), bug.growth)
	main._current_path = [Vector2i(11, 20)]
	bug.hp = bug.max_hp - 3
	bug.turns_since_damage = 0
	await turns(1)
	check("then it has evolved", bug.enemy_id == "giant_mantis" and bug.enemy_name == "大カマキリ" and bug.growth.from == ["zakomushi"], bug.enemy_id)
	check("the body is gone", main.corpse_manager.corpses.is_empty())
	check("it has grown, within bounds", bug.max_hp >= roundi(old[0] * 1.35) and bug.max_hp <= old[0] * 2 and bug.attack_power > old[1] and bug.attack_power <= ceili(old[1] * 1.6) and bug.exp_reward > old[2], [old, bug.max_hp, bug.attack_power, bug.exp_reward])
	check("its wounds are still there", bug.max_hp - bug.hp == 3, bug.max_hp - bug.hp)
	check("it has the nature of its new kind", is_equal_approx(bug.penetration_rate, 0.6) and bug.resistances == ["water"])
	check("the player is told where", "見えない所（東、およそ19マス先）で、雑魚虫が小鬼の死体を食べ尽くし、大カマキリに進化した！" in log_text(), log_text().right(200))
	var notice = root.get_node_or_null("SkillLearnedNotice")
	await process_frame
	var said = "" if notice == null else " ".join(notice.find_children("*", "Label", true, false).map(func(l): return l.text))
	check("and sees a notice", "雑魚虫 → 大カマキリ" in said and "見えない所で" in said and "東、およそ19マス先" in said, said)
	check("whoever walked by themselves stops", main._current_path.is_empty())
	var mini_map = main.minimap_controller._minimap_image
	check("the small map shows the place", mini_map.get_pixel(29, 20).is_equal_approx(Color(Evolution.MARK, 1.0)) and Evolution.marked(main) == [bug], mini_map.get_pixel(29, 20))
	stand(Vector2i(25, 20))
	Evolution.tick(main)
	check("until the player has had a look", Evolution.marked(main).is_empty() and not main.minimap_controller._minimap_image.get_pixel(29, 21).is_equal_approx(Color(Evolution.MARK, 1.0)))

	# --- seen, disturbed
	arena()
	var slime = foe("leaf_slime", Vector2i(16, 20))
	body(Vector2i(16, 20))
	stand(Vector2i(10, 40))
	await turns(2)
	check("the player sees it begin only when it is in view", not "若葉粘液が死体を食べ始めた" in log_text())
	stand(Vector2i(10, 20))
	await turns(1)
	check("over its meal it does not notice one six tiles off", Evolution.is_eating(slime) and not slime.noticed_player, [slime.growth, slime.noticed_player])
	var chips = Conditions.of_creature(slime, main).filter(func(c): return c.id == "eating")
	check("how long it takes is shown", chips.size() == 1 and chips[0].turns == 27 and "大粘液" in chips[0].short, chips)
	check("and what comes of it, for those who look", "死体をあと27ターン食べると、大粘液に進化する" in Evolution.describe(slime, main), Evolution.describe(slime, main))
	check("a bar on it fills up", slime.has_node("MealBar"))
	slime.take_damage(1, P)
	await turns(1)
	check("struck, it leaves its meal", not Evolution.is_eating(slime) and slime.enemy_id == "leaf_slime" and not slime.has_node("MealBar"))
	check("but keeps what it has eaten", Evolution.turns_left(slime) == 27)
	slime.free()
	main.corpse_manager.clear_all()
	var near = foe("leaf_slime", Vector2i(16, 20))
	body(Vector2i(16, 20))
	stand(Vector2i(10, 40))
	await turns(2)
	stand(Vector2i(13, 20))
	await turns(1)
	check("three tiles off it notices", near.noticed_player and not Evolution.is_eating(near))
	near.noticed_player = false
	near.free()
	main.corpse_manager.clear_all()
	stand(Vector2i(19, 20))
	var blinded = foe("leaf_slime", Vector2i(16, 20))
	blinded.status_effects["blind"] = {"duration": 5}
	body(Vector2i(16, 20))
	await turns(1)
	check("the player sees it begin", "若葉粘液が死体を食べ始めた" in log_text())
	arena()
	var hungry = foe("bat", Vector2i(30, 20))
	foe("goblin", Vector2i(33, 20)).status_effects["paralyze"] = {"duration": 99}
	body(Vector2i(33, 20))
	await turns(4)
	check("nobody eats where somebody stands", not Evolution.is_eating(hungry))
	arena()
	var hero = body(Vector2i(31, 20))
	hero.hero = "somebody"
	var other = foe("spider", Vector2i(30, 20))
	check("fallen heroes are let be", Evolution._meal(other, main).is_empty())
	hero.hero = ""
	check("others are not", not Evolution._meal(other, main).is_empty())
	main.corpse_manager.clear_all()
	body(Vector2i(45, 20))
	check("what is too far off is not smelled", Evolution._meal(other, main).is_empty())

	# --- one at a time
	arena()
	var first_one = foe("bat", Vector2i(30, 20))
	var second_one = foe("spider", Vector2i(35, 30))
	body(Vector2i(30, 20))
	body(Vector2i(35, 30))
	await turns(2)
	check("only one eats at a time", Evolution.is_eating(first_one) and not Evolution.is_eating(second_one))
	Evolution.become(first_one, "blood_bat", main)
	check("and none while one that has eaten its fill is about", not Evolution._is_free_to_eat(second_one, main))
	first_one.free()
	check("once it is gone they come again", Evolution._is_free_to_eat(second_one, main))

	# --- those who kill
	arena()
	var killer = foe("goblin", Vector2i(30, 20))
	var victim = person("villager", Vector2i(31, 20))
	victim.take_damage(999, killer)
	await process_frame
	check("killing a resident makes a goblin an ogre", killer.enemy_id == "orc" and "村人を手にかけ、大鬼に進化した" in log_text(), killer.enemy_id)
	victim = person("wanderer_swordsman", Vector2i(31, 21))
	victim.remove_from_group("npcs"); victim.is_npc = false; victim.add_to_group("allies"); victim.add_to_group("enemies"); victim.set_ally(P)
	victim.take_damage(999, killer)
	check("and killing a companion a red one", killer.enemy_id == "red_orc" and killer.growth.from == ["goblin", "orc"], killer.growth)
	check("no floor is overrun by it", killer.attack_power <= 20 and killer.max_hp <= 160, [killer.attack_power, killer.max_hp])
	var bystander = foe("skeleton", Vector2i(35, 30))
	victim = person("villager", Vector2i(36, 30))
	victim.take_damage(999, P)
	check("the player's deeds change nobody", bystander.enemy_id == "skeleton")
	victim = person("villager", Vector2i(36, 31))
	victim.take_damage(999, foe("zakomushi", Vector2i(37, 31)))
	check("nor does killing change those who eat", get_nodes_in_group("enemies").any(func(e): return e.enemy_id == "zakomushi"))
	var goblin = foe("goblin", Vector2i(40, 40))
	foe("bat", Vector2i(41, 40)).take_damage(999, goblin)
	check("nor killing what is no person", goblin.enemy_id == "goblin")
	body(Vector2i(40, 40))
	await turns(2)
	check("nor do they eat", not Evolution.is_eating(goblin))

	# --- a title goes along, and a hunt that was asked for
	arena()
	var titled = foe("goblin", Vector2i(30, 20))
	Epithets.bestow(titled, "giant", "")
	var big = titled.max_hp
	Evolution.become(titled, "orc", main, "試しに")
	check("a title goes along", titled.enemy_name == "巨体の大鬼" and titled.max_hp > big, titled.enemy_name)
	var asked = []
	main.campaign.requests.active.clear()
	for id in main.campaign.requests.REQUESTS:
		var spec = main.campaign.requests.REQUESTS[id]
		if spec.kind == "hunt" and spec.target in Evolution.BY_KILLING or spec.kind == "hunt" and spec.target in Evolution.BY_EATING: asked.append([id, spec.target])
	if not asked.is_empty():
		var request = {"id": asked[0][0], "have": 0, "need": 9, "giver": "", "name": ""}
		main.campaign.requests._advance("hunt", asked[0][1])
		var hunted = foe(asked[0][1], Vector2i(35, 35))
		Evolution.become(hunted, all[asked[0][1]], main)
		var counted = []
		check("one that was asked for still counts", hunted.growth.from.has(asked[0][1]))
	# --- the spoils
	arena()
	var rich = foe("goblin", Vector2i(12, 20))
	Evolution.become(rich, "orc", main, "試しに")
	check("in view it is said so", "試しに、大鬼に進化した" in log_text() and Evolution.marked(main).is_empty())
	rich.loot_table = {}
	rich.take_damage(999, P)
	await process_frame
	check("it always leaves a part of what it was", get_nodes_in_group("items").any(func(i): return i.item_data.id == "goblin_arm"), get_nodes_in_group("items").map(func(i): return i.item_data.id))
	for id in all.values():
		var one = foe(id, Vector2i(5, 5))
		one.growth = {"from": [all.find_key(id)]}
		check("there is something to be had of %s" % one.enemy_name, Evolution.prize(one) != null)
		one.free()
	var drinker = foe("blood_bat", Vector2i(11, 20))
	drinker.hp = 5
	Epithets.on_blow(main, drinker, P, 6)
	check("the blood bat drinks", drinker.hp == 8, drinker.hp)

	# --- the beginner dungeon is let be
	arena()
	main._current_branch = 10
	var first = foe("zakomushi", Vector2i(30, 20))
	body(Vector2i(30, 20))
	await turns(2)
	check("not in the first dungeon", not Evolution.is_eating(first) and Evolution.describe(first, main) == "")
	main._current_branch = 0

	# --- kept with the floor and in the save
	arena()
	var kept = foe("goblin", Vector2i(40, 40))
	Evolution.become(kept, "orc", main, "試しに")
	kept.status_effects["paralyze"] = {"duration": 99}
	var numbers = [kept.max_hp, kept.attack_power, kept.defense, kept.exp_reward]
	var eater = foe("spider", Vector2i(30, 40))
	body(Vector2i(30, 40))
	await turns(5)
	var left = Evolution.turns_left(eater)
	check("it is at its meal", left == 25, left)
	main._change_floor(2, 0, false)
	for i in 6: await process_frame
	main._change_floor(3, 0, false)
	for i in 6: await process_frame
	var again = get_nodes_in_group("enemies").filter(func(e): return Evolution.has_evolved(e))
	check("kept with the floor", again.size() == 1 and again[0].enemy_name == "大鬼" and [again[0].max_hp, again[0].attack_power, again[0].defense, again[0].exp_reward] == numbers and again[0].growth.has("at"), again.map(func(e): return [e.enemy_name, e.max_hp, e.attack_power, e.defense, e.exp_reward, numbers]))
	check("half a meal too", get_nodes_in_group("enemies").any(func(e): return e.enemy_id == "spider" and Evolution.turns_left(e) == 25))
	var saver = root.get_node("SaveManager")
	check("saved", saver.save_game(P, main, SAVE))
	check("read back", await main._load_game(SAVE) != false)
	for i in 6: await process_frame
	P = main.player
	again = get_nodes_in_group("enemies").filter(func(e): return Evolution.has_evolved(e))
	check("kept in the save", again.size() == 1 and again[0].growth.from == ["goblin"] and [again[0].max_hp, again[0].attack_power, again[0].defense, again[0].exp_reward] == numbers and again[0].growth.get("at") == Vector2i(40, 40), again.map(func(e): return [e.growth, e.max_hp, e.attack_power, e.defense, e.exp_reward, numbers]))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))

	# --- a pack takes up those who evolved among it
	var hordes = main.campaign.hordes
	var one = hordes.raise("goblins", main._world_player_pos, main.campaign.elapsed_turns)
	hordes._make(one, {"id": "red_orc", "from": ["goblin", "orc"], "share": 1.0}, Vector2i(30, 30), false, false)
	var member = get_nodes_in_group("enemies").back()
	check("a pack keeps what became of its own", member.enemy_id == "red_orc" and member.growth.from == ["goblin", "orc"] and member.max_hp <= 160, [member.enemy_id, member.growth])
	print("failures=%d" % fails)
	quit(1 if fails else 0)
