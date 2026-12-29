extends RefCounted

# What each kind of foe is in the habit of doing, so that they are told apart by
# the way they fight and not by their numbers alone. The turn manager asks here
# once a foe knows whom it is after: `act` is true when its turn is spent, and
# otherwise it goes for its prey as they all do. Those with a file of their own
# (the statue, the mimic, the keepers, the ones on trial) are not in here.
#
# Whatever hits harder than a common blow is shown a turn before, and every
# habit can be read by looking at the foe (ABOUT).

const GridVisualMotion = preload("res://actors/grid_visual_motion.gd")
const TurnbackStatue = preload("res://actors/enemy/turnback_statue.gd")
const Mimic = preload("res://actors/enemy/mimic.gd")
const LampMarks = preload("res://actors/lamp_marks.gd")

const AWAY := "away"         # shoots from afar and gives ground
const FLITS := "flits"       # bites, starts back, swoops again
const PRANKS := "pranks"     # plays its trick and runs
const DRIFTS := "drifts"
const SLOW := "slow"
const POST := "post"         # keeps to its place
const WAITS := "waits"       # lies in wait
const CHARGES := "charges"
const POUNCES := "pounces"
const SURGES := "surges"     # the same, out of the water
const CALLS := "calls"
const BARGES := "barges"
const RANKS := "ranks"       # stands by those who shoot
const SLIPS := "slips"       # round behind its prey
const STALKS := "stalks"     # until its prey is weak
const GRAZES := "grazes"
const SOARS := "soars"

const OF_KIND := {
	"bat": FLITS, "blood_bat": FLITS, "crystal_shard": FLITS, "ember_lizard": FLITS, "prankster_imp": PRANKS,
	"hitodama": DRIFTS, "baby_jellyfish": DRIFTS, "kuragen": DRIFTS, "kuragen_giant": DRIFTS,
	"leaf_slime": SLOW, "slime_giant": SLOW, "poison_mushroom": SLOW,
	"animated_armor": POST, "crystal_golem": POST, "trent": POST, "lava_crab": POST,
	"spider": WAITS, "widow_spider": WAITS,
	"minotaur": CHARGES, "red_orc": CHARGES,
	"giant_mantis": POUNCES, "merman": SURGES, "water_snake": SURGES, "great_snake": SURGES,
	"goblin": CALLS, "orc": BARGES, "skeleton": RANKS, "armored_skeleton": RANKS,
	"shadow": SLIPS, "grim_reaper": STALKS, "root_eater": GRAZES, "dragon": SOARS,
}
const LIGHT_FOOTED := [FLITS, PRANKS, CHARGES, POUNCES, SURGES, SLIPS, STALKS, SOARS] # not when it is weighed down
const SHOTS := ["arrow_shot", "fireball", "freeze", "lightning", "flame_scatter"] # whoever lives by one of these keeps away
const FLIES := ["arrow_shot", "fireball", "flame_scatter"] # and these are stopped by whoever stands in between

const ABOUT := {
	AWAY: "近づかれると下がり、離れた所から撃つ。続けて下がるのは2歩まで。殴る力は弱い",
	FLITS: "噛みついては飛びのき、すぐにまた飛びかかる",
	PRANKS: "いたずらをしては、笑いながら逃げる",
	DRIFTS: "ふらふらと漂い、まっすぐには向かってこない",
	SLOW: "動きが鈍く、2ターンに1歩しか進まない",
	POST: "持ち場を守り、遠くまでは追わない。傷つけられると、どこまでも追う",
	WAITS: "動かずに待ち、糸の届く所へ来た相手に襲いかかる",
	CHARGES: "まっすぐ並ぶと身構え、次のターンに突進する。よければ、壁にぶつかって目を回す",
	POUNCES: "鎌を構えると、次のターンに3マス先まで飛びかかる",
	SURGES: "水の中で身を沈めると、次のターンに3マス先まで飛びかかる",
	CALLS: "HPが半分を切ると、いちど仲間を呼びに走る",
	BARGES: "前をふさぐ弱い仲間を、押しのけて来る",
	RANKS: "離れて撃つ仲間がいると、そのそばを守る",
	SLIPS: "斬りつけるたびに、相手の背後へ回り込む",
	STALKS: "遠巻きに付いてくる。相手のHPが半分を切ると、1ターンに2歩の速さで襲いかかる",
	GRAZES: "HPが半分を切ると、草を食べに逃げる",
	SOARS: "HPが半分を切ると、いちど舞い上がって離れ、すぐに雷を落とす",
}

const NEAR := 2              # tiles: a shooter gives ground when you are this close
const STEPS_BACK := 2        # one after another; then it has to stand for a while
const OUT_OF_BREATH := 6     # turns
const AT_ARMS_LENGTH := 0.5  # of its attack: get to them and they are poor fighters
const FLIT := {"blood_bat": 2} # steps back after a bite; one for the others
const PRANK := 3
const DRIFT := 0.34
const GUARDS := 6            # tiles around its post
const CHARGE_REACH := 5
const CHARGE_RUN := 7
const CHARGE_EVERY := 6
const CHARGE_PUSH := 2
const DAZED := 2
const LEAP := 3
const LEAP_EVERY := 4
const RUN := 12              # turns a goblin runs for help
const HELP_WITHIN := 14
const HAILS := 3
const STANDS_BY := 5
const ENGAGES := 3
const FAR_ROUND := [3, 4]    # how far from you a reaper hovers
const SOARS_FOR := 3

const COLOR := Color("f2b48a")

static var on := true # off only to compare

static func of(enemy) -> String:
	if not "enemy_id" in enemy: return ""
	var habit = OF_KIND.get(str(enemy.enemy_id), "")
	return AWAY if habit == "" and enemy.skill_id in SHOTS and enemy.attack_range > NEAR else habit

static func describe(enemy) -> String:
	var habit = of(enemy)
	return "" if habit == "" else "動き：" + ABOUT[habit]

# Over its head: what it is about to do.
static func mark(enemy) -> String:
	if enemy.habit.has("aim"): return "突進！"
	if enemy.habit.get("poised", false): return "構え！"
	return "目を回している" if int(enemy.habit.get("dazed", 0)) > 0 else ""

# Two steps in a turn, once it has made up its mind.
static func hurries(enemy) -> bool: return "habit" in enemy and enemy.habit.get("roused", false) and of(enemy) == STALKS and not LampMarks.is_weighed(enemy)

static func is_light_footed(enemy) -> bool: return of(enemy) == AWAY or of(enemy) in LIGHT_FOOTED

# ---------------------------------------------------------------- its turn

# `again`: the second go of one that is quick. A habit is good for one a turn.
static func act(enemy, target, sees: bool, main, again := false) -> bool:
	var habit = of(enemy)
	if habit == "" or not on: return false
	var state: Dictionary = enemy.habit
	if again: return state.get("spent", false)
	# A wound, even from out of sight, gets it going; so does what drew it here.
	if enemy.hp < int(state.get("hp", enemy.hp)): state["roused"] = true
	elif not enemy.noticed_player: state.erase("roused")
	state["hp"] = enemy.hp
	var spent = false
	if not main._is_rooted(enemy): spent = await _follow(habit, enemy, target, sees and is_instance_valid(target), main)
	else: calm(enemy)
	if is_instance_valid(enemy): enemy.habit["spent"] = spent
	return spent

# In terror nobody carries out what they were about to do.
static func calm(enemy):
	enemy.habit.erase("aim")
	enemy.habit.erase("poised")

static func _follow(habit: String, enemy, target, sees: bool, main) -> bool:
	if habit in LIGHT_FOOTED and LampMarks.is_weighed(enemy) and int(enemy.habit.get("dazed", 0)) == 0:
		calm(enemy)
		return false
	match habit:
		AWAY: return await _keep_away(enemy, target, sees, main)
		FLITS: return await _flit(enemy, target, sees, main, int(FLIT.get(str(enemy.enemy_id), 1)), true)
		PRANKS: return await _flit(enemy, target, sees, main, PRANK, false)
		DRIFTS: return await _drift(enemy, target, sees, main)
		SLOW: return _dawdle(enemy, target, sees, main)
		POST: return await _guard(enemy, target, sees, main)
		WAITS: return _lie_in_wait(enemy, target, sees, main)
		CHARGES: return await _charge(enemy, target, sees, main)
		POUNCES, SURGES: return await _pounce(enemy, target, sees, main, habit == SURGES)
		CALLS: return await _call_fellows(enemy, target, sees, main)
		BARGES: return _barge(enemy, target, sees, main)
		RANKS: return await _stand_by(enemy, target, sees, main)
		SLIPS: return await _slip_behind(enemy, target, sees, main)
		STALKS: return await _stalk(enemy, target, sees, main)
		GRAZES: return await _go_and_graze(enemy, sees, main)
		SOARS: return await _soar(enemy, target, sees, main)
	return false

# ----------------------------------------------------------- those who shoot

# It gives ground when you come near, twice at most, then it has to stand and
# take it for a while. At a good distance it waits for its next shot, and it
# looks for another place rather than hit one of its own in the back.
static func _keep_away(enemy, target, sees: bool, main) -> bool:
	var state: Dictionary = enemy.habit
	state["rest"] = maxi(0, int(state.get("rest", 0)) - 1)
	if not sees: return false
	var at = _cell(main, enemy)
	var there = _cell(main, target)
	var gap = _gap(at, there)
	var in_reach = Vector2(at).distance_to(there) <= enemy.attack_range
	var loaded = in_reach and (enemy.skill_cooldown <= 0 or enemy.skill_id == "flame_scatter")
	if gap > NEAR: state["back"] = 0
	if gap <= (1 if loaded else NEAR) and state.rest == 0 and await _back_off(enemy, there, main):
		state["back"] = int(state.get("back", 0)) + 1
		if state.back >= STEPS_BACK:
			state["back"] = 0
			state["rest"] = OUT_OF_BREATH + 1
		return true
	if gap <= 1 and not loaded:
		var held_back = enemy.attack_power - maxi(1, roundi(enemy.attack_power * AT_ARMS_LENGTH))
		enemy.attack_power -= held_back
		await main._handle_attack(enemy, target)
		if is_instance_valid(enemy): enemy.attack_power += held_back
		return true
	if gap <= 1 or not in_reach: return false
	if loaded:
		if _has_clear_shot(enemy, at, there, main): return false
		var places = AROUND.filter(func(way): return _gap(at + way, there) >= NEAR and Vector2(at + way).distance_to(there) <= enemy.attack_range and _fits(enemy, main, at, at + way) and main._has_line_of_sight(at + way, there) and _has_clear_shot(enemy, at + way, there, main))
		if not places.is_empty(): await main._try_move_character(enemy, Vector2(places.pick_random()))
	return true

static func _has_clear_shot(enemy, from: Vector2i, to: Vector2i, main) -> bool:
	if not enemy.skill_id in FLIES: return true
	for point in main._get_line_points(from, to).slice(1):
		if point == to: break
		var other = main._get_projectile_blocker_at(point, enemy)
		if other != null and not main._is_hostile(enemy, other): return false
	return true

# One step away from there: where it can still see, and does not run into a corner.
static func _back_off(enemy, danger: Vector2i, main) -> bool:
	if LampMarks.is_weighed(enemy): return false
	var at = _cell(main, enemy)
	var ways = []
	for way in AROUND:
		var to = at + way
		if _gap(to, danger) <= _gap(at, danger) or not _fits(enemy, main, at, to): continue
		var room = AROUND.filter(func(next): return _gap(to + next, danger) > _gap(to, danger) and _fits(enemy, main, to, to + next)).size()
		ways.append([Vector2(to).distance_to(danger) + 0.4 * mini(room, 3) + (1.0 if main._has_line_of_sight(to, danger) else 0.0) + randf() * 0.1, way])
	ways.sort_custom(func(a, b): return a[0] > b[0])
	for way in ways: if await main._try_move_character(enemy, Vector2(way[1])): return true
	return false

# -------------------------------------------------------- those who come and go

static func _flit(enemy, target, sees: bool, main, steps: int, swoops: bool) -> bool:
	var state: Dictionary = enemy.habit
	if not sees:
		state.erase("away")
		state.erase("swoops")
		return false
	var there = _cell(main, target)
	if int(state.get("away", 0)) > 0:
		state["away"] = int(state.away) - 1
		if await _back_off(enemy, there, main): return true
		state["away"] = 0
	var gap = _gap(_cell(main, enemy), there)
	if gap <= 1:
		state["away"] = steps
		state["swoops"] = swoops
		return false
	# Back at once, and biting as it comes; only the first time does it walk up to you.
	if gap > steps + 1 or not state.get("swoops", false): return false
	var landing = _beside(enemy, there, gap - 1, main)
	if landing == null: return false
	await _spring(enemy, landing, main)
	if _can_strike(enemy, target, main):
		state["away"] = steps
		await main._handle_attack(enemy, target)
	return true

static func _drift(enemy, target, sees: bool, main) -> bool:
	if not sees or _gap(_cell(main, enemy), _cell(main, target)) <= 1 or randf() >= DRIFT: return false
	var at = _cell(main, enemy)
	var ways = AROUND.filter(func(way): return _fits(enemy, main, at, at + way))
	if not ways.is_empty(): await main._try_move_character(enemy, Vector2(ways.pick_random()))
	return true

static func _dawdle(enemy, target, sees: bool, main) -> bool:
	if sees and _gap(_cell(main, enemy), _cell(main, target)) <= 1: return false
	enemy.habit["rests"] = not enemy.habit.get("rests", false)
	return enemy.habit.rests

# ---------------------------------------------------------- those who stay put

static func _guard(enemy, target, sees: bool, main) -> bool:
	var state: Dictionary = enemy.habit
	var at = _cell(main, enemy)
	if not state.has("post"): state["post"] = at
	if _is_called_away(enemy): return false
	var post: Vector2i = state.post
	if sees:
		var there = _cell(main, target)
		if _gap(there, post) <= GUARDS or _gap(there, at) <= 1: return false
	if at != post and not await _step_towards(enemy, post, main): state["post"] = at
	return true

static func _lie_in_wait(enemy, target, sees: bool, main) -> bool:
	if _is_called_away(enemy): return false
	if not sees or Vector2(_cell(main, enemy)).distance_to(_cell(main, target)) > enemy.attack_range: return true
	enemy.habit["roused"] = true
	return false

# Wounded, on the trail of someone, or on the road with its pack.
static func _is_called_away(enemy) -> bool:
	if enemy.hunting: enemy.habit["roused"] = true # and it stays so when it has found you
	return enemy.habit.get("roused", false) or not enemy.horde.is_empty()

# --------------------------------------------------------- those who rush at you

static func _charge(enemy, target, sees: bool, main) -> bool:
	var state: Dictionary = enemy.habit
	if int(state.get("dazed", 0)) > 0:
		state["dazed"] = int(state.dazed) - 1
		return true
	var at = _cell(main, enemy)
	var aim: Array = state.get("aim", [])
	if not aim.is_empty():
		state.erase("aim")
		state["wait"] = CHARGE_EVERY
		if _gap(at, aim[0]) != 1: return false # somebody moved it
		await _run(enemy, at, aim, main)
		return true
	state["wait"] = maxi(0, int(state.get("wait", 0)) - 1)
	if not sees or state.wait > 0: return false
	aim = _straight_to(enemy, at, _cell(main, target), main)
	if aim.is_empty(): return false
	state["aim"] = aim
	_warn(main, enemy, "%sが身構えた！ 次のターン、しるしの上を突進してくる。" % enemy.enemy_name)
	return true

# The way it will run: over the prey's place and on, until something stops it.
static func _straight_to(enemy, at: Vector2i, there: Vector2i, main) -> Array:
	var to = there - at
	var far = _gap(at, there)
	if far < 2 or far > CHARGE_REACH or not (to.x == 0 or to.y == 0 or absi(to.x) == absi(to.y)): return []
	var line = []
	for i in range(1, CHARGE_RUN + 1):
		var cell = at + to.sign() * i
		if not _is_open(enemy, main, cell - to.sign(), cell): break
		if i < far and TerrainTactics.creature_at(main, cell, enemy) != null: return []
		line.append(cell)
	return line if line.size() >= far else []

static func _run(enemy, at: Vector2i, line: Array, main):
	var way: Vector2i = line[0] - at
	var stop = at
	var struck = null
	for cell in line:
		struck = TerrainTactics.creature_at(main, cell, enemy)
		if struck != null or not _is_open(enemy, main, stop, cell): break
		stop = cell
	if stop != at: await _spring(enemy, stop, main, 0.06 * _gap(at, stop) + 0.06)
	if not is_instance_valid(enemy) or enemy.hp <= 0: return
	if struck != null:
		if not main._is_hostile(enemy, struck): return
		_say(main, enemy, "%sが突っ込んできた！" % enemy.enemy_name)
		var epoch = main._floor_epoch
		await main._handle_attack(enemy, struck)
		if epoch != main._floor_epoch or not is_instance_valid(struck) or struck.hp <= 0 or not is_instance_valid(enemy) or enemy.has_knockback or main._is_rooted(struck): return
		await TerrainTactics.push(main, struck, way, CHARGE_PUSH, enemy, TerrainTactics.SLAM_BASE)
	elif not main._is_grid_in_bounds(stop + way) or main._map_data[stop.x + way.x][stop.y + way.y] in TerrainTactics.SOLID:
		enemy.habit["dazed"] = DAZED
		_say(main, enemy, "%sは勢いあまってぶつかり、目を回した！" % enemy.enemy_name)
	else: _say(main, enemy, "%sは勢いあまって駆け抜けた。" % enemy.enemy_name)

static func _pounce(enemy, target, sees: bool, main, from_water: bool) -> bool:
	var state: Dictionary = enemy.habit
	var was_poised = state.get("poised", false)
	state.erase("poised")
	state["wait"] = maxi(0, int(state.get("wait", 0)) - 1)
	if not sees: return false
	var at = _cell(main, enemy)
	var there = _cell(main, target)
	var gap = _gap(at, there)
	if was_poised: state["wait"] = LEAP_EVERY
	if gap < 2 or gap > LEAP or (not was_poised and (state.wait > 0 or from_water and not main._is_wet_tile(at))): return false
	var landing = _beside(enemy, there, LEAP, main)
	if landing == null: return false
	if not was_poised:
		state["poised"] = true
		_warn(main, enemy, ("%sが水に身を沈めた！" if from_water else "%sが鎌を構えた！") % enemy.enemy_name + " 次のターンに飛びかかってくる。")
		return true
	await _spring(enemy, landing, main)
	if _can_strike(enemy, target, main): await main._handle_attack(enemy, target)
	return true

# ----------------------------------------------------- those who are not alone

static func _call_fellows(enemy, target, sees: bool, main) -> bool:
	var state: Dictionary = enemy.habit
	if state.get("called", false): return false
	if not state.has("run"):
		if not sees or target != main.player or enemy.hp * 2 > enemy.max_hp or _idle_fellow(enemy, main) == null: return false
		state["run"] = RUN
		_say(main, enemy, "%sが、仲間を呼びに走りだした！" % enemy.enemy_name)
	var fellow = _idle_fellow(enemy, main)
	state["run"] = int(state.run) - 1
	if fellow == null or state.run < 0:
		state["called"] = true
		return false
	var at = _cell(main, enemy)
	if _gap(at, _cell(main, fellow)) <= HAILS:
		state["called"] = true
		var woken = main.get_tree().get_nodes_in_group("enemies").filter(func(other): return _is_idle(other, enemy) and _gap(at, _cell(main, other)) <= HAILS + 1)
		for other in woken:
			other.noticed_player = true
			other.last_known_player_pos = _cell(main, main.player)
		_say(main, enemy, "%sの叫びで、仲間が%d匹こちらに気づいた！" % [enemy.enemy_name, woken.size()], true)
		return true
	if await _step_towards(enemy, _cell(main, fellow), main): return true
	state["called"] = true
	return false

static func _is_idle(other, enemy) -> bool:
	return other != enemy and is_instance_valid(other) and not other.is_queued_for_deletion() and other.hp > 0 and not other.noticed_player and not other.is_in_group("allies") and int(other.ai_type) != TerrainTactics.IMMOBILE_AI and not TerrainTactics.is_key_enemy(other) and not other.enemy_id in [TurnbackStatue.ID, Mimic.ID]

static func _idle_fellow(enemy, main):
	return _nearest(enemy, main, HELP_WITHIN, func(other): return _is_idle(other, enemy))

static func _nearest(enemy, main, within: int, wanted: Callable):
	var at = _cell(main, enemy)
	var best = null
	for other in main.get_tree().get_nodes_in_group("enemies"):
		if not wanted.call(other): continue
		var gap = _gap(at, _cell(main, other))
		if gap <= within:
			within = gap - 1
			best = other
	return best

# Changes places with a weaker one that is in its way.
static func _barge(enemy, target, sees: bool, main) -> bool:
	var at = _cell(main, enemy)
	var goal = _cell(main, target) if sees else enemy.last_known_player_pos
	if goal == null or _gap(at, goal) <= 1: return false
	var path = _grid(enemy, main).get_id_path(at, goal, true)
	if path.size() < 2: return false
	var other = TerrainTactics.creature_at(main, path[1], enemy)
	if other == null or not other.is_in_group("enemies") or other.is_in_group("allies") or other.max_hp >= enemy.max_hp or other.enemy_id in [TurnbackStatue.ID, Mimic.ID]: return false
	if int(other.ai_type) == TerrainTactics.IMMOBILE_AI or TerrainTactics.is_key_enemy(other) or main._is_rooted(other) or not _is_open(other, main, path[1], at) or not _is_open(enemy, main, at, path[1]): return false
	GridVisualMotion.slide(other, Vector2(at) * MapDefinitions.TILE_SIZE, 0.12)
	GridVisualMotion.slide(enemy, Vector2(path[1]) * MapDefinitions.TILE_SIZE, 0.12)
	if not enemy.habit.get("told", false): _say(main, enemy, "%sが%sを押しのけた！" % [enemy.enemy_name, other.enemy_name])
	enemy.habit["told"] = true
	if main.visibility_manager: main.visibility_manager.update_single_entity_visibility(other)
	return true

# At the side of one who shoots, out of its line, until you come near or hurt it.
static func _stand_by(enemy, target, sees: bool, main) -> bool:
	if not sees or enemy.habit.get("roused", false): return false
	var at = _cell(main, enemy)
	var there = _cell(main, target)
	if _gap(at, there) <= ENGAGES: return false
	var shooter = _nearest(enemy, main, STANDS_BY, func(other): return other != enemy and is_instance_valid(other) and not other.is_queued_for_deletion() and other.hp > 0 and not other.is_in_group("allies") and of(other) == AWAY and main.turn_manager.can_actor_see(other, target))
	if shooter == null: return false
	var by = _cell(main, shooter)
	if _gap(by, there) <= ENGAGES: return false # that one needs help now
	var line = main._get_line_points(by, there)
	var places = AROUND.map(func(way): return by + way).filter(func(cell): return not cell in line and (cell == at or _fits(enemy, main, cell, cell)))
	if at in places: return true
	places.sort_custom(func(a, b): return a.distance_squared_to(there) + a.distance_squared_to(at) < b.distance_squared_to(there) + b.distance_squared_to(at))
	return not places.is_empty() and await _step_towards(enemy, places[0], main)

# ------------------------------------------------------------------ the others

static func _slip_behind(enemy, target, sees: bool, main) -> bool:
	if not sees or not _can_strike(enemy, target, main): return false
	var epoch = main._floor_epoch
	await main._handle_attack(enemy, target)
	if epoch != main._floor_epoch or not is_instance_valid(enemy) or enemy.hp <= 0 or not is_instance_valid(target) or target.hp <= 0: return true
	var at = _cell(main, enemy)
	var there = _cell(main, target)
	if _gap(at, there) != 1: return true
	var places = AROUND.map(func(way): return there + way).filter(func(cell): return (cell - at).length_squared() >= 4 and _fits(enemy, main, cell, cell))
	if places.is_empty(): return true
	var behind = there * 2 - at
	places.sort_custom(func(a, b): return a.distance_squared_to(behind) < b.distance_squared_to(behind))
	await _spring(enemy, places[0], main, 0.16)
	return true

static func _stalk(enemy, target, sees: bool, main) -> bool:
	var state: Dictionary = enemy.habit
	if not sees or state.get("roused", false): return false
	var there = _cell(main, target)
	var gap = _gap(_cell(main, enemy), there)
	if gap <= 1 or target.hp * 2 <= target.max_hp:
		state["roused"] = true
		_warn(main, enemy, "%sが鎌を振り上げた！ 弱った命を刈りに来る。" % enemy.enemy_name)
		return false
	if gap > FAR_ROUND[1]: return false
	if gap < FAR_ROUND[0]: await _back_off(enemy, there, main)
	return true

static func _go_and_graze(enemy, sees: bool, main) -> bool:
	if not sees or enemy.hp * 2 > enemy.max_hp: return false
	var grass = EnemyAI._find_nearby_grass(_cell(main, enemy), main._map_data)
	return grass != null and await _step_towards(enemy, grass, main)

static func _soar(enemy, target, sees: bool, main) -> bool:
	var state: Dictionary = enemy.habit
	if not state.get("soared", false) and sees and enemy.hp * 2 <= enemy.max_hp:
		state["soared"] = true
		state["away"] = SOARS_FOR
		_warn(main, enemy, "%sが舞い上がった！ 離れて雷を落とすつもりだ。" % enemy.enemy_name)
	if int(state.get("away", 0)) <= 0: return false
	state["away"] = int(state.away) - 1
	var went = sees and await _back_off(enemy, _cell(main, target), main)
	if not went: state["away"] = 0
	if state.away == 0: enemy.skill_cooldown = 0
	return went

# ------------------------------------------------------------------- helpers

const AROUND := [Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1)]

static func _cell(main, who) -> Vector2i: return main.tile_map.local_to_map(who.position)
static func _gap(a: Vector2i, b: Vector2i) -> int: return maxi(absi(a.x - b.x), absi(a.y - b.y))
static func _grid(enemy, main): return main._astar_grid_fly if enemy.is_flying else main._astar_grid_swim if enemy.can_swim else main._astar_grid

# Ground it can go over, whoever may be standing there.
static func _is_open(enemy, main, from: Vector2i, cell: Vector2i) -> bool:
	var grid = _grid(enemy, main)
	return main._is_grid_in_bounds(cell) and not grid.is_point_solid(cell) and main.can_step_height(from, cell) and not main._is_revealed_trap(cell) and (not main._burning_grass.has(cell) or main._is_fire_immune(enemy))

static func _fits(enemy, main, from: Vector2i, cell: Vector2i) -> bool:
	return _is_open(enemy, main, from, cell) and TerrainTactics.creature_at(main, cell, enemy) == null

static func _step_towards(enemy, goal: Vector2i, main) -> bool:
	var at = _cell(main, enemy)
	var path = _grid(enemy, main).get_id_path(at, goal, true)
	return path.size() > 1 and await main._try_move_character(enemy, Vector2(path[1] - at))

# The nearest free place next to its prey that it can reach in one leap.
static func _beside(enemy, there: Vector2i, reach: int, main):
	var at = _cell(main, enemy)
	var places = AROUND.map(func(way): return there + way).filter(func(cell): return _gap(at, cell) <= reach and _fits(enemy, main, cell, cell) and main._has_line_of_sight(at, cell))
	places.sort_custom(func(a, b): return a.distance_squared_to(at) < b.distance_squared_to(at))
	return null if places.is_empty() else places[0]

static func _spring(enemy, landing: Vector2i, main, time := 0.12):
	var from = _cell(main, enemy)
	var epoch = main._floor_epoch
	var is_seen = main._can_player_recognize_entity(enemy)
	var slide = GridVisualMotion.slide(enemy, Vector2(landing) * MapDefinitions.TILE_SIZE, time)
	if is_seen: await slide.finished
	if epoch != main._floor_epoch or not is_instance_valid(enemy): return
	TerrainTactics.land(main, enemy, landing, (landing - from).sign())
	if main.visibility_manager and is_instance_valid(enemy): main.visibility_manager.update_single_entity_visibility(enemy)

static func _can_strike(enemy, target, main) -> bool:
	return is_instance_valid(enemy) and enemy.hp > 0 and not enemy.is_queued_for_deletion() and is_instance_valid(target) and target.hp > 0 and _gap(_cell(main, enemy), _cell(main, target)) <= 1

static func _warn(main, enemy, text: String):
	if not main._can_player_recognize_entity(enemy): return
	_say(main, enemy, text)
	main._is_butchering = false
	main._cancel_active_auto_movement()

static func _say(main, enemy, text: String, heard := false):
	if not heard and not main._can_player_recognize_entity(enemy): return
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, COLOR)
