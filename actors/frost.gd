extends RefCounted

# Creatures caught in ice by the player's spells. A frozen one loses its turns
# until the ice melts, or until a blow other than ice shatters it: that blow
# lands harder, but sets it free. Out of the ice it cannot be frozen again for
# a while, so nothing can be held still forever.

const TerrainTactics = preload("res://world/terrain_tactics.gd")

const ID = "frozen"
const WARD = "thawed"
const TURNS = 2
const WARD_TURNS = 4
const SHATTER = 1.5
const COLOR = Color(0.62, 0.9, 1.0)

# The keepers of the seals, the furnace's guardian, and whatever is at home in the cold.
static func resists(target) -> bool:
	return TerrainTactics.is_key_enemy(target) or ("resistances" in target and "ice" in target.resistances)

# Whether the ice could take hold of it now at all.
static func open_to(target) -> bool:
	return is_instance_valid(target) and not target.is_queued_for_deletion() and not target.is_in_group("player") and "status_effects" in target and target.hp > 0 \
		and not resists(target) and not target.status_effects.has(ID) and not target.status_effects.has(WARD)

# A cold blow that did not take hold. It still puts out a fire.
static func missed(target):
	target.remove_effect("burn")
	_log(target, "%s は凍りつくのを免れた。" % target.enemy_name, Color.GRAY)

# turns: how many it is to lose. True if the ice took hold.
static func freeze(target, turns: int = TURNS, shatter: float = SHATTER) -> bool:
	if not is_instance_valid(target) or target.is_queued_for_deletion() or target.is_in_group("player"): return false
	if not ("status_effects" in target) or not target.has_method("add_effect") or target.hp <= 0: return false
	if target.status_effects.has(ID): return false
	if resists(target):
		_log(target, "%s は凍りつかない。" % target.enemy_name, Color.GRAY)
		return false
	if target.status_effects.has(WARD):
		_log(target, "%s は氷から出たばかりで、まだ凍らない。" % target.enemy_name, Color.GRAY)
		return false
	target.remove_effect("burn")
	# A creature's effects tick before it acts: three ticks cost two turns.
	target.add_effect(ID, turns + 1, {"shatter": shatter})
	_log(target, "%s は凍りついた！ %dターン動けない。" % [target.enemy_name, turns], COLOR)
	return true

# What a blow on a frozen creature comes to. Poison and the like leave the ice whole.
static func on_struck(target, amount: int, attacker, elements: Array) -> int:
	if not target.status_effects.has(ID) or not is_instance_valid(attacker) or "ice" in elements: return amount
	var shatter = float(target.status_effects[ID].get("shatter", SHATTER))
	thaw(target)
	var harder = ceili(amount * shatter)
	_log(target, "氷が砕けた！ 威力%s倍 (%d)" % [String.num(shatter, 1).trim_suffix(".0"), harder], COLOR)
	return harder

static func thaw(target):
	target.remove_effect(ID)
	target.add_effect(WARD, WARD_TURNS)

static func _log(target, message: String, color: Color):
	var log_ui = target.get_node_or_null("/root/LogUI") if target.is_inside_tree() else null
	if log_ui: log_ui.add_log(message, color)
