extends RefCounted

# How tired the player is, from 0 to 100. It grows as the turns go by and only
# sleep takes it away (world/slumber.gd, or a night at the inn). From SLEEPY on
# wounds and magic come back at half the pace; from HEAVY on blows go astray as
# well; at the LIMIT one nods off standing, sooner or later.

const EVERY = 6    # turns for each point; out on the road as slowly as hunger
const LIMIT = 100
const HEAVY = 80
const SLEEPY = 60
const MISS = [0.0, 0.0, 0.1, 0.2] # off the chance to hit, by how far it has come
const SLOWER = 2   # times as long until HP and MP come back

const NODS_AFTER = 20 # turns at the LIMIT with no foe about
const NODS_FOR = 10

const COLOR = Color(0.78, 0.74, 0.94)
const WARNING = Color(1.0, 0.66, 0.42)

# 0 awake, 1 sleepy, 2 very sleepy, 3 at the end of one's strength
static func band(player) -> int:
	if not is_instance_valid(player) or not "drowsiness" in player: return 0
	return 3 if player.drowsiness >= LIMIT else 2 if player.drowsiness >= HEAVY else 1 if player.drowsiness >= SLEEPY else 0

static func miss(player) -> float: return MISS[band(player)]

# Whether nothing heals by itself this time.
static func holds_back(player) -> bool: return player.asleep == "" and band(player) > 0

# `counted`: the turn as stomach and mind count it, -1 between the steps on the road.
static func on_turn(player, counted: int):
	if player.asleep != "": return # Slumber sees to it
	if player.has_status_effect("sleep"): return ease_off(player, 1)
	if counted >= 0 and counted % EVERY == 0: tire(player, 1)
	if band(player) == 3: _nod(player)

static func tire(player, amount: int):
	var before = band(player)
	player.drowsiness = mini(LIMIT, player.drowsiness + amount)
	if band(player) == before: return
	match band(player):
		1: _log(player, "眠くなってきた。HPとMPの戻りが遅くなる。（Shift+Q で眠る。寝床ならぐっすり眠れる）", COLOR)
		2: _log(player, "とても眠い。目がかすんで、攻撃が当たりにくい。どこかで眠ろう。", WARNING)
		3: _log(player, "もう目を開けていられない。眠らないと、%dターンほどで立ったまま眠ってしまう。" % NODS_AFTER, WARNING)
	player.nodding = NODS_AFTER
	var main = player.get_parent()
	if main and main.has_method("_cancel_active_auto_movement"): main._cancel_active_auto_movement()

static func ease_off(player, amount: int):
	player.drowsiness = maxi(0, player.drowsiness - amount)
	if player.drowsiness < LIMIT: player.nodding = NODS_AFTER

# Nobody falls asleep with a foe before their eyes.
static func _nod(player):
	var main = player.get_parent()
	if main and main.has_method("_get_enemies_of_concern") and not main._get_enemies_of_concern().is_empty(): return
	player.nodding -= 1
	if player.nodding > 0: return
	player.nodding = NODS_AFTER
	_log(player, "まぶたが落ちて、立ったまま眠り込んだ。", WARNING)
	player.apply_status_effect("sleep", NODS_FOR)

static func _log(player, text: String, color: Color):
	var log_ui = player.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, color)
