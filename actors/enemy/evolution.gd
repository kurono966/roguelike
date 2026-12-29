extends RefCounted

# 進化: a foe that eats its fill of the dead, or that kills a person, turns into
# something worse before the player's eyes or behind their back. Beasts and
# spirits do it by eating, those who bear arms by killing: one way to a kind.
#
# Eating takes EATING_TURNS turns in all. Whoever is at it hardly looks up, and
# stops as soon as it is struck or notices somebody; what it has eaten stays with
# it. What becomes of it is the same creature: its wounds, its title and the
# strength it has from the place stay, and it grows by as much as the two kinds
# differ there, within bounds, so that no floor meets what it cannot fight.
#
# While one that has grown by eating is about, the others keep off the dead: one
# at a time, or the floors would fill up with them.
#
# enemy.growth is {} for one nothing has happened to, else some of
#   fed (turns eaten), eating, from (the kinds it was before), at (where it
#   changed unseen, marked on the small map until the player has had a look).

const FoeStrength = preload("res://actors/enemy/foe_strength.gd")
const FurnaceHeat = preload("res://world/furnace_heat.gd")
const Epithets = preload("res://actors/enemy/epithets.gd")
const NpcCrime = preload("res://world/npc_crime.gd")
const C = MapDefinitions.CellType

const EATING_TURNS = 30
const SMELL = 6          # tiles from which the dead draw them
const ABSORBED = 4.0     # how far one sees over its meal
const HEARD = 20         # tiles from which the player hears one at it

const BY_EATING = {
	"zakomushi": "giant_mantis", "forest_zakomushi": "giant_mantis", "leaf_slime": "slime_giant",
	"baby_jellyfish": "kuragen", "kuragen": "kuragen_giant", "hitodama": "shadow",
	"bat": "blood_bat", "spider": "widow_spider", "water_snake": "great_snake", "ember_lizard": "ember_drake",
}
const BY_KILLING = {
	"goblin": "orc", "orc": "red_orc", "skeleton": "armored_skeleton", "gravekeeper": "grim_reaper", "shadow": "grim_reaper",
}
# Those nobody meets but by evolution.
const FORMS = {
	"blood_bat": {"name": "吸血コウモリ", "hp": 26, "atk": 7, "def": 1, "color": Color(0.86, 0.24, 0.40), "swim": true, "fly": true, "penetration": 0.4, "loot": {"scroll_teleport": 0.15}, "butcher_part": "bat_ear", "exp": 9, "weak": ["ice", "electric"]},
	"widow_spider": {"name": "女郎蜘蛛", "hp": 48, "atk": 8, "def": 4, "color": Color(0.90, 0.72, 0.24), "skill": "web_shot", "range": 5, "cooldown": 7, "on_hit": {"poison": {"chance": 0.4, "duration": 4, "damage": 1}}, "penetration": 0.2, "butcher_part": "spider_leg", "exp": 32, "weak": ["fire"]},
	"great_snake": {"name": "大水蛇", "hp": 55, "atk": 11, "def": 4, "color": Color(0.24, 0.62, 0.74), "swim": true, "on_hit": {"poison": {"chance": 0.5, "duration": 5, "damage": 2}}, "loot": {"potion": 0.3}, "exp": 26, "weak": ["electric"], "resist": ["water"]},
	"ember_drake": {"name": "火吹き竜", "hp": 45, "atk": 9, "def": 5, "color": Color(1.0, 0.46, 0.16), "skill": "fireball", "range": 4, "cooldown": 5, "butcher_part": "ember_sac", "exp": 14, "weak": ["water", "ice"], "resist": ["fire"], "fire_immune": true},
}
const GLYPHS = {"blood_bat": "blood_bat", "widow_spider": "widow_spider", "great_snake": "great_snake", "ember_drake": "ember_drake"}

# What the change gives at the least and at the most, as shares of what it was.
const HP_GAIN = [1.35, 2.0]
const ATTACK_GAIN = [1.2, 1.6]
const DEFENSE_GAIN = 4
const EXP_GAIN = [1.5, 4.0]

const COLOR = Color("ffb35c")
const MARK = Color("ffa53a")
const BEGINNER_BRANCH = 10

# ------------------------------------------------------------------- the meal

static func next_by_eating(enemy) -> String: return BY_EATING.get(str(enemy.enemy_id), "")
static func next_by_killing(enemy) -> String: return BY_KILLING.get(str(enemy.enemy_id), "")
static func is_eating(who) -> bool: return "growth" in who and who.growth.get("eating", false)
static func turns_left(enemy) -> int: return maxi(0, EATING_TURNS - int(enemy.growth.get("fed", 0)))

# The first steps into the game are hard enough as they are.
static func happens_here(main) -> bool:
	return not main._is_on_world_map and not (main.current_floor > 0 and main._current_branch == BEGINNER_BRANCH)

# Its turn, when it has nothing better to do. True when it went for the dead.
static func act(enemy, main) -> bool:
	if next_by_eating(enemy) == "" or enemy.is_npc: return false
	var meal = _meal(enemy, main) if _is_free_to_eat(enemy, main) else {}
	if meal.is_empty():
		stop(enemy)
		return false
	if meal.path.size() == 1:
		_bite(enemy, meal.corpse, main)
		return true
	stop(enemy)
	return await main._try_move_character(enemy, Vector2(meal.path[1] - meal.path[0]))

static func stop(enemy):
	if not is_eating(enemy): return
	enemy.growth.eating = false
	_show_bar(enemy)

# How far it is with its meal, over the creature and whatever the light is.
static func _show_bar(enemy):
	var bar = enemy.get_node_or_null("MealBar")
	if not is_eating(enemy):
		if bar:
			enemy.remove_child(bar)
			bar.queue_free()
		return
	if bar == null:
		bar = Node2D.new()
		bar.name = "MealBar"
		bar.z_index = 1
		bar.material = CanvasItemMaterial.new()
		bar.material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		bar.draw.connect(func():
			bar.draw_rect(Rect2(1, 20, 30, 6), Color(0.05, 0.05, 0.06, 0.9))
			bar.draw_rect(Rect2(2, 21, 28.0 * (EATING_TURNS - turns_left(enemy)) / EATING_TURNS, 4), COLOR))
		enemy.add_child(bar)
	bar.queue_redraw()

static func _is_free_to_eat(enemy, main) -> bool:
	return happens_here(main) and main.corpse_manager != null and not main.corpse_manager.corpses.is_empty() \
		and not enemy.noticed_player and not enemy.hunting and not _is_kept_off(enemy, main) and enemy.fear < 50 and main.turn_manager._get_closest_hostile(enemy) == null

# Somebody else has eaten its fill here, or is at it.
static func _is_kept_off(enemy, main) -> bool:
	return main.get_tree().get_nodes_in_group("enemies").any(func(other): return other != enemy and is_instance_valid(other) and not other.is_queued_for_deletion() and "growth" in other \
		and (is_eating(other) or has_evolved(other) and BY_EATING.has(other.growth.from.back())))

# The nearest body within its reach that nobody stands on: {corpse, path}.
static func _meal(enemy, main) -> Dictionary:
	var from: Vector2i = main.tile_map.local_to_map(enemy.position)
	var near = main.corpse_manager.corpses.filter(func(corpse): return corpse.hero == "" and MapDefinitions.steps(from, corpse.death_grid) <= SMELL and main._map_data[corpse.death_grid.x][corpse.death_grid.y] != C.LAVA)
	near.sort_custom(func(a, b): return Vector2(from).distance_squared_to(Vector2(a.death_grid)) < Vector2(from).distance_squared_to(Vector2(b.death_grid)))
	var grid = main._astar_grid_fly if enemy.is_flying else (main._astar_grid_swim if enemy.can_swim else main._astar_grid)
	for corpse in near.slice(0, 3):
		if _is_taken(corpse.death_grid, enemy, main): continue
		var path = grid.get_id_path(from, corpse.death_grid)
		if not path.is_empty() and path.size() <= SMELL * 2: return {"corpse": corpse, "path": path}
	return {}

static func _is_taken(cell: Vector2i, by, main) -> bool:
	return main.get_tree().get_nodes_in_group("entities").any(func(who): return who != by and is_instance_valid(who) and not who.is_queued_for_deletion() and "hp" in who and main.tile_map.local_to_map(who.position) == cell)

static func _bite(enemy, corpse, main):
	var began = not enemy.growth.has("fed")
	enemy.growth.fed = int(enemy.growth.get("fed", 0)) + 1
	enemy.growth.eating = true
	_show_bar(enemy)
	if began: _tell_of_meal(enemy, main)
	if turns_left(enemy) > 0: return
	main.corpse_manager.remove_corpse(corpse)
	become(enemy, next_by_eating(enemy), main, "%sの死体を食べ尽くし" % corpse.enemy_name)

static func _tell_of_meal(enemy, main):
	if main._can_player_recognize_entity(enemy):
		_log(main, "%sが死体を食べ始めた。食べ終わると、進化する。（あと%dターン）" % [enemy.enemy_name, turns_left(enemy)], COLOR)
	elif MapDefinitions.steps(_cell(main, enemy), _cell(main, main.player)) <= HEARD:
		_log(main, "%sの方から、死体をかじる音がする。" % way(_cell(main, main.player), _cell(main, enemy)), UiPalette.TEXT_DIM)

# ----------------------------------------------------------------- the killing

# Somebody has fallen. Whoever killed a person grows by it.
static func on_fall(victim, main):
	if main == null or not "campaign" in main or not str(victim.enemy_id) in NpcCrime.PERSON_IDS: return
	var killer = victim.last_attacker if is_instance_valid(victim.last_attacker) else null
	if killer == null or killer == victim or not "growth" in killer or not killer.is_in_group("enemies") or killer.is_in_group("allies"): return
	if killer.hp <= 0 or killer.is_queued_for_deletion() or next_by_killing(killer) == "" or not happens_here(main): return
	become(killer, next_by_killing(killer), main, "%sを手にかけ" % victim.enemy_name)

# ----------------------------------------------------------------- the change

# `how`: the words before "、大鬼に進化した"; none for one made anew like that.
static func become(enemy, form_id: String, main, how := ""):
	var was = EnemyDatabase.get_enemy_def(str(enemy.enemy_id))
	var form = EnemyDatabase.get_enemy_def(form_id)
	if was.is_empty() or form.is_empty(): return
	var old_name: String = enemy.enemy_name
	var before = _born_here(was, main)
	var after = _born_here(form, main)
	var wounds = maxi(0, enemy.max_hp - enemy.hp)
	enemy.max_hp = roundi(enemy.max_hp * clampf(float(after[0]) / before[0], HP_GAIN[0], HP_GAIN[1]))
	enemy.hp = maxi(1, enemy.max_hp - wounds)
	enemy.attack_power = maxi(enemy.attack_power + 1, roundi(enemy.attack_power * clampf(float(after[1]) / before[1], ATTACK_GAIN[0], ATTACK_GAIN[1])))
	enemy.defense += clampi(int(form.get("def", 0)) - int(was.get("def", 0)), 0, DEFENSE_GAIN)
	enemy.exp_reward = roundi(enemy.exp_reward * clampf(float(form.get("exp", 1)) / maxf(1.0, was.get("exp", 1)), EXP_GAIN[0], EXP_GAIN[1]))
	enemy.growth = {"from": enemy.growth.get("from", []) + [str(enemy.enemy_id)]}
	_take_form(enemy, form_id, form)
	if how != "": _announce(enemy, old_name, how, main)

# One stage back: it is again what it was, as much weaker as it had grown.
static func revert(enemy, main):
	if not has_evolved(enemy): return
	var earlier: Array = enemy.growth.from.duplicate()
	var was_id = str(earlier.pop_back())
	var was = EnemyDatabase.get_enemy_def(was_id)
	var form = EnemyDatabase.get_enemy_def(str(enemy.enemy_id))
	if was.is_empty() or form.is_empty(): return
	var before = _born_here(was, main)
	var after = _born_here(form, main)
	var health = float(enemy.hp) / maxi(1, enemy.max_hp)
	enemy.max_hp = maxi(1, roundi(enemy.max_hp / clampf(float(after[0]) / before[0], HP_GAIN[0], HP_GAIN[1])))
	enemy.hp = clampi(ceili(enemy.max_hp * health), 1, enemy.max_hp)
	enemy.attack_power = maxi(0, mini(enemy.attack_power - 1, roundi(enemy.attack_power / clampf(float(after[1]) / before[1], ATTACK_GAIN[0], ATTACK_GAIN[1]))))
	enemy.defense = maxi(0, enemy.defense - clampi(int(form.get("def", 0)) - int(was.get("def", 0)), 0, DEFENSE_GAIN))
	enemy.exp_reward = maxi(1, roundi(enemy.exp_reward / clampf(float(form.get("exp", 1)) / maxf(1.0, was.get("exp", 1)), EXP_GAIN[0], EXP_GAIN[1])))
	enemy.growth = {"from": earlier} if not earlier.is_empty() else {}
	_take_form(enemy, was_id, was)
	if main.minimap_controller: main.minimap_controller.update_minimap()

static func _take_form(enemy, form_id: String, form: Dictionary):
	enemy.enemy_id = form_id
	enemy.habit = {}
	enemy.enemy_name = (FurnaceHeat.FEVER_NAME if enemy.fevered else "") + str(form.name)
	enemy.base_color = form.get("color", enemy.base_color)
	enemy.sprite_path = str(form.get("sprite", ""))
	enemy.apply_behavior_definition(form)
	enemy.skill_cooldown = enemy.max_skill_cooldown if enemy.skill_id != "" else 0
	Epithets.unpack(enemy, Epithets.pack(enemy)) # its title goes with the new name
	if enemy.is_node_ready(): enemy._load_enemy_sprite()
	enemy.queue_redraw()
	_show_bar(enemy)

# HP and attack of a kind as it is met here.
static func _born_here(kind: Dictionary, main) -> Array:
	var more = FoeStrength.gain(main, int(kind.hp), int(kind.atk), float(kind.get("penetration", 0.0)), str(kind.get("skill", "")) != "") if FoeStrength.on else [0, 0]
	return [maxi(1, int(kind.hp) + more[0]), maxi(1, int(kind.atk) + more[1])]

static func _announce(enemy, old_name: String, how: String, main):
	var seen = main._can_player_recognize_entity(enemy)
	var here = _cell(main, main.player)
	var there = _cell(main, enemy)
	var place = "%s、およそ%dマス先" % [way(here, there), MapDefinitions.steps(here, there)]
	main._cancel_active_auto_movement()
	if seen:
		_log(main, "%sが%s、%sに進化した！" % [old_name, how, enemy.enemy_name], COLOR)
		main._spawn_skill_particles(enemy.position + Vector2.ONE * 16, "fire", 0.6)
	else:
		enemy.growth.at = there
		_log(main, "見えない所（%s）で、%sが%s、%sに進化した！" % [place, old_name, how, enemy.enemy_name], COLOR)
		if main.minimap_controller: main.minimap_controller.update_minimap()
	var notice = main.player._get_notice()
	if notice: notice.announce("%s → %s" % [old_name, enemy.enemy_name], "%s、進化した。" % how if seen else "%sで%s、進化した。" % [place, how], main.player,
		"EVOLUTION　—　敵が進化した" if seen else "EVOLUTION　—　見えない所で、敵が進化した", "倒すと、必ず何かを落とす" if seen else "小地図の橙の印が、進化した場所", "growl")

# The marks on the small map go once the player has seen the place or the foe.
static func tick(main):
	for enemy in marked(main):
		var at: Vector2i = enemy.growth.at
		if main._can_player_recognize_entity(enemy) or main._visible_tiles[at.x][at.y]:
			enemy.growth.erase("at")
			if main.minimap_controller: main.minimap_controller.update_minimap()

static func marked(main) -> Array:
	return main.get_tree().get_nodes_in_group("enemies").filter(func(enemy): return is_instance_valid(enemy) and not enemy.is_queued_for_deletion() and "growth" in enemy and enemy.growth.has("at"))

# ------------------------------------------------------------------ afterwards

static func has_evolved(enemy) -> bool: return "growth" in enemy and not enemy.growth.get("from", []).is_empty()

# What it always leaves behind: a part of what it is or was, else the likeliest of its spoils.
static func prize(enemy) -> BaseItem:
	for id in [str(enemy.enemy_id)] + enemy.growth.get("from", []):
		var part = str(EnemyDatabase.get_enemy_def(id).get("butcher_part", ""))
		if part != "": return ItemDatabase.get_item_by_id(part)
	var best = ""
	for id in enemy.loot_table: if best == "" or enemy.loot_table[id] > enemy.loot_table[best]: best = id
	return ItemDatabase.get_item_by_id(best if best != "" else "high_potion")

static func on_death(enemy, main):
	if not has_evolved(enemy) or main == null or not main.has_method("spawn_world_item"): return
	var gift = prize(enemy)
	if gift: main.spawn_world_item(gift, enemy.position + Vector2(16, 16))

# For whoever looks at it.
static func describe(enemy, main) -> String:
	var lines = []
	if has_evolved(enemy): lines.append("%sから進化した。倒すと必ず何かを落とす。" % EnemyDatabase.get_enemy_def(enemy.growth.from.back()).get("name", ""))
	if happens_here(main) and enemy.is_in_group("enemies") and not enemy.is_in_group("allies"):
		if next_by_eating(enemy) != "": lines.append("死体をあと%dターン食べると、%sに進化する。" % [turns_left(enemy), EnemyDatabase.get_enemy_def(next_by_eating(enemy)).name])
		if next_by_killing(enemy) != "": lines.append("人を倒すと、%sに進化する。" % EnemyDatabase.get_enemy_def(next_by_killing(enemy)).name)
	return "\n".join(lines)

# Kept in saves and with the floors; its strength and health are kept there anyway.
static func pack(enemy) -> Dictionary: return enemy.growth.duplicate(true)

static func unpack(enemy, state):
	enemy.growth = state.duplicate(true) if state is Dictionary else {}

static func way(from: Vector2i, to: Vector2i) -> String:
	if from == to: return "足元"
	return ["東", "南東", "南", "南西", "西", "北西", "北", "北東"][posmod(roundi(Vector2(to - from).angle() / (PI / 4.0)), 8)]

static func _cell(main, who) -> Vector2i: return main.tile_map.local_to_map(who.position)

static func _log(main, text: String, color: Color):
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, color)
