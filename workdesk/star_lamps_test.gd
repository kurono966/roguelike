extends SceneTree

# The five star lamps (world/star_lamps.gd): what each does, thrown, sent back
# from crystal floor, how they are aimed, filled, bought, and kept in a save.

const Lamps = preload("res://world/star_lamps.gd")
const Marks = preload("res://actors/lamp_marks.gd")
const Epithets = preload("res://actors/enemy/epithets.gd")
const Evolution = preload("res://actors/enemy/evolution.gd")
const Habits = preload("res://actors/enemy/habits.gd")
const Mimic = preload("res://actors/enemy/mimic.gd")
const HOME := Vector2i(20, 20)
var fails := 0
var main
var P
var L

func _initialize(): call_deferred("run")

func check(what: String, ok: bool, detail = ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok else " -> " + str(detail)))
	if not ok: fails += 1

func log_text() -> String: return root.get_node("LogUI").log_rich_label.get_parsed_text()
func said(words: String, since: int) -> bool: return log_text().substr(since).contains(words)
func cell(who) -> Vector2i: return main.tile_map.local_to_map(who.position)
func ground(at: Vector2i) -> int: return main._map_data[at.x][at.y]
func bag(): return P.equipment_component.bag_data

func arena():
	for group in ["enemies", "npcs", "items", "allies"]:
		for one in get_nodes_in_group(group): one.free()
	main.corpse_manager.clear_all()
	L.clear()
	for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT:
		main._map_data[x][y] = main.CellType.FLOOR if x > 2 and y > 2 and x < 47 and y < 47 else main.CellType.WALL
	for tiles in [main._traps, main._hazards, main._frozen_tiles]: tiles.clear()
	main.terrain_features.clear_all()
	main._setup_pathfinding()
	bag().clear()
	stand(HOME)

func fill(box: Rect2i, kind: int):
	for x in range(box.position.x, box.end.x): for y in range(box.position.y, box.end.y): main._map_data[x][y] = kind
	main._setup_pathfinding()
	stand(cell(P))

func stand(at: Vector2i):
	P.position = Vector2(at) * 32
	P.max_hp = 9000; P.hp = 9000
	P.status_effects.clear()
	main._current_game_state = main.TurnPhase.PLAYER_TURN
	main._is_processing_action = false
	main._calculate_fov()
	main._draw_map()

func foe(id: String, off: Vector2i, awake := true):
	var one = main.EnemyScene.instantiate()
	one.apply_definition(EnemyDatabase.get_enemy_def(id))
	one.position = Vector2(HOME + off) * 32
	one.hit_rate = 1.0
	one.noticed_player = awake
	one.add_to_group("enemies"); one.add_to_group("entities")
	main.add_child(one)
	main.visibility_manager.update_single_entity_visibility(one)
	return one

func lamp(which: String, grains := -1) -> BaseItem:
	var item = ItemDatabase.get_item_by_id("lamp_" + which)
	item.grid_position = Vector2i(-1, -1)
	if grains >= 0: item.effects.grains = grains
	bag().add_item(item)
	return item

func at_ease():
	for i in 60:
		if main._current_game_state == main.TurnPhase.PLAYER_TURN and not main._is_processing_action: return
		await process_frame

func shoot(item: BaseItem, off: Vector2i):
	main.aim_lamp(item)
	main.target_manager.point_at(HOME + off)
	await main._execute_skill(Vector2(HOME + off) * 32 + Vector2(16, 16))
	main.target_manager.cancel_targeting()
	await at_ease()

func throw(item: BaseItem, off: Vector2i):
	main.start_throw_targeting(item)
	await main._execute_throw(Vector2(HOME + off) * 32 + Vector2(16, 16))
	await at_ease()

func turn():
	P.hp = 9000; P.hunger = 100
	await main._end_player_turn(-1, "wait")

func press(code: int):
	for down in [true, false]:
		var key = InputEventKey.new()
		key.keycode = code; key.physical_keycode = code; key.pressed = down
		Input.parse_input_event(key)
		Input.flush_buffered_events()
	await process_frame

func run():
	seed(5)
	Epithets.chance = 0.0
	preload("res://actors/holding.gd").chance = 0.0
	root.get_node("GameState").set_class_stats(0)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main); current_scene = main
	for i in 12: await process_frame
	main.set_process(false)
	main._change_floor(3, 0)
	for i in 6: await process_frame
	P = main.player
	L = main.campaign.lamps
	var only = OS.get_environment("LAMP_PART") # one part by itself, to look into it
	for part in ["things", "aiming", "forgetting", "bridge", "triangle", "weight", "lure", "breaking", "crystal", "filling", "keeping"]:
		if only == "" or part in only.split(","): await call(part)
	print("failures=%d" % fails)
	print("STAR_LAMPS_TEST " + ("passed" if fails == 0 else "FAILED"))
	quit(1 if fails > 0 else 0)

# ---------------------------------------------------------------- the lamps as things

func things():
	arena()
	var full = {"forget": 4, "bridge": 5, "survey": 6, "weight": 5, "lure": 5}
	for which in Lamps.ORDER:
		var item = lamp(which)
		check("%s has its grains" % item.name, Lamps.is_lamp(item) and Lamps.kind(item) == which and item.charge_text() == "●".repeat(full[which]), item.charge_text())
	var one = lamp("bridge")
	one.effects.grains = 3
	check("pips tell what is left", one.charge_text() == "●●●○○")
	check("the database keeps its own whole", Lamps.grains(ItemDatabase.get_item_by_id("lamp_bridge")) == 5)
	check("a tooltip on the ground tells it as well", main._restore_line(one) == "\n残り：●●●○○", main._restore_line(one))
	var saved = main._deserialize_item(root.get_node("SaveManager")._serialize_item(one))
	check("and a save keeps it", Lamps.is_lamp(saved) and saved.charge_text() == "●●●○○")
	var found = 0
	for i in 1500: if Lamps.is_lamp(ItemDatabase.get_random_item(3)): found += 1
	check("in a chest they are about as seldom as other things", found > 25 and found < 120, found)
	for i in 30:
		var used = ItemDatabase.get_used_lamp()
		if Lamps.grains(used) < 1 or Lamps.grains(used) >= Lamps.full(used): check("a lamp somebody left is half used", false, used.charge_text())

# ---------------------------------------------------------------- aim

func aiming():
	arena()
	var item = lamp("lure")
	var orc = foe("red_orc", Vector2i(3, 0))
	P.mp = 2
	main.aim_lamp(item)
	var tm = main.target_manager
	check("aiming starts at the nearest foe", tm.is_active() and tm.keyboard_target_grid == HOME + Vector2i(3, 0))
	check("the cursor names the lamp and its grains", tm.range_label.text.contains("誘いの星灯 ●●●●●") and not tm.range_label.text.contains("消費"), tm.range_label.text)
	tm.point_at(HOME + Vector2i(7, 0))
	check("seven tiles are too far", L.why_not(item, HOME + Vector2i(7, 0)) == "射程が足りない！")
	var before = main.campaign.elapsed_turns
	await main._execute_skill(Vector2(HOME + Vector2i(7, 0)) * 32)
	check("which costs nothing", Lamps.grains(item) == 5 and main.campaign.elapsed_turns == before)
	tm.cancel_targeting()
	await shoot(item, Vector2i(5, 3))
	check("a shot takes a grain and a turn, no MP", Lamps.grains(item) == 4 and main.campaign.elapsed_turns == before + 1 and P.mp >= 2, [Lamps.grains(item), main.campaign.elapsed_turns - before, P.mp])
	# The quick key.
	arena()
	var a = lamp("lure"); var b = lamp("weight"); lamp("forget", 0)
	L.last = "weight"
	await press(KEY_U)
	check("U takes the lamp used last", tm.is_active() and tm.targeting_skill.lamp == b)
	tm.point_at(HOME + Vector2i(2, 2))
	await press(KEY_U)
	check("U again takes the next, on the same spot", tm.targeting_skill.lamp == a and tm.keyboard_target_grid == HOME + Vector2i(2, 2))
	await press(KEY_U)
	check("an empty one is passed over", tm.targeting_skill.lamp == b)
	tm.cancel_targeting()
	bag().clear()
	var since = log_text().length()
	await press(KEY_U)
	check("without any it says so", not tm.is_active() and said("星灯を持っていない", since))
	var empty = lamp("lure", 0)
	check("an empty one cannot be aimed", not main.aim_lamp(empty) and not tm.is_active())
	# Out of the inventory.
	bag().clear()
	var c = lamp("bridge")
	var ui = root.get_node("GameUI")
	if not ui.is_visible: ui.toggle_ui()
	P.use_item(c)
	check("used from the bag it closes the bag and is aimed", not ui.is_visible and tm.is_active() and tm.targeting_skill.lamp == c and c in bag().items)
	tm.cancel_targeting()
	# What is in the way.
	arena()
	var w = lamp("weight")
	var near = foe("bat", Vector2i(2, 0)); var far = foe("bat", Vector2i(4, 0))
	check("the first foe on the way catches it", L.forecast(w, HOME + Vector2i(4, 0)).begins_with("手前の"), L.forecast(w, HOME + Vector2i(4, 0)))
	near.remove_from_group("enemies"); near.add_to_group("allies")
	check("a friend lets it pass", L._way(HOME + Vector2i(4, 0), false).foe == far)
	near.free(); far.free()
	var sly = foe("mimic", Vector2i(3, 0), false)
	if sly.disguised:
		check("nothing gives a disguise away", L.why_not(w, HOME + Vector2i(3, 0)) == "光の先に敵がいない。" and L.forecast(lamp("lure"), HOME + Vector2i(5, 0)).contains("0体"))
	fill(Rect2i(HOME + Vector2i(2, -3), Vector2i(1, 7)), main.CellType.WALL)
	check("no light through a wall", L.why_not(w, HOME + Vector2i(4, 0)) == "そこは見えない！")

# ---------------------------------------------------------------- 名忘れ

func traits_of(one) -> Array:
	return [one.max_hp, one.attack_power, one.defense, one.exp_reward, one.enemy_name, str(one.resistances), str(one.weaknesses), one.penetration_rate, str(one.on_hit_effects), one.fire_immune]

func forgetting():
	arena()
	var item = lamp("forget", 4)
	# Titles: all of them, and none twice the same way.
	var crooked = []
	var tried = 0
	for prefix in [""] + Epithets.PREFIXES.keys():
		for suffix in [""] + Epithets.SUFFIXES.keys():
			if prefix == "" and suffix == "": continue
			for id in ["red_orc", "bat", "giant_mantis", "skeleton_archer"]:
				var plain = foe(id, Vector2i(4, 0))
				var was = traits_of(plain)
				Epithets.bestow(plain, prefix, suffix)
				if tried % 2 == 1: plain.hp = plain.max_hp / 2
				var share = float(plain.hp) / plain.max_hp
				tried += 1
				Epithets.strip(plain)
				var now = traits_of(plain)
				var close = range(4).all(func(i): return absi(now[i] - was[i]) <= (0 if i == 2 else 1)) and now.slice(4) == was.slice(4)
				if not close or Epithets.is_titled(plain) or absf(float(plain.hp) / plain.max_hp - share) > 0.09: crooked.append([id, prefix, suffix, was, now, share, plain.hp])
				plain.free()
	check("without a title a foe is what it was (%d tried)" % tried, crooked.is_empty(), crooked.slice(0, 4))
	var chief = foe("red_orc", Vector2i(4, 0)); Epithets.bestow(chief, Epithets.PREFIXES.keys()[0], Epithets.SUFFIXES.keys()[0])
	var title = chief.enemy_name
	var since = log_text().length()
	check("the cursor says it", L.forecast(item, HOME + Vector2i(4, 0)).contains("二つ名を消す"))
	await shoot(item, Vector2i(4, 0))
	check("a shot takes the title", not Epithets.is_titled(chief) and chief.enemy_name == EnemyDatabase.get_enemy_def("red_orc").name and said("名を忘れた", since), title)
	check("and does not make it forget the player as well", not Marks.forgets(chief))
	chief.free()
	# Evolved ones.
	for id in Evolution.BY_EATING.keys() + Evolution.BY_KILLING.keys():
		var one = foe(id, Vector2i(4, 0))
		var before = [one.max_hp, one.attack_power, one.defense, one.exp_reward, one.enemy_name, one.enemy_id]
		var next = Evolution.next_by_eating(one)
		if next == "": next = Evolution.next_by_killing(one)
		Evolution.become(one, next, main)
		check("%s has evolved into %s" % [before[4], one.enemy_name], Evolution.has_evolved(one) and one.enemy_id == next)
		item.effects.grains = 4
		await shoot(item, Vector2i(4, 0))
		check("and is turned back", one.enemy_id == before[5] and one.enemy_name == before[4] and not Evolution.has_evolved(one) and absi(one.max_hp - before[0]) <= 1 and absi(one.attack_power - before[1]) <= 1 and one.defense == before[2] and absi(one.exp_reward - before[3]) <= 1, [before, [one.max_hp, one.attack_power, one.defense, one.exp_reward]])
		one.free()
	# An ordinary foe.
	arena()
	item = lamp("forget", 4)
	var orc = foe("red_orc", Vector2i(3, 0)); orc.max_hp = 9000; orc.hp = 9000
	var lost = []
	await shoot(item, Vector2i(3, 0))
	lost.append(9000 - P.hp)
	check("an ordinary one forgets the player", Marks.forgets(orc) and not orc.noticed_player and not main.turn_manager.can_actor_see(orc, P))
	check("the list says so", preload("res://actors/conditions.gd").of_creature(orc, main).any(func(e): return e.id == "forgetful" and e.turns == Lamps.FORGETS_FOR - 1), preload("res://actors/conditions.gd").of_creature(orc, main))
	for i in Lamps.FORGETS_FOR - 1:
		orc.position = Vector2(HOME + Vector2i(1, 0)) * 32
		await turn()
		lost.append(9000 - P.hp)
	check("for five turns it does nothing to them", lost == [0, 0, 0, 0, 0], lost)
	for i in 3:
		await turn()
		lost.append(9000 - P.hp)
	check("then it knows again", not Marks.forgets(orc) and orc.noticed_player and lost.slice(5).max() > 0, lost)
	orc.free()
	var blows = 0 # it may still wander about, and into the player
	for i in 18:
		var one = foe(["red_orc", "goblin", "skeleton", "bat", "skeleton_archer", "giant_mantis"][i % 6], Vector2i(1, 0)); one.max_hp = 9000; one.hp = 9000
		stand(HOME)
		L._unname(one)
		for k in 4:
			one.position = Vector2(HOME + Vector2i(1, 0)) * 32
			for other in get_nodes_in_group("enemies"): if other != one: other.free() # new ones come by, and they do know the player
			since = log_text().length()
			await turn()
			blows += int(said(one.enemy_name + " → あなた", since))
		one.free()
	check("nor does any other, stumble as they may", blows == 0, blows)
	orc = foe("red_orc", Vector2i(1, 0)); orc.max_hp = 9000; orc.hp = 9000
	item.effects.grains = 4
	stand(HOME) # it has pushed the player about
	orc.position = Vector2(HOME + Vector2i(1, 0)) * 32
	await shoot(item, Vector2i(1, 0))
	orc.position = Vector2(HOME + Vector2i(1, 0)) * 32
	since = log_text().length()
	P.look_toward(cell(orc)); P.hit_rate = 1.0
	await main._execute_directional_attack(Vector2(1, 0))
	await at_ease()
	check("the first blow comes as a surprise, and wakes it", said("不意", since) and not Marks.forgets(orc), log_text().substr(since))
	# Those it does nothing to.
	arena()
	item = lamp("forget", 4)
	var keeper = foe("furnace_guardian", Vector2i(3, 0))
	check("the nameless one has no name to lose", L.why_not(item, HOME + Vector2i(3, 0)).contains("消す名がない"), L.why_not(item, HOME + Vector2i(3, 0)))
	keeper.free()
	var warden = foe("red_orc", Vector2i(3, 0))
	warden.enemy_id = "seal_warden_1"
	check("a star keeper has forgotten already", L.why_not(item, HOME + Vector2i(3, 0)).contains("忘れている"), L.why_not(item, HOME + Vector2i(3, 0)))
	warden.free()

# ---------------------------------------------------------------- 渡し

func bridge():
	arena()
	var C = main.CellType
	fill(Rect2i(HOME + Vector2i(2, -20 + 3), Vector2i(3, 40)), C.PIT)
	var item = lamp("bridge")
	main.aim_lamp(item)
	check("the cursor starts across the gap", main.target_manager.keyboard_target_grid == HOME + Vector2i(4, 0), main.target_manager.keyboard_target_grid - HOME)
	main.target_manager.cancel_targeting()
	check("over solid ground it does nothing", L.why_not(item, HOME + Vector2i(-3, 0)).contains("穴も溶岩も水もない"))
	await shoot(item, Vector2i(4, 0))
	check("the holes bear weight", [2, 3, 4].all(func(x): return ground(HOME + Vector2i(x, 0)) == C.FLOOR) and L.bridges.size() == 3)
	check("only there", ground(HOME + Vector2i(3, 1)) == C.PIT)
	check("paths lead over them", main._astar_grid.get_id_path(HOME, HOME + Vector2i(6, 0)).size() == 7)
	check("the map is kept without them", main.lasting_map()[HOME.x + 3][HOME.y] == C.PIT and ground(HOME + Vector2i(3, 0)) == C.FLOOR)
	check("nor can they be scooped up", preload("res://world/terrain_scoop.gd")._why_plain_stays(main, HOME + Vector2i(3, 0)).contains("光の橋"))
	var turns = 0
	while not L.bridges.is_empty() and turns < 20:
		await turn(); turns += 1
	check("for eight turns", turns == 8 and ground(HOME + Vector2i(3, 0)) == C.PIT, turns)
	# A foe in the middle of it falls.
	item = lamp("bridge")
	await shoot(item, Vector2i(4, 0))
	var orc = foe("red_orc", Vector2i(3, 0), false)
	for i in 7: await turn()
	orc.position = Vector2(HOME + Vector2i(3, 0)) * 32
	await turn()
	check("whoever is on it then falls", not is_instance_valid(orc) or orc.is_queued_for_deletion() or not orc.is_inside_tree(), "" if not is_instance_valid(orc) else str(cell(orc) - HOME))
	# A bat does not.
	arena(); fill(Rect2i(HOME + Vector2i(2, -3), Vector2i(3, 7)), C.PIT)
	item = lamp("bridge")
	await shoot(item, Vector2i(4, 0))
	var bat = foe("bat", Vector2i(3, 0), false); bat.ai_type = 3
	for i in 8: await turn()
	check("who flies stays up", is_instance_valid(bat) and not bat.is_queued_for_deletion() and L.bridges.is_empty())
	# Lava and water.
	arena(); fill(Rect2i(HOME + Vector2i(2, 0), Vector2i(1, 1)), C.LAVA); fill(Rect2i(HOME + Vector2i(3, 0), Vector2i(1, 1)), C.WATER)
	item = lamp("bridge")
	await shoot(item, Vector2i(5, 0))
	check("lava and water as well", ground(HOME + Vector2i(2, 0)) == C.FLOOR and ground(HOME + Vector2i(3, 0)) == C.FLOOR and L.bridges.size() == 2)
	P.position = Vector2(HOME + Vector2i(2, 0)) * 32
	var since = log_text().length()
	for i in 7: await turn()
	check("it warns whoever stands on it", said("薄れてきた", since))
	await turn()
	check("and then lets them into the lava", ground(cell(P)) == C.LAVA and main.InLava.holds(main, P), [cell(P) - HOME, ground(cell(P))])
	check("and the water is back", ground(HOME + Vector2i(3, 0)) == C.WATER)
	# It reaches as far as one sees, and lasts till one is over it.
	for outside in [false, true]:
		main.current_floor = 0 if outside else 3
		main.campaign.elapsed_turns = main.campaign.open_sky.DAY / 2 if "DAY" in main.campaign.open_sky else 0
		arena()
		var sees: int = main.visibility_manager.current_fov_radius
		fill(Rect2i(HOME + Vector2i(1, -3), Vector2i(sees - 1, 7)), C.PIT)
		item = lamp("bridge")
		main.aim_lamp(item)
		var word = "out in the open" if outside else "underground"
		check("%s: the cursor goes to the far side at once" % word, main.target_manager.keyboard_target_grid == HOME + Vector2i(sees - 1, 0) and not main.target_manager.is_target_out_of_range(), [sees, main.target_manager.keyboard_target_grid - HOME])
		check("%s: and the range says how far one sees" % word, main.target_manager.targeting_range == sees and sees > Lamps.RANGE, [main.target_manager.targeting_range, sees])
		main.target_manager.cancel_targeting()
		await shoot(item, Vector2i(sees, 0))
		check("%s: one grain takes it all the way" % word, L.bridges.size() == sees - 1 and Lamps.grains(item) == 4, [L.bridges.size(), Lamps.grains(item)])
		check("%s: one may set out over it" % word, not L.is_risky(HOME, HOME + Vector2i(1, 0)))
		for i in sees:
			P.position += Vector2(32, 0)
			await turn()
		check("%s: and it holds till one is over" % word, ground(HOME + Vector2i(sees - 1, 0)) == C.FLOOR and ground(cell(P)) == C.FLOOR and cell(P) == HOME + Vector2i(sees, 0), [cell(P) - HOME, L.bridges.size()])
		check("%s: no farther than one sees" % word, L.why_not(lamp("bridge"), cell(P) + Vector2i(-sees - 1, 0)) != "")
	main.current_floor = 3
	# Two of them do not count as one long one.
	arena(); fill(Rect2i(HOME + Vector2i(1, -3), Vector2i(6, 7)), C.PIT); fill(Rect2i(HOME + Vector2i(-6, -3), Vector2i(6, 7)), C.PIT)
	await shoot(lamp("bridge"), Vector2i(6, 0)); await shoot(lamp("bridge"), Vector2i(-6, 0))
	check("another bridge does not make this one look too long", not L.is_risky(HOME, HOME + Vector2i(-1, 0)), [L.bridges.size(), L.bridges.get(HOME + Vector2i(-1, 0))])
	# It lies under whatever is on it.
	var layer = main.get_children().filter(func(node): return node.get_script() == preload("res://world/lamp_lights.gd"))
	orc = foe("red_orc", Vector2i(3, 0), false)
	main.spawn_world_item(ItemDatabase.get_item_by_id("potion"), Vector2(HOME + Vector2i(2, 0)) * 32)
	var above = [P, orc, main.corpse_manager, main.world_objects] + get_nodes_in_group("items")
	check("whoever and whatever is on it is drawn over it", layer.size() == 1 and above.all(func(node): return node.z_index > layer[0].z_index), above.map(func(node): return node.z_index))
	# Changing over from another lamp while aiming, and back.
	arena(); fill(Rect2i(HOME + Vector2i(1, -3), Vector2i(7, 7)), C.PIT)
	lamp("lure"); lamp("bridge")
	L.last = "lure"
	main.aim_next_lamp()
	var ranges = [main.target_manager.targeting_range]
	main.aim_next_lamp(); ranges.append(main.target_manager.targeting_range)
	main.aim_next_lamp(); ranges.append(main.target_manager.targeting_range)
	check("each lamp keeps its own range while one changes over", ranges == [Lamps.RANGE, main.visibility_manager.current_fov_radius, Lamps.RANGE], ranges)
	main.target_manager.cancel_targeting()
	# Whoever walks by himself does not set foot on one about to go.
	arena(); fill(Rect2i(HOME + Vector2i(1, -17), Vector2i(3, 40)), C.PIT)
	item = lamp("bridge")
	await shoot(item, Vector2i(3, 0))
	check("one may go over a fresh one by himself", not L.is_risky(HOME, HOME + Vector2i(1, 0)))
	for i in 5: await turn()
	check("but not over one about to go", L.is_risky(HOME, HOME + Vector2i(1, 0)) and not L.is_risky(HOME + Vector2i(1, 0), HOME + Vector2i(2, 0)))
	# A thing left on it falls, too.
	L.clear(); arena(); fill(Rect2i(HOME + Vector2i(1, 0), Vector2i(1, 1)), C.PIT)
	item = lamp("bridge")
	await shoot(item, Vector2i(1, 0))
	main.spawn_world_item(ItemDatabase.get_item_by_id("potion"), Vector2(HOME + Vector2i(1, 0)) * 32)
	for i in 8: await turn()
	check("a thing left on it is not left in the air", get_nodes_in_group("items").filter(func(i): return not i.is_queued_for_deletion() and FallenItems.grid_of(i) == HOME + Vector2i(1, 0)).is_empty())

# ---------------------------------------------------------------- 三角点

func triangle():
	arena()
	var item = lamp("survey")
	check("one point at a time", L.forecast(item, HOME + Vector2i(3, -3)).contains("1 / 3"))
	await shoot(item, Vector2i(3, -3))
	await shoot(item, Vector2i(3, 3))
	check("two points stand", L.points.size() == 2 and Lamps.grains(item) == 4)
	check("not twice the same", L.why_not(item, HOME + Vector2i(3, 3)).contains("もう三角点"))
	check("nor all in a line", L.why_not(item, HOME + Vector2i(3, 0)).contains("一直線"))
	var inside = foe("red_orc", Vector2i(4, 1)); var outside = foe("red_orc", Vector2i(-2, 0))
	for one in [inside, outside]: one.max_hp = 9000; one.hp = 9000; one.ai_type = 3
	var words = L.forecast(item, HOME + Vector2i(6, 0))
	var cells = L._triangle(HOME + Vector2i(6, 0)).size()
	var awaited = L.triangle_damage(cells)
	check("the cursor tells how many tiles, foes and how much", words.contains("%dマス" % cells) and words.contains("敵1体") and words.contains(str(awaited)), words)
	await shoot(item, Vector2i(6, 0))
	check("the third sets them off", L.points.is_empty() and inside.hp < 9000 and outside.hp == 9000, [inside.hp, outside.hp])
	check("as told", absi(9000 - inside.hp - awaited) <= 1, [9000 - inside.hp, awaited])
	check("small ones burn hotter", L.triangle_damage(6) > L.triangle_damage(12) and L.triangle_damage(12) > L.triangle_damage(30))
	check("up to three times", L.triangle_damage(1) == L.triangle_damage(5))
	arena()
	item = lamp("survey")
	await shoot(item, Vector2i(3, 0))
	for i in 29: await turn()
	check("a point stays for thirty turns", L.points.size() == 1, L.points)
	await turn()
	check("and no longer", L.points.is_empty())

# ---------------------------------------------------------------- 重り

func weight():
	arena()
	var C = main.CellType
	var item = lamp("weight")
	var bat = foe("bat", Vector2i(3, 0)); bat.max_hp = 9000; bat.hp = 9000
	check("the cursor says what comes", L.forecast(item, HOME + Vector2i(3, 0)).contains("地面に落とす"))
	await shoot(item, Vector2i(3, 0))
	check("a bat comes down", Marks.is_weighed(bat) and not bat.is_flying and not bat.can_swim)
	check("not twice", L.why_not(item, cell(bat)).contains("もう重く") or MapDefinitions.steps(cell(bat), HOME) == 0, L.why_not(item, cell(bat)))
	for i in 9: await turn()
	check("for ten turns", Marks.is_weighed(bat))
	var since = log_text().length()
	await turn()
	check("then it flies again", not Marks.is_weighed(bat) and bat.is_flying and said("元の軽さ", since))
	# Over a hole.
	arena(); fill(Rect2i(HOME + Vector2i(3, 0), Vector2i(1, 1)), C.PIT)
	item = lamp("weight")
	bat = foe("bat", Vector2i(3, 0))
	await shoot(item, Vector2i(3, 0))
	await process_frame
	check("over a hole it falls", not is_instance_valid(bat) or bat.is_queued_for_deletion() or not bat.is_inside_tree())
	# Those that charge and leap no longer do.
	for id in ["minotaur", "giant_mantis", "skeleton_archer", "spider", "goblin"]:
		if EnemyDatabase.get_enemy_def(id).is_empty(): continue
		arena()
		item = lamp("weight")
		var one = foe(id, Vector2i(4, 0)); one.max_hp = 9000; one.hp = 9000
		if not Habits.is_light_footed(one):
			check("%s is no lighter on its feet than that" % one.enemy_name, L.why_not(item, cell(one)).contains("変わらない"), L.why_not(item, cell(one)))
			continue
		await shoot(item, Vector2i(4, 0))
		var far = 0
		for i in 6:
			var from = cell(one)
			await turn()
			far = maxi(far, MapDefinitions.steps(from, cell(one)))
		check("%s goes one step at a time" % one.enemy_name, far <= 1 and Marks.is_weighed(one), far)
	arena()
	item = lamp("weight")
	var keeper = foe("furnace_guardian", Vector2i(3, 0))
	check("the great ones do not budge", L.why_not(item, HOME + Vector2i(3, 0)).contains("びくとも"), L.why_not(item, HOME + Vector2i(3, 0)))

# ---------------------------------------------------------------- 誘い

func lure():
	arena()
	var item = lamp("lure")
	var orc = foe("red_orc", Vector2i(2, 3)); orc.max_hp = 9000; orc.hp = 9000
	var spot = HOME + Vector2i(5, -3)
	check("the cursor counts them", L.forecast(item, spot).contains("敵 1体"), L.forecast(item, spot))
	var lost = 0
	await shoot(item, Vector2i(5, -3))
	lost += 9000 - P.hp
	var gaps = [MapDefinitions.steps(cell(orc), spot)]
	for i in 6:
		await turn(); lost += 9000 - P.hp
		gaps.append(MapDefinitions.steps(cell(orc), spot))
	check("it goes to the light", gaps.back() == 0 and gaps[0] < 6, gaps)
	check("and leaves the player alone", lost == 0, lost)
	P.position = Vector2(spot + Vector2i(-1, 0)) * 32
	main._calculate_fov()
	var since = log_text().length()
	await turn()
	check("until the player stands right by it", said("目を離した", since), log_text().substr(since))
	# Over a trap that the player has found, for the light's sake.
	arena()
	item = lamp("lure")
	orc = foe("red_orc", Vector2i(6, 0)); orc.max_hp = 9000; orc.hp = 9000
	fill(Rect2i(HOME + Vector2i(1, -2), Vector2i(6, 1)), main.CellType.WALL); fill(Rect2i(HOME + Vector2i(1, 2), Vector2i(6, 1)), main.CellType.WALL)
	for y in [-1, 0, 1]: main._traps[HOME + Vector2i(4, y)] = {"type": "spike", "is_revealed": true}
	main._setup_pathfinding()
	await shoot(item, Vector2i(2, 0))
	for i in 5: await turn()
	check("it minds no trap", cell(orc).x < HOME.x + 4, cell(orc) - HOME)
	# A wound brings it to its senses; it is not taken in by the same light again.
	arena()
	item = lamp("lure")
	orc = foe("red_orc", Vector2i(4, 3)); orc.max_hp = 9000; orc.hp = 9000
	await shoot(item, Vector2i(5, -3))
	await turn()
	orc.take_damage(5, P)
	await turn()
	check("a wound wakes it", orc.get_instance_id() in L.lights[0].lost)
	var toward = MapDefinitions.steps(cell(orc), HOME)
	await turn()
	check("and it comes for the player again", MapDefinitions.steps(cell(orc), HOME) < toward or toward <= 1)
	for i in 4: await turn()
	check("the light goes out after eight turns", L.lights.size() == 1)
	await turn()
	check("and no sooner", L.lights.is_empty(), L.lights)
	# Not those that cannot see it.
	arena()
	fill(Rect2i(HOME + Vector2i(4, -20 + 3), Vector2i(1, 40)), main.CellType.WALL)
	item = lamp("lure")
	orc = foe("red_orc", Vector2i(6, 0), false)
	await shoot(item, Vector2i(2, 0))
	for i in 3: await turn()
	check("not who does not see it", L.lights[0].drawn.is_empty())

# ---------------------------------------------------------------- broken

func breaking():
	var C = main.CellType
	arena()
	var item = lamp("weight", 2)
	var bats = []
	for off in [Vector2i(3, 0), Vector2i(4, 1), Vector2i(4, -1)]: bats.append(foe("bat", off))
	await throw(item, Vector2i(3, 0))
	check("a broken lamp reaches as many as it has grains", get_nodes_in_group("enemies").filter(Marks.is_weighed).size() == 2, get_nodes_in_group("enemies").filter(Marks.is_weighed).size())
	check("and is gone", not item in bag().items and get_nodes_in_group("items").is_empty())
	arena()
	item = lamp("forget", 3)
	var orcs = []
	for off in [Vector2i(3, 0), Vector2i(4, 1)]: orcs.append(foe("red_orc", off))
	Epithets.bestow(orcs[0], Epithets.PREFIXES.keys()[0], "")
	await throw(item, Vector2i(3, 0))
	check("forgetting spreads around", not Epithets.is_titled(orcs[0]) and Marks.forgets(orcs[1]))
	arena(); fill(Rect2i(HOME + Vector2i(2, -2), Vector2i(4, 5)), C.PIT)
	item = lamp("bridge", 3)
	await throw(item, Vector2i(3, 0))
	check("a broken bridge covers nine tiles, and longer", L.bridges.size() == 9 and L.bridges.values().all(func(b): return b.turns == Lamps.BRIDGE_TURNS + 2 * Lamps.MORE_TURNS), L.bridges)
	arena()
	item = lamp("lure", 5)
	await throw(item, Vector2i(4, 0))
	check("a broken lure shines longer", L.lights.size() == 1 and L.lights[0].turns == Lamps.LURE_TURNS + 4 * Lamps.MORE_TURNS, L.lights)
	arena()
	item = lamp("survey", 6)
	var orc = foe("red_orc", Vector2i(3, 0)); orc.max_hp = 9000; orc.hp = 9000
	var other = foe("red_orc", Vector2i(5, 0)); other.max_hp = 9000; other.hp = 9000
	var awaited = L.triangle_damage(9) * 2
	await throw(item, Vector2i(3, 0))
	check("a broken survey lamp burns what is around", absi(9000 - orc.hp - awaited) <= 1 and other.hp == 9000, [9000 - orc.hp, awaited])
	arena()
	item = lamp("survey", 0)
	orc = foe("red_orc", Vector2i(3, 0)); orc.max_hp = 9000; orc.hp = 9000
	await throw(item, Vector2i(3, 0))
	check("an empty one is thrown like anything else", 9000 - orc.hp < 30 and not item in bag().items, 9000 - orc.hp)

# ---------------------------------------------------------------- crystal floor

func crystal():
	var C = main.CellType
	for which in ["forget", "weight", "lure"]:
		arena(); fill(Rect2i(HOME + Vector2i(3, 0), Vector2i(1, 1)), C.CRYSTAL_FLOOR)
		var item = lamp(which)
		var bat = foe("bat", Vector2i(3, 0))
		main._explored_tiles[4][4] = true
		main._visible_tiles[4][4] = false
		check("%s: the cursor warns" % which, L.comes_back(item, HOME + Vector2i(3, 0)) and L.forecast(item, HOME + Vector2i(3, 0)).contains("跳ね返す"))
		bat.ai_type = 3
		await shoot(item, Vector2i(3, 0))
		match which:
			"forget": check("the way here is forgotten", not main._explored_tiles[4][4] and not Marks.forgets(bat))
			"weight":
				check("the player cannot walk", P.has_status_effect("rooted") and P.status_effects.rooted.get("heavy", false) and bat.is_flying)
				P.hp = 9000;
				P.take_damage(100, null, [])
				check("and has nothing for it", 9000 - P.hp >= 50, 9000 - P.hp)
				check("the list calls it weight", Conditions.list(P, main).any(func(e): return e.id == "rooted" and e.name == "重り"))
				for i in 3: await turn()
				check("for three turns", not P.has_status_effect("rooted"))
			"lure": check("the light lands at the player's feet", L.lights.size() == 1 and L.lights[0].cell == HOME)
	arena(); fill(Rect2i(HOME + Vector2i(4, 1), Vector2i(1, 1)), C.CRYSTAL_FLOOR)
	var item = lamp("survey")
	await shoot(item, Vector2i(3, -3)); await shoot(item, Vector2i(3, 3))
	var orc = foe("red_orc", Vector2i(4, 1)); orc.max_hp = 9000; orc.hp = 9000
	P.hp = 9000
	await shoot(item, Vector2i(6, 0))
	check("the burning light comes back", orc.hp == 9000 and P.hp < 9000, [orc.hp, P.hp])

# ---------------------------------------------------------------- filled again

func filling():
	arena()
	var item = lamp("weight")
	check("a full one takes nothing", Lamps.room(item) == 0 and L.missing() == 0)
	item.effects.grains = 2; item.effects.shot = true
	check("a used one has room for one less", Lamps.room(item) == 2)
	Lamps.fill(item, 9)
	check("filled: ●●●●", item.charge_text() == "●●●●", item.charge_text())
	item.effects.grains = 3; item.effects.shot = true
	check("one grain short is not worth it", Lamps.room(item) == 0)
	for i in 8:
		item.effects.grains = 0; item.effects.shot = true
		Lamps.fill(item, 9)
	check("it never comes to nothing", item.charge_text() == "●", item.charge_text())
	# A night of falling stars.
	arena()
	main._change_floor(0, 0)
	for i in 6: await process_frame
	for group in ["enemies", "npcs", "items"]: for one in get_nodes_in_group(group): one.free()
	bag().clear()
	var sky = main.campaign.open_sky
	var out = null
	for x in range(8, 40): for y in range(8, 40):
		if out == null and main._is_walkable(Vector2i(x, y), false) and sky.under_sky(Vector2i(x, y)): out = Vector2i(x, y)
	stand(out)
	item = lamp("lure", 1); item.effects.shot = true
	sky.held = {"weather": "stars"}
	check("the sky is falling", sky.weather() == "stars")
	main.campaign.elapsed_turns = 15 * 40
	var since = log_text().length()
	sky.tick()
	check("a grain falls in", item.charge_text() == "●●○○" and said("降ってきた星屑", since), item.charge_text())
	for i in range(1, 15):
		main.campaign.elapsed_turns += 1
		sky.tick()
	check("and no more for a while", Lamps.grains(item) == 2)
	sky.held = {}
	# At a mage's.
	var W = main.campaign.works
	var mage = main._spawn_single_npc(EnemyDatabase.get_enemy_def("stray_mage"), Vector2(out + Vector2i(1, 0)) * 32)
	mage.enemy_name = "はぐれ魔道士"
	if preload("res://world/resident_lore.gd").role_of(mage) in W.FILLERS:
		P.gold = 1000
		var offered = W.offers(mage)
		check("a mage offers to fill them", offered.size() == 2 and offered[1].contains("2粒"), offered)
		var price = W.fill_price(mage, 2)
		check("for money", W.take(mage, offered[1]) and P.gold == 1000 - price and item.charge_text() == "●●●●", [P.gold, item.charge_text()])
		check("and then has nothing more to offer", W.offers(mage) == [W.LEARN])
		item.effects.grains = 0; item.effects.shot = true
		P.gold = W.fill_price(mage, 1)
		check("as many as one can pay for", W.offers(mage)[1].contains("1粒") and W.take(mage, W.offers(mage)[1]) and Lamps.grains(item) == 1 and P.gold == 0)
		P.gold = 0; item.effects.grains = 0; item.effects.shot = true
		check("none without money", not W.take(mage, W.offers(mage)[1]) and Lamps.grains(item) == 0)
		check("filling does not pay when one sells them", VillageTrade.GRAIN_PRICES.values().max() * 0.45 < Lamps.FILL_PRICE * 0.8)
	else: check("the mage is a mage", false, preload("res://world/resident_lore.gd").role_of(mage))
	mage.free()

# ---------------------------------------------------------------- the save

func keeping():
	main._change_floor(3, 0)
	for i in 6: await process_frame
	arena()
	var C = main.CellType
	fill(Rect2i(HOME + Vector2i(2, 0), Vector2i(2, 1)), C.PIT)
	var b = lamp("bridge"); var s = lamp("survey"); var l = lamp("lure")
	await shoot(b, Vector2i(3, 0)); await shoot(s, Vector2i(0, 4)); await shoot(l, Vector2i(-4, 0))
	var before = [L.bridges.duplicate(true), L.points.duplicate(true), L.lights.size(), L.last]
	var packed = bytes_to_var(var_to_bytes(L.pack()))
	var map = main.lasting_map()
	L.clear()
	main._map_data = map
	L.unpack(packed)
	L.lay_again()
	check("bridges, points and lights are kept", [L.bridges, L.points, L.lights.size(), L.last] == before, [before, L.bridges, L.points])
	check("and the bridge bears again", ground(HOME + Vector2i(2, 0)) == C.FLOOR and main.lasting_map()[HOME.x + 2][HOME.y] == C.PIT)
	L.unpack(null); L.unpack({"bridges": [1, [2]], "points": ["x"], "lights": [{}]})
	check("nonsense is no trouble", L.bridges.is_empty() and L.points.is_empty() and L.lights.is_empty())
	# Down a floor and back again: nothing of it is left, the hole is a hole.
	arena(); fill(Rect2i(HOME + Vector2i(2, 0), Vector2i(2, 1)), C.PIT)
	await shoot(lamp("bridge"), Vector2i(3, 0))
	main._change_floor(4, 0)
	for i in 6: await process_frame
	check("nothing of it on the next floor", L.bridges.is_empty())
	main._change_floor(3, 0)
	for i in 6: await process_frame
	check("and the hole is back", ground(HOME + Vector2i(2, 0)) == C.PIT, ground(HOME + Vector2i(2, 0)))
