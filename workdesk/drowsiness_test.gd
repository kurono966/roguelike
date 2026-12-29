extends SceneTree

# Growing tired, what that does, and sleeping it off.

const C = MapDefinitions.CellType
const HERE = Vector2i(20, 20)
const Drowsiness = preload("res://actors/drowsiness.gd")
const PlayerStats = preload("res://actors/player_stats.gd")
const Furnishing = preload("res://world/furnishing.gd")

var fails := 0
var main
var campaign
var slumber
var player

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func hall(tired := 0, floor_number := 2):
	for group in ["enemies", "npcs", "items"]: for node in get_nodes_in_group(group): node.free()
	main.world_objects.clear_all()
	main.terrain_features.clear_all()
	for tiles in [main._traps, main._burning_grass, main._frozen_tiles, main._poison_gas_tiles, main._steam_tiles, main._hazards]: tiles.clear()
	main._current_branch = 0
	main.current_floor = floor_number
	main._turn_count = 1
	for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT: main._map_data[x][y] = C.PLANK_FLOOR if x > 12 and x < 28 and y > 12 and y < 28 else C.WALL
	main.map_controller.map_data = main._map_data
	player.position = Vector2(HERE) * 32
	player.max_hp = 100; player.hp = 100; player.max_mp = 50; player.mp = 50
	player.hunger = 100
	player.status_effects.clear()
	player.drowsiness = tired
	player.nodding = Drowsiness.NODS_AFTER
	player.asleep = ""
	player.turn_counter = 0
	player.turns_since_damage = 0
	main._is_processing_action = false
	main._is_butchering = false
	main._current_game_state = main.TurnPhase.PLAYER_TURN
	main._setup_pathfinding()
	main._calculate_fov()

func foe(cell: Vector2i, still := true):
	var enemy = campaign._spawn("goblin", cell)
	if still: enemy.status_effects["paralyze"] = {"duration": 99}
	enemy.noticed_player = false
	main._calculate_fov()
	main.visibility_manager.update_entity_visibility()
	return enemy

func put(kind: String, cell: Vector2i):
	Furnishing.new(main)._put(kind, cell, 0)
	main._setup_pathfinding()
	return main.world_objects.object_at(cell)

func turns(count: int, road := false): for i in count: player.on_turn_end(road)
func states() -> Array: return Conditions.list(player, main).map(func(state): return state.id)
func state(id: String): return Conditions.list(player, main).filter(func(entry): return entry.id == id)[0]

func run():
	seed(3)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 10: await process_frame
	main.set_process(false)
	campaign = main.campaign
	slumber = campaign.slumber
	player = main.player
	player.exp_to_next_level = 1 << 40
	check("a journey begins wide awake", player.drowsiness == 0 and Drowsiness.band(player) == 0)
	growing()
	weighing()
	nodding()
	await sleeping()
	await waking()
	await beset()
	await meanwhile()
	await beds()
	await sneaking()
	await at_home()
	await refusing()
	await elsewhere()
	keeping()
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)

func growing():
	hall()
	turns(Drowsiness.EVERY * 10)
	check("a point for every six turns", player.drowsiness == 10, str(player.drowsiness))
	hall()
	player.road_steps = 0
	turns(Drowsiness.EVERY * 10 * main.travel.STEPS_A_TURN, true)
	check("on the road as slowly as hunger", player.drowsiness == 10, str(player.drowsiness))
	hall(99)
	turns(Drowsiness.EVERY * 3)
	check("never more than the limit", player.drowsiness == Drowsiness.LIMIT)
	for step in [[59, "眠い", 1], [79, "とても眠い", 2], [99, "眠気の限界", 3]]:
		hall(step[0])
		main._is_resting = true
		turns(Drowsiness.EVERY)
		check("%s: it is said and shown, and what goes on by itself stops" % step[1], Drowsiness.band(player) == step[2] and state("sleepy").name == step[1] and not main._is_resting)
	hall(30)
	check("before that nothing is shown among the conditions", not "sleepy" in states())

func weighing():
	hall()
	var well = PlayerStats.get_raw_hit_rate(player)
	player.drowsiness = 60
	check("sleepy: blows still land as well as ever", is_equal_approx(PlayerStats.get_raw_hit_rate(player), well))
	player.drowsiness = 80
	check("very sleepy: one in ten goes astray", is_equal_approx(PlayerStats.get_raw_hit_rate(player), well - 0.1))
	player.drowsiness = 100
	check("at the limit: one in five", is_equal_approx(PlayerStats.get_raw_hit_rate(player), well - 0.2))
	var healed = {}
	var back = {}
	for tired in [0, 60]:
		hall(tired)
		player.max_hp = 1000; player.hp = 100; player.max_mp = 900; player.mp = 0
		player.turns_since_damage = 50
		for i in 240:
			turns(1)
			player.drowsiness = tired
			if i == 11: healed[tired] = player.hp - 100
			player.hunger = 100
		back[tired] = player.mp
	check("wounds close half as fast", healed[0] == 600 and healed[60] == 300, str(healed))
	check("and magic comes back half as fast", back[0] >= 10 and back[60] * 2 in [back[0] - 1, back[0], back[0] + 1], str(back))

func nodding():
	hall(100)
	turns(Drowsiness.NODS_AFTER - 1)
	check("at the limit one can hold out for a while", not player.has_status_effect("sleep") and state("sleepy").turns == 1)
	turns(1)
	check("then one nods off", player.has_status_effect("sleep") and player.status_effects.sleep.duration == Drowsiness.NODS_FOR)
	turns(Drowsiness.NODS_FOR)
	check("and is up again, a little less tired", not player.has_status_effect("sleep") and player.drowsiness <= 93 and player.drowsiness >= 88, str(player.drowsiness))
	hall(100)
	foe(HERE + Vector2i(4, 0))
	turns(Drowsiness.NODS_AFTER * 2)
	check("not with a foe before one's eyes", not player.has_status_effect("sleep") and player.nodding == Drowsiness.NODS_AFTER)
	hall(40)
	player.decay_sleep_timer = 5
	check("the rebound of the collapse is not called the same", state("drowsy").name == "崩壊の反動")
	player.decay_sleep_timer = -1

func sleeping():
	for lies in [["ground", null, 25, 45], ["campfire", "campfire", 10, 60], ["hay", "hay", 10, 60], ["bed", "bed", 0, 35]]:
		hall(70)
		if lies[1] == "campfire": main.world_objects._spawn({"kind": "campfire", "x": HERE.x + 1, "y": HERE.y, "variant": 0, "discovered": true})
		elif lies[1] != null: put(lies[1], HERE)
		var turn = main._turn_count
		check("one can lie down (%s)" % lies[0], await slumber.lie_down())
		check("sleep there goes as far as it can (%s)" % lies[0], player.drowsiness == lies[2] and main._turn_count - turn == lies[3], "%d after %d" % [player.drowsiness, main._turn_count - turn])
		check("and leaves one up and ready (%s)" % lies[0], player.asleep == "" and not main._is_processing_action and not main._is_butchering and main._current_game_state == main.TurnPhase.PLAYER_TURN and not slumber.is_asleep())
	hall(100)
	put("bed", HERE)
	player.hp = 40; player.mp = 10
	await slumber.lie_down()
	check("one is less hungry than after as long awake", player.hunger == 98, str(player.hunger))
	check("and better for it", player.hp > 40 and player.mp > 10)
	hall(70)
	campaign.elapsed_turns = 0
	var night = campaign.heat.turns
	await slumber.lie_down()
	check("the hours go by as ever", campaign.elapsed_turns == 45, str(campaign.elapsed_turns))
	check("the night deepens with every turn of it", campaign.heat.turns - night == player.slept and player.slept == 45, "%d %d" % [campaign.heat.turns - night, player.slept])
	hall(70)
	check("Q rests, and does not sleep", player.asleep == "")

func waking():
	# --- by a key
	hall(70)
	slumber.lie_down()
	await process_frame
	await process_frame
	check("asleep, that is shown", slumber.is_asleep() and state("asleep").name == "睡眠中")
	var key = InputEventKey.new()
	key.keycode = KEY_W
	key.pressed = true
	main.input_handler._unhandled_input(key)
	await create_timer(0.3).timeout
	check("any key wakes", not slumber.is_asleep() and player.drowsiness > 25 and main._current_game_state == main.TurnPhase.PLAYER_TURN, str(player.drowsiness))
	# --- by pain
	hall(70)
	slumber.lie_down()
	await process_frame
	player.take_damage(3)
	await create_timer(0.3).timeout
	check("so does pain", not slumber.is_asleep() and player.drowsiness > 40, str(player.drowsiness))
	# --- whatever breaks off a dream leaves nothing of it
	check("nothing is left of the dream", slumber._dream == null and player.asleep == "")
	# --- by what other things break off
	hall(70)
	slumber.lie_down()
	await process_frame
	main._is_butchering = false
	await create_timer(0.3).timeout
	check("whatever breaks off long work wakes as well", not slumber.is_asleep())

# How a sleep ends with a goblin about: "heard", "struck", "slept".
var seen_asleep := false

func beset():
	Engine.time_scale = 20.0
	var ends = {}
	var ok = true
	var seen = false
	var spared = true
	for place in ["ground", "bed"]:
		ends[place] = {"heard": 0, "struck": 0, "slept": 0, "refused": 0}
		for i in 40:
			# A wall it has to come around: nobody lies down with a foe in sight.
			var at = HERE + Vector2i(7, 0)
			hall(90)
			var end = await behind_a_wall(place, at)
			ends[place][end] += 1
			seen = seen or seen_asleep
			if end == "struck" and player.hp >= player.max_hp: ok = false
			if end == "heard" and player.hp < player.max_hp: spared = false
	Engine.time_scale = 1.0
	var ground = ends.ground
	var bed = ends.bed
	check("a foe that comes up is sometimes heard, and sometimes strikes first", ground.heard > 3 and ground.struck > 3 and ground.slept + ground.refused == 0, str(ground))
	check("in a bed one sleeps more soundly, and is struck more often", bed.struck > ground.struck and bed.slept + bed.refused == 0, str(ends))
	check("the blow on a sleeper lands even from one who always misses", ok)
	check("heard in time, nothing has happened yet", spared)
	check("foes are not seen with one's eyes shut", not seen)
	check("and are, once awake", get_nodes_in_group("enemies")[0].visible)

func behind_a_wall(place: String, at: Vector2i) -> String:
	for y in range(13, 24): main._map_data[HERE.x + 5][y] = C.WALL
	main.map_controller.map_data = main._map_data
	main._setup_pathfinding()
	var goblin = foe(at, false)
	goblin.hit_rate = 0.0 # it would miss anybody awake
	goblin.attack_power = 9
	goblin.last_known_player_pos = HERE
	goblin.noticed_player = true
	seen_asleep = false
	slumber._sleep(place)
	if player.asleep == "": return "refused"
	while player.asleep != "" or main._is_processing_action:
		if player.asleep != "" and goblin.visible: seen_asleep = true
		await process_frame
	var why: String = slumber._woken_by
	return "heard" if why.contains("気配") else "struck" if why.contains("寝込み") else "slept"

# Residents and foes go about their business, turn by turn.
func meanwhile():
	hall(60)
	Engine.time_scale = 20.0
	var home = Rect2i(HERE + Vector2i(-6, -6), Vector2i(4, 4))
	var npc = resident("villager", "村人", home, HERE + Vector2i(-5, -5))
	var been = {}
	var clock = campaign.elapsed_turns
	slumber._sleep("ground")
	while player.asleep != "":
		been[main.tile_map.local_to_map(npc.position)] = true
		await process_frame
	Engine.time_scale = 1.0
	check("a turn passes for each one asleep", campaign.elapsed_turns - clock == player.slept and player.slept == 35, "%d %d" % [campaign.elapsed_turns - clock, player.slept])
	check("and residents walk about meanwhile", been.size() > 3, str(been.size()))

func resident(id: String, called: String, home: Rect2i, at: Vector2i):
	var npc = main._spawn_single_npc(EnemyDatabase.get_enemy_def(id), Vector2(at) * 32)
	npc.enemy_name = called
	npc.home_rect = home
	return npc

func beds():
	var home = Rect2i(HERE - Vector2i(3, 3), Vector2i(7, 7))
	hall(70)
	var bed = put("bed", HERE + Vector2i.RIGHT)
	var owner = resident("villager", "村人", home, HERE + Vector2i(-3, -3))
	owner.affection = 0
	check("a stranger is not lent a bed", not await main.world_objects.interact(bed) and player.drowsiness == 70)
	owner.affection = 20
	check("one who did a favour is", await main.world_objects.interact(bed) and player.drowsiness == 0, str(player.drowsiness))
	check("and lies in it, not beside it", main.tile_map.local_to_map(player.position) == HERE + Vector2i.RIGHT)
	hall(70)
	bed = put("bed", HERE + Vector2i.RIGHT)
	owner = resident("villager", "村人", home, HERE + Vector2i.RIGHT)
	owner.affection = 100
	check("not while they lie in it themselves", not await main.world_objects.interact(bed) and player.drowsiness == 70)
	owner.free()
	check("a bed nobody owns is free to use", await main.world_objects.interact(bed) and player.drowsiness == 0)
	# --- at the inn
	hall(70, 0)
	bed = put("bed", HERE + Vector2i.RIGHT)
	resident("villager", "宿の主人", home, HERE + Vector2i(-3, -3))
	player.gold = 0
	var dialog = root.get_node("GameUI").dialog_menu
	main.world_objects.interact(bed)
	await process_frame
	check("the innkeeper asks to be paid", dialog.visible)
	dialog.option_selected.emit(campaign.open_sky.inn_offers(get_nodes_in_group("npcs")[0])[0])
	dialog.hide()
	await create_timer(0.2).timeout
	check("without money there is no bed", player.drowsiness == 70 and not main._is_processing_action)
	player.gold = 100
	var keeper = get_nodes_in_group("npcs")[0]
	var sky = campaign.open_sky
	campaign.elapsed_turns = 480 + 320 # eight in the evening
	player.hp = 40
	main.world_objects.interact(bed)
	await process_frame
	dialog.option_selected.emit(sky.inn_offers(keeper)[0])
	dialog.hide()
	await create_timer(0.3).timeout
	check("paid for, one lies in it", player.asleep == "inn" and player.gold < 100 and main.tile_map.local_to_map(player.position) == HERE + Vector2i.RIGHT)
	var key = InputEventKey.new()
	key.keycode = KEY_W
	key.pressed = true
	main.input_handler._unhandled_input(key)
	await create_timer(0.3).timeout
	var left = player.gold
	check("woken before morning, the bed is still theirs", player.asleep == "" and sky.has_bed() and sky.inn_offers(keeper) == [sky.BACK] and player.hp < 100, str(player.hp))
	check("that is kept in the save", sky.pack().paid == sky.paid and not sky.paid.is_empty())
	Engine.time_scale = 20.0
	var until = int(sky.paid.until)
	var clock = campaign.elapsed_turns
	check("and is slept on in for nothing", await main.world_objects.interact(bed) and player.gold == left and not sky.has_bed())
	Engine.time_scale = 1.0
	check("turn by turn, until morning", campaign.elapsed_turns == until and player.slept == until - clock and sky.phase() == "morning", "%d %d %s" % [campaign.elapsed_turns, until, sky.phase()])
	check("a whole night takes all tiredness away, and heals", player.drowsiness == 0 and player.hp == player.max_hp)

# A house of two rooms in the hall: the bed in one, the way out in the other.
const HOUSE = Rect2i(15, 16, 11, 7)
const BED = Vector2i(17, 19)
const INNER = Vector2i(19, 19)
const OUTER = Vector2i(25, 19)
const KITCHEN = Vector2i(23, 18)

func house(called := "村人", tired := 70, floor_number := 0):
	hall(tired, floor_number)
	campaign.open_sky.held = {"hour": 12.0, "weather": "clear"}
	campaign.open_sky.paid = {}
	for x in range(HOUSE.position.x, HOUSE.end.x): for y in range(HOUSE.position.y, HOUSE.end.y):
		if x in [HOUSE.position.x, INNER.x, HOUSE.end.x - 1] or y in [HOUSE.position.y, HOUSE.end.y - 1]: main._map_data[x][y] = C.WOOD_WALL
	for door in [INNER, OUTER]: main._map_data[door.x][door.y] = C.DOOR_CLOSED
	main._setup_pathfinding()
	player.position = Vector2(BED + Vector2i.DOWN) * 32
	var npc = resident("villager", called, HOUSE, KITCHEN)
	npc.affection = 0
	npc.theft_anger = 0.0
	main._calculate_fov()
	return [put("bed", BED), npc]

# Asleep until they wake; `at` is where the resident goes once that has begun.
func sleep_in(bed, npc = null, at := Vector2i.ZERO) -> String:
	Engine.time_scale = 20.0
	main.world_objects.interact(bed)
	for i in 3: await process_frame
	if player.asleep == "": 
		Engine.time_scale = 1.0
		return "refused"
	if npc: npc.position = Vector2(at) * 32
	while player.asleep != "" or main._is_processing_action: await process_frame
	Engine.time_scale = 1.0
	return slumber._woken_by

func sneaking():
	var things = house()
	var bed = things[0]
	var npc = things[1]
	npc.status_effects["paralyze"] = {"duration": 999} # stays in the other room
	check("the list says whose it is, and that nobody sees", slumber.whose(bed) == "村人のもの・だれも見ていない" and "だれも見ていない" in main.world_objects.describe(bed), slumber.whose(bed))
	var how = await sleep_in(bed)
	check("unseen, one sleeps in a stranger's bed", player.drowsiness == 0 and "ぐっすり" in how and npc.affection == 0, "%s %d" % [how, player.drowsiness])
	check("and nothing is remembered of it", slumber._host == null and slumber._found_by == null)
	# --- seen beforehand
	things = house()
	things[1].position = Vector2(BED + Vector2i(1, -2)) * 32
	check("seen by them, one cannot", slumber.whose(things[0]) == "村人のもの・見られている" and await sleep_in(things[0]) == "refused" and player.drowsiness == 70, slumber.whose(things[0]))
	things[1].position = Vector2(KITCHEN) * 32
	var other = resident("villager", "隣の人", Rect2i(1, 1, 3, 3), BED + Vector2i(1, -2))
	check("somebody from another house does not mind", slumber.watchers(BED).is_empty())
	other.enemy_id = "guard"
	check("a guard does", slumber.watchers(BED) == [other])
	# --- found
	things = house()
	npc = things[1]
	how = await sleep_in(things[0], npc, BED + Vector2i(1, -2))
	check("found, one is shaken awake", how == "村人に叩き起こされた！" and player.drowsiness > 40, "%s %d" % [how, player.drowsiness])
	check("they come up to the bed for it", MapDefinitions.steps(main.tile_map.local_to_map(npc.position), BED) == 1)
	check("think less of one, and will remember", npc.affection == -15 and int(npc.get_meta("thefts_seen", 0)) == 1 and npc.is_npc and player.hp == player.max_hp)
	check("the next turn is the player's", main._current_game_state == main.TurnPhase.PLAYER_TURN and not main._is_processing_action and not main._is_butchering)
	things = house()
	npc = things[1]
	npc.theft_anger = 1.2
	await sleep_in(things[0], npc, BED + Vector2i(1, -2))
	check("some lose their temper", npc.is_in_group("enemies") and not npc.is_npc)
	# --- up before they are there
	things = house()
	npc = things[1]
	main.world_objects.interact(things[0])
	for i in 3: await process_frame
	slumber._found_by = npc
	main._is_butchering = false
	await create_timer(0.3).timeout
	check("waking up in time does not make it unseen", player.asleep == "" and npc.affection == -15, str(npc.affection))
	# --- a friend
	things = house()
	things[1].affection = 40
	check("a friend's bed is lent as before", slumber.whose(things[0]) == "村人が貸してくれる" and "ぐっすり" in await sleep_in(things[0], things[1], BED + Vector2i(1, -2)) and things[1].affection == 40)
	# --- the inn
	things = house("宿の主人")
	npc = things[1]
	player.gold = 0
	var dialog = root.get_node("GameUI").dialog_menu
	var asked = []
	for step in [0, 1]:
		if step == 1: npc.position = Vector2(BED + Vector2i(1, -2)) * 32
		main.world_objects.interact(things[0])
		await process_frame
		asked.append(dialog.visible)
		dialog.option_selected.emit(slumber.SNEAK)
		dialog.hide()
		for i in 3: await process_frame
		asked.append(player.asleep)
		if step == 0: npc.position = Vector2(BED + Vector2i(1, -2)) * 32
		await create_timer(0.5).timeout
		if step == 0: asked.append(slumber._woken_by)
	check("at the inn one may do without paying, while the innkeeper is not there", asked == [true, "bed", "宿の主人に叩き起こされた！", true, ""], str(asked))

# The people of a house go through its doors, and out of it by day.
func at_home():
	var things = house()
	var npc = things[1]
	player.position = Vector2(HERE + Vector2i(-7, 7)) * 32
	main._calculate_fov()
	npc.set_meta("errand", {"to": BED})
	var been = []
	for i in 12:
		await main.turn_manager.process_enemy_turns()
		been.append(main.tile_map.local_to_map(npc.position))
		if BED in been: break
	check("they go through the doors of their house", BED in been and INNER in been, str(been))
	check("and shut them again", main._map_data[INNER.x][INNER.y] == C.DOOR_CLOSED and main._map_data[OUTER.x][OUTER.y] == C.DOOR_CLOSED)
	var spent = {"out": 0, "home": 0}
	var stayed = true
	for hour in [12.0, 21.0]:
		campaign.open_sky.held = {"hour": hour, "weather": "clear"}
		for i in 500:
			campaign.elapsed_turns += 1
			await main.turn_manager.process_enemy_turns()
			var home = HOUSE.has_point(main.tile_map.local_to_map(npc.position))
			if hour == 12.0: spent["home" if home else "out"] += 1
			elif i > 60 and not home: stayed = false
	check("by day they are out for some of the time", spent.out > 50 and spent.home > 50, str(spent))
	check("in the evening they come home and stay there", stayed)
	var keeper = resident("merchant", "商人", HOUSE, KITCHEN)
	npc.free()
	campaign.open_sky.held = {"hour": 12.0, "weather": "clear"}
	var left = false
	for i in 400:
		await main.turn_manager.process_enemy_turns()
		left = left or not HOUSE.has_point(main.tile_map.local_to_map(keeper.position))
	check("who keeps a shop does not leave it", not left)
	campaign.open_sky.held = {}

func refusing():
	hall(30)
	check("not sleepy enough for the ground", not await slumber.lie_down() and player.drowsiness == 30)
	put("bed", HERE)
	check("but for a bed", await slumber.lie_down() and player.drowsiness == 0)
	hall(70)
	foe(HERE + Vector2i(3, 0))
	check("not with a foe in sight", slumber.refusal("ground") != "" and not await slumber.lie_down())
	hall(70)
	player.hunger = 0
	check("not starving", slumber.refusal("ground") != "")
	hall(70)
	main._poison_gas_tiles[HERE] = {"turns_remaining": 5, "density": 1.0}
	check("not in a cloud of gas", slumber.refusal("ground") != "")
	hall(70)
	player.status_effects["poison"] = {"duration": 5, "damage": 1}
	check("not with poison in one's veins", slumber.refusal("ground") != "")
	hall(70)
	player.is_on_water = true
	check("not in the water", slumber.refusal("ground") != "")
	player.is_on_water = false
	check("anywhere else", slumber.refusal("ground") == "")

func elsewhere():
	hall(70)
	main.world_objects._spawn({"kind": "well", "x": HERE.x + 1, "y": HERE.y, "variant": 0, "discovered": true})
	await main.world_objects.interact(main.world_objects.object_at(HERE + Vector2i.RIGHT))
	check("a drink from a well clears the head a little", player.drowsiness == 55, str(player.drowsiness))
	hall(0)
	var panel = root.get_node("PlayerUi")
	panel.update_drowsiness(82, 100, 2)
	check("how tired one is stands in the panel", panel.sleep_val_label.text == "82/100")
	var help = FileAccess.get_file_as_string("res://ui/help_ui.gd")
	check("and the help tells about it", "[b]眠気:[/b]" in help and "Shift+Q" in help)

func keeping():
	hall(73)
	player.nodding = 7
	var saver = root.get_node("SaveManager")
	var data = saver.player_data(player)
	player.drowsiness = 0
	player.nodding = 20
	main._deserialize_player(player, data)
	check("it is kept with the journey", player.drowsiness == 73 and player.nodding == 7)
	data.erase("drowsiness")
	data.erase("nodding")
	main._deserialize_player(player, data)
	check("an older journey goes on wide awake", player.drowsiness == 0 and player.nodding == Drowsiness.NODS_AFTER)
