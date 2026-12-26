class_name Might
extends RefCounted

# 怪力: a short burst of strength from the 怪力の薬, for the player who drinks
# it or for whoever a thrown one hits. It counts as strength in everything a
# strong arm does (blows, shoves, digging, butchering), but not for learning
# skills or for max HP: growth that lasts comes from levels alone.

const ID = "might"
const TURNS = 20
const STRENGTH = 5
const SHOVE_DISTANCE = 3

# Strength added right now.
static func of(creature) -> int:
	if not is_instance_valid(creature) or not ("status_effects" in creature): return 0
	return int(creature.status_effects.get(ID, {}).get("strength", 0))

# Creatures have no strength of their own; their blows gain what the player's do.
static func attack_of(creature) -> int: return of(creature) * 2

static func shove_distance(creature) -> int: return SHOVE_DISTANCE if of(creature) > 0 else 1

# A second dose starts the count again, it does not add up. The turn spent on
# drinking ticks it down once, hence the extra one.
static func give(creature) -> bool:
	if not is_instance_valid(creature) or not ("status_effects" in creature): return false
	creature.status_effects[ID] = {"duration": TURNS + 1, "strength": STRENGTH}
	return true
