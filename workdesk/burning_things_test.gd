extends "res://workdesk/delayed_arts_test.gd"

# Trees, flowers, stumps and whatever else grows or is made of wood burn, by
# anybody's flames and by the furnace's.

const Defs = preload("res://world/world_object_defs.gd")
const Scoop = preload("res://world/terrain_scoop.gd")
const CandleEater = preload("res://actors/enemy/candle_eater.gd")
const THERE = HERE + Vector2i(4, 0)
const LASTING = ["star_gate", "pebbles", "cactus", "snow_mound", "crystal_shard", "chest", "bones", "campfire", "shrine", "stele", "well", "ore", "frozen_traveler", "wisp",
	"hearth", "lamp", "jar", "anvil", "forge", "cauldron", "globe"]

func stage():
	for friend in get_nodes_in_group("allies"): friend.free()
	hall()
	main.world_objects.clear_all()
	main.terrain_features.clear_all()
	main._poison_gas_tiles.clear(); main._steam_tiles.clear(); main._hazards.clear()
	main._current_branch = 1
	player.scooped = {}
	player.hp = player.max_hp

func ground(cell: Vector2i, kind: int):
	main._map_data[cell.x][cell.y] = kind
	main._update_astar_tile(cell, false)

func put(kind: String, cell: Vector2i):
	main.world_objects._spawn({"kind": kind, "x": cell.x, "y": cell.y, "variant": 0, "discovered": true})
	return main.world_objects.object_at(cell)

func there(cell: Vector2i): return main.world_objects.object_at(cell)
func burns(cell: Vector2i) -> bool: return main._burning_grass.has(cell)
func turn(): main.hazard_manager.process_burning_grass()

# Turns until the fire on that tile is out, others put out meanwhile.
func burn_out(cell: Vector2i) -> int:
	for i in 20:
		if not burns(cell): return i
		turn()
		for other in main._burning_grass.keys(): if other != cell: main._burning_grass.erase(other)
	return 20

func run():
	seed(11)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 10: await process_frame
	main.set_process(false)
	campaign = main.campaign
	arts = campaign.arts
	player = main.player
	player.exp_to_next_level = 1 << 40
	player.max_hp = 900; player.max_mp = 100
	things()
	trees()
	spreading()
	await flames()
	await furnace()
	hands()
	await keeping()
	await wilds()
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)

# --- what stands on the ground
func things():
	check("the table names real things only", Defs.BURNS.keys().all(func(kind): return Defs.DEFS.has(kind)))
	check("everything has been thought of", Defs.DEFS.keys().all(func(kind): return Defs.BURNS.has(kind) != LASTING.has(kind)), str(Defs.DEFS.keys().filter(func(kind): return Defs.BURNS.has(kind) == LASTING.has(kind))))
	for kind in Defs.BURNS:
		stage()
		put(kind, THERE)
		check("%s says that it burns" % kind, "炎で燃える" in main.world_objects.describe(there(THERE)))
		main.hazard_manager.land_fire(THERE)
		var caught = burns(THERE)
		check("%s says that it is burning" % kind, "燃えている" in main.world_objects.describe(there(THERE)))
		var turns = burn_out(THERE)
		check("%s burns away and leaves the floor" % kind, caught and there(THERE) == null and main._map_data[THERE.x][THERE.y] == C.FLOOR and turns == Defs.BURNS[kind].turns + 1, "%s %d" % [caught, turns])
	for kind in LASTING:
		stage()
		put(kind, THERE)
		main.hazard_manager.land_fire(THERE)
		var caught = burns(THERE)
		ground(THERE, C.GRASS)
		main.hazard_manager.ignite_grass(THERE)
		var in_grass = burns(THERE)
		burn_out(THERE)
		check("%s does not burn, not even in burning grass" % kind, not caught and in_grass and there(THERE) != null and not "燃え" in main.world_objects.describe(there(THERE)).replace("まだ燃えている焚き火", ""), "%s %s" % [caught, in_grass])
	# On grass both go, and it takes as long as the slower of the two.
	stage()
	ground(THERE, C.GRASS)
	put("stump", THERE)
	main.hazard_manager.ignite_grass(THERE)
	check("a stump in the grass", burn_out(THERE) == 8 and there(THERE) == null and main._map_data[THERE.x][THERE.y] == C.FLOOR)
	stage()
	ground(THERE, C.ASH)
	put("signpost", THERE)
	main.hazard_manager.ignite_grass(THERE)
	burn_out(THERE)
	check("a road is still a road", there(THERE) == null and main._map_data[THERE.x][THERE.y] == C.ASH)
	stage()
	put("reeds", THERE)
	main.terrain_features.add(THERE, "shallow")
	main.hazard_manager.ignite_grass(THERE)
	check("nothing burns that stands in water", not burns(THERE) and not main._is_flammable_tile(THERE))

func trees():
	for kind in [C.TREE, C.TREE_FRUIT]:
		stage()
		ground(THERE, kind)
		main._update_shadow_cell(THERE)
		check("a tree says that it burns", "燃え" in main._get_terrain_tooltip(kind))
		main.hazard_manager.land_fire(THERE)
		turn()
		var stands = burns(THERE) and main._astar_grid.is_point_solid(THERE) and not main.map_controller.is_walkable(THERE)
		var turns = burn_out(THERE) + 1
		check("a tree burns down and opens the way", stands and turns == 9 and main._map_data[THERE.x][THERE.y] == C.FLOOR and main.map_controller.is_walkable(THERE) and not main._astar_grid.is_point_solid(THERE), "%s %d" % [stands, turns])
		check("and throws no shadow any more", not main.shadow_manager._occluders.has(THERE))

func spreading():
	var reached = {}
	for i in 60:
		stage()
		ground(THERE, C.TREE)
		put("fallen_log", THERE + Vector2i(1, 0)); put("flowers", THERE + Vector2i(0, 1)); put("chest", THERE + Vector2i(-1, 0))
		ground(THERE + Vector2i(0, -1), C.TREE)
		put("stump", THERE + Vector2i(1, 1)) # touches the log and the flowers only
		main.hazard_manager.land_fire(THERE)
		for t in 40: turn()
		for step in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 1)]:
			if there(THERE + step) == null: reached[step] = reached.get(step, 0) + 1
		if main._map_data[THERE.x][THERE.y - 1] == C.FLOOR: reached["tree"] = reached.get("tree", 0) + 1
		if not main._burning_grass.is_empty(): reached["forever"] = true
	check("fire goes from tree to tree, log and flowers, and on from there", reached.get("tree", 0) > 45 and reached.get(Vector2i(1, 0), 0) > 45 and reached.get(Vector2i(0, 1), 0) > 45 and reached.get(Vector2i(1, 1), 0) > 40, str(reached))
	check("not to a chest, and not for ever", not reached.has(Vector2i(-1, 0)) and not reached.has("forever"))
	# One line for a whole stand of trees.
	stage()
	for x in range(23, 27): for y in range(17, 23): ground(Vector2i(x, y), C.TREE)
	main._calculate_fov()
	main._turn_count = 7
	var log_ui = root.get_node("LogUI")
	var said = {"n": 0}
	var count = func(): return log_ui.log_history.filter(func(line): return "木が燃え始めた" in str(line)).size()
	var before = count.call()
	for x in range(23, 27): for y in range(17, 23): main._ignite_grass(Vector2i(x, y))
	said.n = count.call() - before
	check("many trees at once are one line in the log", main._burning_grass.size() == 24 and said.n == 1, str(said))

# --- whose flames
func flames():
	for id in ["fireball", "explosion", "meteor"]:
		for what in ["tree", "flowers"]:
			stage()
			if what == "tree": ground(THERE, C.TREE)
			else: put(what, THERE)
			player.mp = 100
			var skill = SkillDatabase.get_skill_by_id(id)
			if skill.type == SkillDatabase.SKILL_TYPE_DIRECTION: await main._execute_directional_skill(Vector2(THERE) * 32 + Vector2(16, 16), skill)
			else: main._burst_at(THERE, int(skill.radius), 5, skill, false)
			check("%s sets %s on fire" % [id, what], burns(THERE))
	for id in ["iceball", "lightning", "water_gun"]:
		stage()
		ground(THERE, C.TREE)
		player.is_on_water = id == "water_gun"
		await main._execute_directional_skill(Vector2(THERE) * 32 + Vector2(16, 16), SkillDatabase.get_skill_by_id(id))
		player.is_on_water = false
		check("%s does not" % id, not burns(THERE))
	stage()
	put("flowers", HERE)
	var enemy = foe(THERE)
	await main._handle_ranged_attack(enemy, HERE, 3, "fire")
	check("a foe's fireball does", burns(HERE))
	stage()
	put("fallen_log", THERE + Vector2i(1, 0)); ground(THERE + Vector2i(0, 2), C.TREE)
	enemy = foe(THERE)
	check("the fire scatterer sees its chance", main.hazard_manager.flame_scatter_has_grass(enemy))
	main.hazard_manager.execute_flame_scatter(enemy)
	check("and takes it", burns(THERE + Vector2i(1, 0)) and burns(THERE + Vector2i(0, 2)))
	stage()
	put("dead_bush", THERE + Vector2i(1, 0)); ground(THERE + Vector2i(0, 1), C.TREE)
	enemy = foe(THERE)
	enemy.flame_charge = 1
	CandleEater.release_fire(enemy, main)
	burn_out(THERE + Vector2i(1, 0))
	check("so does what a candle eater leaves", there(THERE + Vector2i(1, 0)) == null)
	stage()
	ground(THERE, C.TREE)
	arts._blow_up({"id": arts.BLAST, "cell": THERE, "damage": 3})
	check("so does the blast of a corpse", burns(THERE))
	stage()
	ground(THERE + Vector2i(1, 1), C.TREE); ground(THERE + Vector2i(1, 0), C.WOOD_WALL); put("reeds", THERE + Vector2i(0, 1)); put("reeds", THERE + Vector2i(0, 2))
	arts._blow_up({"id": arts.BLAST, "cell": THERE, "damage": 3})
	check("all around it, but no further", burns(THERE + Vector2i(1, 1)) and burns(THERE + Vector2i(1, 0)) and burns(THERE + Vector2i(0, 1)) and not burns(THERE + Vector2i(0, 2)))
	stage()
	ground(THERE, C.TREE)
	player.position = Vector2(THERE + Vector2i(-1, 0)) * 32
	var worn = player.equipment_component.equipment_data.items
	var had = worn.duplicate()
	worn.clear()
	await main._execute_directional_attack(Vector2.RIGHT)
	check("an empty swing with a cold weapon does not", not burns(THERE))
	var brand = ItemDatabase.get_item_by_id("rusty_sword").duplicate(true)
	brand.effects = {"burn": {"chance": 1.0}}
	worn.append(brand)
	await main._execute_directional_attack(Vector2.RIGHT)
	check("one with a burning weapon does", burns(THERE))
	worn.clear()
	worn.append_array(had)

func furnace():
	stage()
	put("stump", HERE); put("flowers", HERE + Vector2i(1, 0)); put("chest", HERE + Vector2i(-1, 0)); ground(HERE + Vector2i(2, 0), C.GRASS)
	main.terrain_features.add(HERE + Vector2i(-2, 0), "oil")
	campaign.warning_cells.assign([HERE, HERE + Vector2i(1, 0), HERE + Vector2i(2, 0), HERE + Vector2i(-1, 0), HERE + Vector2i(-2, 0)])
	campaign.heat.burn()
	check("the furnace's wave sets on fire what will burn", burns(HERE) and burns(HERE + Vector2i(1, 0)) and burns(HERE + Vector2i(2, 0)) and burns(HERE + Vector2i(-2, 0)) and not burns(HERE + Vector2i(-1, 0)))
	var hp = player.hp
	turn()
	check("there is a turn to get out of the fire", player.hp == hp)
	turn()
	check("and then it hurts", player.hp < hp)
	check("and is seen", get_nodes_in_group("fire_overlays").any(func(node): return not node.is_queued_for_deletion() and node.position == Vector2(HERE + Vector2i(1, 0)) * 32))
	stage()
	ground(HERE + Vector2i(2, 0), C.TREE); put("fallen_log", HERE + Vector2i(3, 0))
	var guardian = foe(THERE)
	campaign.guardian._burn(guardian, [HERE + Vector2i(2, 0), HERE + Vector2i(3, 0), Vector2i(-3, 90)], 5, "fire")
	check("so do the guardian's flames", burns(HERE + Vector2i(2, 0)) and burns(HERE + Vector2i(3, 0)))
	stage()
	put("flowers", HERE)
	guardian = foe(THERE)
	campaign.guardian._throw_ember(guardian)
	check("and the embers it throws", burns(HERE))
	stage()
	put("flowers", HERE + Vector2i(1, 0))
	var keeper = foe(THERE)
	keeper.warden = {"aim": [HERE + Vector2i(1, 0)], "way": Vector2i.LEFT, "wait": 0}
	await campaign.wardens._strike(keeper, keeper.warden, 4)
	check("and the volcano keeper's", burns(HERE + Vector2i(1, 0)))
	for branch in [0, 2, 5]:
		stage()
		put("flowers", HERE + Vector2i(1, 0))
		keeper = foe(THERE)
		keeper.warden = {"aim": [HERE + Vector2i(1, 0)], "way": Vector2i.LEFT, "wait": 0}
		await campaign.wardens._strike(keeper, keeper.warden, branch)
		check("the other keepers' blows do not (%d)" % branch, not burns(HERE + Vector2i(1, 0)))

# --- the player's hands
func hands():
	stage()
	var herb = put("herb", HERE + Vector2i(1, 0))
	main.hazard_manager.ignite_grass(HERE + Vector2i(1, 0))
	player.hp = 100
	var turn_was = main._turn_count
	main.world_objects.interact(herb)
	check("nobody picks a burning herb", player.hp == 100 and main._turn_count == turn_was and not main.world_objects.is_spent(herb))
	stage()
	ground(HERE + Vector2i(1, 0), C.TREE_FRUIT)
	main._ignite_grass(HERE + Vector2i(1, 0))
	main._try_move_character(player, Vector2.RIGHT)
	check("nor the fruit of a burning tree", main._map_data[21][20] == C.TREE_FRUIT)
	stage()
	put("fallen_log", HERE + Vector2i(1, 0))
	main._ignite_grass(HERE + Vector2i(1, 0))
	var listed = Scoop.things_at(main, HERE + Vector2i(1, 0)).filter(func(thing): return thing.kind == Scoop.OBJECT)
	Scoop._take(main, HERE + Vector2i(1, 0), listed[0])
	check("a burning log taken up leaves no fire behind", there(HERE + Vector2i(1, 0)) == null and not burns(HERE + Vector2i(1, 0)))
	for kind in [Scoop.FIRE, Scoop.TORCH]:
		stage()
		put("berry_bush", THERE)
		check("%s may be thrown at a bush" % kind, Scoop._takes(main, {"kind": kind}, THERE))
		player.scooped = {"kind": kind}
		Scoop._throw(main, Scoop.stage(player, SkillDatabase.get_skill_by_id("terrain_scoop")), THERE)
	# What dies in a fire the player lit dies by the player.
	stage()
	put("fallen_log", THERE)
	var victim = foe(THERE)
	main._ignite_grass(THERE)
	victim.hp = 1
	victim.exp_reward = 7
	var before = player.exp
	turn()
	check("whoever dies in it counts for the player who lit it", player.exp == before + 7, str(player.exp - before))

# --- put away and taken out again half burnt
func keeping():
	stage()
	put("stump", THERE)
	ground(THERE + Vector2i(0, 2), C.TREE)
	main._ignite_grass(THERE); main._ignite_grass(THERE + Vector2i(0, 2))
	turn(); turn()
	for other in main._burning_grass.keys(): if other not in [THERE, THERE + Vector2i(0, 2)]: main._burning_grass.erase(other)
	var fires = main._burning_grass.duplicate(true)
	main.current_floor = 1
	main._floor_caches.clear()
	main._change_floor(2, 1)
	for i in 3: await process_frame
	main._change_floor(1, 1)
	for i in 3: await process_frame
	check("a floor left while it burns is found so", main._burning_grass.has(THERE) and main._burning_grass[THERE].turns_remaining == fires[THERE].turns_remaining and there(THERE) != null, str(main._burning_grass.get(THERE)))
	burn_out(THERE)
	check("and burns on as it should", there(THERE) == null and main._map_data[THERE.x][THERE.y] == C.FLOOR)

# --- real land, set on fire
func wilds():
	var tally = {"areas": 0, "trees": 0, "left": 0, "things": 0, "things_left": 0, "turns": 0, "worst": 0, "most": 0, "changed": 0, "forever": 0}
	var began = Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < 14000:
		var area = Vector2i(randi_range(4, 45), randi_range(4, 45))
		if not main.countryside().is_passable(area) or main._world_map_data[area.x][area.y] == MapDefinitions.WorldCell.VILLAGE: continue
		main._current_branch = 0
		main._change_floor(0, 0, false, false, area)
		for i in 2: await process_frame
		for enemy in get_nodes_in_group("enemies"): enemy.free()
		var before = main._map_data.duplicate(true)
		var fuel = {}
		for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT: if main._is_flammable_tile(Vector2i(x, y)): fuel[Vector2i(x, y)] = true
		if fuel.size() < 300: continue
		tally.areas += 1
		player.hp = player.max_hp
		main._ignite_grass(fuel.keys()[randi() % fuel.size()])
		var turns = 0
		while not main._burning_grass.is_empty() and turns < 200:
			var start = Time.get_ticks_msec()
			turn()
			tally.worst = maxi(tally.worst, Time.get_ticks_msec() - start)
			tally.most = maxi(tally.most, main._burning_grass.size())
			turns += 1
			player.hp = player.max_hp
			if turns % 10 == 0: await process_frame
		if turns >= 200: tally.forever += 1
		tally.turns += turns
		for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT:
			var kind = main._map_data[x][y]
			if kind != before[x][y] and not (kind == C.FLOOR and fuel.has(Vector2i(x, y))): tally.changed += 1
			if before[x][y] in [C.TREE, C.TREE_FRUIT]:
				tally.trees += 1
				if kind == before[x][y]: tally.left += 1
	print("wilds ", tally)
	check("there was enough land", tally.areas >= 3, str(tally))
	check("every fire goes out in the end", tally.forever == 0)
	check("only what burns is changed", tally.changed == 0, str(tally))
	check("a turn of the greatest fire is quick", tally.worst < 400, str(tally.worst))
