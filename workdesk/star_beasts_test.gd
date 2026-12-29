extends SceneTree

# The eight monsters on trial out of the star surveyors' world (StarBeasts):
# each has one way of its own, shown beforehand, and one answer to it.

const Trial = preload("res://actors/enemy/trial_monsters.gd")
const SAVE = "user://star_beasts_test.cfg"
const C = MapDefinitions.CellType
const TOWER = MapDefinitions.TOWER
const HERE = Vector2i(20, 20)

var fails := 0
var main
var campaign
var player
var Beasts

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func cell(node) -> Vector2i: return main.tile_map.local_to_map(node.position)
func foes(id := "") -> Array:
	return get_nodes_in_group("enemies").filter(func(e): return is_instance_valid(e) and not e.is_queued_for_deletion() and (id == "" or e.enemy_id == id))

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
		main._explored_tiles[x][y] = false
	stand(HERE)
	player.max_hp = 500
	player.hp = 500
	player.status_effects.clear()
	main._setup_pathfinding()
	main._calculate_fov()

func stand(at: Vector2i): player.position = Vector2(at) * 32

func meet(id: String, at: Vector2i):
	var foe = campaign._spawn(id, at)
	Trial._wake(foe, main)
	foe.hit_rate = 9.0
	main._calculate_fov()
	return foe

func turn(foe): return await Trial.act(foe, main)
func settle(): for i in 40: await process_frame
func known() -> int:
	var n = 0
	for column in main._explored_tiles: n += column.count(true)
	return n

func run():
	seed(7)
	preload("res://actors/enemy/foe_strength.gd").on = false
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 8: await process_frame
	main.set_process(false)
	main._is_on_world_map = false
	player = main.player
	campaign = main.campaign
	player.exp_to_next_level = 1 << 40 # no choices to make on the way
	Beasts = Trial.StarBeasts
	preload("res://actors/enemy/epithets.gd").chance = 0.0
	var log_ui = root.get_node("LogUI")

	# --- each is on its floor from the first visit
	for level in range(1, 5):
		main._change_floor(level, TOWER)
		await process_frame
		var there = foes().map(func(e): return e.enemy_id)
		check("floor %d has all that is new to it" % level, Trial.newcomers(level).all(func(id): return id in there), str(there))
	var eight = [Trial.CHART, Trial.SHOOTING, Trial.COMPASS, Trial.TWIN, Trial.FALLING, Trial.NAMER, Trial.SURVEYOR, Trial.HEAVY]
	check("all eight are placed somewhere", eight.all(func(id): return id in Trial.pool(5)))
	var shapes = Trial.GLYPHS.values()
	check("no two look the same", range(shapes.size()).all(func(i): return shapes.count(shapes[i]) == 1 and AsciiArtGenerator.GLYPHS.values().count(AsciiArtGenerator.GLYPHS[shapes[i]]) == 1))
	var font: Font = load(ProjectSettings.get_setting("gui/theme/custom_font"))
	var missing = {}
	for id in eight: for letter in str(Trial.KINDS[id].name) + str(Trial.ABOUT[id]) + "右回り左回りめり込みあと目を回している地図を食べた名": if not font.has_char(letter.unicode_at(0)): missing[letter] = true
	check("the font has every letter", missing.is_empty(), str(missing.keys()))

	# --- chart eater
	hall()
	for x in range(6, 44): for y in range(6, 44): main._explored_tiles[x][y] = true
	var foe = meet(Trial.CHART, HERE + Vector2i(1, 0))
	var before = known()
	await turn(foe)
	check("its bite takes a piece of the map", known() == before - Beasts.BITE and foe.warden.eaten.size() == Beasts.BITE, "%d %d" % [before, known()])
	check("but not what is in sight", foe.warden.eaten.all(func(at): return not main._visible_tiles[at.x][at.y]))
	await turn(foe)
	await settle()
	check("and it makes off with it", Trial._gap(cell(foe), HERE) == 2, str(cell(foe) - HERE))
	foe.take_damage(999, player)
	check("felled, it gives everything back", known() == before)

	# --- shooting star
	hall()
	foe = meet(Trial.SHOOTING, HERE + Vector2i(3, 0))
	var hp = player.hp
	await turn(foe)
	await settle()
	var way = foe.warden.way
	check("it goes two steps at a time, away", Trial._gap(cell(foe), HERE + Vector2i(3, 0)) == 2 and Trial._gap(cell(foe), HERE) > 3, str(cell(foe) - HERE))
	var at = cell(foe)
	await turn(foe)
	await settle()
	check("and straight on", cell(foe) == at + way * 2, str([cell(foe) - at, way]))
	stand(cell(foe) + way)
	at = cell(foe)
	await turn(foe)
	check("it runs into whoever stands in its way", cell(foe) == at and foe.warden.dazed == Beasts.DAZED)
	await turn(foe)
	check("and is dazed", cell(foe) == at and foe.warden.dazed == Beasts.DAZED - 1)
	check("it harms nobody", player.hp == hp)
	foe.take_damage(999, player)
	check("caught, it leaves something sweet", get_nodes_in_group("items").any(func(i): return "gummy" in i.item_data.id))
	hall()
	foe = meet(Trial.SHOOTING, HERE + Vector2i(3, 0))
	for i in Beasts.SHINES_FOR + 1:
		if is_instance_valid(foe) and not foe.is_queued_for_deletion(): await turn(foe)
	check("left alone, it is soon gone", foes().is_empty())
	foe = campaign._spawn(Trial.SHOOTING, HERE + Vector2i(3, 0))
	await turn(foe)
	check("one that has not noticed you stays", cell(foe) == HERE + Vector2i(3, 0) and foe.warden.is_empty())

	# --- mad compass
	hall()
	foe = meet(Trial.COMPASS, HERE + Vector2i(3, 0))
	await turn(foe)
	check("its needle starts on the far side", Beasts.RING[foe.warden.needle] == Vector2i(1, 0) and foe.warden.aim.has(HERE + Vector2i(4, 0)))
	hp = player.hp
	for i in 4: await turn(foe)
	check("a turn, an eighth", Beasts.RING[foe.warden.needle] == Vector2i(-1, 0) and foe.warden.aim.has(HERE) and player.hp == hp)
	await turn(foe)
	check("what it points at burns the turn after", player.hp < hp)
	var needle = foe.warden.needle
	foe.take_damage(1, player)
	await turn(foe)
	check("a wound turns it round", foe.warden.needle == posmod(needle - 1, 8))
	hall()
	foe = meet(Trial.COMPASS, HERE + Vector2i(1, 0))
	hp = player.hp
	for i in 12:
		foe.hp = foe.max_hp
		await turn(foe)
		foe.take_damage(1, player)
	check("struck again and again it never comes round", player.hp == hp)
	hall()
	foe = meet(Trial.COMPASS, HERE + Vector2i(3, 0))
	var other = meet("goblin", HERE + Vector2i(5, 0))
	hp = other.hp
	await turn(foe)
	await turn(foe)
	check("it asks nobody whose friend they are", other.hp < hp)
	check("and never leaves its place", cell(foe) == HERE + Vector2i(3, 0))

	# --- twin stars
	hall()
	foe = meet(Trial.TWIN, HERE + Vector2i(4, 0))
	await turn(foe)
	check("they come in two", foes(Trial.TWIN).size() == 2)
	other = Beasts.twin_of(foe, main)
	check("and know each other", other != null and Beasts.twin_of(other, main) == foe)
	foe.position = Vector2(HERE + Vector2i(2, 0)) * 32
	other.position = Vector2(HERE - Vector2i(2, 0)) * 32
	foe.warden.erase("aim")
	foe.warden["rest"] = 0
	hp = player.hp
	await turn(foe)
	check("the thread is shown first", foe.warden.aim.has(HERE) and player.hp == hp)
	await turn(other)
	check("while the other holds its end", cell(other) == HERE - Vector2i(2, 0))
	await turn(foe)
	check("then it burns whoever is on it", player.hp < hp and other.hp == other.max_hp)
	foe.warden["rest"] = 0
	await turn(foe)
	hp = player.hp
	stand(HERE + Vector2i(0, 1))
	await turn(foe)
	check("a step aside is enough", player.hp == hp)
	foe.warden["rest"] = 0
	main._map_data[HERE.x][HERE.y] = C.WALL
	await turn(foe)
	check("a wall between them cuts it", not foe.warden.has("aim"))
	other.take_damage(999, player)
	check("one alone is a monster like any other", not await turn(foe) and Beasts.twin_of(foe, main) == null)

	# --- falling star
	hall()
	foe = meet(Trial.FALLING, HERE + Vector2i(4, 0))
	hp = player.hp
	await turn(foe)
	check("it shows where it will come down", foe.warden.aim.size() == 9 and foe.warden.landing == HERE and player.hp == hp)
	stand(HERE + Vector2i(0, 2))
	await turn(foe)
	await settle()
	check("there it falls, and is stuck", cell(foe) == HERE and player.hp == hp and foe.warden.stuck == Beasts.STUCK, str(cell(foe) - HERE))
	var its = foe.hp
	foe.take_damage(5, player)
	check("wounds count double while it is", foe.hp == its - 10)
	for i in Beasts.STUCK: check("it cannot move (%d)" % (i + 1), await turn(foe) and cell(foe) == HERE)
	its = foe.hp
	foe.take_damage(5, player)
	check("then it is up again", foe.hp == its - 5 and not foe.warden.has("aim"))
	hall()
	foe = meet(Trial.FALLING, HERE + Vector2i(4, 0))
	hp = player.hp
	await turn(foe)
	await turn(foe)
	await settle()
	check("whoever stays is hit, and it lands beside", player.hp < hp and Trial._gap(cell(foe), HERE) == 1)

	# --- name eater
	hall()
	player.base_known_skills.assign(["heal", "fireball", "blink"].filter(func(id): return not SkillDatabase.get_skill_by_id(id).is_empty()))
	player._update_known_skills()
	var had = player.skills_on_keys().filter(func(id): return id != "")
	foe = meet(Trial.NAMER, HERE + Vector2i(1, 0))
	var strength = foe.attack_power
	await turn(foe)
	var gone = Beasts.eaten_names(main)
	check("its bite takes the name of a skill", gone.size() == 1 and gone[0] in had and foe.attack_power == strength + Beasts.NAME_FEEDS, str(gone))
	var bar = root.get_node("PlayerUi").skill_bar_container.get_children()
	check("the key goes blank", bar[player.shortcuts.find(gone[0])].get_node("SkillName").text == "＿＿")
	player.mp = player.max_mp
	var lines = log_ui.log_history.size()
	player.use_skill(gone[0])
	check("and the skill cannot be used", player.mp == player.max_mp and "名喰いに食べられている" in str(log_ui.log_history.slice(lines)), str(log_ui.log_history.slice(lines)))
	for i in 6:
		player.hp = player.max_hp
		await turn(foe)
	check("three names at most, and never the same twice", Beasts.eaten_names(main).size() == mini(Beasts.NAMES, had.size()) and range(had.size()).all(func(i): return Beasts.eaten_names(main).count(had[i]) <= 1), str(Beasts.eaten_names(main)))
	foe.take_damage(999, player)
	await process_frame
	check("felled, it gives them all back", Beasts.eaten_names(main).is_empty() and bar.all(func(slot): return slot.get_node("SkillName").text != "＿＿"))

	# --- lost surveyor
	hall()
	foe = meet(Trial.SURVEYOR, HERE + Vector2i(4, 0))
	for i in 12:
		if foe.warden.has("aim"): break
		await turn(foe)
		await settle()
	hp = player.hp
	check("three stakes, and you between them", foe.warden.stakes.size() == 3 and foe.warden.aim.has(HERE) and player.hp == hp, str(foe.warden))
	await turn(foe)
	check("the ground inside burns", player.hp < hp and foe.warden.stakes.is_empty() and not foe.warden.has("aim"))
	foe.warden["rest"] = 0
	for i in 12:
		if foe.warden.has("aim"): break
		await turn(foe)
		await settle()
	hp = player.hp
	stand(foe.warden.stakes[1])
	await turn(foe)
	check("stepped on, a stake is out and the lines are gone", player.hp == hp and foe.warden.stakes.size() < 3 and not foe.warden.has("aim"))
	stand(HERE)
	main._calculate_fov()
	before = known()
	foe.take_damage(999, player)
	check("what it measured stays on your map", known() > before)

	# --- heavy star
	hall()
	foe = meet(Trial.HEAVY, HERE + Vector2i(3, 0))
	other = meet("goblin", HERE + Vector2i(3, 3))
	for i in 4:
		if foe.warden.has("aim"): break
		foe.position = Vector2(HERE + Vector2i(3, 0)) * 32
		await turn(foe)
	check("the circle is shown first", foe.warden.has("aim") and foe.warden.aim.has(HERE) and foe.warden.aim.has(cell(other)))
	hp = player.hp
	its = other.hp
	foe.position = Vector2(HERE + Vector2i(3, 0)) * 32
	await turn(foe)
	await settle()
	check("then everybody in it is drawn in and crushed", Trial._gap(cell(player), cell(foe)) == 1 and Trial._gap(cell(other), cell(foe)) == 1 and player.hp < hp and other.hp < its, "%s %s" % [cell(player) - cell(foe), cell(other) - cell(foe)])
	hall()
	foe = meet(Trial.HEAVY, HERE + Vector2i(4, 0))
	foe.warden["wait"] = 1
	await turn(foe)
	hp = player.hp
	await turn(foe)
	check("outside it one is safe", cell(player) == HERE and player.hp == hp)

	# --- what is left of them
	hall()
	var corpses = main.corpse_manager.corpses.size()
	for id in [Trial.SHOOTING, Trial.COMPASS, Trial.FALLING, Trial.HEAVY]: meet(id, HERE + Vector2i(3, 3)).take_damage(9999, player)
	check("stars leave no body", main.corpse_manager.corpses.size() == corpses)
	meet(Trial.NAMER, HERE + Vector2i(3, 3)).take_damage(9999, player)
	check("beasts do", main.corpse_manager.corpses.size() == corpses + 1)

	# --- in the middle of it all, a save
	hall()
	foe = meet(Trial.CHART, HERE + Vector2i(1, 0))
	for x in range(6, 44): for y in range(6, 44): main._explored_tiles[x][y] = true
	await turn(foe)
	var twins = meet(Trial.TWIN, HERE + Vector2i(0, 4))
	await turn(twins)
	var states = [foe.warden.duplicate(true), twins.warden.duplicate(true)]
	var saver = root.get_node("SaveManager")
	saver.save_game(player, main, SAVE)
	await main._load_game(SAVE)
	for i in 3: await process_frame
	player = main.player
	check("a save keeps the eaten map and the pair", foes(Trial.CHART)[0].warden == states[0] and foes(Trial.TWIN).any(func(t): return t.warden == states[1]) and foes(Trial.TWIN).all(func(t): return Beasts.twin_of(t, main) != null))

	# --- through the real order of turns, all eight at once
	hall()
	player.max_hp = 99999
	player.hp = 99999
	for i in eight.size(): meet(eight[i], HERE + Vector2i(-7 + i * 2, 5 - i % 3))
	for n in 20:
		player.status_effects.clear()
		main._current_game_state = 0
		await main._end_player_turn(-1, "wait")
	check("all of them together play on", is_instance_valid(player) and main._current_game_state == 0)

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	main.queue_free()
	await process_frame
	print("FAILURES: ", fails)
	quit(1 if fails else 0)
