extends SceneTree

# 二つ名: the rare foes that bear a title.

const Epithets = preload("res://actors/enemy/epithets.gd")
const FurnaceHeat = preload("res://world/furnace_heat.gd")
const C = MapDefinitions.CellType
const HERE = Vector2i(20, 20)

var fails := 0
var main
var campaign
var player

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func hall():
	for group in ["enemies", "npcs", "items", "strike_effects"]: for node in get_nodes_in_group(group): node.free()
	main._traps.clear(); main._burning_grass.clear(); main._frozen_tiles.clear(); main._liquid_state.clear()
	main.terrain_features.clear_all()
	main.corpse_manager.clear_all()
	campaign.warning_cells.clear()
	campaign.arts.clear()
	main._current_branch = 0
	main.current_floor = 3
	main._turn_count = 1
	for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT: main._map_data[x][y] = C.FLOOR if x > 5 and x < 44 and y > 5 and y < 44 else C.WALL
	player.position = Vector2(HERE) * 32
	player.hp = player.max_hp
	player.mp = player.max_mp
	player.status_effects.clear()
	main._current_game_state = main.TurnPhase.PLAYER_TURN
	main._setup_pathfinding()
	main._calculate_fov()

func foe(prefix: String, suffix: String, cell := HERE + Vector2i(1, 0), id := "goblin"):
	var enemy = campaign._spawn(id, cell)
	Epithets.bestow(enemy, prefix, suffix)
	main._calculate_fov()
	return enemy

func at(entity) -> Vector2i: return main.tile_map.local_to_map(entity.position)
func gap(enemy) -> int:
	var d = (at(enemy) - at(player)).abs()
	return maxi(d.x, d.y)
func pass_turn(): await main._end_player_turn(main._floor_epoch, "wait")

func run():
	seed(11)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 10: await process_frame
	main.set_process(false)
	campaign = main.campaign
	player = main.player
	player.exp_to_next_level = 1 << 40
	player.max_hp = 5000; player.max_mp = 60

	# --- names and strength
	hall()
	var plain = campaign._spawn("goblin", HERE + Vector2i(8, 8))
	var one = foe("swift", "", HERE + Vector2i(8, 0))
	var two = foe("giant", "flame", HERE + Vector2i(8, 2))
	check("a title goes before the name or after it", one.enemy_name == "俊足の" + plain.enemy_name and two.enemy_name == "巨体の" + plain.enemy_name + "・炎", "%s %s" % [one.enemy_name, two.enemy_name])
	check("and can be taken off again", Epithets.plain_name(two.enemy_name) == plain.enemy_name and Epithets.plain_name(plain.enemy_name) == plain.enemy_name)
	check("they are tougher, those with two the most", plain.max_hp < one.max_hp and one.max_hp < two.max_hp and two.attack_power > plain.attack_power and one.exp_reward >= plain.exp_reward * 2 and two.exp_reward == plain.exp_reward * 4, str([plain.max_hp, one.max_hp, two.max_hp]))
	check("each says what it does", Epithets.describe(two).count("\n") == 1 and "【炎】" in Epithets.describe(two) and "【巨体】" in Epithets.describe(two), Epithets.describe(two))
	check("an ordinary one has nothing to say", Epithets.describe(plain) == "" and not Epithets.is_titled(plain))
	var odd = []
	for id in Epithets.PREFIXES: odd.append(foe(id, "", HERE + Vector2i(9, 9)).enemy_name)
	for id in Epithets.SUFFIXES: odd.append(foe("", id, HERE + Vector2i(9, 9)).enemy_name)
	check("no two titles are alike", odd.size() == 14 and odd.all(func(n): return odd.count(n) == 1 and Epithets.plain_name(n) == plain.enemy_name), str(odd))

	# --- who can bear what
	var fitting = func(id: String, title: String): return Epithets.fits(campaign._spawn(id, HERE + Vector2i(10, 10)), title)
	check("keepers and those with ways of their own bear none", ["seal_warden_0", "furnace_guardian", "mimic", "turnback_statue", "candle_eater", "dragon"].all(func(id): return not fitting.call(id, "giant")))
	check("an archer gets none that needs touch", not fitting.call("skeleton_archer", "leech") and fitting.call("skeleton_archer", "blast"))
	var trouble = []
	for id in EnemyDatabase._get_enemy_map():
		if EnemyDatabase.get_enemy_def(id).get("is_npc", false): continue
		for title in Epithets.PREFIXES.keys() + Epithets.SUFFIXES.keys():
			var born = campaign._spawn(id, HERE + Vector2i(10, 10))
			var kind = [born.max_hp, born.attack_power, born.enemy_name]
			if Epithets.fits(born, title):
				Epithets.bestow(born, title if title in Epithets.PREFIXES else "", title if title in Epithets.SUFFIXES else "")
				if born.max_hp <= kind[0] or born.attack_power <= kind[1] or Epithets.plain_name(born.enemy_name) != kind[2]: trouble.append([id, title])
				if title == "flame" and "fire" in born.weaknesses: trouble.append([id, title])
			born.free()
	check("whoever bears one is stronger for it", trouble.is_empty(), str(trouble))

	# --- how often
	hall()
	var titled = 0
	var both = 0
	var probe = campaign._spawn("goblin", HERE + Vector2i(8, 8))
	for i in 20000:
		Epithets.maybe(probe, main)
		if Epithets.is_titled(probe):
			titled += 1
			if probe.titles.prefix != "" and probe.titles.suffix != "": both += 1
			probe.titles = {}
			probe.max_hp = 25
	check("they are rare, and those with two rarer still", titled > 400 and titled < 600 and both > titled * 0.18 and both < titled * 0.32, "%d %d" % [titled, both])
	main._current_branch = 10; main.current_floor = 1
	probe.titles = {}
	for i in 2000: Epithets.maybe(probe, main)
	check("none on the first floor of the first dungeon", not Epithets.is_titled(probe))

	# --- 俊足
	hall()
	var slow = campaign._spawn("goblin", HERE + Vector2i(9, 3)); slow.noticed_player = true
	var fast = foe("swift", "", HERE + Vector2i(9, -3)); fast.noticed_player = true
	fast.attack_power = 7; fast.hit_rate = 1.0; fast.skill_cooldown = 5
	await pass_turn(); await pass_turn(); await pass_turn()
	check("the swift one covers twice the ground", gap(slow) == 6 and gap(fast) == 3, "%d %d" % [gap(slow), gap(fast)])
	check("but its turn passes only once", fast.skill_cooldown == 2, str(fast.skill_cooldown))
	slow.free()
	await pass_turn()
	var before = player.hp
	check("and stops when it is there, without a blow", gap(fast) == 1 and player.hp == player.max_hp, "%d %d" % [gap(fast), player.max_hp - player.hp])
	await pass_turn()
	var blows = before - player.hp
	before = player.hp
	await pass_turn()
	check("one blow a turn", blows > 0 and before - player.hp <= blows + 1, "%d %d" % [blows, before - player.hp])

	# --- 堅牢 / 霞
	hall()
	var hard = foe("hard", "")
	check("the hard one turns blades", hard.defense > plain_def() + 1, str(hard.defense))
	var misty = foe("misty", "", HERE + Vector2i(-1, 0))
	misty.max_hp = 9999; misty.hp = 9999
	var striker = campaign._spawn("goblin", HERE + Vector2i(-2, 0)); striker.hit_rate = Epithets.DODGE
	for i in 12: await main.combat_manager.handle_attack(striker, misty)
	check("the misty one slips a quarter of the blows", misty.hp == 9999)
	striker.hit_rate = 1.0 + Epithets.DODGE
	await main.combat_manager.handle_attack(striker, misty)
	check("but no more than that", misty.hp < 9999)
	misty.titles = {}; misty.hp = 9999; striker.hit_rate = 1.0
	await main.combat_manager.handle_attack(striker, misty)
	check("and an ordinary one does not", misty.hp < 9999)

	# --- 狂暴
	hall()
	var fierce = foe("fierce", "")
	var strength = fierce.attack_power
	fierce.take_damage(fierce.max_hp / 2 - 2)
	check("above half it keeps its temper", fierce.attack_power == strength and not fierce.titles.raging)
	fierce.take_damage(4)
	check("below half it rages, once", fierce.titles.raging and fierce.attack_power == roundi(strength * 1.5))
	fierce.take_damage(1)
	check("and not twice", fierce.attack_power == roundi(strength * 1.5))

	# --- 再生
	hall()
	var undying = foe("undying", "")
	undying.hp = 5
	undying.process_turn_effects()
	check("it grows back", undying.hp > 5)
	undying.hp = 10
	undying.status_effects["burn"] = {"duration": 5, "damage": 1}
	undying.process_turn_effects()
	check("but not while it burns", undying.hp == 9, str(undying.hp))

	# --- 鋭い / 炎 / 毒 / 雷
	hall()
	var flame = foe("keen", "flame")
	check("the keen one goes through armour", flame.penetration_rate >= 0.35)
	check("the flaming one sets alight, does not burn and fears cold", flame.on_hit_effects.has("burn") and flame.fire_immune and "ice" in flame.weaknesses and "fire" in flame.resistances and not "fire" in flame.weaknesses)
	check("venom and thunder come with the blow", foe("", "venom").on_hit_effects.has("poison") and foe("", "thunder").on_hit_effects.has("paralyze"))
	var again = campaign._spawn("goblin", HERE + Vector2i(5, 5))
	check("others of its kind are left as they were", again.on_hit_effects.is_empty() and not again.fire_immune and "fire" in again.weaknesses and not Epithets.is_titled(again))

	# --- 吸血 / 魔喰い / 棘
	hall()
	var leech = foe("", "leech")
	leech.hp = 5; leech.hit_rate = 1.0; leech.attack_power = 40
	await main.combat_manager.handle_attack(leech, player)
	check("the leech heals by what it takes", leech.hp > 5, str(leech.hp))
	var eater = foe("", "mana", HERE + Vector2i(-1, 0)); eater.hit_rate = 1.0
	player.mp = 10
	await main.combat_manager.handle_attack(eater, player)
	check("the mana eater takes three", player.mp == 7, str(player.mp))
	player.mp = 0
	await main.combat_manager.handle_attack(eater, player)
	check("and nothing where there is nothing", player.mp == 0)
	var thorn = foe("", "thorn", HERE + Vector2i(0, 1)); thorn.max_hp = 9999; thorn.hp = 9999
	before = player.hp
	for i in 12: await main.combat_manager.handle_attack(player, thorn)
	check("thorns sting the hand that strikes", player.hp < before and thorn.hp < 9999, str(before - player.hp))
	before = player.hp
	thorn.take_damage(30, player, ["magic"])
	check("but not from afar", player.hp == before)

	# --- 爆発
	hall()
	var bomb = foe("", "blast")
	var bystander = campaign._spawn("goblin", HERE + Vector2i(2, 1)); bystander.status_effects["paralyze"] = {"duration": 99}
	bomb.take_damage(9999, player)
	check("it swells when it falls", campaign.arts.pending.size() == 1 and campaign.arts.pending[0].id == "death_blast" and player.hp == player.max_hp)
	var saved = campaign.arts.pack()
	campaign.arts.unpack(saved)
	check("a save keeps the blast", campaign.arts.pending.size() == 1 and campaign.arts.pending[0].damage > 0)
	await pass_turn()
	check("there is one action to get away", player.hp == player.max_hp and campaign.arts.pending.size() == 1)
	before = bystander.hp
	await pass_turn()
	check("then it goes off, on friend and foe", player.hp < player.max_hp and bystander.hp < before and campaign.arts.pending.is_empty() and get_nodes_in_group("strike_effects").size() == 1, "%d %d" % [player.max_hp - player.hp, bystander.hp])
	hall()
	foe("", "blast").take_damage(9999, player)
	foe("", "blast", HERE + Vector2i(-1, 0)).take_damage(9999, player)
	check("two can swell at once", campaign.arts.pending.size() == 2)

	# --- what they leave
	hall()
	var names = {}
	for i in 60:
		var rich = foe("hard" if i % 2 == 0 else "keen", "", HERE + Vector2i(3, 0))
		var gift = Epithets.prize(rich, 3)
		if gift == null or not gift.is_equippable() or gift.rarity < 1 or not gift.name.begins_with("堅牢な" if i % 2 == 0 else "貫通する"): names[gift.name if gift else "none"] = true
		rich.free()
	check("gear of the bent of its title, never plain", names.is_empty(), str(names.keys()))
	var lord = foe("giant", "leech", HERE + Vector2i(3, 0))
	check("finer from one with two", range(20).all(func(_i): return Epithets.prize(lord, 3).rarity >= 2))
	var lying = get_nodes_in_group("items").size()
	lord.take_damage(99999, player)
	check("it lies there when it falls", get_nodes_in_group("items").size() > lying)

	# --- told once, shown in the tooltip, kept in saves and on floors left behind
	hall()
	var seen = foe("undying", "thorn", HERE + Vector2i(4, 0))
	var log_ui = root.get_node("LogUI")
	Epithets.announce(main)
	check("it is announced when it comes into view", seen.titles.told)
	var kept = main.save_manager._serialize_enemy(seen) if "save_manager" in main and main.save_manager and main.save_manager.has_method("_serialize_enemy") else root.get_node("SaveManager")._serialize_enemy(seen)
	var strong = [seen.max_hp, seen.attack_power, seen.enemy_name]
	seen.free()
	main._deserialize_enemy(kept)
	var back = campaign._find_enemy("goblin")
	check("a save keeps the title and what goes with it", back.enemy_name == strong[2] and back.max_hp == strong[0] and back.attack_power == strong[1] and Epithets.has(back, "thorn") and back.titles.told, "%s %s" % [back.enemy_name, back.max_hp])
	back.free()
	var burning = foe("fierce", "flame", HERE + Vector2i(4, 0)); burning.take_damage(burning.max_hp * 0.6)
	strong = [burning.max_hp, burning.attack_power, burning.enemy_name]
	main._save_current_floor_to_cache_with_key("probe")
	burning.free()
	main._load_floor_from_cache("probe", false)
	back = campaign._find_enemy("goblin")
	check("so does a floor left behind", back and back.enemy_name == strong[2] and back.max_hp == strong[0] and back.attack_power == strong[1] and back.titles.raging and back.fire_immune and back.on_hit_effects.has("burn"), str([back.enemy_name, back.max_hp, back.attack_power, strong]) if back else "gone")
	back.free()
	var broken = campaign._spawn("goblin", HERE + Vector2i(4, 0))
	Epithets.unpack(broken, {"prefix": "nonsense", "suffix": 3})
	Epithets.unpack(broken, {})
	check("a broken title is no title", broken.titles.is_empty() and broken.enemy_name == Epithets.plain_name(broken.enemy_name))
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)

func plain_def() -> int: return int(EnemyDatabase.get_enemy_def("goblin").get("def", 0))
