extends RefCounted

# How far the player is from the skills learnt by growing, and the way there.
# Each level brings one point of ability and one of colour, so the distance is
# counted in levels: the longest of the three shortfalls, not their sum.

const SkillDatabase = preload("res://skills/skill_database.gd")
const STATS = ["str", "dex", "int"]
const COLORS = ["red", "blue", "yellow", "purple"]
const LABELS = {"level": "Lv", "str": "力", "dex": "技", "int": "知力", "red": "赤", "blue": "青", "yellow": "黄", "purple": "紫"}
const STAT_NAMES = {"str": "strength", "dex": "dexterity", "int": "intelligence"} # as the level-up choices call them

static func have(player, key: String) -> int:
	if key == "level": return player.level
	return int(player.get(STAT_NAMES[key])) if key in STATS else player.get_connector_affinity(key)

# What a skill asks for; parameters it does not care about are left out.
static func need(player, id: String) -> Dictionary:
	var result = {}
	for source in [player.SKILL_LEARNING_REQUIREMENTS[id], player.SKILL_COLOR_REQUIREMENTS.get(id, {})]:
		for key in source:
			if int(source[key]) > 0: result[key] = int(source[key])
	return result

static func missing(player, id: String) -> Dictionary:
	var result = {}
	var wanted = need(player, id)
	for key in wanted:
		if have(player, key) < wanted[key]: result[key] = wanted[key] - have(player, key)
	return result

static func learned(player, id: String) -> bool: return player.base_known_skills.has(id)

static func _picks(lack: Dictionary, keys: Array) -> Array:
	var result = []
	for key in keys:
		for i in lack.get(key, 0): result.append(key)
	return result

# Levels still to gain, on top of the choices already waiting to be made.
static func levels_to_go(player, id: String) -> int:
	var lack = missing(player, id)
	return maxi(lack.get("level", 0), maxi(_picks(lack, STATS).size() - player.pending_growth_choices, _picks(lack, COLORS).size() - player.pending_connector_choices))

# Every skill learnt by growing: the nearest first, the learned ones last.
static func all(player) -> Array:
	var rows = []
	for id in player.SKILL_LEARNING_REQUIREMENTS:
		var lack = missing(player, id)
		rows.append({"id": id, "name": SkillDatabase.get_skill_by_id(id).get("name", id), "need": need(player, id), "missing": lack,
			"levels": maxi(0, levels_to_go(player, id)), "points": _picks(lack, STATS + COLORS).size(), "learned": learned(player, id)})
	rows.sort_custom(func(a, b):
		for key in ["learned", "levels", "points"]:
			if a[key] != b[key]: return int(a[key]) < int(b[key])
		return a.id < b.id)
	return rows

# The way to a skill, one entry a level: {level, stat, color}. "" is a free
# choice, null one that has already been made.
static func steps(player, id: String) -> Array:
	var lack = missing(player, id)
	var stats = _picks(lack, STATS)
	var colors = _picks(lack, COLORS)
	var open = maxi(player.pending_growth_choices, player.pending_connector_choices)
	var result = []
	for i in open + maxi(0, levels_to_go(player, id)):
		var step = {"level": player.level - open + 1 + i, "stat": null, "color": null}
		if i >= open - player.pending_growth_choices: step.stat = stats.pop_front() if not stats.is_empty() else ""
		if i >= open - player.pending_connector_choices: step.color = colors.pop_front() if not colors.is_empty() else ""
		result.append(step)
	return result

# Other skills picked up while walking that way: [{id, name, level}].
static func on_the_way(player, id: String) -> Array:
	var values = {}
	for key in LABELS: values[key] = have(player, key)
	var found = []
	var rest = player.SKILL_LEARNING_REQUIREMENTS.keys().filter(func(other): return other != id and not learned(player, other))
	for step in steps(player, id):
		values.level = maxi(values.level, step.level)
		for pick in [step.stat, step.color]:
			if pick: values[pick] += 1
		for other in rest.duplicate():
			var wanted = need(player, other)
			if wanted.keys().all(func(key): return values[key] >= wanted[key]):
				rest.erase(other)
				found.append({"id": other, "name": SkillDatabase.get_skill_by_id(other).get("name", other), "level": step.level})
	return found

# The skill the player is working towards, or "".
static func goal(player) -> String:
	var id = str(player.skill_goal)
	return id if player.SKILL_LEARNING_REQUIREMENTS.has(id) and not learned(player, id) else ""

# The skills one more point brings closer: the goal first, then the nearest.
static func helped_by(player, key: String) -> Array:
	var aim = goal(player)
	var rows = all(player).filter(func(row): return not row.learned and row.missing.has(key))
	var first = rows.filter(func(row): return row.id == aim)
	return first + rows.filter(func(row): return row.id != aim)
