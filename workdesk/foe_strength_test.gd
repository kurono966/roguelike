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

# Whoever draws a bow strikes first: not on the first floors, gently to begin
# with, and in the depths as hard as ever.
func bows():
	var early = []
	for branch in [0, 2, 3, 4, 5, 10, 99]: for floor_number in [1, 2]:
		if EnemyDatabase.get_enemy_definitions(floor_number, branch).any(func(kind): return kind.id in Strength.DRAWS_A_BOW): early.append([branch, floor_number])
	check("no archer on the first two floors of any dungeon", early.is_empty(), str(early))
	check("there are archers in the crystal dungeon from the third on", [3, 4, 7].all(func(f): return EnemyDatabase.get_enemy_definitions(f, 5).any(func(kind): return kind.id == "skeleton_archer")))
	var arrows = []
	for step in [[5, 3, 0], [0, 4, 0], [5, 4, 3], [5, 8, 4]]:
		at(step[0], step[1], step[2])
		var one = made("skeleton_archer")
		Strength.give(one, main)
		arrows.append(one.attack_power)
		var saved = main.FurnaceHeat.pack(one)
		var other = made("skeleton_archer")
		other.attack_power = one.attack_power
		main.FurnaceHeat.unpack(other, saved, main)
		check("one kept since then is left alone (floor %d)" % step[1], other.attack_power == one.attack_power)
		var old = Strength.DREW_ONCE + Strength.gain(main, 30, Strength.DREW_ONCE, 0.0, true)[1]
		other.attack_power = old
		saved.erase("eased_bow")
		main.FurnaceHeat.unpack(other, saved, main)
		check("one from an older journey comes down to it (floor %d)" % step[1], other.attack_power == mini(old, one.attack_power), "%d, not %d" % [other.attack_power, one.attack_power])
		var goblin = made("goblin"); var its = goblin.attack_power
		main.FurnaceHeat.unpack(goblin, {"heat": 0, "exp": 5}, main)
		check("nobody else does (floor %d)" % step[1], goblin.attack_power == its)
		for e in [one, other, goblin]: e.free()
	check("arrows start gently and grow with the depths", arrows[0] <= 7 and arrows[1] <= 8 and arrows[2] >= 11 and arrows[3] >= 13, str(arrows))
	at(3, 4, 1)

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
	bows()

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

	# --- what armour keeps out
	var share = 0.25
	var at_first = true; var never_less = true; var falls = true; var light = true; var in_between = 0
	for blow in range(1, 41):
		for heat in [0, 3, 6]:
			share = 0.25 + 0.01 * heat
			var before = 0
			for armour in range(0, 61):
				var old = maxi(maxi(1, ceili(blow * share - 0.001)), blow - armour)
				var late = Strength.through_armour(blow, armour, share, 10.0)
				at_first = at_first and Strength.through_armour(blow, armour, share, 0.0) == old and absi(Strength.through_armour(blow, armour, share, 1.0) - old) <= 1
				never_less = never_less and late >= old and late <= blow
				if armour > 0: falls = falls and late <= before
				if armour <= int(blow * 0.4): light = light and late == old
				if blow == 24 and heat == 3 and armour in [18, 22, 35]: in_between = in_between * 100 + late
				before = late
	check("the first floors stay as they were", at_first)
	check("late in the journey a blow is never less than before, nor more than it is", never_less)
	check("more armour never lets more by", falls)
	check("thin armour is worth all of itself", light)
	check("thick armour goes on helping (24 against 18, 22 and 35)", Strength.through_armour(24, 18, 0.28, 10.0) > Strength.through_armour(24, 22, 0.28, 10.0) and Strength.through_armour(24, 22, 0.28, 10.0) > Strength.through_armour(24, 35, 0.28, 10.0), str(in_between))
	check("but a blow it equals is not brushed off", Strength.through_armour(22, 22, 0.28, 10.0) >= 9 and Strength.through_armour(22, 22, 0.28, 0.0) == 7)
	at(2, 4, 0); var soon = Strength.gain(main, 10, 3)[1]
	at(2, 4, 3); var in_the_end = Strength.gain(main, 10, 3)
	check("small fry hits harder in the last domain than by depth alone", in_the_end[1] - soon > roundi(Strength.ATTACK_PER_STAGE * 6), "%s after %s" % [in_the_end, soon])

	# in a real fight, on the player and on nobody else
	main._current_branch = 0; main.current_floor = 4; main.campaign.cores.assign([0, 2, 3])
	var player = main.player
	player.max_hp = 1000; player.dexterity = 44; player.link_state.clear()
	var armour_now: int = player.defense_power
	var here: Vector2i = main.tile_map.local_to_map(player.position)
	for e in get_nodes_in_group("enemies"): if not e.is_queued_for_deletion(): e.free()
	var striker = main.campaign._spawn("goblin", here + Vector2i(1, 0))
	striker.attack_power = 24; striker.penetration_rate = 0.0; striker.hit_rate = 1.0; striker.heat = 0; striker.on_hit_effects = {}
	player.hp = 1000; player.deep_wound = 0
	await main._handle_attack(striker, player)
	var expected = Strength.through_armour(24, armour_now, 0.25, Strength.stage(main))
	check("that is what lands", 1000 - player.hp == expected and expected > 6, "%d of %d, armour %d" % [1000 - player.hp, expected, armour_now])
	check("no more of it goes deep than a quarter", player.deep_wound == 6, str(player.deep_wound))
	var friend = main.campaign._spawn("goblin", here + Vector2i(2, 0))
	friend.max_hp = 500; friend.hp = 500; friend.defense = armour_now
	await main._handle_attack(striker, friend)
	check("others are struck as before", 500 - friend.hp == 6 or 500 - friend.hp == 24 - armour_now, str(500 - friend.hp))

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
