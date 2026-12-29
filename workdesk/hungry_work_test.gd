extends SceneTree

# Work on the dead with an empty stomach: the player is asked once whether to go
# on, and hunger alone no longer ends it.

const HERE := Vector2i(25, 25)

var fails := 0
var main
var player
var menu
var asked := 0
var words := ""

func _initialize(): call_deferred("run")

func check(what: String, ok: bool, seen := ""):
	print("%s %s%s" % ["PASS" if ok else "FAIL", what, "" if ok or seen == "" else " -> " + seen])
	if not ok: fails += 1

func key(code: int):
	for pressed in [true, false]:
		var event = InputEventKey.new()
		event.keycode = code; event.physical_keycode = code; event.pressed = pressed
		root.push_input(event)

# Lays a body down and sets the player to it. `reply` is called whenever the
# question is up. Returns the turns it took and the HP it cost.
func work(hunger: int, hp: int, reply: Callable, strength := 1) -> Dictionary:
	main._turn_count = 1 # nobody comes along meanwhile: a wound would end the work
	for enemy in get_nodes_in_group("enemies"): enemy.free()
	for corpse in main.corpse_manager.corpses.duplicate(): main.corpse_manager.remove_corpse(corpse)
	player.position = Vector2(HERE) * 32
	player.status_effects.clear(); player.strength = strength; player.dexterity = 1
	player.max_hp = 100; player.hp = hp; player.hunger = hunger; player.turn_counter = 100
	player.turns_since_damage = 0 # no wound closes by itself for a while
	main._current_game_state = 0; main._is_processing_action = false
	var corpse = main.corpse_manager.add_corpse("goblin", "小鬼", player.position)
	asked = 0; words = ""
	var turn = player.turn_counter
	var done = [false]
	var go = func():
		await main._handle_butcher()
		done[0] = true
	go.call()
	while not done[0]:
		if menu.visible:
			asked += 1
			words = menu.body.text
			await reply.call()
		await process_frame
	return {"turns": player.turn_counter - turn, "lost": hp - player.hp, "finished": not main.corpse_manager.corpses.has(corpse)}

func pick(option: int): return func(): menu.option_buttons[option].pressed.emit()

func free_again() -> bool: return not main._is_butchering and not main._is_processing_action and main._current_game_state == 0 and not menu.visible

func run():
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main); current_scene = main
	for i in 8: await process_frame
	main.set_process(false)
	Engine.time_scale = 20.0
	player = main.player; menu = root.get_node("GameUI").dialog_menu
	for node in get_nodes_in_group("entities"): if node != player: node.free()
	main._is_on_world_map = false; main._current_branch = 0; main.current_floor = 1
	main._traps.clear(); main._hazards.clear(); main.terrain_features.clear_all()
	for x in range(15, 36): for y in range(15, 36): main._map_data[x][y] = main.CellType.FLOOR
	player.equipment_component.equipment_data.clear()
	player.exp_to_next_level = 1 << 40
	main._setup_pathfinding(); main._calculate_fov()

	var seen = await work(100, 60, pick(0))
	check("with something in the stomach nothing is asked", asked == 0 and seen.finished and seen.turns == 30, str(seen))

	seen = await work(0, 60, pick(1))
	check("starving, it is asked before a turn has passed", asked == 1 and seen.turns == 0 and seen.lost == 0 and not seen.finished, "%d %s" % [asked, seen])
	check("with the turns and what hunger will take", "あと30ターン" in words and "最大7減る（今のHP 60）" in words and not "倒れる" in words, words)
	check("and one can act again", free_again())

	seen = await work(0, 60, pick(0))
	check("going on, it is done to the end", seen.finished and seen.turns == 30, str(seen))
	check("asked only once", asked == 1, str(asked))
	check("hunger took no more than was said", seen.lost == 7, str(seen.lost))
	check("and one can act again after that", free_again())

	seen = await work(0, 60, func(): key(KEY_ENTER))
	check("Enter goes on", seen.finished, str(seen))
	seen = await work(0, 60, func(): key(KEY_ESCAPE))
	check("the cancel key stops", not seen.finished and seen.turns == 0 and free_again(), str(seen))
	seen = await work(0, 60, func():
		if asked == 1: key(KEY_B); await process_frame
		check("B leaves the question up", menu.visible)
		menu.option_buttons[0].pressed.emit())
	check("and takes nothing from the answer", seen.finished, str(seen))

	seen = await work(1, 60, pick(1))
	check("growing hungry on the way, it is asked then", asked == 1 and seen.turns == 4 and "あと26ターン" in words, "%s %s" % [seen, words])
	check("before it has cost any HP", seen.lost <= 0 and not seen.finished, str(seen))
	seen = await work(1, 60, pick(0))
	check("and it can be finished too", seen.finished and seen.turns == 30 and asked == 1, str(seen))

	seen = await work(0, 60, pick(1), 100)
	check("work too short for hunger to bite asks nothing", asked == 0 and seen.finished, "%d %s" % [asked, seen])

	seen = await work(0, 5, func(): key(KEY_ENTER))
	check("where it could kill, that is said", "倒れるおそれ" in words, words)
	check("and Enter alone stops it", not seen.finished and seen.turns == 0, str(seen))

	# Whatever else hurts still ends it.
	var hurt = func():
		menu.option_buttons[0].pressed.emit()
		create_timer(1.0).timeout.connect(func(): player.take_damage(3))
	seen = await work(0, 60, hurt)
	check("a wound still ends it", not seen.finished and seen.turns > 0 and seen.turns < 30, str(seen))
	var stop = func():
		menu.option_buttons[0].pressed.emit()
		create_timer(1.0).timeout.connect(func(): key(KEY_B))
	seen = await work(0, 60, stop)
	check("so does B", not seen.finished and seen.turns > 0 and seen.turns < 30, str(seen))
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
