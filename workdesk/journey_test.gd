extends SceneTree

# 「つづきから」 and the records behind it: what a save remembers after a
# restart, the record kept by itself, and the title and death screens' buttons.

var fails := 0
var saver
var state
const DIR := "user://journey_test"

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func frames(n: int):
	for i in n: await process_frame

func alive(group: String) -> Array:
	return get_nodes_in_group(group).filter(func(e): return is_instance_valid(e) and not e.is_queued_for_deletion())

func things(group: String) -> Array:
	var out = []
	for node in alive(group):
		if group == "npcs" and node.is_in_group("allies"): continue
		var cell = Vector2i(node.position / 32)
		out.append("%s %s" % [node.item_data.name if group == "items" else "%s %d/%d %s" % [node.enemy_name, node.hp, node.max_hp, node.inventory_items.map(func(i): return i.name)], cell])
	out.sort()
	return out

func start(path := ""):
	if current_scene: current_scene.free()
	state.resume_path = path
	var main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await frames(12)
	for i in 600:
		if not paused: break
		await process_frame
	await frames(4)
	main.set_process(false)
	return main

func go(main, floor_number: int, branch: int, up := false):
	main._change_floor(floor_number, branch, up)
	await frames(4)

func run():
	seed(5)
	saver = root.get_node("SaveManager")
	state = root.get_node("GameState")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	for file in DirAccess.get_files_at(DIR): DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR + "/" + file))
	saver.own_path = DIR + "/own.cfg"
	saver.auto_path = DIR + "/auto.cfg"
	saver.old_auto_path = DIR + "/before.cfg"

	var main = await start()
	main.player.exp_to_next_level = 1 << 40
	check("nothing is recorded unless a game was begun from the title", not saver.autosave(main) and saver.records().is_empty())

	# --- a journey over a few floors
	state.set_custom_character("アキ", 3, 3, 3, 2, false, "", "magic")
	main.player._growth_accumulators["int"] = 0.75
	await go(main, 1, 0)
	var foe = alive("enemies")[0]
	foe.hp = maxi(1, foe.hp - 1)
	alive("enemies")[1].free()
	var sword = ItemDatabase.get_all_items()[0]
	main.spawn_world_item(sword.duplicate(true), main.player.position + Vector2(32, 0))
	await frames(2)
	var first_foes = things("enemies")
	var first_items = things("items")
	var first_map = main._map_data.duplicate(true)
	await go(main, 2, 0)
	main._turn_count = 777
	var second_rooms = main._rooms.duplicate()
	var began = Time.get_ticks_msec()
	check("a save is written", saver.save_game(main.player, main, saver.own_path))
	var cost = Time.get_ticks_msec() - began
	began = Time.get_ticks_msec()
	saver.save_game(main.player, main, saver.own_path)
	print("INFO saving took %d ms, again %d ms, %d kB, %d floors remembered" % [cost, Time.get_ticks_msec() - began, FileAccess.get_file_as_bytes(saver.own_path).size() / 1024, main._floor_caches.size()])
	check("no half-written file is left behind", not FileAccess.file_exists(saver.own_path + ".new"))
	var run_id = main.run_id

	# --- the title's summary
	var summary = saver.read_summary(saver.own_path)
	check("the summary says who, how far and where", summary.get("name") == "アキ" and summary.get("place") == "石の迷宮 地下2階" and int(summary.get("level", 0)) == 1, str(summary))
	print("INFO ", saver.describe(saver.records()[0]))

	# --- after a restart
	state.set_class_stats(1)
	state.custom_growth_rates = {"str": 0.5, "dex": 0.5, "int": 0.5, "hp": 2.0}
	main = await start(saver.own_path)
	check("the game goes on where it stopped", main.current_floor == 2 and main._current_branch == 0 and state.player_name == "アキ" and state.player_class == -1)
	check("the world runs again and the curtain is gone", not paused)
	check("the same journey", main.run_id == run_id)
	check("the turn counter goes on, so waits stay as long as they were", main._turn_count == 777, str(main._turn_count))
	check("a character of one's own keeps the way they grow", state.custom_growth_rates.int == 0.9 and is_equal_approx(main.player._growth_accumulators["int"], 0.75), str(state.custom_growth_rates))
	check("the rooms of this floor are known", main._rooms == second_rooms)
	await go(main, 1, 0, true)
	check("the floor left behind is the same floor", main._map_data == first_map)
	check("with the same foes, one hurt and one gone", things("enemies") == first_foes, "%s\n%s" % [things("enemies"), first_foes])
	check("and the same things lying about", things("items") == first_items, "%s\n%s" % [things("items"), first_items])

	# --- loading must not leave floors of the abandoned future behind
	await go(main, 3, 0)
	await go(main, 1, 0, true)
	check("(a third floor is remembered now)", main._floor_caches.has("dungeon_0_floor_3"))
	await main._load_game(saver.own_path)
	check("loading forgets what came after the save", not main._floor_caches.has("dungeon_0_floor_3") and main._floor_caches.has("dungeon_0_floor_1"))

	# --- the village, its people and companions on the world map
	await go(main, 0, 0, true)
	if main._is_on_world_map: main._zoom_in_to_local_map()
	await frames(4)
	var people = things("npcs")
	main._spawn_ally_near_player({"enemy_id": "zakomushi", "enemy_name": "ポチ", "hp": 7, "max_hp": 9, "attack": 3, "defense": 1, "attack_range": 1, "is_ally": true})
	await frames(2)
	check("(a companion walks along)", alive("allies").size() == 1, str(alive("allies").size()))
	main._zoom_out_to_world_map()
	await frames(3)
	saver.save_game(main.player, main, saver.own_path)
	check("the world map is named in the summary", saver.read_summary(saver.own_path).place == "世界地図")
	main = await start(saver.own_path)
	check("the journey goes on on the world map", main._is_on_world_map)
	main._zoom_in_to_local_map()
	await frames(4)
	check("the companion is still there", alive("allies").size() == 1 and alive("allies")[0].enemy_name == "ポチ" and alive("allies")[0].hp == 7, str(alive("allies").size()))
	check("the villagers are the same people", people.size() > 0 and things("npcs").size() == people.size(), "%d %d" % [things("npcs").size(), people.size()])

	# --- the record kept by itself
	saver.begin_journey()
	await go(main, 1, 10)
	check("arriving somewhere writes a record", FileAccess.file_exists(saver.auto_path) and saver.read_summary(saver.auto_path).place == "始まりの迷宮 地下1階", str(saver.read_summary(saver.auto_path)))
	check("your own save is left alone", saver.read_summary(saver.own_path).place == "世界地図")
	main.player.hp = 0
	check("nothing is written after a death", not saver.autosave(main))
	main.player.hp = 5
	var other = await start()
	other.player.exp_to_next_level = 1 << 40
	check("another journey has another number", other.run_id != run_id)
	await go(other, 1, 10)
	var kinds = saver.records().map(func(r): return r.kind)
	check("a new journey keeps the record of the one before", kinds.size() == 3 and "前の旅の自動記録" in kinds and int(saver.read_summary(saver.old_auto_path).run_id) == run_id, str(kinds))
	await go(other, 2, 10)
	check("and does not push it out again", int(saver.read_summary(saver.old_auto_path).run_id) == run_id)

	# --- falling
	var screen = load("res://ui/death_screen.gd").new()
	root.add_child(screen)
	screen.present(other.player)
	check("the death screen offers this journey's record", screen._record_path == saver.auto_path and screen._button.text == "最後の記録からやり直す", screen._record_path)
	screen._retry()
	await frames(20)
	for i in 600:
		if not paused: break
		await process_frame
	main = get_first_node_in_group("main")
	check("trying again starts from it", main != null and main.current_floor == 2 and main._current_branch == 10 and main.run_id == other.run_id if is_instance_valid(other) else main != null and main.current_floor == 2 and main._current_branch == 10)

	# --- the title
	current_scene.free()
	var title = load("res://ui/start_menu.tscn").instantiate()
	root.add_child(title)
	current_scene = title
	await frames(3)
	check("the title puts going on first", title.buttons[0].text == "つづきから" and title.buttons[0].has_focus())
	title._on_continue_pressed()
	await frames(2)
	check("with several records it asks which", title._picker != null and title._picker.get_child_count() == 4 and not title.menu.visible)
	title._hide_records()
	await frames(2)
	check("and can be left again", title._picker == null and title.menu.visible)
	title.free()
	for file in DirAccess.get_files_at(DIR): DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR + "/" + file))
	title = load("res://ui/start_menu.tscn").instantiate()
	root.add_child(title)
	await frames(2)
	check("without a record the title is as it was", title.buttons[0].text == "はじめる" and title.buttons.size() == 3)
	title.free()
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)
