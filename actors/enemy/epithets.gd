extends RefCounted

# 二つ名: now and then a foe is born with a title before or after its name, the
# way gear is found with one. A title makes it tougher all round and changes
# one thing about it, each with its own answer. Rarely it bears one of each.
# It always leaves gear behind, of the bent of its first title.
#
# enemy.titles is {} for an ordinary foe, else {prefix, suffix, raging, told}.

const TrialMonsters = preload("res://actors/enemy/trial_monsters.gd")
const EnemyDatabase = preload("res://actors/enemy/enemy_database.gd")
const TerrainTactics = preload("res://world/terrain_tactics.gd")
const ItemDatabase = preload("res://items/item_database.gd")
const Habits = preload("res://actors/enemy/habits.gd")
const LampMarks = preload("res://actors/lamp_marks.gd")

# hp and atk come on top of what every title gives; gear is the prefix of what
# it leaves behind.
const PREFIXES = {
	"swift": {"name": "俊足の", "about": "1ターンに2歩動く。攻撃は1回だけ。", "color": Color("8fe3ff"), "hp": 0.9, "gear": "精密な"},
	"giant": {"name": "巨体の", "about": "とても体力があり、重くて押しにくい。", "color": Color("e0b070"), "hp": 1.5, "atk": 1.1, "gear": "強靭な"},
	"hard": {"name": "堅牢な", "about": "武器の攻撃が通りにくい。技は防げない。", "color": Color("b9c4d0"), "hp": 0.85, "gear": "堅牢な"},
	"fierce": {"name": "狂暴な", "about": "体力が半分を切ると激昂し、攻撃が1.5倍になる。", "color": Color("ff7a6a"), "gear": "必殺の"},
	"undying": {"name": "再生する", "about": "毎ターン傷が癒える。燃えるか毒に侵されている間は癒えない。", "color": Color("7be07b"), "gear": "強靭な"},
	"misty": {"name": "霞の", "about": "武器の攻撃をよくかわす。不意打ちと技はかわせない。", "color": Color("c9b8ff"), "hp": 0.85, "gear": "精密な"},
	"keen": {"name": "鋭い", "about": "攻撃が防具を貫きやすく、深手を負わせる。", "color": Color("ffe27a"), "hp": 0.9, "gear": "貫通する"},
}
const SUFFIXES = {
	"flame": {"name": "炎", "about": "殴られると燃え上がることがある。炎が効かず、氷と水に弱い。", "color": Color("ff8a3c"), "gear": "炎を帯びた"},
	"venom": {"name": "毒", "about": "殴られると毒に侵されることがある。", "color": Color("b67be6")},
	"thunder": {"name": "雷", "about": "殴られると痺れることがある。雷に強い。", "color": Color("ffe23c")},
	"leech": {"name": "吸血", "about": "与えたダメージの半分だけ癒える。", "color": Color("ea5568")},
	"thorn": {"name": "棘", "about": "殴ると棘が刺さる。離れて攻撃すれば刺さらない。", "color": Color("9ccf5a"), "gear": "堅牢な"},
	"blast": {"name": "爆発", "about": "倒すと、次の行動のあとに周囲1マスが爆発する。", "color": Color("ff6a3c"), "gear": "炎を帯びた"},
	"mana": {"name": "魔喰い", "about": "殴られるとMPを3奪われる。", "color": Color("7a9cff")},
}
const ON_HIT = {
	"flame": {"burn": {"chance": 0.35, "duration": 3, "damage": 1}},
	"venom": {"poison": {"chance": 0.35, "duration": 4, "damage": 1}},
	"thunder": {"paralyze": {"chance": 0.2, "duration": 1}},
}
const BLOOD_DRINKERS = ["blood_bat"] # by nature (Evolution.FORMS)
const BY_TOUCH = ["flame", "venom", "thunder", "leech", "mana"] # mean nothing to one that shoots

static var chance := 0.025 # about two on every five floors; tests of other things set it to 0
const BOTH = 0.25 # of those, from BOTH_FROM down
const BOTH_FROM = 3
const BEGINNER_BRANCH = 10
const HP = [1.35, 1.6] # with one title, with two
const ATTACK = [1.15, 1.25]
const EXP = [2.5, 4.0]
const DODGE = 0.25
const RAGE = 1.5
const REGROWTH = 0.05
const KEEN = 0.35
const MANA_BITE = 3
const GOLD = Color("ffd76a")
# They have ways of their own, or are the lords of the depths already.
const NOT_FOR = ["mimic", "candle_eater", "turnback_statue", "warden_sprout", "fallen_hero", "dragon", "crystal_golem"]
const STAYING = [3, 5] # AiType.IMMOBILE, GRASS_SCATTER

static func has(enemy, title: String) -> bool:
	return "titles" in enemy and (enemy.titles.get("prefix", "") == title or enemy.titles.get("suffix", "") == title)

static func is_titled(enemy) -> bool: return "titles" in enemy and not enemy.titles.is_empty()

# The titles it bears, as they are described above.
static func borne(enemy) -> Array:
	if not is_titled(enemy): return []
	var out = []
	if enemy.titles.prefix != "": out.append(PREFIXES[enemy.titles.prefix])
	if enemy.titles.suffix != "": out.append(SUFFIXES[enemy.titles.suffix])
	return out

# ------------------------------------------------------------------ the birth

# For a foe that has just come to a floor by itself.
static func maybe(enemy, main):
	if enemy.is_npc or enemy.fevered or (main.current_floor <= 1 and main._current_branch == BEGINNER_BRANCH): return
	if randf() >= chance: return
	var both = main.current_floor >= BOTH_FROM and randf() < BOTH
	var first = randf() < 0.5
	bestow(enemy, _draw(PREFIXES, enemy) if both or first else "", _draw(SUFFIXES, enemy) if both or not first else "")

static func _draw(pool: Dictionary, enemy) -> String:
	var fitting = pool.keys().filter(func(title): return fits(enemy, title))
	return fitting.pick_random() if not fitting.is_empty() else ""

static func fits(enemy, title: String) -> bool:
	if enemy.enemy_id in NOT_FOR or TerrainTactics.is_key_enemy(enemy) or TrialMonsters.is_one(enemy): return false
	if title == "swift" and int(enemy.ai_type) in STAYING: return false
	if title in BY_TOUCH and enemy.attack_range > 1 or title == "leech" and enemy.enemy_id in BLOOD_DRINKERS: return false
	if title == "flame" and "ice" in enemy.resistances: return false
	if title == "thunder" and "electric" in enemy.weaknesses: return false
	return not ON_HIT.has(title) or not enemy.on_hit_effects.has(ON_HIT[title].keys()[0])

static func bestow(enemy, prefix: String, suffix: String):
	if prefix == "" and suffix == "": return
	enemy.titles = {"prefix": prefix, "suffix": suffix, "raging": false, "told": false}
	var rank = _rank(enemy)
	var hp = HP[rank]
	var attack = ATTACK[rank]
	for title in borne(enemy):
		hp *= title.get("hp", 1.0)
		attack *= title.get("atk", 1.0)
	enemy.max_hp = roundi(enemy.max_hp * hp)
	enemy.hp = enemy.max_hp
	enemy.attack_power = maxi(enemy.attack_power + 1, roundi(enemy.attack_power * attack))
	enemy.exp_reward = ceili(enemy.exp_reward * EXP[rank])
	if prefix == "hard": enemy.defense += 2 + enemy.defense / 3
	_settle(enemy)

# The title is forgotten, with all it gave and all it would have left behind.
static func strip(enemy):
	if not is_titled(enemy): return
	var rank = _rank(enemy)
	var hp = HP[rank]
	var attack = ATTACK[rank]
	for title in borne(enemy):
		hp *= title.get("hp", 1.0)
		attack *= title.get("atk", 1.0)
	if enemy.titles.raging: attack *= RAGE
	var health = float(enemy.hp) / maxi(1, enemy.max_hp)
	enemy.max_hp = maxi(1, roundi(enemy.max_hp / hp))
	enemy.hp = clampi(ceili(enemy.max_hp * health), 1, enemy.max_hp)
	enemy.attack_power = maxi(0, mini(enemy.attack_power - 1, roundi(enemy.attack_power / attack)))
	enemy.exp_reward = maxi(1, roundi(enemy.exp_reward / EXP[rank]))
	if has(enemy, "hard"):
		var plain = 0
		while plain + 2 + plain / 3 < enemy.defense: plain += 1
		enemy.defense = plain
	enemy.titles = {}
	var definition = EnemyDatabase.get_enemy_def(enemy.enemy_id)
	enemy.enemy_name = str(definition.get("name", plain_name(enemy.enemy_name)))
	if not definition.is_empty(): enemy.apply_behavior_definition(definition)
	if enemy.is_node_ready(): enemy._load_enemy_sprite()
	enemy.queue_redraw()

static func _rank(enemy) -> int: return 1 if enemy.titles.prefix != "" and enemy.titles.suffix != "" else 0

# What is not kept with the foe but follows from its titles.
static func _settle(enemy):
	var definition = EnemyDatabase.get_enemy_def(enemy.enemy_id)
	var plain = str(definition.get("name", plain_name(enemy.enemy_name)))
	enemy.enemy_name = (PREFIXES[enemy.titles.prefix].name if enemy.titles.prefix != "" else "") + plain + ("・" + SUFFIXES[enemy.titles.suffix].name if enemy.titles.suffix != "" else "")
	if ON_HIT.has(enemy.titles.suffix): enemy.on_hit_effects.merge(ON_HIT[enemy.titles.suffix].duplicate(true))
	if has(enemy, "keen"): enemy.penetration_rate = minf(0.9, float(definition.get("penetration", 0.0)) + KEEN)
	if has(enemy, "thunder") and not "electric" in enemy.resistances: enemy.resistances.append("electric")
	if has(enemy, "flame"):
		enemy.fire_immune = true
		enemy.weaknesses.erase("fire")
		for element in ["ice", "water"]:
			if not element in enemy.weaknesses: enemy.weaknesses.append(element)
		if not "fire" in enemy.resistances: enemy.resistances.append("fire")

static func plain_name(enemy_name: String) -> String:
	for id in PREFIXES: enemy_name = enemy_name.trim_prefix(PREFIXES[id].name)
	for id in SUFFIXES: enemy_name = enemy_name.trim_suffix("・" + SUFFIXES[id].name)
	return enemy_name

# Strength and health are kept with the foe; call unpack once its kind is known.
static func pack(enemy) -> Dictionary: return enemy.titles.duplicate()

static func unpack(enemy, state):
	if not state is Dictionary or state.is_empty(): return
	var prefix = str(state.get("prefix", ""))
	var suffix = str(state.get("suffix", ""))
	if not PREFIXES.has(prefix): prefix = ""
	if not SUFFIXES.has(suffix): suffix = ""
	if prefix == "" and suffix == "": return
	enemy.titles = {"prefix": prefix, "suffix": suffix, "raging": bool(state.get("raging", false)), "told": bool(state.get("told", false))}
	_settle(enemy)

# ------------------------------------------------------------------ the turn

# The swift ones have a second go, right after the first.
static func in_order(actors: Array) -> Array:
	var out = []
	for actor in actors:
		out.append(actor)
		if has(actor, "swift") or Habits.hurries(actor): out.append(actor)
	return out

# Only to close in: not when there is somebody within its reach.
static func steps_again(enemy, target, main) -> bool:
	if not is_instance_valid(target) or not enemy.noticed_player or LampMarks.is_weighed(enemy): return false
	var gap = (main.tile_map.local_to_map(target.position) - main.tile_map.local_to_map(enemy.position)).abs()
	return maxi(gap.x, gap.y) > maxi(1, enemy.attack_range)

static func regrow(enemy):
	if not has(enemy, "undying") or enemy.hp <= 0 or enemy.hp >= enemy.max_hp: return
	if enemy.status_effects.has("burn") or enemy.status_effects.has("poison"): return
	enemy.heal(maxi(1, roundi(enemy.max_hp * REGROWTH)))

# Says once who has come into view and what to expect of it.
static func announce(main):
	for enemy in main.get_tree().get_nodes_in_group("enemies"):
		if enemy.is_queued_for_deletion() or not is_titled(enemy) or enemy.titles.told or enemy.is_in_group("allies"): continue
		if not main._can_player_recognize_entity(enemy): continue
		enemy.titles.told = true
		main._cancel_active_auto_movement()
		_log(main, "二つ名を持つ敵だ！ %s" % enemy.enemy_name, GOLD)
		for title in borne(enemy): _log(main, _line(title), title.color)

static func _line(title: Dictionary) -> String: return "【%s】%s" % [str(title.name).trim_suffix("の"), title.about]

static func describe(enemy) -> String:
	return "\n".join(borne(enemy).map(_line))

static func color_of(enemy) -> Color:
	var titles = borne(enemy)
	return titles.back().color if not titles.is_empty() else GOLD

# ------------------------------------------------------------------ the fight

# How much less likely a weapon is to find it.
static func dodge(enemy) -> float: return DODGE if has(enemy, "misty") else 0.0

# It has struck the player with its own hands.
static func on_blow(main, enemy, player, dealt: int):
	if (has(enemy, "leech") or enemy.enemy_id in BLOOD_DRINKERS) and enemy.hp > 0 and enemy.hp < enemy.max_hp:
		enemy.heal(maxi(1, dealt / 2))
		_log(main, "%s は血を吸って傷を癒した。" % enemy.enemy_name, SUFFIXES.leech.color)
	if has(enemy, "mana") and player.mp > 0:
		var bite = mini(MANA_BITE, player.mp)
		player.mp -= bite
		_log(main, "%s にMPを%d奪われた！" % [enemy.enemy_name, bite], SUFFIXES.mana.color)

# The player has struck it with a weapon in hand.
static func on_struck(main, enemy, player, dealt: int):
	if not has(enemy, "thorn") or player.hp <= 0: return
	var sting = clampi(dealt / 6, 1, 4)
	_log(main, "%s の棘が刺さった！ (%d)" % [enemy.enemy_name, sting], SUFFIXES.thorn.color)
	player.take_damage(sting, enemy, ["pierce"])

# Whatever hurt it.
static func on_hurt(enemy, main):
	if not has(enemy, "fierce") or enemy.titles.raging or enemy.hp <= 0 or enemy.hp * 2 > enemy.max_hp: return
	enemy.titles.raging = true
	enemy.attack_power = roundi(enemy.attack_power * RAGE)
	enemy.queue_redraw()
	_log(main, "%s は激昂した！ 攻撃が激しくなる。" % enemy.enemy_name, PREFIXES.fierce.color)

static func on_death(enemy, main):
	if not is_titled(enemy) or main == null or not "campaign" in main or main.campaign == null: return
	if has(enemy, "blast"):
		main.campaign.arts.leave_blast(main.tile_map.local_to_map(enemy.position), blast_damage(enemy))
		_log(main, "%s の体が膨れ上がっている！ 次の行動で離れよう。" % enemy.enemy_name, SUFFIXES.blast.color)
	var gift = prize(enemy, preload("res://world/furnace_heat.gd").depth_of(main))
	if gift: main.spawn_world_item(gift, enemy.position + Vector2(16, 16))

static func blast_damage(enemy) -> int: return enemy.attack_power + 3

# What it leaves behind: gear a little better than the floor's.
static func prize(enemy, depth: int):
	var rank = _rank(enemy)
	var gear = ""
	for title in borne(enemy):
		if gear == "": gear = title.get("gear", "")
	return ItemDatabase.get_fine_gear(maxi(1, depth) + [1, 3][rank], [1, 2][rank], gear)

static func _log(main, text: String, color: Color):
	var log_ui = main.get_node_or_null("/root/LogUI") if main else null
	if log_ui: log_ui.add_log(text, color)
