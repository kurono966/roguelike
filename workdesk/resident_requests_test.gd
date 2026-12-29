extends SceneTree

# Residents tell why the light is failing and ask for small favours: asking,
# accepting, progress, handing over, losing the giver, saving and loading.

const SAVE = "user://resident_requests_test.cfg"
var failures := 0
var main
var R
var ui

func _initialize(): call_deferred("run_test")

func check(label: String, ok: bool, detail := ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func logs(n := 8) -> String:
	var h = root.get_node("LogUI").log_history
	var out = []
	for i in range(maxi(0, h.size() - n), h.size()): out.append(str(h[i].get("text", h[i])) if h[i] is Dictionary else str(h[i]))
	return " | ".join(out)

func idle():
	for i in 200:
		await process_frame
		if main._current_game_state == main.TurnPhase.PLAYER_TURN and not main._is_processing_action and not main.player.has_pending_growth_choices(): return

func options() -> Array: return ui.dialog_menu.options if ui.dialog_menu.visible else []

func talk(npc):
	var at = main.tile_map.local_to_map(npc.position)
	main._visible_tiles[at.x][at.y] = true # one talks to people in sight
	main._execute_talk_at(at)

func choose(option: String):
	check("「%s」 can be chosen" % option, options().has(option), str(options()))
	ui.dialog_menu._on_option_pressed(option)

func resident(id: String, npc_name: String, cell: Vector2i):
	var npc = main._spawn_single_npc(EnemyDatabase.get_enemy_def(id), Vector2(cell) * 32)
	npc.enemy_name = npc_name
	npc.owner_tag = VillageLife._new_tag()
	npc.home_rect = Rect2i(cell - Vector2i(2, 2), Vector2i(5, 5))
	return npc

func offer(npc, id: String) -> Dictionary:
	R.offers[npc.owner_tag] = R.make_request(id, npc)
	return R.offers[npc.owner_tag]

func accept(npc, id: String) -> Dictionary:
	offer(npc, id)
	talk(npc)
	choose(R.ASK)
	choose(R.ACCEPT)
	await idle()
	return R.active_from(npc)

func enemy_dies(id: String):
	var e = load("res://actors/enemy/enemy.tscn").instantiate()
	e.apply_definition(EnemyDatabase.get_enemy_def(id))
	e.loot_table = {}
	e.exp_reward = 0
	e.position = Vector2(45, 45) * 32
	e.add_to_group("enemies"); e.add_to_group("entities")
	main.add_child(e)
	e.hp = 0
	e.die()

func in_bag(id: String) -> int: return R._carried(id).size()

func check_tables():
	var bad = []
	for id in R.REQUESTS:
		var spec = R.REQUESTS[id]
		if spec.kind == "hunt":
			for f in range(spec.floors[0], spec.floors[1] + 1):
				var here = EnemyDatabase.get_enemy_definitions(f, spec.branch).map(func(d): return d.name)
				if not here.has(R._enemy_name(spec.target)): bad.append("%s not on %d/%d" % [spec.target, spec.branch, f])
		elif spec.kind == "bring" and ItemDatabase.get_item_by_id(spec.target) == null: bad.append(id)
		elif spec.kind == "gather" and not WorldObjectDefs.DEFS.has(spec.target): bad.append(id)
		for role in spec.roles:
			if not R.REWARD_ITEMS.has(role): bad.append("%s: %s has no reward" % [id, role])
	check("every hunt can be done where the hint says", bad.is_empty(), str(bad))
	bad = []
	for role in R.REWARD_ITEMS:
		for tier in 3:
			for item in R.REWARD_ITEMS[role][tier]:
				if item != "gear" and ItemDatabase.get_item_by_id(item) == null: bad.append(item)
			var some = false
			for id in R.REQUESTS:
				var spec = R.REQUESTS[id]
				if spec.roles.has(role) and spec.tier in [tier, tier - 1] and not spec.has("needs_branch") and id != "first_scout": some = true
			if not some: bad.append("%s asks nothing at tier %d" % [role, tier])
		if not ResidentLore.TOPICS.has(role): bad.append("%s has nothing to tell" % role)
	check("everyone who asks has rewards, tasks and something to tell", bad.is_empty(), str(bad))

func run_test():
	root.size = Vector2i(1152, 648)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	ui = root.get_node("GameUI")
	R = main.campaign.requests
	check_tables()
	main._change_floor(0, 0, true, false, main._starting_village_pos)
	await idle()
	var real = 0
	for n in get_nodes_in_group("npcs"):
		if n.home_rect.size != Vector2i.ZERO and not R.offer_from(n).is_empty(): real += 1
	check("people of a generated village ask for things", real >= 2, "%d of them" % real)
	for n in get_nodes_in_group("npcs"): n.free()
	for e in get_nodes_in_group("enemies"): e.free()
	R.restore({})
	main.player.exp_to_next_level = 100000 # a level would stop the turn for a choice
	var at: Vector2i = main.tile_map.local_to_map(main.player.position)
	for x in range(at.x - 6, at.x + 7):
		for y in range(at.y - 6, at.y + 7): main._map_data[x][y] = MapDefinitions.CellType.FLOOR
	main._setup_pathfinding()
	var elder = resident("elder", "村の長老", at + Vector2i(2, 0))
	# Something lies where the innkeeper stands: that must not get in the way of talking.
	main.spawn_world_item(ItemDatabase.get_item_by_id("long_sword"), Vector2(at + Vector2i(-2, 0)) * 32)
	get_nodes_in_group("items").back().position = Vector2(at + Vector2i(-2, 0)) * 32
	var keeper = resident("villager", "宿の主人", at + Vector2i(-2, 0))
	var farmer = resident("villager", "農夫", at + Vector2i(0, 2))
	var smith = resident("guard", "鍛冶屋", at + Vector2i(0, -2))
	var mage = resident("stray_mage", "村の魔道士", at + Vector2i(3, 3))
	var wanderer = main._spawn_single_npc(EnemyDatabase.get_enemy_def("wanderer_swordsman"), Vector2(at + Vector2i(-3, -3)) * 32)

	# Story: told step by step, noted in the journal, talk costs one turn at the end.
	var turn = main.campaign.elapsed_turns
	talk(elder)
	check("a resident offers talk, a favour and joining", options().has(R.STORY) and options().has(R.ASK) and options().has("仲間にする"), str(options()))
	choose(R.STORY)
	check("the elder tells of the stars", "星というんじゃ" in ui.dialog_menu.body.text and ui.dialog_menu.get_node("Panel/VBoxContainer/TitleLabel").text == "村の長老")
	choose(R.MORE_STORY)
	choose(R.MORE_STORY)
	check("the tale ends", options() == [R.LEAVE], str(options()))
	check("listening itself takes no turn", main.campaign.elapsed_turns == turn)
	choose(R.LEAVE)
	await idle()
	check("one turn passes for the whole talk", main.campaign.elapsed_turns == turn + 1, str(main.campaign.elapsed_turns - turn))
	check("the journal keeps what was told", R.heard == ["flame", "wake", "seals"], str(R.heard))
	talk(wanderer)
	check("a wanderer tells a story but asks for nothing", options().has(R.STORY) and not options().has(R.ASK), str(options()))
	choose("やめておく")
	await idle()

	# Hunt.
	var request = await accept(farmer, "pests")
	check("the favour is held", R.active.size() == 1 and request.have == 0, str(R.active))
	check("the same person does not ask twice", R.offer_from(farmer).is_empty())
	for i in request.need - 1: enemy_dies("zakomushi")
	enemy_dies("bat")
	check("only the right kills count", request.have == request.need - 1 and not R.is_ready(request), "%d/%d" % [request.have, request.need])
	enemy_dies("zakomushi")
	enemy_dies("zakomushi")
	check("done, and never counts past the goal", R.is_ready(request) and request.have == request.need)
	check("the log says where to report", "知らせよう" in logs(), logs(3))
	main.campaign.refresh_requests()
	var texts = main.campaign.request_line.find_children("*", "Label", true, false).map(func(l): return l.text)
	check("the screen shows the favour", main.campaign.request_line.visible and "雑魚虫退治" in texts and "報告に行く" in texts, str(texts))
	var gold = main.player.gold
	var kept = in_bag(request.reward)
	var affection = farmer.affection
	talk(farmer)
	choose(R.REPORT)
	await idle()
	check("gold is paid", main.player.gold == gold + request.gold)
	check("the promised thing is given", in_bag(request.reward) == kept + 1, request.reward)
	check("they think better of the player", farmer.affection == affection + R.GOODWILL)
	check("the favour is over and they rest", R.active.is_empty() and R.offer_from(farmer).is_empty() and R.fulfilled == 1)
	main.campaign.elapsed_turns += R.REST_TURNS + 5
	check("later they ask again", not R.offer_from(farmer).is_empty())
	main.campaign.refresh_requests()
	check("the line goes away", not main.campaign.request_line.visible)

	# Bring: counted from the bag, and only what was asked is taken.
	for i in in_bag("berry"): main.player.equipment_component.bag_data.remove_item(R._carried("berry")[0])
	request = await accept(keeper, "berries")
	for i in 2: main.player.equipment_component.add_to_bag(ItemDatabase.get_item_by_id("berry"))
	check("the bag is counted", R.progress(request) == 2 and not R.is_ready(request))
	talk(keeper)
	check("not enough: no handing over", options().has(R.REVIEW) and not options().has(R.HAND_OVER), str(options()))
	choose(R.REVIEW)
	choose(R.LEAVE)
	await idle()
	for i in 2: main.player.equipment_component.add_to_bag(ItemDatabase.get_item_by_id("berry"))
	talk(keeper)
	choose(R.HAND_OVER)
	await idle()
	check("three berries go, one stays", in_bag("berry") == 1 and R.active.is_empty(), str(in_bag("berry")))

	# Gather, through a real herb.
	request = await accept(elder, "herbs")
	request.need = 1
	main.world_objects._spawn({"kind": "herb", "x": at.x + 1, "y": at.y, "variant": 0})
	await main.world_objects.interact(main.world_objects.object_at(at + Vector2i(1, 0)))
	await idle()
	check("picking a herb counts", R.is_ready(request))

	# No more than three at once; declining; taking back a promise.
	await accept(smith, "ether")
	await accept(mage, "slimes")
	offer(keeper, "meat")
	R.rest_until.clear()
	talk(keeper)
	choose(R.ASK)
	check("three is the most", options() == [R.LEAVE] and R.active.size() == 3, str(options()))
	choose(R.LEAVE)
	await idle()
	talk(mage)
	choose(R.REVIEW)
	choose(R.WITHDRAW)
	await idle()
	check("a promise can be taken back", R.active.size() == 2 and R.active_from(mage).is_empty())
	talk(keeper)
	choose(R.ASK)
	choose(R.DECLINE)
	await idle()
	check("declining changes nothing", R.active.size() == 2 and not R.offer_from(keeper).is_empty())

	# Distrust closes new favours but not old ones.
	var trust = smith.affection
	smith.affection = -90
	keeper.affection = -90
	talk(keeper)
	check("someone who distrusts you asks nothing", not options().has(R.ASK) and not options().has(R.STORY), str(options()))
	choose("やめておく")
	await idle()
	talk(smith)
	check("an old promise still stands", options().has(R.REVIEW) or options().has(R.HAND_OVER), str(options()))
	choose("やめておく")
	await idle()
	smith.affection = trust
	keeper.affection = 0

	# The journal.
	main.campaign.show_journal()
	var words = "\n".join(main.campaign.modal.find_children("*", "Label", true, false).map(func(l): return l.text))
	check("the journal lists favours, givers and tales", "霊水を1つ届ける" in words and "鍛冶屋（見上げの里）" in words and "聞いた話" in words)
	main.campaign.close_journal()

	# Save here, load, and the same people still hold the same promises.
	var smith_tag = smith.owner_tag
	var house: Rect2i = smith.home_rect
	var owned = ItemDatabase.get_item_by_id("gummy")
	VillageLife.mark_owned(owned, smith_tag, "鍛冶屋")
	main.spawn_world_item(owned, Vector2(at + Vector2i(4, 0)) * 32)
	var before = R.active.duplicate(true)
	root.get_node("SaveManager").save_game(main.player, main, SAVE)
	R.restore({})
	await main._load_game(SAVE)
	for i in 5: await process_frame
	check("favours and tales survive a save", R.active == before and R.heard.size() == 3 and R.fulfilled == 2, str(R.active))
	var again = VillageLife.find_owner(main, smith_tag)
	check("residents keep their home across a save", again != null and again.home_rect == house)
	check("their belongings are still theirs", get_nodes_in_group("items").any(func(i): return VillageLife.is_owned(i.item_data) and i.item_data.get_meta("owner_tag") == smith_tag))
	check("the promise finds its giver", again != null and R.active_from(again).get("id", "") == "ether")

	# A village rebuilt after a load elsewhere: someone takes the favour over.
	for n in get_nodes_in_group("npcs"): n.free()
	var new_smith = resident("guard", "鍛冶屋", at + Vector2i(0, -2))
	var new_villager = resident("villager", "村人", at + Vector2i(2, 0))
	R._last_area = null
	R.tick()
	check("the new smith knows of it", R.active_from(new_smith).get("id", "") == "ether")
	check("the elder's favour passes to another", R.active_from(new_villager).get("id", "") == "herbs" and R.active_from(new_villager).giver_name == "村人")

	# Losing the giver.
	new_smith._make_hostile()
	check("an enraged giver ends the favour", R.active.size() == 1 and "果たせない" in logs(), logs(3))
	R.active[0].have = R.active[0].need
	gold = main.player.gold
	main._recruit_npc(new_villager)
	await idle()
	check("a giver who joins settles what was done", R.active.is_empty() and main.player.gold > gold)
	var guard = resident("guard", "村の守備隊", at + Vector2i(3, 0))
	request = await accept(guard, "first_scout")
	main._change_floor(1, 10)
	await idle()
	R.tick()
	check("too shallow", not R.is_ready(request))
	main._change_floor(3, 10)
	await idle()
	R.tick()
	check("reaching the floor is enough", R.is_ready(request))
	main._change_floor(0, 0, true, false, main._starting_village_pos)
	await idle()
	guard = VillageLife.find_owner(main, request.giver)
	check("the giver is where they were, looking the same", guard != null and guard.base_color == EnemyDatabase.get_enemy_def("guard").color)
	if guard:
		guard.hp = 0
		guard.die()
	check("a dead giver ends the favour", R.active.is_empty())
	check("broken save data is ignored", _survives_junk())

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("RESIDENT_REQUESTS_TEST failures=%d" % failures)
	quit(1 if failures else 0)

func _survives_junk() -> bool:
	R.restore({"active": [{"id": "nope"}, 3, {"id": "pests", "need": 0}], "offers": {"x": {}}, "heard": ["nope"]})
	return R.active.is_empty() and R.offers.is_empty() and R.heard.is_empty()
