extends RefCounted

# 敵の地力: what a foe has on top of its kind's own numbers, by where and when
# it is met. A character's blows grow about fourfold between the first floor
# and the last while the kinds' numbers stand still, so without this nearly
# everything falls to one blow and scratches back for 1.
#
#   stage = the floor + PER_CORE for every seal core held + PER_LOOP for every
#           journey this hero has finished before
#
# It is added, not multiplied: the small fry gains the most, and what is already
# fearsome (ease) hardly anything. Only fresh foes get it, once, before the
# furnace's heat (FurnaceHeat.warm); it is kept with them like their other
# numbers. The keepers of the seals and of the furnace have their own.

const PER_CORE := 2.0
const PER_LOOP := 6.0
const HP := 9.0
const HP_PER_STAGE := 3.0
const ATTACK := 2.0
const ATTACK_PER_STAGE := 0.4
# From this stage on blows grow faster: some of the domains hold little but small
# fry, and they may well be the last one gets to.
const LATE := 5.0
const ATTACK_LATE := 0.25
# The beginner dungeon starts from nothing and rises gently, floor by floor.
const BEGINNER_HP := 5.0
const BEGINNER_ATTACK := 1.0
const BEGINNER_BRANCH := 10

# From where on a kind counts as strong already, over how much more of it the
# addition shrinks, and the least that is left of it.
const SOLID_HP := 20.0
const HP_FADES_OVER := 60.0
const FIERCE_ATTACK := 6.0
const ATTACK_FADES_OVER := 14.0
const LEAST := 0.25
# Archers and casters: what they send lands in full however thick the armour,
# and they stay frail, to be reached and felled quickly.
const BY_CRAFT := 0.35
const HP_BY_CRAFT := 0.6
# An arrow finds its mark before anyone can strike back, so whoever draws a bow
# begins with little and grows into the rest with the depths.
const DRAWS_A_BOW := ["skeleton_archer"]
const DREW_ONCE := 10 # their attack in journeys saved while they began with nearly all of it

# Armour takes its full worth off a blow up to this share of it. More of it always
# takes off more, but at a slower pace, so that a blow does not drop to next to
# nothing the moment armour catches up with it (nor stop at the same number for
# everyone). It comes on gradually and is there in full from stage SETTLED on.
const FULL_WORTH := 0.4
const BEYOND := 0.7
const SETTLED := 8.0

const APART := ["furnace_guardian", "warden_sprout", "ash_heap"]

static var on := true # tests of other things turn it off to count with plain numbers

# How far on the journey is where the player stands; 0 where nothing is added.
static func stage(main) -> float:
	if main == null or main.campaign == null: return 0.0
	if main._current_branch == BEGINNER_BRANCH and main.current_floor > 0: return 0.0
	return main.current_floor + PER_CORE * main.campaign.cores.size() + PER_LOOP * main.campaign.heat.loop

# What a foe of these numbers gains there: [HP, attack].
static func gain(main, hp: int, attack: int, penetration := 0.0, has_craft := false, draws_a_bow := false) -> Array:
	if main == null: return [0, 0]
	var at = stage(main)
	var more_hp = HP + HP_PER_STAGE * at
	var more_attack = ATTACK + ATTACK_PER_STAGE * at + ATTACK_LATE * maxf(0.0, at - LATE)
	if at <= 0.0:
		var floors = main.current_floor - 1 if main._current_branch == BEGINNER_BRANCH else 0
		more_hp = BEGINNER_HP * maxi(0, floors)
		more_attack = BEGINNER_ATTACK * maxi(0, floors)
	# What goes through armour hurts in full, so less of it is needed.
	var share = 1.0 if draws_a_bow else (BY_CRAFT if has_craft else 1.0 - penetration * 0.8)
	if has_craft: more_hp *= HP_BY_CRAFT
	return [roundi(more_hp * _ease(hp, SOLID_HP, HP_FADES_OVER)),
		roundi(more_attack * _ease(attack, FIERCE_ATTACK, ATTACK_FADES_OVER) * share)]

static func _ease(value: float, from: float, over: float) -> float:
	return clampf(1.0 - (value - from) / over, LEAST, 1.0)

# What is left of a blow of theirs to the player, `share` being what no armour stops.
static func through_armour(blow: int, armour: int, share: float, at: float) -> int:
	var plain = maxi(maxi(1, ceili(blow * share - 0.001)), blow - armour)
	if not on or blow <= 0 or at <= 0.0: return plain
	var worth = float(armour) / blow
	if worth <= FULL_WORTH: return plain
	var eased = blow * (1.0 - FULL_WORTH) / (1.0 + (worth - FULL_WORTH) * BEYOND)
	return maxi(plain, roundi(lerpf(plain, eased, minf(1.0, at / SETTLED))))

# One kept from those days, at the strength such a one has here today.
static func ease_old_bow(enemy, main):
	if not on or not enemy.enemy_id in DRAWS_A_BOW: return
	var kind = EnemyDatabase.get_enemy_def(enemy.enemy_id)
	var then = DREW_ONCE + gain(main, int(kind.hp), DREW_ONCE, 0.0, true)[1]
	var now = int(kind.atk) + gain(main, int(kind.hp), int(kind.atk), 0.0, true, true)[1]
	if now < then: enemy.attack_power = maxi(1, roundi(enemy.attack_power * float(now) / then))

static func give(enemy, main):
	if not on or enemy.attack_power <= 0 or enemy.enemy_id in APART or enemy.enemy_id.begins_with("seal_warden_"): return
	var more = gain(main, enemy.max_hp, enemy.attack_power, enemy.penetration_rate, enemy.skill_id != "", enemy.enemy_id in DRAWS_A_BOW)
	enemy.max_hp += more[0]
	enemy.hp = enemy.max_hp
	enemy.attack_power += more[1]
