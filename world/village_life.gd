class_name VillageLife
extends RefCounted

# Village residents and their belongings. Every building VillageBuilder lays
# out gets its owner inside and a few things that belong to them. Taking one
# of those while the owner can see you may turn them hostile.

const TILE_SIZE = MapDefinitions.TILE_SIZE
const WorldItemScene = preload("res://items/world_item.tscn")
const OWNER_TAG = "owner_tag"
const OWNER_NAME = "owner_name"
const STOLEN_AT = "stolen_at"   # the village a stolen thing would be recognised in
# Each further theft the same owner sees makes them likelier to snap.
const REPEAT_ANGER = 0.2
const Household = preload("res://world/household.gd")

static var _tag_counter: int = 0

# Spawns each building's owner and belongings. Returns how many residents came.
static func populate(main: Node, village: Dictionary) -> int:
	var residents = 0
	for b in village.get("buildings", []):
		var definition = EnemyDatabase.get_enemy_def(str(b.get("owner", "")))
		if definition.is_empty():
			continue
		var tag = _new_tag()
		var cell: Vector2i = b.get("owner_cell", Vector2i(-1, -1))
		var floor_cells: Array = b.get("floor_cells", [])
		if cell == Vector2i(-1, -1) and not floor_cells.is_empty():
			cell = floor_cells.pick_random()
		var owner_name = str(b.get("owner_name", definition.get("name", "")))
		if cell != Vector2i(-1, -1):
			var npc = main._spawn_single_npc(definition, Vector2(cell) * TILE_SIZE)
			if npc:
				npc.enemy_name = owner_name
				npc.owner_tag = tag
				npc.theft_anger = float(b.get("anger", 0.5))
				npc.home_rect = b.get("rect", Rect2i())
				residents += 1
		var spots: Array = b.get("item_cells", []).duplicate()
		spots.shuffle()
		var count_range: Array = b.get("count", [1, 1])
		var count = mini(randi_range(count_range[0], count_range[1]), spots.size())
		var pool: Array = b.get("items", [])
		for i in range(count):
			if pool.is_empty():
				break
			var base = ItemDatabase.get_item_by_id(str(pool.pick_random()))
			if base == null:
				continue
			var item: BaseItem = base.duplicate(true)
			mark_owned(item, tag, owner_name)
			var world_item = WorldItemScene.instantiate()
			world_item.position = Vector2(spots[i]) * TILE_SIZE
			world_item.set_item(item)
			world_item.add_to_group("items")
			world_item.add_to_group("entities")
			main.add_child(world_item)
	return residents

static func _new_tag() -> String:
	_tag_counter += 1
	return "own_%d_%x" % [_tag_counter, randi()]

static func mark_owned(item: BaseItem, tag: String, owner_name: String) -> void:
	item.set_meta(OWNER_TAG, tag)
	item.set_meta(OWNER_NAME, owner_name)
	# Walking over someone's things must not take them; picking up is deliberate.
	item.auto_pickup_ignored = true

static func village_key(main: Node) -> String:
	return "%d,%d" % [main._world_player_pos.x, main._world_player_pos.y]

static func is_owned(item) -> bool:
	return item != null and item is BaseItem and item.has_meta(OWNER_TAG)

static func owner_name_of(item) -> String:
	if not is_owned(item):
		return ""
	return str(item.get_meta(OWNER_NAME, "誰か"))

static func find_owner(main: Node, tag: String) -> Node:
	if tag == "":
		return null
	for npc in main.get_tree().get_nodes_in_group("npcs"):
		if not is_instance_valid(npc) or npc.is_queued_for_deletion():
			continue
		if "owner_tag" in npc and npc.owner_tag == tag and npc.is_npc and npc.hp > 0:
			return npc
	return null

static func owner_sees_player(main: Node, owner: Node) -> bool:
	var player = main.get("player")
	if not is_instance_valid(owner) or not is_instance_valid(player):
		return false
	if main.get("turn_manager") and main.turn_manager.has_method("can_actor_see"):
		return main.turn_manager.can_actor_see(owner, player)
	var from = main.tile_map.local_to_map(owner.position)
	var to = main.tile_map.local_to_map(player.position)
	return Vector2(from).distance_to(Vector2(to)) <= 10.0 and main._has_line_of_sight(from, to)

# Called once an item has gone into the player's hands, whichever way.
# Returns "" (not owned), "unseen", "warned" or "hostile".
static func on_item_taken(main: Node, item) -> String:
	if not is_owned(item) or main == null:
		return ""
	var tag = str(item.get_meta(OWNER_TAG))
	var owner_name = owner_name_of(item)
	item.remove_meta(OWNER_TAG)
	item.remove_meta(OWNER_NAME)
	item.set_meta(STOLEN_AT, village_key(main))
	item.auto_pickup_ignored = false
	var owner = find_owner(main, tag)
	var open_sky = main.campaign.open_sky if main.get("campaign") else null
	var woke = open_sky != null and owner != null and open_sky.is_abed(owner) and open_sky.stirs(owner)
	if owner == null or not woke and not owner_sees_player(main, owner):
		_log(main, "%s の %s をこっそり手に入れた。" % [owner_name, item.name], Color(0.7, 0.7, 0.8))
		return "unseen"
	var seen = int(owner.get_meta("thefts_seen", 0)) + 1
	owner.set_meta("thefts_seen", seen)
	var chance = clampf(float(owner.theft_anger) + REPEAT_ANGER * (seen - 1), 0.0, 1.0)
	if randf() < chance:
		_log(main, "%s に %s を盗むところを見られた！" % [owner.enemy_name, item.name], Color(1.0, 0.35, 0.3))
		owner.affection = clampi(owner.affection - 50, -100, 100)
		owner._make_hostile()
		return "hostile"
	owner.affection = clampi(owner.affection - 20, -100, 100)
	_log(main, "%s が %s を盗むのを見ていた……次は見逃してくれないだろう。" % [owner.enemy_name, item.name], Color(1.0, 0.65, 0.25))
	return "warned"

# Residents keep to their own building: they wander inside it, and head back when
# they have strayed. On an outing (Household) they wander around it instead.
static func homebound_directions(main: Node, npc: Node, directions: Array) -> Array:
	if not ("home_rect" in npc) or not npc.is_npc or npc.home_rect.size == Vector2i.ZERO:
		return directions
	var home: Rect2i = npc.home_rect
	var grid: Vector2i = main.tile_map.local_to_map(npc.position)
	var strolls = Household.strolls(npc)
	var reach = home.grow(Household.STROLL if strolls else 1)
	if not reach.has_point(grid):
		var target = Vector2(home.get_center())
		var sorted = directions.duplicate()
		sorted.sort_custom(func(a, b): return (Vector2(grid) + a).distance_to(target) < (Vector2(grid) + b).distance_to(target))
		return sorted.slice(0, 3)
	if randf() < 0.5:
		return []
	var inside = []
	for d in directions:
		var next = grid + Vector2i(d)
		if not reach.has_point(next) or strolls and home.has_point(next): continue
		if not main._is_grid_in_bounds(next) or main._map_data[next.x][next.y] == MapDefinitions.CellType.DOOR_CLOSED: continue # that takes a reason
		inside.append(d)
	return inside

static func _log(main: Node, text: String, color: Color) -> void:
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui:
		log_ui.add_log(text, color)
