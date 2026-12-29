extends RefCounted

# 品まね: a creature that lies about looking like something worth picking up.
#
# While enemy.disguised is set it passes for an item everywhere: on the map, in
# the IN SIGHT list, in tooltips and for auto-explore, and nothing treats it as
# a foe. Two things give it away: one character of its name is wrong, and it
# breathes where real things float. Walking onto it wastes the turn and it bites
# first; hitting it from afar gives you the first blow. What it imitates is real
# and drops when it dies (enemy.inventory_items holds it).

const Placement = preload("res://world/placement.gd")

const ID = "mimic"
const FIRST_FLOOR = 2
const CHANCE = 30 # % of floors with one
const BRANCHES_WITHOUT = [10, 90, MapDefinitions.TOWER] # the beginner dungeon, the last furnace and the tower

# Look-alike characters. Every name of a thing found on a floor needs one.
const LOOKALIKE = {
	"薬": "楽", "水": "氷", "剣": "険", "盾": "循", "鎧": "凱", "巻": "券", "輪": "輸", "筒": "箇",
	"肉": "内", "爪": "瓜", "草": "革", "衣": "依", "着": "看", "殻": "穀", "核": "該", "木": "本", "杖": "枝",
	"賊": "賦", "腕": "碗", "脚": "却", "角": "用", "欠": "久", "鎌": "鎖", "耳": "取", "袋": "裂",
	"糖": "糠", "測": "側", "灯": "灼",
}

static func is_hidden(entity) -> bool:
	return is_instance_valid(entity) and "disguised" in entity and entity.disguised

# What it pretends to be, and what it leaves behind.
static func prize(enemy) -> BaseItem:
	return enemy.inventory_items[0] if not enemy.inventory_items.is_empty() else null

static func false_name(item: BaseItem) -> String:
	for i in range(item.name.length() - 1, -1, -1):
		if LOOKALIKE.has(item.name[i]): return item.name.left(i) + LOOKALIKE[item.name[i]] + item.name.substr(i + 1)
	return item.name.left(-1) + "?"

static func hidden_in(main) -> Array:
	if not main.is_inside_tree(): return [] # the lists on the screen may ask between two journeys
	return main.get_tree().get_nodes_in_group("enemies").filter(func(e): return is_hidden(e) and not e.is_queued_for_deletion())

static func disguise(enemy, item: BaseItem):
	enemy._inventory_initialized = true
	enemy.inventory_items.assign([item])
	enemy.noticed_player = false
	enemy.disguised = true

# Called before anything else on its turn. True: it lies still.
static func act(enemy, main) -> bool:
	if enemy.disguised: return true
	# Lost you: it goes back to looking harmless where it is.
	if enemy.noticed_player or prize(enemy) == null or main._can_player_recognize_entity(enemy): return false
	var cell: Vector2i = main.tile_map.local_to_map(enemy.position)
	if not main._is_grid_in_bounds(cell) or main._map_data[cell.x][cell.y] not in FallenItems.GROUND or main.get_item_at_grid(cell) != null: return false
	enemy.disguised = true
	return true

static func reveal(enemy, line := "%s は品まねだった！"):
	if not is_hidden(enemy): return
	var alias = false_name(prize(enemy)) if prize(enemy) else "それ"
	enemy.disguised = false
	var main = enemy.get_parent()
	if main == null or not main.has_method("_can_player_recognize_entity"): return
	if main.visibility_manager: main.visibility_manager.update_single_entity_visibility(enemy)
	if not main._can_player_recognize_entity(enemy): return
	var log_ui = enemy.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(line % alias, Color(1.0, 0.6, 0.35))

# The player reaches for it: that was their turn, and now it is awake.
static func touch(enemy, main):
	reveal(enemy, "%s が牙をむいた！ 品まねだ！")
	TerrainTactics.notice(enemy, main)

# At most one on a floor, in any room but the one you arrive in.
static func place(main):
	if main.current_floor < FIRST_FLOOR or main.current_floor == 6 or main._current_branch in BRANCHES_WITHOUT or main._rooms.size() < 3: return
	if randi_range(1, 100) > CHANCE: return
	var cell: Vector2i = Placement.item_cell(main, main._rooms[randi_range(1, main._rooms.size() - 1)], Placement.on_foot(main))
	if cell != Vector2i.ZERO: spawn(main, cell, ItemDatabase.get_random_item(preload("res://world/furnace_heat.gd").depth_of(main) + 1))

static func spawn(main, cell: Vector2i, item: BaseItem):
	var enemy = load("res://actors/enemy/enemy.tscn").instantiate()
	enemy.apply_definition(EnemyDatabase.get_enemy_def(ID))
	var heat = preload("res://world/furnace_heat.gd").of(main)
	if heat: heat.warm(enemy, false)
	disguise(enemy, item)
	enemy.position = Vector2(cell) * MapDefinitions.TILE_SIZE
	enemy.add_to_group("enemies")
	enemy.add_to_group("entities")
	main.add_child(enemy)
	return enemy

# For saves and revisited floors; items stay as they are or go through `convert`.
static func pack(enemy, convert = null) -> Dictionary:
	if enemy.enemy_id != ID or prize(enemy) == null: return {}
	return {"disguised": enemy.disguised, "item": convert.call(prize(enemy)) if convert else prize(enemy)}

static func unpack(enemy, state: Dictionary, convert = null):
	if state.is_empty(): return
	enemy._inventory_initialized = true
	enemy.inventory_items.assign([convert.call(state.item) if convert else state.item])
	enemy.disguised = bool(state.disguised)
