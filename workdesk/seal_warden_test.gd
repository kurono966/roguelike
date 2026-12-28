extends SceneTree

# The five keepers of the seal cores: how each guards itself and what undoes
# it, the great blow shown a turn ahead, and that all of it survives a save.

const Wardens = preload("res://world/seal_wardens.gd")
const SAVE = "user://seal_warden_test.cfg"
const C = MapDefinitions.CellType

var fails := 0
var main
var campaign
var wardens
var player

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func foes(id := "") -> Array:
	return get_nodes_in_group("enemies").filter(func(e): return is_instance_valid(e) and not e.is_queued_for_deletion() and (id == "" or e.enemy_id == id))

# A bare hall with the keeper of `branch` some way off from the player.
func meet(branch: int, gap := Vector2i(3, 0), ground := C.FLOOR):
	for enemy in foes(): enemy.free()
	for group in ["npcs", "items"]: # whatever the village had here would stand in the way
		for node in get_nodes_in_group(group): node.free()
	main._traps.clear()
	main._burning_grass.clear()
	main._frozen_tiles.clear()
	main._liquid_state.clear()
	main.terrain_features.clear_all()
	campaign.warning_cells.clear()
	main._current_branch = branch
	main.current_floor = 4
	for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT:
		main._map_data[x][y] = ground if x > 5 and x < 44 and y > 5 and y < 44 else C.WALL
	player.position = Vector2(20, 20) * 32
	player.hp = player.max_hp
	player.status_effects.clear()
	main._setup_pathfinding()
	var keeper = campaign._spawn("seal_warden_%d" % branch, Vector2i(20, 20) + gap)
	main._calculate_fov()
	return keeper

func at(node) -> Vector2i: return main.tile_map.local_to_map(node.position)

# Until it has marked the ground (or gives up after a while).
func until_marked(keeper) -> bool:
	for i in 12:
		await wardens.act(keeper)
		if not keeper.warden.get("aim", []).is_empty(): return true
	return false

func hit(keeper, amount: int, elements := ["normal"], from = null) -> int:
	var before = keeper.hp
	keeper.take_damage(amount, player if from == null else from, elements)
	return before - keeper.hp

func run():
	seed(21)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	main.set_process(false)
	main._is_on_world_map = false
	campaign = main.campaign
	wardens = campaign.wardens
	player = main.player
	player.exp_to_next_level = 1 << 40
	player.max_hp = 500
	player.hp = 500
	player.strength = 1

	# --- in general
	var keeper = meet(0)
	check("a keeper is sturdy", keeper.max_hp == Wardens.HP and keeper.hp == keeper.max_hp and keeper.attack_power == Wardens.ATTACK)
	campaign.cores.assign([2, 3])
	keeper = meet(0)
	check("and sturdier with every core taken", keeper.max_hp == Wardens.HP + 2 * Wardens.HP_PER_CORE and keeper.attack_power == Wardens.ATTACK + 2 * Wardens.ATTACK_PER_CORE)
	campaign.cores.clear()
	for branch in campaign.DOMAINS:
		keeper = meet(branch)
		if branch == Wardens.FOREST: keeper.warden["did"] = 1
		check("%s marks the ground first" % keeper.enemy_name, await until_marked(keeper))
		var cells = keeper.warden.aim.duplicate()
		var way_out = wardens._has_way_out(cells)
		check("  with the player in it and a way out", cells.has(Vector2i(20, 20)) and way_out, str(cells))
		var before = player.hp
		check("  and has hurt nobody yet", before == player.max_hp)
		await wardens._strike(keeper, keeper.warden, branch)
		check("  the blow lands on who stayed", player.hp < before and keeper.warden.aim.is_empty(), "%d" % (before - player.hp))
		keeper = meet(branch)
		if branch == Wardens.FOREST: keeper.warden["did"] = 1
		await until_marked(keeper)
		player.position = Vector2(20, 26) * 32
		await wardens.act(keeper)
		check("  and misses who stepped away", player.hp == player.max_hp and keeper.warden.aim.is_empty())
	keeper = meet(5)
	player.status_effects["paralysis"] = {"duration": 5}
	check("nothing is marked while the player cannot move", not await until_marked(keeper))
	player.status_effects.clear()
	campaign.warning_cells.assign([Vector2i(20, 20)])
	check("nor on top of the furnace's wave", not await until_marked(keeper))
	campaign.warning_cells.clear()
	keeper = meet(5)
	for way in Wardens.FurnaceHeat.AROUND: main._map_data[20 + way.x][20 + way.y] = C.WALL
	main._map_data[21][20] = C.FLOOR
	main._setup_pathfinding()
	check("nor where there is no way out", not await until_marked(keeper))

	# --- stone
	keeper = meet(0)
	check("stone: out in the open it is hurt like anyone", hit(keeper, 10) == 10 and Wardens.mark(main, keeper) == "")
	main._map_data[at(keeper).x + 1][at(keeper).y] = C.WALL
	check("stone: next to rock, half", hit(keeper, 10) == 5 and Wardens.mark(main, keeper) == "硬")
	main._map_data[at(keeper).x + 1][at(keeper).y] = C.FLOOR
	await until_marked(keeper)
	var marked = keeper.warden.aim.duplicate()
	await wardens.act(keeper)
	var raised = marked.filter(func(c): return main._map_data[c.x][c.y] == C.WALL)
	check("stone: pillars rise beside the player, not on them", raised.size() == 2 and not raised.has(at(player)), str(raised))
	for i in 5:
		player.position += Vector2(0, 64)
		main._calculate_fov()
		await until_marked(keeper)
		await wardens.act(keeper)
	check("stone: never too many stand", keeper.warden.pillars.size() <= Wardens.PILLARS and keeper.warden.pillars.size() > 2, str(keeper.warden.pillars.size()))
	var standing = keeper.warden.pillars.duplicate(true)
	main._map_data[standing[0][0].x][standing[0][0].y] = C.PLANK_FLOOR # dug away and built over
	keeper.die()
	check("stone: they crumble with it, except what was changed since", standing.slice(1).all(func(p): return main._map_data[p[0].x][p[0].y] == C.FLOOR) and main._map_data[standing[0][0].x][standing[0][0].y] == C.PLANK_FLOOR)

	# --- water
	campaign.cores.clear()
	keeper = meet(2, Vector2i(3, 0), C.WATER)
	hit(keeper, 40)
	var hp = keeper.hp
	await wardens.act(keeper)
	check("water: no healing in the turn it was hit", keeper.hp == hp)
	await wardens.act(keeper)
	check("water: left alone in water it heals", keeper.hp > hp and Wardens.mark(main, keeper) == "癒")
	keeper = meet(2)
	hit(keeper, 40)
	hp = keeper.hp
	keeper.warden["wait"] = 99
	for i in 3: await wardens.act(keeper)
	check("water: not on dry ground", keeper.hp == hp)
	keeper = meet(2, Vector2i(3, 0), C.WATER)
	main._map_data[23][20] = C.ICE
	hit(keeper, 40)
	hp = keeper.hp
	keeper.warden["wait"] = 99
	for i in 3: await wardens.act(keeper)
	check("water: nor on ice", keeper.hp == hp)
	keeper = meet(2)
	await until_marked(keeper)
	await wardens.act(keeper)
	check("water: the wave carries the player away and leaves shallows", at(player).x < 20 and main.terrain_features.is_shallow(Vector2i(20, 20)), str(at(player)))
	keeper = meet(2)
	for x in range(6, 19): for y in range(6, 44): main._map_data[x][y] = C.PIT
	await until_marked(keeper)
	var epoch = main._floor_epoch
	await wardens.act(keeper)
	check("water: but not into a pit", main._floor_epoch == epoch and main._map_data[at(player).x][at(player).y] != C.PIT, str(at(player)))

	# --- forest
	keeper = meet(3)
	keeper.warden["wait"] = 1
	check("forest: it plants seedlings", await wardens.act(keeper) and foes(Wardens.SPROUT).size() == 2)
	var kills = campaign.kills
	foes(Wardens.SPROUT)[0].take_damage(99, player)
	await process_frame
	check("forest: one can be picked, and counts for nothing", foes(Wardens.SPROUT).size() == 1 and campaign.kills == kills)
	var sprout = foes(Wardens.SPROUT)[0]
	for i in Wardens.GROWS_AFTER - 1: wardens.grow(sprout)
	check("forest: the other is still small", is_instance_valid(sprout) and not sprout.is_queued_for_deletion())
	wardens.grow(sprout)
	await process_frame
	check("forest: and then a creature", foes(Wardens.SPROUT).is_empty() and foes().size() == 2)
	for i in 10:
		keeper.warden["did"] = 0
		keeper.warden["wait"] = 1
		keeper.warden["aim"] = []
		await wardens.act(keeper)
	check("forest: it runs out of seeds", int(keeper.warden.planted) == Wardens.SPROUTS, str(keeper.warden.planted))
	keeper.die()
	await process_frame
	check("forest: the seedlings go with it", foes(Wardens.SPROUT).is_empty())

	# --- fire
	campaign.cores.clear()
	keeper = meet(4, Vector2i(1, 0))
	keeper.warden["wait"] = 99
	for i in 3: hit(keeper, 5)
	check("fire: three blows fill it", Wardens.mark(main, keeper) == "●●●")
	await wardens.act(keeper)
	check("fire: it is about to burst, all round", keeper.warden.bursting and keeper.warden.aim.size() == 8)
	player.position -= Vector2(32, 0)
	hp = player.hp
	await wardens.act(keeper)
	check("fire: one step away is enough", player.hp == hp)
	check("fire: afterwards it is brittle", Wardens.mark(main, keeper) == "脆" and hit(keeper, 5) == 10)
	for i in Wardens.COOLING: await wardens.act(keeper)
	check("fire: for a while only", hit(keeper, 5) == 5)
	keeper = meet(4, Vector2i(1, 0))
	hit(keeper, 5)
	hit(keeper, 5)
	hit(keeper, 5, ["ice"])
	check("fire: cold takes the heat out", Wardens.mark(main, keeper) == "")

	# --- crystal
	keeper = meet(5, Vector2i(1, 0))
	var dealt = [hit(keeper, 12), hit(keeper, 12), hit(keeper, 12), hit(keeper, 12)]
	check("crystal: the same blow again and again wears off", dealt == [12, 6, 4, 4], str(dealt))
	check("crystal: another way is fresh", hit(keeper, 12, ["fire"]) == 12 and hit(keeper, 12) == 12)
	keeper.warden["wait"] = 99
	await wardens.act(keeper)
	await wardens.act(keeper)
	check("crystal: a pause resets it", hit(keeper, 12) == 12)
	player.position -= Vector2(96, 0)
	check("crystal: near and far are two ways", hit(keeper, 12) == 12 and Wardens.mark(main, keeper) == "遠×½", Wardens.mark(main, keeper))

	# --- its turn in the real order of things, and the wave of the furnace
	keeper = meet(5)
	main._current_game_state = 0
	for i in 8:
		if not keeper.warden.aim.is_empty(): break
		player.position = Vector2(20, 20) * 32
		await main._end_player_turn(-1, "wait")
	check("it happens in play", not keeper.warden.aim.is_empty())
	campaign.heat.turns = 5000
	campaign.warning_cells.clear()
	campaign.heat.threaten()
	check("the furnace's wave waits for it", campaign.warning_cells.is_empty())
	campaign.heat.turns = 0

	# --- kept in saves
	var saver = root.get_node("SaveManager")
	keeper.warden["row"] = 2
	keeper.warden["kind"] = "near"
	var kept = keeper.warden.duplicate(true)
	saver.save_game(player, main, SAVE)
	await main._load_game(SAVE)
	for i in 3: await process_frame
	keeper = foes("seal_warden_5")[0]
	check("a save keeps what it was doing", keeper.warden == kept, "%s\n%s" % [keeper.warden, kept])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)
