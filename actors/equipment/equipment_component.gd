class_name EquipmentComponent
extends Node

# Use the new grid data class
const InventoryGridData = preload("res://items/inventory_grid_data.gd")
const BagPacking = preload("res://items/bag_packing.gd")

var bag_data: InventoryGridData
var equipment_data: InventoryGridData

# Signals for UI updates
signal component_initialized

func _ready():
	# Initialize Bag (e.g., 10x4)
	bag_data = InventoryGridData.new(Vector2i(10, 4)) # a merchant can sew it wider (world/village_works.gd)
	
	# Initialize Equipment Grid (e.g., 6x6)
	equipment_data = InventoryGridData.new(Vector2i(6, 6))
	equipment_data.equipment_only = true
	
	emit_signal("component_initialized")

# Into the first gap it fits, else by fitting the bag's things together again.
func add_to_bag(item: BaseItem) -> bool:
	var pos = bag_data.find_free_space(item)
	if pos.x != -1:
		return bag_data.place_item(item, pos.x, pos.y)
	return BagPacking.put(bag_data, item)

# Helper to equip item (find free space in equipment grid)
func equip_item(item: BaseItem) -> bool:
	if item == null or not item.is_equippable():
		return false
	var pos = equipment_data.find_free_space(item)
	if pos.x != -1:
		return equipment_data.place_item(item, pos.x, pos.y)
	return false

# Helper to unequip item (move from equipment grid to bag)
func unequip_item(item: BaseItem) -> bool:
	# Try to find space in bag
	var bag_pos = bag_data.find_free_space(item)
	if bag_pos.x != -1:
		# Remove from equipment
		equipment_data.remove_item(item)
		# Add to bag
		return bag_data.place_item(item, bag_pos.x, bag_pos.y)
	return false

# Calculate total stats from items in the equipment grid
func get_total_stats() -> Dictionary:
	var stats = {
		"attack": 0,
		"defense": 0,
		"max_hp": 0,
		"max_mp": 0,
		"strength": 0,
		"dexterity": 0,
		"intelligence": 0,
		"crit_bonus": 0.0,
		"hit_bonus": 0.0,
		"penetration_bonus": 0.0
	}
	
	for item in equipment_data.items:
		item.ensure_connectors()
		stats.attack += item.attack
		stats.defense += item.defense
		# BaseItem currently only has attack/defense, but we can assume extended logic later
		# For now, just sum what we have if the Item class supports it
		if "max_hp" in item: stats.max_hp += item.max_hp
		if "max_mp" in item: stats.max_mp += item.max_mp
		if "strength" in item: stats.strength += item.strength
		if "dexterity" in item: stats.dexterity += item.dexterity
		if "intelligence" in item: stats.intelligence += item.intelligence
		stats.crit_bonus += float(item.effects.get("crit_bonus", 0.0))
		stats.hit_bonus += float(item.effects.get("hit_bonus", 0.0))
		stats.penetration_bonus += float(item.effects.get("penetration_bonus", 0.0))

	# Links between ports, their resonance and the four-colour harmony.
	var connector_effects = get_connector_effects()
	for stat in connector_effects:
		stats[stat] = stats.get(stat, 0) + connector_effects[stat]

	return stats

func get_connector_links() -> Array:
	return ConnectorRules.find_links(equipment_data) if equipment_data else []

func get_connector_affinities() -> Dictionary:
	var affinity = {"red": 0, "blue": 0, "yellow": 0, "purple": 0}
	var owner_actor = get_parent()
	if owner_actor and owner_actor.has_method("get_connector_affinity"):
		for color in affinity: affinity[color] = owner_actor.get_connector_affinity(color)
	return affinity

# Raw edge counts stay separate from player-scaled effects.
func get_connector_effects() -> Dictionary:
	return ConnectorRules.effects(get_connector_bonus(), get_connector_affinities())

func get_connector_bonus() -> Dictionary:
	return ConnectorRules.count_links(get_connector_links())

# Equipment joined by links, as arrays of two or more items.
func get_connected_groups() -> Array:
	return ConnectorRules.groups(get_connector_links())

# What the way the equipment is joined does, beyond numbers (LinkReactions).
func get_link_reactions() -> Array:
	return LinkReactions.find(equipment_data) if equipment_data else []

func get_link_reaction_ids() -> Array:
	return LinkReactions.ids_of(get_link_reactions())
