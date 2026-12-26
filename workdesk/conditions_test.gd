extends SceneTree

# The HUD's list of active buffs and debuffs: every effect the player can have
# shows up with a readable name, disappears when its cause does, and fits.

var failures = 0
var main
var player
var hud

func _initialize(): call_deferred("run")

func check(label: String, ok: bool, detail: String = ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func ids() -> Array:
	return Conditions.list(player, main).map(func(c): return c.id)

func find(id: String) -> Dictionary:
	for condition in Conditions.list(player, main):
		if condition.id == id: return condition
	return {}

func rows() -> Array:
	return hud.condition_list.get_children().filter(func(n): return n.has_meta("condition")).map(func(n): return n.get_meta("condition"))

func refresh():
	hud.update_conditions(Conditions.list(player, main))
	await process_frame
	await process_frame

func run():
	root.size = Vector2i(1152, 648)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	for i in 5: await process_frame
	main._is_on_world_map = false
	hud = root.get_node("PlayerUi")
	player = main.player
	for group in ["enemies", "npcs", "allies"]:
		for actor in get_nodes_in_group(group): actor.remove_from_group(group)
	var state = root.get_node("GameState")
	state.player_class = 0
	var gear = player.equipment_component.equipment_data
	gear.clear()
	player.equipment_component.bag_data.clear()
	var cell = Vector2i(20, 20)
	for x in range(18, 24):
		for y in range(18, 24): main._map_data[x][y] = MapDefinitions.CellType.FLOOR
	player.position = Vector2(cell) * 32
	player.is_in_grass = false
	player.is_on_water = false
	player.is_on_crystal = false
	player.status_effects.clear()
	player.hunger = 100
	await refresh()
	check("nothing is listed when nothing is active", ids().is_empty() and not hud.condition_list.visible, str(ids()))
	var calm_height = hud.status_panel.size.y

	for id in ["paralysis", "sleep", "burn", "poison", "rooted"]: player.apply_effect(id, {"duration": 4, "damage": 2})
	var unnamed = []
	for id in ["paralysis", "sleep", "burn", "poison", "rooted"]:
		var entry = find(id)
		if entry.is_empty() or entry.name == id or entry.short == "" or entry.turns != 4 or not Conditions.ICONS.has(entry.icon): unnamed.append(id)
	check("every timed effect has a name, a meaning, an icon and its turns", unnamed.is_empty(), str(unnamed))
	check("burning shows its real damage", find("burn").short == "毎ターン2ダメージ", str(find("burn").short))
	await refresh()
	check("the HUD shows a row for each", rows().size() == 5, str(rows()))

	player.process_status_effects()
	check("turns count down with the effect", find("poison").turns == 3)
	player.status_effects.clear()
	await refresh()
	check("rows go away with the effects", rows().is_empty() and not hud.condition_list.visible)
	check("the panel returns to its own size", is_equal_approx(hud.status_panel.size.y, calm_height), "%s / %s" % [hud.status_panel.size.y, calm_height])

	player.hunger = 1
	check("hunger is not listed while food is left", find("starving").is_empty())
	player.hunger = 0
	check("starving is listed at 0", find("starving").get("short", "") == "攻-20% 防-10%", str(find("starving")))
	player.hunger = 100
	player.decay_sleep_timer = 4
	check("oncoming sleep is announced", find("drowsy").get("turns", -1) == 4)
	player.decay_sleep_timer = -1

	main._map_data[cell.x][cell.y] = MapDefinitions.CellType.WATER
	check("deep water spoils the aim", find("footing").get("short", "") == "命中-25%", str(find("footing")))
	main._map_data[cell.x][cell.y] = MapDefinitions.CellType.FLOOR
	check("dry ground does not", find("footing").is_empty())
	player.is_on_crystal = true
	check("crystal floor is listed", not find("crystal").is_empty())
	player.is_on_crystal = false

	state.player_class = 1
	var foes = []
	for offset in [Vector2i(1, 0), Vector2i(0, 1)]:
		var foe = load("res://actors/enemy/enemy.tscn").instantiate()
		foe.apply_definition(EnemyDatabase.get_enemy_def("goblin"))
		foe.position = Vector2(cell + offset) * 32
		foe.add_to_group("enemies")
		main.add_child(foe)
		foes.append(foe)
	check("fighting spirit counts the enemies beside you", find("instinct").get("short", "") == "攻+80%", str(find("instinct")))
	main._is_on_world_map = true
	check("the world map lists nothing about the ground", find("instinct").is_empty() and find("footing").is_empty())
	main._is_on_world_map = false
	state.player_class = 0
	main.shadow_clone_manager.spawn_clone(player, 20)
	check("a shadow double shows how long it stays", find("shadow").get("turns", 0) == 20)

	# Gear: scattered in three places, then an effect that needs grass or water.
	for x in [0, 2, 4]:
		var item = BaseItem.new("conditions_fixture", "装備", null, EquipmentSlot.EquipmentType.WEAPON)
		item.connectors_initialized = true
		item.effects = {"crit_in_grass": true, "can_swim": true}
		gear.place_item(item, x, 0)
	check("scattered gear is listed", find("messy").get("short", "") == "命中-20%", str(find("messy")))
	player.is_in_grass = true
	check("the grass bonus is listed", find("grass_crit").get("short", "") == "会心+30%")
	player.is_in_grass = false
	state.player_class = 4
	player.is_on_water = true
	check("the swimmer's recovery is listed", not find("swim").is_empty())
	player.is_on_water = false
	state.player_class = 1

	# As much as can pile up at once: bad first, nothing cut off, above the log.
	for id in ["paralysis", "sleep", "burn", "poison", "rooted"]: player.apply_effect(id, {"duration": 12, "damage": 2})
	player.hunger = 0
	player.is_on_crystal = true
	var kinds = Conditions.list(player, main).map(func(c): return c.kind)
	var sorted_kinds = kinds.duplicate()
	var rank = {Conditions.BAD: 0, Conditions.MIXED: 1, Conditions.GOOD: 2}
	sorted_kinds.sort_custom(func(a, b): return rank[a] < rank[b])
	check("harmful effects come first", kinds == sorted_kinds, str(kinds))
	await refresh()
	check("long rows do not widen the panel", hud.status_panel.size.x <= 250.0, str(hud.status_panel.size))
	check("a full list stays above the log", hud.status_panel.get_rect().end.y <= 648 - 180, "%d rows, %s" % [rows().size(), hud.status_panel.get_rect()])

	print("CONDITIONS_TEST failures=%d" % failures)
	main.queue_free()
	await process_frame
	quit(1 if failures else 0)
