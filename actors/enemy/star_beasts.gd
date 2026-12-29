extends RefCounted

# The second lot of monsters on trial, out of the surveyors' own world: what
# swallowed a piece of a fallen star, and what became of those who measured the
# ground before. Names, numbers and words are with the others in TrialMonsters,
# which hands over to this file; the ways of these eight are here.
#
#   CHART     eats the map you have drawn and makes off with it
#   SHOOTING  harms nobody, flees straight ahead and is soon gone
#   COMPASS   its needle goes round, and burns whatever it points at
#   TWIN      two of them, and a thread of light between
#   FALLING   comes down where you stand, and is stuck there if you do not
#   NAMER     eats the name of a skill
#   SURVEYOR  three stakes, and the ground between them burns
#   HEAVY     draws everybody in and crushes them

const Trial = preload("res://actors/enemy/trial_monsters.gd")
const FurnaceHeat = preload("res://world/furnace_heat.gd")
const GridVisualMotion = preload("res://actors/grid_visual_motion.gd")

const BITE := 80             # tiles of the map at a time
const FULL := 6              # turns it keeps away with its meal
const SHINES_FOR := 15
const STRIDE := 2
const DAZED := 2
const RING := [Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1)] # clockwise
const RAY := 6
const THREAD := 8
const STANDS_OFF := 2
const FALL_EVERY := 4
const FALL_REACH := 6
const STUCK := 3
const NAMES := 3
const NAME_FEEDS := 2        # attack, for every name
const STAKES := 3
const STAKE_REACH := [4, 3, 2]
const LEAST_GROUND := 4
const SURVEY_REST := 3
const LEAVES_DRAWN := 12     # tiles around, on the map
const PULL_EVERY := 4
const PULL_REACH := 3
const PULL := 2

# What a blow of theirs does, as a share of the attack. Shown a turn before, so
# armour is no help, as with the others' great blows.
const FORCE := {"needle": 0.8, "thread": 0.7, "fall": 1.3, "survey": 1.2, "crush": 0.8}

# ---------------------------------------------------------------- its turn

static func act(enemy, main) -> bool:
	match str(enemy.enemy_id):
		Trial.CHART: return await _eat_chart(enemy, main)
		Trial.SHOOTING: return await _shoot_by(enemy, main)
		Trial.COMPASS: return _turn_needle(enemy, main)
		Trial.TWIN: return await _span(enemy, main)
		Trial.FALLING: return _fall(enemy, main)
		Trial.NAMER: return await _eat_name(enemy, main)
		Trial.SURVEYOR: return await _survey(enemy, main)
		Trial.HEAVY: return await _draw_in(enemy, main)
	return false

static func _eat_chart(enemy, main) -> bool:
	if not enemy.noticed_player: return false
	var state: Dictionary = enemy.warden
	if int(state.get("full", 0)) > 0:
		state["full"] = int(state.full) - 1
		await _step_away(enemy, main)
		return true
	if not await _wounds_player(enemy, main): return _bit(enemy, main)
	var at = Trial._cell(main, main.player)
	var drawn = []
	for x in main.MAP_WIDTH:
		for y in main.MAP_HEIGHT:
			if main._explored_tiles[x][y] and not main._visible_tiles[x][y]: drawn.append(Vector2i(x, y))
	if drawn.is_empty(): return true
	drawn.sort_custom(func(a, b): return (a - at).length_squared() < (b - at).length_squared())
	drawn = drawn.slice(0, BITE)
	for cell in drawn: main._explored_tiles[cell.x][cell.y] = false
	var eaten: Array = state.get("eaten", [])
	eaten.append_array(drawn)
	state["eaten"] = eaten
	state["full"] = FULL
	Trial._say(main, "%sが、歩いた地図を食べた！ 倒せば戻る。" % enemy.enemy_name)
	main._draw_map()
	return true

# Always straight on; where there is no going on it takes the way with the most
# room before it, rather away from you. Somebody in its way it runs into.
static func _shoot_by(enemy, main) -> bool:
	if not enemy.noticed_player: return true
	var state: Dictionary = enemy.warden
	state["left"] = int(state.get("left", SHINES_FOR + 1)) - 1
	if state.left <= 0:
		if enemy.visible: Trial._say(main, "%sは、つかまらないまま消えていった。" % enemy.enemy_name)
		Trial._remove(enemy)
		return true
	if int(state.get("dazed", 0)) > 0:
		state["dazed"] = int(state.dazed) - 1
		return true
	for stride in STRIDE:
		var at = Trial._cell(main, enemy)
		var way: Vector2i = state.get("way", Vector2i.ZERO)
		if way == Vector2i.ZERO or not _is_open(main, at, way):
			way = _longest_way(main, at)
			if way == Vector2i.ZERO: return true
			state["way"] = way
		if TerrainTactics.creature_at(main, at + way, enemy) != null:
			state["dazed"] = DAZED
			state["way"] = Vector2i.ZERO
			if enemy.visible: Trial._say(main, "%sは行く手をふさがれ、目を回した！" % enemy.enemy_name)
			return true
		if not await main._try_move_character(enemy, Vector2(way)) or not is_instance_valid(enemy) or enemy.hp <= 0: return true
	return true

static func _longest_way(main, at: Vector2i) -> Vector2i:
	var from_you = Vector2(at - Trial._cell(main, main.player)).normalized()
	var best = Vector2i.ZERO
	var most = -INF
	for way in RING:
		var room = 0
		while room < 12 and _is_open(main, at + way * room, way): room += 1
		if room == 0 or TerrainTactics.creature_at(main, at + way) != null: continue
		var worth = room + 6.0 * from_you.dot(Vector2(way).normalized()) + randf()
		if worth > most:
			most = worth
			best = way
	return best

static func _turn_needle(enemy, main) -> bool:
	var state: Dictionary = enemy.warden
	if not enemy.noticed_player: return true
	var aim: Array = state.get("aim", [])
	if not aim.is_empty(): _hit(enemy, main, aim, "needle", "light", ["magic"])
	if not is_instance_valid(enemy) or enemy.hp <= 0: return true
	if not Trial._sees(enemy, main):
		state.erase("aim")
		state.erase("needle")
		return true
	var at = Trial._cell(main, enemy)
	if not state.has("needle"): # it starts from the side you are not on
		var toward = Vector2(Trial._cell(main, main.player) - at)
		state["needle"] = posmod(roundi(toward.angle() / (TAU / 8.0)) + 2 + 4, 8)
		_warn(main, "%sの針が回りだした。指した先が、次のターンに光で焼かれる。" % enemy.enemy_name)
	else: state["needle"] = posmod(int(state.needle) + int(state.get("turn", 1)), 8)
	state["aim"] = _ray(main, at, RING[state.needle])
	return true

static func _span(enemy, main) -> bool:
	var state: Dictionary = enemy.warden
	if not state.has("pair"): _part(enemy, main)
	var other = twin_of(enemy, main)
	if other == null:
		state.erase("aim")
		return false # only one more monster, now
	if enemy.noticed_player != other.noticed_player: for one in [enemy, other]: Trial._wake(one, main)
	if not enemy.noticed_player: return false
	var aim: Array = state.get("aim", [])
	if not aim.is_empty():
		state.erase("aim")
		state["rest"] = 1
		_hit(enemy, main, aim, "thread", "light", ["magic"], [other])
		return true
	if other.warden.has("aim"): return true # holding its end
	if state.get("lead", false):
		var thread = _thread(main, enemy, other)
		var you = Trial._cell(main, main.player)
		if int(state.get("rest", 0)) > 0: state["rest"] = int(state.rest) - 1
		elif thread.any(func(cell): return Trial._gap(cell, you) <= 1):
			state["aim"] = thread
			_warn(main, "%sのあいだに、光の糸が張られた！ 次のターンに焼ける。" % enemy.enemy_name)
			return true
	if not Trial._sees(enemy, main): return false
	# Each to its own side of you, so that you are in the middle.
	var you = Trial._cell(main, main.player)
	var apart = (you - Trial._cell(main, other)).sign()
	if apart == Vector2i.ZERO: apart = Vector2i.RIGHT
	await _step_to(enemy, main, you + apart * STANDS_OFF)
	return true

static func _part(enemy, main):
	enemy.warden["pair"] = randi()
	enemy.warden["lead"] = true
	var at = Trial._cell(main, enemy)
	var room = RING.filter(func(way): return _is_free(main, at, way))
	if room.is_empty(): return
	var other = main.campaign._spawn(Trial.TWIN, at + room.pick_random())
	other.warden = {"pair": enemy.warden.pair, "lead": false}
	if enemy.noticed_player: Trial._wake(other, main)
	main.visibility_manager.update_single_entity_visibility(other)

static func twin_of(enemy, main):
	for other in main.get_tree().get_nodes_in_group("enemies"):
		if other != enemy and is_instance_valid(other) and not other.is_queued_for_deletion() and other.get("enemy_id") == Trial.TWIN and other.hp > 0 and other.warden.get("pair") == enemy.warden.get("pair", -1): return other
	return null

static func _thread(main, one, other) -> Array:
	var from = Trial._cell(main, one)
	var to = Trial._cell(main, other)
	if Trial._gap(from, to) > THREAD or not main._has_line_of_sight(from, to): return []
	return main._get_line_points(from, to).filter(func(cell): return cell != from and cell != to)

static func _fall(enemy, main) -> bool:
	if not enemy.noticed_player: return false
	var state: Dictionary = enemy.warden
	if int(state.get("stuck", 0)) > 0:
		state["stuck"] = int(state.stuck) - 1
		if state.stuck == 0: Trial._say(main, "%sが、地面から身を起こした。" % enemy.enemy_name)
		return true
	var aim: Array = state.get("aim", [])
	if not aim.is_empty():
		var landing: Vector2i = state.landing
		state.erase("aim")
		state["wait"] = FALL_EVERY
		state["stuck"] = STUCK
		Trial._say(main, "%sが落ちてきた！ 地面にめり込んで動けない。" % enemy.enemy_name)
		_hit(enemy, main, aim, "fall", "starburst", ["blunt"])
		if not is_instance_valid(enemy) or enemy.hp <= 0: return true
		var from = Trial._cell(main, enemy)
		for way in [Vector2i.ZERO] + RING:
			if landing + way != from and (not main._is_walkable(landing + way, false) or TerrainTactics.creature_at(main, landing + way, enemy) != null): continue
			GridVisualMotion.slide(enemy, Vector2(landing + way) * 32, 0.18)
			break
		main._calculate_fov()
		return true
	state["wait"] = int(state.get("wait", 1)) - 1
	var you = Trial._cell(main, main.player)
	var gap = Trial._gap(Trial._cell(main, enemy), you)
	if state.wait > 0 or gap < 2 or gap > FALL_REACH or not Trial._sees(enemy, main): return false
	state["landing"] = you
	state["aim"] = ([Vector2i.ZERO] + RING).map(func(way): return you + way).filter(func(cell): return main._is_walkable(cell, true))
	_warn(main, "%sが高く昇った！ 次のターン、しるしの所へ落ちてくる。" % enemy.enemy_name)
	return true

static func _eat_name(enemy, main) -> bool:
	if not enemy.noticed_player: return false
	var names: Array = enemy.warden.get("names", [])
	if not await _wounds_player(enemy, main): return _bit(enemy, main)
	var gone = eaten_names(main)
	var left = main.player.skills_on_keys().filter(func(id): return id != "" and not gone.has(id))
	if left.is_empty() or names.size() >= NAMES: return true
	var id: String = left.pick_random()
	names.append(id)
	enemy.warden["names"] = names
	enemy.attack_power += NAME_FEEDS
	Trial._say(main, "%sが「%s」の名を食べた！ 倒すまで、その技は使えない。" % [enemy.enemy_name, SkillDatabase.get_skill_by_id(id).name])
	main.player._update_skill_ui()
	return true

# The skills whose names are in the belly of something on this floor.
static func eaten_names(main) -> Array:
	var gone = []
	if main == null or not main.is_inside_tree(): return gone
	for enemy in main.get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion() and enemy.get("enemy_id") == Trial.NAMER and enemy.hp > 0: gone.append_array(enemy.warden.get("names", []))
	return gone

static func _survey(enemy, main) -> bool:
	if not enemy.noticed_player: return false
	var state: Dictionary = enemy.warden
	var stakes: Array = state.get("stakes", [])
	state["stakes"] = stakes
	var you = Trial._cell(main, main.player)
	if stakes.has(you):
		stakes.erase(you)
		state.erase("aim")
		Trial._say(main, "杭を踏み抜いた。測りかけの線が消えた。")
	var aim: Array = state.get("aim", [])
	if not aim.is_empty():
		state.erase("aim")
		stakes.clear()
		state["rest"] = SURVEY_REST
		_hit(enemy, main, aim, "survey", "star", ["magic"])
		return true
	if int(state.get("rest", 0)) > 0:
		state["rest"] = int(state.rest) - 1
		return false
	if not Trial._sees(enemy, main): return false
	state["walks"] = not state.get("walks", true)
	if state.walks: # a stake, a step back, a stake
		if Trial._gap(Trial._cell(main, enemy), you) <= STANDS_OFF: await _step_away(enemy, main)
		return true
	if stakes.is_empty(): state["angle"] = randf() * TAU
	var spot = _corner(main, you, float(state.get("angle", 0.0)) + TAU / STAKES * stakes.size(), stakes)
	if spot == null: return false
	stakes.append(spot)
	if stakes.size() < STAKES:
		if stakes.size() == 1: Trial._say(main, "%sが杭を打った。三本そろうと、囲まれた所が焼ける。杭は踏めば抜ける。" % enemy.enemy_name)
		return true
	var ground = _between(main, stakes)
	if ground.size() < LEAST_GROUND: stakes.pop_front()
	else:
		state["aim"] = ground
		_warn(main, "三本目の杭が打たれた！ 線の内側が、次のターンに焼ける。")
	return true

static func _corner(main, you: Vector2i, angle: float, stakes: Array):
	for turned in [0.0, 0.4, -0.4, 0.8, -0.8]:
		for far in STAKE_REACH:
			var spot = you + Vector2i((Vector2.from_angle(angle + turned) * far).round())
			if main._is_walkable(spot, false) and not stakes.has(spot) and main._has_line_of_sight(you, spot): return spot
	return null

static func _between(main, stakes: Array) -> Array:
	return enclosed(main, stakes).filter(func(cell): return main._is_walkable(cell, true))

# The tiles on the lines between three corners and inside them.
static func enclosed(main, stakes: Array) -> Array:
	var cells = {}
	for i in stakes.size():
		for cell in main._get_line_points(stakes[i], stakes[(i + 1) % stakes.size()]): cells[cell] = true
	var box = Rect2i(stakes[0], Vector2i.ONE)
	for stake in stakes: box = box.merge(Rect2i(stake, Vector2i.ONE))
	for x in range(box.position.x, box.end.x):
		for y in range(box.position.y, box.end.y):
			if Geometry2D.point_is_inside_triangle(Vector2(x, y), Vector2(stakes[0]), Vector2(stakes[1]), Vector2(stakes[2])): cells[Vector2i(x, y)] = true
	return cells.keys()

static func _draw_in(enemy, main) -> bool:
	if not enemy.noticed_player: return false
	var state: Dictionary = enemy.warden
	var aim: Array = state.get("aim", [])
	if not aim.is_empty():
		state.erase("aim")
		state["wait"] = PULL_EVERY
		await _crush(enemy, main, aim)
		return true
	state["wait"] = int(state.get("wait", 2)) - 1
	if state.wait <= 0 and Trial._sees(enemy, main) and Trial._gap(Trial._cell(main, enemy), Trial._cell(main, main.player)) <= PULL_REACH + 1:
		state["aim"] = Trial._around(enemy, main, PULL_REACH)
		_warn(main, "%sが重くなっていく！ 次のターン、しるしの内の者をみな引き寄せて潰す。" % enemy.enemy_name)
		return true
	if Trial._within_reach(enemy, main): return false
	state["rests"] = not state.get("rests", false) # it is too heavy to walk every turn
	return state.rests

static func _crush(enemy, main, aim: Array):
	var epoch = main._floor_epoch
	var at = Trial._cell(main, enemy)
	Trial._say(main, "%sが、周りの者をみな引き寄せた！" % enemy.enemy_name)
	FurnaceHeat.StrikeEffect.strike(main, aim, "vortex", at)
	var caught = _creatures(main, aim, [enemy])
	caught.sort_custom(func(a, b): return Trial._gap(Trial._cell(main, a), at) < Trial._gap(Trial._cell(main, b), at))
	for who in caught:
		for step in PULL:
			if not is_instance_valid(who) or who.hp <= 0 or main._is_rooted(who): break
			var cell = Trial._cell(main, who)
			if Trial._gap(cell, at) <= 1: break
			await TerrainTactics.push(main, who, (at - cell).sign(), 1, enemy, 0)
			if epoch != main._floor_epoch or not is_instance_valid(enemy): return
	for who in caught:
		if is_instance_valid(who) and who.hp > 0 and Trial._gap(Trial._cell(main, who), at) <= 1: who.take_damage(_force(enemy, "crush"), enemy, ["blunt"])

# ------------------------------------------------------- hurt, and when it falls

# What is left of a hit.
static func weigh(enemy, amount: int) -> int:
	return amount * 2 if enemy.enemy_id == Trial.FALLING and int(enemy.warden.get("stuck", 0)) > 0 else amount

static func on_hurt(enemy):
	if enemy.enemy_id == Trial.COMPASS: enemy.warden["turn"] = -int(enemy.warden.get("turn", 1))

static func on_fall(enemy, main):
	match str(enemy.enemy_id):
		Trial.CHART:
			var eaten: Array = enemy.warden.get("eaten", [])
			if eaten.is_empty(): return
			for cell in eaten: main._explored_tiles[cell.x][cell.y] = true
			main._draw_map.call_deferred()
			Trial._say(main, "食べられた地図が、もとの線に戻った。")
		Trial.NAMER:
			var names: Array = enemy.warden.get("names", [])
			if names.is_empty(): return
			main.player._update_skill_ui.call_deferred()
			Trial._say(main, "食べられた名が戻った。%s" % "".join(names.map(func(id): return "「%s」" % SkillDatabase.get_skill_by_id(id).name)))
		Trial.SURVEYOR:
			var at = Trial._cell(main, enemy)
			for x in range(at.x - LEAVES_DRAWN, at.x + LEAVES_DRAWN + 1):
				for y in range(at.y - LEAVES_DRAWN, at.y + LEAVES_DRAWN + 1):
					if main._is_grid_in_bounds(Vector2i(x, y)): main._explored_tiles[x][y] = true
			main._draw_map.call_deferred()
			Trial._say(main, "測り終えた線が残り、まわりの地図に書き足された。")

# ---------------------------------------------------------------- how it looks

# Over its head.
static func mark(enemy) -> String:
	var state: Dictionary = enemy.warden
	match str(enemy.enemy_id):
		Trial.CHART: return "地図を食べた" if state.has("eaten") else ""
		Trial.SHOOTING: return ("目を回している" if int(state.get("dazed", 0)) > 0 else "あと %d" % int(state.left)) if state.has("left") else ""
		Trial.COMPASS: return ("右回り" if int(state.get("turn", 1)) > 0 else "左回り") if state.has("needle") else ""
		Trial.FALLING: return "めり込み %d" % int(state.stuck) if int(state.get("stuck", 0)) > 0 else ""
		Trial.NAMER: return "食べた名 %d" % state.names.size() if state.has("names") else ""
	return ""

# On the ground: threads, stakes and the needle. Nothing of it moves by itself.
static func draw(overlay: Node2D, enemy, main):
	var tint: Color = Trial.KINDS[enemy.enemy_id].color
	var middle = Vector2(16, 16)
	match str(enemy.enemy_id):
		Trial.TWIN:
			var other = twin_of(enemy, main) if enemy.warden.get("lead", false) else null
			if other and enemy.visible and other.visible and not _thread(main, enemy, other).is_empty(): overlay.draw_line(enemy.position + middle, other.position + middle, Color(tint, 0.7), 2)
		Trial.COMPASS:
			if not enemy.visible or not enemy.warden.has("needle"): return
			var way = Vector2(RING[int(enemy.warden.needle)]).normalized()
			var tip = enemy.position + middle + way * 20.0
			overlay.draw_line(enemy.position + middle, tip, Color.BLACK, 6)
			overlay.draw_line(enemy.position + middle, tip, Color("ff5a4a"), 3)
			overlay.draw_colored_polygon(PackedVector2Array([tip + way * 7.0, tip + way.orthogonal() * 5.0, tip - way.orthogonal() * 5.0]), Color("ff5a4a"))
		Trial.SURVEYOR:
			var stakes: Array = enemy.warden.get("stakes", [])
			for i in stakes.size():
				var foot = Vector2(stakes[i]) * 32
				if i > 0 or stakes.size() == STAKES:
					var before = stakes[posmod(i - 1, stakes.size())]
					if Trial._is_seen(main, before) and Trial._is_seen(main, stakes[i]): overlay.draw_line(Vector2(before) * 32 + middle, foot + middle, Color(tint, 0.8), 2)
			for stake in stakes:
				if not Trial._is_seen(main, stake): continue
				var foot = Vector2(stake) * 32
				overlay.draw_rect(Rect2(foot + Vector2(11, 5), Vector2(10, 24)), Color.BLACK)
				overlay.draw_rect(Rect2(foot + Vector2(13, 7), Vector2(6, 20)), Color("d9b36a"))
				overlay.draw_rect(Rect2(foot + Vector2(13, 7), Vector2(6, 5)), Color("ff5a4a"))

# ------------------------------------------------------------------- helpers

static func _force(enemy, what: String) -> int: return maxi(1, roundi(enemy.attack_power * FORCE[what]))

static func _creatures(main, cells: Array, spared: Array) -> Array:
	return main.get_tree().get_nodes_in_group("entities").filter(func(who): return is_instance_valid(who) and not who.is_queued_for_deletion() and not who in spared and who.has_method("take_damage") and "hp" in who and who.hp > 0 and cells.has(Trial._cell(main, who)))

# Friend and foe alike.
static func _hit(enemy, main, cells: Array, what: String, looks: String, elements: Array, spared := []):
	FurnaceHeat.StrikeEffect.strike(main, cells, looks, Trial._cell(main, enemy))
	for who in _creatures(main, cells, [enemy] + spared):
		if is_instance_valid(who) and who.hp > 0: who.take_damage(_force(enemy, what), enemy, elements)

static func _ray(main, from: Vector2i, way: Vector2i) -> Array:
	var cells = []
	for i in range(1, RAY + 1):
		if not main._is_walkable(from + way * i, true): break
		cells.append(from + way * i)
	return cells

# An ordinary blow at whoever is next to it. True when it was you and it hurt.
static func _wounds_player(enemy, main) -> bool:
	enemy.set_meta("bit", false)
	var victim = Trial._within_reach(enemy, main)
	if victim == null: return false
	enemy.set_meta("bit", true)
	var before = main.player.hp
	await main._handle_attack(enemy, victim)
	return victim == main.player and is_instance_valid(enemy) and enemy.hp > 0 and main.player.hp > 0 and main.player.hp < before

# Whether that took its turn, though nothing came of it.
static func _bit(enemy, _main) -> bool: return not is_instance_valid(enemy) or enemy.get_meta("bit", false)

static func _is_open(main, at: Vector2i, way: Vector2i) -> bool:
	return main._is_grid_in_bounds(at + way) and main._is_walkable(at + way, false) and main._astar_grid.can_step(at, at + way)

static func _is_free(main, at: Vector2i, way: Vector2i) -> bool:
	return _is_open(main, at, way) and TerrainTactics.creature_at(main, at + way) == null

static func _step_away(enemy, main):
	var at = Trial._cell(main, enemy)
	var you = Vector2(Trial._cell(main, main.player))
	var ways = RING.filter(func(way): return _is_free(main, at, way))
	ways.shuffle()
	ways.sort_custom(func(a, b): return Vector2(at + a).distance_squared_to(you) > Vector2(at + b).distance_squared_to(you))
	if not ways.is_empty() and Vector2(at + ways[0]).distance_squared_to(you) >= Vector2(at).distance_squared_to(you): await main._try_move_character(enemy, Vector2(ways[0]))

static func _step_to(enemy, main, goal: Vector2i):
	var at = Trial._cell(main, enemy)
	if at == goal or not main._is_grid_in_bounds(goal): return
	var path = main._astar_grid.get_id_path(at, goal, true)
	if path.size() > 1 and _is_free(main, at, path[1] - at): await main._try_move_character(enemy, Vector2(path[1] - at))

# Something is about to come down: whatever you were doing by itself stops.
static func _warn(main, text: String):
	Trial._say(main, text)
	main._is_butchering = false
	main._cancel_active_auto_movement()
