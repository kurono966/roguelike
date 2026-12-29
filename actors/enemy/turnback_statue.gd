extends RefCounted

# 見返り地蔵: a stone figure that only moves while you are not looking at it.
#
# Looking at it means it is in your sight and not at your back, going by the way
# your last step, blow, shot or shove went (player.gaze; waiting looks all
# round). Unwatched it covers two tiles a turn, or strikes if it is already
# next to you. Whoever walks away from it gets both in one turn: a tile and a
# blow. Alone it is harmless as long as you face it; the trouble starts when
# something else needs your attention, or when you want to leave.

const ID = "turnback_statue"
const STRIDE = 2
const QUIET_TURNS = 8 # between two lines in the log about the same statue
const AROUND = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]

static func is_watched(enemy, main) -> bool:
	var player = main.player
	if not is_instance_valid(player) or player.has_status_effect("sleep") or player.asleep != "": return false
	if not main._can_player_recognize_entity(enemy): return false
	var offset: Vector2i = _cell(main, enemy) - _cell(main, player)
	# Behind = the quarter at your back, so you can edge away from it sideways.
	var ahead = player.gaze.x * offset.x + player.gaze.y * offset.y
	var aside = absi(player.gaze.x * offset.y - player.gaze.y * offset.x)
	return ahead >= 0 or -ahead < aside

# Its whole turn; the ordinary monster behaviour never applies to it.
static func act(enemy, main):
	if is_watched(enemy, main) or not enemy.noticed_player:
		enemy.eyes_open = false
		return
	var epoch = main._floor_epoch
	var was_open = enemy.eyes_open
	enemy.eyes_open = true
	for step in STRIDE:
		var victim = _within_reach(enemy, main)
		if victim:
			if step == 0: await main._handle_attack(enemy, victim)
			elif victim == main.player and is_fleeing(enemy, main):
				_say_once(enemy, main, "pounced", "逃げる背中に、%s が追いすがった！" % enemy.enemy_name)
				await main._handle_attack(enemy, victim)
			break # one blow at most; to anyone else, getting there was the turn
		if not await _stride(enemy, main): break
		if epoch != main._floor_epoch or not is_instance_valid(enemy) or enemy.hp <= 0: return
		if is_watched(enemy, main): # it came round a corner into your view
			enemy.eyes_open = false
			break
	if epoch != main._floor_epoch or not is_instance_valid(enemy): return
	if main.visibility_manager: main.visibility_manager.update_single_entity_visibility(enemy)
	if enemy.eyes_open and not was_open: _announce(enemy, main)

# You have just taken a step, and it led away from the statue.
static func is_fleeing(enemy, main) -> bool:
	var player = main.player
	if not is_instance_valid(player) or player.last_action_id != "move": return false
	var offset: Vector2i = _cell(main, enemy) - _cell(main, player)
	return player.gaze.x * offset.x + player.gaze.y * offset.y < 0

static func _within_reach(enemy, main):
	var victim = main.turn_manager._get_closest_hostile(enemy)
	if not is_instance_valid(victim): return null
	var offset: Vector2i = _cell(main, victim) - _cell(main, enemy)
	return victim if maxi(absi(offset.x), absi(offset.y)) <= 1 else null

static func _stride(enemy, main) -> bool:
	var from = _cell(main, enemy)
	var goal = _cell(main, main.player)
	if not main._astar_grid.region.has_point(goal) or not main._astar_grid.region.has_point(from): return false
	var path = main._astar_grid.get_id_path(from, goal)
	if path.size() > 1 and await main._try_move_character(enemy, Vector2(path[1] - from)): return true
	if path.size() <= 1: return false
	# Something stands in the way: any other tile that brings it closer.
	var others = AROUND.filter(func(d): return d != path[1] - from and Vector2(from + d).distance_to(Vector2(goal)) < Vector2(from).distance_to(Vector2(goal)))
	others.sort_custom(func(a, b): return (from + a - goal).length_squared() < (from + b - goal).length_squared())
	for d in others:
		if await main._try_move_character(enemy, Vector2(d)): return true
	return false

static func _announce(enemy, main):
	var seen = main._can_player_recognize_entity(enemy)
	if not seen and Vector2(_cell(main, enemy)).distance_to(Vector2(_cell(main, main.player))) > 10.0: return
	_say_once(enemy, main, "announced", "背を向けた隙に、%s が動いた！" % enemy.enemy_name if seen else "どこかで、石のこすれる音がした……。")

# The same line about the same statue only every so often.
static func _say_once(enemy, main, about: String, text: String):
	if main._turn_count - int(enemy.get_meta(about, -QUIET_TURNS)) < QUIET_TURNS: return
	enemy.set_meta(about, main._turn_count)
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, Color(0.95, 0.55, 0.4))

static func describe(enemy) -> String:
	return "見ている間は動かない。背を向けると2マスずつ近づき、隣なら殴る。歩いて逃げる相手には、1マス詰めてそのまま殴りかかる" + ("\n今は目を開いている" if enemy.eyes_open else "")

static func _cell(main, node) -> Vector2i:
	return main.tile_map.local_to_map(node.position)
