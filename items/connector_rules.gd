class_name ConnectorRules
extends RefCounted

# The one place that decides how equipment connectors work: which facing ports
# link, what the links are worth, and the resonance a colour reaches with
# enough links. Equipment stats, the grid view and the drop preview all ask here.
#
# A port is {cell, direction, color} on an item. Two ports link when they face
# each other across a seam and their colours agree; a prism ("虹") port agrees
# with any colour and lends the link that colour. Ports that face each other in
# different colours are a crossing: no stats, but see LinkReactions.

const COLORS = ["red", "blue", "yellow", "purple"]
const PRISM = "prism"
const NAMES = {"red": "赤", "blue": "青", "yellow": "黄", "purple": "紫", "prism": "虹"}
const ROLES = {"red": "攻撃", "blue": "防御", "yellow": "命中", "purple": "会心"}

# Linked edges of one colour needed for resonance tier I and II.
const RESONANCE_STEPS = [2, 4]
const TIER_MARKS = ["", "Ⅰ", "Ⅱ"]
# Extra stats per tier; tier II replaces tier I.
const RESONANCE = {
	"red": [{"penetration_bonus": 0.10}, {"penetration_bonus": 0.20, "attack": 2}],
	"blue": [{"max_hp": 5}, {"max_hp": 12, "defense": 2}],
	"yellow": [{"dexterity": 1}, {"dexterity": 3}],
	"purple": [{"max_mp": 4}, {"max_mp": 8, "intelligence": 2}],
}
# What each point of the player's growth in the colour adds to its resonance,
# per tier (whole numbers only count once they are full).
const RESONANCE_GROWTH = {
	"red": [{"penetration_bonus": 0.01}, {"penetration_bonus": 0.02}],
	"blue": [{"max_hp": 1.0}, {"max_hp": 2.0}],
	"yellow": [{"dexterity": 1.0 / 3.0}, {"dexterity": 0.5}],
	"purple": [{"max_mp": 1.0}, {"max_mp": 2.0}],
}
# Every colour linked at least once: the opposite pull to resonance.
const HARMONY = {"crit_bonus": 0.05, "hit_bonus": 0.05}

const STAT_LABELS = {
	"attack": "攻撃", "defense": "防御", "hit_bonus": "命中", "crit_bonus": "会心",
	"penetration_bonus": "貫通", "max_hp": "最大HP", "max_mp": "最大MP",
	"dexterity": "技", "intelligence": "知力",
}
const PERCENT_STATS = ["hit_bonus", "crit_bonus", "penetration_bonus"]

# The colour two facing ports form, or "" when they do not link.
static func link_color(a: String, b: String) -> String:
	if a == b: return a # prism-to-prism links but lends no colour
	if a == PRISM and b in COLORS: return b
	if b == PRISM and a in COLORS: return a
	return ""

# Every link in the grid, each seam once. `exclude` is left out and `extra` is
# shown at `extra_pos` instead; that is how a drop is previewed before it happens.
static func find_links(grid, exclude: BaseItem = null, extra: BaseItem = null, extra_pos := Vector2i(-1, -1)) -> Array:
	var links = []
	for pair in _facing_ports(grid, exclude, extra, extra_pos):
		var color = link_color(pair.colors[0], pair.colors[1])
		if color == "": continue
		pair["color"] = color
		links.append(pair)
	return links

# Facing ports whose colours disagree ("混線"): no stats and no resonance, but
# the items are joined and the clash has an effect of its own (LinkReactions).
static func find_crossings(grid, exclude: BaseItem = null, extra: BaseItem = null, extra_pos := Vector2i(-1, -1)) -> Array:
	return _facing_ports(grid, exclude, extra, extra_pos).filter(func(pair):
		return pair.colors[0] != pair.colors[1] and pair.colors[0] in COLORS and pair.colors[1] in COLORS)

# Every pair of ports facing each other across a seam, once, whatever their
# colours: {a, b, from, to, direction, colors: [a's, b's]}.
static func _facing_ports(grid, exclude: BaseItem, extra: BaseItem, extra_pos: Vector2i) -> Array:
	var placements = []
	if grid:
		for item in grid.items:
			if item != exclude and item != extra:
				placements.append({"item": item, "origin": item.grid_position})
	if extra and extra_pos.x >= 0:
		placements.append({"item": extra, "origin": extra_pos})
	var occupancy = {}
	for p in placements:
		for cell in p.item.shape:
			occupancy[p.origin + cell] = p
	var pairs = []
	for p in placements:
		p.item.ensure_connectors()
		for port in p.item.connectors:
			var direction: Vector2i = port.get("direction", Vector2i.ZERO)
			# It takes two facing ports, so looking right/down finds each once.
			if direction != Vector2i.RIGHT and direction != Vector2i.DOWN: continue
			var from: Vector2i = p.origin + port.get("cell", Vector2i.ZERO)
			var to = from + direction
			var other = occupancy.get(to)
			if other == null or other.item == p.item: continue
			other.item.ensure_connectors()
			var other_local = to - other.origin
			for other_port in other.item.connectors:
				if other_port.get("cell", Vector2i.ZERO) != other_local: continue
				if other_port.get("direction", Vector2i.ZERO) != -direction: continue
				pairs.append({"a": p.item, "b": other.item, "from": from, "to": to, "direction": direction,
					"colors": [str(port.get("color", "")), str(other_port.get("color", ""))]})
				break
	return pairs

static func count_links(links: Array) -> Dictionary:
	var counts = {"red": 0, "blue": 0, "yellow": 0, "purple": 0, "prism": 0, "total": 0}
	for link in links:
		counts[link.color] = int(counts.get(link.color, 0)) + 1
		counts.total += 1
	return counts

static func resonance_tier(count: int) -> int:
	var tier = 0
	for step in RESONANCE_STEPS:
		if count >= step: tier += 1
	return tier

static func has_harmony(counts: Dictionary) -> bool:
	for color in COLORS:
		if int(counts.get(color, 0)) < 1: return false
	return true

# Stats the links give. `affinity` is the player's per-colour growth.
static func effects(counts: Dictionary, affinity: Dictionary = {}) -> Dictionary:
	var result = {"attack": 0, "defense": 0, "hit_bonus": 0.0, "crit_bonus": 0.0,
		"penetration_bonus": 0.0, "max_hp": 0, "max_mp": 0, "dexterity": 0, "intelligence": 0}
	var red = int(counts.get("red", 0))
	var blue = int(counts.get("blue", 0))
	var yellow = int(counts.get("yellow", 0))
	var purple = int(counts.get("purple", 0))
	result.attack += red * (1 + int(affinity.get("red", 0)))
	result.defense += blue * (1 + int(affinity.get("blue", 0)))
	result.hit_bonus += float(yellow) * (0.03 + float(affinity.get("yellow", 0)) * 0.01)
	result.crit_bonus += float(purple) * (0.03 + float(affinity.get("purple", 0)) * 0.01)
	for color in COLORS:
		var tier = resonance_tier(int(counts.get(color, 0)))
		if tier > 0:
			_add(result, resonance(color, tier, int(affinity.get(color, 0))))
	if has_harmony(counts):
		_add(result, HARMONY)
	return result

# A resonance tier's stats for a player with `points` of growth in the colour.
static func resonance(color: String, tier: int, points: int = 0) -> Dictionary:
	var stats = RESONANCE[color][tier - 1].duplicate()
	var growth = RESONANCE_GROWTH[color][tier - 1]
	for stat in growth:
		var more = float(growth[stat]) * points
		stats[stat] = stats.get(stat, 0) + (more if stat in PERCENT_STATS else floori(more + 0.001))
	return stats

static func _add(into: Dictionary, bonus: Dictionary):
	for stat in bonus:
		into[stat] = into.get(stat, 0) + bonus[stat]

# "攻撃+2 貫通+10%" for any stat dictionary (zero entries skipped).
static func format_stats(stats: Dictionary, signed := true) -> String:
	var parts = []
	for stat in STAT_LABELS:
		if not stats.has(stat): continue
		var value = stats[stat]
		if is_zero_approx(float(value)): continue
		var text: String
		if stat in PERCENT_STATS:
			text = "%d%%" % roundi(float(value) * 100.0)
		else:
			text = str(int(value))
		if signed and float(value) > 0: text = "+" + text
		parts.append(STAT_LABELS[stat] + text)
	return " ".join(parts)

static func resonance_name(color: String, tier: int) -> String:
	return "%s共鳴%s" % [NAMES[color], TIER_MARKS[tier]]

# What one colour's links are doing now and what the next tier would add.
static func describe_color(color: String, count: int, points: int = 0) -> Dictionary:
	var tier = resonance_tier(count)
	var info = {"tier": tier, "now": "", "next": "", "needed": 0}
	if tier > 0:
		info.now = "%s：%s" % [resonance_name(color, tier), format_stats(resonance(color, tier, points))]
	if tier < RESONANCE_STEPS.size():
		info.needed = RESONANCE_STEPS[tier] - count
		info.next = "あと%d本で%s（%s）" % [info.needed, resonance_name(color, tier + 1), format_stats(resonance(color, tier + 1, points))]
	return info

# The difference between two effect dictionaries, as display text.
static func describe_change(before: Dictionary, after: Dictionary) -> String:
	var delta = {}
	for stat in STAT_LABELS:
		var d = after.get(stat, 0) - before.get(stat, 0)
		if not is_zero_approx(float(d)): delta[stat] = d
	return format_stats(delta)

# "攻撃+4→+5" for every stat that differs.
static func describe_growth(before: Dictionary, after: Dictionary) -> String:
	var parts = []
	for stat in STAT_LABELS:
		var old = before.get(stat, 0)
		var new = after.get(stat, 0)
		if is_equal_approx(float(old), float(new)): continue
		var unit = "%" if stat in PERCENT_STATS else ""
		var shown = [old, new].map(func(v): return roundi(float(v) * 100.0) if unit != "" else int(v))
		parts.append("%s+%d%s→+%d%s" % [STAT_LABELS[stat], shown[0], unit, shown[1], unit])
	return " ".join(parts)

# Port keys ("x,y,dx,dy" in grid space) of every joined port, linked or
# crossed, for drawing.
static func linked_port_keys(joints: Array) -> Dictionary:
	var keys = {}
	for joint in joints:
		keys[port_key(joint.from, joint.direction)] = true
		keys[port_key(joint.to, -joint.direction)] = true
	return keys

static func port_key(cell: Vector2i, direction: Vector2i) -> String:
	return "%d,%d,%d,%d" % [cell.x, cell.y, direction.x, direction.y]

# Items joined by links, as arrays of two or more.
static func groups(links: Array) -> Array:
	var parent = {}
	var find = func(item):
		while parent[item] != item: item = parent[item]
		return item
	for link in links:
		for item in [link.a, link.b]:
			if not parent.has(item): parent[item] = item
		var root_a = find.call(link.a)
		var root_b = find.call(link.b)
		if root_a != root_b: parent[root_a] = root_b
	var by_root = {}
	for item in parent:
		var root = find.call(item)
		if not by_root.has(root): by_root[root] = []
		by_root[root].append(item)
	return by_root.values()

# A copy turned clockwise `turns` times; the original is left as it is.
static func rotated_copy(item: BaseItem, turns: int) -> BaseItem:
	var probe = item.duplicate() as BaseItem
	probe.shape = item.shape.duplicate()
	probe.connectors = item.connectors.duplicate(true)
	for i in posmod(turns, 4): probe.rotate()
	return probe
