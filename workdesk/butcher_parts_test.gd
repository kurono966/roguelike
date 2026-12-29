extends SceneTree

# Butchering yields what only that creature has: whose body gives which part and
# at what odds, that parts come from nowhere else, and that each part, once
# worn, really does what it says, also after a save.

const Trade = preload("res://world/village_trade.gd")
const PATH = "user://butcher_parts_test.cfg"
const HERE = Vector2i(20, 20)
const PARTS = {
	"goblin": "goblin_arm", "spider": "spider_leg", "minotaur": "minotaur_horn", "slime_giant": "slime_leg",
	"spark_slime": "spark_core", "zakomushi": "zakomushi_shell", "lava_crab": "zakomushi_shell",
	"giant_mantis": "mantis_sickle", "bat": "bat_ear", "ember_lizard": "ember_sac", "kuragen": "kuragen_tentacle",
}
const NEW = {
	"mantis_sickle": {"name": "大カマキリの鎌", "stats": {"attack": 3}, "effects": {"penetration_bonus": 0.15}, "skills": [], "size": [2, 3, 4]},
	"bat_ear": {"name": "大コウモリの耳", "stats": {"dexterity": 1}, "effects": {"clairvoyance": true}, "skills": [], "size": [1, 1, 1]},
	"ember_sac": {"name": "火の粉トカゲの火袋", "stats": {"intelligence": 1}, "effects": {}, "skills": ["fireball"], "size": [1, 2, 2]},
	"kuragen_tentacle": {"name": "クラゲンの触腕", "stats": {"dexterity": 1}, "effects": {"can_swim": true}, "skills": ["water_gun"], "size": [2, 1, 2]},
}
const STATS = ["attack", "defense", "max_hp", "max_mp", "strength", "dexterity", "intelligence"]

var fails := 0
var ran := [] # a script error ends a part early without failing it
var main
var player
var bodies
var logs

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func hall():
	for group in ["enemies", "items", "npcs", "allies"]: for node in get_nodes_in_group(group): node.free()
	bodies.clear_all()
	main._is_on_world_map = false; main._current_branch = 0; main.current_floor = 2
	main._traps.clear(); main._burning_grass.clear(); main.terrain_features.clear_all(); main._frozen_tiles.clear()
	for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT: main._map_data[x][y] = 1 if x > 5 and x < 44 and y > 5 and y < 44 else 0
	player.position = Vector2(HERE) * 32
	player.hp = player.max_hp; player.mp = player.max_mp; player.hunger = 100; player.status_effects.clear(); player.skill_cooldowns.clear()
	player.update_terrain_info(false, false)
	main._setup_pathfinding(); main._calculate_fov()

func foe(id: String, at: Vector2i, hp := 400):
	var e = main.campaign._spawn(id, at)
	e.max_hp = hp; e.hp = hp; e.noticed_player = true; e.weaknesses = []; e.resistances = []; e.hit_rate = 0.0; e.skill_id = ""
	main._calculate_fov()
	return e

func wear(ids: Array):
	player.equipment_component.equipment_data.clear()
	for id in ids: player.equipment_component.equipment_data.add_item(ItemDatabase.get_item_by_id(id))
	player.mp = player.max_mp

func lying() -> Array:
	var ids = get_nodes_in_group("items").filter(func(i): return not i.is_queued_for_deletion()).map(func(i): return i.item_data.id)
	ids.sort()
	return ids

func said(text: String) -> bool: return logs.log_history.any(func(line): return text in str(line))

# A body on the player's tile, opened up with the dice already cast.
func open_up(id: String, success: float, special: float, person := false) -> bool:
	hall()
	logs.log_history.clear()
	var corpse = bodies.add_corpse(id, EnemyDatabase.get_enemy_def(id).name, player.position)
	corpse.person = person
	return bodies.finish_butchering(corpse, {"success": success, "special": special})

# The way a player casts: choose the skill, then confirm the tile. False when
# the skill could not even be aimed.
func cast(id: String, at: Vector2i) -> bool:
	main._current_game_state = 0; main._is_processing_action = false
	player.use_skill(id)
	var aimed = main.target_manager.targeting_skill
	if not aimed is Dictionary or aimed.id != id: return false
	await main._execute_skill(Vector2(at) * 32)
	return true

func looks_right(item: BaseItem, wanted: Dictionary) -> bool:
	for stat in STATS: if item.get(stat) != wanted.stats.get(stat, 0): return false
	return item.name == wanted.name and item.effects == wanted.effects and Array(item.granted_skills) == wanted.skills \
		and [item.get_width(), item.get_height(), item.shape.size()] == wanted.size and item.is_equippable()

func run():
	seed(5)
	preload("res://actors/enemy/epithets.gd").chance = 0.0
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 4: await process_frame
	main.set_process(false)
	player = main.player
	bodies = main.corpse_manager
	logs = root.get_node("LogUI")
	check_data()
	check_odds()
	await check_yields()
	await check_gear()
	await check_save()
	check("the test ran to its end", ran == ["odds", "yields", "ear", "tentacle", "gear", "ear", "save"], str(ran))
	print("FAILURES: %d" % fails)
	main.queue_free()
	await process_frame
	quit(1 if fails else 0)

# ---------------------------------------------------------------- the tables

func check_data():
	var wrong = []
	for id in PARTS: if EnemyDatabase.get_enemy_def(id).get("butcher_part", "") != PARTS[id]: wrong.append(id)
	check("each of the eleven has its part", wrong.is_empty(), str(wrong))
	var others = EnemyDatabase._get_enemy_map().keys().filter(func(id): return not PARTS.has(id) and EnemyDatabase.get_enemy_def(id).has("butcher_part"))
	# What one of them has evolved into is still cut up for the same part.
	var line = load("res://actors/enemy/evolution.gd").BY_EATING
	others = others.filter(func(id): return not PARTS.get(line.find_key(id), "none") == EnemyDatabase.get_enemy_def(id).butcher_part)
	check("and nobody else has one", others.is_empty(), str(others))

	# Exported builds only have the table in the script, so the two must agree.
	var apart = []
	var resources = EnemyDatabase._load_enemies_from_resources()
	for id in resources:
		var spare = EnemyDatabase.ENEMIES.get(id, {})
		if spare.is_empty(): apart.append(id + " missing"); continue
		for key in ["butcher_part", "loot"]:
			if spare.get(key, {} if key == "loot" else "") != resources[id].get(key, {} if key == "loot" else ""): apart.append("%s %s" % [id, key])
	check("the resources and the spare table agree on parts and loot", apart.is_empty() and resources.size() > 40, str(apart))

	var dropped = []
	for id in EnemyDatabase._get_enemy_map():
		for item in EnemyDatabase.get_enemy_def(id).get("loot", {}): if item in PARTS.values(): dropped.append("%s: %s" % [id, item])
	check("no creature drops a part by itself", dropped.is_empty(), str(dropped))

	for id in PARTS.values():
		if not (ItemDatabase.get_item_by_id(id) and id in ItemDatabase.MONSTER_PARTS and id in Trade.PARTS): wrong.append(id)
	check("every part exists, is known as one, and can be sold as one", wrong.is_empty(), str(wrong))
	var found = {}
	for i in 1500: found[ItemDatabase.get_random_item(1 + i % 12).id.split("_generated_")[0]] = true
	for i in 300: found[ItemDatabase.get_fine_gear(8, 1).id.split("_generated_")[0]] = true
	check("no part lies about in the dungeon", found.size() > 25 and PARTS.values().all(func(id): return not found.has(id)), str(found.keys()))

	var spare_items = {}
	for item in ItemDatabase._get_fallback_items(): spare_items[item.id] = item
	for id in NEW:
		var item = ItemDatabase.get_item_by_id(id)
		check("%s is as it should be" % NEW[id].name, looks_right(item, NEW[id]) and "%s.tres" % id in ItemDatabase.ITEM_RESOURCE_FILES)
		check("and so is its spare", looks_right(spare_items[id], NEW[id]) and spare_items[id].equipment_type == item.equipment_type and spare_items[id].description == item.description)

# ---------------------------------------------------------------- the odds

func check_odds():
	hall()
	player.equipment_component.equipment_data.clear()
	var own = bodies.add_corpse("goblin", "小鬼", player.position)
	var plain = bodies.add_corpse("skeleton", "骸骨兵", player.position)
	var got = []
	for mind in [0, 1, 10, 22, 23, 25, 100]:
		player.intelligence = mind
		got.append([bodies.get_butchery_stats(player, own).special, bodies.get_butchery_stats(player, plain).special, bodies.get_butchery_stats(player).special])
	var want = [[0.15, 0.0], [0.17, 0.02], [0.35, 0.2], [0.59, 0.44], [0.6, 0.46], [0.6, 0.5], [0.6, 0.5]]
	var right = true
	for i in want.size(): right = right and is_equal_approx(got[i][0], want[i][0]) and is_equal_approx(got[i][1], want[i][1]) and got[i][1] == got[i][2]
	check("a part is found at 15%% and 2%% per point, 60%% at most; prime meat as before", right, str(got))
	own.person = true
	check("a person has no part", bodies.part_of(own) == "")
	player.intelligence = 1
	ran.append("odds")

# ---------------------------------------------------------------- the knife

func check_yields():
	var wrong = []
	for id in PARTS:
		var opened = open_up(id, 1.0, 1.0)
		if not opened or lying() != _sorted(["butchered_meat", PARTS[id]]) or not said(ItemDatabase.get_item_by_id(PARTS[id]).name): wrong.append("%s: %s" % [id, lying()])
	check("each of the eleven yields meat and its own part", wrong.is_empty(), str(wrong))
	check("only meat when the eye is not sharp enough", open_up("goblin", 1.0, 0.0) and lying() == ["butchered_meat"], str(lying()))
	check("one without a part yields prime meat", open_up("skeleton", 1.0, 1.0) and lying() == ["butchered_meat", "prime_meat"] and said("上質な肉"), str(lying()))
	check("a slip of the knife yields nothing", not open_up("goblin", 0.0, 1.0) and lying().is_empty() and bodies.corpses.is_empty() and said("失敗"), str(lying()))
	check("a person is buried, whoever they were", open_up("goblin", 1.0, 1.0, true) and lying().is_empty() and bodies.corpses.is_empty() and said("埋葬した"), str(lying()))
	check("a villager too", open_up("villager", 1.0, 1.0, true) and lying().is_empty() and said("埋葬した"), str(lying()))

	# From the kill to the part, by the key the player presses.
	hall()
	logs.log_history.clear()
	player.strength = 30; player.dexterity = 30; player.intelligence = 7
	var victim = foe("giant_mantis", HERE + Vector2i(1, 0), 5)
	victim.loot_table.clear()
	victim.exp_reward = 0 # a new level would stop the game for a choice
	victim.take_damage(50, player)
	await process_frame
	check("the kill itself gives no part", lying().is_empty() and bodies.corpses.size() == 1, str(lying()))
	bodies.rng.seed = _lucky_seed(0.95, 0.29)
	await main._handle_butcher()
	check("the log says what may be had, and how likely", said("狙える部位：大カマキリの鎌 29%"), str(logs.log_history))
	check("and there it lies", "mantis_sickle" in lying() and "butchered_meat" in lying(), str(lying()))
	hall()
	logs.log_history.clear()
	bodies.add_corpse("skeleton", "骸骨兵", player.position)
	await main._handle_butcher()
	check("prime meat is named where there is no part", said("狙える部位：上質な肉 14%"), str(logs.log_history))
	hall()
	logs.log_history.clear()
	bodies.add_corpse("villager", "村人", player.position).person = true
	await main._handle_butcher()
	check("a burial names no part", said("埋葬開始") and not said("狙える部位") and lying().is_empty())

	# A body that was saved still knows what it holds.
	hall()
	bodies.add_corpse("kuragen", "クラゲン", player.position)
	bodies.restore(bodies.serialize())
	check("a saved body keeps its part", bodies.corpses.size() == 1 and bodies.part_of(bodies.corpses[0]) == "kuragen_tentacle")
	player.strength = 1; player.dexterity = 1; player.intelligence = 1
	ran.append("yields")

func _sorted(list: Array) -> Array:
	list.sort()
	return list

func _lucky_seed(success: float, special: float) -> int:
	var dice = RandomNumberGenerator.new()
	for i in 1000:
		dice.seed = i
		if dice.randf() < success and dice.randf() < special: return i
	return 0

# ---------------------------------------------------------------- worn

func check_gear():
	hall()
	var idle = []
	for id in PARTS.values():
		var item = ItemDatabase.get_item_by_id(id)
		wear([id])
		for skill in item.granted_skills:
			if SkillDatabase.get_skill_by_id(skill).is_empty() or not player.known_skills.has(skill): idle.append("%s %s" % [id, skill])
		wear([])
		for skill in item.granted_skills: if player.known_skills.has(skill): idle.append("%s keeps %s" % [id, skill])
	check("every part gives its skill while worn, and only then", idle.is_empty(), str(idle))

	# The sickle goes through armour.
	wear([])
	var bare = player.penetration_rate
	var arm = player.attack_power
	wear(["mantis_sickle"])
	check("the sickle strikes harder and deeper", is_equal_approx(player.penetration_rate - bare, 0.15) and player.attack_power == arm + 3, "%s %s" % [player.penetration_rate - bare, player.attack_power - arm])

	await check_ear()

	# The sac spits fire.
	hall()
	wear(["ember_sac"])
	check("the sac sharpens the mind", player.get_total_intelligence() == player.intelligence + 1)
	var target = foe("skeleton", HERE + Vector2i(3, 0))
	var mana = player.mp
	check("its fire burns", await cast("fireball", HERE + Vector2i(3, 0)) and target.hp < 400 and target.status_effects.has("burn") and player.mp < mana, "%d %s %d/%d" % [target.hp, target.status_effects, player.mp, mana])

	await check_tentacle()
	ran.append("gear")

func check_ear():
	hall()
	wear([])
	var there = HERE + Vector2i(5, 0)
	main._map_data[there.x][there.y] = main.CellType.GRASS
	var lurker = foe("goblin", there)
	main._update_entity_visibility()
	var hidden = not lurker.visible
	wear(["bat_ear"])
	main._update_entity_visibility()
	check("the ear finds what hides in the grass", hidden and lurker.visible and main.visibility_manager.is_entity_visible_to_player(lurker), "%s %s" % [hidden, lurker.visible])
	# A trait like swimming, not a skill: no key, no place in the list.
	var Traits = load("res://actors/traits.gd")
	check("it is a trait and no skill", player.has_clairvoyance and not "clairvoyance" in player.known_skills and not "clairvoyance" in player.shortcuts and SkillDatabase.get_skill_by_id("clairvoyance").is_empty())
	check("it stands among the traits", Traits.lent(player) == ["clairvoyance"], str(Traits.lent(player)))
	check("and in the comparison of gear", "千里眼" in " ".join(GearSwap.facts(ItemDatabase.get_item_by_id("bat_ear"))) and not "技「" in " ".join(GearSwap.facts(ItemDatabase.get_item_by_id("bat_ear"))))
	# An ear from an older save.
	var saver = root.get_node("SaveManager")
	var kept = saver._serialize_item(ItemDatabase.get_item_by_id("bat_ear"))
	kept.merge({"effects": {}, "granted_skills": ["clairvoyance"], "description": "[耳] 薄く大きな耳。\n付与スキル: 千里眼"}, true)
	var old_ear = main._deserialize_item(kept)
	check("an ear from an older save is the same", old_ear.effects.get("clairvoyance", false) and old_ear.granted_skills.is_empty() and old_ear.description.count("特性: 千里眼") == 1 and not "付与スキル" in old_ear.description, str([old_ear.effects, old_ear.granted_skills, old_ear.description]))
	check("and stays so when saved again", main._deserialize_item(saver._serialize_item(old_ear)).description == old_ear.description)
	wear([])
	main._update_entity_visibility()
	check("without it they are lost again", not lurker.visible)
	ran.append("ear")

# Anyone may wade in by hand, but drowns there, and is never led through water.
func check_tentacle():
	hall()
	wear([])
	pond()
	var bare = await wade()
	var led = main._is_walkable(HERE + Vector2i(2, 0), player.can_swim)
	check("without it one drowns and is not led through water", bare.drowned and not led and player.is_on_water, "%s %s" % [bare, led])
	hall()
	wear(["kuragen_tentacle"])
	pond()
	logs.log_history.clear()
	check("no water gun on dry land", not await cast("water_gun", HERE + Vector2i(3, 0)) and said("水中でないと使えない"))
	var worn = await wade()
	led = main._is_walkable(HERE + Vector2i(2, 0), player.can_swim)
	check("the tentacle swims, and is led through water", not worn.drowned and led and player.is_on_water, "%s %s" % [worn, led])
	await shoot_water("and shoots water there")
	ran.append("tentacle")

func pond():
	for x in range(21, 30): main._map_data[x][20] = main.CellType.WATER
	main._setup_pathfinding(); main._calculate_fov()

# One step to the right, into the water, and a turn spent in it.
func wade() -> Dictionary:
	logs.log_history.clear()
	main._current_game_state = 0; main._is_processing_action = false
	await main._try_move_character(player, Vector2.RIGHT)
	main._current_game_state = 0; main._is_processing_action = false
	await main._end_player_turn(-1, "wait")
	return {"at": main.tile_map.local_to_map(player.position), "drowned": said("溺れている")}

func shoot_water(what: String):
	var at = main.tile_map.local_to_map(player.position)
	var target = foe("skeleton", at + Vector2i(3, 0))
	player.mp = player.max_mp
	player.dexterity = 20 # so that it does not miss
	var aimed = true
	for i in 5: if target.hp == 400: aimed = await cast("water_gun", at + Vector2i(3, 0)) and aimed
	check(what, aimed and target.hp < 400, "%s %d" % [aimed, target.hp])
	player.dexterity = 1

# ---------------------------------------------------------------- after a save

func check_save():
	hall()
	# Standing in the water with all four on.
	for x in range(20, 30): main._map_data[x][20] = main.CellType.WATER
	main._setup_pathfinding(); main._calculate_fov()
	wear(NEW.keys())
	player.update_terrain_info(false, true)
	var before = _state()
	var body = bodies.add_corpse("bat", "大コウモリ", player.position + Vector2(0, 32))
	var saver = root.get_node("SaveManager")
	check("saves", body != null and before.gear.size() == 4 and saver.save_game(player, main, PATH))
	wear([])
	check("and is gone meanwhile", not player.known_skills.has("water_gun") and not player.can_swim)
	await main._load_game(PATH)
	for i in 4: await process_frame
	main.set_process(false)
	player = main.player
	var after = _state()
	check("loads the same gear, numbers and skills", before == after, "%s\n%s" % [before, after])
	check("each part still being what it was", player.equipment_component.equipment_data.items.all(func(item): return looks_right(item, NEW[item.id])))
	check("the body too", bodies.corpses.size() == 1 and bodies.part_of(bodies.corpses[0]) == "bat_ear")
	check("still swimming", player.can_swim and player.is_on_water, "%s %s" % [player.can_swim, player.is_on_water])
	for node in get_nodes_in_group("enemies"): node.free()
	await shoot_water("the water gun works after loading")
	await check_ear()
	ran.append("save")
	for file in [PATH, PATH + ".new"]: if FileAccess.file_exists(file): DirAccess.remove_absolute(ProjectSettings.globalize_path(file))

func _state() -> Dictionary:
	var gear = {}
	for item in player.equipment_component.equipment_data.items: gear[item.id] = [item.grid_position, item.shape, item.effects, item.granted_skills, item.connectors.size()]
	return {"gear": gear, "attack": player.attack_power, "penetration": snappedf(player.penetration_rate, 0.001), "dexterity": player.get_total_dexterity(),
		"intelligence": player.get_total_intelligence(), "swims": player.can_swim, "skills": Array(player.known_skills)}
