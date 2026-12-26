extends SceneTree

# check() instead of assert(): a failed assert breaks into the debugger and the
# headless run hangs until it is killed, instead of exiting with a failure.
var failures = 0

func check(ok: bool, message: String):
	if not ok:
		failures += 1
		push_error(message)

func _initialize():
	var player = load("res://actors/player.gd").new()
	player.base_known_skills.clear()
	player.strength = 0
	player.dexterity = 0
	player.intelligence = 4
	player.level = 1
	var near = player.get_nearby_skill_unlocks().filter(func(skill): return skill.id == "fireball")
	check(near.size() == 1 and near[0].missing == 5, "Exactly five missing points must be included")
	if near.size() == 1:
		check(near[0].details.has("知力 +4") and near[0].details.has("赤 +1"), "Base and color deficits must both count")
		check(not near[0].level_ready and near[0].required_level == 2, "Level must be displayed separately")
	player.intelligence = 3
	check(not player.get_nearby_skill_unlocks().any(func(skill): return skill.id == "fireball"), "Six missing points must be excluded")
	player.intelligence = 99
	near = player.get_nearby_skill_unlocks().filter(func(skill): return skill.id == "fireball")
	check(near.size() == 1 and near[0].missing == 1, "Excess intellect must not offset missing red")
	player.connector_affinity.red = 1
	near = player.get_nearby_skill_unlocks().filter(func(skill): return skill.id == "fireball")
	check(near.size() == 1 and near[0].missing == 0, "Excess stats must not offset other deficits")
	player.base_known_skills.append("fireball")
	check(not player.get_nearby_skill_unlocks().any(func(skill): return skill.id == "fireball"), "Learned skill must not appear")
	check(player.get_nearby_skill_unlocks_text().contains("必要Lv."), "Required level missing from status text")
	var all_skills = player.get_nearby_skill_unlocks(-1, true)
	check(all_skills.size() == player.SKILL_LEARNING_REQUIREMENTS.size(), "Full list omits natural skills")
	for index in range(1, all_skills.size()):
		check(all_skills[index - 1].missing <= all_skills[index].missing, "Full list not sorted by shortfall")
	player.free()
	print("NEARBY_SKILL_TEST ", "passed" if failures == 0 else "failures=%d" % failures)
	quit(1 if failures else 0)
