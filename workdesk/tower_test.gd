extends SceneTree

# The tower by the wayside and the monsters on trial in it: up and down again,
# nothing of it needed or found elsewhere, and each monster's way and answer.

const Trial = preload("res://actors/enemy/trial_monsters.gd")
const SAVE = "user://tower_test.cfg"
const C = MapDefinitions.CellType
const TOWER = MapDefinitions.TOWER
const HERE = Vector2i(20, 20)

var fails := 0
var main
var campaign
var player

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func where() -> Array: return [main.current_floor, main._current_branch]
func cell(node) -> Vector2i: return main.tile_map.local_to_map(node.position)
func foes(id := "") -> Array:
	return get_nodes_in_group("enemies").filter(func(e): return is_instance_valid(e) and not e.is_queued_for_deletion() and (id == "" or e.enemy_id == id))
func count(kind: int) -> int:
	var n = 0
	for column in main._map_data: n += column.count(kind)
	return n
func under_player() -> int: return main._map_data[cell(player).x][cell(player).y]

# A bare hall on the tower's second floor.
func hall():
	for enemy in foes(): enemy.free()
	for item in get_nodes_in_group("items"): item.free()
	main._current_branch = TOWER
	main.current_floor = 2
	main._traps.clear()
	main._burning_grass.clear()
	main.terrain_features.clear_all()
	campaign.warning_cells.clear()
	for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT:
		main._map_data[x][y] = C.FLOOR if x > 5 and x < 44 and y > 5 and y < 44 else C.WALL
	player.position = Vector2(HERE) * 32
	player.hp = player.max_hp
	player.status_effects.clear()
	player.last_action_id = "wait"
	main._setup_pathfinding()
	main._calculate_fov()

func meet(id: String, at: Vector2i):
	var foe = campaign._spawn(id, at)
	Trial._wake(foe, main)
	main._calculate_fov()
	return foe

func turn(foe): return await Trial.act(foe, main)
func settle(): for i in 50: await process_frame

func run():
	seed(5)
	preload("res://actors/enemy/foe_strength.gd").on = false # counted with the kinds' own numbers; foe_strength_test has the rest
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 8: await process_frame
	main.set_process(false)
	main._is_on_world_map = false
	player = main.player
	campaign = main.campaign
	preload("res://actors/enemy/epithets.gd").chance = 0.0

	# --- up and down again
	var site = main._dungeon_sites[TOWER]
	main._change_floor(0, 0, false, false, site)
	await process_frame
	check("its entrance has a name of its own", main.area_display_name()[0] == "星図にない塔の入口" and count(C.STAIRS) == 1)
	check("and shows a way up", main._get_map_cell_atlas_coords([[C.STAIRS]], 0, 0).x == 77)
	main.take_stairs(C.STAIRS)
	await process_frame
	check("one enters on the first floor", where() == [1, TOWER] and main.area_display_name() == ["星図にない塔", "1階"], str(main.area_display_name()))
	check("inside, onward is up", "上り階段" in main._get_stairs_tooltip(C.STAIRS) and "2階" in main._get_stairs_tooltip(C.STAIRS) and main._get_map_cell_atlas_coords([[C.STAIRS_UP]], 0, 0).x == 17)
	var pits = 0
	var strangers = []
	var seen = {}
	for level in range(1, 6):
		if level > 1:
			main.take_stairs(C.STAIRS)
			await process_frame
		if where() != [level, TOWER]: check("floor %d is reached" % level, false, str(where()))
		pits += count(C.PIT)
		for foe in foes():
			if Trial.is_one(foe): seen[foe.enemy_id] = true
			else: strangers.append(foe.enemy_id)
	check("no pits in a tower", pits == 0)
	check("only monsters on trial live there", strangers.is_empty(), str(strangers))
	check("and many kinds of them", seen.size() >= 5, str(seen.keys()))
	check("the fifth is the top", count(C.STAIRS) == 0 and count(C.STAIRS_GOLD) == 1)
	var treasure = get_nodes_in_group("items").filter(func(i): return main._rooms.back().has_point(FallenItems.grid_of(i)))
	check("with something for the climb", treasure.size() >= 2, str(treasure.size()))
	main._change_floor(6, TOWER)
	check("nothing lies above it", where() == [5, TOWER])
	check("a hole drops one floor", main.floor_beneath() == [4, TOWER])
	main._fall_to_floor_below()
	await process_frame
	check("and so does falling", where() == [4, TOWER])
	main.take_stairs(C.STAIRS_UP)
	await process_frame
	check("the stairs back lead down", where() == [3, TOWER] and under_player() == C.STAIRS)
	main.take_stairs(C.STAIRS_UP)
	main.take_stairs(C.STAIRS_UP)
	await process_frame
	check("the first floor has nothing beneath", where() == [1, TOWER] and FallenItems.floor_below(main) == "")
	main._fall_to_floor_below()
	check("so nobody falls out of it", where() == [1, TOWER])
	main.take_stairs(C.STAIRS_UP)
	await process_frame
	check("and out at its entrance", where() == [0, 0] and main._world_player_pos == site and under_player() == C.STAIRS)
	main._change_floor(5, TOWER)
	main.take_stairs(C.STAIRS_GOLD)
	await process_frame
	check("the top has a way out as well", where() == [0, 0] and main._world_player_pos == site)

	# --- it is a detour and nothing more
	check("it is not one of the five", not campaign.DOMAINS.has(TOWER) and campaign.cores.is_empty())
	check("no way home stands open in it", not Vector2i(campaign.CORE_FLOOR, campaign.VILLAGE_FLOOR).y <= MapDefinitions.TOWER_TOP)
	var leaked = []
	for branch in EnemyDatabase.SPAWN_TABLES:
		for level in range(1, 14):
			for kind in EnemyDatabase.get_enemy_definitions(level, branch): if Trial.KINDS.has(kind.id): leaked.append(kind.id)
	check("its monsters are found nowhere else", leaked.is_empty(), str(leaked))
	check("each floor adds to the one below", range(1, 6).map(func(f): return EnemyDatabase.get_enemy_definitions(f, TOWER).size()) == [4, 8, 12, 16, 16])
	check("every one of them is explained", Trial.KINDS.keys().all(func(id): return Trial.ABOUT.has(id) and Trial.GLYPHS.has(id) and AsciiArtGenerator.GLYPHS.has(Trial.GLYPHS[id])))
	main._change_floor(0, 0, true, false, main._starting_village_pos)
	campaign.show_journal()
	var words = " ".join(campaign.modal.find_children("*", "Label", true, false).map(func(l): return l.text))
	check("the journal calls it a detour", "寄り道" in words and "登らなくても" in words)
	campaign.close_journal()
	campaign.travel(TOWER)
	await process_frame
	check("once visited, it can be set out for", where() == [1, TOWER])

	# --- a hole in the open country never leads up
	main._change_floor(0, 0, true, false, site)
	check("a hole outside opens into a real dungeon", main.floor_beneath()[1] != TOWER)

	# --- a save from before there was a tower
	main._world_map_data[site.x][site.y] = MapDefinitions.WorldCell.GRASS
	main._change_floor(0, 0, true, false, main._starting_village_pos)
	main._dungeon_sites.erase(TOWER)
	var five = main._dungeon_sites.duplicate()
	var saver = root.get_node("SaveManager")
	saver.save_game(player, main, SAVE)
	await main._load_game(SAVE)
	for i in 3: await process_frame
	player = main.player
	var added = main._dungeon_sites.get(TOWER, Vector2i(-1, -1))
	check("an older save gets a tower", added.x >= 0 and main._world_map_data[added.x][added.y] == MapDefinitions.WorldCell.DUNGEON and five.keys().all(func(b): return main._dungeon_sites[b] == five[b]))
	check("on ground nobody has seen", added != site and not main._floor_caches.has("local_overworld_%d_%d" % [added.x, added.y]))
	main._change_floor(0, 0, false, false, added)
	await process_frame
	check("where its stairs are", count(C.STAIRS) == 1)

	# --- splitting mochi
	hall()
	var foe = meet(Trial.MOCHI, HERE + Vector2i(1, 0))
	var worth = foe.exp_reward
	foe.take_damage(6, player)
	check("a wounded mochi splits", foes(Trial.MOCHI).size() == 2 and foes().map(func(e): return e.hp) == [10, 10], str(foes().map(func(e): return e.hp)))
	check("and is worth no more for it", foes().map(func(e): return e.exp_reward) == [worth / 2, worth / 2])
	for i in 6:
		for piece in foes(Trial.MOCHI):
			if piece.hp > 1: piece.take_damage(1, player)
	check("four pieces at most", foes(Trial.MOCHI).size() == 4, str(foes().size()))
	hall()
	foe = meet(Trial.MOCHI, HERE + Vector2i(1, 0))
	foe.take_damage(99, player)
	check("one great blow leaves none", foes().is_empty())

	# --- mirror walker
	hall()
	foe = meet(Trial.MIRROR, HERE + Vector2i(4, 0))
	await turn(foe)
	check("it stands while you do", cell(foe) == HERE + Vector2i(4, 0))
	player.position += Vector2(32, 0)
	player.last_action_id = "move"
	player.gaze = Vector2i(1, 0)
	await turn(foe)
	await settle()
	check("and steps the other way when you step", cell(foe) == HERE + Vector2i(3, 0), str(cell(foe) - HERE))
	var hp = player.hp
	player.position += Vector2(32, 0)
	foe.hit_rate = 9.0
	await turn(foe)
	check("next to you it strikes", player.hp < hp and cell(foe) == HERE + Vector2i(3, 0))

	# --- ash returner
	hall()
	foe = meet(Trial.ASHEN, HERE + Vector2i(2, 0))
	worth = foe.exp_reward
	var before = player.exp
	player.exp_to_next_level = 1 << 30
	foe.take_damage(99, player)
	check("it leaves ashes, not a body", foes(Trial.ASHES).size() == 1 and foes(Trial.ASHEN).is_empty() and player.exp == before)
	for i in Trial.RETURNS_AFTER: await turn(foes(Trial.ASHES)[0])
	check("and rises from them", foes(Trial.ASHES).is_empty() and foes(Trial.ASHEN).size() == 1 and foes(Trial.ASHEN)[0].hp == 13, str(foes().map(func(e): return [e.enemy_id, e.hp])))
	foes(Trial.ASHEN)[0].take_damage(99, player)
	foes(Trial.ASHES)[0].take_damage(5, player)
	check("ashes once scattered stay so, and only then it counts", foes().is_empty() and player.exp == before + worth, "%d" % (player.exp - before))
	foe = meet(Trial.ASHEN, HERE + Vector2i(2, 0))
	foe.take_damage(99, player, ["water"])
	check("wet ashes do not rise", foes().is_empty())
	foe = meet(Trial.ASHEN, HERE + Vector2i(2, 0))
	foe.warden["returns"] = Trial.RETURNS
	foe.take_damage(99, player)
	check("nor does it rise a third time", foes().is_empty())

	# --- hook puller
	hall()
	foe = meet(Trial.HOOK, HERE + Vector2i(5, 0))
	check("it shows the line first", await turn(foe) and foe.warden.aim.size() == 5 and cell(player) == HERE)
	await turn(foe)
	await settle()
	check("then reels in whoever is on it", cell(player) == HERE + Vector2i(4, 0), str(cell(player) - HERE))
	hall()
	foe = meet(Trial.HOOK, HERE + Vector2i(5, 0))
	await turn(foe)
	var other = meet("goblin", HERE + Vector2i(2, 0))
	await turn(foe)
	await settle()
	check("someone in between is caught instead", cell(player) == HERE and cell(other) == HERE + Vector2i(4, 0))
	hall()
	foe = meet(Trial.HOOK, HERE + Vector2i(5, 0))
	await turn(foe)
	player.position += Vector2(0, 32)
	hp = player.hp
	await turn(foe)
	check("beside the line one is safe", cell(player) == HERE + Vector2i(0, 1) and player.hp == hp)

	# --- counting oni
	hall()
	foe = meet(Trial.COUNTER, HERE + Vector2i(2, 0))
	other = meet("goblin", HERE + Vector2i(4, 0))
	var acts = []
	for i in 6: acts.append(await turn(foe))
	check("it counts down as it comes", foe.warden.count == 1 and acts == [false, false, false, false, true, true], "%s %s" % [foe.warden, acts])
	check("and shows what it will hit", foe.warden.aim.has(HERE) and foe.warden.aim.has(cell(other)))
	foe.take_damage(1, player)
	check("a wound sets it back", foe.warden.count == 2)
	hp = player.hp
	var goblin_hp = other.hp
	await turn(foe)
	await turn(foe)
	check("at nought it blasts friend and foe", player.hp < hp and other.hp < goblin_hp and foe.warden.count == Trial.COUNT)
	foe.warden.count = 2
	foe.warden["aim"] = [HERE]
	foe.take_damage(1, player)
	check("set back far enough, the marks go", not foe.warden.has("aim"))

	# --- one it has wounded outlives it, and then dies of something else
	other = meet("goblin", HERE + Vector2i(2, 2))
	other.take_damage(1, foe)
	foe.free()
	before = player.exp
	other.take_damage(999)
	check("a foe whose attacker is gone still falls", other.is_queued_for_deletion() and player.exp > before)

	# --- shield hand
	hall()
	foe = meet(Trial.SHIELD, HERE + Vector2i(4, 0))
	other = meet("goblin", HERE + Vector2i(2, 0))
	hp = foe.hp
	goblin_hp = other.hp
	other.take_damage(10, player)
	check("it takes half of what its fellow gets", other.hp == goblin_hp and hp - foe.hp == 5, str(hp - foe.hp))
	check("and a line shows it", Trial.covered_by(main, foe) == [other])
	other.take_damage(3)
	check("not poison and the like", other.hp == goblin_hp - 3)
	foe.position += Vector2(64, 0)
	other.take_damage(5, player)
	check("pushed away it cannot", other.hp == goblin_hp - 8)
	var far = cell(foe)
	await turn(foe)
	await settle()
	check("and comes back to its fellow", cell(foe) == far - Vector2i(1, 0), str(cell(foe) - far))

	# --- tide caller
	hall()
	foe = meet(Trial.TIDE, HERE + Vector2i(5, 0))
	await turn(foe)
	await turn(foe)
	check("it floods the ground about it", main.terrain_features.is_shallow(HERE + Vector2i(4, 1)) and not main.terrain_features.is_shallow(HERE))
	check("and something comes out of the water", foes().size() == 2 and foes().any(func(e): return e.enemy_id in Trial.CALLED))
	for i in 40: await turn(foe)
	check("three times and no more", foes().size() == 4, str(foes().size()))

	# --- path weaver
	hall()
	foe = meet(Trial.WEAVER, HERE + Vector2i(4, 0))
	await turn(foe)
	await settle()
	check("wood grows where it has walked", main._map_data[HERE.x + 4][HERE.y] == C.WOOD_WALL and cell(foe) == HERE + Vector2i(3, 0))
	for i in 30:
		player.hp = player.max_hp
		await turn(foe)
	await settle()
	check("five at a time", foe.warden.trees.size() <= Trial.TREES and count(C.WOOD_WALL) == foe.warden.trees.size(), "%d %d" % [foe.warden.trees.size(), count(C.WOOD_WALL)])
	check("it circles its prey", Trial._gap(cell(foe), HERE) == 1)
	# In the middle of it all, a save.
	saver.save_game(player, main, SAVE)
	var state = str(foe.warden)
	await main._load_game(SAVE)
	for i in 3: await process_frame
	player = main.player
	foe = foes(Trial.WEAVER)[0]
	check("a save keeps what it was up to", str(foe.warden) == state)
	foe.take_damage(999, player)
	check("with it the wood withers", count(C.WOOD_WALL) == 0)

	# --- through the real order of turns, all of them at once
	hall()
	player.max_hp = 9999
	player.hp = 9999
	var i = 0
	for id in Trial.pool(5):
		meet(id, HERE + Vector2i(-6 + i % 8 * 2, 5 - i % 3 + i / 8 * 4))
		i += 1
	for n in 25:
		player.status_effects.clear()
		main._current_game_state = 0
		await main._end_player_turn(-1, "wait")
	check("all of them together play on", is_instance_valid(player) and main._current_game_state == 0)

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	main.queue_free()
	await process_frame
	print("FAILURES: ", fails)
	quit(1 if fails else 0)
