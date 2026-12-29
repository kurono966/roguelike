extends RefCounted
# What money is for beyond buying and selling, and where it is found underground.
#   the smith      strikes a piece anew, colours its ports, sets another in
#   the merchant   sews the bag wider
#   mages and those who bear arms   teach a skill, for what is still missing
# Nothing here makes a hero stronger by numbers alone: a piece keeps its rarity
# and level, and a lesson does not raise what the skill draws on.

const Epithets = preload("res://actors/enemy/epithets.gd")
const Placement = preload("res://world/placement.gd")
const SealWardens = preload("res://world/seal_wardens.gd")
const WorldObjectDefs = preload("res://world/world_object_defs.gd")
const C = MapDefinitions.CellType

const FORGE = "装備に手を入れてもらう"
const LEARN = "技を教わる"
const FILL = "星灯に星屑を足してもらう（%d粒・%dG）"
const FILLERS = ["mage", "wandering_mage"] # who keep stardust for the lamps (world/star_lamps.gd)
const WIDEN = "鞄を大きくしてもらう（%d列増える・%dG）"

const BAG_COLUMNS = 10          # as one sets out
const BAG_STEP = 2
const BAG_PRICES = [120, 260, 450]

const REFORGE_PRICES = [70, 90, 130, 200, 300] # by rarity
const REFORGE_OFFERS = 3
const COLOUR_PRICE = 45
const PRISM_PRICE = 280         # one to a piece
const PORT_PRICES = [60, 120, 220] # the first, the second, the third
const MOST_PORTS = 3
const SIDES = {Vector2i.UP: "上", Vector2i.RIGHT: "右", Vector2i.DOWN: "下", Vector2i.LEFT: "左"}

const LESSONS = 3               # what one person can teach
const LESSON_PRICE = 40
const LESSON_PER_POINT = 15     # for every point of level, ability and colour still missing
const MAGIC = ["fireball", "iceball", "heal", "freeze", "lightning", "explosion", "meteor", "teleport", "wall",
	"rune_mark", "water_escape", "water_gun", "terrain_scoop", "pull_vortex", "recall", "place_swap"]
const TEACHERS = {
	"mage": MAGIC, "wandering_mage": MAGIC,
	"swordsman": ["helm_splitter", "gale_thrust", "cyclone_slash", "blood_beam", "super_seoi_nage", "collapse"],
	"guard": ["helm_splitter", "gale_thrust", "super_seoi_nage", "blank_shot", "grass_snipe"],
}

# Those who know what a coin is: [how often they carry any, from, to].
const PURSES = {
	"goblin": [0.5, 3, 7], "orc": [0.5, 5, 11], "flame_scatterer": [0.5, 3, 8], "merman": [0.5, 6, 12],
	"skeleton": [0.4, 4, 10], "skeleton_archer": [0.4, 4, 10], "prankster_imp": [1.0, 12, 26],
	"animated_armor": [0.4, 10, 20], "shadow": [0.3, 8, 18], "minotaur": [0.7, 14, 28],
	"armored_skeleton": [0.5, 12, 24], "red_orc": [0.6, 15, 30], "grim_reaper": [0.5, 20, 40], "dragon": [0.7, 18, 36],
}
const WARDEN_PURSE = 120        # what travellers laid before the star
const FINDS = [["bones", 0.75], ["bones", 0.3], ["chest", 0.35]] # on every floor underground

const SMITH = "旅の鍛冶"
const OUT_OF_SIGHT = 8

var campaign
var main
var smiths := {}   # villages where a smith has been seen to
var told := false  # what money is for
var rng := RandomNumberGenerator.new()

func _init(owner_campaign):
	campaign = owner_campaign
	main = campaign.main

func pack() -> Dictionary: return {"smiths": smiths.duplicate(), "told": told}

func unpack(data: Dictionary):
	smiths = data.get("smiths", {}).duplicate()
	told = bool(data.get("told", false))

# ---------------------------------------------------------------- where money is

# A purse goes to whoever had a hand in it.
func on_fallen(enemy):
	var gold = 0
	if SealWardens.is_one(enemy): gold = WARDEN_PURSE
	elif PURSES.has(str(enemy.enemy_id)):
		var purse = PURSES[str(enemy.enemy_id)]
		var titled = Epithets.is_titled(enemy)
		if titled or rng.randf() < purse[0]: gold = rng.randi_range(purse[1], purse[2]) * (2 if titled else 1)
	if gold <= 0: return
	main.player.gold += gold
	_log(("星守の前に供えられていた %dG を手に入れた。" if SealWardens.is_one(enemy) else enemy.enemy_name + "の懐から %dG を見つけた。") % gold, UiPalette.ACCENT)
	tell()

# Once, with the first coins in hand.
func tell():
	if told or main.player.gold <= 0: return
	told = true
	_log("お金は村で使える。鍛冶屋は装備に手を入れ、商人は鞄を大きくし、魔道士や剣士は技を教えてくれる。", UiPalette.TEXT_DIM)

# Those who came this far before, and what they hid: on a floor just made.
func lay_finds():
	if main.current_floor <= 0 or in_village() or main._current_branch == campaign.FINAL_BRANCH or main._rooms.size() < 2: return
	var walkable = Placement.on_foot(main)
	for find in FINDS:
		if rng.randf() >= find[1]: continue
		for attempt in 8:
			var cell = Placement.item_cell(main, main._rooms[rng.randi_range(1, main._rooms.size() - 1)], walkable)
			if cell == Placement.NOWHERE or main.world_objects.object_at(cell) != null: continue
			var entry = WorldObjectDefs._make_entry(main._map_data, find[0], cell, rng)
			entry["discovered"] = false
			main.world_objects._spawn(entry)
			break
	main.world_objects._show_remembered()

# ------------------------------------------------------------- a smith everywhere

func in_village() -> bool:
	if main._is_on_world_map: return false
	if main.current_floor == 0: return main._world_map_data[main._world_player_pos.x][main._world_player_pos.y] == MapDefinitions.WorldCell.VILLAGE
	return main.current_floor == campaign.VILLAGE_FLOOR and not main.in_tower() and main._current_branch != campaign.FINAL_BRANCH

func _village() -> String:
	return "%s/%d/%d" % [VillageLife.village_key(main), main.current_floor, main._current_branch if main.current_floor > 0 else 0]

# After every turn. A village without a forge has a travelling smith passing through.
func tick():
	if main.player.hp <= 0 or not in_village() or smiths.has(_village()): return
	if not _townsfolk().any(func(npc): return ResidentLore.role_of(npc) == "smith"):
		var cell = _corner()
		if cell == Vector2i(-1, -1): return # tried again next turn
		main._spawn_single_npc(EnemyDatabase.get_enemy_def("guard"), Vector2(cell) * main.TILE_SIZE).enemy_name = SMITH
	smiths[_village()] = true
	_log("どこかで槌の音がする。鍛冶屋がいるようだ。", UiPalette.TEXT_DIM)

func _townsfolk() -> Array:
	return main.get_tree().get_nodes_in_group("npcs").filter(func(npc): return is_instance_valid(npc) and not npc.is_queued_for_deletion() and npc.is_npc and not npc.is_in_group("allies"))

# Out of doors, out of sight, and to be reached on foot.
func _corner() -> Vector2i:
	var player: Vector2i = main.tile_map.local_to_map(main.player.position)
	var homes = _townsfolk().map(func(npc): return npc.home_rect)
	var taken = Placement._taken(main)
	for attempt in 80:
		var cell = Vector2i(rng.randi_range(5, main.MAP_WIDTH - 6), rng.randi_range(5, main.MAP_HEIGHT - 6))
		if not main._map_data[cell.x][cell.y] in [C.FLOOR, C.GRASS] or taken.has(cell) or main._visible_tiles[cell.x][cell.y]: continue
		if MapDefinitions.steps(cell, player) < OUT_OF_SIGHT or homes.any(func(home): return home.has_point(cell)): continue
		if main._astar_grid.get_id_path(player, cell).is_empty(): continue
		return cell
	return Vector2i(-1, -1)

# ---------------------------------------------------------------- what is offered

# The choices this person adds to a talk.
func offers(npc) -> Array:
	if not VillageTrade.can_trade(main, npc): return []
	var role = ResidentLore.role_of(npc)
	if role == "smith": return [FORGE]
	if role == "merchant" and widened() < BAG_PRICES.size(): return [WIDEN % [BAG_STEP, bag_price(npc)]]
	if role in FILLERS and campaign.lamps.missing() > 0: return [LEARN, FILL % [grains_for(npc), fill_price(npc, grains_for(npc))]]
	if TEACHERS.has(role): return [LEARN]
	return []

# True when it took a turn here and now; the smith and the teachers have a screen of their own.
func take(npc, option: String) -> bool:
	if option.begins_with(WIDEN.get_slice("（", 0)): return widen_bag(npc)
	if option.begins_with(FILL.get_slice("（", 0)): return fill_lamps(npc)
	var ui = main.get_node_or_null("/root/GameUI")
	if ui: ui.open_workshop(main, npc)
	return false

# What they are known for, in the list of who is in sight.
func trade_of(npc) -> String:
	if not VillageTrade.can_trade(main, npc): return ""
	var role = ResidentLore.role_of(npc)
	if role == "smith": return "装備に手を入れてくれる"
	if role in FILLERS: return "技を教え、星灯に星屑を足してくれる"
	if TEACHERS.has(role): return "技を教えてくれる"
	return ""

func price_for(npc, usual: int) -> int: return ceili(usual * VillageTrade.standing(main, npc).ask)

func _pay(npc, price: int):
	main.player.gold -= price
	npc.trade_state["purse"] = int(npc.trade_state.get("purse", 0)) + price # what they earn, they can buy with

# ---------------------------------------------------------------- the bag

func _bag(): return main.player.equipment_component.bag_data
func widened() -> int: return (_bag().size.x - BAG_COLUMNS) / BAG_STEP
func bag_price(npc) -> int: return price_for(npc, BAG_PRICES[widened()])

func widen_bag(npc) -> bool:
	if widened() >= BAG_PRICES.size(): return false
	var price = bag_price(npc)
	if main.player.gold < price:
		_log("所持金が足りない。（%dG必要）" % price)
		return false
	VillageTrade.open_shop(main, npc)
	_pay(npc, price)
	_bag().widen(BAG_STEP)
	_log("鞄を縫い広げてもらった。横に%d列、入る量が%dマス増えた。（%dG）" % [BAG_STEP, BAG_STEP * _bag().size.y, price], UiPalette.GOOD)
	return true

# ---------------------------------------------------------------- stardust

func fill_price(npc, grains: int) -> int: return price_for(npc, campaign.lamps.FILL_PRICE * grains)

# As many as there is room for and money enough; one, when there is not even that.
func grains_for(npc) -> int:
	var grains = campaign.lamps.missing()
	while grains > 1 and fill_price(npc, grains) > main.player.gold: grains -= 1
	return grains

func fill_lamps(npc) -> bool:
	var grains = grains_for(npc)
	var price = fill_price(npc, grains)
	if grains <= 0: return false
	if main.player.gold < price:
		_log("所持金が足りない。（%dG必要）" % price)
		return false
	VillageTrade.open_shop(main, npc)
	_pay(npc, price)
	campaign.lamps.fill_all(grains)
	_log("星灯に星屑を足してもらった。（%d粒・%dG）使った星灯は、入る粒がひとつ減っている。" % [grains, price], UiPalette.GOOD)
	return true

# ---------------------------------------------------------------- the smith

# Everything that can lie on the bench: [{item, grid, worn}], what is worn first.
func pieces() -> Array:
	var gear = main.player.equipment_component
	var out = []
	for grid in [gear.equipment_data, gear.bag_data]:
		for item in grid.items: if item.is_equippable(): out.append({"item": item, "grid": grid, "worn": grid == gear.equipment_data})
	return out

# What can be done to it: [{kind, title, item: how it would come out, price, port}].
func jobs(npc, item: BaseItem) -> Array:
	item.ensure_connectors()
	var out = []
	for made in reforgings(npc, item):
		out.append({"kind": "reforge", "title": "打ち直す：%s" % made.name, "item": made, "price": price_for(npc, REFORGE_PRICES[item.rarity]), "port": {}})
	var prism = item.connectors.any(func(port): return port.color == ConnectorRules.PRISM)
	for i in item.connectors.size():
		for color in ConnectorRules.COLORS + ([] if prism else [ConnectorRules.PRISM]):
			var port = item.connectors[i]
			if port.color == color: continue
			var made = _alike(item)
			made.connectors[i].color = color
			out.append({"kind": "colour", "title": "%s：%s → %s" % [port_name(item, i), ConnectorRules.NAMES[port.color], ConnectorRules.NAMES[color]], "item": made,
				"price": price_for(npc, PRISM_PRICE if color == ConnectorRules.PRISM else COLOUR_PRICE), "port": made.connectors[i]})
	var edge = _free_edge(item)
	if not edge.is_empty():
		for color in ConnectorRules.COLORS:
			var made = _alike(item)
			made.connectors.append({"cell": edge.cell, "direction": edge.direction, "color": color})
			out.append({"kind": "port", "title": "%s側に%sの端子を足す" % [SIDES[edge.direction], ConnectorRules.NAMES[color]], "item": made,
				"price": price_for(npc, PORT_PRICES[item.connectors.size()]), "port": made.connectors.back()})
	return out

func _alike(item: BaseItem) -> BaseItem: return ConnectorRules.rotated_copy(item, 0)

func port_name(item: BaseItem, index: int) -> String:
	var side = item.connectors[index].direction
	var same = range(item.connectors.size()).filter(func(i): return item.connectors[i].direction == side)
	return "%s側の端子%s" % [SIDES[side], "" if same.size() == 1 else "（%d）" % (same.find(index) + 1)]

# Where the smith would set the next port: a side that has none, if there is one.
func _free_edge(item: BaseItem) -> Dictionary:
	if item.connectors.size() >= MOST_PORTS: return {}
	var edges = []
	for cell in item.shape:
		for direction in SIDES:
			if item.shape.has(cell + direction) or item.connectors.any(func(port): return port.cell == cell and port.direction == direction): continue
			edges.append({"cell": cell, "direction": direction, "crowd": item.connectors.filter(func(port): return port.direction == direction).size()})
	var by = func(edge): return [edge.crowd, hash([item.id, edge.cell, edge.direction])]
	edges.sort_custom(func(a, b): return by.call(a) < by.call(b))
	return edges[0] if not edges.is_empty() else {}

# Three ways it could come out; the same three until the shop lays out new goods.
func reforgings(npc, item: BaseItem) -> Array:
	var base = ItemDatabase.get_item_by_id(VillageTrade.base_id(item))
	if base == null or not base.is_equippable() or VillageTrade.base_id(item) in VillageTrade.PARTS: return []
	var out = []
	var seen = [_affixes(item)]
	for i in REFORGE_OFFERS * 8:
		var made = EquipmentGenerator.reforged(item, base, hash([item.id, _village(), npc.trade_state.get("renew_at", 0), i]))
		if _affixes(made) in seen: continue
		seen.append(_affixes(made))
		out.append(made)
		if out.size() == REFORGE_OFFERS: break
	return out

# Two pieces that carry the same are the same work, whatever they are called.
func _affixes(item: BaseItem) -> String: return "%s|%s|%s" % [item.prefix_name, item.suffix_name, GearSwap.facts(item)[0]]

func job_refusal(job: Dictionary) -> String: return "所持金が足りない" if main.player.gold < job.price else ""

# How the hero would be afterwards, for something worn; else only the piece itself.
func outcome(piece: Dictionary, job: Dictionary) -> Array:
	if not piece.worn: return []
	var player = main.player
	var worn = GearSwap._copy(piece.grid, [piece.item])
	worn.place_item(_alike(job.item), piece.item.grid_position.x, piece.item.grid_position.y)
	return GearSwap.changes(GearSwap.measure(player, piece.grid, _bag()), GearSwap.measure(player, worn, _bag()), GearSwap._known(player))

func do_job(npc, piece: Dictionary, job: Dictionary) -> bool:
	if job_refusal(job) != "": return false
	_pay(npc, job.price)
	var item: BaseItem = piece.item
	var was = item.name
	if job.kind == "reforge": EquipmentGenerator.take_over(item, job.item)
	else: item.connectors.assign(job.item.connectors.duplicate(true))
	piece.grid.grid_changed.emit()
	match job.kind:
		"reforge": _log("%sを打ち直してもらい、%sになった。（%dG）" % [was, item.name, job.price], UiPalette.GOOD)
		"colour": _log("%sの端子を%sに塗り替えてもらった。（%dG）" % [was, ConnectorRules.NAMES[job.port.color], job.price], UiPalette.GOOD)
		"port": _log("%sに%sの端子を足してもらった。（%dG）" % [was, ConnectorRules.NAMES[job.port.color], job.price], UiPalette.GOOD)
	return true

# ---------------------------------------------------------------- the teachers

# What this person can teach. Settled when first asked, with what is new to the player first.
func lessons(npc) -> Array:
	if not npc.trade_state.has("teaches"):
		var pool: Array = TEACHERS[ResidentLore.role_of(npc)].duplicate()
		for i in range(pool.size() - 1, 0, -1):
			var k = rng.randi_range(0, i)
			var held = pool[i]
			pool[i] = pool[k]
			pool[k] = held
		var unknown = pool.filter(func(id): return not main.player.base_known_skills.has(id))
		npc.trade_state["teaches"] = (unknown + pool.filter(func(id): return not unknown.has(id))).slice(0, LESSONS)
	return npc.trade_state.teaches.map(func(id): return {"id": id, "skill": SkillDatabase.get_skill_by_id(id), "price": price_for(npc, lesson_price(id))})

# How far off the player is from finding it out alone.
func missing_for(id: String) -> int:
	var player = main.player
	var need = player.SKILL_LEARNING_REQUIREMENTS[id]
	var gap = maxi(0, need.level - player.level) + maxi(0, need.str - player.strength) + maxi(0, need.dex - player.dexterity) + maxi(0, need.int - player.intelligence)
	for color in player.SKILL_COLOR_REQUIREMENTS.get(id, {}): gap += maxi(0, player.SKILL_COLOR_REQUIREMENTS[id][color] - player.get_connector_affinity(color))
	return gap

func lesson_price(id: String) -> int: return LESSON_PRICE + LESSON_PER_POINT * missing_for(id)

func lesson_refusal(lesson: Dictionary) -> String:
	if main.player.base_known_skills.has(lesson.id): return "もう身についている"
	return "所持金が足りない" if main.player.gold < lesson.price else ""

func learn(npc, lesson: Dictionary) -> bool:
	if lesson_refusal(lesson) != "": return false
	var player = main.player
	_pay(npc, lesson.price)
	player.base_known_skills.append(lesson.id)
	player._update_known_skills()
	_log("%sから「%s」を教わった。（%dG）" % [npc.enemy_name, lesson.skill.name, lesson.price], UiPalette.GOOD)
	player._announce_skill_learned(lesson.skill.name, str(lesson.skill.get("description", "")))
	return true

func _log(text: String, color: Color = UiPalette.TEXT):
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, color)
