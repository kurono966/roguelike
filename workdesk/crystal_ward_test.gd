extends "res://workdesk/delayed_arts_test.gd"

# Crystal floor sends magic and the forces of nature back at whoever sent them,
# the player's as well as the foes'; arrows and thrown things go through.

const Ward = preload("res://world/crystal_ward.gd")
const Scoop = preload("res://world/terrain_scoop.gd")
const FurnaceHeat = preload("res://world/furnace_heat.gd")

const THERE = HERE + Vector2i(4, 0)
const NEXT = HERE + Vector2i(5, 1)

func crystal(cells: Array):
	for cell in cells: main._map_data[cell.x][cell.y] = C.CRYSTAL_FLOOR

# A hall with crystal under some tiles, and the player on bare floor.
func stage(cells: Array):
	for friend in get_nodes_in_group("allies"): friend.free()
	hall()
	main._poison_gas_tiles.clear(); main._steam_tiles.clear(); main._hazards.clear()
	main._steam_exposure.clear()
	player.scooped = {}
	player.crit_rate = 0.0
	player.hp = player.max_hp
	crystal(cells)

func lost() -> int: return player.max_hp - player.hp
func hurt(enemy) -> int: return 60 - enemy.hp
func gone(enemy) -> bool: return not is_instance_valid(enemy) or enemy.is_queued_for_deletion() or enemy.hp <= 0

# A foe that can see to it that something comes at the player.
func caster(id: String, attack := 9):
	var enemy = foe(THERE)
	enemy.skill_id = id
	enemy.attack_power = attack
	return enemy

func run():
	seed(5)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 10: await process_frame
	main.set_process(false)
	campaign = main.campaign
	arts = campaign.arts
	player = main.player
	player.exp_to_next_level = 1 << 40
	player.dexterity = 5; player.intelligence = 10
	player.max_hp = 500; player.max_mp = 100
	for skill in SkillDatabase.get_all_skills(): if not player.known_skills.has(skill.id): player.known_skills.append(skill.id)
	await shots()
	await areas()
	await matter()
	await theirs()
	await nobodys()
	await bosses()
	await loads()
	await aiming()
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)

# --- what the player sends straight at someone
func shots():
	for id in ["fireball", "iceball", "lightning", "water_gun", "blood_beam"]:
		for on_crystal in [false, true]:
			stage([THERE] if on_crystal else [])
			player.is_on_water = id == "water_gun"
			var target = foe(THERE)
			target.status_effects.clear()
			target.noticed_player = false
			var price = 5 if id == "blood_beam" else 0
			await main._execute_directional_skill(Vector2(THERE) * 32 + Vector2(16, 16), SkillDatabase.get_skill_by_id(id))
			if on_crystal:
				check("%s comes back" % id, hurt(target) == 0 and lost() > price, "foe %d, player %d" % [hurt(target), lost()])
				check("%s leaves nothing on them" % id, target.status_effects.is_empty(), str(target.status_effects.keys()))
				check("%s: they know who it was" % id, target.noticed_player)
				check("%s: burns the caster only if it is fire" % id, player.status_effects.has("burn") == (id == "fireball"), str(player.status_effects.keys()))
			else: check("%s lands on plain floor" % id, hurt(target) > 0 and lost() <= price, "foe %d, player %d" % [hurt(target), lost()])
	# The fire goes with it.
	stage([THERE])
	foe(THERE)
	main.terrain_features.add(THERE, main.terrain_features.OIL)
	main._map_data[HERE.x][HERE.y] = C.GRASS
	await main._execute_directional_skill(Vector2(THERE) * 32 + Vector2(16, 16), SkillDatabase.get_skill_by_id("fireball"))
	check("the fire comes down where the caster is", main._burning_grass.has(HERE) and not main._burning_grass.has(THERE), str(main._burning_grass.keys()))
	# Lightning that gets to crystal on its way from one to the next.
	stage([NEXT])
	var first = foe(THERE)
	var second = foe(NEXT)
	await main._execute_directional_skill(Vector2(THERE) * 32 + Vector2(16, 16), SkillDatabase.get_skill_by_id("lightning"))
	check("lightning is turned on its way too", hurt(first) > 0 and hurt(second) == 0 and lost() > 0, "%d %d %d" % [hurt(first), hurt(second), lost()])

# --- what takes in several tiles
func areas():
	var one = 0
	for id in ["explosion", "meteor", "rune_mark"]:
		stage([THERE, NEXT])
		var others = [foe(THERE), foe(NEXT)]
		var plain = foe(THERE + Vector2i(1, 0))
		var skill = SkillDatabase.get_skill_by_id(id)
		main._burst_at(THERE, skill.radius, 20, skill, false)
		check("%s: who stands on crystal is unhurt, the rest is not" % id, others.all(func(e): return hurt(e) == 0) and hurt(plain) > 0)
		check("%s comes back once, not once for each" % id, lost() > 0 and lost() <= 20, str(lost()))
	stage([HERE, HERE + Vector2i(1, 0)])
	var beside = foe(HERE + Vector2i(1, 0))
	main._burst_at(HERE, 1, 20, SkillDatabase.get_skill_by_id("explosion"), false)
	check("on crystal oneself one's own blast does nothing, but another's sends it back", hurt(beside) == 0 and lost() in [0, 20], str(lost()))
	stage([HERE])
	main._burst_at(HERE, 1, 20, SkillDatabase.get_skill_by_id("explosion"), false)
	check("one's own blast on one's own crystal", lost() == 0)
	stage([THERE])
	var cold = foe(THERE)
	cold.status_effects.clear()
	main._apply_freeze_area(player, THERE, SkillDatabase.get_skill_by_id("freeze"))
	check("ice over an area comes back and holds nobody", hurt(cold) == 0 and lost() > 0 and not cold.status_effects.has("frozen"))
	stage([THERE])
	var firm = foe(THERE)
	await main._execute_wall_skill(THERE, SkillDatabase.get_skill_by_id("wall"))
	check("no wall rises out of crystal under someone", hurt(firm) == 0 and lost() > 0 and main._map_data[THERE.x][THERE.y] == C.CRYSTAL_FLOOR and player.mp < player.max_mp, "%d %d" % [hurt(firm), lost()])
	stage([THERE])
	await main._execute_wall_skill(THERE, SkillDatabase.get_skill_by_id("wall"))
	check("it does where nobody stands", main._map_data[THERE.x][THERE.y] == C.WALL and lost() == 0)

# --- arrows and the like
func matter():
	for id in ["blank_shot", "grass_snipe", "web_shot", "arrow_shot"]:
		stage([THERE])
		var target = foe(THERE)
		await main._execute_directional_skill(Vector2(THERE) * 32 + Vector2(16, 16), SkillDatabase.get_skill_by_id(id))
		check("%s goes through" % id, hurt(target) > 0 and lost() == 0, "%d %d" % [hurt(target), lost()])
	stage([HERE + Vector2i(1, 0)])
	var near = foe(HERE + Vector2i(1, 0))
	await main._execute_helm_splitter_skill(Vector2(HERE + Vector2i(1, 0)) * 32 + Vector2(16, 16), SkillDatabase.get_skill_by_id("helm_splitter"))
	check("blows go through", hurt(near) > 0 and lost() == 0)

# --- what the foes send at the player
func theirs():
	for id in ["fireball", "paralyze_touch", "lightning", "freeze"]:
		stage([HERE])
		var enemy = caster(id)
		await main._execute_enemy_skill_v2(enemy, HERE)
		check("their %s comes back at them" % id, lost() == 0 and (gone(enemy) or hurt(enemy) > 0), "player %d, foe %d" % [lost(), hurt(enemy)])
		check("their %s leaves nothing on the player" % id, player.status_effects.is_empty(), str(player.status_effects.keys()))
	for id in ["arrow_shot", "web_shot"]:
		stage([HERE])
		var enemy = caster(id)
		await main._execute_enemy_skill_v2(enemy, HERE)
		check("their %s goes through" % id, lost() > 0 and hurt(enemy) == 0)
	stage([HERE, THERE])
	var enemy = caster("fireball")
	await main._execute_enemy_skill_v2(enemy, HERE)
	check("with crystal under both it ends with the one who sent it", lost() == 0 and hurt(enemy) > 0)
	# A friend is as safe.
	stage([THERE + Vector2i(0, 2)])
	var friend = foe(THERE + Vector2i(0, 2))
	friend.remove_from_group("enemies"); friend.add_to_group("allies")
	enemy = caster("lightning")
	await main._execute_enemy_skill_v2(enemy, THERE + Vector2i(0, 2))
	check("a companion on crystal is as safe", hurt(friend) == 0 and hurt(enemy) > 0)
	# Whoever dies of their own fire dies by the player.
	stage([HERE])
	enemy = caster("fireball")
	enemy.hp = 1
	enemy.exp_reward = 7
	var before = player.exp
	await main._execute_enemy_skill_v2(enemy, HERE)
	check("a foe killed by what the player's crystal sent back counts", gone(enemy) and player.exp == before + 7, str(player.exp - before))
	# The player's shadow repeats it, and has nothing to lose.
	stage([THERE])
	var target = foe(THERE)
	main.shadow_clone_manager.spawn_clone(player, 10)
	var clone = main.shadow_clone_manager.get_clones_for(player)[0]
	await main.shadow_clone_manager._replay_skill(clone, {"kind": "shot", "target_grid": THERE, "damage": 9, "elements": ["fire", "magic"]})
	await main.shadow_clone_manager._replay_skill(clone, {"kind": "burst", "target_grid": THERE, "damage": 9, "radius": 1, "elements": ["magic"], "turned": true})
	check("the shadow's magic is turned as well", hurt(target) == 0 and lost() == 0)
	await main.shadow_clone_manager._replay_skill(clone, {"kind": "shot", "target_grid": THERE, "damage": 9, "elements": ["pierce"]})
	check("its arrows are not", hurt(target) > 0)
	main.shadow_clone_manager.clear_all() if main.shadow_clone_manager.has_method("clear_all") else clone.queue_free()

# --- what nobody sent
func nobodys():
	for on_crystal in [false, true]:
		var how = "keeps off" if on_crystal else "(off it) does not keep off"
		var cells = [HERE, THERE] if on_crystal else []
		var gas = {"turns_remaining": 5, "density": 1}
		stage(cells)
		var enemy = foe(THERE)
		enemy.status_effects.clear()
		for cell in [HERE, THERE]: main._poison_gas_tiles[cell] = gas.duplicate()
		main.hazard_manager.process_poison_gas()
		check("crystal %s poison gas" % how, (lost() == 0 and hurt(enemy) == 0) == on_crystal and player.status_effects.has("poison") != on_crystal and enemy.status_effects.has("poison") != on_crystal)
		stage(cells)
		for cell in [HERE]: main._steam_tiles[cell] = gas.duplicate()
		main.hazard_manager.process_steam()
		main.hazard_manager.process_steam()
		check("crystal %s steam" % how, (lost() == 0) == on_crystal)
		stage(cells)
		main.terrain_features.add(HERE, main.terrain_features.OIL)
		main.hazard_manager.ignite_grass(HERE)
		main.hazard_manager.process_burning_grass()
		check("crystal %s burning oil" % how, (lost() == 0) == on_crystal and player.status_effects.has("burn") != on_crystal, str(lost()))
		stage(cells)
		campaign.warning_cells.assign([HERE])
		campaign.heat.burn()
		check("crystal %s the furnace's wave" % how, (lost() == 0) == on_crystal)
		stage(cells)
		arts._blow_up({"id": arts.BLAST, "cell": HERE, "damage": 9})
		check("crystal %s the blast of a corpse" % how, (lost() == 0) == on_crystal)
	# What is already on the body stays there.
	stage([HERE])
	player.apply_effect("poison", {"duration": 3, "damage": 1})
	player.process_status_effects() if player.has_method("process_status_effects") else player.on_turn_end()
	check("poison in the blood is another matter", lost() > 0, str(lost()))

# --- the great ones
func bosses():
	var wardens = campaign.wardens
	for branch in [2, 4, 5, 0, 3]:
		stage([HERE])
		var keeper = foe(THERE)
		keeper.warden = {"aim": [HERE], "way": Vector2i.LEFT, "wait": 0}
		await wardens._strike(keeper, keeper.warden, branch)
		if branch in [2, 4, 5]: check("the keeper's blow comes back (%d)" % branch, lost() == 0 and hurt(keeper) > 0 and at(player) == HERE and player.status_effects.is_empty(), "%d %d" % [lost(), hurt(keeper)])
		else: check("rock and vines do not (%d)" % branch, lost() > 0 and hurt(keeper) == 0, "%d %d" % [lost(), hurt(keeper)])
	stage([HERE])
	var fiery = foe(THERE)
	fiery.fire_immune = true
	campaign.guardian._burn(fiery, [HERE], 9, "fire")
	check("fire does nothing to one it cannot burn, even so", lost() == 0 and hurt(fiery) == 0)

# --- what the player scooped up
func loads():
	var breath = {"turns_remaining": 5, "density": 2}
	for burden in [{"kind": Scoop.FIRE}, {"kind": Scoop.LAVA}, {"kind": Scoop.ICE}, {"kind": Scoop.TORCH}, {"kind": Scoop.WATER}, {"kind": Scoop.SHALLOW}, {"kind": Scoop.GAS, "data": breath}, {"kind": Scoop.STEAM, "data": breath}]:
		stage([THERE])
		var target = foe(THERE)
		target.status_effects.clear()
		player.scooped = burden.duplicate(true)
		var skill = Scoop.stage(player, SkillDatabase.get_skill_by_id("terrain_scoop"))
		check("%s is a force" % burden.kind, Ward.is_turned(skill))
		await Scoop._throw(main, skill, THERE)
		check("%s thrown comes back" % burden.kind, hurt(target) == 0 and target.status_effects.is_empty() and main._map_data[THERE.x][THERE.y] == C.CRYSTAL_FLOOR and (lost() > 0) == (skill.damage > 0), "%d %d" % [hurt(target), lost()])
		check("%s is around the player only if it is a cloud" % burden.kind, main._poison_gas_tiles.has(HERE) == (burden.kind == Scoop.GAS) and main._steam_tiles.has(HERE) == (burden.kind == Scoop.STEAM) and main._poison_gas_tiles.size() + main._steam_tiles.size() == (1 if burden.kind in [Scoop.GAS, Scoop.STEAM] else 0))
	for burden in [{"kind": Scoop.WALL, "name": "壁", "cell": C.WALL}, {"kind": Scoop.FLOOR, "name": "床", "cell": C.FLOOR}, {"kind": Scoop.ASH}]:
		stage([THERE])
		var target = foe(THERE)
		target.status_effects.clear()
		player.scooped = burden.duplicate(true)
		var skill = Scoop.stage(player, SkillDatabase.get_skill_by_id("terrain_scoop"))
		await Scoop._throw(main, skill, THERE)
		check("%s thrown is mere stuff" % burden.kind, not Ward.is_turned(skill) and lost() == 0 and (hurt(target) > 0 or target.status_effects.has("blind")), "%d %d" % [hurt(target), lost()])

# --- it is said beforehand
func aiming():
	stage([THERE])
	foe(THERE)
	for pair in [["fireball", true], ["explosion", true], ["grass_snipe", false], ["place_swap", false]]:
		var skill = SkillDatabase.get_skill_by_id(pair[0])
		main.target_manager.start_targeting(player.position, 6, null, skill, false, skill.get("radius", 0))
		main.target_manager.point_at(THERE)
		check("aiming %s %s" % [pair[0], "warns" if pair[1] else "has nothing to warn of"], ("跳ね返される" in main.target_manager.range_label.text) == pair[1], main.target_manager.range_label.text)
		if pair[1]:
			main.target_manager.point_at(HERE + Vector2i(0, 4))
			check("and not elsewhere", not "跳ね返される" in main.target_manager.range_label.text)
		main.target_manager.cancel_targeting()
	check("the tile tells of it", "跳ね返" in main._get_terrain_tooltip(C.CRYSTAL_FLOOR))
