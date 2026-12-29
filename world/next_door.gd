extends Node2D

# What stands, lies and lives on the land beyond the border, as far as it can be
# seen from this side. The area over there is not awake; these are pictures of
# what is kept of it, and they stay as they are until someone crosses over.
# Without them things would turn up out of nothing with the last step.

const ObjectNode = preload("res://world/world_object_node.gd")
const WorldItemScene = preload("res://items/world_item.tscn")
const EnemyScene = preload("res://actors/enemy/enemy.tscn")
const Mimic = preload("res://actors/enemy/mimic.gd")
const FurnaceHeat = preload("res://world/furnace_heat.gd")
const Epithets = preload("res://actors/enemy/epithets.gd")
const C = MapDefinitions.CellType
const SIZE = Vector2i(MapDefinitions.MAP_WIDTH, MapDefinitions.MAP_HEIGHT)
const OBJECT_LAYER = 3 # as on this side: WorldObjects 3, items 4, creatures 5

var main
var features := {} # tile, counted on from this area -> what lies on that ground (TerrainFeatures)
var _from := Vector2i(-1, -1)
var _areas := {} # area -> {land, holder, things: [{node, at, entry, shy}], cells}

func setup(owner_main):
	main = owner_main
	name = "NextDoor"

# After every look around.
func refresh():
	visible = main.current_floor == 0 and not main._is_on_world_map
	if not visible or _from != main._world_player_pos: _clear()
	if not visible: return
	_from = main._world_player_pos
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var step = Vector2i(dx, dy)
			if step == Vector2i.ZERO: continue
			var land: Dictionary = main.land_beyond(_from + step)
			if _areas.has(step):
				if is_same(_areas[step].land, land): continue
				_drop(step)
			if not land.is_empty(): _build(step, land)
	for step in _areas:
		for thing in _areas[step].things:
			var seen: bool = main.is_seen_beyond(thing.at)
			if thing.entry == null:
				thing.node.visible = seen and not (thing.shy and _hidden_in_grass(thing.at, step))
				continue
			# What grows or stands there is remembered, just as on this side.
			if seen and main.world_objects.discover(thing.node): _areas[step].land.erase("packed")
			thing.node.visible = thing.entry.get("discovered", false)
			thing.node.set_remembered(not seen)

func _hidden_in_grass(at: Vector2i, step: Vector2i) -> bool:
	var local = at - step * SIZE
	if _areas[step].land.map_data[local.x][local.y] != C.GRASS: return false
	var gap = (at - main.tile_map.local_to_map(main.player.position)).abs()
	return maxi(gap.x, gap.y) > 1

# What was kept of that land is no longer what it was.
func forget(area: Vector2i):
	if _areas.has(area - _from): _drop(area - _from)

func _clear():
	for step in _areas.keys(): _drop(step)

func _drop(step: Vector2i):
	for at in _areas[step].cells: features.erase(at)
	_areas[step].holder.queue_free()
	_areas.erase(step)

func _build(step: Vector2i, land: Dictionary):
	var holder = Node2D.new()
	holder.position = Vector2(step * SIZE) * MapDefinitions.TILE_SIZE
	add_child(holder)
	var things := []
	var add = func(node: Node2D, cell: Vector2i, entry = null, shy := false):
		for group in node.get_groups(): node.remove_from_group(group)
		node.visible = false
		holder.add_child(node)
		things.append({"node": node, "at": cell + step * SIZE, "entry": entry, "shy": shy})

	for entry in land.get("world_objects", []):
		var node = ObjectNode.new()
		node.setup(entry)
		node.z_index = OBJECT_LAYER
		node.set_spent(main.world_objects.is_spent(node))
		add.call(node, node.get_grid(), entry)
	for data in land.get("items", []):
		if data.item_data == null: continue
		var node = WorldItemScene.instantiate()
		node.item_data = data.item_data
		node.position = Vector2(data.grid_pos) * MapDefinitions.TILE_SIZE
		add.call(node, data.grid_pos)
	for data in land.get("enemies", []) + land.get("npcs", []):
		var node = _creature(data)
		add.call(node, data.grid_pos, null, not node.is_npc)
	var cells := []
	for entry in land.get("terrain_features", []):
		var at = Vector2i(int(entry.x), int(entry.y)) + step * SIZE
		features[at] = {"kind": str(entry.kind), "fuse": 0}
		cells.append(at)
	_areas[step] = {"land": land, "holder": holder, "things": things, "cells": cells}

func _creature(data: Dictionary) -> Node2D:
	var node = EnemyScene.instantiate()
	var definition = EnemyDatabase.get_enemy_def(str(data.enemy_id))
	node.process_mode = Node.PROCESS_MODE_DISABLED # a picture does not move
	node.enemy_id = str(data.enemy_id)
	node.enemy_name = str(data.enemy_name)
	node.hp = int(data.hp)
	node.max_hp = int(data.max_hp)
	node.is_npc = data.has("trade_items")
	if node.is_npc: node.base_color = definition.get("color", node.base_color)
	elif not definition.is_empty(): node.apply_behavior_definition(definition)
	Mimic.unpack(node, data.get("mimic", {}))
	FurnaceHeat.unpack(node, data.get("heat", {}))
	Epithets.unpack(node, data.get("titles", {}))
	node.position = Vector2(data.grid_pos) * MapDefinitions.TILE_SIZE
	return node
