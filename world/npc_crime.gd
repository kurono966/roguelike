class_name NpcCrime
extends RefCounted

# Killing townsfolk is risky. A killing seen by other residents makes fighters
# attack and everyone else flee in terror. A body left lying around is found
# sooner or later; whoever is standing near it is suspected. Every known
# killing adds to the player's notoriety, which travels from village to
# village: people refuse to join, greet coldly, and at WANTED_AT guards
# attack on sight. Bodies can be buried (B) to hide the evidence, but
# burying takes time, in the open.
#
# Wronging the village itself is taken like theft: who sees it may turn on the
# player, or lets them off with a warning, and is less patient the next time.
# Setting fire to a house, a fence or a door concerns everybody; breaking or
# carrying off a part of a house, or forcing its lock, those who live there and
# the guards. A fire that creeps to a house later on throws suspicion on the
# player if they are standing near it.

const FIGHTERS = ["guard", "wanderer_swordsman"]
const PERSON_IDS = ["guard", "wanderer_swordsman", "villager", "merchant", "elder", "stray_mage"]
const WANTED_AT = 3          # guards attack on sight from this notoriety
const SUSPECT_RANGE = 6.0    # tiles between the body and the player to be suspected
const RUMOUR_PER_NOTORIETY = 15
const DISTRUST_AT = -30      # trust at or below this: no joining, cold greeting

static func is_person(actor) -> bool:
	if not is_instance_valid(actor) or actor.is_in_group("allies"): return false
	if actor.is_npc or actor.has_meta("townsfolk"): return true
	# A resident who already turned on the player is still a person.
	return actor.is_hostile_to_player_only and str(actor.enemy_id) in PERSON_IDS

static func notoriety(main) -> int:
	return main.player.notoriety if is_instance_valid(main.player) and "notoriety" in main.player else 0

static func _add_notoriety(main, amount: int):
	if is_instance_valid(main.player) and "notoriety" in main.player:
		main.player.notoriety += amount

# Trust is what a resident thinks of the player: their own feeling, lowered
# by the rumours that reached them. Computed, not stored, so reloading a
# village never applies the rumours twice.
static func trust(main, npc) -> int:
	return int(npc.affection) - notoriety(main) * RUMOUR_PER_NOTORIETY

static func _log(main, text: String, color: Color):
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, color)

static func _residents(main, except = null) -> Array:
	var result = []
	for n in main.get_tree().get_nodes_in_group("npcs"):
		if n == except or not is_instance_valid(n) or n.is_queued_for_deletion(): continue
		if not n.is_npc or n.is_in_group("allies") or n.hp <= 0: continue
		result.append(n)
	return result

# Word spreads among everyone still on this map.
static func _spread_word(main, amount: int, except = null):
	for n in _residents(main, except):
		n.affection = clampi(n.affection - amount, -100, 100)

# How one resident reacts to seeing a killing or being sure who did it.
static func _turn_on_player(main, npc, line_fighter: String, line_other: String):
	npc.affection = -100
	if str(npc.enemy_id) in FIGHTERS:
		_log(main, "%s：%s" % [npc.enemy_name, line_fighter], Color(1.0, 0.35, 0.3))
		npc._make_hostile()
	else:
		_log(main, "%s：%s" % [npc.enemy_name, line_other], Color(1.0, 0.6, 0.3))
		npc.fear = maxi(npc.fear, 80)

# Called from the victim's die() when the player struck the last blow.
static func on_person_killed(main, victim, corpse):
	if corpse:
		corpse.person = true
		corpse.murder_turn = main.player.turn_counter if is_instance_valid(main.player) else 0
	var was_neutral = victim.is_npc
	var witnesses = []
	for w in _residents(main, victim):
		if main.turn_manager.can_actor_see(w, victim) or main.turn_manager.can_actor_see(w, main.player):
			witnesses.append(w)
	if witnesses.is_empty():
		_log(main, "（誰にも見られていないようだ……）", Color(0.6, 0.6, 0.65))
		return
	if corpse: corpse.reported = true
	_add_notoriety(main, 2 if was_neutral else 1)
	_log(main, "%s が %s の殺害を目撃した！" % [_names(witnesses), victim.enemy_name], Color(1.0, 0.4, 0.3))
	for w in witnesses:
		_turn_on_player(main, w, "「人殺しめ、逃がさんぞ！」", "「ひ、人殺し……！」")
	_spread_word(main, 25)

# A resident going about their turn. Returns true when they spent it.
static func on_resident_turn(main, npc) -> bool:
	if not is_person(npc) or not npc.is_npc: return false
	if main.corpse_manager and _check_bodies(main, npc): return true
	if str(npc.enemy_id) == "guard" and notoriety(main) >= WANTED_AT \
			and is_instance_valid(main.player) and main.player.hp > 0 \
			and main.turn_manager.can_actor_see(npc, main.player):
		_log(main, "%s：「お尋ね者だ！ 捕らえろ！」" % npc.enemy_name, Color(1.0, 0.35, 0.3))
		npc.affection = -100
		npc._make_hostile()
		return true
	return false

static func _check_bodies(main, npc) -> bool:
	for corpse in main.corpse_manager.corpses:
		if not is_instance_valid(corpse) or not corpse.person or corpse.reported: continue
		if not main.turn_manager.can_actor_see(npc, corpse): continue
		corpse.reported = true
		var player_grid = main.tile_map.local_to_map(main.player.position)
		var near_body = Vector2(player_grid).distance_to(Vector2(corpse.death_grid)) <= SUSPECT_RANGE
		if main.player.hp > 0 and near_body and main.turn_manager.can_actor_see(npc, main.player):
			_add_notoriety(main, 1)
			_log(main, "%s が %s の死体を見つけた。そばにいたあなたが疑われている！" % [npc.enemy_name, corpse.enemy_name], Color(1.0, 0.45, 0.3))
			_turn_on_player(main, npc, "「お前がやったのか！」", "「あ、あなたが……？」")
			_spread_word(main, 20, npc)
		else:
			_log(main, "%s が %s の死体を見つけ、悲鳴を上げた！" % [npc.enemy_name, corpse.enemy_name], Color(1.0, 0.6, 0.3))
			npc.fear = clampi(npc.fear + 30, 0, 100)
			_spread_word(main, 10)
		return true
	return false

static func _names(actors: Array) -> String:
	var names = []
	for a in actors: names.append(a.enemy_name)
	if names.size() > 2: return "%s たち" % names[0]
	return "、".join(names)

# Talking: a resident who distrusts the player says so and will not join.
static func greeting_override(main, npc) -> String:
	if trust(main, npc) > DISTRUST_AT: return ""
	if notoriety(main) >= WANTED_AT: return "「噂の人殺しじゃないか……近寄らないでくれ。」"
	return "「……あんたとは関わりたくない。」"

static func recruit_refusal(main, npc) -> String:
	if trust(main, npc) > DISTRUST_AT: return ""
	if notoriety(main) > 0: return "「人殺しと旅をするつもりはない。」"
	return "「あんたは信用できない。」"


# ---------------------------------------------------------------- wronging the village

const C = MapDefinitions.CellType
const HOUSE = [C.WOOD_WALL, C.DOOR_CLOSED, C.DOOR_OPEN, C.DOOR_LOCKED, C.PLANK_FLOOR, C.FURNITURE] # what is somebody's, once it burns
const ARSON_ANGER = 0.3      # on top of what the same people think of theft
const GUARD_PATIENCE = 0.5   # with what is broken or forced at somebody else's
const BED_PATIENCE = 0.2     # with a stranger in one's own bed
const TOLD_FOR = 30          # turns for which one fire is one matter
const FIRE_COLOR = Color(1.0, 0.45, 0.25)

# Something of the village has caught fire, and it is the player's doing.
# `crept`: it was handed on by a fire of theirs, and not lit just now.
static func on_fire(main, cell: Vector2i, what: String, crept: bool):
	if main.campaign == null or not main.campaign.works.in_village() or not main._map_data[cell.x][cell.y] in HOUSE: return
	if not is_instance_valid(main.player) or main.player.hp <= 0: return
	_smoke_out(main, cell)
	if crept:
		_suspect(main, cell)
		return
	var now = main.player.turn_counter
	if int(main.get_meta("arson_turn", -1)) == now: return # the same blaze
	main.set_meta("arson_turn", now)
	var witnesses = _who_sees(main)
	if witnesses.is_empty():
		_log(main, "（火をつけたところは、誰にも見られていないようだ……）", Color(0.6, 0.6, 0.65))
		return
	_log(main, "%s に%sへ火を放つところを見られた！" % [_names(witnesses), what], FIRE_COLOR)
	var excused = _in_a_fight(main)
	var cried = false
	for npc in witnesses:
		npc.set_meta("arson_told", now)
		if excused:
			npc.affection = clampi(npc.affection - 10, -100, 100)
			continue
		if _concerns(npc, cell):
			_be_angry(main, npc, ARSON_ANGER, 40, "「火つけだ！ 捕まえろ！」", "「なんてことを……！ 次は許さないぞ！」")
			continue
		npc.affection = clampi(npc.affection - 40, -100, 100)
		npc.fear = clampi(npc.fear + 40, 0, 100)
		if not cried: _log(main, "%s：「ひ、火をつけた……！」" % npc.enemy_name, FIRE_COLOR)
		cried = true
	if excused: _log(main, "魔物との戦いのさなかのことと、大目に見てくれたようだ。", Color(0.75, 0.75, 0.7))
	else: for npc in _residents(main): if not npc in witnesses: npc.affection = clampi(npc.affection - 20, -100, 100)

# Part of somebody's house is broken, carried off or forced: "%sを壊す" and the like.
static func on_house_harmed(main, cell: Vector2i, deed: String):
	if main.campaign == null or not main.campaign.works.in_village() or not is_instance_valid(main.player): return
	var at_home = _residents(main).filter(func(npc): return _lives_at(npc, cell))
	if at_home.is_empty() and not main._map_data[cell.x][cell.y] in HOUSE: return # nobody's
	var witnesses = _who_sees(main).filter(func(npc): return npc in at_home or str(npc.enemy_id) == "guard")
	if witnesses.is_empty(): return
	_log(main, "%s に%sところを見られた！" % [_names(witnesses), deed], Color(1.0, 0.55, 0.3))
	for npc in witnesses:
		_be_angry(main, npc, 0.0 if npc in at_home else -GUARD_PATIENCE, 20, "「うちに何をする！」" if npc in at_home else "「そこまでだ！」", "「おい、何をしている。やめろ！」")

# Found asleep in a bed nobody had lent them (Slumber).
static func on_intruder(main, npc, bed: Vector2i):
	if not npc.is_npc or npc.hp <= 0 or _in_a_fight(main): return
	var at_home = _lives_at(npc, bed)
	_be_angry(main, npc, -BED_PATIENCE if at_home else -GUARD_PATIENCE, 15, "「人の寝床で何をしてる！ ただじゃおかないぞ！」" if at_home else "「人の家に忍び込んだな！ おとなしくしろ！」", "「勝手に寝るな！ 出ていってくれ。次は許さないぞ！」" if at_home else "「ここはあんたの家じゃないだろう。次は見逃さないぞ！」")

# Hurt by the player's fire, gas or the like, without a blow being struck.
static func on_harmed(main, npc, elements: Array):
	if not is_person(npc) or not npc.is_npc or npc.hp <= 0 or not main.turn_manager.can_actor_see(npc, main.player): return
	var now = main.player.turn_counter
	if now - int(npc.get_meta("harm_told", -TOLD_FOR)) < 5: return
	npc.set_meta("harm_told", now)
	npc.affection = clampi(npc.affection - 30, -100, 100)
	npc.fear = clampi(npc.fear + 15, 0, 100)
	_log(main, "%s：%s" % [npc.enemy_name, "「熱い！ あんたの仕業か！」" if "fire" in elements else "「な、何をするんだ！」"], FIRE_COLOR)
	if npc.affection <= -50: npc._make_hostile()

static func _lives_at(npc, cell: Vector2i) -> bool: return "home_rect" in npc and npc.home_rect.has_point(cell)
static func is_houses_or_guard(npc, cell: Vector2i) -> bool: return _lives_at(npc, cell) or str(npc.enemy_id) == "guard"
static func _concerns(npc, cell: Vector2i) -> bool: return _lives_at(npc, cell) or str(npc.enemy_id) in FIGHTERS
static func _who_sees(main) -> Array: return _residents(main).filter(func(npc): return main.turn_manager.can_actor_see(npc, main.player))

# The same measure as for theft (VillageLife.on_item_taken), and the same memory.
static func _be_angry(main, npc, more: float, trust_lost: int, war_cry: String, warning: String):
	var seen = int(npc.get_meta("thefts_seen", 0)) + 1
	npc.set_meta("thefts_seen", seen)
	npc.affection = clampi(npc.affection - trust_lost, -100, 100)
	if randf() < clampf(float(npc.theft_anger) + more + VillageLife.REPEAT_ANGER * (seen - 1), 0.0, 1.0):
		npc.affection = mini(npc.affection, -50)
		_log(main, "%s：%s" % [npc.enemy_name, war_cry], Color(1.0, 0.35, 0.3))
		npc._make_hostile()
	else: _log(main, "%s：%s" % [npc.enemy_name, warning], Color(1.0, 0.65, 0.25))

# With monsters about, fire is excused.
static func _in_a_fight(main) -> bool:
	for foe in main.get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(foe) and not foe.is_queued_for_deletion() and foe.hp > 0 and foe.visible and not foe.has_meta("townsfolk"): return true
	return false

# Nobody sleeps on while their own house is burning.
static func _smoke_out(main, cell: Vector2i):
	for npc in _residents(main):
		if not _lives_at(npc, cell) or not main.campaign.open_sky.is_abed(npc): continue
		main.campaign.open_sky.wake(npc)
		_log(main, "煙に気づいて、%sが目を覚ました！" % npc.enemy_name, FIRE_COLOR)

static func _suspect(main, cell: Vector2i):
	var here: Vector2i = main.tile_map.local_to_map(main.player.position)
	if Vector2(here).distance_to(Vector2(cell)) > SUSPECT_RANGE: return
	var now = main.player.turn_counter
	var wary = _who_sees(main).filter(func(npc): return now - int(npc.get_meta("arson_told", -TOLD_FOR)) >= TOLD_FOR and main._has_line_of_sight(main.tile_map.local_to_map(npc.position), cell))
	if wary.is_empty(): return
	for npc in wary:
		npc.set_meta("arson_told", now)
		npc.affection = clampi(npc.affection - 25, -100, 100)
		npc.fear = clampi(npc.fear + 20, 0, 100)
	_log(main, "%s が火の手に気づいた。そばにいたあなたが疑われている！" % _names(wary), FIRE_COLOR)
	for npc in wary: if npc.affection <= -50 and str(npc.enemy_id) in FIGHTERS: npc._make_hostile()
