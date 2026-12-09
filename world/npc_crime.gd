class_name NpcCrime
extends RefCounted

# Killing townsfolk is risky. A killing seen by other residents makes fighters
# attack and everyone else flee in terror. A body left lying around is found
# sooner or later; whoever is standing near it is suspected. Every known
# killing adds to the player's notoriety, which travels from village to
# village: people refuse to join, greet coldly, and at WANTED_AT guards
# attack on sight. Bodies can be buried (B) to hide the evidence, but
# burying takes time, in the open.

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
