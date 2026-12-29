extends SceneTree

# What money is for and where it comes from: purses and finds underground, a
# smith in every village, work on gear, a wider bag, lessons, and saving it all.

const Placement = preload("res://world/placement.gd")
const SAVE = "user://village_works_test.cfg"
const PEOPLE = {"smith": ["guard", "鍛冶屋"], "merchant": ["merchant", "商人"], "mage": ["stray_mage", "はぐれ魔道士"],
	"swordsman": ["wanderer_swordsman", "放浪の剣士"], "guard": ["guard", "村の守備隊"], "farmer": ["villager", "農夫"]}
var fails := 0
var main
var ui
var W
var P

func _initialize(): call_deferred("run")

func check(what: String, ok: bool, detail = ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok else " -> " + str(detail)))
	if not ok: fails += 1

func idle():
	for i in 200:
		await process_frame
		if main._current_game_state == main.TurnPhase.PLAYER_TURN and not main._is_processing_action: return

func press(code: Key):
	for down in [true, false]:
		var event = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await process_frame
	await process_frame

var _next := 0
func person(role: String):
	var npc = main._spawn_single_npc(EnemyDatabase.get_enemy_def(PEOPLE[role][0]), Vector2(10 + _next, 6) * 32)
	_next += 1
	npc.enemy_name = PEOPLE[role][1]
	return npc

func smiths() -> Array: return get_nodes_in_group("npcs").filter(func(n): return not n.is_queued_for_deletion() and ResidentLore.role_of(n) == "smith")
func bag(): return P.equipment_component.bag_data
func worn(): return P.equipment_component.equipment_data
func log_text() -> String: return root.get_node("LogUI").log_rich_label.get_parsed_text()

func gear(id: String, rarity := 2) -> BaseItem:
	var item = EquipmentGenerator.enhance_item(ItemDatabase.get_item_by_id(id), 4, rarity)
	while item.rarity != rarity: item = EquipmentGenerator.enhance_item(ItemDatabase.get_item_by_id(id), 4, rarity)
	return item

func go(floor_number: int, branch: int):
	await idle()
	main._change_floor(floor_number, branch, false)
	for i in 60:
		await process_frame
		if main.current_floor == floor_number and main._current_branch == branch: break
	check("floor %d of %d is reached" % [floor_number, branch], main.current_floor == floor_number and main._current_branch == branch)
	for i in 3: await process_frame

func fallen(id: String, titles := {}):
	var foe = main.EnemyScene.instantiate()
	foe.apply_behavior_definition(EnemyDatabase.get_enemy_def(id)) if foe.has_method("apply_behavior_definition") else null
	foe.enemy_id = id
	foe.enemy_name = id
	foe.titles = titles
	W.on_fallen(foe)
	foe.free()

func run():
	root.size = Vector2i(1152, 648)
	seed(5)
	root.get_node("GameState").set_class_stats(0)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main); current_scene = main
	for i in 12: await process_frame
	ui = root.get_node("GameUI"); W = main.campaign.works; P = main.player; W.rng.seed = 7

	# --- a smith in every village
	check("the first place is a village", W.in_village())
	for i in 3: await main._end_player_turn(-1, "wait")
	check("the village has its smith", smiths().size() >= 1 and W.smiths.has(W._village()), smiths().size())
	for npc in smiths(): npc.free()
	for i in 2: await main._end_player_turn(-1, "wait")
	check("nobody takes the place of one who is gone", smiths().is_empty())
	W.smiths.clear()
	await main._end_player_turn(-1, "wait")
	var smith = smiths()[0] if not smiths().is_empty() else null
	check("a travelling smith comes where there is none", smith != null and smith.enemy_name == W.SMITH)
	if smith:
		var cell = main.tile_map.local_to_map(smith.position)
		var here = main.tile_map.local_to_map(P.position)
		check("they stand where one can walk to, not before one's eyes", not main._astar_grid.get_id_path(here, cell).is_empty() and MapDefinitions.steps(cell, here) >= W.OUT_OF_SIGHT - 1, cell)
		check("they deal in goods as well", VillageTrade.is_shopkeeper(main, smith))

	# --- money underground
	P.gold = 0
	W.told = false
	for i in 60: fallen("zakomushi")
	check("a beetle carries no money", P.gold == 0)
	for i in 60: fallen("goblin")
	check("goblins now and then do", P.gold > 60 and P.gold < 300, P.gold)
	check("what money is for is said once", W.told and log_text().count("お金は村で使える") == 1)
	P.gold = 0
	fallen("orc", {"prefix": "swift", "suffix": "", "raging": false, "told": true})
	check("one with a title always does, and twice as much", P.gold >= 10 and P.gold <= 22, P.gold)
	P.gold = 0
	fallen("seal_warden_0")
	check("a star's keeper guards an offering", P.gold == W.WARDEN_PURSE, P.gold)

	# --- the work itself
	var people = {}
	for role in PEOPLE: people[role] = person(role)
	check("each offers what is theirs", W.offers(people.smith) == [W.FORGE] and W.offers(people.mage) == [W.LEARN] and W.offers(people.swordsman) == [W.LEARN] and W.offers(people.guard) == [W.LEARN]
		and W.offers(people.merchant).size() == 1 and "120G" in W.offers(people.merchant)[0] and W.offers(people.farmer).is_empty(), W.offers(people.merchant))
	for grid in [bag(), worn()]: for item in grid.items.duplicate(): grid.remove_item(item)
	var sword = gear("long_sword"); var shield = gear("round_shield", 0); var part = ItemDatabase.get_item_by_id("slime_leg")
	part.ensure_connectors()
	check("gear goes on", worn().place_item(sword, 0, 0) and bag().add_item(shield) and bag().add_item(part) and bag().add_item(ItemDatabase.get_item_by_id("potion")))
	VillageTrade.open_shop(main, people.smith)
	check("only gear lies on the bench, worn first", W.pieces().map(func(p): return p.item) == [sword, shield, part], W.pieces().size())
	var work = W.jobs(people.smith, sword)
	var kinds = {}
	for job in work: kinds[job.kind] = kinds.get(job.kind, 0) + 1
	check("three ways to strike it anew", kinds.reforge == 3, kinds)
	check("every other colour, and prism, for each port", kinds.colour == sword.connectors.size() * 4, kinds)
	check("four colours for a new port", kinds.get("port", 0) == (4 if sword.connectors.size() < 3 else 0), kinds)
	check("the offers do not change by asking again", W.jobs(people.smith, sword).map(func(j): return j.title) == work.map(func(j): return j.title))
	check("three different outcomes", work.slice(0, 3).map(func(j): return W._affixes(j.item)).reduce(func(a, b): return a if a.has(b) else a + [b], []).size() == 3)
	for job in work.slice(0, 3): check("a reforged piece keeps rarity, level, shape and ports", job.item.rarity == sword.rarity and job.item.generated_level == sword.generated_level and job.item.shape == sword.shape and job.item.connectors == sword.connectors)
	check("a monster's part is not struck anew", W.jobs(people.smith, part).all(func(j): return j.kind != "reforge"))
	check("a plain piece can become a fine one", W.jobs(people.smith, shield)[0].item.rarity == 1 and W.jobs(people.smith, shield)[0].item.prefix_name != "")
	var piece = W.pieces()[0]
	P.gold = 10
	check("no money, no work", W.job_refusal(work[0]) != "" and not W.do_job(people.smith, piece, work[0]) and P.gold == 10)
	P.gold = 5000
	var emitted = [0]
	worn().grid_changed.connect(func(): emitted[0] += 1)
	var before = GearSwap.measure(P, worn(), bag())
	var foretold = W.outcome(piece, work[0]).map(func(c): return c.text)
	check("it is struck anew", W.do_job(people.smith, piece, work[0]))
	check("it stays where it was, as was shown", worn().items == [sword] and sword.grid_position == Vector2i.ZERO and sword.name == work[0].item.name and GearSwap.facts(sword) == GearSwap.facts(work[0].item))
	check("what was foretold came true", GearSwap.changes(before, GearSwap.measure(P, worn(), bag()), []).map(func(c): return c.text) == foretold, foretold)
	check("the price is paid, and goes into the smith's purse", P.gold == 5000 - work[0].price and int(people.smith.trade_state.purse) >= work[0].price)
	check("the hero is told of it", emitted[0] == 1, emitted[0])
	var paint = W.jobs(people.smith, sword).filter(func(j): return j.kind == "colour" and j.port.color != "prism")[0]
	W.do_job(people.smith, piece, paint)
	check("a port takes the colour", sword.connectors == paint.item.connectors)
	var rainbow = W.jobs(people.smith, sword).filter(func(j): return j.kind == "colour" and j.port.color == "prism")[0]
	check("prism costs far more", rainbow.price == W.PRISM_PRICE)
	W.do_job(people.smith, piece, rainbow)
	check("one prism to a piece", W.jobs(people.smith, sword).all(func(j): return j.kind != "colour" or j.port.color != "prism"))
	var small = W.pieces()[1]
	while shield.connectors.size() < W.MOST_PORTS:
		var had = shield.connectors.size()
		var add = W.jobs(people.smith, shield).filter(func(j): return j.kind == "port")
		check("a port costs more each time", add.size() == 4 and add[0].price == W.PORT_PRICES[had], add.size())
		W.do_job(people.smith, small, add[1])
		check("the new port is at an open edge", shield.connectors.size() == had + 1 and not shield.shape.has(shield.connectors.back().cell + shield.connectors.back().direction))
	var spots = shield.connectors.map(func(port): return [port.cell, port.direction])
	check("no two ports in one place, and no fourth", spots[0] != spots[1] and spots[1] != spots[2] and spots[0] != spots[2] and W.jobs(people.smith, shield).all(func(j): return j.kind != "port"))
	# Nothing can be bought, worked on and sold again for a profit.
	var worst = 0.0
	for id in ["long_sword", "round_shield", "leather_armor", "ring", "mage_robe", "wooden_bow"]:
		for rarity in 5:
			for k in 3:
				var item = gear(id, rarity)
				for job in W.jobs(people.smith, item): worst = maxf(worst, (VillageTrade.base_price(job.item) - VillageTrade.base_price(item)) * 0.45 - job.price * 0.8)
	check("no work pays for itself at the shop", worst <= 0.0, worst)

	# --- the bag
	P.gold = 100
	check("a wider bag costs money", not W.widen_bag(people.merchant) and bag().size == Vector2i(10, 4))
	P.gold = 1000
	var places = bag().items.map(func(item): return item.grid_position)
	for i in 3: check("the bag grows", W.widen_bag(people.merchant) and bag().size == Vector2i(12 + i * 2, 4))
	check("three times and no more", P.gold == 1000 - 120 - 260 - 450 and not W.widen_bag(people.merchant) and W.offers(people.merchant).is_empty(), P.gold)
	check("what lies in it stays put", bag().items.map(func(item): return item.grid_position) == places)
	check("the new room can be used", bag().place_item(ItemDatabase.get_item_by_id("ether"), 15, 3))
	ui.toggle_ui()
	for i in 4: await process_frame
	check("the screen shows all of it, inside the window", ui.unified_ui.bag_view.size == Vector2(16, 4) * ui.unified_ui.bag_view.cell_size and ui.unified_ui._layout.get_global_rect().position.x >= 0 and ui.unified_ui._layout.get_global_rect().end.x <= 1152, ui.unified_ui._layout.get_global_rect())
	ui.toggle_ui()
	await process_frame

	# --- lessons
	var taught = W.lessons(people.mage)
	check("three spells from a mage", taught.size() == 3 and taught.all(func(l): return l.id in W.MAGIC))
	check("three arts from a swordsman", W.lessons(people.swordsman).all(func(l): return l.id in W.TEACHERS.swordsman))
	check("the same ones each time", W.lessons(people.mage).map(func(l): return l.id) == taught.map(func(l): return l.id))
	VillageTrade.open_shop(main, people.mage)
	main.campaign.elapsed_turns += 1000
	VillageTrade.open_shop(main, people.mage)
	check("even when the goods are laid out anew", W.lessons(people.mage).map(func(l): return l.id) == taught.map(func(l): return l.id))
	check("every skill to be learnt has a teacher", P.SKILL_LEARNING_REQUIREMENTS.keys().all(func(id): return W.TEACHERS.values().any(func(list): return list.has(id))))
	for list in W.TEACHERS.values(): check("and nothing else is taught", list.all(func(id): return P.SKILL_LEARNING_REQUIREMENTS.has(id) and not SkillDatabase.get_skill_by_id(id).is_empty()))
	check("the hardest cost the most", W.lesson_price("meteor") > 300 and W.lesson_price("blank_shot") < 160, [W.lesson_price("meteor"), W.lesson_price("blank_shot")])
	P.level = 20; P.intelligence = 30
	check("what is not missing costs nothing extra", W.lesson_price("fireball") <= W.LESSON_PRICE + W.LESSON_PER_POINT, W.lesson_price("fireball"))
	P.level = 1; P.intelligence = 2
	var lesson = W.lessons(people.mage)[0]
	P.gold = lesson.price - 1
	check("no money, no lesson", not W.learn(people.mage, lesson))
	P.gold = lesson.price
	check("a lesson is learnt for good", W.learn(people.mage, lesson) and P.base_known_skills.has(lesson.id) and P.known_skills.has(lesson.id) and P.gold == 0)
	P.gold = 9999
	check("nobody pays twice", W.lesson_refusal(lesson) != "" and not W.learn(people.mage, lesson) and P.gold == 9999)

	# --- the screen
	await idle()
	var turn = main._turn_count
	ui.open_workshop(main, people.smith)
	await process_frame
	var screen = ui.workshop_ui
	check("the bench opens", ui.is_trade_visible and screen.rows[0].size() == 3 and screen.side == screen.PIECES and not main.campaign.goal_lines.visible, screen.rows[0].size())
	check("the work for the first piece is laid out", screen.rows[1].size() == W.jobs(people.smith, sword).size())
	await press(KEY_DOWN)
	check("another piece, other work", screen.index[0] == 1 and screen.rows[1].size() == W.jobs(people.smith, shield).size() and screen.bench().item == shield)
	await press(KEY_ENTER)
	check("Enter goes over to the work", screen.side == screen.JOBS and screen.bench().item == shield and "打ち直す" in screen.item_name.text, screen.item_name.text)
	var gold = P.gold
	var price = screen.current().price
	var named = screen.current().item.name
	await press(KEY_ENTER)
	check("Enter pays for it", P.gold == gold - price and shield.name == named and screen.visible)
	await press(KEY_LEFT)
	check("back to the gear", screen.side == screen.PIECES)
	screen._hover(screen.PIECES, 0)
	check("the pointer does not change the piece in passing", screen.index[0] == 1)
	screen.lists[0].get_child(0).pressed.emit()
	check("a click takes the piece and goes over to the work", screen.bench().item == sword and screen.side == screen.JOBS, screen.index)
	check("worn gear shows what it would change", "いまの並びでは" in screen.item_text.text, screen.item_text.text)
	await press(KEY_ESCAPE)
	await idle()
	check("leaving takes one turn", not ui.is_trade_visible and main._turn_count == turn + 1, main._turn_count - turn)
	ui.open_workshop(main, people.swordsman)
	await process_frame
	check("a teacher's lessons and what is known", screen.teaching and screen.rows[0].size() == 3 and screen.rows[1].size() == P.known_skills.size())
	check("no colour marks in a lesson's words", not "[" in screen.item_text.text and "消費MP" in screen.item_text.text, screen.item_text.text)
	await press(KEY_RIGHT)
	check("what is known is only shown", screen.side == screen.PIECES)
	var knew = P.known_skills.size()
	await press(KEY_ENTER)
	check("Enter learns", P.known_skills.size() == knew + 1 and screen.rows[0][0].refusal != "")
	await press(KEY_ESCAPE)
	await idle()

	# --- talking to them
	P.position = people.merchant.position + Vector2(0, 32)
	main._talk_choice_npc = people.merchant
	bag().size.x = 10
	bag().clear()
	P.gold = 200
	turn = main._turn_count
	await main._handle_dialog_choice(W.offers(people.merchant)[0])
	await idle()
	check("asked for in a talk, it takes a turn", bag().size.x == 12 and P.gold == 80 and main._turn_count == turn + 1, [bag().size.x, P.gold])
	main._talk_choice_npc = people.smith
	await main._handle_dialog_choice(W.FORGE)
	await process_frame
	check("the smith's bench opens from a talk", ui.workshop_ui.visible and ui.workshop_ui.npc == people.smith)
	ui.workshop_ui.close()
	await idle()
	people.smith.affection = -60
	people.smith.fear = 80
	check("those who fear the player do nothing for them", W.offers(people.smith).is_empty() or NpcCrime.greeting_override(main, people.smith) == "")

	# --- saving
	check("a thing in the far corner", bag().place_item(gear("ring", 0), 11, 3))
	var ports = sword.connectors.duplicate(true)
	var facts = GearSwap.facts(sword)
	var known = P.base_known_skills.duplicate()
	var saver = root.get_node("SaveManager")
	check("it is saved", saver.save_game(P, main, SAVE))
	bag().size.x = 10; bag().clear(); worn().clear(); P.base_known_skills.clear(); W.smiths.clear(); W.told = false
	check("and read back", await main._load_game(SAVE) != false)
	for i in 6: await process_frame
	P = main.player
	check("the wide bag and what lay in its corner", bag().size == Vector2i(12, 4) and bag().get_item_at(11, 3) != null, bag().size)
	check("the smith's work", worn().items.size() == 1 and worn().items[0].connectors == ports and GearSwap.facts(worn().items[0]) == facts)
	check("the lessons", P.base_known_skills == known)
	check("the smiths seen to", not main.campaign.works.smiths.is_empty() and main.campaign.works.told)
	var mage = get_nodes_in_group("npcs").filter(func(n): return n.enemy_name == "はぐれ魔道士" and n.trade_state.has("teaches"))
	check("what a teacher teaches", mage.size() >= 1 and mage.any(func(n): return n.trade_state.teaches == taught.map(func(l): return l.id)))
	var data = saver.player_data(P)
	check("the bag goes along on the next journey", int(data.bag_columns) == 12)
	data.erase("bag_columns")
	main._deserialize_player(P, data)
	check("a save from before has the bag it had", bag().size == Vector2i(10, 4) and bag().items.size() >= 1)

	# --- on the floors
	W = main.campaign.works
	var found = {"bones": 0, "chest": 0}
	for f in [[1, 0], [2, 1], [3, 3], [5, 4], [1, 2], [2, 2], [3, 2], [5, 2], [3, 0], [2, 4]]:
		await go(f[0], f[1])
		for object in main.world_objects.objects:
			if found.has(object.get_kind()): found[object.get_kind()] += 1
			var at = object.get_grid()
			if not main._map_data[at.x][at.y] in Placement.GROUND: check("finds lie on open ground", false, at)
	check("finds lie underground", found.bones >= 3 and found.chest >= 1, found)
	await go(6, 0)
	check("nothing of the kind in the village below, only what furnishes its houses", main.world_objects.objects.all(func(object): return WorldObjectDefs.is_furniture(object.get_kind())))
	await main._end_player_turn(-1, "wait")
	check("but a smith", W.in_village() and not smiths().is_empty(), smiths().size())
	await go(5, 0)
	var bones = main.world_objects.objects
	if bones.is_empty(): W.lay_finds()
	while main.world_objects.objects.is_empty(): W.lay_finds()
	var held = main.world_objects.objects.size()
	await go(4, 0)
	await go(5, 0)
	check("they are still there on the way back", main.world_objects.objects.size() == held, main.world_objects.objects.size())
	P.gold = 0
	main.world_objects.rng.seed = 3
	P.hp = P.max_hp
	for i in 40: main.world_objects._apply(main.world_objects.objects[0])
	check("and are worth the way", P.gold > 100, P.gold)
	for f in 3: # the first dungeon lets nobody out but by its door
		await go(f + 1, 10)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("failures=%d" % fails)
	quit(1 if fails else 0)
