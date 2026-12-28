extends SceneTree
# The strength foes gain by floor, seal cores and journeys (FoeStrength), and
# what keeps pace with it: the wardens and the spells.

const Strength = preload("res://actors/enemy/foe_strength.gd")
const Epithets = preload("res://actors/enemy/epithets.gd")
const Wardens = preload("res://world/seal_wardens.gd")
const SpellFocus = preload("res://world/spell_focus.gd")
var main
var failures := 0

func _initialize(): call_deferred("run")

func check(what: String, ok: bool, detail := ""):
	print("%s: %s %s" % ["PASS" if ok else "FAIL", what, "" if ok else detail])
	if not ok: failures += 1

func at(branch: int, floor_number: int, cores := 0, loop := 0):
	main._current_branch = branch
	main.current_floor = floor_number
	main.campaign.cores.assign(range(cores))
	main.campaign.heat.loop = loop

func made(id: String):
	var enemy = load("res://actors/enemy/enemy.tscn").instantiate()
	enemy.apply_definition(EnemyDatabase.get_enemy_def(id))
	return enemy

func run():
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 8: await process_frame
	main.set_process(false)
	Epithets.chance = 0.0
	main.campaign.heat.turns = 0
	var plain = EnemyDatabase.get_enemy_def("goblin")

	# --- where it applies
	at(10, 1)
	check("the first floor of all stays as it was", Strength.gain(main, 10, 3) == [0, 0], str(Strength.gain(main, 10, 3)))
	at(10, 3)
	check("the beginner dungeon rises gently", Strength.gain(main, 10, 3) == [10, 2], str(Strength.gain(main, 10, 3)))
	at(0, 0)
	check("nothing is added in the village", Strength.gain(main, 10, 3) == [0, 0], str(Strength.gain(main, 10, 3)))
	at(0, 1)
	var first = Strength.gain(main, 10, 3)
	check("the first real floor is harder than the last of the beginner's", first[0] > 10 and first[1] >= 2, str(first))

	# --- how it grows
	var last = first
	for step in [[0, 2, 0, 0], [0, 4, 0, 0], [3, 4, 1, 0], [5, 4, 3, 0], [0, 4, 3, 1]]:
		at(step[0], step[1], step[2], step[3])
		var now = Strength.gain(main, 10, 3)
		check("more at floor %d with %d cores, journey %d" % [step[1], step[2], step[3] + 1], now[0] > last[0] and now[1] >= last[1], "%s after %s" % [now, last])
		last = now
	at(3, 4, 1)
	var weak = Strength.gain(main, 10, 3)
	var strong = Strength.gain(main, 70, 18)
	check("the weak gain more than the strong", weak[0] > strong[0] * 2 and weak[1] > strong[1] * 2, "%s and %s" % [weak, strong])
	check("but the strong gain something", strong[0] > 0 and strong[1] > 0, str(strong))
	var archer = Strength.gain(main, 10, 3, 0.0, true)
	check("archers and casters stay frail", archer[0] < weak[0] and archer[1] < weak[1], str(archer))
	check("what pierces armour needs less", Strength.gain(main, 10, 3, 0.6)[1] < weak[1])

	# --- on real creatures, once, whichever way they come
	at(0, 2)
	var goblin = made("goblin")
	var more = Strength.gain(main, plain.hp, plain.atk, goblin.penetration_rate, goblin.skill_id != "")
	main.campaign.heat.warm(goblin)
	check("a fresh foe has it", goblin.max_hp == plain.hp + more[0] and goblin.hp == goblin.max_hp and goblin.attack_power == plain.atk + more[1], "%d/%d %d" % [goblin.hp, goblin.max_hp, goblin.attack_power])
	check("its reward stays the same", goblin.exp_reward == made("goblin").exp_reward)
	for id in Strength.APART + ["seal_warden_0"]:
		if EnemyDatabase.get_enemy_def(id).is_empty(): continue
		var one = made(id)
		var was = [one.max_hp, one.attack_power]
		Strength.give(one, main)
		check("%s has its own numbers" % id, [one.max_hp, one.attack_power] == was)
		one.free()
	at(0, 0)
	main._change_floor(1, 0)
	for i in 4: await process_frame
	main._change_floor(2, 0)
	for i in 4: await process_frame
	var met = get_nodes_in_group("enemies").filter(func(e): return not e.is_queued_for_deletion() and e.attack_power > 0 and not e.enemy_id in Strength.APART)
	check("everything that lives on a floor has it", not met.is_empty() and met.all(func(e): return e.max_hp > int(EnemyDatabase.get_enemy_def(e.enemy_id).hp)), str(met.map(func(e): return [e.enemy_id, e.max_hp])))
	var kept = {}
	for e in met: kept[main.tile_map.local_to_map(e.position)] = [e.enemy_id, e.max_hp, e.attack_power]
	main._change_floor(1, 0)
	for i in 4: await process_frame
	main._change_floor(2, 0)
	for i in 4: await process_frame
	var again = {}
	for e in get_nodes_in_group("enemies"):
		if not e.is_queued_for_deletion(): again[main.tile_map.local_to_map(e.position)] = [e.enemy_id, e.max_hp, e.attack_power]
	check("and keeps it, not a second time, on coming back", kept.keys().all(func(c): return again.get(c) == kept[c]), "%s -> %s" % [kept, again])
	at(0, 2)
	Strength.on = false
	var bare = made("goblin")
	Strength.give(bare, main)
	check("it can be turned off for tests", bare.max_hp == plain.hp)
	Strength.on = true
	bare.free(); goblin.free()

	# --- the keepers of the seals
	var hp = 0
	for cores in 4:
		var keeper = made("seal_warden_4")
		Wardens.prepare(keeper, cores)
		check("the keeper is sturdier with %d cores" % cores, keeper.max_hp > hp and keeper.attack_power == Wardens.ATTACK + Wardens.ATTACK_PER_CORE * cores)
		hp = keeper.max_hp
		keeper.free()

	# --- spells keep pace
	var fireball = SkillDatabase.get_skill_by_id("fireball")
	main.player.level = 1
	var early = SpellFocus.power(main.player, fireball)
	check("a beginner's spells are as they were", early == main.player.get_total_intelligence())
	main.player.level = 9
	check("spells gain one with each level", SpellFocus.power(main.player, fireball) == early + 8)

	print("failures=%d" % failures)
	quit(failures)
