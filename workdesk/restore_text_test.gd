extends SceneTree
# Every item that restores HP, MP or food says how much, wherever items are described, and gives just that.
const Compare = preload("res://ui/gear_compare.gd")
const Mimic = preload("res://actors/enemy/mimic.gd")
var failures := 0
var main
var p

func _initialize(): call_deferred("run")
func check(what: String, ok: bool, detail := ""):
	if ok: print("ok   ", what)
	else:
		failures += 1
		print("FAIL ", what, "  ", detail)
# "" when the HP and MP on the screen are the player's.
func on_screen() -> String:
	var ui = root.get_node("PlayerUi")
	var wrong = []
	if ui.hp_label.text != "%d/%d" % [p.hp, p.max_hp]: wrong.append("HP %d/%d, shown %s" % [p.hp, p.max_hp, ui.hp_label.text])
	if ui.mp_label.text != "%d/%d" % [p.mp, p.max_mp] or not is_equal_approx(ui.mp_bar.value, p.mp) or not is_equal_approx(ui.mp_bar.max_value, p.max_mp):
		wrong.append("MP %d/%d, shown %s, bar %s of %s" % [p.mp, p.max_mp, ui.mp_label.text, ui.mp_bar.value, ui.mp_bar.max_value])
	return "; ".join(wrong)

# What pointing at a cell shows.
func hover(cell: Vector2i) -> String:
	var ui = root.get_node("GameUI")
	var look = main.target_manager
	if not look.is_active(): look.start_look_targeting(p.position)
	look.keyboard_target_grid = cell
	main._update_tooltip()
	return ui.tooltip_title_label.text + "\n" + ui.tooltip_body_label.text
func item(id: String): return ItemDatabase.get_item_by_id(id).duplicate(true)

func run():
	seed(3)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 8: await process_frame
	main.set_process(false)
	main._is_on_world_map = false
	p = main.player
	for e in get_nodes_in_group("enemies"): e.free()

	# --- what is written is what happens
	var told = {}
	for data in ItemDatabase.get_all_items():
		if data.is_equippable(): continue
		var one = data.duplicate(true)
		p.status_effects.clear()
		p.max_hp = 300; p.hp = 1; p.deep_wound = 0
		p.max_mp = 300; p.mp = 0
		p.hunger = 0
		root.get_node("PlayerUi").update_hp(p.hp, p.max_hp)
		root.get_node("PlayerUi").update_mp(p.mp, p.max_mp)
		p.use_item(one)
		var bars = on_screen()
		check("%s: the bars show it at once" % one.name, bars == "", bars)
		var parts = []
		if p.hp > 1: parts.append("HP +%d" % (p.hp - 1))
		if p.mp > 0: parts.append("MP +%d" % p.mp)
		if p.hunger >= p.max_hunger: parts.append("満腹度 全回復")
		elif p.hunger > 0: parts.append("満腹度 +%d" % p.hunger)
		check("%s: %s" % [one.name, one.restore_text() if one.restore_text() != "" else "-"], one.restore_text() == "　".join(parts), "gave %s" % [parts])
		if one.restore_text() != "": told[one.id] = one.restore_text()
	# --- every other way to gain or lose MP
	p.max_mp = 40; p.mp = 10
	check("a longer bar shows", on_screen() == "", on_screen())
	for change in [func(): p.mp_heal(3), func(): p.mp -= 5, func(): p.mp = p.max_mp, func(): p.max_mp = 25; p.mp = 7, func(): main.world_objects._restore_mp(4)]:
		change.call()
		check("the MP bar follows to %d/%d" % [p.mp, p.max_mp], on_screen() == "", on_screen())

	check("ten items restore something", told.size() >= 10, str(told.keys()))
	check("the golden gummy does not promise all HP", told.golden_gummy == "HP +50　満腹度 全回復" and not "完全" in item("golden_gummy").description)
	check("gear says nothing of the kind", ItemDatabase.get_all_items().filter(func(i): return i.is_equippable()).all(func(i): return i.restore_text() == ""))

	# --- in the bag
	var panel = Compare.new()
	root.add_child(panel)
	var view = root.get_node("GameUI").unified_ui.bag_view
	for id in ["potion", "ether", "gummy", "potion_str"]:
		panel.show_item(p, item(id), view, false)
		check("the panel beside the bag: " + id, panel.body.get_parsed_text().contains("回復　" + told[id]), panel.body.get_parsed_text())
	panel.free()
	var shown = view._create_item_view(item("high_ether"))
	var tip = shown.tooltip_text
	shown.free()
	check("the tip on it", "回復：" + told.high_ether in tip, tip)
	var trade = load("res://ui/trade_ui.gd").new()
	check("the merchant's text", "回復　" + told.silver_gummy in trade._describe(item("silver_gummy")))
	trade.free()

	# --- on the ground, and what only pretends to lie there
	# (the scrolls above have carried the player off: an empty hall instead)
	for group in ["enemies", "npcs", "allies"]:
		for other in get_nodes_in_group(group): other.free()
	for x in range(20, 32): for y in range(20, 32): main._map_data[x][y] = main.CellType.FLOOR
	p.position = Vector2(25, 25) * 32
	main._calculate_fov()
	var spot = Vector2i(26, 25)
	for i in get_nodes_in_group("items"): i.free()
	main.spawn_world_item(item("high_potion"), Vector2(spot) * 32)
	await process_frame
	var lying = get_nodes_in_group("items")[0]
	lying.visible = true
	check("on the map", told.high_potion in hover(spot), hover(spot))
	lying.free()
	var fake = load("res://actors/enemy/enemy.tscn").instantiate()
	fake.apply_definition(EnemyDatabase.get_enemy_def("mimic"))
	fake.position = Vector2(spot) * 32
	fake.add_to_group("enemies"); fake.add_to_group("entities")
	main.add_child(fake)
	Mimic.disguise(fake, item("high_potion"))
	fake.visible = true
	check("a mimic is not given away by a missing line", Mimic.hidden_in(main).size() == 1 and told.high_potion in hover(spot) and not "上級霊薬" in hover(spot), hover(spot))

	# --- an older save knew nothing of the potion's food
	var bottle = main._deserialize_item({"id": "potion_str", "name": "怪力の薬", "heal": 0, "restore_mp": 0, "restore_hunger": 0, "description": "", "shape": [Vector2i.ZERO], "owner_tag": "someone", "owner_name": "村人"})
	check("an old bottle is as good as a new one", bottle.restore_text() == told.potion_str, bottle.restore_text())
	check("and still belongs to whom it did", VillageLife.is_owned(bottle))

	print("FAILURES: ", failures)
	quit(1 if failures else 0)
