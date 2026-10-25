extends SceneTree

const Behavior = preload("res://actors/enemy/candle_eater.gd")
var failures := 0

func check(ok: bool, message: String):
	if not ok:
		failures += 1
		push_error(message)

func _initialize(): call_deferred("run_test")

func run_test():
	var main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	for group in ["enemies", "npcs", "allies", "torches"]:
		for actor in get_nodes_in_group(group): actor.queue_free()
	await process_frame
	main._is_on_world_map = false
	main.current_floor = 3
	main._current_branch = 0
	main.player.position = Vector2(30, 30) * 32
	main._burning_grass.clear()
	main._traps.clear()
	for x in range(20, 36):
		for y in range(20, 36): main._map_data[x][y] = main.CellType.FLOOR
	main._setup_pathfinding()
	main._calculate_fov()
	var definition = EnemyDatabase.get_enemy_def("candle_eater")
	check(definition.get("name", "") == "燭台喰い", "Definition missing")
	check(EnemyDatabase.get_enemy_definitions(3, 0).any(func(d): return d.id == "candle_eater"), "Normal spawn pool missing")
	check(not EnemyDatabase.get_enemy_definitions(1, 10).any(func(d): return d.id == "candle_eater"), "Invaded beginner dungeon")
	var enemy = load("res://actors/enemy/enemy.tscn").instantiate()
	enemy.apply_definition(definition)
	enemy.position = Vector2(25, 25) * 32
	enemy.add_to_group("enemies")
	enemy.add_to_group("entities")
	main.add_child(enemy)
	check(enemy.fire_immune and enemy.weaknesses.has("water"), "Counter/resistance missing")
	var torch = load("res://items/torch.tscn").instantiate()
	main._map_data[26][25] = main.CellType.WALL
	main._setup_pathfinding()
	torch.position = Vector2(26, 25) * 32 + Vector2(16, 16)
	torch.add_to_group("torches")
	main.add_child(torch)
	check(await Behavior.act(enemy, main), "Did not consume torch")
	check(enemy.flame_charge == 1 and enemy.attack_power == 7 and not torch.is_in_group("torches"), "Torch charge/attack mismatch")
	check(main._serialize_torch_positions().is_empty(), "Consumed torch remained in save")
	for i in range(2):
		main._burning_grass[Vector2i(25, 26)] = {"turns_remaining": 5, "spread_chance": 0}
		check(await Behavior.act(enemy, main), "Did not eat ground fire")
	check(enemy.flame_charge == 3 and enemy.attack_power == 11, "Charge growth mismatch")
	main._burning_grass[Vector2i(25, 26)] = {"turns_remaining": 5, "spread_chance": 0}
	check(not await Behavior.act(enemy, main) and main._burning_grass.has(Vector2i(25, 26)), "Charge cap consumed more fuel")
	var saved = root.get_node("SaveManager")._serialize_enemy(enemy)
	main._deserialize_enemy(saved)
	var restored = get_nodes_in_group("enemies").back()
	check(restored.flame_charge == 3 and restored.attack_power == 11, "Save restore lost/doubled charge")
	restored.queue_free()
	main._save_current_floor_to_cache_with_key("candle_test")
	check(main._floor_caches["candle_test"].enemies[0].flame_charge == 3, "Floor cache lost charge")
	check(main._floor_caches["candle_test"].torches.is_empty(), "Floor cache resurrected torch")
	main._burning_grass.clear()
	main._map_data[26][25] = main.CellType.WATER
	main._map_data[24][25] = main.CellType.WALL
	Behavior.release_fire(enemy, main)
	check(main._burning_grass.has(Vector2i(25, 27)), "Full charge did not reach radius two")
	check(not main._burning_grass.has(Vector2i(26, 25)), "Death fire ignited water")
	check(not main._burning_grass.has(Vector2i(23, 25)), "Death fire crossed wall")
	main._burning_grass.clear()
	enemy.flame_charge = 0
	Behavior.release_fire(enemy, main)
	check(main._burning_grass.is_empty(), "Uncharged enemy released fire")
	main._map_data[28][28] = main.CellType.ASH
	main._burning_grass[Vector2i(28, 28)] = {"turns_remaining": 1, "spread_chance": 0, "temporary_floor": true}
	main.hazard_manager.process_burning_grass()
	check(main._map_data[28][28] == main.CellType.ASH and main._burning_grass.is_empty(), "Temporary fire changed underlying terrain")
	# An uncharged eater spends a turn approaching fire, not eating at a distance.
	enemy.position = Vector2(22, 28) * 32
	main._map_data[25][28] = main.CellType.WALL
	main._setup_pathfinding()
	var distant_torch = load("res://items/torch.tscn").instantiate()
	distant_torch.position = Vector2(25, 28) * 32 + Vector2(16, 16)
	distant_torch.add_to_group("torches")
	main.add_child(distant_torch)
	check(await Behavior.act(enemy, main), "Did not approach visible wall torch")
	check(enemy.position != Vector2(22, 28) * 32 and enemy.flame_charge == 0 and not distant_torch.is_queued_for_deletion(), "Movement ate distant source or did not advance")
	# Actual death hook executes once; no repeated fire creation on a second call.
	enemy.flame_charge = 1
	enemy.hp = 0
	enemy.last_attacker = enemy # Avoid opening the player's level-up UI in this death-hook test.
	enemy.die()
	check(not main._burning_grass.is_empty(), "Death hook did not release stored fire")
	main._burning_grass.clear()
	enemy.die()
	check(main._burning_grass.is_empty(), "Death hook ran twice")
	check(main._load_floor_from_cache("candle_test", false, true), "Floor cache could not be restored")
	await process_frame
	var cached_enemies = get_nodes_in_group("enemies")
	check(cached_enemies.size() == 1 and cached_enemies[0].flame_charge == 3 and cached_enemies[0].attack_power == 11, "Revisit lost stored charge/attack")
	check(get_nodes_in_group("torches").is_empty(), "Revisit resurrected eaten torch")
	print("CANDLE_EATER_TEST failures=", failures)
	quit(1 if failures else 0)
