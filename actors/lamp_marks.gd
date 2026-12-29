extends RefCounted

# What the light of a star lamp leaves on a foe for some turns, kept among its
# status effects (see world/star_lamps.gd).
#
#   WEIGHED    too heavy to fly, to leap, to charge or to start back
#   FORGETFUL  does not know the player, even when it looks at them

const WEIGHED := "weighed"
const FORGETFUL := "forgetful"

static func is_weighed(who) -> bool: return _bears(who, WEIGHED)
static func forgets(who) -> bool: return _bears(who, FORGETFUL)

static func _bears(who, mark: String) -> bool:
	return is_instance_valid(who) and "status_effects" in who and who.status_effects.has(mark)
