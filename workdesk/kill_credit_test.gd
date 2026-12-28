extends "res://workdesk/delayed_arts_test.gd"

# Experience is for deaths the player had a hand in, and for no others.

const Credit = preload("res://world/credit.gd")
const FurnaceHeat = preload("res://world/furnace_heat.gd")
const TerrainTactics = preload("res://world/terrain_tactics.gd")

const FAR = HERE + Vector2i(4, 0)

var before := 0

func fresh():
	for friend in get_nodes_in_group("allies"): friend.free()
	hall()
	main._poison_gas_tiles.clear(); main._steam_tiles.clear(); main._hazards.clear()
	main._steam_exposure.clear()
	player.connector_affinity.clear()
	Credit.end_world_turn(main)
	before = player.exp

# On its last leg, and worth something.
func frail(cell: Vector2i, hp := 1, id := "goblin"):
	var enemy = foe(cell, id)
	enemy.hp = hp
	enemy.exp_reward = 7
	return enemy

func gone(enemy) -> bool: return not is_instance_valid(enemy) or enemy.is_queued_for_deletion() or enemy.hp <= 0
func gained() -> int: return player.exp - before
func none(what: String, enemy): check(what, gone(enemy) and gained() == 0, "gone %s, exp %d" % [gone(enemy), gained()])
func paid(what: String, enemy): check(what, gone(enemy) and gained() == 7, "gone %s, exp %d" % [gone(enemy), gained()])
func companion(cell: Vector2i):
	var friend = foe(cell)
	friend.remove_from_group("enemies"); friend.add_to_group("allies")
	return friend
# Something that comes about during the world's turn.
func of_the_world(what: Callable):
	Credit.begin_world_turn(main)
	what.call()
	Credit.end_world_turn(main)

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
	for id in ["rune_mark", "pull_vortex"]: if not player.known_skills.has(id): player.known_skills.append(id)
	await not_theirs()
	await theirs()
	await handed_on()
	await kept()
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)

func not_theirs():
	fresh()
	var enemy = frail(FAR)
	of_the_world(func(): main.hazard_manager.create_poison_gas(FAR))
	await pass_turn()
	none("gas a foe set free itself earns nothing", enemy)

	fresh()
	enemy = frail(FAR)
	of_the_world(func(): enemy.apply_effect("poison", {"duration": 5, "damage": 1}))
	await pass_turn()
	none("nor does poison that was not the player's", enemy)

	fresh()
	enemy = frail(FAR)
	main._map_data[FAR.x][FAR.y] = C.GRASS
	of_the_world(func(): main._ignite_grass(FAR))
	await pass_turn()
	none("nor a fire nobody asked for", enemy)

	fresh()
	enemy = frail(FAR)
	of_the_world(func(): main.create_hazard("acid_puddle", enemy.position))
	await pass_turn()
	none("nor a puddle of acid", enemy)

	fresh()
	enemy = frail(FAR, 1)
	campaign.warning_cells.clear(); campaign.warning_cells.append(FAR)
	of_the_world(func(): campaign.heat.burn())
	none("nor the furnace's wave", enemy)

	fresh()
	enemy = frail(FAR)
	var other = foe(FAR + Vector2i(1, 0))
	enemy.take_damage(5, other)
	none("nor a blow from another foe", enemy)

	fresh()
	enemy = frail(FAR)
	other = foe(FAR + Vector2i(1, 0))
	enemy.hp = 5
	enemy.take_damage(1, other)
	other.free()
	of_the_world(func(): enemy.take_damage(9))
	none("nor one whose attacker is gone by now", enemy)

	fresh()
	enemy = frail(FAR)
	enemy.take_damage(5, companion(FAR + Vector2i(1, 0)))
	none("nor a companion's kill the player had no part in", enemy)

	fresh()
	var friend = companion(FAR)
	friend.exp_reward = 7
	friend.take_damage(1, player)
	friend.take_damage(99, foe(FAR + Vector2i(1, 0)))
	none("nor the death of a companion the player once hit", friend)

	fresh()
	enemy = frail(FAR, 60)
	enemy.set_meta("townsfolk", true)
	of_the_world(func(): enemy.take_damage(99))
	none("nor a townsman who came to grief", enemy)
	check("and it is no murder of the player's", main.corpse_manager.corpses.all(func(c): return not c.person or c.death_grid != FAR))

func theirs():
	fresh()
	var enemy = frail(FAR)
	enemy.take_damage(5, player)
	paid("a blow of the player's earns it", enemy)

	fresh()
	enemy = frail(FAR, 30)
	enemy.take_damage(5, player)
	of_the_world(func(): enemy.take_damage(99))
	paid("wounded by the player, finished by the world: that counts", enemy)

	for by_companion in [true, false]:
		fresh()
		enemy = frail(FAR, 30)
		var last = companion(FAR + Vector2i(1, 0)) if by_companion else foe(FAR + Vector2i(1, 0))
		enemy.take_damage(5, player)
		of_the_world(func(): enemy.take_damage(99, last))
		paid("wounded by the player, finished by %s: that counts too" % ("a companion" if by_companion else "another foe"), enemy)

	fresh()
	enemy = frail(FAR, 30)
	enemy.set_meta("townsfolk", true)
	enemy.take_damage(5, player)
	enemy.take_damage(99, companion(FAR + Vector2i(1, 0)))
	paid("a hostile townsman likewise", enemy)
	check("but it is still not the player's murder", main.corpse_manager.corpses.filter(func(c): return c.death_grid == FAR).all(func(c): return not c.person))

	fresh()
	enemy = frail(FAR)
	main.hazard_manager.create_poison_gas(FAR)
	await pass_turn()
	paid("gas the player set free counts", enemy)

	fresh()
	enemy = frail(FAR, 3)
	main.hazard_manager.create_poison_gas(FAR)
	await pass_turn()
	main._poison_gas_tiles.clear()
	await pass_turn()
	paid("and so does the poison it leaves", enemy)

	fresh()
	enemy = frail(FAR)
	enemy.apply_effect("burn", {"duration": 3, "damage": 1})
	await pass_turn()
	paid("burning by the player's hand", enemy)

	fresh()
	enemy = frail(FAR)
	main._map_data[FAR.x][FAR.y] = C.WATER
	main._electrify_water(FAR, 9)
	paid("a current through the water", enemy)

	fresh()
	enemy = frail(FAR, 20)
	await aim("rune_mark", FAR)
	enemy.hp = 1
	for i in 3: await pass_turn()
	paid("a rune that goes off later", enemy)

	fresh()
	enemy = frail(HERE + Vector2i(3, 0), 5)
	main._map_data[FAR.x][FAR.y] = C.LAVA
	await TerrainTactics.push(main, enemy, Vector2i.RIGHT, 1, player, 0)
	paid("a push into lava", enemy)

	fresh()
	enemy = frail(FAR, 20)
	var other = foe(FAR + Vector2i(1, 0))
	of_the_world(func(): enemy.take_damage(1, other))
	enemy.take_damage(99)
	paid("the player's fire after another's blow", enemy)

	fresh()
	enemy = frail(HERE + Vector2i(1, 0))
	Credit.begin_world_turn(main)
	var before_lending = main._world_turn_epoch
	var lent = Credit.lend(main, true)
	enemy.apply_effect("burn", {"duration": 3, "damage": 2})
	Credit.give_back(main, lent)
	check("what is lent is given back", main._world_turn_epoch == before_lending and not Credit.is_players(main))
	enemy.process_turn_effects()
	paid("a burn from the player's armour, in the foe's own turn", enemy)

func handed_on():
	# A fire spreads and stays whose it was.
	for players in [true, false]:
		fresh()
		for x in range(FAR.x, FAR.x + 3): main._map_data[x][FAR.y] = C.GRASS
		if players: main._ignite_grass(FAR)
		else: of_the_world(func(): main._ignite_grass(FAR))
		main._burning_grass[FAR].spread_chance = 100
		await pass_turn()
		var next = main._burning_grass.get(FAR + Vector2i(1, 0), {})
		check("a fire passes on whose it is (%s)" % players, not next.is_empty() and Credit.is_marked(next) == players, str(next))

		fresh()
		main.terrain_features.add(FAR, "oil"); main.terrain_features.add(FAR + Vector2i(1, 0), "oil")
		if players: main._ignite_grass(FAR)
		else: of_the_world(func(): main._ignite_grass(FAR))
		check("so does burning oil (%s)" % players, main._burning_grass.size() == 2 and main._burning_grass.values().all(func(f): return Credit.is_marked(f) == players), str(main._burning_grass))

		fresh()
		if players: main.hazard_manager.create_poison_gas(FAR)
		else: of_the_world(func(): main.hazard_manager.create_poison_gas(FAR))
		await pass_turn()
		check("and gas (%s)" % players, main._poison_gas_tiles.size() > 1 and main._poison_gas_tiles.values().all(func(g): return Credit.is_marked(g) == players))

		fresh()
		if players: main._create_steam(FAR)
		else: of_the_world(func(): main._create_steam(FAR))
		await pass_turn()
		check("and steam (%s)" % players, main._steam_tiles.size() > 1 and main._steam_tiles.values().all(func(s): return Credit.is_marked(s) == players))

		# The blast a fallen foe leaves behind.
		fresh()
		var bursting = foe(FAR)
		bursting.titles = {"prefix": "", "suffix": "blast", "raging": false}
		var beside = frail(FAR + Vector2i(1, 0))
		bursting.exp_reward = 0
		if players: bursting.take_damage(999, player)
		else: of_the_world(func(): bursting.take_damage(999))
		check("a blast is left behind (%s)" % players, arts.find("death_blast") != null, str(arts.pending))
		await pass_turn(); await pass_turn()
		if players: paid("the blast of a foe the player felled counts", beside)
		else: none("that of another does not", beside)

func kept():
	fresh()
	var enemy = frail(FAR, 30)
	check("untouched at first", not enemy.hurt_by_player)
	enemy.take_damage(1, player)
	var record = FurnaceHeat.pack(enemy)
	var later = foe(FAR + Vector2i(2, 0))
	FurnaceHeat.unpack(later, record)
	check("a wound is remembered in the record", later.hurt_by_player)
	var older = foe(FAR + Vector2i(3, 0))
	record.erase("hurt")
	FurnaceHeat.unpack(older, record)
	check("an older record says nothing of it", not older.hurt_by_player)

	fresh()
	arts.leave_blast(FAR, 5)
	of_the_world(func(): arts.leave_blast(HERE, 5))
	arts.unpack(arts.pack())
	check("a blast's owner is kept too", arts.pending.size() == 2 and Credit.is_marked(arts.pending[0]) and not Credit.is_marked(arts.pending[1]), str(arts.pending))

	fresh()
	check("the player's own time is theirs", Credit.is_players(main))
	await pass_turn()
	check("and is again once the world is done", Credit.is_players(main) and main._world_turn_epoch == -1)
	Credit.begin_world_turn(main)
	check("the world's is not", not Credit.is_players(main))
	main._change_floor(3, 0)
	for i in 5: await process_frame
	check("a turn cut short by the stairs is over", Credit.is_players(main))
