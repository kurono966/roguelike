extends SceneTree

# What the cursor says about reach is what happens: every aimed skill, the bow
# and a thrown thing, at the last tile within the range and the first beyond it,
# straight, slanting and in between.

const C = MapDefinitions.CellType
const HERE = Vector2i(20, 20)

var fails := 0
var main
var player
var tm

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func log_has(text: String) -> bool: return text in str(root.get_node("LogUI").log_history.slice(-4))

func arena():
	for group in ["enemies", "npcs", "items"]:
		for one in get_nodes_in_group(group): one.free()
	for x in range(8, 42): for y in range(8, 42): main._map_data[x][y] = C.FLOOR
	for x in range(8, 42): for y in range(8, 42): main._height_data[x][y] = 1
	for tiles in [main._frozen_tiles, main._burning_grass, main._steam_tiles, main._poison_gas_tiles, main._hazards, main._traps]: tiles.clear()
	main.terrain_features.clear_all()
	main.world_objects.clear_all()
	main.campaign.arts.clear()
	main._turn_count = 1
	player.position = Vector2(HERE) * 32
	player.status_effects.clear()
	player.hp = player.max_hp
	player.mp = player.max_mp
	player.hunger = 100
	main._current_game_state = 0
	main._is_processing_action = false
	main._setup_pathfinding()
	main._calculate_fov()

# One that stays where it is, and takes note of whatever comes.
func dummy(at: Vector2i):
	var foe = main.campaign._spawn("goblin", at)
	foe.max_hp = 1000000
	foe.hp = 1000000
	foe.attack_power = 0
	foe.ai_type = TerrainTactics.IMMOBILE_AI
	foe.visible = true
	return foe

func offsets(reach: int) -> Array:
	var near = [Vector2i(reach, 0), Vector2i(reach, reach), Vector2i(-reach, 1), Vector2i(1, -reach)]
	var far = [Vector2i(reach + 1, 0), Vector2i(reach + 1, reach + 1), Vector2i(-reach - 1, 1), Vector2i(1, -reach - 1)]
	if reach > 2: near.append(Vector2i(reach, reach - 1)); far.append(Vector2i(reach, reach + 1))
	return [near, far]

# Aims, reads the label, lets go; whether anything came to the tile.
func reaches(aim: Callable, fire: Callable, at: Vector2i) -> Dictionary:
	arena()
	var foe = dummy(at)
	aim.call()
	tm.point_at(at)
	var told = not tm.is_target_out_of_range()
	var label: String = tm.range_label.text.get_slice("\n", 0)
	var before = [foe.hp, main._map_data[at.x][at.y], main._frozen_tiles.has(at)]
	await fire.call(Vector2(at) * 32 + Vector2(16, 16))
	for i in 200:
		if not main._is_processing_action and main._current_game_state != 1: break
		await process_frame
	await process_frame
	var pending = main.campaign.arts.pending.any(func(art): return art.cell == at)
	var came = pending or not is_instance_valid(foe) or before != [foe.hp, main._map_data[at.x][at.y], main._frozen_tiles.has(at)]
	if tm.is_active(): tm.cancel_targeting()
	return {"told": told, "came": came, "label": label}

func truth(what: String, reach: int, aim: Callable, fire: Callable):
	var wrong = []
	var kinds = offsets(reach)
	for within in [true, false]:
		for offset in kinds[0 if within else 1]:
			var seen = await reaches(aim, fire, HERE + offset)
			if seen.told != within or seen.came != within: wrong.append([offset, seen])
	check("%s (%d)" % [what, reach], wrong.is_empty(), str(wrong))

func run():
	Engine.time_scale = 12.0
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 8: await process_frame
	main._change_floor(1, 0)
	for i in 6: await process_frame
	player = main.player
	tm = main.target_manager
	player.exp_to_next_level = 1 << 40
	player.max_hp = 5000
	player.max_mp = 5000
	player.dexterity = 60

	check("a slanting step counts as one", MapDefinitions.steps(HERE, HERE + Vector2i(5, -5)) == 5 and MapDefinitions.steps(HERE, HERE + Vector2i(-2, 3)) == 3 and MapDefinitions.steps(HERE, HERE) == 0)

	for skill in SkillDatabase.get_all_skills():
		if int(skill.get("range", 0)) <= 0 or not skill.get("type", "") in ["point", "direction", "target_enemy"]: continue
		var aim = func():
			if skill.get("requires_water", false): player.is_on_water = true
			tm.start_targeting(player.position, skill.range, null, skill, false, skill.get("radius", 0) if skill.id != "explosion" else 0, skill.type != "point")
		var arts = main.place_art(skill)
		if arts != null or skill.has("delay"): # what they do depends on what lies there: ask them
			var wrong = []
			var kinds = offsets(skill.range)
			for within in [true, false]:
				for offset in kinds[0 if within else 1]:
					arena()
					aim.call()
					tm.point_at(HERE + offset)
					var why = arts.refusal(main, skill, HERE + offset) if arts != null else main.campaign.arts.refusal(skill, HERE + offset)
					if within and why != "" and not why in tm.range_label.text: wrong.append([offset, "not told", why])
					if tm.is_target_out_of_range() == within or ("射程" in why or "隣か足元" in why) == within: wrong.append([offset, why])
					tm.cancel_targeting()
			check("%s (%d)" % [skill.name, skill.range], wrong.is_empty(), str(wrong))
			continue
		await truth(skill.name, skill.range, aim, func(at): await main._execute_skill(at))

	for id in ["wooden_bow", "magnum"]:
		var weapon = ItemDatabase.get_item_by_id(id)
		await truth(weapon.name, weapon.effects.range, func(): main.start_ranged_attack(weapon), func(at):
			player.ranged_weapon_shots_fired = 0
			player.crit_rate = 0.0
			await main._execute_ranged_attack(at))

	# A thing thrown too far comes down where its range ends.
	arena()
	var potion = ItemDatabase.get_item_by_id("potion")
	player.equipment_component.bag_data.add_item(potion) if player.equipment_component.bag_data.has_method("add_item") else null
	main.start_throw_targeting(potion)
	tm.point_at(HERE + Vector2i(main.THROW_RANGE, main.THROW_RANGE))
	check("throwing goes to the corners", not tm.is_target_out_of_range() and "6 / 6マス" in tm.range_label.text, tm.range_label.text)
	tm.point_at(HERE + Vector2i(9, 0))
	check("and no further than is said", tm.is_target_out_of_range() and "射程外  9 / 6マス" in tm.range_label.text, tm.range_label.text)
	var foe = dummy(HERE + Vector2i(7, 0))
	await main._execute_throw(Vector2(HERE + Vector2i(9, 0)) * 32 + Vector2(16, 16))
	for i in 5: await process_frame
	check("it does not reach the seventh tile", foe.hp == 1000000, str(foe.hp))

	# What lies out of reach costs nothing, and one can go on aiming.
	arena()
	var skill = SkillDatabase.get_skill_by_id("explosion")
	var mp = player.mp
	var turn = player.turn_counter
	main.start_skill_targeting(skill)
	tm.point_at(HERE + Vector2i(skill.range + 1, 0))
	await main._execute_skill(tm.get_target_pos_global())
	check("out of reach nothing is spent", player.mp == mp and player.turn_counter == turn and log_has("射程が足りない"))
	check("and the aiming goes on", tm.is_attack_targeting() and tm.range_label.visible and main._current_game_state != 1)
	tm.cancel_targeting()

	# The one aimed at first is one that can be reached.
	arena()
	dummy(HERE + Vector2i(5, 0))
	var slanting = dummy(HERE + Vector2i(4, 4))
	tm.start_targeting(player.position, 4, null, SkillDatabase.get_skill_by_id("blank_shot"), false, 0, true)
	check("the nearest by steps is aimed at first", tm.keyboard_target_grid == main.tile_map.local_to_map(slanting.position) and not tm.is_target_out_of_range(), str(tm.keyboard_target_grid))
	check("the panel says the same", "射程内：4 / 4マス" in root.get_node("GameUI").tooltip_body_label.text, root.get_node("GameUI").tooltip_body_label.text)
	tm.cancel_targeting()

	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
