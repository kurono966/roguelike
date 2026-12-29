extends RefCounted

# Going far on foot. On the world map (M) one only points at a land; the way
# there is then walked through the country itself, a step and a turn at a time.
# Whatever turns up on it ends the walk, and Shift+M takes it up again. Nobody
# gets from one land to another but over the ground between them.

const W = MapDefinitions.WorldCell
const C = MapDefinitions.CellType
const SIZE = MapDefinitions.MAP_WIDTH # an area is square, and so is the world
const TILE = MapDefinitions.TILE_SIZE
const CLOSED = {W.SEA: "海", W.MOUNTAIN: "山脈"}
const RING = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]

# How a step weighs in a land, next to one on a road: where the ground is bad a
# way round may be the better one.
const BURDEN = {W.ROAD: 1.0, W.VILLAGE: 1.0, W.DUNGEON: 1.0, W.SNOWLAND: 1.4, W.SWAMP: 1.4, W.FROZEN_LAND: 1.8, W.ANOMALY_ZONE: 3.0}
const OPEN_COUNTRY = 1.15
const ICE_WEIGHS = 4.0
const WATER_WEIGHS = 3.0 # for those who can swim

# Out on the road, with no foe in sight, the body counts otherwise: how far off a
# dungeon lies is luck, and must not starve anyone. A land takes about fifty steps.
# The night deepens with every one of them, as with any other turn.
const STEPS_A_TURN = 5       # for hunger and for MP

const BORDER_NEAR = 8        # from here on the land beyond has to be known
const MOST_TRIES = 8         # in one land
const WINDING = 1.1          # no way is quite straight
const PACE = 60.0            # steps a second
const MOST_AT_ONCE = 2.0     # in one frame, where frames are slow
const HERE = SIZE * SIZE * 2 # the two points that are no gates
const THERE = HERE + 1
const PATH = Color("e6c9ff")
const CAMERA = [5.0, 20.0]   # how fast the view follows: as ever, and on a quick walk

var main
var goal = null              # the area one is bound for, until one is there
var walking := false:
	set(on):
		walking = on
		if is_instance_valid(main.camera): main.camera.position_smoothing_speed = CAMERA[int(on)]

var _leg: Array = []         # the tiles still to go in this area, the first one underfoot
var _leg_in := Vector2i(-1, -1)
var _leg_step := Vector2i.ZERO
var _leg_sure := false       # the tile beyond the border has been looked at
var _avoid := {}             # tiles of this land that let nobody pass
var _next := {}              # the ground beyond the border (_inland)
var _tries := 0
var _due := 0.0              # steps there is time for
var _shut := {}              # gates that turned out to be closed
var _known := {}             # foes seen since setting out: each stops the walk once
var _found := ""             # come upon since the last step
var _hunger_then := 0
var _states_then := []
var _ways: AStar2D           # every gate between two areas, joined to the others of its area
var _ways_of := 0
var _shown := {}             # the way to where the cursor is: {to, from, areas, steps}

func _init(main_node): main = main_node

# ------------------------------------------------------- pointing on the map

func is_choosing() -> bool: return main._is_on_world_map and main.target_manager.targeting_travel

func open():
	var tm = main.target_manager
	if goal == main._world_player_pos: goal = null # there already, by hand
	tm.start_look_targeting(main.player.position)
	tm.targeting_travel = true
	if goal != null:
		tm.point_at(goal)
		tm.view_center = tm.get_target_pos_global()
	main._update_tooltip()
	_log("地図を広げた。矢印かマウスで行き先を選び、Enter かクリックで歩き出す。M でしまう。", UiPalette.INFO)

func close():
	main.target_manager.cancel_targeting()
	main._zoom_in_to_local_map()

# A key or a click while the map lies open; true when it was meant for the map.
# Arrows and the mouse's movement go on to the cursor.
func takes(event: InputEvent) -> bool:
	var tm = main.target_manager
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT: close()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			tm.update_cursor_mouse(main.get_global_mouse_position())
			choose(tm.keyboard_target_grid)
		else: return false
		return true
	if event.is_action_pressed("ui_cancel"):
		close()
		return true
	if not event is InputEventKey or not event.pressed or event.is_echo(): return false
	if event.keycode == KEY_M and event.shift_pressed and goal != null: choose(goal)
	elif event.keycode in [KEY_M, KEY_X, KEY_SPACE, KEY_COMMA, KEY_LESS, KEY_PERIOD, KEY_GREATER]: close()
	elif event.keycode in [KEY_ENTER, KEY_KP_ENTER]: choose(tm.keyboard_target_grid)
	elif event.keycode in [KEY_Q, KEY_E, KEY_Z, KEY_G, KEY_B, KEY_C, KEY_D, KEY_R, KEY_V, KEY_F, KEY_P, KEY_S, KEY_TAB]: _log("地図を広げている間は、それはできない。（M で地図をしまう）", Color.GRAY)
	else: return false
	return true

func choose(area: Vector2i):
	if area == main._world_player_pos: return close()
	var why = refusal(area)
	if why != "": return _log(why, UiPalette.ACCENT)
	goal = area
	close()
	if not main._is_on_world_map: set_out()

func refusal(area: Vector2i) -> String:
	var land = main._world_map_data[area.x][area.y]
	if CLOSED.has(land): return "%sへは歩いて行けない。" % CLOSED[land]
	return "そこへ続く道がない。" if way_to(area).is_empty() else ""

# What the map says about the way to where the cursor is.
func tooltip(area: Vector2i) -> String:
	if not is_choosing(): return ""
	var overhead = main.campaign.open_sky.tooltip(area)
	if area == main._world_player_pos: return overhead + "\nいまいる土地。Enter で地図をしまう。"
	var why = refusal(area)
	if why != "": return overhead + "\n" + why
	var steps = roundi(way_to(area).steps * WINDING / 10.0) * 10
	overhead += main.campaign.hordes.on_the_way(way_to(area).areas.slice(0, -1))
	var meal = ceili(float(steps) / (STEPS_A_TURN * main.player.HUNGER_EVERY))
	var tired = ceili(float(steps) / (STEPS_A_TURN * main.player.Drowsiness.EVERY))
	return overhead + "\n歩いて約%d歩%s\n満腹度 約-%d　眠気 約+%d\nEnter で出発%s%s" % [steps, main.campaign.open_sky.tooltip(area, steps), meal, tired, "" if meal < main.player.hunger else "\nいまの満腹度では足りない。食べ物を用意しよう。",
		"" if main.player.drowsiness + tired < main.player.Drowsiness.LIMIT else "\n途中で眠気の限界が来る。どこかで眠ることになる。"]

func name_of(area: Vector2i) -> String:
	if area == main._starting_village_pos: return "見上げの里"
	match main._world_map_data[area.x][area.y]:
		W.VILLAGE: return main._area_names.get(area, "里")
		W.DUNGEON: return "%sの入口" % MapDefinitions.dungeon_name(main.dungeon_at(area))
	return BiomeDefinitions.get_biome_name(main._world_map_data[area.x][area.y])

# The way from land to land, over the map, under the names of the places.
func draw(overlay: Node2D):
	if not is_choosing(): return
	var to: Vector2i = main.target_manager.keyboard_target_grid
	var way = way_to(to)
	if not way.is_empty():
		var line = PackedVector2Array([_middle(main._world_player_pos)])
		for area in way.areas: line.append(_middle(area))
		overlay.draw_polyline(line, Color.BLACK, 9)
		overlay.draw_polyline(line, PATH, 4)
	if goal != null and goal != to: _flag(overlay, goal)

static func _middle(area: Vector2i) -> Vector2: return (Vector2(area) + Vector2(0.5, 0.5)) * TILE

static func _flag(overlay: Node2D, area: Vector2i):
	var foot = _middle(area) + Vector2(-6, 13)
	overlay.draw_line(foot, foot + Vector2(0, -26), Color.BLACK, 6)
	overlay.draw_colored_polygon(PackedVector2Array([foot + Vector2(-2, -30), foot + Vector2(20, -19), foot + Vector2(-2, -9)]), Color.BLACK)
	overlay.draw_line(foot, foot + Vector2(0, -25), PATH, 3)
	overlay.draw_colored_polygon(PackedVector2Array([foot + Vector2(1, -25), foot + Vector2(14, -19), foot + Vector2(1, -13)]), PATH)

# --------------------------------------------------- the way from land to land

func _burden(area: Vector2i) -> float: return BURDEN.get(main._world_map_data[area.x][area.y], OPEN_COUNTRY)

static func _gate(area: Vector2i, step: Vector2i) -> int:
	if step.x < 0 or step.y < 0: return _gate(area + step, -step)
	return (area.x * SIZE + area.y) * 2 + (0 if step.x > 0 else 1)

# The gates lie where Countryside keeps the ground open from area to area.
func _all_ways() -> AStar2D:
	var country = main.countryside()
	var mark = hash([country.key, main._world_map_data])
	if _ways != null and _ways_of == mark: return _ways
	_ways = AStar2D.new()
	_ways_of = mark
	for x in SIZE:
		for y in SIZE:
			var area = Vector2i(x, y)
			if not country.is_passable(area): continue
			for step in [Vector2i.RIGHT, Vector2i.DOWN]:
				if country.is_passable(area + step): _ways.add_point(_gate(area, step), country.gate(area, step), (_burden(area) + _burden(area + step)) / 2.0)
	for x in SIZE:
		for y in SIZE:
			var gates = _gates_of(Vector2i(x, y))
			for i in gates.size():
				for j in i: _ways.connect_points(gates[i], gates[j])
	return _ways

func _gates_of(area: Vector2i) -> Array:
	return RING.map(func(step): return _gate(area, step) if area.x + step.x >= 0 and area.y + step.y >= 0 else -1).filter(func(id): return id >= 0 and _ways.has_point(id))

# A way round a pack is taken if there is one that is not much longer. Returns
# what the gates weighed before.
func _weigh_packs(ways: AStar2D, but_for: Array, by: float) -> Dictionary:
	var before := {}
	for one in main.campaign.hordes.packs:
		if one.at in but_for: continue
		for id in _gates_of(one.at):
			if not before.has(id): before[id] = ways.get_point_weight_scale(id)
			ways.set_point_weight_scale(id, before[id] * by)
	return before

# {areas: those still to come, steps: about how many}; empty if there is no way.
func way_to(area: Vector2i) -> Dictionary:
	var from: Vector2i = main._world_player_pos
	if area == from or not main._is_grid_in_bounds(area) or CLOSED.has(main._world_map_data[area.x][area.y]): return {}
	if _shown.get("to") == area and _shown.get("from") == from and _shown.get("shut") == _shut.size() and _shown.get("packs") == _packs_at() and is_choosing(): return _shown.way
	var ways = _all_ways()
	var at = Vector2(from) * SIZE + (Vector2(SIZE, SIZE) / 2.0 if main._is_on_world_map else Vector2(_cell()))
	ways.add_point(HERE, at)
	ways.add_point(THERE, main.countryside().hub(area))
	for id in _gates_of(from): ways.connect_points(HERE, id)
	for id in _gates_of(area): ways.connect_points(THERE, id)
	for id in _shut: if ways.has_point(id): ways.set_point_disabled(id)
	var shunned = _weigh_packs(ways, [from, area], main.campaign.hordes.AVOIDED)
	var path = ways.get_id_path(HERE, THERE)
	var way := {}
	if path.size() > 2:
		way = {"areas": [], "steps": 0.0}
		var here = from
		var at_last = at
		for i in range(1, path.size()):
			if path[i] != THERE:
				# Where the gates of a land weigh much, the way may touch the one
				# beside it and stay on this side: that is no crossing.
				var next = here
				for step in RING: if _gate(here, step) == path[i]: next = here + step
				if next == here or not (next == area if path[i + 1] == THERE else path[i + 1] in _gates_of(next)): continue
				here = next
				way.areas.append(here)
			var leg = (ways.get_point_position(path[i]) - at_last).abs()
			way.steps += maxf(leg.x, leg.y)
			at_last = ways.get_point_position(path[i])
	for id in shunned: ways.set_point_weight_scale(id, shunned[id])
	for id in _shut: if ways.has_point(id): ways.set_point_disabled(id, false)
	ways.remove_point(HERE)
	ways.remove_point(THERE)
	_shown = {"to": area, "from": from, "shut": _shut.size(), "packs": _packs_at(), "way": way}
	return way

func _packs_at() -> Array: return main.campaign.hordes.packs.map(func(one): return one.at)

# ----------------------------------------------------------------- the walk

func set_out():
	if goal == null: return _log("行き先が決まっていない。M で地図を広げて選ぼう。", Color.GRAY)
	if main.current_floor != 0: return _log("旅の続きは、地上に出てから。", Color.GRAY)
	if main._held_up_by_lava("旅に出られない"): return
	_shut.clear()
	_forget_leg()
	_next = {}
	_tries = 0
	_avoid.clear()
	_found = ""
	_known.clear()
	for foe in main._get_enemies_of_concern(): _known[foe.get_instance_id()] = true
	_hunger_then = _hunger_band()
	_states_then = main.player.status_effects.keys()
	if goal != main._world_player_pos and way_to(goal).is_empty(): return _log("%sへ続く道がない。" % name_of(goal), UiPalette.ACCENT)
	main._record_journey()
	walking = true
	_log("%sへ向かって歩き出した。キーかクリックで止まる。" % name_of(goal), UiPalette.INFO)

# Shift+M
func resume():
	if goal != null and goal == main._world_player_pos and main.current_floor == 0 and _way_through().size() <= 1:
		goal = null
	set_out()

# By a key, a click or whatever else ends walking by oneself.
func pause():
	if not walking: return
	walking = false
	_log("足を止めた。Shift+M で%sへの旅を続ける。" % name_of(goal), UiPalette.TEXT_DIM)

func _stop(why: String):
	walking = false
	main._log_path_stopped("%s（Shift+M で旅を続ける）" % why)

# It grew dark on the way: whether to go on is for the player to say.
func night_falls():
	if walking: _stop("日が暮れて、足を止めた。")

# A pack has been noticed, and said so itself.
func disturbed():
	if walking: _stop("足を止めた。")

func _forget_leg():
	_leg.clear()
	_leg_in = Vector2i(-1, -1)

func _cell() -> Vector2i: return main.tile_map.local_to_map(main.player.position)

# Called every frame while walking and it is the player's turn.
func step(delta: float):
	if main._is_processing_action: return
	_due = minf(_due + delta * PACE, MOST_AT_ONCE)
	while walking and _due >= 1.0 and main._current_game_state == main.TurnPhase.PLAYER_TURN:
		_due -= 1.0
		await _take_step()

func _take_step():
	if main.current_floor != 0 or main._is_on_world_map or main.player.hp <= 0:
		walking = false
		return
	main._is_processing_action = true
	await _one_step()
	main._is_processing_action = false

func _one_step():
	var news = _news()
	if news != "": return _stop(news)
	var at = _cell()
	if _leg_in != main._world_player_pos or _leg.is_empty() or _leg[0] != at or (not _leg_sure and _leg.size() <= BORDER_NEAR):
		if not _plan(): return _stop("%sへの道がふさがっている。" % name_of(goal))
	if _leg.size() <= 1: return _arrive()
	var epoch = main._floor_epoch
	var hp = main.player.hp
	var land = main._world_player_pos
	var next: Vector2i = _leg[1]
	if not await main._try_move_character(main.player, Vector2(next - at)):
		_tries += 1
		_avoid[next] = true
		_forget_leg()
		if _tries > MOST_TRIES: _stop("先へ進めない。")
		return
	if _cell() == next: _leg.pop_front()
	else: # another land, or slid on over ice: not by the same tile again
		_avoid[next] = true
		_forget_leg()
		_due = 0.0 # the next look around comes a frame later
	if main._world_player_pos != land:
		_next = {}
		_tries = 0
		_avoid.clear()
	await main._end_player_turn(epoch)
	if not walking: return
	if main._floor_epoch != epoch or main.player.hp <= 0: walking = false
	elif main.player.hp < hp: _stop("傷を受けて、足を止めた。")

# Whatever one would want to stop for; "" when there is nothing.
func _news() -> String:
	var come = ""
	for foe in main._get_enemies_of_concern():
		if _known.has(foe.get_instance_id()): continue
		_known[foe.get_instance_id()] = true
		come = foe.enemy_name
	if come != "": return "%sが現れて、足を止めた。" % come
	if _found != "": return "%sを見つけて、足を止めた。" % _found
	if _hunger_band() < _hunger_then: return "お腹がすいて、足を止めた。"
	for state in main.player.status_effects:
		if not state in _states_then: return "体の具合が変わって、足を止めた。"
	return ""

# Told by WorldObjectManager when something notable comes into sight.
func come_upon(called: String):
	if walking: _found = called

func _hunger_band() -> int:
	var hunger = main.player.hunger
	return 0 if hunger <= 0 else 1 if hunger <= main.player.HUNGER_CRITICAL_LEVEL else 2 if hunger <= main.player.HUNGER_WARNING_LEVEL else 3

func _arrive():
	walking = false
	var place = name_of(goal)
	goal = null
	var cell = _cell()
	main.announce_area()
	_log("%sに着いた。%s" % [place, "Enter で中へ入る。" if main._is_stairs_cell(main._map_data[cell.x][cell.y]) else ""], UiPalette.GOOD)
	main._record_journey.call_deferred()

# --------------------------------------------- the way through the land around

# Lays the path through this area, to its border or to where the walk ends.
func _plan() -> bool:
	_leg_in = main._world_player_pos
	_leg_sure = true
	if _leg_in == goal:
		_leg = _way_through()
		if _leg.is_empty() and _think_better(): _leg = _way_through()
		if _leg.is_empty() and not main._world_map_data[goal.x][goal.y] in [W.DUNGEON, W.VILLAGE]: _leg = [_cell()] # one is in the land, after all
		return not _leg.is_empty()
	for attempt in RING.size():
		var way = way_to(goal)
		if way.is_empty(): break
		_leg_step = way.areas[0] - _leg_in
		_leg = _way_out(_leg_step)
		if _leg.is_empty() and _think_better(): _leg = _way_out(_leg_step)
		if not _leg.is_empty(): return true
		_shut[_gate(_leg_in, _leg_step)] = true
	_leg = []
	return false

# With no way left: whoever stood on the tiles shunned so far may have gone on.
func _think_better() -> bool:
	if _avoid.is_empty(): return false
	_avoid.clear()
	_tries += 1
	return _tries <= MOST_TRIES

# The ground of this area as one walks it, with the first tiles beyond a border.
func _ground(step: Vector2i) -> AStarGrid2D:
	var grid = AStarGrid2D.new()
	var here = Rect2i(0, 0, SIZE, SIZE)
	var swims: bool = main.player.can_swim
	grid.region = here.merge(Rect2i(step, here.size)) if step != Vector2i.ZERO else here
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ALWAYS # as when walking by hand
	grid.update()
	var open = main._astar_grid_swim if swims else main._astar_grid
	for x in SIZE:
		var column: Array = main._map_data[x]
		for y in SIZE:
			var cell = Vector2i(x, y)
			if open.is_point_solid(cell): grid.set_point_solid(cell)
			elif column[y] == C.ICE: grid.set_point_weight_scale(cell, ICE_WEIGHS)
			elif column[y] == C.WATER: grid.set_point_weight_scale(cell, WATER_WEIGHS)
	for cell in main._frozen_tiles: grid.set_point_weight_scale(cell, ICE_WEIGHS)
	if step != Vector2i.ZERO:
		for x in range(grid.region.position.x, grid.region.end.x):
			for y in range(grid.region.position.y, grid.region.end.y) if not (x >= 0 and x < SIZE) else [-1, SIZE]:
				var cell = Vector2i(x, y)
				if grid.region.has_point(cell) and not main._is_click_path_tile_walkable(cell, swims): grid.set_point_solid(cell)
	for shunned in [_avoid, main._burning_grass, main._poison_gas_tiles, main._hazards]:
		for cell in shunned: if grid.region.has_point(cell): grid.set_point_solid(cell)
	return grid

# Over the border as near to its gate as the ground allows, but not into a corner
# a river or a wood cuts off from the rest of the land there. What lies beyond is
# only asked for close to it; until then it is made ready bit by bit (prepare).
func _way_out(step: Vector2i) -> Array:
	var at = _cell()
	var gate = main.countryside().gate(_leg_in, step) - Vector2(_leg_in) * SIZE
	var to_border = [SIZE - 1 - at.x, SIZE - 1 - at.y, at.x, at.y][RING.find(step)]
	_leg_sure = to_border <= BORDER_NEAR or not main.land_beyond(_leg_in + step).is_empty()
	var grid = _ground(step if _leg_sure else Vector2i.ZERO)
	var along = Vector2i(absi(step.y), absi(step.x))
	var row = Vector2i(SIZE - 1 if step.x > 0 else 0, SIZE - 1 if step.y > 0 else 0) * (Vector2i.ONE - along)
	var spots = range(SIZE)
	var middle = gate.y if step.x != 0 else gate.x
	spots.sort_custom(func(a, b): return absf(a + 0.5 - middle) < absf(b + 0.5 - middle))
	var beyond := {}
	if _leg_sure: beyond = _inland(_leg_in + step)
	var second := [] # where nothing better is to be had
	for spot in spots:
		var inside = row + along * spot
		if grid.is_point_solid(inside) and inside != at: continue
		var target = inside + step if _leg_sure else inside
		if grid.is_point_solid(target) and target != at: continue
		var path = Array(grid.get_id_path(at, target))
		if path.is_empty(): continue
		if beyond.is_empty() or not beyond.grid.get_id_path(target - step * SIZE, beyond.middle).is_empty(): return path
		if second.is_empty(): second = path
	return second

# {grid, middle: a tile of its middle}: the ground of a land one is not in yet.
func _inland(area: Vector2i) -> Dictionary:
	if _next.get("area") == area: return _next
	var map: Array = main._get_overworld_preview_map(area).map_data
	var frozen: Dictionary = main._floor_caches.get("local_overworld_%d_%d" % [area.x, area.y], {}).get("frozen_tiles", {})
	var swims: bool = main.player.can_swim
	var grid = AStarGrid2D.new()
	grid.region = Rect2i(0, 0, SIZE, SIZE)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ALWAYS
	grid.update()
	for x in SIZE:
		var column: Array = map[x]
		for y in SIZE:
			if not MapController._can_path_through(column[y], not frozen.is_empty() and frozen.has(Vector2i(x, y)), swims, false): grid.set_point_solid(Vector2i(x, y))
	_next = {"area": area, "grid": grid, "middle": Vector2i(SIZE, SIZE) / 2}
	for spot in _middle_of(area):
		if grid.is_point_solid(spot): continue
		_next.middle = spot
		break
	return _next

# The tiles around the place where the ways of an area meet, the nearest first.
func _middle_of(area: Vector2i) -> Array:
	var hub = Vector2i(main.countryside().hub(area) - Vector2(area) * SIZE)
	var spots = []
	for x in range(-6, 7):
		for y in range(-6, 7): if main._is_grid_in_bounds(hub + Vector2i(x, y)): spots.append(hub + Vector2i(x, y))
	spots.sort_custom(func(a, b): return (a - hub).length_squared() < (b - hub).length_squared())
	return spots

# To the stairs of a dungeon, else to where the ways of this area meet.
func _way_through() -> Array:
	var at = _cell()
	var grid = _ground(Vector2i.ZERO)
	var spots = []
	if main._world_map_data[main._world_player_pos.x][main._world_player_pos.y] == W.DUNGEON:
		for x in SIZE:
			for y in SIZE:
				if main._is_stairs_cell(main._map_data[x][y]): spots.append(Vector2i(x, y))
	if spots.is_empty(): # and not on ice, where nobody can stop
		spots = _middle_of(main._world_player_pos).filter(func(spot): return main._map_data[spot.x][spot.y] != C.ICE)
	for spot in spots:
		if spot == at: return [at]
		if grid.is_point_solid(spot): continue
		var path = Array(grid.get_id_path(at, spot))
		if not path.is_empty(): return path
	return []

# A little every frame: the land one is walking towards.
func prepare(columns: int):
	if not walking or main.current_floor != 0 or _leg_in == goal or _leg.is_empty(): return
	var next = main._world_player_pos + _leg_step
	if _leg_step != Vector2i.ZERO and main._is_grid_in_bounds(next) and main.land_beyond(next).is_empty(): main.countryside().prepare(next, columns)

func _log(text: String, color: Color):
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, color)
