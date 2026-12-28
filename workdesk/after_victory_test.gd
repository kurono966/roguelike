extends SceneTree

# After the furnace is out: staying in the same world, or setting out again for
# a harsher one with everything the hero has.

const Heat = preload("res://world/furnace_heat.gd")
const OWN = "user://after_victory_test.cfg"
const AUTO = "user://after_victory_auto.cfg"
const OLD = "user://after_victory_auto_before.cfg"
const GO_ON = "この世界で旅を続ける"

var fails := 0
var main
var campaign
var player
var saver

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func clean():
	for path in [OWN, AUTO, OLD]:
		for file in [path, path + ".new"]: if FileAccess.file_exists(file): DirAccess.remove_absolute(ProjectSettings.globalize_path(file))

func take(scene):
	main = scene
	campaign = main.campaign
	campaign.victory_saver = func(): pass
	player = main.player
	main.set_process(false)

func texts(kind: String) -> Array: return campaign.modal.find_children("*", kind, true, false).map(func(node): return node.text)
func press(caption: String):
	for button in campaign.modal.find_children("*", "Button", true, false):
		if button.text == caption:
			button.pressed.emit()
			return
	check("there is a button %s" % caption, false, str(texts("Button")))

func key(code: int):
	var event = InputEventKey.new()
	event.keycode = code; event.pressed = true
	campaign._input(event)

func win():
	campaign.cores.assign([0, 4, 3])
	campaign.guardian_defeated = true
	campaign.furnace_quiet = true
	campaign.finish_victory()

func run():
	preload("res://actors/enemy/foe_strength.gd").on = false # counted with the kinds' own numbers; foe_strength_test has the rest
	seed(11)
	saver = root.get_node("SaveManager")
	saver.own_path = OWN; saver.auto_path = AUTO; saver.old_auto_path = OLD
	clean()
	saver.autosave_enabled = true
	var scene = load("res://world/main.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 10: await process_frame
	take(scene)
	var first_run = main.run_id
	player.exp_to_next_level = 1 << 40
	player.level = 13; player.strength = 9; player.intelligence = 13; player.gold = 777; player.level_hp_bonus = 40
	player.base_known_skills.assign(["fireball", "lightning"])
	player.equipment_component.equipment_data.clear(); player.equipment_component.bag_data.items.clear()
	player.equipment_component.equipment_data.add_item(ItemDatabase.get_item_by_id("fire_staff"))
	player.equipment_component.bag_data.add_item(ItemDatabase.get_item_by_id("golden_gummy"))
	player.notoriety = 30
	player.status_effects["poison"] = {"duration": 9, "damage": 1}
	player.hp = 3; player.turn_counter = 5747
	campaign.heat.turns = 5747
	win()
	check("coming home wins", campaign.won and campaign.is_finished() and paused)
	check("the page offers both ways", GO_ON in texts("Button") and "2周目へ旅立つ" in texts("Button") and "タイトルへ戻る" in texts("Button"), str(texts("Button")))
	key(KEY_J)
	check("and waits for a choice", is_instance_valid(campaign.modal))
	check("nothing is recorded by itself meanwhile", not saver.autosave(main))

	# --- going on
	press(GO_ON)
	await process_frame
	check("one may stay", campaign.won and not campaign.is_finished() and not paused and not is_instance_valid(campaign.modal))
	check("which is recorded", saver.read_summary(AUTO).get("going_on", false) and "冒険達成・旅の続き" in str(saver.describe({"kind": "", "summary": saver.read_summary(AUTO)})))
	check("the furnace stays out", campaign.heat.is_over() and campaign.heat.degree() == 0 and not campaign.heat_line.visible)
	campaign.visited_destinations = {"2": true, "20": true}
	campaign.show_journal()
	check("the journal is an ordinary one again", "塔へ向かう" in texts("Button") and "2周目へ旅立つ" in texts("Button") and not ("天底へ出発" in texts("Button")), str(texts("Button")))
	key(KEY_J)
	check("and closes", not is_instance_valid(campaign.modal) and not paused)
	campaign.travel(20)
	for i in 3: await process_frame
	check("the tower can be climbed", main._current_branch == 20 and main.current_floor == 1)
	campaign.show_journal()
	check("one sets out again only from home", not ("2周目へ旅立つ" in texts("Button")))
	campaign.close_journal()
	campaign.travel(2)
	main._change_floor(0, 0, true, false, main._starting_village_pos)
	for i in 3: await process_frame
	check("home again wins nothing twice", campaign.in_home() and not is_instance_valid(campaign.modal))
	main._change_floor(1, 90)
	check("the deep furnace is done with", main._current_branch != 90)
	main._change_floor(4, 2)
	for i in 3: await process_frame
	check("its other keepers still keep", campaign._find_enemy("seal_warden_2") != null)
	var kills = campaign.kills
	campaign.on_enemy_defeated(campaign._find_enemy("seal_warden_2"))
	check("and can still be beaten", campaign.cores.has(2) and campaign.kills == kills + 1 and campaign.has_way_home())
	check("newcomers still arrive", not campaign.is_finished())
	check("keeping it", saver.save_game(player, main, OWN))
	main._change_floor(0, 0, true, false, main._starting_village_pos)
	for i in 3: await process_frame
	await main._load_game(OWN)
	for i in 3: await process_frame
	check("a kept journey goes on where it was", campaign.won and campaign.going_on and not is_instance_valid(campaign.modal) and main.current_floor == 4)

	# --- a record from before there was a choice
	main._change_floor(0, 0, true, false, main._starting_village_pos)
	for i in 3: await process_frame
	campaign.going_on = false
	var saved = campaign.serialize()
	saved.erase("going_on"); saved.erase("loop")
	campaign.restore(saved)
	campaign.after_load()
	check("an old victory is asked too", campaign.is_finished() and is_instance_valid(campaign.modal) and GO_ON in texts("Button"))

	# --- setting out again
	var worn = player.equipment_component.equipment_data.items.map(func(i): return i.name)
	var bag = player.equipment_component.bag_data.items.map(func(i): return i.name)
	press("2周目へ旅立つ")
	for i in 14: await process_frame
	check("a new world opens", is_instance_valid(current_scene) and current_scene != main and not paused)
	take(current_scene)
	check("for the same hero", player.level == 13 and player.strength == 9 and player.intelligence == 13 and player.gold == 777 and player.level_hp_bonus == 40)
	check("with all they had", player.equipment_component.equipment_data.items.map(func(i): return i.name) == worn and player.equipment_component.bag_data.items.map(func(i): return i.name) == bag, str([worn, bag, player.equipment_component.equipment_data.items.map(func(i): return i.name), player.equipment_component.bag_data.items.map(func(i): return i.name)]))
	check("and all they knew", "fireball" in player.known_skills and "lightning" in player.known_skills, str(player.known_skills))
	check("rested, and unknown to anyone", player.hp == player.max_hp and player.status_effects.is_empty() and player.notoriety == 0, "%d/%d %s" % [player.hp, player.max_hp, player.status_effects])
	check("standing on free ground at home", campaign.in_home() and main._is_walkable(main.tile_map.local_to_map(player.position), true))
	check("the cores are to be found again", campaign.cores.is_empty() and not campaign.won and campaign.visited_destinations.is_empty())
	check("the furnace is hot already", campaign.heat.loop == 1 and campaign.heat.degree() == Heat.LOOP_DEGREE and campaign.heat_line.visible)
	check("another journey altogether", main.run_id != first_run and player.turn_counter == 0 and campaign.elapsed_turns == 0)
	campaign.show_journal()
	check("the journal says which", "JOURNAL　2周目" in texts("Label") and "\n".join(texts("Label")).contains("どの階も3階ぶん深い"), str(texts("Label").slice(0, 6)))
	campaign.close_journal()
	saver.autosave(main)
	check("the old world is still on record", int(saver.read_summary(OLD).get("run_id", 0)) == first_run and int(saver.read_summary(AUTO).get("loop", 0)) == 1)
	check("and the new one named for what it is", "2周目　道しるべの星 0/3" in str(SaveManagerText.of(saver, AUTO)))

	# --- what waits there
	main._change_floor(1, 0)
	for i in 3: await process_frame
	check("a floor counts as three deeper", campaign.heat.depth() == 4)
	var deeper = EnemyDatabase.get_enemy_definitions(4, 0).map(func(kind): return kind.id) + EnemyDatabase.get_enemy_definitions(7, 0).map(func(kind): return kind.id)
	var strangers = get_nodes_in_group("enemies").filter(func(e): return not e.is_npc and not e.enemy_id in deeper and e.enemy_id != "mimic").map(func(e): return e.enemy_id)
	check("its foes are those of the deep", strangers.is_empty() and get_nodes_in_group("enemies").size() > 0, str(strangers))
	main._change_floor(4, 0)
	for i in 3: await process_frame
	check("without the worst of the depths", Heat.kinds_at(main).size() > 4 and not Heat.kinds_at(main).any(func(kind): return kind.id in Heat.NEVER_EARLY))
	var orc = campaign._spawn("orc", Vector2i(25, 25))
	check("and stronger", orc.max_hp == roundi(30 * 1.4 * (1.0 + Heat.LOOP_HP)) and orc.attack_power == roundi(6 * 1.25 * (1.0 + Heat.LOOP_ATTACK)), "%d %d" % [orc.max_hp, orc.attack_power])
	main._change_floor(1, 10)
	check("the beginners' dungeon stays as it is", campaign.heat.depth() == 1 and campaign.heat.felt() == 0)
	var pack = campaign.serialize()
	campaign.heat.loop = 0
	campaign.restore(pack)
	check("the count is kept", campaign.heat.loop == 1 and campaign.heat.degree() == 5)
	main._change_floor(0, 0, true, false, main._starting_village_pos)
	for i in 3: await process_frame
	win()
	check("and it can be won again", campaign.is_finished() and "3周目へ旅立つ" in texts("Button"), str(texts("Button")))
	campaign.close_journal()
	clean()
	print("failures=%d" % fails)
	quit(1 if fails else 0)

class SaveManagerText:
	static func of(saver, path): return saver.describe({"kind": "", "summary": saver.read_summary(path)})
