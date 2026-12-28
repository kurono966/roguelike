extends "res://workdesk/staffs_test.gd"

# What one hero sets out with, another can learn on the way. Of all skills only
# those of a creature's own part stay with the part, and two are for foes alone.

const SkillPath = preload("res://skills/skill_path.gd")
const FOES_ONLY = ["arrow_shot", "scramble"]

func grown(level: int, stats: Array, colors: Dictionary, known := []):
	player.level = level
	player.strength = stats[0]; player.dexterity = stats[1]; player.intelligence = stats[2]
	for key in SkillPath.COLORS: player.connector_affinity[key] = colors.get(key, 0)
	player.pending_growth_choices = 0; player.pending_connector_choices = 0
	player.base_known_skills.assign(known)
	player._update_known_skills()

func run():
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 8: await process_frame
	main.set_process(false)
	player = main.player
	Engine.time_scale = 30.0
	preload("res://actors/enemy/epithets.gd").chance = 0.0
	seed(23)
	var asked: Dictionary = player.SKILL_LEARNING_REQUIREMENTS

	var state = root.get_node("GameState")
	var kept = state.player_class
	var out = []
	for kind in range(0, 5):
		state.set_class_stats(kind)
		for id in state.initial_skills: if not asked.has(id): out.append(id)
	state.set_class_stats(kept)
	check("whatever a class begins with can be learnt later", out.is_empty(), str(out))
	var creation = load("res://ui/character_creation.gd").new()
	out = creation.skill_ids.filter(func(id): return id != "" and not asked.has(id))
	check("and whatever a free hero may choose", out.is_empty(), str(out))
	creation.free()

	var worn = {}
	for item in ItemDatabase.get_all_items(): for id in item.granted_skills: worn[id] = item.id
	out = SkillDatabase.get_all_skills().map(func(s): return s.id).filter(func(id): return not asked.has(id) and not worn.has(id) and not id in FOES_ONLY)
	check("no skill is out of reach", out.is_empty(), str(out))
	check("nothing is asked for twice or half", asked.keys().all(func(id): return player.SKILL_COLOR_REQUIREMENTS.has(id) and not SkillDatabase.get_skill_by_id(id).is_empty()))

	# Each comes with the last thing it asks for, and not before.
	for id in ["heal", "blank_shot", "water_gun"]:
		var need = SkillPath.need(player, id)
		var stats = SkillPath.STATS.map(func(key): return need.get(key, 0))
		for short in need:
			grown(need.level, stats, need)
			if short == "level": player.level -= 1
			elif short in SkillPath.STATS: player.set(SkillPath.STAT_NAMES[short], need[short] - 1)
			else: player.connector_affinity[short] = need[short] - 1
			player._check_skill_learning(false)
			check("%s: not without its %s" % [id, short], not player.known_skills.has(id))
		grown(need.level, stats, need)
		player._check_skill_learning(false)
		check("%s: then it is there" % id, player.base_known_skills.has(id) and player.known_skills.has(id))
		check("%s: and among those one can work towards" % id, SkillPath.all(player).any(func(row): return row.id == id and row.learned))
		check("%s: with a text without stray signs" % id, not "\\n" in SkillDatabase.get_skill_by_id(id).description)

	# A warrior who learnt it fires it.
	hall(); wear([])
	grown(6, [6, 5, 1], {"yellow": 1})
	player._check_skill_learning(false)
	var near = foe(HERE + Vector2i(2, 0))
	var far = foe(HERE + Vector2i(4, 0))
	player.dexterity = 200 # never misses
	player._update_known_skills()
	await cast("blank_shot", cell(far))
	check("it strikes the first in its way", near.hp < 400 and far.hp == 400, "%d %d" % [near.hp, far.hp])
	near.free()
	await cast("blank_shot", cell(far))
	check("four tiles off as well", far.hp < 400, str(far.hp))

	# The shot from the grass: three turns of waiting between two of them.
	player.base_known_skills.assign(["grass_snipe"]); player._update_known_skills()
	player.skill_cooldowns.clear(); far.hp = 400
	await cast("grass_snipe", cell(far))
	check("the shot from the grass strikes", far.hp < 400, str(far.hp))
	check("the bar counts three turns", player.skill_cooldowns.get("grass_snipe", 0) == 3, str(player.skill_cooldowns))
	var waited = 0
	while waited < 9:
		player.mp = 500; main._current_game_state = 0; main._is_processing_action = false
		var turn = player.turn_counter
		player.use_skill("grass_snipe")
		if main.target_manager.is_active(): break
		check("turn %d: not yet, and asking costs nothing" % (waited + 1), player.turn_counter == turn and player.mp == 500)
		await wait_turn()
		waited += 1
	check("after three turns it can be aimed again", waited == 3, str(waited))
	main.target_manager.cancel_targeting()
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
