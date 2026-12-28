extends RefCounted

# Whatever takes a creature's turns away by striking it: ice, paralysis, webs.
# From the player or from a foe alike, it does its harm at every hit but takes
# hold only about three times in ten, so nobody is kept from acting blow after
# blow. Falling into water, sleep and roots are none of this: they are no blows.

const CHANCE = 0.3

static var chance := CHANCE # tests make it certain, or impossible

# own: what the blow itself promises, if that is less.
static func takes(own := 1.0) -> bool: return randf() < minf(own, chance)

# Keep `target` from acting. `missed` tells how it got away, where that is worth a line.
static func bind(target, duration: int, missed := "") -> bool:
	if not is_instance_valid(target) or target.is_queued_for_deletion() or not target.has_method("apply_effect"): return false
	if "hp" in target and target.hp <= 0: return false
	var on_player = target.is_in_group("player")
	var id = "paralysis" if on_player else "paralyze"
	if not takes():
		if missed != "" and target.is_inside_tree() and not target.status_effects.has(id):
			var log_ui = target.get_node_or_null("/root/LogUI")
			if log_ui: log_ui.add_log("%s は%s。" % ["あなた" if on_player else target.enemy_name, missed], Color.GRAY)
		return false
	target.apply_effect(id, {"duration": duration})
	return true
