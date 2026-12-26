extends RefCounted

# 深手: the part of a melee blow that went through the player's armour. Time
# and rest do not close it, nor does magic; medicine and the like do, and they
# see to it before anything else.
#
# `player.deep_wound` is what has been taken and not yet mended. Read it with
# now(): with max HP lowered by a change of gear, less than that shows.

# A deep wound takes at most this share of max HP, so that rest always brings
# back the remainder and nobody without medicine is stuck near death.
const LIMIT := 0.4
const COLOR := Color(0.86, 0.5, 0.66)

# What of a blow got through in spite of the armour: the share no armour stops,
# or whatever the attacker's penetration let by, if that is more.
static func pierced(damage: int, armour: int, armour_left: int, least: int) -> int:
	return maxi(least, maxi(0, damage - armour_left) - maxi(0, damage - armour))

static func now(player) -> int:
	return clampi(player.deep_wound, 0, maxi(0, player.max_hp - player.hp)) if "deep_wound" in player else 0

# As far as HP comes back by itself.
static func ceiling(player) -> int: return player.max_hp - now(player)

static func deepen(player, amount: int):
	if amount <= 0: return
	player.deep_wound = maxi(player.deep_wound, mini(player.deep_wound + amount, int(player.max_hp * LIMIT)))
	player.deep_wound_told = false

static func mend(player, amount: int):
	var before = now(player)
	player.deep_wound = maxi(0, player.deep_wound - maxi(0, amount))
	if before <= 0: return
	var left = now(player)
	_log(player, "深手が%d癒えた。" % (before - left) + ("（残り%d）" % left if left > 0 else ""), Color(0.6, 1.0, 0.7))

# Said once each time recovery comes to a halt.
static func tell(player):
	if player.deep_wound_told or now(player) <= 0: return
	player.deep_wound_told = true
	_log(player, "残りの%dは深手だ。休んでも治らない。霊薬や薬草、焚き火や祠で治そう。" % now(player), COLOR)

static func _log(player, text: String, color: Color):
	var log_ui = player.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, color)
