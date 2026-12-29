class_name VillageTrade
extends RefCounted

# Buying from and selling to townsfolk. Each trade keeps its own kinds of goods,
# buys only what it has use for, and has a purse that runs dry. What people
# think of the player moves the prices, and things stolen in a village cannot
# be sold there. A resident also sells the belongings lying in their home, so
# paying is always the honest way to what could be stolen.

const BagPacking = preload("res://items/bag_packing.gd")
const OPTION = "売り買いする"
const RESTOCK_TURNS = 300

# "always": what they never run out of when they lay out their goods.
# "stock": goods added at progress tier 0, 1 and 2, on top of the trade_items in
# the person's own data. "gear": how many pieces of equipment they carry.
const ROLES = {
	"merchant": {"line": "「いらっしゃい！ ゆっくり見ていっておくれ。」",
		"buys": ["gear", "part", "food", "medicine", "scroll", "lamp"], "purse": [120, 180], "count": [2, 3], "gear": [1, 2],
		"always": ["scroll_return"], "stock": [["scroll_mapping", "warp_grass", "gummy", "potion", "lamp_lure", "lamp_bridge"], ["scroll_teleport", "silver_gummy", "potion_root", "lamp_weight", "lamp_survey"], ["high_ether", "golden_gummy", "potion_double", "potion_str", "lamp_forget"]]},
	"smith": {"line": "「打ったものも、直したものもある。手に取ってみな。」",
		"buys": ["gear", "part"], "purse": [90, 140], "count": [0, 0], "gear": [3, 4], "stock": [[], [], []]},
	"mage": {"line": "「触る前に、ひとこと言っておくれ。」",
		"buys": ["part", "medicine", "scroll", "lamp"], "purse": [60, 90], "count": [2, 3], "gear": [0, 0],
		"stock": [["ether", "scroll_mapping", "scroll_observation", "scroll_return", "fire_staff", "ice_staff", "thunder_staff", "lamp_survey", "lamp_bridge", "lamp_weight"], ["scroll_teleport", "potion_root", "lamp_forget", "lamp_lure"], ["high_ether", "potion_double"]]},
	"wandering_mage": {"line": "「研究の余り物でよければ、譲ろう。」",
		"buys": ["part", "medicine", "scroll", "lamp"], "purse": [40, 70], "count": [1, 2], "gear": [0, 0],
		"stock": [["ether", "scroll_mapping", "scroll_observation", "lamp_survey", "lamp_lure"], ["scroll_teleport", "fire_staff", "ice_staff", "thunder_staff", "lamp_forget"], ["high_ether"]]},
	"innkeeper": {"line": "「旅の支度なら、うちで整えていきな。」",
		"buys": ["food", "medicine"], "purse": [50, 80], "count": [2, 3], "gear": [0, 0],
		"stock": [["berry", "gummy", "potion"], ["silver_gummy", "ether"], ["high_potion"]]},
	"farmer": {"line": "「採れたものなら、分けてやれるよ。」",
		"buys": ["food"], "purse": [20, 35], "count": [1, 2], "gear": [0, 0],
		"stock": [["berry", "berry", "warp_grass"], ["gummy"], ["silver_gummy"]]},
	"villager": {"line": "「うちにあるものでよければ……。」",
		"buys": ["food", "medicine"], "purse": [20, 35], "count": [0, 1], "gear": [0, 0],
		"stock": [["berry", "gummy"], ["ether"], ["silver_gummy"]]},
	"elder": {"line": "「年寄りの蓄えじゃ。役に立つなら持ってお行き。」",
		"buys": ["medicine", "scroll", "lamp"], "purse": [50, 80], "count": [0, 1], "gear": [0, 0],
		"stock": [["scroll_mapping"], ["scroll_observation"], ["high_potion"]]},
	"guard": {"line": "「備えの品だ。無駄にするなよ。」",
		"buys": ["gear", "medicine"], "purse": [40, 60], "count": [0, 0], "gear": [0, 1], "stock": [[], [], []]},
	"swordsman": {"line": "「旅の荷を減らしたいところだ。」",
		"buys": ["gear", "medicine"], "purse": [40, 70], "count": [0, 0], "gear": [0, 1], "stock": [[], [], []]},
}
const PURSE_PER_TIER = 0.5     # purses grow by half for each progress tier
const SHOPKEEPERS = ["merchant", "smith"]
const POOR = "相手の所持金が足りない"

const PRICES = {
	"berry": 4, "butchered_meat": 6, "prime_meat": 14, "gummy": 12, "silver_gummy": 24, "golden_gummy": 90,
	"potion": 15, "high_potion": 40, "ether": 18, "high_ether": 42,
	"scroll_mapping": 25, "scroll_observation": 22, "scroll_teleport": 28, "scroll_return": 60,
	"warp_grass": 12, "potion_root": 30, "potion_double": 45, "potion_str": 50,
}
# A star lamp costs what its glass is worth, and so much for every grain in it.
const LAMP_PRICE = 15
const GRAIN_PRICES = {"lamp_forget": 21, "lamp_bridge": 11, "lamp_survey": 12, "lamp_weight": 13, "lamp_lure": 13}
const STAT_PRICES = {"attack": 9, "defense": 10, "max_hp": 5, "max_mp": 4, "strength": 12, "dexterity": 10, "intelligence": 12}
const SKILL_PRICE = 30
const EFFECT_PRICE = 15
const PARTS = ["slime_leg", "minotaur_horn", "goblin_arm", "spider_leg", "spark_core", "zakomushi_shell",
	"mantis_sickle", "bat_ear", "ember_sac", "kuragen_tentacle"]

# trust at or above -> what they ask, what they offer, how it is put. The
# cheapest asking price stays above the best offer, so nothing can be bought
# and sold in a circle for a profit.
const STANDING = [
	{"trust": 60, "ask": 0.8, "offer": 0.45, "text": "なじみの値で取引してくれる", "good": true},
	{"trust": 20, "ask": 0.9, "offer": 0.4, "text": "少し値を勉強してくれる", "good": true},
	{"trust": -14, "ask": 1.0, "offer": 0.35, "text": "", "good": true},
	{"trust": -1000, "ask": 1.25, "offer": 0.25, "text": "警戒されていて、値が渋い", "good": false},
]

# ------------------------------------------------------------------ who trades

static func can_trade(main, npc) -> bool:
	if not is_instance_valid(npc) or not npc.is_npc or npc.is_in_group("allies"): return false
	return ROLES.has(ResidentLore.role_of(npc)) and NpcCrime.greeting_override(main, npc) == ""

static func is_shopkeeper(main, npc) -> bool:
	return can_trade(main, npc) and ResidentLore.role_of(npc) in SHOPKEEPERS

static func greeting(npc) -> String:
	return ROLES[ResidentLore.role_of(npc)].line

static func standing(main, npc) -> Dictionary:
	var trust = NpcCrime.trust(main, npc)
	for step in STANDING:
		if trust >= step.trust: return step
	return STANDING.back()

static func _tier(main) -> int:
	return main.campaign.requests._tier() if main.campaign else 0

static func _now(main) -> int:
	return main.campaign.elapsed_turns if main.campaign else 0

# ------------------------------------------------------------------ goods

# Lays out the goods on the first visit, and anew once enough time has passed.
static func open_shop(main, npc):
	if not npc.trade_state.is_empty() and _now(main) < int(npc.trade_state.get("renew_at", 0)): return
	var role = ROLES[ResidentLore.role_of(npc)]
	var tier = _tier(main)
	npc.inventory_items.clear()
	npc._inventory_initialized = false
	npc.ensure_inventory_initialized()
	for id in role.get("always", []): npc.add_inventory_item(ItemDatabase.get_item_by_id(id))
	var pool = []
	for i in tier + 1: pool.append_array(role.stock[i])
	if not pool.is_empty():
		for i in randi_range(role.count[0], role.count[1]):
			var item = ItemDatabase.get_item_by_id(pool.pick_random())
			if item: npc.add_inventory_item(item)
	for i in randi_range(role.gear[0], role.gear[1]):
		var gear = main.world_objects._random_gear(1 + tier * 2) if main.world_objects else null
		if gear and gear.is_equippable(): npc.add_inventory_item(gear)
	for item in npc.inventory_items: item.ensure_connectors()
	npc.trade_state.merge({ # what they can teach (world/village_works.gd) stays the same
		"purse": roundi(randi_range(role.purse[0], role.purse[1]) * (1.0 + PURSE_PER_TIER * tier)),
		"renew_at": _now(main) + RESTOCK_TURNS,
	}, true)

# Everything they would part with now: [{item, world_item}], where world_item is
# the thing on the floor of their home, or null for goods they carry.
static func goods(main, npc) -> Array:
	var result = []
	var wanted = _wanted_by(main, npc)
	for item in npc.inventory_items:
		if base_id(item) != wanted: result.append({"item": item, "world_item": null})
	if npc.owner_tag == "": return result
	for node in main.get_tree().get_nodes_in_group("items"):
		if not is_instance_valid(node) or node.is_queued_for_deletion() or not ("item_data" in node): continue
		if not VillageLife.is_owned(node.item_data) or str(node.item_data.get_meta(VillageLife.OWNER_TAG)) != npc.owner_tag: continue
		if base_id(node.item_data) != wanted: result.append({"item": node.item_data, "world_item": node})
	return result

# Nobody sells the very thing they are asking the player to bring.
static func _wanted_by(main, npc) -> String:
	if not main.campaign or npc.owner_tag == "": return ""
	var requests = main.campaign.requests
	var request = requests.active_from(npc)
	if request.is_empty(): request = requests.offers.get(npc.owner_tag, {})
	if request.is_empty() or requests.REQUESTS[request.id].kind != "bring": return ""
	return str(requests.REQUESTS[request.id].target)

static func base_id(item: BaseItem) -> String:
	return item.id.split("_generated_")[0]

static func kind_of(item: BaseItem) -> String:
	if base_id(item) in PARTS: return "part"
	if item.is_equippable(): return "gear"
	if item.restore_hunger >= 20: return "food"
	if item.effects.has("lamp"): return "lamp"
	return "scroll" if item.id.begins_with("scroll_") else "medicine"

# ------------------------------------------------------------------ prices

static func base_price(item: BaseItem) -> int:
	if item.effects.has("lamp"): return LAMP_PRICE + int(GRAIN_PRICES.get(base_id(item), 12)) * int(item.effects.grains)
	if not item.is_equippable(): return int(PRICES.get(base_id(item), 10))
	var price = 8.0
	for stat in STAT_PRICES: price += item.get(stat) * STAT_PRICES[stat]
	price += item.granted_skills.size() * SKILL_PRICE
	for effect in item.effects:
		var value = item.effects[effect]
		match str(effect):
			"hit_bonus", "crit_bonus", "penetration_bonus": price += float(value) * 150.0
			"range", "cooldown", "reload_type": pass # part of being a ranged weapon
			_: price += EFFECT_PRICE
	for connector in item.connectors:
		price += 12 if str(connector.get("color", "")) == ConnectorRules.PRISM else 3
	return maxi(1, roundi(price * (1.0 + 0.15 * item.rarity)))

# `visit` remembers what changed hands since the screen was opened (item -> gold):
# a slip can be taken back at the same price until the player leaves.
static func ask_price(main, npc, item: BaseItem, visit: Dictionary = {}) -> int:
	if visit.has(item): return visit[item]
	# trade_items carry the price this person usually asks.
	var usual = item.value if item.value > 0 and not item.is_equippable() else base_price(item)
	return maxi(1, ceili(usual * standing(main, npc).ask))

static func offer_price(main, npc, item: BaseItem, visit: Dictionary = {}) -> int:
	if visit.has(item): return visit[item]
	return maxi(1, floori(base_price(item) * standing(main, npc).offer))

# ------------------------------------------------------------------ dealing

static func stolen_here(main, item: BaseItem) -> bool:
	return str(item.get_meta(VillageLife.STOLEN_AT, "")) == VillageLife.village_key(main)

# Why the deal cannot be made, or "" when it can.
static func buy_refusal(main, npc, item: BaseItem, visit: Dictionary = {}) -> String:
	if main.player.gold < ask_price(main, npc, item, visit): return "所持金が足りない"
	var bag = main.player.equipment_component.bag_data
	if _find_room(bag, item) < 0 and not BagPacking.can_put(bag, item): return "鞄に入る隙間がない"
	return ""

static func sell_refusal(main, npc, item: BaseItem, visit: Dictionary = {}) -> String:
	if not visit.has(item):
		if stolen_here(main, item): return "この村で盗んだ品だ。ここでは売れない"
		if not kind_of(item) in ROLES[ResidentLore.role_of(npc)].buys: return "この人は買い取らない"
	if int(npc.trade_state.get("purse", 0)) < offer_price(main, npc, item, visit): return POOR
	return ""

# How many quarter turns make the item fit in the bag, or -1.
static func _find_room(bag, item: BaseItem) -> int:
	for turns in 4:
		if bag.find_free_space(ConnectorRules.rotated_copy(item, turns)).x >= 0: return turns
	return -1

static func buy(main, npc, entry: Dictionary, visit: Dictionary = {}) -> bool:
	var item: BaseItem = entry.item
	if buy_refusal(main, npc, item, visit) != "": return false
	var price = ask_price(main, npc, item, visit)
	if entry.world_item:
		item.remove_meta(VillageLife.OWNER_TAG)
		item.remove_meta(VillageLife.OWNER_NAME)
		entry.world_item.queue_free()
	elif not npc.remove_inventory_item(item):
		return false
	var bag = main.player.equipment_component.bag_data
	var turns = _find_room(bag, item)
	for i in turns: item.rotate()
	item.grid_position = Vector2i(-1, -1)
	item.auto_pickup_ignored = false
	if turns >= 0: bag.add_item(item)
	else: BagPacking.put(bag, item)
	main.player.gold -= price
	npc.trade_state["purse"] = int(npc.trade_state.get("purse", 0)) + price
	_remember(visit, item, price)
	_log(main, "%sから %s を %dG で買った。" % [npc.enemy_name, item.name, price])
	return true

static func sell(main, npc, item: BaseItem, visit: Dictionary = {}) -> bool:
	if sell_refusal(main, npc, item, visit) != "": return false
	var price = offer_price(main, npc, item, visit)
	if not main.player.equipment_component.bag_data.remove_item(item): return false
	# Another person's price does not follow the thing to its new owner.
	if not visit.has(item) and not item.is_equippable(): item.value = 0
	npc.add_inventory_item(item)
	npc.trade_state["purse"] = int(npc.trade_state.get("purse", 0)) - price
	main.player.gold += price
	_remember(visit, item, price)
	_log(main, "%sに %s を %dG で売った。" % [npc.enemy_name, item.name, price])
	return true

# A deal that is taken back leaves nothing to remember.
static func _remember(visit: Dictionary, item: BaseItem, price: int):
	if visit.has(item): visit.erase(item)
	else: visit[item] = price

static func _log(main, text: String):
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, Color.GOLD)
