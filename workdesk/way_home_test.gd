extends SceneTree

# Getting back to the starting village: a scroll, or a few set places.

const VillageTrade = preload("res://world/village_trade.gd")
const SCROLL = "scroll_return"

var fails := 0
var main
var campaign
var player

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func go(floor_number: int, branch: int):
	main._change_floor(floor_number, branch)
	for i in 2: await process_frame

func home():
	main._change_floor(0, 0, true, false, main._starting_village_pos)
	for i in 2: await process_frame

func scrolls() -> int: return player.equipment_component.bag_data.items.filter(func(i): return i.id == SCROLL).size()

func give() -> BaseItem:
	var scroll = ItemDatabase.get_item_by_id(SCROLL)
	player.equipment_component.bag_data.add_item(scroll)
	return scroll

func buttons() -> Array:
	campaign.show_journal()
	var out = campaign.modal.find_children("*", "Button", true, false).map(func(b): return b.text)
	campaign.close_journal()
	return out

func words() -> String:
	campaign.show_journal()
	var out = "\n".join(campaign.modal.find_children("*", "Label", true, false).map(func(l): return l.text))
	campaign.close_journal()
	return out

func run():
	seed(5)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 10: await process_frame
	main.set_process(false)
	campaign = main.campaign
	campaign.victory_saver = func(): pass
	player = main.player
	player.max_hp = 9999; player.hp = 9999
	player.equipment_component.bag_data.items.clear()
	const BUTTON = "里への帰還路を使う"

	# --- the journal alone
	check("the game starts in the starting village", campaign.in_home())
	check("no way home is offered at home", not campaign.has_way_home() and not BUTTON in buttons())
	var open = []
	for branch in [0, 3]:
		for f in range(1, 9):
			await go(f, branch)
			if campaign.has_way_home(): open.append(f)
			campaign.return_home()
			if campaign.in_home() != (f == 6): check("floor %d of %d" % [f, branch], false)
	check("the journal takes nobody home but from the village on the sixth floor", open == [6, 6], str(open))
	await go(5, 0)
	check("elsewhere it says how one does get home", not BUTTON in buttons() and "ここにはない" in words() and "帰郷の巻物を読む" in words())
	await go(6, 0)
	check("and in that village offers the way", BUTTON in buttons() and not "ここにはない" in words())

	# --- where a keeper has fallen
	campaign.cores.append(0)
	open.clear()
	for f in [3, 4, 5, 7, 9]:
		await go(f, 0)
		if campaign.has_way_home(): open.append(f)
	check("a fallen keeper opens the way on its own floor only", open == [4], str(open))
	await go(4, 2)
	check("not in another dungeon", not campaign.has_way_home())
	await go(4, 0)
	campaign.return_home()
	check("and it leads home", campaign.in_home())

	# --- the scroll
	var spent = []
	for place in [[1, 0], [3, 10], [5, 4], [9, 5]]:
		await go(place[0], place[1])
		give(); give()
		var turn = main._turn_count
		player.use_item(player.equipment_component.bag_data.items.filter(func(i): return i.id == SCROLL)[0])
		for i in 3: await process_frame
		spent.append([campaign.in_home(), scrolls(), main._current_game_state == main.TurnPhase.PLAYER_TURN, main._turn_count - turn <= 1])
		player.equipment_component.bag_data.items.clear()
		await home()
		main._current_branch = 0
	check("the scroll goes home from anywhere, one at a time", spent.all(func(s): return s == [true, 1, true, true]), str(spent))
	await go(3, 0)
	var foes_there = get_nodes_in_group("enemies").size()
	var ally = campaign._spawn("goblin", main.tile_map.local_to_map(player.position) + Vector2i(1, 0))
	ally.add_to_group("allies"); ally.remove_from_group("enemies")
	player.use_item(give())
	for i in 3: await process_frame
	check("companions come along", campaign.in_home() and get_nodes_in_group("allies").size() == 1, str(get_nodes_in_group("allies").size()))
	await go(3, 0)
	check("the floor left behind is as it was", get_nodes_in_group("enemies").filter(func(e): return not e.is_queued_for_deletion()).size() == foes_there)
	for friend in get_nodes_in_group("allies"): friend.free()

	# --- on the surface, away from the village
	await home()
	var away = campaign.main._dungeon_sites.values()[0]
	main._change_floor(0, 0, true, false, away)
	for i in 2: await process_frame
	check("out in the wilds there is no way home but to walk", not campaign.in_home() and not campaign.has_way_home())
	player.use_item(give())
	for i in 3: await process_frame
	check("the scroll works there too", campaign.in_home() and scrolls() == 0)
	check("and comes out in the village itself", get_nodes_in_group("npcs").size() > 0 and main._is_grid_in_bounds(main.tile_map.local_to_map(player.position)))

	# --- where it does not work it is not used up
	player.use_item(give())
	check("at home it is kept", campaign.in_home() and scrolls() == 1)
	main._is_on_world_map = true
	player.use_item(player.equipment_component.bag_data.items[0])
	check("and on the world map", scrolls() == 1)
	main._is_on_world_map = false
	campaign.cores.assign([0, 2, 3])
	campaign.enter_final()
	for i in 2: await process_frame
	player.use_item(player.equipment_component.bag_data.items[0])
	campaign.return_home()
	check("nobody leaves the furnace before it is quiet", main._current_branch == campaign.FINAL_BRANCH and scrolls() == 1)
	main._current_branch = campaign.FINAL_BRANCH
	campaign.guardian_defeated = true
	campaign.furnace_quiet = true
	check("then the way is open", BUTTON in buttons())
	player.use_item(player.equipment_component.bag_data.items[0])
	for i in 2: await process_frame
	check("and reading the scroll there wins as well", campaign.won and campaign.in_home())
	campaign.close_journal()
	campaign.won = false; campaign.furnace_quiet = false

	# --- read where it lies, without picking it up
	player.equipment_component.bag_data.items.clear()
	main._current_branch = 0
	await go(2, 0)
	var gui = root.get_node("GameUI")
	gui.toggle_ui()
	for i in 4: await process_frame
	var ui = gui.unified_ui
	main.spawn_world_item(ItemDatabase.get_item_by_id(SCROLL), player.position)
	await process_frame
	var lying = func(): return get_nodes_in_group("items").filter(func(n): return n.item_data and n.item_data.id == SCROLL and not n.is_queued_for_deletion())
	var before = lying.call().size()
	ui._refresh_floor_items()
	ui._on_view_item_activated(ui.floor_view.grid_data.items.filter(func(i): return i.id == SCROLL)[0], ui.floor_view, false)
	for i in 3: await process_frame
	check("it can be read off the floor", campaign.in_home() and before >= 1)
	check("and the bag is shut on arrival", not gui.is_visible and not ui.visible and not paused)
	await go(2, 0)
	check("and is gone from there", lying.call().size() == before - 1, "%d %d" % [before, lying.call().size()])
	await home()
	main.spawn_world_item(ItemDatabase.get_item_by_id(SCROLL), player.position)
	await process_frame
	ui._refresh_floor_items()
	ui._on_view_item_activated(ui.floor_view.grid_data.items.filter(func(i): return i.id == SCROLL)[0], ui.floor_view, false)
	await process_frame
	check("at home it stays lying there", lying.call().size() == 1)
	for node in lying.call(): node.free()

	gui.toggle_ui()
	for i in 4: await process_frame
	# --- the same from the menu, for anything that lies there
	main.spawn_world_item(ItemDatabase.get_item_by_id("potion"), player.position)
	await process_frame
	ui._refresh_floor_items()
	player.hp = 100
	ui.context_menu_source_view = ui.floor_view
	ui._on_context_menu_action("use", ui.floor_view.grid_data.items.filter(func(i): return i.id == "potion")[0])
	await process_frame
	check("a potion drunk off the floor is gone", player.hp > 100 and get_nodes_in_group("items").filter(func(n): return n.item_data and n.item_data.id == "potion" and main.tile_map.local_to_map(n.position) == main.tile_map.local_to_map(player.position)).is_empty())

	# --- how one comes by it
	var always = true
	var seller = null
	for npc in get_nodes_in_group("npcs"): if npc.enemy_id == "merchant": seller = npc
	if seller == null:
		seller = campaign._spawn("merchant", Vector2i(25, 25))
		seller.is_npc = true
	for i in 12:
		seller.trade_state = {}
		VillageTrade.open_shop(main, seller)
		if seller.inventory_items.filter(func(g): return g.id == SCROLL).is_empty(): always = false
	check("merchants never run out of it", always)
	check("at a price one has to save for", VillageTrade.base_price(ItemDatabase.get_item_by_id(SCROLL)) == 60)
	var found = 0
	for i in 3000: if ItemDatabase.get_random_item(3).id == SCROLL: found += 1
	check("it lies about in dungeons now and then", found > 20 and found < 200, str(found))
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)
