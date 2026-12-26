extends SceneTree

# The turnback statue only moves while nobody looks at it; the mimic passes for
# an item until it is touched or hit, and leaves the real thing behind.

const T = 32
const Mimic = preload("res://actors/enemy/mimic.gd")
const Statue = preload("res://actors/enemy/turnback_statue.gd")
var C = MapDefinitions.CellType
var fails := 0
var main
var home := Vector2i(30, 30)

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func cell(node) -> Vector2i: return main.tile_map.local_to_map(node.position)

func stand(at: Vector2i):
	main.player.position = Vector2(at) * T
	main._calculate_fov()

func arena():
	for n in get_nodes_in_group("items") + get_nodes_in_group("enemies") + get_nodes_in_group("npcs"): n.free()
	for x in range(15, 46):
		for y in range(15, 46): main._map_data[x][y] = C.FLOOR
	main._traps.clear()
	main.terrain_features.clear_all() # in shallows even a sure blow may miss
	main._setup_pathfinding()
	main.player.hp = main.player.max_hp
	main.player.status_effects.clear()
	main.player.gaze = Vector2i.ZERO
	stand(home)

func statue(at: Vector2i):
	var e = load("res://actors/enemy/enemy.tscn").instantiate()
	e.apply_definition(EnemyDatabase.get_enemy_def(Statue.ID))
	e.position = Vector2(at) * T
	e.hit_rate = 1.0
	e.noticed_player = true
	e.add_to_group("enemies")
	e.add_to_group("entities")
	main.add_child(e)
	return e

func turn(): await main._end_player_turn(main._floor_epoch, "test")

# A step and the turn it takes.
func step(way: Vector2):
	await main._try_move_character(main.player, way)
	await create_timer(0.2).timeout
	await main._end_player_turn(main._floor_epoch, "move")

func looks(e) -> PackedByteArray: return e.get_node("Sprite2D").texture.get_image().get_data()

func run():
	seed(7)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	main.set_process(false)
	main._change_floor(3, 0)
	for i in 3: await process_frame
	main.player.max_hp = 500
	await statue_checks()
	await mimic_checks()
	print("UNIQUE_ENEMIES_TEST ", "passed" if fails == 0 else "FAILED %d" % fails)
	quit(1 if fails else 0)

func statue_checks():
	var ids = func(f, b): return EnemyDatabase.get_enemy_definitions(f, b).map(func(d): return d.id)
	check("statues stand in the stone dungeon from floor 3", Statue.ID in ids.call(3, 0) and not Statue.ID in ids.call(2, 0) and not Statue.ID in ids.call(3, 10))
	var p = main.player
	arena()
	var s = statue(home + Vector2i(5, 0))
	var shut = looks(s)
	p.gaze = Vector2i.RIGHT
	await turn()
	check("watched from the front it stays put", cell(s) == home + Vector2i(5, 0) and not s.eyes_open, str(cell(s)))
	p.gaze = Vector2i.UP
	await turn()
	check("out of the corner of the eye is enough", cell(s) == home + Vector2i(5, 0), str(cell(s)))
	p.gaze = Vector2i.ZERO
	await turn()
	check("looking all round holds it too", cell(s) == home + Vector2i(5, 0), str(cell(s)))
	p.gaze = Vector2i.LEFT
	await turn()
	check("behind your back it comes two tiles", cell(s) == home + Vector2i(3, 0), str(cell(s)))
	check("and its eyes are open", s.eyes_open and looks(s) != shut)
	check("the list says so", Conditions.of_creature(s, main).any(func(c): return c.id == "unwatched"))
	p.hp = p.max_hp
	await turn()
	check("it stops beside you without striking", cell(s) == home + Vector2i(1, 0) and p.hp == p.max_hp, "%s hp %d" % [cell(s), p.hp])
	await turn()
	check("then it strikes", p.hp < p.max_hp and cell(s) == home + Vector2i(1, 0), "hp %d" % p.hp)
	p.hp = p.max_hp
	await main._handle_attack(p, s)
	check("hitting it means facing it", p.gaze == Vector2i(1, 0), str(p.gaze))
	await turn()
	check("so it cannot hit back", p.hp == p.max_hp and not s.eyes_open and looks(s) == shut)

	arena()
	s = statue(home + Vector2i(4, 0))
	await main._try_move_character(p, Vector2.LEFT)
	await create_timer(0.2).timeout
	await turn()
	check("walking away turns your back", p.gaze == Vector2i.LEFT and cell(s) == home + Vector2i(2, 0), str(cell(s)))
	await main._try_move_character(p, Vector2.UP)
	await create_timer(0.2).timeout
	await turn()
	check("edging away sideways keeps it still", cell(s) == home + Vector2i(2, 0) and not s.eyes_open, str(cell(s)))
	for i in 2:
		await main._try_move_character(p, Vector2.UP)
		await create_timer(0.2).timeout
		await turn()
	check("until it is at your back", cell(s) != home + Vector2i(2, 0) and s.eyes_open, str(cell(s)))

	# Walking away from it: a tile and a blow in one turn.
	arena()
	s = statue(home + Vector2i(1, 0))
	await step(Vector2.LEFT)
	check("who walks away is caught and struck at once", cell(s) == home and p.hp < p.max_hp, "%s %d" % [cell(s), p.hp])
	var after = p.hp
	await step(Vector2.LEFT)
	check("and again with every further step", cell(s) == home + Vector2i.LEFT and p.hp < after, "%s %d" % [cell(s), p.hp])
	after = p.hp
	p.gaze = Vector2i.ZERO
	await main._end_player_turn(main._floor_epoch, "wait")
	check("turning round stops it", p.hp == after and not s.eyes_open)
	arena()
	s = statue(home + Vector2i(2, 0))
	await step(Vector2.LEFT)
	check("two tiles to go leave no time for a blow", cell(s) == home + Vector2i(0, 0) and p.hp == p.max_hp, "%s %d" % [cell(s), p.hp])
	arena()
	s = statue(home + Vector2i(2, 0))
	p.gaze = Vector2i.LEFT
	await main._end_player_turn(main._floor_epoch, "attack")
	check("nor does it when you are busy elsewhere instead of leaving", cell(s) == home + Vector2i(1, 0) and p.hp == p.max_hp, "%s %d" % [cell(s), p.hp])
	arena()
	s = statue(home + Vector2i(1, 0))
	p.last_action_id = "move"
	p.gaze = Vector2i.LEFT
	check("a step away from it is fleeing", Statue.is_fleeing(s, main))
	p.gaze = Vector2i.RIGHT
	check("a step towards it is not", not Statue.is_fleeing(s, main))
	p.gaze = Vector2i.UP
	check("nor is one sideways", not Statue.is_fleeing(s, main))
	p.gaze = Vector2i.LEFT
	p.last_action_id = "ranged_attack"
	check("nor a shot the other way", not Statue.is_fleeing(s, main))

	arena()
	s = statue(home + Vector2i(4, 0))
	p.gaze = Vector2i.RIGHT
	p.status_effects["sleep"] = {"duration": 5}
	await turn()
	check("a sleeper watches nothing", cell(s) != home + Vector2i(4, 0), str(cell(s)))
	p.status_effects.clear()

	# Round a corner: it hurries while unseen and freezes when it comes into view.
	arena()
	for y in range(15, 46): if y != 24: main._map_data[33][y] = C.WALL
	main._setup_pathfinding()
	stand(home)
	s = statue(Vector2i(36, 30))
	p.gaze = Vector2i.RIGHT
	check("a wall hides it", not main._can_player_recognize_entity(s))
	await turn()
	check("out of sight it moves whichever way you face", cell(s) != Vector2i(36, 30), str(cell(s)))
	for i in 5: await turn()
	var at = cell(s)
	await turn()
	check("in view it has frozen", main._can_player_recognize_entity(s) and cell(s) == at and not s.eyes_open and Statue.is_watched(s, main), "%s" % at)

	arena()
	s = statue(home + Vector2i(1, 0))
	s.noticed_player = false
	for x in range(32, 34): main._map_data[x][30] = C.PIT
	main._setup_pathfinding()
	check("it can be shoved", TerrainTactics.shove_resistance(main, s) == "", TerrainTactics.shove_resistance(main, s))
	await TerrainTactics.shove(main, Vector2i.RIGHT)
	await process_frame
	check("into a pit", not is_instance_valid(s) or s.is_queued_for_deletion())

	arena()
	s = statue(home + Vector2i(12, 0))
	s.noticed_player = false
	for i in 3: await turn()
	check("one that never saw you stands still", cell(s) == home + Vector2i(12, 0), str(cell(s)))

func mimic_checks():
	var p = main.player
	var font: Font = load(ProjectSettings.get_setting("gui/theme/custom_font"))
	var names = ItemDatabase.get_all_items().map(func(i): return i.name)
	var bad = []
	for i in ItemDatabase.get_all_items():
		var fake = Mimic.false_name(i)
		var off = 0
		for k in mini(fake.length(), i.name.length()): if fake[k] != i.name[k]: off += 1
		if fake.length() != i.name.length() or off != 1 or fake in names or "?" in fake: bad.append("%s>%s" % [i.name, fake])
		for ch in fake: if not font.has_char(ch.unicode_at(0)): bad.append("no glyph " + ch)
	check("every thing has a name that is one character off", bad.is_empty(), str(bad))

	arena()
	var there = home + Vector2i(4, 0)
	var potion = ItemDatabase.get_item_by_id("potion")
	var m = Mimic.spawn(main, there, potion)
	main._calculate_fov()
	check("it lies there in plain sight", m.visible)
	check("but nobody sees a foe", main._get_visible_enemies().is_empty() and main._get_visible_enemies_check().is_empty())
	check("it looks like the thing", looks(m) == ItemLooks.texture_of(potion).get_image().get_data())
	var ui = load("res://ui/entity_list_ui.tscn").instantiate()
	root.add_child(ui)
	ui.main_node = main
	ui.refresh_list()
	await process_frame
	var said = words(ui)
	check("the list calls it by the wrong name, as a thing", Mimic.false_name(potion) in said and not "品まね" in said and not "弱" in said, said)
	check("auto-explore falls for it", main._find_path_to_nearest_visible_item(home).back() == there)
	for i in 3: await turn()
	check("it waits", cell(m) == there and m.disguised and not m.noticed_player)
	stand(there + Vector2i.LEFT)
	check("shoving does not give it away", TerrainTactics.adjacent_shove_targets(main).is_empty())
	check("nor does the attack key", not await main._try_attack_adjacent_enemy())
	check("nor the warrior's instinct", p._count_adjacent_hostiles() == 0)
	m.hit_rate = 1.0
	p.hp = p.max_hp
	var used = await main._try_move_character(p, Vector2.RIGHT)
	check("reaching for it costs the turn", used and cell(p) == there + Vector2i.LEFT and not m.disguised and p.hp == p.max_hp)
	check("now it is a foe", main._get_visible_enemies() == [m] and looks(m) != ItemLooks.texture_of(potion).get_image().get_data())
	await turn()
	check("and it bites first", p.hp < p.max_hp)

	# Out of sight for long enough, it lies down again.
	stand(Vector2i(17, 17))
	for x in range(15, 46): main._map_data[x][24] = C.WALL
	main._setup_pathfinding()
	main._calculate_fov()
	for i in 14: await turn()
	check("left alone it goes back to being a thing", m.disguised and Mimic.prize(m) == potion, "noticed %s at %s" % [m.noticed_player, cell(m)])

	arena()
	m = Mimic.spawn(main, there, potion)
	main._calculate_fov()
	check("from afar it is an easy target", TerrainTactics.is_unaware(m))
	m.take_damage(3, p)
	check("being hit gives it away", not m.disguised and m.noticed_player and m.hp == m.max_hp - 3)
	m.exp_reward = 0 # no level-up choice to wait for
	m.take_damage(999, p)
	await process_frame
	var left = get_nodes_in_group("items").filter(func(n): return not n.is_queued_for_deletion())
	check("it leaves the real thing", left.size() == 1 and left[0].item_data.name == potion.name, str(left.size()))

	# Thrown things wake it whatever they are.
	arena()
	m = Mimic.spawn(main, there, potion)
	main._calculate_fov()
	var thrown = ItemDatabase.get_item_by_id("potion")
	main.target_manager.targeting_item = thrown
	await main._execute_throw(Vector2(there) * T)
	check("a thrown bottle wakes it", is_instance_valid(m) and not m.disguised)
	check("throwing turns you that way", p.gaze == there - home, str(p.gaze))

	# Saved, revisited and dropped down a hole.
	arena()
	m = Mimic.spawn(main, there, ItemDatabase.get_item_by_id("long_sword"))
	var saved = root.get_node("SaveManager")._serialize_enemy(m)
	m.free()
	main._deserialize_enemy(saved)
	m = get_nodes_in_group("enemies").back()
	check("a save keeps the disguise", m.disguised and Mimic.prize(m).id == "long_sword")
	for how in ["_save_current_floor_to_cache_with_key", "_save_current_floor_to_cache"]:
		if how.ends_with("key"): main.call(how, "mimic_test")
		else: main.call(how)
	for key in ["mimic_test", main._floor_key(main.current_floor, main._current_branch)]:
		check("a floor left behind keeps it (%s)" % key, main._floor_caches[key].enemies[0].mimic.get("disguised", false))
	main._load_floor_from_cache("mimic_test", false, true)
	await process_frame
	m = get_nodes_in_group("enemies").back()
	check("and shows it again", m.disguised and Mimic.prize(m).id == "long_sword" and looks(m) == ItemLooks.texture_of(Mimic.prize(m)).get_image().get_data())
	main._fallen_items.clear()
	main._map_data[there.x][there.y] = C.PIT
	main._resolve_forced_landing(m, there)
	check("down a hole the thing goes with it", main._fallen_items.values().any(func(l): return l.any(func(f): return f.item.id == "long_sword")))

	# Where they turn up.
	arena()
	main._rooms.assign([Rect2i(16, 16, 6, 6), Rect2i(24, 24, 6, 6), Rect2i(34, 34, 6, 6)])
	var found = {}
	for spot in [[1, 0], [6, 0], [3, 10], [3, 90], [3, 0], [2, 5]]:
		main.current_floor = spot[0]
		main._current_branch = spot[1]
		var n = 0
		for i in 200:
			Mimic.place(main)
			for e in get_nodes_in_group("enemies"):
				n += 1
				e.free()
		found[spot] = n
	check("never on the first floor, in villages, for beginners or at the end", found[[1, 0]] + found[[6, 0]] + found[[3, 10]] + found[[3, 90]] == 0, str(found))
	check("on about three floors in ten elsewhere", found[[3, 0]] in range(40, 81) and found[[2, 5]] in range(40, 81), str(found))
	ui.free()

func words(node: Node) -> String:
	var out = ""
	if node is Label or node is RichTextLabel: out += node.text + " "
	for c in node.get_children(): out += words(c)
	return out
