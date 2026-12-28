extends "res://workdesk/link_reactions_test.gd"

# The player's growth in a colour makes everything joined in that colour
# stronger: links, resonance and the crossings with other colours. Also that
# the level-up choice, the bag and the status screen say so.
#   godot --headless --path . --script res://workdesk/colour_growth_test.gd

const Growth = preload("res://ui/level_growth_selection.gd")

func grow(red := 0, blue := 0, yellow := 0, purple := 0):
	player.connector_affinity = {"red": red, "blue": blue, "yellow": yellow, "purple": purple}

func run_test():
	check_numbers()
	root.size = Vector2i(1152, 648)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 10: await process_frame
	main._change_floor(1, 0)
	for i in 8: await process_frame
	main.set_process(false)
	player = main.player
	player.dexterity = 20
	player.strength = 5
	arena()
	await check_crossings()
	check_words()
	await check_choice()
	print("FAILURES %d" % failures)
	quit(1 if failures else 0)

func check_numbers():
	for color in ConnectorRules.COLORS:
		for tier in [1, 2]:
			check("%s resonance %d starts as it was" % [color, tier], ConnectorRules.resonance(color, tier) == ConnectorRules.RESONANCE[color][tier - 1])
	var red = ConnectorRules.effects({"red": 2}, {"red": 3})
	check("red: links and resonance grow", red.attack == 8 and is_equal_approx(red.penetration_bonus, 0.13), str(red))
	red = ConnectorRules.effects({"red": 4}, {"red": 3})
	check("more so at tier II", red.attack == 18 and is_equal_approx(red.penetration_bonus, 0.26), str(red))
	var blue = ConnectorRules.effects({"blue": 4}, {"blue": 5})
	check("blue: defence and max HP", blue.defense == 26 and blue.max_hp == 22, str(blue))
	var tech = [0, 2, 3, 6].map(func(n): return ConnectorRules.effects({"yellow": 2}, {"yellow": n}).dexterity)
	check("yellow: one 技 per three points", tech == [1, 1, 2, 3], str(tech))
	tech = [0, 1, 2, 5].map(func(n): return ConnectorRules.effects({"yellow": 4}, {"yellow": n}).dexterity)
	check("per two at tier II", tech == [3, 3, 4, 5], str(tech))
	var purple = ConnectorRules.effects({"purple": 4}, {"purple": 3})
	check("purple: max MP", purple.max_mp == 14 and purple.intelligence == 2, str(purple))
	var other = ConnectorRules.effects({"red": 2}, {"blue": 9, "yellow": 9, "purple": 9})
	check("other colours do nothing for red", other == ConnectorRules.effects({"red": 2}), str(other))
	check("the next tier is told as it would be", ConnectorRules.describe_color("blue", 1, 4).next.contains("最大HP+9"), ConnectorRules.describe_color("blue", 1, 4).next)
	check("a crossing takes both of its colours", LinkReactions.crossing_points("overrun", {"red": 3, "blue": 9, "yellow": 2}) == 5)
	check("返し火花 does not grow", LinkReactions.crossing_points("counter_spark", {"red": 5, "blue": 5}) == 0 and LinkReactions.growth_text("counter_spark") == "")
	check("nor do pairs and circuits", ["ram_shield", "perpetual"].all(func(id): return LinkReactions.crossing_points(id, {"red": 9}) == 0))
	check("limits hold", LinkReactions.crossing_value("sidestep", 99) == 0.35 and LinkReactions.crossing_value("blood_fuel", 99) == 0.5 and LinkReactions.crossing_value("mana_shell", 99) == 3.0)

func check_crossings():
	var hits = []
	for points in [0, 4]:
		wear("long_sword", "hunter_ring", "red", "yellow", -5.0)
		grow(points, 2 if points else 0)
		var foe = spawn(R); var beside = spawn(U)
		await main._handle_attack(player, foe)
		hits.append(200 - beside.hp)
		foe.free(); beside.free()
	check("流れ打ち hits harder with red", hits[0] == player.attack_power and hits[1] == hits[0] + 4, str(hits))

	wear("long_sword", "mage_robe", "red", "purple")
	player.max_hp = 40; player.hp = 40; player.mp = 0
	grow(); var full = LinkEffects.blood_price(player, 5)
	grow(2, 0, 0, 2); var less = LinkEffects.blood_price(player, 5)
	grow(9, 0, 0, 9); var least = LinkEffects.blood_price(player, 5)
	check("血の触媒 gets cheaper, down to half", [full, less, least] == [10, 8, 5], str([full, less, least]))
	player.on_skill_executed({"id": "test", "mp_cost": 5}, false)
	check("and that is what it takes", player.hp == 35, str(player.hp))

	wear("round_shield", "hunter_ring", "blue", "yellow")
	grow(0, 8, 7)
	var dodged = range(1000).filter(func(_i): return LinkEffects.sidestep(player)).size()
	check("見切り dodges about 35 in 100", dodged > 290 and dodged < 410, str(dodged))

	wear("round_shield", "mage_robe", "blue", "purple")
	grow(0, 5, 0, 5)
	player.hp = 30; player.mp = 2
	player.take_damage(12)
	check("魔力の殻 takes three per MP", player.hp == 24 and player.mp == 0, "%d HP %d MP" % [player.hp, player.mp])
	var sound = true
	for points in 11:
		grow(0, points)
		for mp in range(0, 25):
			player.hp = 40; player.mp = mp
			var left = LinkEffects.soak(player, 30)
			sound = sound and player.mp >= 0 and left >= 15 and (30 - left) <= mp * 3.0
	check("and never runs below zero", sound)

	var cuts = []
	for points in [0, 3]:
		arena()
		wear("hunter_ring", "mage_robe", "yellow", "purple", 5.0, 5.0)
		grow(0, 0, points, points)
		var foe = spawn(R)
		await main._handle_attack(player, foe)
		cuts.append(200 - foe.hp - player.attack_power * 2)
		check("回り込み still slips through", cell_of(player) == O + R * 2, str(cell_of(player) - O))
	check("and cuts on the way with yellow and purple", cuts == [0, 6], str(cuts))
	arena()
	wear("hunter_ring", "mage_robe", "yellow", "purple", 5.0, 5.0)
	var weak = spawn(R, player.attack_power * 2 + 3)
	await main._handle_attack(player, weak)
	check("the cut can finish the enemy", gone(weak) and cell_of(player) == O + R * 2)

	arena()
	var struck = []
	for points in [0, 6]:
		wear("long_sword", "round_shield", "red", "blue")
		grow(points, points)
		var foe = spawn(R)
		await main._handle_attack(foe, player)
		struck.append(200 - foe.hp)
		player.hp = 40
		foe.free()
	check("返し火花 stays a quarter of the attack", struck[0] == struck[1] and struck[0] == maxi(1, player.attack_power / 4), str(struck))

func check_words():
	wear("long_sword", "hunter_ring", "red", "red")
	grow(3, 1)
	check("the choice says what it does now", Growth.growth_effect(player, "red") == "赤1本 攻撃+4→+5", Growth.growth_effect(player, "red"))
	check("or what a link would give", Growth.growth_effect(player, "blue") == "青の接続なし（1本つなぐと防御+3）", Growth.growth_effect(player, "blue"))
	wear("long_sword", "hunter_ring", "red", "yellow")
	check("crossings are named", Growth.growth_effect(player, "yellow").ends_with("／流れ打ち 威力+4"), Growth.growth_effect(player, "yellow"))
	check("only for their colours", not Growth.growth_effect(player, "blue").contains("流れ打ち"))
	for id in ["overrun", "blood_fuel", "sidestep", "mana_shell", "backstep"]:
		var text = LinkReactions.effect_text(id, {"red": 2, "blue": 2, "yellow": 2, "purple": 2})
		check("%s tells its growth" % id, text.contains("〔適性で") and not text.contains("%d") and LinkReactions.growth_text(id) != "", text + " " + LinkReactions.growth_text(id))
	check("no growth, no note", LinkReactions.effect_text("overrun") == LinkReactions.info("overrun").effect)
	var status = load("res://ui/status_ui.gd").new()
	root.add_child(status)
	player.discovered_reactions.assign(["overrun"])
	status.open()
	check("status shows what one link gives", status.left_rich_label.text.contains("攻撃+4") and status.left_rich_label.text.contains("防御+2"))
	check("and the crossing's growth", status.right_rich_label.text.contains("赤・黄の適性1につき"))
	status.close()
	status.queue_free()

func check_choice():
	wear("long_sword", "hunter_ring", "red", "yellow")
	player.pending_growth_choices = 0
	player.pending_connector_choices = 1
	player._show_growth_selection()
	for i in 200:
		await process_frame
		if not player.is_level_up_sound_playing(): break
	var screen = player._growth_selection
	screen.refresh()
	for i in 4: await process_frame
	var panel = screen.content.get_child(0)
	check("four colours to choose from", screen.buttons.size() == 4)
	check("each says what it does with this gear", screen.buttons.all(func(b): return b.text.contains("今の装備で：")), screen.buttons[0].text)
	check("the panel fits the window", panel.size.y <= 648 and panel.size.x <= 1152, str(panel.size))
	var before = player.connector_affinity.red
	screen._choose("red")
	check("and choosing raises the colour", player.connector_affinity.red == before + 1)
