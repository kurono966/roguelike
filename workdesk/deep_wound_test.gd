extends SceneTree
# 深手: what goes through the armour does not close by itself, and medicine sees to it first.
const DeepWound = preload("res://actors/deep_wound.gd")
const TEST_SAVE := "user://deep_wound_test.cfg"
var failures := 0
var main
var p

func _initialize(): call_deferred("run")

func check(what: String, ok: bool, detail := ""):
	if ok: print("ok   ", what)
	else:
		failures += 1
		print("FAIL ", what, "  ", detail)

func state() -> Array: return [p.hp, DeepWound.now(p)]
func set_hp(hp: int, deep: int):
	p.hp = hp
	p.deep_wound = deep
func item(id: String): return ItemDatabase.get_item_by_id(id).duplicate(true)
func said(text: String) -> bool: return root.get_node("LogUI").log_history.any(func(entry): return text in str(entry))
func pass_turns(n: int):
	for i in n: p.on_turn_end()

func run():
	seed(5)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 8: await process_frame
	main.set_process(false)
	main._is_on_world_map = false
	p = main.player
	for e in get_nodes_in_group("enemies"): e.free()
	p.equipment_component.equipment_data.clear()
	p.exp_to_next_level = 1 << 40
	p.max_hp = 50

	# --- the share of a blow
	check("thin armour: a fifth of the attack goes deep", DeepWound.pierced(10, 3, 3, 2) == 2)
	check("thick armour: all that gets through is deep", DeepWound.pierced(10, 40, 40, 2) == 2)
	check("penetration goes deep where it lets more by", DeepWound.pierced(16, 12, 3, 4) == 9, str(DeepWound.pierced(16, 12, 3, 4)))
	check("no armour, no penetration beyond the share", DeepWound.pierced(16, 0, 0, 4) == 4)

	# --- a real blow
	var foe = main.EnemyScene.instantiate()
	foe.apply_definition(EnemyDatabase.get_enemy_def("orc"))
	main.add_child(foe)
	foe.position = p.position + Vector2(32, 0)
	foe.attack_power = 20
	foe.penetration_rate = 0.0
	foe.heat = 0
	for armour in [[0, 20, 5], [40, 5, 5]]:
		var shell = item("ring")
		shell.defense = armour[0]
		p.equipment_component.equipment_data.clear()
		p.equipment_component.equipment_data.place_item(shell, 0, 0)
		p.max_hp = 50
		var seen = []
		for i in 40:
			set_hp(50, 0)
			await main.combat_manager.handle_attack(foe, p)
			if p.hp < 50: seen = [50 - p.hp + mini(p.defense_power, 0), DeepWound.now(p)]; break
		check("defence %d: %d of a blow of 20 go deep" % [armour[0], armour[2]], seen.size() == 2 and seen[1] == armour[2] and seen[0] >= seen[1], str(seen))
	p.equipment_component.equipment_data.clear()
	p.max_hp = 50

	# --- what is no blow through armour
	set_hp(50, 0)
	p.take_damage(12)
	check("falls, arrows and spells leave no deep wound", state() == [38, 0], str(state()))
	set_hp(50, 0)
	p.take_damage(6, null, ["normal"], false, 9)
	check("never deeper than the damage itself", state() == [44, 6], str(state()))
	for i in 9:
		p.hp = 40
		p.take_damage(5, null, ["normal"], false, 5)
	check("at most four tenths of max HP", DeepWound.now(p) == 15 and p.deep_wound == 20, "%d %d" % [DeepWound.now(p), p.deep_wound])

	# --- time and rest
	set_hp(20, 12)
	p.hunger = p.max_hunger
	p.turns_since_damage = 0
	pass_turns(80)
	check("time brings back all but the deep wound", state() == [38, 12], str(state()))
	p.heal(30)
	check("the halt is explained", said("残りの12は深手だ"))
	check("magic does not close it either", state() == [38, 12], str(state()))
	p.mp = p.max_mp
	main._start_rest()
	check("no resting over a deep wound alone", not main._is_resting)
	p.hp = 30
	main._rest_target_hp = false
	check("rest is for the part that heals", p.hp < DeepWound.ceiling(p))

	# --- medicine
	set_hp(30, 6)
	p.use_item(item("potion"))
	check("a potion closes the deep wound first", state() == [40, 0], str(state()))
	set_hp(20, 18)
	p.use_item(item("potion"))
	check("and only as much as it is worth", state() == [30, 8], str(state()))
	check("it says how much is left", said("深手が10癒えた。（残り8）"))
	set_hp(38, 12)
	p.use_item(item("high_potion"))
	check("a strong one heals it all", state() == [50, 0] and p.deep_wound == 0, str(state()))
	check("and says so", said("深手が12癒えた。"))
	set_hp(30, 20)
	p.use_item(item("golden_gummy"))
	check("so does the golden gummy", state() == [50, 0], str(state()))
	set_hp(35, 15)
	p.use_item(item("gummy"))
	check("plain food does not", state() == [35, 15], str(state()))
	set_hp(20, 15)
	main.world_objects._heal(10)
	check("herbs and campfires do", state() == [30, 5], str(state()))

	# --- gear, growth, saving
	set_hp(45, 5)
	p.max_hp = 40
	p.hp = mini(p.hp, p.max_hp)
	p.heal(5)
	p.max_hp = 50
	check("changing gear is no cure", state() == [40, 5], str(state()))
	set_hp(28, 14)
	var saver = root.get_node("SaveManager")
	check("saved", saver.save_game(p, main, TEST_SAVE))
	set_hp(50, 0)
	await main._load_game(TEST_SAVE)
	await process_frame
	p = main.player
	check("the save remembers it", p.hp == 28 and p.deep_wound == 14, "%d %d" % [p.hp, p.deep_wound])
	var ui = root.get_node("PlayerUi")
	ui.update_hp(p.hp, p.max_hp)
	check("the HP bar shows it", is_equal_approx(ui.hp_bar.sealed, 14.0) and ui.hp_bar.mark_of(ui.hp_bar.strokes() - 1) == ui.StrokeGauge.Mark.SEALED and ui.deep_label.text == "深手14", "%s %s" % [ui.deep_label.text, ui.hp_bar.sealed])
	p._refresh_growth_stats()
	check("a new level heals everything", DeepWound.now(p) == 0 and p.deep_wound == 0 and p.hp == p.max_hp)
	check("and the mark goes away", ui.hp_bar.sealed == 0.0 and not ui.deep_label.visible)

	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("FAILURES: ", failures)
	quit(1 if failures else 0)
