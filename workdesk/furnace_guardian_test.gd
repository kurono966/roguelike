extends SceneTree

# The guardian of the furnace: its shield and what stops it, marks that can
# always be walked through, the opening and the places it spares, and that a
# save or a retreat does not break any of it.

const Guardian = preload("res://world/furnace_guardian.gd")
const SAVE = "user://furnace_guardian_test.cfg"
const C = MapDefinitions.CellType

var fails := 0
var main
var campaign
var guardian
var player

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func cell(node) -> Vector2i: return main.tile_map.local_to_map(node.position)
func put(node, at: Vector2i): node.position = Vector2(at) * 32
func boss(): return campaign._find_enemy("furnace_guardian")

func meet(cores: Array, at := Vector2i(25, 27)):
	for enemy in get_nodes_in_group("enemies"): enemy.free()
	campaign.cores.assign(cores)
	campaign.guardian_defeated = false
	campaign.pylons.assign([true, true])
	campaign._prepare_arena()
	campaign.pylons[0] = not cores.has(4)
	player.hp = player.max_hp
	player.status_effects.clear()
	put(player, at)
	main._calculate_fov()
	return boss()

func run():
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 6: await process_frame
	main.set_process(false)
	main._is_on_world_map = false
	player = main.player
	player.max_hp = 500
	campaign = main.campaign
	guardian = campaign.guardian
	campaign.cores.assign([2, 3, 5])
	main._change_floor(0, 0, true, false, main._starting_village_pos)
	await process_frame
	campaign.enter_final()
	await process_frame
	check("the arena has its guardian", boss() != null and main._current_branch == campaign.FINAL_BRANCH)

	# --- the shield
	var foe = meet([3])
	put(foe, Vector2i(25, 26))
	check("both amplifiers let little through", guardian.soften(foe, 40, player) == 12)
	campaign.pylons[0] = false
	check("one of them half", guardian.soften(foe, 40, player) == 20)
	campaign.pylons[1] = false
	check("none all of it", guardian.soften(foe, 40, player) == 40 and guardian.mark() == "")
	guardian.bare = 2
	check("and twice as much with its core bare", guardian.soften(foe, 40, player) == 80)
	campaign.pylons.assign([true, true])
	check("the shield holds even then", guardian.soften(foe, 40, player) == 24)
	guardian.bare = 0
	put(player, Vector2i(25, 31))
	check("from afar less still", guardian.soften(foe, 40, player) == 6)
	var before = foe.hp
	foe.take_damage(40, player)
	check("that is what a hit really does", before - foe.hp == 6, str(before - foe.hp))

	# --- its skin: of one great blow only a part gets in
	foe = meet([3])
	put(foe, Vector2i(25, 26))
	campaign.pylons.assign([false, false])
	check("fifty get in whole", guardian.soften(foe, 50, player) == 50)
	check("a quarter of what is more", guardian.soften(foe, 130, player) == 70)
	check("a greater blow still does more", guardian.soften(foe, 230, player) > guardian.soften(foe, 130, player))

	# --- it holds its ground at each turn of the fight, whatever hits it
	var two_thirds = int(foe.max_hp * 0.66)
	var one_third = int(foe.max_hp * 0.33)
	guardian.met = true
	foe.hp = two_thirds + 10
	guardian.bare = 3
	foe.take_damage(400, player)
	check("no blow carries it past two thirds", foe.hp == two_thirds, "%d, not %d" % [foe.hp, two_thirds])
	check("there its core closes and a satellite wakes", guardian.bare == 0 and campaign.pylons.has(true))
	check("and it opens anew at once", campaign.act_guardian(foe) and guardian.countdown >= 3 and guardian.stage == 1)
	# Driven on to the next turn while it counts: it is not laid bare, it goes on.
	campaign.pylons.assign([false, false])
	foe.hp = one_third + 5
	foe.take_damage(400, player)
	check("nor past one third", foe.hp == one_third and guardian.stage == 1 and guardian.countdown > 0)
	guardian.countdown = 1
	campaign.act_guardian(foe)
	check("then it is not laid bare", guardian.bare == 0 and guardian.countdown == 0)
	check("but goes on to the last opening", campaign.act_guardian(foe) and guardian.countdown >= 3 and guardian.stage == 2)
	guardian.countdown = 1
	campaign.act_guardian(foe)
	check("after which it lies bare", guardian.bare == Guardian.BARE_TURNS)
	# It never becomes proof against everything, even when it cannot open.
	foe = meet([3])
	put(foe, Vector2i(25, 26))
	campaign.pylons.assign([false, false])
	var blows = 0
	while foe.hp > 0 and blows < 60:
		foe.take_damage(100, player)
		blows += 1
	check("whoever keeps hitting wins", foe.hp <= 0 and blows < 12, str(blows))

	# --- the depth of the night drives its fire
	foe = meet([3])
	campaign.pylons.assign([true, true])
	var calm_night = guardian.damage()
	var turns_before = campaign.heat.turns
	campaign.heat.turns = 6000
	check("its fire is hotter deep in the night", calm_night == 15 and guardian.damage() == roundi(15 * (1.0 + 0.05 * campaign.heat.felt())) and campaign.heat.felt() == 6, "%d at %d" % [guardian.damage(), campaign.heat.felt()])
	campaign.heat.turns = turns_before

	# --- its fists
	put(player, Vector2i(25, 27))
	player.hp = 500
	guardian.burn_with_fists(foe, player)
	check("its fists burn while the amplifiers run", player.hp == 494, str(player.hp))
	campaign.pylons.assign([false, false])
	guardian.burn_with_fists(foe, player)
	check("and only then", player.hp == 494)

	# --- marks: they begin where the player is and always leave a way
	var ways = 0
	var starts = 0
	var tries = 0
	var most = 0
	var kinds = {}
	for i in 240:
		foe = meet([3])
		put(foe, Vector2i(randi_range(17, 33), randi_range(17, 33)))
		put(player, Vector2i(randi_range(17, 33), randi_range(17, 33)))
		if not guardian._is_ground(cell(foe)) or not guardian._is_ground(cell(player)) or cell(foe) == cell(player): continue
		guardian.stage = i % 3
		guardian.far_blows = i % 2
		if not guardian._mark(foe): continue
		tries += 1
		starts += int(guardian.queue[0].cells.has(cell(player)))
		ways += int(guardian.has_way_through(guardian.queue))
		most = maxi(most, guardian.queue.size())
		for blow in guardian.queue: kinds[blow.kind] = true
	check("every pattern can be walked through", tries > 60 and ways == tries, "%d of %d" % [ways, tries])
	check("and starts where the player stands", starts == tries)
	check("one to three at a time", most == 3)
	check("all eight patterns are used", kinds.size() == 8, str(kinds.keys()))

	# --- one a turn
	foe = meet([3], Vector2i(25, 24))
	guardian.stage = 2
	guardian.until_opening = 20
	guardian.rest = 0
	var hp = player.hp
	check("it marks first", campaign.act_guardian(foe) and player.hp == hp and not campaign.warning_cells.is_empty())
	var first = guardian.queue.size()
	check("the next to fall are the red ones", first == 3 and campaign.warning_cells == guardian.queue[0].cells)
	var second = guardian.queue[1].cells.duplicate()
	campaign.act_guardian(foe)
	check("whoever stays is burnt", hp - player.hp == 15, str(hp - player.hp))
	check("then comes the second", guardian.queue.size() == 2 and campaign.warning_cells == second)
	campaign.act_guardian(foe)
	campaign.act_guardian(foe)
	check("and after the last it rests", guardian.queue.is_empty() and campaign.warning_cells.is_empty() and guardian.rest == Guardian.REST[2])

	# --- its weight
	foe = meet([3], Vector2i(25, 27))
	guardian.met = true
	guardian.rest = 10
	hp = player.hp
	var turns = range(4).map(func(_i): return campaign.act_guardian(foe))
	check("it walks every other turn", turns == [false, true, false, true], str(turns))
	check("and throws an ember in between", hp - player.hp == 10, str(hp - player.hp))
	put(player, Vector2i(28, 30))
	put(foe, Vector2i(28, 26))
	hp = player.hp
	campaign.act_guardian(foe)
	campaign.act_guardian(foe)
	check("a pillar keeps embers off", player.hp == hp)
	put(player, Vector2i(26, 24))
	put(foe, Vector2i(25, 23))
	check("beside it there is no waiting", not campaign.act_guardian(foe) and not campaign.act_guardian(foe))

	# --- the leap
	foe = meet([3], Vector2i(25, 32))
	guardian.met = true
	guardian.rest = 0
	guardian.far_blows = 1
	campaign.act_guardian(foe)
	check("it leaps after whoever keeps away", guardian.queue[0].kind == "leap" and guardian.queue[0].landing == Vector2i(25, 32))
	put(player, Vector2i(27, 33))
	campaign.act_guardian(foe)
	for i in 40: await process_frame
	check("and comes down where it marked", cell(foe) == Vector2i(25, 32), str(cell(foe)))

	# --- the opening
	foe = meet([3], Vector2i(25, 27))
	guardian.met = true
	foe.hp = int(foe.max_hp * 0.6)
	hp = player.hp
	check("at two thirds it opens its core", campaign.act_guardian(foe) and guardian.countdown >= 3 and guardian.stage == 1)
	check("which burns what it sees", campaign.warning_cells.has(Vector2i(25, 27)) and not campaign.warning_cells.has(Vector2i(20, 21)))
	main._calculate_fov()
	check("the spared places are shown", not guardian.shelter().is_empty() and guardian.shelter().all(func(c): return not main._has_line_of_sight(cell(foe), c)))
	var left = guardian.countdown
	for i in left - 1: campaign.act_guardian(foe)
	check("not before the countdown is over", player.hp == hp and guardian.countdown == 1)
	campaign.act_guardian(foe)
	check("then it burns whoever is in sight", hp - player.hp == 45 and guardian.bare == Guardian.BARE_TURNS, str(hp - player.hp))
	campaign.pylons.assign([false, false])
	put(player, Vector2i(21, 26))
	for i in Guardian.BARE_TURNS: check("it does nothing while bare", campaign.act_guardian(foe))
	check("then the amplifier farther away starts again", campaign.pylons == [false, true] and guardian.bare == 0)
	foe = meet([3, 4], Vector2i(25, 27))
	campaign.pylons.assign([false, false])
	put(player, Vector2i(29, 26))
	guardian._start_one_amplifier()
	check("the volcano's core keeps the first one out", campaign.pylons == [false, true])

	# From everywhere in the arena there is time to hide.
	var stuck = []
	for x in range(16, 35): for y in range(16, 34):
		var at = Vector2i(x, y)
		foe = boss()
		put(foe, Vector2i(25, 23) if (x + y) % 2 == 0 else Vector2i(25, 28))
		if not guardian._is_ground(at) or at == cell(foe): continue
		put(player, at)
		guardian.calm()
		if not guardian._begin_opening(foe): stuck.append(at)
	check("from everywhere there is time to hide", stuck.is_empty(), str(stuck.slice(0, 5)))
	guardian.calm()

	# --- behind a pillar one is spared
	foe = meet([3], Vector2i(22, 21))
	put(foe, Vector2i(22, 25))
	hp = player.hp
	guardian._begin_opening(foe)
	guardian.countdown = 1
	campaign.act_guardian(foe)
	check("behind a pillar one is spared", player.hp == hp and guardian.bare > 0)

	# --- a save in the middle of it
	foe = meet([3], Vector2i(25, 25))
	guardian.stage = 2
	guardian.until_opening = 20
	guardian.rest = 0
	guardian.met = true
	campaign.act_guardian(foe)
	var packed = str(guardian.pack())
	var marks = campaign.warning_cells.duplicate()
	var saver = root.get_node("SaveManager")
	check("saved", saver.save_game(player, main, SAVE))
	guardian.reset()
	await main._load_game(SAVE)
	for i in 3: await process_frame
	check("a save keeps all that is to come", str(guardian.pack()) == packed and campaign.warning_cells == marks, "%s\n%s" % [packed, guardian.pack()])
	campaign.restore({"warning_cells": [Vector2i(25, 25)], "cores": [2, 3, 5]})
	check("an older save starts afresh", guardian.stage == 0 and guardian.queue.is_empty())
	foe = boss()
	campaign.act_guardian(foe)
	check("and its one mark still falls", campaign.warning_cells.is_empty() and guardian.rest == Guardian.REST[0])

	# --- leaving
	foe = meet([3])
	foe.hp = 40
	guardian.stage = 2
	campaign.pylons.assign([false, false])
	guardian.recover(foe)
	check("whoever leaves finds it whole again", foe.hp == foe.max_hp and guardian.stage == 0 and campaign.pylons == [true, true])
	foe.hp = 0
	guardian._begin_opening(foe)
	foe.die()
	check("with it falls what it was about to do", campaign.guardian_defeated and campaign.warning_cells.is_empty() and guardian.countdown == 0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	main.queue_free()
	await process_frame
	print("FAILURES: ", fails)
	quit(1 if fails else 0)
