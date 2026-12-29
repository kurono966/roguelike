class_name GearSwap
extends RefCounted

const PlayerStats = preload("res://actors/player_stats.gd")

# Moving gear between the bag, the equipment grid and the floor: where an item
# may go, what gives way for it, and what that changes in the end. The grid
# views, the quick keys and the comparison panel all ask here.
#
# A plan is {ok, reason, item, turns, pos, from, to, displaced}, `displaced`
# being [{item, turns, pos, to}] with `to` null for "left on the floor".
# Nothing is touched until apply(); outcome() works on copies.

const STATS = [["attack", "攻撃"], ["defense", "防御"], ["hit_bonus", "命中"], ["crit_bonus", "会心"],
	["penetration_bonus", "貫通"], ["max_hp", "最大HP"], ["max_mp", "最大MP"],
	["strength", "力"], ["dexterity", "技"], ["intelligence", "知力"]]
const EFFECT_NAMES = {"burn": "攻撃で炎上", "can_swim": "泳げる", "clairvoyance": "千里眼", "knockback": "吹き飛ばし",
	"crit_in_grass": "草むらで会心", "is_ranged": "射撃", "electric_resist": "雷に強い",
	"electric_immune": "雷無効", "fire_resist": "炎に強い", "fire_immune": "炎無効",
	"fire_focus": "炎魔法を強化", "ice_focus": "氷魔法を強化", "thunder_focus": "雷魔法を強化"}
const KIND_NAMES = {"weapon": "武器", "shield": "盾", "armor": "防具", "trinket": "装身具"}
const PACKING = {"bad": [0, "✕"], "average": [1, "△"], "good": [2, "〇"], "perfect": [3, "◎"]}
const MAX_OPTIONS = 3

# What is worth comparing with what.
static func kind(item: BaseItem) -> String:
	if not item.is_equippable(): return ""
	if LinkReactions.natures(item).has("shield"): return "shield"
	return {0: "weapon", 1: "armor"}.get(item.equipment_type, "trinket")

# ------------------------------------------------------------------ planning

# `home`: the grid the item leaves, where what it pushes out may go (null when
# it comes from the floor). `bag` takes what does not fit there.
static func plan(item: BaseItem, turns: int, pos: Vector2i, from, to, home, bag) -> Dictionary:
	var p = {"ok": false, "reason": "", "item": item, "turns": posmod(turns, 4), "pos": pos, "from": from, "to": to, "displaced": []}
	if to.equipment_only and not item.is_equippable():
		p.reason = "装備できない品"
		return p
	var shape = _turned_shape(item, p.turns)
	for cell in shape:
		if not _inside(to, pos + cell):
			p.reason = "枠からはみ出す"
			return p
	var cells = _cells(to, [item])
	var in_way = []
	for cell in shape:
		var other = cells.get(pos + cell)
		if other != null and not in_way.has(other): in_way.append(other)
	var taken = {to: _cells(to, [item] + in_way)}
	for cell in shape: taken[to][pos + cell] = item
	for grid in [home, bag]:
		if grid != null and not taken.has(grid): taken[grid] = _cells(grid, [item])
	in_way.sort_custom(func(a, b): return a.shape.size() > b.shape.size())
	for other in in_way:
		var spot = _room_for(other, p, home, bag, taken)
		if spot.is_empty():
			p.reason = "「%s」をよける場所がない" % other.name
			return p
		if spot.to != null:
			for cell in _turned_shape(other, spot.turns): taken[spot.to][spot.pos + cell] = other
		p.displaced.append(spot)
	p.ok = true
	return p

# Taking off: into the bag, wherever it fits.
static func take_off(item: BaseItem, equipment, bag) -> Dictionary:
	var spot = _free_spot(bag, item, _cells(bag))
	if spot.is_empty():
		return {"ok": false, "reason": "鞄に空きがない", "item": item, "turns": 0, "pos": Vector2i(-1, -1), "from": equipment, "to": bag, "displaced": []}
	return plan(item, spot.turns, spot.pos, equipment, bag, equipment, bag)

static func changes_nothing(p: Dictionary) -> bool:
	return p.from == p.to and p.turns == 0 and p.pos == p.item.grid_position

# The place the item leaves first (a straight exchange), then any room nearby.
static func _room_for(other: BaseItem, p: Dictionary, home, bag, taken: Dictionary) -> Dictionary:
	if home != null and not (home.equipment_only and not other.is_equippable()):
		var item: BaseItem = p.item
		for turns in 4:
			var shape = _turned_shape(other, turns)
			var origins = [item.grid_position]
			for own in item.shape:
				for cell in shape:
					var origin = item.grid_position + own - cell
					if not origins.has(origin): origins.append(origin)
			for origin in origins:
				if _fits(home, shape, origin, taken[home]): return {"item": other, "turns": turns, "pos": origin, "to": home}
	var spares = [bag]
	if home != null and home == p.to and home != bag: spares = [home, bag] # rearranging worn gear
	for grid in spares:
		if grid == null: continue
		var spot = _free_spot(grid, other, taken[grid])
		if not spot.is_empty(): return {"item": other, "turns": spot.turns, "pos": spot.pos, "to": grid}
	# The bag is full, but the item came off the floor: its place there is free.
	if home == null and not p.displaced.any(func(d): return d.to == null):
		return {"item": other, "turns": 0, "pos": Vector2i(-1, -1), "to": null}
	return {}

static func _free_spot(grid, item: BaseItem, taken: Dictionary) -> Dictionary:
	for turns in 4:
		var shape = _turned_shape(item, turns)
		for y in grid.size.y:
			for x in grid.size.x:
				if _fits(grid, shape, Vector2i(x, y), taken): return {"turns": turns, "pos": Vector2i(x, y)}
	return {}

static func _fits(grid, shape: Array, pos: Vector2i, taken: Dictionary) -> bool:
	for cell in shape:
		if not _inside(grid, pos + cell) or taken.has(pos + cell): return false
	return true

static func _inside(grid, cell: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, grid.size).has_point(cell)

static func _cells(grid, without: Array = []) -> Dictionary:
	var cells = {}
	for item in grid.items:
		if without.has(item): continue
		for cell in item.shape: cells[item.grid_position + cell] = item
	return cells

static func _turned_shape(item: BaseItem, turns: int) -> Array:
	return item.shape if turns % 4 == 0 else ConnectorRules.rotated_copy(item, turns).shape

# ------------------------------------------------------------------- doing it

# One move, however many items give way: each grid reports a single change, so
# HP is never cut by a moment without armour.
static func apply(p: Dictionary):
	var grids = []
	for grid in [p.from, p.to] + p.displaced.map(func(d): return d.to):
		if grid != null and not grids.has(grid): grids.append(grid)
	for grid in grids: grid.set_block_signals(true)
	if p.from != null: p.from.remove_item(p.item)
	for d in p.displaced: p.to.remove_item(d.item)
	for i in p.turns: p.item.rotate()
	p.to.place_item(p.item, p.pos.x, p.pos.y)
	for d in p.displaced:
		for i in d.turns: d.item.rotate()
		if d.to != null: d.to.place_item(d.item, d.pos.x, d.pos.y)
	for grid in grids: grid.set_block_signals(false)
	for grid in grids: grid.grid_changed.emit()

# ----------------------------------------------------------------- comparing

# The ways to put an item on, best first: into free room, then in exchange for
# something worn of the same kind. Each is {label, plan, changes}.
static func options(player, item: BaseItem, from, home) -> Array:
	var gear = player.equipment_component
	var worn = gear.equipment_data
	var bag = gear.bag_data
	var before = measure(player, worn, bag)
	var found = []
	var free = _best_plan(item, null, worn, from, home, bag)
	if free.get("ok", false): found.append(_option("空いた所に足す", player, free, before))
	var swaps = []
	for same_kind in [true, false]:
		if not same_kind and not (found.is_empty() and swaps.is_empty()): break
		for other in worn.items:
			if other == item or (kind(other) == kind(item)) != same_kind: continue
			var p = _best_plan(item, other, worn, from, home, bag)
			if not p.get("ok", false): continue
			var names = p.displaced.map(func(d): return d.item)
			if swaps.any(func(s): return s.plan.displaced.map(func(d): return d.item) == names): continue
			swaps.append(_option("%sと入れ替え" % "・".join(names.map(func(n): return n.name)), player, p, before))
	swaps.sort_custom(func(a, b): return a.worth > b.worth)
	found.append_array(swaps)
	return found.slice(0, MAX_OPTIONS)

static func _option(label: String, player, p: Dictionary, before: Dictionary) -> Dictionary:
	var after = outcome(player, p)
	return {"label": label, "plan": p, "changes": changes(before, after, _known(player)), "worth": _worth(after)}

static func _worth(m: Dictionary) -> float:
	return m.attack + m.defense + (m.max_hp + m.max_mp) * 0.3 + (m.hit_bonus + m.crit_bonus + m.penetration_bonus) * 20.0

static func _known(player) -> Array:
	return player.discovered_reactions if "discovered_reactions" in player else []

# The best place for an item: over `other`, or in free room when it is null.
# Fewest things pushed out, then most links, then snug, then unturned.
static func _best_plan(item: BaseItem, other, worn, from, home, bag) -> Dictionary:
	var cells = _cells(worn, [item])
	var spots = []
	for turns in 4:
		var probe = ConnectorRules.rotated_copy(item, turns)
		var origins = {}
		if other == null:
			for y in worn.size.y:
				for x in worn.size.x: origins[Vector2i(x, y)] = true
		else:
			for theirs in other.shape:
				for cell in probe.shape: origins[other.grid_position + theirs - cell] = true
		for origin in origins:
			var in_way = []
			var inside = true
			for cell in probe.shape:
				if not _inside(worn, origin + cell):
					inside = false
					break
				var hit = cells.get(origin + cell)
				if hit != null and not in_way.has(hit): in_way.append(hit)
			if inside and (other != null or in_way.is_empty()):
				spots.append({"turns": turns, "pos": origin, "probe": probe, "in_way": in_way})
	if spots.is_empty(): return {}
	var fewest = spots.reduce(func(low, s): return mini(low, s.in_way.size()), 99)
	var bases = {}
	for s in spots:
		s["rank"] = -1000.0 * s.in_way.size() - s.turns * 0.01 - (s.pos.y * 0.001 + s.pos.x * 0.0001)
		if s.in_way.size() > fewest: continue
		var key = s.in_way.map(func(i): return i.get_instance_id())
		if not bases.has(key): bases[key] = _copy(worn, [item] + s.in_way)
		var held = _cells(bases[key])
		var touching = 0
		for cell in s.probe.shape:
			for step in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
				if held.has(s.pos + cell + step): touching += 1
		s.rank += 10.0 * ConnectorRules.find_links(bases[key], null, s.probe, s.pos).size() + touching * 0.1
	spots.sort_custom(func(a, b): return a.rank > b.rank)
	var last = {}
	for s in spots.slice(0, 40):
		last = plan(item, s.turns, s.pos, from, worn, home, bag)
		if last.ok: return last
	return last

static func _copy(grid, without: Array) -> InventoryGridData:
	var copy = InventoryGridData.new(grid.size)
	copy.equipment_only = grid.equipment_only
	for item in grid.items:
		if not without.has(item): copy.place_item(ConnectorRules.rotated_copy(item, 0), item.grid_position.x, item.grid_position.y)
	return copy

# What the player would be after the plan, worked out on copies of the grids.
static func outcome(player, p: Dictionary) -> Dictionary:
	var gear = player.equipment_component
	var moved = [p.item] + p.displaced.map(func(d): return d.item)
	var copies = {gear.equipment_data: _copy(gear.equipment_data, moved), gear.bag_data: _copy(gear.bag_data, moved)}
	for move in [p] + p.displaced:
		if copies.has(move.to): copies[move.to].place_item(ConnectorRules.rotated_copy(move.item, move.turns), move.pos.x, move.pos.y)
	return measure(player, copies[gear.equipment_data], copies[gear.bag_data])

static func measure(player, worn, bag) -> Dictionary:
	var gear = player.equipment_component
	var real = [gear.equipment_data, gear.bag_data]
	var hp_now = _gear_hp(player)
	var mp_now = _gear_mp(player)
	gear.equipment_data = worn
	gear.bag_data = bag
	var counts = gear.get_connector_bonus()
	var m = {
		"attack": player.attack_power, "defense": player.defense_power,
		"hit_bonus": clampf(player.hit_rate, 0.0, 1.0), "crit_bonus": clampf(player.crit_rate, 0.0, 1.0),
		"penetration_bonus": clampf(player.penetration_rate, 0.0, 1.0),
		"strength": player.get_total_strength(), "dexterity": player.get_total_dexterity(), "intelligence": player.get_total_intelligence(),
		"max_hp": player.max_hp + _gear_hp(player) - hp_now, "max_mp": player.max_mp + _gear_mp(player) - mp_now,
		"counts": counts, "crossings": ConnectorRules.find_crossings(worn).size(),
		"reactions": gear.get_link_reaction_ids(), "packing": player.get_inventory_bonus_state().get("state", "average"),
		"effects": [], "skills": [],
	}
	for item in worn.items:
		for effect in item.effects:
			if EFFECT_NAMES.has(effect) and item.effects[effect] and not m.effects.has(effect): m.effects.append(effect)
		for skill in item.granted_skills:
			if not m.skills.has(skill): m.skills.append(skill)
	gear.equipment_data = real[0]
	gear.bag_data = real[1]
	return m

static func _gear_hp(player) -> int:
	return PlayerStats.max_hp_from_gear(player, player.equipment_component.get_total_stats())

static func _gear_mp(player) -> int:
	return PlayerStats.max_mp_from_gear(player, player.equipment_component.get_total_stats())

# The difference as [{text, now, good}]: numbers first, then what they come
# from. `now` is the value it ends at; a reaction never made stays a mystery.
static func changes(before: Dictionary, after: Dictionary, known: Array) -> Array:
	var list = []
	for stat in STATS:
		var percent = stat[0] in ConnectorRules.PERCENT_STATS
		var old = roundi(before[stat[0]] * 100.0) if percent else int(before[stat[0]])
		var now = roundi(after[stat[0]] * 100.0) if percent else int(after[stat[0]])
		if old == now: continue
		var unit = "%" if percent else ""
		list.append({"text": "%s%+d%s" % [stat[1], now - old, unit], "now": "" if stat[0] in ["strength", "dexterity", "intelligence"] else "%d%s" % [now, unit], "good": now > old})
	if before.packing != after.packing:
		list.append({"text": "整頓%s→%s" % [PACKING[before.packing][1], PACKING[after.packing][1]], "now": "", "good": PACKING[after.packing][0] > PACKING[before.packing][0]})
	var links = after.counts.total - before.counts.total
	if links != 0: list.append({"text": "接続 %+d" % links, "now": "", "good": links > 0})
	var crossed = after.crossings - before.crossings
	if crossed != 0: list.append({"text": "混線 %+d" % crossed, "now": "", "good": null})
	for color in ConnectorRules.COLORS:
		var was = ConnectorRules.resonance_tier(before.counts[color])
		var is_now = ConnectorRules.resonance_tier(after.counts[color])
		if is_now > was: list.append(_gain(ConnectorRules.resonance_name(color, is_now)))
		elif is_now < was: list.append(_loss(ConnectorRules.resonance_name(color, was)))
	var harmony = [ConnectorRules.has_harmony(before.counts), ConnectorRules.has_harmony(after.counts)]
	if harmony[1] and not harmony[0]: list.append(_gain("四色調和"))
	elif harmony[0] and not harmony[1]: list.append(_loss("四色調和"))
	for id in after.reactions:
		if not before.reactions.has(id): list.append(_gain("◆" + LinkReactions.info(id).name if known.has(id) else "◆未知の星座…？"))
	for id in before.reactions:
		if not after.reactions.has(id): list.append(_loss("◆" + LinkReactions.info(id).name))
	for set_name in ["effects", "skills"]:
		for id in after[set_name]:
			if not before[set_name].has(id): list.append(_gain(_trait_name(set_name, id)))
		for id in before[set_name]:
			if not after[set_name].has(id): list.append(_loss(_trait_name(set_name, id)))
	return list

static func _gain(what: String) -> Dictionary: return {"text": what, "now": "", "good": true}
static func _loss(what: String) -> Dictionary: return {"text": what + " 解除", "now": "", "good": false}

static func _trait_name(set_name: String, id: String) -> String:
	if set_name == "effects": return EFFECT_NAMES[id]
	return "技「%s」" % SkillDatabase.get_skill_by_id(id).get("name", id)

# What the item itself carries, in one or two short lines.
static func facts(item: BaseItem) -> Array:
	item.ensure_connectors()
	var own = {}
	for stat in ["attack", "defense", "max_hp", "max_mp", "strength", "dexterity", "intelligence"]:
		if int(item.get(stat)) != 0: own[stat] = item.get(stat)
	for stat in ConnectorRules.PERCENT_STATS:
		if item.effects.has(stat): own[stat] = item.effects[stat]
	var parts = []
	for stat in STATS:
		if not own.has(stat[0]): continue
		parts.append("%s%+d%s" % [stat[1], roundi(own[stat[0]] * 100.0) if stat[0] in ConnectorRules.PERCENT_STATS else int(own[stat[0]]), "%" if stat[0] in ConnectorRules.PERCENT_STATS else ""])
	for effect in item.effects:
		if EFFECT_NAMES.has(effect) and item.effects[effect]:
			parts.append(EFFECT_NAMES[effect] + ("%d" % item.effects.range if effect == "is_ranged" and item.effects.has("range") else ""))
	for skill in item.granted_skills: parts.append(_trait_name("skills", skill))
	var lines = [" ".join(parts) if not parts.is_empty() else "能力の補正なし"]
	var nature = LinkReactions.nature_text(item)
	if nature != "": lines.append("性質：" + nature)
	return lines

# Where the things in the way go: "丸盾 → 鞄".
static func displaced_lines(p: Dictionary) -> Array:
	return p.displaced.map(func(d):
		var place = "足元"
		if d.to != null: place = "場所を交代" if d.to == p.to else ("装備" if d.to.equipment_only else "鞄")
		return "%s → %s" % [d.item.name, place])
