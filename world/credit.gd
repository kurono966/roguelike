extends RefCounted

# Whose doing it is when something is hurt without being struck: by fire, gas,
# poison, acid, a current or a fall. Only what the player had a hand in counts
# as their kill (enemy.die).
#
# While the player acts, whatever comes of it is theirs. While the world takes
# its turn it is nobody's, unless it came of something the player began: fires,
# clouds, puddles and lasting effects carry MARK for that, and pass it on.

const MARK = "by_player"

# From the end of the player's action until they may act again. Kept as the
# floor's epoch, so that a turn cut short by leaving the floor ends by itself.
static func begin_world_turn(main): main._world_turn_epoch = main._floor_epoch
static func end_world_turn(main): main._world_turn_epoch = -1

static func is_players(main) -> bool:
	return main != null and "_world_turn_epoch" in main and main._world_turn_epoch != main._floor_epoch

# What follows, until give_back(), comes of something that is (not) the player's.
static func lend(main, players: bool) -> int:
	if main == null or not "_world_turn_epoch" in main: return -1
	var before = main._world_turn_epoch
	main._world_turn_epoch = -1 if players else main._floor_epoch
	return before

static func give_back(main, before: int):
	if main != null and "_world_turn_epoch" in main: main._world_turn_epoch = before

# Marks a fire, cloud, puddle or effect that has just come about.
static func mark(main, thing: Dictionary) -> Dictionary:
	if is_players(main): thing[MARK] = true
	return thing

static func is_marked(thing: Dictionary) -> bool: return bool(thing.get(MARK, false))

# Whether a blow is the player's: their own, their shadow's, or without a striker their doing.
static func strikes(main, attacker) -> bool:
	if attacker == null: return is_players(main)
	if attacker is ShadowClone: attacker = attacker.source
	return is_instance_valid(attacker) and attacker.is_in_group("player")
