extends SceneTree

# Buying and selling with townsfolk: who trades, prices, purses, stolen goods,
# belongings bought instead of taken, taking a slip back, and saving.

const SAVE = "user://village_trade_test.cfg"
const ROLE_PEOPLE = {
	"merchant": ["merchant", "商人"], "smith": ["guard", "鍛冶屋"], "mage": ["stray_mage", "村の魔道士"],
	"wandering_mage": ["stray_mage", "はぐれ魔道士"], "innkeeper": ["villager", "宿の主人"], "farmer": ["villager", "農夫"],
	"villager": ["villager", "村人"], "elder": ["elder", "村の長老"], "guard": ["guard", "村の守備隊"], "swordsman": ["wanderer_swordsman", "放浪の剣士"],
}
var failures := 0
var main
var ui
var T
var next_cell := 0

func _initialize(): call_deferred("run_test")

func check(label: String, ok: bool, detail := ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func idle():
	for i in 200:
		await process_frame
		if main._current_game_state == main.TurnPhase.PLAYER_TURN and not main._is_processing_action: return

func person(role: String, homeowner := true):
	var npc = main._spawn_single_npc(EnemyDatabase.get_enemy_def(ROLE_PEOPLE[role][0]), Vector2(10 + next_cell % 12, 10 + (next_cell / 12) * 2) * 32)
	next_cell += 1
	npc.enemy_name = ROLE_PEOPLE[role][1]
	if homeowner:
		npc.owner_tag = VillageLife._new_tag()
		npc.home_rect = Rect2i(8, 8, 5, 5)
	return npc

func talk(npc):
	var at = main.tile_map.local_to_map(npc.position)
	main._visible_tiles[at.x][at.y] = true # one talks to people in sight
	main._execute_talk_at(at)

func belonging(npc, id: String, cell: Vector2i):
	var item = ItemDatabase.get_item_by_id(id)
	VillageLife.mark_owned(item, npc.owner_tag, npc.enemy_name)
	var node = main.WorldItemScene.instantiate()
	node.position = Vector2(cell) * 32
	node.set_item(item)
	node.add_to_group("items")
	node.add_to_group("entities")
	main.add_child(node)
	return node

func bag(): return main.player.equipment_component.bag_data
func give(id: String) -> BaseItem:
	var item = ItemDatabase.get_item_by_id(id)
	item.ensure_connectors()
	check("%s goes into the bag" % id, bag().add_item(item))
	return item
func entry_of(npc, item) -> Dictionary:
	for e in T.goods(main, npc):
		if e.item == item: return e
	return {}
func options() -> Array: return ui.dialog_menu.options if ui.dialog_menu.visible else []
func press(code: Key):
	for down in [true, false]:
		var event = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await process_frame
	await process_frame

func run_test():
	root.size = Vector2i(1152, 768)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	ui = root.get_node("GameUI")
	T = VillageTrade

	check("the first village has someone who deals in everything", get_nodes_in_group("npcs").any(func(n): return n.enemy_id == "merchant"))

	for g in ["npcs", "items", "enemies"]:
		for n in get_nodes_in_group(g): n.free()
	for x in range(5, 40):
		for y in range(5, 30): main._map_data[x][y] = MapDefinitions.CellType.FLOOR
	main._setup_pathfinding()
	main.player.position = Vector2(20, 24) * 32
	bag().clear()

	# --- every trade, at every stage of the run
	for tier in 3:
		main.campaign.cores.clear()
		main.player.level = [1, 5, 9][tier]
		check("stage %d" % tier, main.campaign.requests._tier() == tier)
		for role in ROLE_PEOPLE:
			var npc = person(role)
			check("%s is known as %s" % [npc.enemy_name, role], ResidentLore.role_of(npc) == role and T.can_trade(main, npc))
			T.open_shop(main, npc)
			var spec = T.ROLES[role]
			var least = npc.trade_items.size() + spec.count[0] + spec.gear[0]
			check("%s has goods and a purse" % role, npc.inventory_items.size() >= least and npc.trade_state.purse >= spec.purse[0], "%d goods %dG" % [npc.inventory_items.size(), npc.trade_state.purse])
			for item in npc.inventory_items:
				if T.ask_price(main, npc, item) < 2: check("%s has a sane price" % item.name, false)
			npc.free()
	main.player.level = 1
	next_cell = 0

	# --- no profit in a circle: the best offer anywhere stays under the lowest asking price
	var top = T.STANDING[0]
	var circle = []
	var cheapest = {}
	for role in ROLE_PEOPLE:
		for t in EnemyDatabase.get_enemy_def(ROLE_PEOPLE[role][0]).get("trade_items", []):
			cheapest[t.id] = mini(int(cheapest.get(t.id, 9999)), int(t.price))
	for item in ItemDatabase.get_all_items():
		var usual = mini(int(cheapest.get(item.id, 9999)), T.base_price(item))
		if ceili(usual * top.ask) <= floori(T.base_price(item) * top.offer): circle.append(item.name)
		if not item.is_equippable() and not T.PRICES.has(item.id) and not T.GRAIN_PRICES.has(item.id): circle.append(item.name + " has no price")
	check("nothing can be bought and resold for a profit", circle.is_empty(), str(circle))
	check("better gear costs more", T.base_price(ItemDatabase.get_item_by_id("long_sword")) > T.base_price(ItemDatabase.get_item_by_id("rusty_sword")))

	# --- buying
	var merchant = person("merchant")
	T.open_shop(main, merchant)
	main.player.gold = 500
	var potion = merchant.inventory_items.filter(func(i): return i.id == "potion")[0]
	var purse = merchant.trade_state.purse
	var cost = T.ask_price(main, merchant, potion)
	check("the price in their own data is what they ask", cost == 15, str(cost))
	check("a potion can be bought", T.buy(main, merchant, entry_of(merchant, potion)))
	check("gold moves from one to the other", main.player.gold == 500 - cost and merchant.trade_state.purse == purse + cost)
	check("the thing moves too", bag().items.has(potion) and not merchant.inventory_items.has(potion))
	main.player.gold = 3
	var dear = merchant.inventory_items[0]
	check("no gold, no deal", T.buy_refusal(main, merchant, dear) != "" and not T.buy(main, merchant, entry_of(merchant, dear)) and merchant.inventory_items.has(dear) and main.player.gold == 3)
	main.player.gold = 500

	# --- belongings: paid for, nobody is robbed
	var elder = person("elder")
	T.open_shop(main, elder)
	var ring_node = belonging(elder, "life_ring", Vector2i(12, 20))
	var ring = ring_node.item_data
	check("what lies in their home is for sale", not entry_of(elder, ring).is_empty())
	check("not from somebody else", entry_of(merchant, ring).is_empty())
	var feeling = elder.affection
	check("a belonging can be bought", T.buy(main, elder, entry_of(elder, ring)))
	await process_frame
	check("it leaves the floor and is the player's", not is_instance_valid(ring_node) and bag().items.has(ring) and not VillageLife.is_owned(ring))
	check("paying is not theft", elder.affection == feeling and elder.is_npc and not T.stolen_here(main, ring))

	# --- stolen goods
	var farmer = person("farmer")
	var loot = belonging(farmer, "high_potion", Vector2i(35, 28)).item_data
	main.player.pickup_item(loot)
	check("a theft is remembered by the village", T.stolen_here(main, loot))
	check("nobody here buys it", T.sell_refusal(main, merchant, loot) != "" and not T.sell(main, merchant, loot) and bag().items.has(loot))
	var home = main._world_player_pos
	main._world_player_pos = home + Vector2i(3, 1)
	check("another village does", T.sell_refusal(main, merchant, loot) == "")
	main._world_player_pos = home

	# --- selling
	var sword = give("long_sword")
	var smith = person("smith")
	T.open_shop(main, smith)
	T.open_shop(main, farmer)
	check("a farmer has no use for a sword", T.sell_refusal(main, farmer, sword) != "" and not T.sell(main, farmer, sword))
	var gold = main.player.gold
	var smith_purse = smith.trade_state.purse
	var price = T.offer_price(main, smith, sword)
	check("a smith buys it", T.sell(main, smith, sword) and main.player.gold == gold + price and smith.trade_state.purse == smith_purse - price, "%dG" % price)
	check("and sells it on for more", T.ask_price(main, smith, sword) > price)
	smith.trade_state.purse = 1
	var shield = give("cross_shield")
	check("an empty purse buys nothing", T.sell_refusal(main, smith, shield) == T.POOR and not T.sell(main, smith, shield))

	# --- a slip taken back
	smith.trade_state.purse = 300
	var visit = {}
	gold = main.player.gold
	T.sell(main, smith, shield, visit)
	check("sold by mistake", main.player.gold > gold)
	check("bought back for the same", T.buy(main, smith, entry_of(smith, shield), visit) and main.player.gold == gold and smith.trade_state.purse == 300 and visit.is_empty())
	var ether = merchant.inventory_items.filter(func(i): return i.id == "ether")[0]
	T.buy(main, merchant, entry_of(merchant, ether), visit)
	check("returned for the same", T.sell(main, merchant, ether, visit) and main.player.gold == gold and visit.is_empty())

	# --- the bag is a grid
	var full = InventoryGridData.new(Vector2i(4, 1))
	check("a long sword is turned to fit", T._find_room(full, ItemDatabase.get_item_by_id("long_sword")) % 2 == 1)
	check("or does not fit at all", T._find_room(InventoryGridData.new(Vector2i(3, 3)), ItemDatabase.get_item_by_id("long_sword")) == -1)
	var kept = bag().items.duplicate()
	while bag().add_item(ItemDatabase.get_item_by_id("berry")): pass
	var blade = ItemDatabase.get_item_by_id("long_sword")
	smith.add_inventory_item(blade)
	gold = main.player.gold
	check("a full bag stops the deal", T.buy_refusal(main, smith, blade) != "" and not T.buy(main, smith, entry_of(smith, blade)) and main.player.gold == gold)
	for item in bag().items.duplicate():
		if item.id == "berry" and not kept.has(item): bag().remove_item(item)

	# --- standing
	var plain = T.ask_price(main, smith, blade)
	var plain_offer = T.offer_price(main, smith, shield)
	smith.affection = 60
	check("a friend asks less and offers more", T.ask_price(main, smith, blade) < plain and T.offer_price(main, smith, shield) > plain_offer)
	smith.affection = -20
	check("a wary one asks more and offers less", T.ask_price(main, smith, blade) > plain and T.offer_price(main, smith, shield) < plain_offer)
	smith.affection = 0
	main.player.notoriety = 1
	check("a killing makes everyone wary", not T.standing(main, smith).good)
	main.player.notoriety = 2
	check("known killers get nothing", not T.can_trade(main, smith))
	talk(smith)
	check("nor is it offered", not options().has(T.OPTION) and not options().is_empty(), str(options()))
	ui.dialog_menu._on_option_pressed("やめておく")
	await idle()
	main.player.notoriety = 0

	# --- goods change with time, not with every visit
	var before = merchant.inventory_items.duplicate()
	T.open_shop(main, merchant)
	check("the same goods on the next visit", merchant.inventory_items == before)
	merchant.trade_state.purse = 0
	main.campaign.elapsed_turns += T.RESTOCK_TURNS + 1
	T.open_shop(main, merchant)
	check("later the goods and the purse are new", merchant.trade_state.purse >= T.ROLES.merchant.purse[0] and merchant.inventory_items != before)

	# --- nobody sells what they ask for
	var keeper = person("innkeeper")
	T.open_shop(main, keeper)
	keeper.add_inventory_item(ItemDatabase.get_item_by_id("berry"))
	check("berries on the shelf", T.goods(main, keeper).any(func(e): return e.item.id == "berry"))
	main.campaign.requests.offers[keeper.owner_tag] = main.campaign.requests.make_request("berries", keeper)
	check("not while asking for some", not T.goods(main, keeper).any(func(e): return e.item.id == "berry"))

	# --- the screen, by keyboard
	main.player.gold = 300
	talk(merchant)
	check("a shopkeeper offers it first", options().size() > 0 and options()[0] == T.OPTION, str(options()))
	ui.dialog_menu._on_option_pressed(T.OPTION)
	await process_frame
	var screen = ui.trade_ui
	check("the screen opens", ui.is_trade_visible and screen.npc == merchant and not screen.rows[0].is_empty())
	var turn = main._turn_count
	var stood = main.player.position
	await press(KEY_DOWN)
	check("down chooses the next", screen.index[0] == 1 % screen.rows[0].size())
	await press(KEY_UP)
	var chosen = screen.current().item
	gold = main.player.gold
	await press(KEY_ENTER)
	check("Enter buys", bag().items.has(chosen) and main.player.gold < gold, chosen.name)
	await press(KEY_RIGHT)
	check("right turns to the bag", screen.side == 1)
	for n in screen.rows[1].size():
		if screen.rows[1][n].item == chosen or (screen.rows[1][n].item.id == chosen.id and screen.visit.has(screen.rows[1][n].item)): screen._choose(1, n)
	await press(KEY_ENTER)
	check("Enter gives it back at the same price", main.player.gold == gold, "%d / %d" % [main.player.gold, gold])
	await press(KEY_I)
	check("other keys do nothing meanwhile", not ui.is_visible and main.player.position == stood and main._turn_count == turn)
	await press(KEY_ESCAPE)
	await idle()
	check("leaving takes one turn", not ui.is_trade_visible and main._turn_count == turn + 1, "%d -> %d" % [turn, main._turn_count])
	check("the deal was the action", main.player.last_action_id == "trade", main.player.last_action_id)

	# --- the mouse: a click on a row deals
	main.player.gold = 300
	for i in 24: merchant.add_inventory_item(ItemDatabase.get_item_by_id(["rusty_sword", "round_shield"][i % 2]))
	ui.open_trade(main, merchant)
	await process_frame
	var first = screen.rows[0][0].item
	screen.lists[0].get_child(0).pressed.emit()
	check("a click buys", bag().items.has(first))
	screen._choose(0, screen.rows[0].size() - 1)
	for i in 3: await process_frame
	var window = screen.scrolls[0].get_global_rect().grow(1)
	check("a long list follows the choice", window.encloses(screen.lists[0].get_child(-1).get_global_rect()), "%s %s" % [window, screen.lists[0].get_child(-1).get_global_rect()])
	screen.close()
	await idle()

	# --- leaving the map and coming back, saving and loading
	main._save_current_floor_to_cache_with_key("village_trade_test")
	var cached = main._floor_caches["village_trade_test"].npcs.filter(func(n): return n.enemy_name == "商人")
	check("the map remembers the purse", cached.size() == 1 and cached[0].trade_state.purse == merchant.trade_state.purse)
	var saver = root.get_node("SaveManager")
	var had = {"purse": merchant.trade_state.purse, "goods": merchant.inventory_items.map(func(i): return i.name), "renew": merchant.trade_state.renew_at}
	check("saved", saver.save_game(main.player, main, SAVE))
	var data = saver.load_game(SAVE)
	var saved_loot = data.player.bag.items.filter(func(i): return i.id == "high_potion" and i.stolen_at != "")
	check("the save knows what is stolen", saved_loot.size() == 1 and T.stolen_here(main, main._deserialize_item(saved_loot[0])))
	for n in get_nodes_in_group("npcs"): n.free()
	for n in data.world.npcs:
		n["is_npc"] = true
		main._deserialize_enemy(n)
	var again = get_nodes_in_group("npcs").filter(func(n): return n.enemy_name == "商人")
	check("the merchant is back with the same goods", again.size() == 1 and again[0].trade_state.purse == had.purse and again[0].trade_state.renew_at == had.renew and again[0].inventory_items.map(func(i): return i.name) == had.goods)
	T.open_shop(main, again[0])
	check("and does not lay out new ones", again[0].inventory_items.map(func(i): return i.name) == had.goods)
	check("a smith is still a smith after loading", get_nodes_in_group("npcs").any(func(n): return n.enemy_name == "鍛冶屋" and ResidentLore.role_of(n) == "smith"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))

	print("VILLAGE_TRADE_TEST failures=", failures)
	main.queue_free()
	await process_frame
	quit(1 if failures else 0)
