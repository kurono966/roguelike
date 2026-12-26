extends SceneTree

# 怪力の薬: twenty turns of might instead of a lasting point of strength.

const SAVE = "user://might_test.cfg"
const R = Vector2i.RIGHT
var failures := 0
var main
var player
var C = MapDefinitions.CellType
var at := Vector2i(20, 20)

func _initialize(): call_deferred("run_test")

func check(label: String, ok: bool, detail := ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func idle():
	for i in 200:
		await process_frame
		if main._current_game_state == main.TurnPhase.PLAYER_TURN and not main._is_processing_action: return

func logs(n := 8) -> String:
	var h = root.get_node("LogUI").log_history
	return " | ".join(h.slice(-n).map(func(e): return str(e.get("text", e)) if e is Dictionary else str(e)))

func arena():
	for g in ["enemies", "npcs", "items"]:
		for n in get_nodes_in_group(g): n.free()
	main.terrain_features.clear_all()
	main._traps.clear()
	for x in range(8, 42):
		for y in range(8, 42): main._map_data[x][y] = C.WALL if x in [8, 41] or y in [8, 41] else C.FLOOR
	player.position = Vector2(at) * 32
	player.hp = player.max_hp
	main._setup_pathfinding()
	main._calculate_fov()

func spawn(id: String, cell: Vector2i):
	var e = load("res://actors/enemy/enemy.tscn").instantiate()
	e.apply_definition(EnemyDatabase.get_enemy_def(id))
	e.loot_table = {}
	e.position = Vector2(cell) * 32
	e.add_to_group("enemies"); e.add_to_group("entities")
	main.add_child(e)
	return e

func grid_of(node) -> Vector2i: return main.tile_map.local_to_map(node.position)
func gone(node) -> bool: return not is_instance_valid(node) or node.is_queued_for_deletion()
func potion() -> BaseItem: return ItemDatabase.get_item_by_id("potion_str")

func drink():
	var item = potion()
	player.equipment_component.bag_data.add_item(item)
	player.use_item(item)
	await idle()

func shown() -> Dictionary:
	for c in Conditions.list(player, main):
		if c.id == Might.ID: return c
	return {}

func run_test():
	root.size = Vector2i(1152, 768)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	player = main.player
	player.exp_to_next_level = 1000000
	main._change_floor(2, 0)
	arena()
	await idle()

	# --- drinking
	player.strength = 8
	player.level = 3
	player.connector_affinity["red"] = 1
	player._refresh_growth_stats()
	var before = {"str": player.get_total_strength(), "atk": player.attack_power, "hp": player.max_hp, "shove": TerrainTactics.shove_limit(main)}
	await drink()
	check("strength itself does not grow", player.strength == 8)
	check("but counts five higher", player.get_total_strength() == before.str + 5 and player.attack_power == before.atk + 10, "%d %d" % [player.get_total_strength(), player.attack_power])
	player._refresh_growth_stats()
	check("max HP stays", player.max_hp == before.hp)
	player._check_skill_learning(false)
	check("no skill is learned on borrowed strength", not player.base_known_skills.has("helm_splitter"))
	check("twenty turns are left after drinking", shown().get("turns", 0) == 20 and shown().kind == "good" and shown().short == "力+5", str(shown()))
	check("the log says what it does", "20ターンの間、力が5上がる" in logs(12), logs(12))
	check("the text in the bag matches", "20ターン" in potion().description and not "永続" in potion().description)

	# --- running out
	var turns = 0
	while player.status_effects.has(Might.ID) and turns < 40:
		player.on_turn_end()
		turns += 1
	check("it lasts twenty turns", turns == 20, str(turns))
	check("then everything is as before", player.get_total_strength() == before.str and player.attack_power == before.atk and TerrainTactics.shove_limit(main) == before.shove)
	check("the log tells", "怪力が切れ" in logs(4) and not "might" in logs(4), logs(4))
	await drink()
	for i in 7: player.on_turn_end()
	await drink()
	check("a second dose starts again, it does not add up", shown().turns == 20 and player.get_total_strength() == before.str + 5, str(shown()))
	player.remove_effect(Might.ID)

	# --- shoving
	arena()
	player.strength = 6
	var bull = spawn("minotaur", at + R)
	check("a minotaur is too heavy at strength 6", not await TerrainTactics.shove(main, R) and grid_of(bull) == at + R and "重すぎて" in logs(2))
	Might.give(player)
	var hp = bull.hp
	check("with might it flies three tiles", await TerrainTactics.shove(main, R) and grid_of(bull) == at + R * 4 and bull.hp == hp, str(grid_of(bull)))
	check("and the log says so", "突き飛ばした" in logs(4))
	bull.free()
	var ogre = spawn("red_orc", at + R)
	main._map_data[at.x + 3][at.y] = C.PIT
	await TerrainTactics.shove(main, R)
	await process_frame
	check("a red ogre goes into a pit on the way", gone(ogre))
	main._map_data[at.x + 3][at.y] = C.WALL
	var goblin = spawn("goblin", at + R)
	hp = goblin.hp
	await TerrainTactics.shove(main, R)
	check("a wall on the way still stops and hurts", grid_of(goblin) == at + R * 2 and goblin.hp < hp)
	goblin.free()
	var warden = spawn("seal_warden_0", at + R)
	check("a seal warden does not budge", not await TerrainTactics.shove(main, R) and grid_of(warden) == at + R)
	warden.free()
	player.remove_effect(Might.ID)
	arena()
	goblin = spawn("goblin", at + R)
	await TerrainTactics.shove(main, R)
	check("without it a shove is one tile as ever", grid_of(goblin) == at + R * 2)
	goblin.free()

	# --- thrown at a companion
	arena()
	var ally = spawn("goblin", at + R * 2)
	ally.set_ally(player)
	var hp_ally = ally.hp
	var item = potion()
	player.equipment_component.bag_data.add_item(item)
	main.start_throw_targeting(item)
	await main._execute_throw(Vector2(at + R * 2) * 32 + Vector2(16, 16))
	await idle()
	check("a companion hit by one is not hurt but mighty", ally.hp == hp_ally and Might.attack_of(ally) == 10 and "怪力になった" in logs(8), logs(8))
	check("the potion is used up", not player.equipment_component.bag_data.items.has(item))
	check("its state is listed", Conditions.of_creature(ally, main).any(func(c): return c.id == Might.ID and c.short == "攻+10" and c.icon == "might"), str(Conditions.of_creature(ally, main)))
	var foe = spawn("slime_giant", at + R * 3)
	foe.defense = 0
	foe.max_hp = 500; foe.hp = 500
	ally.hit_rate = 5.0
	ally.attack_power = 4
	Might.give(ally)
	await main.combat_manager.handle_attack(ally, foe)
	check("its blow is ten stronger", foe.hp == 486, str(foe.hp))
	turns = 0
	while ally.status_effects.has(Might.ID) and turns < 40:
		ally.process_turn_effects()
		turns += 1
	check("for twenty of its turns", turns == 21, str(turns)) # ticks before it acts
	foe.hp = 500
	await main.combat_manager.handle_attack(ally, foe)
	check("then it is its old self", foe.hp == 496, str(foe.hp))
	foe.free()

	# --- a passing state, kept in a save; old bottles get the new text
	player.strength = 6
	Might.give(player)
	for i in 5: player.on_turn_end()
	var old = potion()
	old.description = "飲むと筋肉が隆起する薬。\n力が永続的に上昇する。"
	player.equipment_component.bag_data.add_item(old)
	root.get_node("SaveManager").save_game(player, main, SAVE)
	player.remove_effect(Might.ID)
	await main._load_game(SAVE)
	for i in 5: await process_frame
	player = main.player
	check("a save keeps the turns left", shown().get("turns", 0) == 16 and player.strength == 6, str(shown()))
	var bottles = player.equipment_component.bag_data.items.filter(func(i): return i.id == "potion_str")
	check("an old bottle tells what it does now", bottles.size() == 1 and bottles[0].description == potion().description)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))

	# --- price and rewards
	check("it costs what a strong potion costs", VillageTrade.PRICES.potion_str == 50)

	print("MIGHT_TEST failures=", failures)
	main.queue_free()
	await process_frame
	quit(1 if failures else 0)
