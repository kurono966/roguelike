class_name LinkReactions
extends RefCounted

# What happens when particular pieces of equipment are joined. ConnectorRules
# counts links and turns them into numbers; this file looks at *what* is joined
# to *what* and gives each combination an effect of its own:
#
#   pair    two natures joined by any link (matching colours or crossed)
#   cross   two ports of different colours facing each other ("混線"):
#           no stats, but the clash does something odd
#   circuit the shape of the whole connected group
#
# Only data and detection live here. What a reaction does in play is in
# world/link_effects.gd. The same reaction never stacks.

# Natures are read from what an item is, not from its connectors.
const NATURE_NAMES = {
	"fire": "炎", "thunder": "雷", "water": "水", "slime": "粘液", "insect": "蟲",
	"beast": "獣", "hand": "手", "blade": "刃", "claw": "爪", "shot": "射",
	"shield": "盾", "armor": "鎧", "shadow": "影", "arcane": "魔", "life": "命", "ring": "輪",
}
const NATURES_BY_ID = {
	"rusty_sword": ["blade"], "long_sword": ["blade"], "fire_sword": ["blade"],
	"ge_claw": ["claw", "blade"], "mirrored_ge_claw": ["claw", "blade"],
	"goblin_arm": ["hand"], "minotaur_horn": ["beast"],
	"spider_leg": ["insect"], "zakomushi_shell": ["insect", "armor"],
	"slime_leg": ["slime"], "mantis_sickle": ["insect", "blade"], "bat_ear": ["beast"], "ember_sac": ["fire"],
	"round_shield": ["shield"], "cross_shield": ["shield"],
	"leather_armor": ["armor"], "plate_armor": ["armor"], "l_armor": ["armor"],
	"fire_staff": ["arcane", "fire"], "ice_staff": ["arcane", "water"], "thunder_staff": ["arcane", "thunder"],
	"mage_robe": ["arcane"], "thief_cloak": ["shadow"],
	"ring": ["ring"], "hunter_ring": ["ring"], "life_ring": ["ring", "life"],
}
# Effects give natures too, so a "炎を帯びた" blade burns like the fire sword.
const NATURES_BY_EFFECT = {
	"burn": "fire", "spark_core_effect": "thunder", "can_swim": "water", "is_ranged": "shot",
}

const PAIRS = [
	{"id": "steam_burst", "a": "fire", "b": "water", "name": "蒸気噴き",
		"effect": "近接で殴られると蒸気が噴き出し、相手の目をくらませる（6ターンに一度）。"},
	{"id": "incendiary", "a": "fire", "b": "shot", "name": "焼夷弾",
		"effect": "射撃が当たった敵が燃える。着弾した草や木、油などにも火がつく。"},
	{"id": "searing_shield", "a": "fire", "b": "shield", "name": "焼け盾",
		"effect": "近接で殴ってきた敵が燃え上がる。"},
	{"id": "arc_blade", "a": "thunder", "b": "blade", "name": "雷走り",
		"effect": "近接で会心が出ると、水がなくても敵から敵へ雷が走る。"},
	{"id": "railshot", "a": "thunder", "b": "shot", "name": "電磁弾",
		"effect": "射撃が相手を貫き、後ろ3マス以内の敵にも半分の威力の雷が届く。"},
	{"id": "living_battery", "a": "thunder", "b": "water", "name": "生体電池",
		"effect": "雷のダメージを受けず、代わりにMPが1～3回復する。"},
	{"id": "molt", "a": "insect", "b": "insect", "name": "脱皮",
		"effect": "力尽きる一撃を受けても、殻を脱いでHP1で生き残る（150ターンに一度）。"},
	{"id": "silk_shot", "a": "insect", "b": "shot", "name": "糸引き弾",
		"effect": "射撃が当たった敵を2マス引き寄せる。間に穴や溶岩があれば落ちる。"},
	{"id": "ram_shield", "a": "beast", "b": "shield", "name": "角盾",
		"effect": "近接で殴ってきた敵を2マス突き飛ばす（3ターンに一度）。"},
	{"id": "sticky_fingers", "a": "hand", "b": "ring", "name": "手癖",
		"effect": "敵を倒すたびに、懐の金をくすねる。"},
	{"id": "acid_coat", "a": "slime", "b": "armor", "name": "粘膜鎧",
		"effect": "近接で殴られると、相手の足元に酸が飛び散る。"},
	{"id": "spellblade", "a": "arcane", "b": "blade", "name": "魔法剣",
		"effect": "魔法を使った直後の1ターンだけ、近接攻撃に知力ぶんの威力が乗る。"},
	{"id": "mana_bullet", "a": "arcane", "b": "shot", "name": "魔弾",
		"effect": "弾切れでも再装填の途中でも、MP1を弾にして撃てる。"},
	{"id": "shadow_pin", "a": "shadow", "b": "blade", "name": "影縫い",
		"effect": "近接の不意打ちが当たった敵を、約3割の確率で2ターン動けなくする。"},
	{"id": "silent_shot", "a": "shadow", "b": "shot", "name": "闇討ち",
		"effect": "気付いていない敵を撃っても、撃った場所を悟られない。"},
	{"id": "leech", "a": "life", "b": "blade", "name": "血吸い",
		"effect": "敵を倒すと、その最大HPの1割を吸い取って回復する（1～8）。"},
	{"id": "last_stand", "a": "life", "b": "armor", "name": "火事場の鎧",
		"effect": "HPが3割以下の間、受けるダメージが半分になる。"},
	{"id": "twin_claws", "a": "claw", "b": "claw", "name": "双爪",
		"effect": "近接攻撃が当たると、半分の威力でもう一撃入る。"},
	{"id": "second_swing", "a": "blade", "b": "blade", "name": "二の太刀",
		"effect": "近接攻撃を外しても、一度だけ振り直せる。"},
	{"id": "bulwark", "a": "shield", "b": "shield", "name": "不動の構え",
		"effect": "足踏み（待機）したターンは、受けるダメージが半分になる。"},
]

# Keyed by the two colours in ConnectorRules.COLORS order. A crossing grows with
# the player's points in its two colours, taken together (crossing_value):
# `growth` says what one point adds, `now` shows where it stands. 返し火花 is
# left out on purpose; it follows the attack power as it is.
const CROSSINGS = [
	{"id": "counter_spark", "a": "red", "b": "blue", "name": "返し火花",
		"effect": "近接で殴られると、攻撃力の4分の1で殴り返す。"},
	{"id": "overrun", "a": "red", "b": "yellow", "name": "流れ打ち",
		"effect": "近接攻撃を外すと、勢いのまま隣にいる別の敵に当たる。",
		"growth": "威力+1", "now": "威力+%d"},
	{"id": "blood_fuel", "a": "red", "b": "purple", "name": "血の触媒",
		"effect": "MPが足りないスキルも、不足1につきHP2を払って使える。",
		"growth": "払うHP-5%（半分まで）", "now": "払うHP-%d%%"},
	{"id": "sidestep", "a": "blue", "b": "yellow", "name": "見切り",
		"effect": "近接攻撃を2割の確率でかわし、直後に当てた一撃が必ず会心になる。",
		"growth": "かわす確率+1%（35%まで）", "now": "かわす確率%d%%"},
	{"id": "mana_shell", "a": "blue", "b": "purple", "name": "魔力の殻",
		"effect": "受けるダメージの半分までをMPが肩代わりする（MP1で2ダメージ）。",
		"growth": "MP1の肩代わり+0.1（3まで）", "now": "MP1で%.1fダメージ"},
	{"id": "backstep", "a": "yellow", "b": "purple", "name": "回り込み",
		"effect": "近接で会心を出すと敵の背後へすり抜ける。相手は約3割の確率で1ターン動けない。",
		"growth": "すり抜けざまに1ダメージ", "now": "すり抜けざまに%dダメージ"},
]

const RING_SIZE = 3
const CHAIN_SIZE = 4
const CIRCUITS = [
	{"id": "perpetual", "name": "永久機関", "recipe": "3つ以上の装備を輪につなぐ", "hint": "始まりも終わりもないつなぎ方",
		"effect": "3ターンごとに、HPとMPのうち減っているほうが1回復する。"},
	{"id": "charge_chain", "name": "蓄電連鎖", "recipe": "4つ以上の装備をひとつながりにする", "hint": "長くつなげるほど何かが溜まる",
		"effect": "近接攻撃を当てるたびに力が溜まり、4撃目が必ず会心になる。"},
]

static var _by_id := {}

static func all_ids() -> Array:
	_index()
	return _by_id.keys()

# The reaction's entry with its "kind" ("pair", "cross" or "circuit"), or {}.
static func info(id: String) -> Dictionary:
	_index()
	return _by_id.get(id, {})

static func _index():
	if not _by_id.is_empty(): return
	for source in [["pair", PAIRS], ["cross", CROSSINGS], ["circuit", CIRCUITS]]:
		for entry in source[1]:
			var copy = entry.duplicate()
			copy["kind"] = source[0]
			_by_id[entry.id] = copy

# The player's growth in a crossing's two colours, taken together.
static func crossing_points(id: String, affinity: Dictionary) -> int:
	var entry = info(id)
	if not entry.has("growth"): return 0
	return int(affinity.get(entry.a, 0)) + int(affinity.get(entry.b, 0))

# How strong a crossing is with that many points; LinkEffects plays by this.
static func crossing_value(id: String, points: int) -> float:
	match id:
		"overrun", "backstep": return float(points) # damage on top
		"blood_fuel": return minf(0.5, 0.05 * points) # share of the price let off
		"sidestep": return minf(0.35, 0.2 + 0.01 * points) # chance
		"mana_shell": return minf(3.0, 2.0 + 0.1 * points) # damage one MP takes
	return 0.0

# "威力+6": what the crossing's growth amounts to, or "" without any.
static func growth_now(id: String, points: int) -> String:
	if points <= 0 or not info(id).has("now"): return ""
	var value = crossing_value(id, points)
	if id in ["blood_fuel", "sidestep"]: value = roundf(value * 100.0)
	return info(id).now % value

# The effect as the player has it, with what growth has made of it.
static func effect_text(id: String, affinity: Dictionary = {}) -> String:
	var text = str(info(id).get("effect", ""))
	var now = growth_now(id, crossing_points(id, affinity))
	return text if now == "" else "%s〔適性で%s〕" % [text, now]

# "赤・黄の適性1につき 威力+1", or "" for a reaction that does not grow.
static func growth_text(id: String) -> String:
	var entry = info(id)
	if not entry.has("growth"): return ""
	return "%s・%sの適性1につき %s" % [ConnectorRules.NAMES[entry.a], ConnectorRules.NAMES[entry.b], entry.growth]

static func natures(item: BaseItem) -> Array:
	var out = []
	if item == null or not item.is_equippable(): return out
	out.append_array(NATURES_BY_ID.get(item.id.split("_generated_")[0], []))
	for effect in NATURES_BY_EFFECT:
		var nature = NATURES_BY_EFFECT[effect]
		if not item.effects.has(effect) or out.has(nature): continue
		if item.effects[effect] is bool and not item.effects[effect]: continue
		out.append(nature)
	return out

static func nature_text(item: BaseItem) -> String:
	return "・".join(natures(item).map(func(n): return NATURE_NAMES[n]))

# How a reaction is made: "炎 × 盾", "赤 × 青 の混線", or the circuit's shape.
static func recipe_text(id: String) -> String:
	var entry = info(id)
	match entry.get("kind", ""):
		"pair": return "%s × %s" % [NATURE_NAMES[entry.a], NATURE_NAMES[entry.b]]
		"cross": return "%s × %s の混線" % [ConnectorRules.NAMES[entry.a], ConnectorRules.NAMES[entry.b]]
		"circuit": return entry.recipe
	return ""

# For a reaction not seen yet: half of the recipe, enough to go looking.
static func hint_text(id: String) -> String:
	var entry = info(id)
	match entry.get("kind", ""):
		"pair": return "%s × ？" % NATURE_NAMES[entry.a]
		"cross": return "%s × ？ の混線" % ConnectorRules.NAMES[entry.a]
		"circuit": return entry.hint
	return ""

# Every reaction the layout produces, each once:
# {id, seams: [{from, to, direction}], items: [BaseItem]}. The last three
# arguments preview a drop, as in ConnectorRules.find_links.
static func find(grid, exclude: BaseItem = null, extra: BaseItem = null, extra_pos := Vector2i(-1, -1)) -> Array:
	var crossings = ConnectorRules.find_crossings(grid, exclude, extra, extra_pos)
	var joints = ConnectorRules.find_links(grid, exclude, extra, extra_pos) + crossings
	var found = {}
	var natures_of = {}
	for joint in joints:
		for item in [joint.a, joint.b]:
			if not natures_of.has(item): natures_of[item] = natures(item)
		for entry in PAIRS:
			var na: Array = natures_of[joint.a]
			var nb: Array = natures_of[joint.b]
			if (na.has(entry.a) and nb.has(entry.b)) or (na.has(entry.b) and nb.has(entry.a)):
				_note(found, entry.id, joint)
	for crossing in crossings:
		for entry in CROSSINGS:
			if crossing.colors.has(entry.a) and crossing.colors.has(entry.b):
				_note(found, entry.id, crossing)
	for group in ConnectorRules.groups(joints):
		var inside = joints.filter(func(j): return group.has(j.a))
		if group.size() >= RING_SIZE and _has_ring(group, inside):
			for joint in inside: _note(found, "perpetual", joint)
		if group.size() >= CHAIN_SIZE:
			for joint in inside: _note(found, "charge_chain", joint)
	return found.values()

static func _note(found: Dictionary, id: String, joint: Dictionary):
	if not found.has(id): found[id] = {"id": id, "seams": [], "items": []}
	found[id].seams.append({"from": joint.from, "to": joint.to, "direction": joint.direction})
	for item in [joint.a, joint.b]:
		if not found[id].items.has(item): found[id].items.append(item)

# Two items touching along several seams are one step, not a ring: a connected
# group has a ring exactly when it has at least as many joined pairs as items.
static func _has_ring(group: Array, joints: Array) -> bool:
	var pairs = {}
	for joint in joints:
		var x = group.find(joint.a)
		var y = group.find(joint.b)
		pairs[Vector2i(mini(x, y), maxi(x, y))] = true
	return pairs.size() >= group.size()

static func ids_of(found: Array) -> Array:
	return found.map(func(r): return r.id)
