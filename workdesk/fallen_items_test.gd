extends SceneTree

# Neither things nor bodies lie on top of a pit: thrown in, dropped over it or
# losing the floor under them, they go down and turn up on the floor below.

const SAVE = "user://fallen_items_test.cfg"
var failures := 0
var main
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

func things() -> Array: return get_nodes_in_group("items").filter(func(i): return is_instance_valid(i) and not i.is_queued_for_deletion())
func lying(item) -> Node:
	for node in things():
		if node.item_data == item: return node
	return null
func over_pits() -> Array: return things().filter(func(i): return FallenItems.is_pit(main, FallenItems.grid_of(i))).map(func(i): return i.item_data.name)
func below() -> Array: return main._fallen_items.get(FallenItems.floor_below(main), [])
func new_item(id: String) -> BaseItem: return ItemDatabase.get_item_by_id(id)

# An empty room with a pit two steps to the right of the player.
func arena():
	for g in ["enemies", "npcs", "items"]:
		for n in get_nodes_in_group(g): n.free()
	main.terrain_features.clear_all()
	main._traps.clear()
	for x in range(8, 42):
		for y in range(8, 42): main._map_data[x][y] = C.WALL if x in [8, 41] or y in [8, 41] else C.FLOOR
	main.player.position = Vector2(at) * 32
	main.player.hp = main.player.max_hp
	main._setup_pathfinding()
	main._map_data[at.x + 2][at.y] = C.PIT
	main._calculate_fov()

func throw(item: BaseItem, target: Vector2i):
	main.player.equipment_component.bag_data.add_item(item)
	main.start_throw_targeting(item)
	await main._execute_throw(Vector2(target) * 32 + Vector2(16, 16))
	await idle()

func bodies() -> Array: return main.corpse_manager.corpses.filter(func(c): return is_instance_valid(c) and not c.is_queued_for_deletion())
func bodies_over_pits() -> Array: return bodies().filter(func(c): return FallenItems.is_pit(main, c.death_grid)).map(func(c): return c.enemy_name)
func bodies_below() -> Array: return main.corpse_manager.fallen.get(FallenItems.floor_below(main), [])

func kill(id: String, cell: Vector2i, as_name := ""):
	var e = load("res://actors/enemy/enemy.tscn").instantiate()
	e.apply_definition(EnemyDatabase.get_enemy_def(id))
	if as_name != "": e.enemy_name = as_name
	e.loot_table = {}
	e.exp_reward = 0
	e.position = Vector2(cell) * 32
	e.add_to_group("enemies"); e.add_to_group("entities")
	main.add_child(e)
	e.take_damage(9999, main.player)

func check_bodies(pit: Vector2i):
	main._change_floor(2, 0, true)
	arena()
	main._floor_caches.erase(main._floor_key(3, 0))
	main._fallen_items.clear()
	main.corpse_manager.fallen.clear()

	kill("goblin", at + Vector2i(0, 2))
	check("on solid ground a body stays", bodies().size() == 1 and bodies()[0].death_grid == at + Vector2i(0, 2) and bodies_below().is_empty())
	kill("bat", pit)
	check("a body over a pit goes down", bodies().size() == 1 and bodies_over_pits().is_empty() and bodies_below().size() == 1 and Vector2i(bodies_below()[0].x, bodies_below()[0].y) == pit, str(bodies_below()))
	check("the log says so", "死体は穴の底へ落ちていった" in logs(4), logs(4))

	# The floor gives way under a body.
	var crack = at + Vector2i(-3, 0)
	main.terrain_features.add(crack, "cracked")
	kill("goblin", crack, "崩れる小鬼")
	main.terrain_features.features[crack].fuse = 1
	main.terrain_features.process_turn()
	check("a body falls with the floor under it", main._map_data[crack.x][crack.y] == C.PIT and bodies().size() == 1 and bodies_below().size() == 2)

	# What was done to a person is not forgotten on the way down.
	var victim = main.corpse_manager.add_corpse("villager", "村人", Vector2(pit) * 32)
	victim.person = true
	victim.murder_turn = 7
	main.corpse_manager.settle(victim)

	# Saved while they are on their way, next to an older hovering body.
	main.corpse_manager.add_corpse("goblin", "古い小鬼", Vector2(pit) * 32)
	root.get_node("SaveManager").save_game(main.player, main, SAVE)
	main.corpse_manager.fallen.clear()
	await main._load_game(SAVE)
	for i in 5: await process_frame
	check("a save remembers bodies on their way down", bodies_below().map(func(b): return b.enemy_name) == ["大コウモリ", "崩れる小鬼", "村人", "古い小鬼"], str(bodies_below().map(func(b): return b.enemy_name)))
	check("no body hovers after loading", bodies_over_pits().is_empty() and bodies().size() == 1, str(bodies_over_pits()))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))

	# Down there, on a new floor, together with a thing.
	var sword = new_item("long_sword")
	main.spawn_world_item(sword, Vector2(pit) * 32 + Vector2(16, 16))
	main._change_floor(3, 0, false, true)
	await idle()
	var spots = {}
	for b in bodies(): spots[b.death_grid] = true
	if lying(sword): spots[FallenItems.grid_of(lying(sword))] = true
	check("all bodies are on the floor below, each on a tile of its own", bodies().size() == 4 and spots.size() == 5, str(spots.keys()))
	check("on ground, never over a pit", bodies().all(func(b): return main._map_data[b.death_grid.x][b.death_grid.y] in FallenItems.GROUND))
	check("the log tells of both", "鋼の長剣と、大コウモリ など4体の死体 が" in logs(14), logs(14))
	check("bodies arrive once", main.corpse_manager.fallen.is_empty())
	var found = bodies().filter(func(b): return b.enemy_name == "村人")
	check("a person is still a person", found.size() == 1 and found[0].person and found[0].murder_turn == 7 and main.corpse_manager.action_name(found[0]) == "埋葬")

	# They can be butchered there like any other.
	var goblin = bodies().filter(func(b): return b.enemy_name == "崩れる小鬼")[0]
	var meat = things().size()
	check("a fallen body can be butchered", main.corpse_manager.finish_butchering(goblin, {"success": 1.0, "special": 0.0}) and things().size() == meat + 1)

	# The pit of a floor already known.
	main._change_floor(2, 0, true)
	arena()
	kill("bat", pit, "二匹目")
	main._change_floor(3, 0)
	check("a known floor gets them too", bodies().map(func(b): return b.enemy_name) == ["二匹目"], str(bodies().map(func(b): return b.enemy_name)))

	# No floor below: it ends up beside the hole.
	main._change_floor(2, 0, true)
	arena()
	main._current_branch = 10
	main.current_floor = 3
	kill("bat", pit)
	check("at the very bottom a body lies beside the pit", bodies().size() == 1 and bodies_over_pits().is_empty() and bodies()[0].death_grid.distance_to(pit) < 1.5 and main.corpse_manager.fallen.is_empty())
	main._current_branch = 0
	main.current_floor = 2

func run_test():
	root.size = Vector2i(1152, 768)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	var pit = at + Vector2i(2, 0)

	# Nothing starts out over a pit, wherever pits are common.
	var floating = []
	var pits = 0
	for level in [2, 4, 5]:
		for branch in [0, 4, 5]:
			main._change_floor(level, branch)
			for x in 50: pits += main._map_data[x].count(C.PIT)
			floating.append_array(over_pits())
	check("new floors have pits but nothing floats over them", pits > 0 and floating.is_empty(), "%d pits %s" % [pits, floating])

	main._change_floor(2, 0)
	main._floor_caches.erase(main._floor_key(3, 0))
	main._fallen_items.clear()
	arena()

	# Thrown in.
	var sword = new_item("long_sword")
	await throw(sword, pit)
	check("a thrown thing goes down the pit", lying(sword) == null and below().size() == 1 and below()[0].item == sword and below()[0].grid == pit, logs(3))
	check("the log says so", "穴の底へ落ちていった" in logs(4))
	check("it left the bag", not main.player.equipment_component.bag_data.items.has(sword))
	var ring = new_item("ring")
	await throw(ring, at + Vector2i(4, 0))
	check("over the pit and beyond is no fall", lying(ring) != null and FallenItems.grid_of(lying(ring)) == at + Vector2i(4, 0) and below().size() == 1)

	# Dropped by something that flew there.
	var potion = new_item("potion")
	main.spawn_world_item(potion, Vector2(pit) * 32 + Vector2(16, 16))
	check("loot over a pit goes down too", lying(potion) == null and below().size() == 2)

	# Making room for a thing never puts it on a pit.
	main._map_data[30][30] = C.WALL
	for d in [Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, -1), Vector2i(1, 1)]: main._map_data[30 + d.x][30 + d.y] = C.PIT
	for i in 3: main.spawn_world_item(new_item("berry"), Vector2(30, 30) * 32)
	check("the nearest free tile is never a pit", over_pits().is_empty() and things().size() == 4, str(over_pits()))

	# The floor gives way under things; the row below keeps what it has.
	var crack = Vector2i(14, 30)
	main.terrain_features.add(crack, "cracked")
	var gummy = new_item("gummy")
	var ether = new_item("ether")
	main.spawn_world_item(gummy, Vector2(crack) * 32)
	main.spawn_world_item(ether, Vector2(crack + Vector2i.DOWN) * 32)
	main.terrain_features.features[crack].fuse = 1
	main.terrain_features.process_turn()
	check("a thing falls with the floor under it", main._map_data[crack.x][crack.y] == C.PIT and lying(gummy) == null and below().any(func(e): return e.item == gummy))
	check("its neighbour stays", lying(ether) != null and FallenItems.grid_of(lying(ether)) == crack + Vector2i.DOWN)

	# Going down, by a floor nobody has seen yet.
	var expected = below().map(func(e): return e.item)
	main._change_floor(3, 0, false, true)
	await idle()
	var found = expected.filter(func(i): return lying(i) != null)
	check("everything is on the floor below", expected.size() == 3 and found.size() == 3, "%d of %d" % [found.size(), expected.size()])
	var spots = {}
	var ground = FallenItems._reachable_ground(main)
	var fair = true
	for item in expected:
		var cell = FallenItems.grid_of(lying(item))
		spots[cell] = true
		lying(item).free()
		if not FallenItems._reachable_ground(main).has(cell): fair = false
	check("each on its own safe tile within reach", spots.size() == 3 and fair, str(spots.keys()))
	check("the log says to look around", "この階のどこかにある" in logs(12))
	check("they arrive once", main._fallen_items.is_empty())

	# Down again into a floor already known.
	main._change_floor(2, 0, true)
	arena()
	var shield = new_item("round_shield")
	await throw(shield, pit)
	main._change_floor(3, 4)
	check("another dungeon's floor does not get it", lying(shield) == null and main._fallen_items.size() == 1)
	main._change_floor(2, 0, true)
	main._change_floor(3, 0, false, true)
	check("a known floor gets it", lying(shield) != null and main._fallen_items.is_empty())
	var where = FallenItems.grid_of(lying(shield))
	main._change_floor(2, 0, true)
	main._change_floor(3, 0)
	check("and keeps it", lying(shield) != null and FallenItems.grid_of(lying(shield)) == where)

	# Someone shoved in takes what they carry along.
	main._change_floor(2, 0, true)
	arena()
	var pedlar = load("res://actors/enemy/enemy.tscn").instantiate()
	pedlar.apply_definition(EnemyDatabase.get_enemy_def("goblin"))
	pedlar.position = Vector2(pit) * 32
	main.add_child(pedlar)
	var ware = new_item("leather_armor")
	pedlar.add_inventory_item(ware)
	check("shoved in", main._resolve_forced_landing(pedlar, pit))
	main._change_floor(3, 0)
	check("what a fallen one carried is below", lying(ware) != null)

	# No floor below: the thing stays up here, beside the pit.
	main._change_floor(2, 0, true)
	arena()
	main._current_branch = 10
	main.current_floor = 3
	var helmet = new_item("plate_armor")
	await throw(helmet, pit)
	check("at the very bottom it lands beside the pit", lying(helmet) != null and over_pits().is_empty() and main._fallen_items.is_empty())
	main._current_branch = 0
	main.current_floor = 2

	# Saved before going down; an old save with a thing hovering over a pit.
	arena()
	var blade = new_item("fire_sword")
	await throw(blade, pit)
	var old = main.WorldItemScene.instantiate()
	old.position = Vector2(pit) * 32 - Vector2(0, 4)
	old.set_item(new_item("life_ring"))
	old.add_to_group("items")
	main.add_child(old)
	root.get_node("SaveManager").save_game(main.player, main, SAVE)
	main._fallen_items.clear()
	await main._load_game(SAVE)
	for i in 5: await process_frame
	check("a save remembers what is on its way down", below().map(func(e): return e.item.id) == ["fire_sword", "life_ring"], str(below().map(func(e): return e.item.id)))
	check("and nothing hovers after loading", over_pits().is_empty())
	main._change_floor(3, 0, false, true)
	check("both are found below after loading", things().any(func(i): return i.item_data.id == "fire_sword") and things().any(func(i): return i.item_data.id == "life_ring"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))

	await check_bodies(pit)

	print("FALLEN_ITEMS_TEST failures=", failures)
	main.queue_free()
	await process_frame
	quit(1 if failures else 0)
