extends RefCounted

# The staffs of fire, ice and thunder. Each makes the spells of its own element
# stronger and changes what they are good for:
#   fire     burns hotter the wiser you are
#   ice      holds a creature a turn longer, and shattering the ice hurts more
#   thunder  leaps a gap of one tile, and never comes back to its caster

const Frost = preload("res://actors/frost.gd")
const Holding = preload("res://actors/holding.gd")

const FIRE = "fire_focus"
const ICE = "ice_focus"
const THUNDER = "thunder_focus"
const ELEMENTS = {FIRE: "fire", ICE: "ice", THUNDER: "electric"}
const FOCUS = 0.5              # of the caster's intelligence, on top of the usual
const BURN = {"duration": 5, "damage": 2, "creeping": true}
const BURN_PER_INT = 5
const ICE_EXTRA_TURNS = 1
const ICE_SHATTER = 2.0
const LEAP = 2

static func has(caster, id: String) -> bool:
	return is_instance_valid(caster) and caster.has_method("_check_equipment_effect") and caster._check_equipment_effect(id)

static func intelligence(caster) -> int:
	if not is_instance_valid(caster): return 0
	if caster.has_method("get_total_intelligence"): return caster.get_total_intelligence()
	return int(caster.intelligence) if "intelligence" in caster else 0

# What the caster adds to a spell: the mind, more of it with a staff of the
# spell's element, and one for every level gained. Weapons keep pace with the
# foes' growing health through better finds (FoeStrength); spells do so by this.
static func power(caster, skill: Dictionary) -> int:
	var mind = intelligence(caster)
	var practice = maxi(0, int(caster.level) - 1) if is_instance_valid(caster) and "level" in caster else 0
	for id in ELEMENTS:
		if ELEMENTS[id] in skill.get("elements", []) and has(caster, id): return mind + int(mind * FOCUS) + practice
	return mind + practice

# ---------------------------------------------------------------- fire

static func burn(caster) -> Dictionary:
	var fire = BURN.duplicate()
	if has(caster, FIRE): fire.damage += int(intelligence(caster) / BURN_PER_INT)
	return fire

# ---------------------------------------------------------------- ice

# A spell of ice has struck; it takes hold only now and then.
static func freeze(caster, target) -> bool:
	if Frost.open_to(target) and not Holding.takes():
		Frost.missed(target)
		return false
	if has(caster, ICE): return Frost.freeze(target, Frost.TURNS + ICE_EXTRA_TURNS, ICE_SHATTER)
	return Frost.freeze(target)

# ---------------------------------------------------------------- thunder

# How many tiles a bolt of this caster's leaps from one body to the next.
static func leap(caster) -> int: return LEAP if has(caster, THUNDER) else 1

# Whether it may leap from one tile to another; a gap must be free of walls.
static func leaps(main, caster, from: Vector2i, to: Vector2i, target) -> bool:
	var gap = maxi(absi(to.x - from.x), absi(to.y - from.y))
	if gap < 1 or gap > leap(caster): return false
	if target == caster and has(caster, THUNDER): return false
	if gap == 1: return true
	return target != main.player and not target.is_in_group("allies") and not ("is_npc" in target and target.is_npc) and main._has_line_of_sight(from, to)
