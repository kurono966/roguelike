extends SceneTree
# Who is seen in the tall grass: foes, packs and residents alike hide in it,
# companions do not, and nothing else gives anyone away.

const C = MapDefinitions.CellType
const HOME := Vector2i(30, 30)
const FAR := Vector2i(35, 30)
var failures := 0
var main
var P

func check(what: String, ok: bool, got = ""):
	if ok: print("PASS ", what)
	else:
		failures += 1
		print("FAIL ", what, "" if str(got) == "" else " -> %s" % str(got))

func _initialize(): call_deferred("run")

func put(id: String, cell: Vector2i, groups: Array):
	var one = load("res://actors/enemy/enemy.tscn").instantiate()
	one.apply_definition(EnemyDatabase.get_enemy_def(id))
	one.is_npc = "npcs" in groups
	one.position = Vector2(cell) * 32
	for group in groups + ["entities"]: one.add_to_group(group)
	main.add_child(one)
	look()
	return one

func look():
	main._calculate_fov()
	main.visibility_manager.update_entity_visibility()

func seen(who, cell: Vector2i) -> bool:
	who.position = Vector2(cell) * 32
	look()
	if who.visible != main._can_player_recognize_entity(who): check("drawn and known are one", false, who.enemy_name)
	return who.visible

func run():
	var state = root.get_node("GameState")
	state.player_class = 0
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main); current_scene = main
	main.set_process(false)
	await process_frame
	for group in ["enemies", "npcs", "allies", "items"]:
		for actor in get_nodes_in_group(group): actor.free()
	P = main.player
	main._is_on_world_map = false
	main.current_floor = 2
	main._steam_tiles.clear()
	for x in range(18, 46): for y in range(18, 42): main._map_data[x][y] = C.GRASS if x > HOME.x else C.FLOOR
	P.position = Vector2(HOME) * 32

	# --- everyone but a companion
	var foe = put("goblin", FAR, ["enemies"])
	var packed = put("zakomushi", FAR + Vector2i(0, 1), ["enemies"]); packed.horde = [1, true]
	var resident = put("villager", FAR + Vector2i(0, 2), ["npcs"])
	var friend = put("villager", FAR + Vector2i(0, 3), ["npcs", "allies"])
	for who in [foe, packed, resident]:
		var spot = main.tile_map.local_to_map(who.position)
		check("%s hides in the grass" % who.enemy_name, not seen(who, spot) and not seen(who, HOME + Vector2i(2, 0)))
		check("is seen from beside it, slantwise too", seen(who, HOME + Vector2i(1, 0)) and seen(who, HOME + Vector2i(1, 1)))
		check("and out of the grass from afar", seen(who, HOME - Vector2i(5, 0)))
		seen(who, spot)
	check("a companion does not hide", friend.visible)
	state.player_class = 2
	check("a grass eye sees three tiles into it", seen(resident, HOME + Vector2i(3, 0)) and not seen(resident, HOME + Vector2i(4, 0)))
	state.player_class = 0
	var ear = ItemDatabase.get_item_by_id("bat_ear")
	P.equipment_component.equipment_data.items.append(ear)
	check("far sight sees them all", seen(resident, FAR + Vector2i(0, 2)) and seen(foe, FAR) and seen(packed, FAR + Vector2i(0, 1)))
	P.equipment_component.equipment_data.items.erase(ear)
	look()
	check("until it is taken off", not resident.visible and not foe.visible and not packed.visible)

	# --- nothing gives them away
	check("the list of those in sight has the companion alone", main._get_visible_entities() == [friend], main._get_visible_entities().map(func(e): return e.enemy_name))
	var ui = root.get_node("GameUI"); var tm = main.target_manager
	var bare = Vector2i(35, 25)
	tm.start_look_targeting(P.position)
	check("looking about starts at the companion", tm.keyboard_target_grid == main.tile_map.local_to_map(friend.position))
	var tint = func(cell: Vector2i):
		tm.update_cursor_mouse(Vector2(cell) * 32 + Vector2(16, 16))
		return tm.pointer_polygon.color
	var plain = tint.call(bare)
	for who in [foe, packed, resident]:
		check("the look cursor is the same over %s" % who.enemy_name, tint.call(main.tile_map.local_to_map(who.position)) == plain and not who.enemy_name in ui.tooltip_title_label.text)
	check("but not over the companion", tint.call(main.tile_map.local_to_map(friend.position)) != plain)
	tm.cancel_targeting()
	tm.start_targeting(P.position, 8, ItemDatabase.get_item_by_id("wooden_bow"), null, true, 0, true)
	plain = tint.call(bare)
	for who in [foe, packed, resident]:
		check("and so is the one that aims", tint.call(main.tile_map.local_to_map(who.position)) == plain, who.enemy_name)
	foe.position = Vector2(HOME - Vector2i(5, 0)) * 32; look()
	check("a foe in the open turns it red", tint.call(HOME - Vector2i(5, 0)) != plain)
	tm.cancel_targeting()

	# --- to talk to someone is to see them
	friend.free()
	main._handle_talk()
	check("there is nobody to talk to", not tm.is_active())
	var turns = main.campaign.elapsed_turns
	await main._execute_talk_at(main.tile_map.local_to_map(resident.position))
	check("nor by guessing where they are", main.campaign.elapsed_turns == turns and not ui.dialog_menu.visible)
	resident.position = Vector2(HOME + Vector2i(1, 0)) * 32; look()
	main._handle_talk()
	check("next to you there is", tm.is_active() and tm.keyboard_target_grid == HOME + Vector2i(1, 0))
	tm.cancel_targeting()

	# --- the words for it
	var Traits = load("res://actors/traits.gd")
	check("the traits speak of whoever is there", not "敵" in Traits.KINDS.clairvoyance.detail and not "敵" in Traits.KINDS.grass_eye.detail)
	check("the ear says the same", Traits.KINDS.clairvoyance.detail in ear.description, ear.description)
	var Old = load("res://world/old_names.gd")
	check("also one from an older save", Old.about_thing("[耳] 薄く大きな耳。\n特性: 千里眼（草むらに潜む敵が、遠くからでも見える）") == "[耳] 薄く大きな耳。\n特性: 千里眼（%s）" % Traits.KINDS.clairvoyance.detail)
	print("GRASS_HIDING_TEST failures=", failures)
	quit(1 if failures else 0)
