extends RefCounted

# 夜の深さ (heat, in the code): the night grows deeper while the journey lasts,
# one degree every STEP turns. Each degree makes the foes a little stronger and changes one rule
# of the dungeons, on top of those before it. Nothing turns it back until
# the nameless star has its name.
#
# Only what comes after feels it: the inhabitants of a floor entered for the
# first time and those who turn up later. Whoever was there stays as they were.

const StrikeEffect = preload("res://world/strike_effect.gd")
const FoeStrength = preload("res://actors/enemy/foe_strength.gd")
const STEP = 1000
const HIGHEST = 10
const NOTICE = 100 # turns of warning before the next degree
const FINAL_BRANCH = 90
const BEGINNER_BRANCH = 10

# Per degree, on top of the enemy's own numbers.
const HP = 0.08
const ATTACK = 0.05
const EXP = 0.10
# The share of a melee blow no armour stops, and what each degree adds to it.
# Without it nearly every foe only scratches a well-armoured player for 1.
const THROUGH_ARMOUR = 0.25
const THROUGH_PER_DEGREE = 0.01

# The rule each degree brings, as the log and the journal put it.
const RULES = {
	1: "敵の現れる間隔が短くなる",
	2: "現れた敵が、こちらの居場所へ向かってくる",
	3: "もっと深い階の敵が混ざる",
	4: "星を呑んだ強い敵がまれに現れる（倒すと良い装備を落とす）",
	5: "迷宮に流れ星が落ちる（赤い予告マスから離れれば避けられる）",
}
const MORE_ARRIVALS = 1
const HUNTERS = 2
const DEEPER_KINDS = 3
const FEVER = 4
const WAVES = 5

const ARRIVAL_EVERY = 50 # turns between two newcomers on a floor
const ARRIVAL_EVERY_HOT = 40
const DEEPER_SHARE = 0.25
const DEEPER_BY = 3 # floors
const NEVER_EARLY = ["dragon", "crystal_golem"] # these belong to the depths alone
# A hero who sets out again keeps everything, so the next world is harsher from
# the start: the furnace is hot already, the foes are tougher still, and every
# floor counts as deeper than it is, for what lives there and for what lies there.
const LOOP_DEGREE = 5
const LOOP_HP = 0.25
const LOOP_ATTACK = 0.1
const LOOP_EXP = 0.5
const FEVER_CHANCE = 0.06
const FEVER_HP = 1.5
const FEVER_ATTACK = 1.2
const FEVER_EXP = 2.0
const FEVER_NAME = "星を呑んだ"
const FEVER_COLOR = Color(1.0, 0.52, 0.2)
const WAVE_EVERY = 100
const WAVE_DAMAGE = 8
const HELPLESS = ["paralysis", "sleep", "rooted"]
const AROUND = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]
const LOG_COLOR = Color(1.0, 0.62, 0.35)

var campaign
var main
var turns := 0 # one with every turn of the campaign's; ahead of it in a later journey, behind in one saved while roads and sleep counted for less
var _announced := 0 # the degree the coming of which has been announced
var loop := 0 # journeys this hero has finished before this one

func _init(owner_campaign):
	campaign = owner_campaign
	main = campaign.main

static func of(main_node):
	return main_node.campaign.heat if main_node and "campaign" in main_node and main_node.campaign else null

# ------------------------------------------------------------------ the degree

# Each core used to take this many turns back. A journey saved in those days
# keeps what it was given, rather than growing hotter by being loaded.
const OLD_RELIEF = 500

func pack_turns() -> Dictionary: return {"heat_turns": turns, "cores_cool": false, "loop": loop}

func begin_loop(journeys_behind: int):
	loop = maxi(0, journeys_behind)
	if loop <= 0: return
	turns = LOOP_DEGREE * STEP
	_announced = LOOP_DEGREE

# How deep the player's floor counts as.
func depth() -> int:
	var lies_deeper = main.current_floor > 0 and campaign.DOMAINS.has(main._current_branch)
	return main.current_floor + (DEEPER_BY * loop if lies_deeper else 0)

static func depth_of(main_node) -> int:
	var heat = of(main_node)
	return heat.depth() if heat else main_node.current_floor

# What lives on the player's floor. Counting as deeper does not bring the worst
# of the depths any nearer.
static func kinds_at(main_node) -> Array:
	var depth = depth_of(main_node)
	var kinds = EnemyDatabase.get_enemy_definitions(depth, main_node._current_branch)
	if main_node.current_floor == 0 and "campaign" in main_node and main_node.campaign: return main_node.campaign.open_sky.company(kinds)
	if depth == main_node.current_floor: return kinds
	var own = EnemyDatabase.get_enemy_definitions(main_node.current_floor, main_node._current_branch).map(func(kind): return kind.id)
	return kinds.filter(func(kind): return kind.id not in NEVER_EARLY or kind.id in own)

func unpack_turns(data: Dictionary, elapsed: int):
	turns = int(data.get("heat_turns", elapsed))
	if data.get("cores_cool", true): turns -= OLD_RELIEF * campaign.cores.size()
	turns = maxi(0, turns)
	loop = maxi(0, int(data.get("loop", 0)))

func is_over() -> bool: return campaign.won or campaign.furnace_quiet

func degree() -> int:
	return 0 if is_over() else clampi(floori(float(turns) / STEP), 0, HIGHEST)

func turns_to_next() -> int: return (degree() + 1) * STEP - turns

# The degree as felt where the player is: none in the villages and in the
# beginner dungeon.
func felt() -> int:
	if main._is_on_world_map or main.current_floor == 6: return 0
	if main.current_floor == 0:
		var cell = main._world_map_data[main._world_player_pos.x][main._world_player_pos.y]
		return 0 if cell == MapDefinitions.WorldCell.VILLAGE else degree()
	return 0 if main._current_branch == BEGINNER_BRANCH else degree()

# One turn, whatever it was spent on.
func advance():
	if is_over(): return
	var before = degree()
	turns += 1
	burn()
	if degree() > before:
		_log("夜がまた一段、深くなった。（夜の深さ %d）敵が手ごわくなる。%s" % [degree(), "%s。" % RULES[degree()] if RULES.has(degree()) else ""])
		if main.travel: main.travel.disturbed()
		main._cancel_active_auto_movement()
	elif degree() < HIGHEST and turns_to_next() <= NOTICE and _announced != degree() + 1:
		_announced = degree() + 1
		_log("どこかで、星を呼ぶ声がする。あと%dターンで夜が深まる。（夜の深さ %d）%s" % [turns_to_next(), _announced, "%s。" % RULES[_announced] if RULES.has(_announced) else ""])
	if turns % WAVE_EVERY == 0: threaten()
	campaign.refresh_heat()

# ------------------------------------------------------------------ the foes

func arrival_every() -> int: return ARRIVAL_EVERY_HOT if felt() >= MORE_ARRIVALS else ARRIVAL_EVERY

# One of the kinds that live here, or now and then one from further down.
func draw_kind(kinds: Array) -> Dictionary:
	if felt() >= DEEPER_KINDS and main.current_floor > 0 and randf() < DEEPER_SHARE:
		var here = kinds.map(func(kind): return kind.id)
		var deeper = EnemyDatabase.get_enemy_definitions(depth() + DEEPER_BY, main._current_branch).filter(func(kind): return kind.id not in here and kind.id not in NEVER_EARLY)
		if not deeper.is_empty(): return deeper.pick_random()
	return {} if kinds.is_empty() else kinds.pick_random()

# A foe that has just been made gets the strength of the place (FoeStrength) and
# takes on the heat of the moment.
func warm(enemy, may_have_fever := true):
	FoeStrength.give(enemy, main)
	var by = felt()
	if by <= 0: return
	var fever = may_have_fever and by >= FEVER and randf() < FEVER_CHANCE
	enemy.max_hp = roundi(enemy.max_hp * (1.0 + HP * by) * (1.0 + LOOP_HP * loop) * (FEVER_HP if fever else 1.0))
	enemy.hp = enemy.max_hp
	enemy.attack_power = roundi(enemy.attack_power * (1.0 + ATTACK * by) * (1.0 + LOOP_ATTACK * loop) * (FEVER_ATTACK if fever else 1.0))
	enemy.exp_reward = roundi(enemy.exp_reward * (1.0 + EXP * by) * (1.0 + LOOP_EXP * loop) * (FEVER_EXP if fever else 1.0))
	enemy.heat = by
	if fever: enemy.enemy_name = FEVER_NAME + enemy.enemy_name
	enemy.fevered = fever

# What a melee blow does at the least, however thick the armour.
static func least_damage(attacker) -> int:
	return ceili(attacker.attack_power * least_share(attacker) - 0.001) if "heat" in attacker else 0

static func least_share(attacker) -> float: return THROUGH_ARMOUR + THROUGH_PER_DEGREE * attacker.heat

# Someone who turned up later knows where to go.
func send(enemy):
	enemy.hunting = felt() >= HUNTERS

# What one with a fever leaves behind: the best of a few finds from further down.
static func prize(main_node) -> BaseItem:
	var best: BaseItem = null
	for i in 3:
		var found = main_node.world_objects._random_gear(maxi(1, depth_of(main_node)) + DEEPER_BY)
		if found and found.is_equippable() and (best == null or found.rarity > best.rarity): best = found
	return best

static func plain_name(enemy_name: String) -> String: return enemy_name.trim_prefix(FEVER_NAME)

# For saves and revisited floors; strength and health are kept there anyway.
static func pack(enemy) -> Dictionary:
	return {"heat": enemy.heat, "exp": enemy.exp_reward, "fevered": enemy.fevered, "hunting": enemy.hunting, "hurt": enemy.hurt_by_player, "warden": enemy.warden.duplicate(true), "horde": enemy.horde.duplicate(), "growth": enemy.growth.duplicate(true), "habit": enemy.habit.duplicate(true), "eased_bow": true}

static func unpack(enemy, state: Dictionary, main_node = null):
	if state.is_empty(): return
	if main_node and not state.has("eased_bow"): FoeStrength.ease_old_bow(enemy, main_node)
	enemy.exp_reward = int(state.get("exp", enemy.exp_reward))
	enemy.heat = int(state.get("heat", 0))
	enemy.hunting = bool(state.get("hunting", false))
	enemy.hurt_by_player = bool(state.get("hurt", false))
	enemy.warden = state.get("warden", {}).duplicate(true)
	enemy.horde = state.get("horde", []).duplicate()
	enemy.growth = state.get("growth", {}).duplicate(true)
	enemy.habit = state.get("habit", {}).duplicate(true)
	enemy.fevered = bool(state.get("fevered", false))
	if enemy.fevered: enemy.enemy_name = FEVER_NAME + plain_name(enemy.enemy_name)

# ------------------------------------------------------------------ the waves

# Marks where the next wave will strike: across the player, as the keeper of
# the furnace does it. There is always a step that leads out, or no wave.
func threaten():
	if felt() < WAVES or main.current_floor <= 0 or main._current_branch == FINAL_BRANCH or main.player.hp <= 0: return
	if campaign.wardens.is_threatening(): return # one thing to step out of at a time
	for state in HELPLESS:
		if main.player.has_status_effect(state): return
	var cells = _aim()
	if cells.is_empty(): return
	campaign.warning_cells.assign(cells)
	_log("空のない天井で、何かが光った。次の自分の行動で、赤いマスから離れよう。")
	main._is_butchering = false
	main._cancel_active_auto_movement()

func _aim() -> Array:
	var at: Vector2i = main.tile_map.local_to_map(main.player.position)
	var taken = {}
	for entity in main.get_tree().get_nodes_in_group("entities"):
		if is_instance_valid(entity) and not entity.is_queued_for_deletion() and entity.has_method("take_damage"): taken[main.tile_map.local_to_map(entity.position)] = true
	var ways_out = AROUND.filter(func(way): return _is_safe_step(at, at + way, taken))
	var strips = [Vector2i.RIGHT, Vector2i.DOWN]
	strips.shuffle()
	for strip in strips:
		if ways_out.any(func(way): return way != strip and way != -strip):
			return range(-2, 3).map(func(offset): return at + strip * offset).filter(func(cell): return main._is_walkable(cell, true))
	return []

func _is_safe_step(from: Vector2i, to: Vector2i, taken: Dictionary) -> bool:
	return not taken.has(to) and main._is_grid_in_bounds(to) and main._map_data[to.x][to.y] in FallenItems.GROUND \
		and main._astar_grid.can_step(from, to) and not main._burning_grass.has(to) and not main._is_revealed_trap(to)

# The wave announced a turn ago strikes whoever is still there, friend or foe.
func burn():
	if campaign.warning_cells.is_empty() or main._current_branch == FINAL_BRANCH: return
	var cells = campaign.warning_cells.duplicate()
	campaign.warning_cells.clear()
	StrikeEffect.strike(main, cells, "fire")
	_log("流れ星が、予告された場所に落ちた！")
	var damage = maxi(1, WAVE_DAMAGE - (2 if campaign.cores.has(2) else 0))
	for actor in main.get_tree().get_nodes_in_group("entities"):
		if not is_instance_valid(actor) or actor.is_queued_for_deletion() or not actor.has_method("take_damage"): continue
		if cells.has(main.tile_map.local_to_map(actor.position)) and not main._is_fire_immune(actor) and not main.CrystalWard.keeps_off(main, actor, "流れ星"): actor.take_damage(damage, null, ["fire"])
	main.hazard_manager.scorch(cells)

func _log(text: String):
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, LOG_COLOR)
