extends SceneTree

# Poison hurts monsters as it hurts the player, and the IN SIGHT list tells what
# each creature is suffering from, with turn counts that match what happens.

var failures = 0
var main
var cell = Vector2i(20, 20)

func _initialize(): call_deferred("run")

func check(label: String, ok: bool, detail: String = ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func spawn(id: String, at: Vector2i, hp: int = 40):
	var e = load("res://actors/enemy/enemy.tscn").instantiate()
	e.apply_definition(EnemyDatabase.get_enemy_def(id))
	e.max_hp = hp
	e.hp = hp
	e.loot_table = {}
	e.position = Vector2(at) * 32
	e.add_to_group("enemies")
	e.add_to_group("entities")
	main.add_child(e)
	return e

func entry(creature, id: String) -> Dictionary:
	for condition in Conditions.of_creature(creature, main):
		if condition.id == id: return condition
	return {}

func run():
	root.size = Vector2i(1152, 648)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	for i in 5: await process_frame
	main._is_on_world_map = false
	for group in ["enemies", "npcs", "allies"]:
		for actor in get_nodes_in_group(group): actor.free()
	for x in range(14, 28):
		for y in range(14, 28):
			main._map_data[x][y] = MapDefinitions.CellType.FLOOR
	main.terrain_features.clear_all()
	var player = main.player
	player.position = Vector2(cell) * 32

	# Poison
	var goblin = spawn("goblin", cell + Vector2i(1, 0))
	goblin.apply_effect("poison", {"duration": 5, "damage": 1})
	check("poison is listed with its damage and turns", entry(goblin, "poison").get("turns", 0) == 5 and entry(goblin, "poison").short == "1ダメージ", str(entry(goblin, "poison")))
	goblin.process_turn_effects()
	check("poison hurts a monster each turn", goblin.hp == 39, "hp %d" % goblin.hp)
	for i in 6: goblin.process_turn_effects()
	check("poison does its full damage and ends", goblin.hp == 35 and not goblin.status_effects.has("poison"), "hp %d" % goblin.hp)

	var level = player.level
	var experience = player.exp
	var weak = spawn("goblin", cell + Vector2i(0, 1), 1)
	weak.apply_effect("poison", {"duration": 3, "damage": 1})
	weak.apply_effect("burn", {"duration": 3, "damage": 1})
	weak.process_turn_effects()
	check("poison can finish a monster off", weak.hp <= 0 and weak.is_queued_for_deletion(), "hp %d" % weak.hp)
	check("only one effect strikes the final blow", weak.hp == 0, "hp %d" % weak.hp)
	check("the kill is rewarded once", player.level > level or player.exp == experience + weak.exp_reward, "%d -> %d" % [experience, player.exp])

	# The number shown for lost turns is the number of turns actually lost.
	var mismatch = []
	for id in ["paralyze", "floundering"]:
		for duration in [1, 2, 3, 5]:
			goblin.status_effects = {id: {"duration": duration}}
			var shown = entry(goblin, id).turns
			var lost = 0
			while goblin.status_effects.has(id):
				goblin.process_turn_effects()
				if goblin.is_paralyzed(): lost += 1
			if shown != lost: mismatch.append([id, duration, shown, lost])
	check("the turns shown are the turns lost", mismatch.is_empty(), str(mismatch))

	# Every effect a creature can get is named.
	goblin.status_effects = {}
	for id in ["paralyze", "floundering", "blind", "rooted", "burn", "poison"]: goblin.apply_effect(id, {"duration": 4, "damage": 1})
	var listed = Conditions.of_creature(goblin, main)
	check("all six effects are listed with an icon", listed.size() == 6 and listed.all(func(c): return c.name != c.id and Conditions.ICONS.has(c.icon)), str(listed.map(func(c): return c.name)))
	goblin.status_effects = {}
	check("a healthy creature lists nothing", Conditions.of_creature(goblin, main).is_empty())
	var eater = spawn("candle_eater", cell + Vector2i(-1, 0))
	eater.flame_charge = 2
	check("swallowed fire is listed", entry(eater, "flame_charge").get("short", "") == "攻+4")

	# In the panel
	goblin.apply_effect("poison", {"duration": 4, "damage": 1})
	var panel = load("res://ui/entity_list_ui.tscn").instantiate()
	root.add_child(panel)
	panel.main_node = main
	var row = panel._create_entity_entry({"type": "enemy", "entity": goblin, "name": "小鬼"}, cell)
	var chips = row.get_node("Conditions").get_children()
	check("the list shows a chip for the poisoned foe", chips.size() == 1 and chips[0].get_meta("condition") == "poison")
	check("a foe's trouble is coloured as good for you", chips[0].get_child(1).get_theme_color("font_color") == UiPalette.GOOD)
	var ally_row = panel._create_entity_entry({"type": "ally", "entity": goblin, "name": "仲間"}, cell)
	check("an ally's trouble is coloured as bad for you", ally_row.get_node("Conditions").get_child(0).get_child(1).get_theme_color("font_color") == UiPalette.BAD)
	goblin.status_effects = {}
	var calm = panel._create_entity_entry({"type": "enemy", "entity": goblin, "name": "小鬼"}, cell)
	check("no empty row for a healthy foe", not calm.has_node("Conditions"))
	for node in [row, ally_row, calm]: node.free()

	print("ENEMY_CONDITIONS_TEST failures=%d" % failures)
	main.queue_free()
	await process_frame
	quit(1 if failures else 0)
