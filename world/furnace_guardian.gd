extends RefCounted

# How the guardian of the furnace fights. Stepping aside and hitting back is not
# enough for it; each of its ways has an answer of its own:
#   shield   every running amplifier takes a part off whatever hits it, most of
#            all from afar, and puts fire into its fists. They can be stopped, and it starts them again as
#            the fight goes on.
#   skin     of one great blow only a part gets in, so that no gear, however
#            fine, fells it before it has fought; and at each turn of the fight
#            it holds its ground, closes its core and begins to open it anew.
#   weight   it walks at half pace, so there is time to go and stop them; but it
#            throws embers between its steps and leaps after whoever keeps away.
#   blows    one, two or three marked patterns, one a turn, all shown from the
#            beginning with the turn each falls. The ground that is safe now may
#            be struck next, so one has to see the whole way through; one more of
#            them for whoever keeps away. Between them it punches.
#   opening  it opens the furnace's core: a countdown, then everything it can see
#            burns. Only what stands behind a pillar is spared. Afterwards its
#            core lies bare for a while, and that is the time to strike - all the
#            more with the amplifiers stopped, for their shield holds even then.

const C := MapDefinitions.CellType
const FurnaceHeat = preload("res://world/furnace_heat.gd")
const GridVisualMotion = preload("res://actors/grid_visual_motion.gd")

const ID := "furnace_guardian"
const SHIELD := [1.0, 0.5, 0.3]     # what is left of a hit, by amplifiers running
const SHIELD_AFAR := [1.0, 0.35, 0.15]
const AFAR := 3                     # steps away
const SOLID := 50                   # of one blow this much gets in whole,
const BEYOND := 0.25                # and of all that is more this share
const BARE := 2.0                   # times that, with its core laid bare
const BARE_TURNS := 4
const FISTS := 3                    # fire in every punch, by amplifier running
const EMBER := 1
const EMBER_PER_AMPLIFIER := 2
const BLOW := 9
const BLOW_PER_AMPLIFIER := 3
const TIDE_CORE := 3                # what the core of the water dungeon takes off
const OPENING := 3.0                # times a blow
const COUNTDOWN := 3
const LONGEST_COUNTDOWN := 6
const STAGES := [0.66, 0.33]        # of its health: where the fight turns
const MOST_BLOWS := 3
const REST := [2, 2, 1]             # turns between its patterns, by stage
const OPENS_EVERY := [0, 16, 12]
const REACH := 7
const LEAPS_FROM := 4               # steps away
const LINES := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const SLANTS := [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
# From near by, from two or three steps away, and from afar. The first of a row
# has to threaten where the player is; what follows closes the easy way out.
const NEAR := ["cross", "slants", "around"]
const MIDDLE := ["ring", "cross", "slants"]
const FAR := ["wave", "beam", "bloom"]
const NAMES := {"cross": "十字の光", "slants": "斜めの光", "around": "弾ける光", "ring": "光の輪", "wave": "光の波", "beam": "一筋の光", "bloom": "足元の光柱", "leap": "跳躍"}
const WARNING := Color("ffd27a")
const STARDUST := Color("e4edff")

var campaign
var main
var stage := 0             # 0, 1, 2
var queue: Array = []      # marked patterns to come: {kind, cells}
var rest := 1
var countdown := 0         # turns until the core opens; 0 when it is not opening
var until_opening := 0
var bare := 0:             # turns its core still lies bare
	set(value):
		bare = value
		dress()
var met := false
var stands := false        # it took a step last turn
var far_blows := 0         # in a row; every other one it leaps

func _init(owner_campaign):
	campaign = owner_campaign
	main = owner_campaign.main

func reset():
	_start_afresh()
	campaign.warning_cells.clear()

# It shines as long as its core lies bare, and is dark otherwise.
func dress():
	var star = campaign._find_enemy(ID) if campaign.is_inside_tree() else null
	if star: star.core_bare = bare > 0

# Forgets what it was about to do.
func calm():
	queue.clear()
	countdown = 0
	campaign.warning_cells.clear()

# The player came back after leaving: the furnace has made it whole again.
func recover(enemy):
	reset()
	if enemy.hp < enemy.max_hp:
		enemy.hp = enemy.max_hp
		enemy.queue_redraw()
		_say("離れているあいだに、名なし星の傷が塞がっていた。")
	campaign.pylons.assign([not campaign.cores.has(4), true])

func pack() -> Dictionary:
	return {"stage": stage, "queue": queue.duplicate(true), "rest": rest, "countdown": countdown, "until_opening": until_opening, "bare": bare, "met": met, "stands": stands, "far_blows": far_blows}

func unpack(state):
	_start_afresh()
	if not state is Dictionary: return
	stage = clampi(int(state.get("stage", 0)), 0, 2)
	rest = maxi(0, int(state.get("rest", 1)))
	countdown = clampi(int(state.get("countdown", 0)), 0, LONGEST_COUNTDOWN)
	until_opening = maxi(0, int(state.get("until_opening", 0)))
	bare = clampi(int(state.get("bare", 0)), 0, BARE_TURNS)
	met = bool(state.get("met", false))
	stands = bool(state.get("stands", false))
	far_blows = maxi(0, int(state.get("far_blows", 0)))
	var marked = state.get("queue", [])
	if marked is Array:
		for blow in marked:
			if blow is Dictionary and blow.get("cells") is Array:
				queue.append({"kind": str(blow.get("kind", "wave")), "cells": blow.cells.filter(func(cell): return cell is Vector2i and main._is_grid_in_bounds(cell))})
				if blow.get("landing") is Vector2i: queue[-1]["landing"] = blow.landing

func _start_afresh():
	stage = 0
	rest = 1
	countdown = 0
	until_opening = 0
	bare = 0
	met = false
	stands = false
	far_blows = 0
	queue.clear()

func amplifiers() -> int: return campaign.pylons.count(true)

# What a mark does to whoever stays on it. The depth of the night drives it like everyone's attack.
func damage() -> int:
	var plain = maxi(1, BLOW + BLOW_PER_AMPLIFIER * amplifiers() - (TIDE_CORE if campaign.cores.has(2) else 0))
	return roundi(plain * (1.0 + FurnaceHeat.ATTACK * campaign.heat.felt()) * (1.0 + FurnaceHeat.LOOP_ATTACK * campaign.heat.loop))

# What is left of a hit on it.
func soften(enemy, amount: int, attacker) -> int:
	var is_afar = attacker != null and is_instance_valid(attacker) and _gap(_cell(enemy), _cell(attacker)) >= AFAR
	var left = maxi(1, roundi(scattered(amount) * share_let_through(is_afar)))
	if is_afar and amplifiers() > 0: _say("光の帳が、遠くからの攻撃を散らした。（%dに軽減）衛星を鎮めれば届く。" % left)
	elif amount > SOLID and left < amount: _say("大きな一撃を、光が散らした。（%dに軽減）" % left)
	return _held(enemy, left)

static func scattered(amount: int) -> float: return minf(amount, SOLID + maxf(0.0, amount - SOLID) * BEYOND)

# No blow carries it past a turn of the fight: there it closes its core, and in
# its own turn begins to open it anew. Below, it can be hit like before.
func _held(enemy, amount: int) -> int:
	for share in STAGES:
		var turn = int(enemy.max_hp * share)
		if enemy.hp <= turn or enemy.hp - amount > turn: continue
		_say("名なし星が踏みとどまり、散った光を集め直している。")
		if bare > 0: _close_core()
		return enemy.hp - turn
	return amount

func _close_core():
	bare = 0
	_say("星の芯が、また隠れた。")
	_start_one_amplifier()
	rest = 1

func share_let_through(is_afar: bool = false) -> float:
	return (SHIELD_AFAR if is_afar else SHIELD)[amplifiers()] * (BARE if bare > 0 else 1.0)

# Over its head: what it is doing just now.
func mark() -> String:
	if bare > 0: return "星の芯が露出 %d · 傷%s倍" % [bare, String.num(share_let_through(), 1)]
	if countdown > 0: return "強い瞬きまで %d" % countdown
	return "護り −%d%%" % roundi((1.0 - SHIELD[amplifiers()]) * 100) if amplifiers() > 0 else ""

# ---------------------------------------------------------------- its turn

# True when the turn is spent; otherwise it walks and strikes like any other.
func act(enemy) -> bool:
	if not met:
		met = true
		_say("名なし星――衛星（◇）が回っているあいだは、傷を負いにくい。隣でEnterを押して鎮めよう。")
	if bare > 0:
		bare -= 1
		if bare == 0: _close_core()
		return true
	if countdown > 0:
		countdown -= 1
		if countdown == 0: _open_core(enemy)
		return true
	# Marks laid by an older save.
	if queue.is_empty() and not campaign.warning_cells.is_empty(): queue.append({"kind": "wave", "cells": campaign.warning_cells.duplicate()})
	if not queue.is_empty():
		_strike(enemy)
		return true
	var now = _stage_of(enemy)
	if now > stage:
		if _begin_opening(enemy):
			stage = now
			return true
	elif stage > 0:
		until_opening -= 1
		if until_opening <= 0 and _begin_opening(enemy): return true
	if rest > 0:
		rest -= 1
		return _is_heavy(enemy)
	return _mark(enemy) or _is_heavy(enemy)

# After every step it stands still for a turn, and throws an ember if there is
# someone to see. Punching is another matter.
func _is_heavy(enemy) -> bool:
	if _is_beside(enemy):
		stands = false
		return false
	stands = not stands
	if not stands: _throw_ember(enemy)
	return not stands

# It hits whoever is in the way first.
func _throw_ember(enemy):
	var from = _cell(enemy)
	var at = _cell(main.player)
	if not main._has_line_of_sight(from, at): return
	var victim = main.player
	for cell in main._get_line_points(from, at):
		var there = TerrainTactics.creature_at(main, cell) if cell != from else null
		if there != null and there != enemy:
			victim = there
			break
	var middle = Vector2(16, 16)
	var spark = Polygon2D.new()
	spark.polygon = PackedVector2Array([Vector2(-5, -5), Vector2(5, -5), Vector2(5, 5), Vector2(-5, 5)])
	spark.color = STARDUST
	spark.z_index = 90
	spark.position = enemy.position + middle
	main.add_child(spark)
	var flight = spark.create_tween()
	flight.tween_property(spark, "position", victim.position + middle, 0.2)
	flight.tween_callback(spark.queue_free)
	_say("名なし星が星屑を投げつけた！")
	var ember = EMBER + EMBER_PER_AMPLIFIER * amplifiers()
	var landing = _cell(victim)
	if main.CrystalWard.new(main, enemy, ember, ["fire"]).turns(victim): return
	victim.take_damage(ember, enemy, ["fire"])
	main.hazard_manager.scorch([landing])

static func _stage_of(enemy) -> int:
	return STAGES.filter(func(share): return enemy.hp <= enemy.max_hp * share).size()

func _is_beside(enemy) -> bool: return _gap(_cell(enemy), _cell(main.player)) <= 1

func _strike(enemy):
	var blow: Dictionary = queue.pop_front()
	campaign.warning_cells.clear()
	_burn(enemy, blow.cells, damage(), "starburst" if blow.kind in ["around", "ring"] else "star")
	_say("%sが降りそそいだ！" % NAMES.get(blow.kind, "光の波"))
	if blow.has("landing"): _land(enemy, blow.landing)
	if queue.is_empty(): rest = REST[stage]
	_show_marks()

# On the middle of what it marked, or as near to it as there is room.
func _land(enemy, landing: Vector2i):
	var spots = [landing] + FurnaceHeat.AROUND.map(func(way): return landing + way)
	for spot in spots:
		if not _is_ground(spot) or not TerrainTactics.creature_at(main, spot) in [null, enemy]: continue
		GridVisualMotion.slide(enemy, Vector2(spot) * 32, 0.18)
		main._calculate_fov()
		return

# Its fists, on top of the punch itself.
func burn_with_fists(enemy, victim):
	if amplifiers() == 0 or not is_instance_valid(victim) or victim.hp <= 0: return
	_say("重い光がのしかかる！ 衛星が力を送っている。")
	victim.take_damage(FISTS * amplifiers(), enemy, ["fire"])

func _burn(enemy, cells: Array, amount: int, looks: String):
	FurnaceHeat.StrikeEffect.strike(main, cells, looks, _cell(enemy))
	var ward = main.CrystalWard.new(main, enemy, amount, ["fire"])
	for actor in main.get_tree().get_nodes_in_group("entities"):
		if not is_instance_valid(actor) or actor.is_queued_for_deletion() or actor == enemy or not actor.has_method("take_damage"): continue
		if cells.has(_cell(actor)) and not ward.turns(actor): actor.take_damage(amount, enemy, ["fire"])
	main.hazard_manager.scorch(cells)

func _show_marks():
	campaign.warning_cells.assign(queue[0].cells if not queue.is_empty() else [])
	main._cancel_active_auto_movement()
	campaign.refresh_objective()

# -------------------------------------------------------------- its patterns

func _mark(enemy) -> bool:
	if not _may_threaten(): return false
	var from = _cell(enemy)
	var at = _cell(main.player)
	var gap = _gap(from, at)
	if not main._has_line_of_sight(from, at): return false
	var first = (NEAR if gap <= 1 else MIDDLE if gap <= 3 else FAR).duplicate()
	first.shuffle()
	if gap >= LEAPS_FROM and far_blows % 2 == 1: first.push_front("leap")
	for opening in first + FAR:
		var blows = [_pattern(opening, from, at)]
		if not blows[0].cells.has(at): continue
		var leaps = opening == "leap"
		for i in mini(MOST_BLOWS - 1, stage + int(gap >= LEAPS_FROM)):
			var next = (FAR if gap > 3 and not leaps else NEAR + ["ring"]).filter(func(kind): return blows.all(func(blow): return blow.kind != kind))
			blows.append(_pattern(next.pick_random(), at if leaps else from, at))
		if not has_way_through(blows): continue
		queue = blows
		far_blows = far_blows + 1 if gap >= LEAPS_FROM else 0
		_say("名なし星が構えた！ %s" % " → ".join(blows.map(func(blow): return NAMES[blow.kind])))
		_show_marks()
		return true
	return false

func _pattern(kind: String, from: Vector2i, at: Vector2i) -> Dictionary:
	var cells = []
	var towards = at - from
	match kind:
		"cross": for way in LINES: cells.append_array(_ray(from, way))
		"slants": for way in SLANTS: cells.append_array(_ray(from, way))
		"around", "ring":
			var reach = 1 if kind == "around" else 3
			for x in range(-reach, reach + 1):
				for y in range(-reach, reach + 1):
					if maxi(absi(x), absi(y)) >= (1 if kind == "around" else 2): cells.append(from + Vector2i(x, y))
		"wave":
			var across = Vector2i.RIGHT if absi(towards.y) >= absi(towards.x) else Vector2i.DOWN
			for i in range(-2, 3): cells.append(at + across * i)
		"beam": cells = _ray(from, Vector2(towards) / maxf(1.0, maxf(absf(towards.x), absf(towards.y))), maxi(main.MAP_WIDTH, main.MAP_HEIGHT))
		"bloom", "leap": for way in [Vector2i.ZERO] + LINES: cells.append(at + way)
	var blow = {"kind": kind, "cells": cells.filter(func(cell): return cell != from and _is_ground(cell) and main._has_line_of_sight(from, cell))}
	if kind == "leap": blow["landing"] = at
	return blow

func _ray(from: Vector2i, way: Vector2, length: int = REACH) -> Array:
	var cells = []
	for i in range(1, length + 1):
		var cell = Vector2i((Vector2(from) + way * i).round())
		if not _is_ground(cell): break
		cells.append(cell)
	return cells

# Whether someone who sees it all can walk through unharmed, a step or none a turn.
func has_way_through(blows: Array) -> bool:
	var places = {_cell(main.player): true}
	var landing = null
	for blow in blows:
		places = _steps_from(places, true)
		for cell in blow.cells: places.erase(cell)
		if blow.has("landing"): landing = blow.landing
		places.erase(landing)
		if places.is_empty(): return false
	return true

# Where one can be a step later, or stay.
func _steps_from(places: Dictionary, staying: bool) -> Dictionary:
	var out = places.duplicate() if staying else {}
	for place in places:
		for way in FurnaceHeat.AROUND:
			var to: Vector2i = place + way
			if out.has(to) or not _is_ground(to) or not main._astar_grid.can_step(place, to) or TerrainTactics.creature_at(main, to) != null: continue
			out[to] = true
	return out

func _is_ground(cell: Vector2i) -> bool: return main._is_grid_in_bounds(cell) and main._is_walkable(cell, true)

func _may_threaten() -> bool:
	return not FurnaceHeat.HELPLESS.any(func(state): return main.player.has_status_effect(state))

# -------------------------------------------------------------- the opening

# Everything it can see. The countdown is long enough to reach the nearest
# place that is spared; false when there is none.
func _begin_opening(enemy) -> bool:
	if not _may_threaten(): return false
	var from = _cell(enemy)
	var cells = {}
	for x in main.MAP_WIDTH:
		for y in main.MAP_HEIGHT:
			var cell = Vector2i(x, y)
			if cell != from and _is_ground(cell) and main._has_line_of_sight(from, cell): cells[cell] = true
	var places = {_cell(main.player): true}
	var steps = 0
	while not places.keys().any(func(cell): return not cells.has(cell)):
		steps += 1
		if steps > LONGEST_COUNTDOWN: return false
		places = _steps_from(places, true)
	countdown = maxi(COUNTDOWN, steps)
	queue.clear()
	campaign.warning_cells.assign(cells.keys())
	main._is_butchering = false
	main._cancel_active_auto_movement()
	_say("名なし星が強く瞬き始めた！ %dターン後、見える所すべてが焼ける（%dダメージ）。柱の陰（青い枠）へ！" % [countdown, roundi(damage() * OPENING)])
	campaign.refresh_objective()
	return true

func _open_core(enemy):
	var cells = campaign.warning_cells.duplicate()
	campaign.warning_cells.clear()
	_burn(enemy, cells, roundi(damage() * OPENING), "starburst")
	until_opening = OPENS_EVERY[stage]
	# Driven past the next turn of the fight while it was counting: it goes on to that one at once.
	if _stage_of(enemy) > stage: _say("名なし星の光が、辺りを焼き尽くした！ 星の芯は閉じたまま、もう次の光を集めている。")
	else:
		bare = BARE_TURNS
		_say("名なし星の光が、辺りを焼き尽くした！ 星の芯がむき出しだ。今なら深く傷つく！")
	campaign.refresh_objective()

# The places the opening spares, for the eye.
func shelter() -> Array:
	if countdown <= 0: return []
	var cells = []
	for x in main.MAP_WIDTH:
		for y in main.MAP_HEIGHT:
			var cell = Vector2i(x, y)
			if main._visible_tiles[x][y] and _is_ground(cell) and not campaign.warning_cells.has(cell) and TerrainTactics.creature_at(main, cell) == null: cells.append(cell)
	return cells

# The one farther from the player, so that there is a way to go. The one that the
# core of the volcano has put out stays out.
func _start_one_amplifier():
	var idle = range(campaign.pylons.size()).filter(func(i): return not campaign.pylons[i] and not (i == 0 and campaign.cores.has(4)))
	if idle.is_empty(): return
	var at = _cell(main.player)
	idle.sort_custom(func(a, b): return at.distance_squared_to(campaign.PYLON_CELLS[a]) > at.distance_squared_to(campaign.PYLON_CELLS[b]))
	campaign.pylons[idle[0]] = true
	_say("衛星が1つ、また回り始めた！ 名なし星の護りが戻る。")
	campaign.refresh_objective()

func _cell(node) -> Vector2i: return main.tile_map.local_to_map(node.position)

static func _gap(a: Vector2i, b: Vector2i) -> int: return maxi(absi(a.x - b.x), absi(a.y - b.y))

func _say(text: String):
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, WARNING)
