class_name LinkEffects
extends RefCounted

# What each reaction of LinkReactions does in play. The combat manager, the
# player and main call in at fixed moments (a swing lands or misses, the player
# is struck, a shot lands, a spell is cast, a turn ends); everything specific to
# a reaction is here. player.link_state holds what carries over between turns
# and is saved with the player.

const Credit = preload("res://world/credit.gd")
const Holding = preload("res://actors/holding.gd")
const C = MapDefinitions.CellType
const TILE = MapDefinitions.TILE_SIZE
const GridVisualMotion = preload("res://actors/grid_visual_motion.gd")

const TINT = Color(0.80, 0.74, 0.95)
const LOW_HP = 0.3
const COUNTER_SHARE = 4 # 返し火花: strikes back with a quarter of the attack power
const HP_PER_MP = 2 # 血の触媒: price of one missing MP
const CHARGE_FULL = 3 # 蓄電連鎖: hits stored before the sure critical
const MOLT_REST = 150
const RAM_REST = 3
const STEAM_REST = 6
const PERPETUAL_EVERY = 3

# ---------------------------------------------------------------- queries

static func active(player) -> Array:
	if not is_instance_valid(player) or not ("equipment_component" in player): return []
	var component = player.equipment_component
	if component == null or not component.has_method("get_link_reaction_ids"): return []
	return component.get_link_reaction_ids()

static func has(player, id: String) -> bool:
	return active(player).has(id)

# How strong a crossing is with the player's growth in its two colours.
static func crossing(player, id: String) -> float:
	return LinkReactions.crossing_value(id, LinkReactions.crossing_points(id, player.connector_affinity))

static func is_low(player) -> bool:
	return player.hp > 0 and float(player.hp) <= float(player.max_hp) * LOW_HP

static func is_braced(player) -> bool:
	return player.last_action_id == "wait"

static func _ready_at(player, key: String) -> bool:
	return player.turn_counter >= int(player.link_state.get(key, 0))

# ---------------------------------------------------------------- the player's swing

# A missed swing may be taken again, once, at the same odds.
static func second_swing(player, hit_chance: float) -> bool:
	if not has(player, "second_swing") or randf() > hit_chance: return false
	_log(player, "二の太刀！ すかさず振り直した。")
	return true

static func on_melee_miss(main, player, defender):
	if not has(player, "overrun"): return
	var here = main.tile_map.local_to_map(player.position)
	for other in _hostiles(main, player):
		if other == defender or _reach(here, main.tile_map.local_to_map(other.position)) != 1: continue
		if main.has_method("_can_player_recognize_entity") and not main._can_player_recognize_entity(other): continue
		var damage = _against(player, other, player.attack_power + int(crossing(player, "overrun")))
		_log(player, "流れ打ち！ 勢いのまま %s に当たった。(%d)" % [_name(other), damage])
		other.take_damage(damage, player, ["normal"])
		return

# The magic stays in the blade for the one action right after the spell:
# link_state holds the last turn on which it can be struck out of it.
static func is_spellblade_lit(player) -> bool:
	return player.turn_counter <= int(player.link_state.get("spellblade", -1))

# Extra damage for a swing that is about to land (used up by it).
static func take_spellblade(player) -> int:
	var lit = is_spellblade_lit(player)
	player.link_state.erase("spellblade")
	if not lit: return 0
	if not has(player, "spellblade"): return 0
	var bonus = int(player.get_total_intelligence())
	_log(player, "魔法剣！ 刃に残った魔力が弾けた。(+%d)" % bonus)
	return bonus

# Called once for every swing that lands: whether it is certain to be critical.
static func take_sure_crit(player) -> bool:
	var state: Dictionary = player.link_state
	if state.is_empty() and active(player).is_empty(): return false
	var ids = active(player)
	var sure = false
	if state.get("riposte", false):
		state.erase("riposte")
		sure = ids.has("sidestep")
	if ids.has("charge_chain"):
		if int(state.get("charge", 0)) >= CHARGE_FULL:
			state["charge"] = 0
			sure = true
			_log(player, "蓄電連鎖！ 溜めた力を一気に放った。")
		else:
			state["charge"] = int(state.get("charge", 0)) + 1
	else:
		state.erase("charge")
	return sure

# The swing has dealt `damage`; the defender may already be dead.
static func on_melee_hit(main, player, defender, damage: int, is_crit: bool, ambush: bool):
	var ids = active(player)
	if ids.is_empty(): return
	if ids.has("twin_claws") and _alive(defender):
		var second = maxi(1, damage / 2)
		_log(player, "双爪！ もう片方の爪が %s を裂く。(%d)" % [_name(defender), second])
		defender.take_damage(second, player, ["normal"])
	# A creature's effects tick before it acts: three ticks cost two turns.
	if ids.has("shadow_pin") and ambush and _alive(defender) and Holding.bind(defender, 3):
		_log(player, "影縫い！ %s は影を縫い止められた。" % _name(defender))
	if ids.has("arc_blade") and is_crit and is_instance_valid(defender):
		_log(player, "雷走り！ 刃から雷がほとばしる。")
		var cells = main._capture_lightning_positions()
		var struck = [player]
		var power = 3 + int(player.get_total_intelligence())
		if _alive(defender):
			main._apply_chain_lightning(player, defender, power, 3, struck, cells)
		else:
			var center = defender.position + Vector2.ONE * TILE / 2.0
			for other in main._find_chain_neighbors_by_pos(center, struck, defender, cells):
				main._apply_chain_lightning(player, other, power, 2, struck, cells)

# Slip through to the far side after a critical. Runs last, once any knockback
# has settled, and only when the enemy is still next to the player.
static func after_melee(main, player, defender, is_crit: bool):
	if not is_crit or not _alive(defender) or player.hp <= 0 or not has(player, "backstep"): return
	if player.has_status_effect("rooted"): return
	var here: Vector2i = main.tile_map.local_to_map(player.position)
	var there: Vector2i = main.tile_map.local_to_map(defender.position)
	if _reach(here, there) != 1: return
	var direction = there - here
	var behind = there + direction
	if not _can_stand(main, player, behind): return
	var epoch = main._floor_epoch
	_log(player, "回り込み！ %s の背後へすり抜けた。" % _name(defender))
	Holding.bind(defender, 2)
	await GridVisualMotion.slide(player, Vector2(behind) * TILE, 0.14).finished
	if epoch != main._floor_epoch: return
	var cut = int(crossing(player, "backstep"))
	if cut > 0 and _alive(defender):
		_log(player, "すり抜けざまに %s を斬りつけた。(%d)" % [_name(defender), cut])
		defender.take_damage(cut, player, ["normal"])
	TerrainTactics.land(main, player, behind, direction)

static func _can_stand(main, player, cell: Vector2i) -> bool:
	if not main._is_grid_in_bounds(cell): return false
	var kind = main._map_data[cell.x][cell.y]
	if kind in TerrainTactics.SOLID or kind in [C.PIT, C.LAVA]: return false
	if kind == C.WATER and not main._frozen_tiles.has(cell) and not player.can_swim: return false
	if main._burning_grass.has(cell): return false
	if main._traps.has(cell) and main._traps[cell].get("is_revealed", false): return false
	return TerrainTactics.creature_at(main, cell, player) == null

# ---------------------------------------------------------------- being struck

static func sidestep(player) -> bool:
	if not has(player, "sidestep") or player.is_paralyzed(): return false
	if player.has_status_effect("sleep") or player.asleep != "" or player.has_status_effect("rooted"): return false
	if randf() >= crossing(player, "sidestep"): return false
	player.link_state["riposte"] = true
	_log(player, "見切った！ 相手の体勢が崩れた。次の一撃は必ず会心になる。")
	return true

# A blow from next door has landed on the player.
static func on_struck(main, player, attacker):
	var ids = active(player)
	if ids.is_empty() or player.hp <= 0 or not _alive(attacker): return
	var here: Vector2i = main.tile_map.local_to_map(player.position)
	var there: Vector2i = main.tile_map.local_to_map(attacker.position)
	if _reach(here, there) != 1: return
	var who = _name(attacker)
	var before = Credit.lend(main, true) # it is the foe's turn, but this is the player's doing
	if ids.has("steam_burst") and _ready_at(player, "steam_ready"):
		player.link_state["steam_ready"] = player.turn_counter + STEAM_REST
		_log(player, "蒸気噴き！ 熱い蒸気が %s の目をくらませた。" % who)
		# A short puff, not the cloud a fire on water makes.
		if not main._steam_tiles.has(there): main._steam_tiles[there] = Credit.mark(main, {"turns_remaining": 3, "density": 2})
		if attacker.has_method("apply_effect"): attacker.apply_effect("blind", {"duration": 4})
	if ids.has("searing_shield") and attacker.has_method("apply_effect") and not main._is_fire_immune(attacker):
		_log(player, "焼け盾！ %s に火が燃え移った。" % who)
		attacker.apply_effect("burn", {"duration": 3, "damage": 2})
	if ids.has("acid_coat"):
		_log(player, "粘膜鎧！ %s の足元に酸が飛び散った。" % who)
		if not main._hazards.has(there): main.create_hazard("acid_puddle", attacker.position)
		if main._hazards.has(there): main._hazards[there]["duration"] = 4
	if ids.has("counter_spark"):
		var damage = _against(player, attacker, maxi(1, player.attack_power / COUNTER_SHARE))
		_log(player, "返し火花！ %s を殴り返した。(%d)" % [who, damage])
		attacker.take_damage(damage, player, ["normal"])
	if ids.has("ram_shield") and _alive(attacker) and _ready_at(player, "ram_ready"):
		if TerrainTactics.shove_resistance(main, attacker) == "":
			player.link_state["ram_ready"] = player.turn_counter + RAM_REST
			_log(player, "角盾！ %s を突き飛ばした。" % who)
			await TerrainTactics.push(main, attacker, there - here, 2, player, TerrainTactics.SLAM_BASE)
	Credit.give_back(main, before)

# Damage on its way to the player, after resistances; returns what is left.
static func soak(player, damage: int) -> int:
	if damage <= 1: return damage
	var ids = active(player)
	if ids.is_empty(): return damage
	# Two reasons to halve still halve once.
	if (ids.has("bulwark") and is_braced(player)) or (ids.has("last_stand") and is_low(player)):
		damage = ceili(damage / 2.0)
	if ids.has("mana_shell") and player.mp > 0:
		var worth = crossing(player, "mana_shell")
		var taken = mini(damage / 2, floori(player.mp * worth + 0.001))
		if taken > 0:
			player.mp -= mini(player.mp, ceili(taken / worth - 0.001))
			damage -= taken
			_refresh_mp(player)
			_log(player, "魔力の殻が %d ダメージを肩代わりした。" % taken)
	return damage

static func absorb_electric(player, amount: int, elements: Array) -> bool:
	if not ("electric" in elements) or not has(player, "living_battery"): return false
	var gain = clampi(amount / 3, 1, 3)
	player.mp_heal(gain)
	_log(player, "生体電池！ 雷が体に溜まる。(MP+%d)" % gain)
	return true

# Called when a blow has emptied the player's HP.
static func try_molt(player) -> bool:
	if not _ready_at(player, "molt_ready") or not has(player, "molt"): return false
	player.link_state["molt_ready"] = player.turn_counter + MOLT_REST
	_log(player, "脱皮！ 殻だけを残して、致命傷を逃れた。")
	return true

# ---------------------------------------------------------------- shots

static func gun_is_spent(player, weapon: BaseItem) -> bool:
	var magazine = int(weapon.effects.get("magazine_size", 0))
	return player.ranged_weapon_cooldown > 0 or (magazine > 0 and player.ranged_weapon_shots_fired >= magazine)

static func can_mana_shot(player) -> bool:
	return player.mp >= 1 and has(player, "mana_bullet")

# Pays for a shot from an empty weapon. False when it is an ordinary shot.
static func take_mana_shot(player, weapon: BaseItem) -> bool:
	if not gun_is_spent(player, weapon) or not can_mana_shot(player): return false
	player.mp -= 1
	_refresh_mp(player)
	_log(player, "魔弾！ 魔力を弾にして撃った。")
	return true

# The shot came down at `cell`, whether or not it hurt anyone; `wall` is the
# solid tile that stopped it, if one did.
static func on_shot_end(main, player, cell: Vector2i, wall):
	if not has(player, "incendiary"): return
	for spot in [cell, wall]:
		if spot != null and main._is_flammable_tile(spot) and not main._burning_grass.has(spot):
			main._ignite_grass(spot)

static func on_shot_hit(main, player, target, cell: Vector2i, damage: int, ambush: bool):
	var ids = active(player)
	if ids.is_empty(): return
	var origin: Vector2i = main.tile_map.local_to_map(player.position)
	if ids.has("incendiary") and _alive(target) and target.has_method("apply_effect") and not main._is_fire_immune(target):
		target.apply_effect("burn", {"duration": 4, "damage": 2})
		_log(player, "焼夷弾！ %s が燃え上がった。" % _name(target))
	if ids.has("railshot"):
		_pierce(main, player, target, origin, cell, maxi(1, damage / 2))
	if ids.has("silk_shot") and _alive(target) and _reach(origin, cell) > 1 and TerrainTactics.shove_resistance(main, target) == "":
		var toward = Vector2(origin - cell).normalized()
		var step = Vector2i(roundi(toward.x), roundi(toward.y))
		_log(player, "糸引き弾！ %s を手繰り寄せた。" % _name(target))
		await TerrainTactics.push(main, target, step, 2, player, 0)
	if ids.has("silent_shot") and ambush and _alive(target):
		target.noticed_player = false
		target.last_known_player_pos = null
		_log(player, "闇討ち。%s はどこから撃たれたか分かっていない。" % _name(target))

static func _pierce(main, player, target, origin: Vector2i, cell: Vector2i, damage: int):
	var far = cell + Vector2i((Vector2(cell - origin).normalized() * 3.0).round())
	for spot in main._get_line_points(cell, far).slice(1):
		if not main._is_grid_in_bounds(spot) or main._map_data[spot.x][spot.y] in TerrainTactics.SOLID: return
		var other = TerrainTactics.creature_at(main, spot, target)
		if other == null or other == player or not main._is_hostile(player, other): continue
		main._spawn_skill_particles(Vector2(spot) * TILE + Vector2.ONE * TILE / 2.0, "lightning", 0.4)
		_log(player, "電磁弾！ 後ろの %s まで貫いた。(%d)" % [_name(other), damage])
		other.take_damage(damage, player, ["electric"])

# ---------------------------------------------------------------- spells, kills, turns

# HP the skill costs on top of its MP; 0 when there is enough MP, -1 when it
# cannot be paid at all.
static func blood_price(player, mp_cost: int, hp_cost: int = 0) -> int:
	var short = mp_cost - player.mp
	if short <= 0: return 0
	var price = ceili(short * HP_PER_MP * (1.0 - crossing(player, "blood_fuel")) - 0.001)
	if player.hp <= price + hp_cost or not has(player, "blood_fuel"): return -1
	return price

static func pay_mp(player, mp_cost: int):
	var price = blood_price(player, mp_cost)
	player.mp = maxi(0, player.mp - mp_cost)
	if price <= 0: return
	player.hp -= price
	player.turns_since_damage = 0
	var hud = player.get_node_or_null("/root/PlayerUi")
	if hud: hud.update_hp(player.hp, player.max_hp)
	_log(player, "血の触媒！ 足りない魔力をHP%dで補った。" % price)

static func on_skill_used(player, skill: Dictionary):
	if not skill.get("is_magic", false) or not has(player, "spellblade"): return
	if not is_spellblade_lit(player): _log(player, "魔法剣。次の一手だけ、刃に魔力が宿る。")
	player.link_state["spellblade"] = player.turn_counter + 1

static func on_kill(main, player, enemy):
	var ids = active(player)
	if ids.has("sticky_fingers"):
		var coins = randi_range(2, 6) + maxi(0, int(main.current_floor))
		player.gold += coins
		_log(player, "手癖。%s の懐から %dG をくすねた。" % [_name(enemy), coins])
	if ids.has("leech") and player.hp > 0 and player.hp < player.max_hp:
		var drained = clampi(int(enemy.max_hp) / 10, 1, 8)
		player.heal(drained)
		_log(player, "血吸い。命を吸い取った。(HP+%d)" % drained)

static func on_turn_end(player):
	announce_new(player)
	if not is_spellblade_lit(player): player.link_state.erase("spellblade")
	if player.hp <= 0 or player.turn_counter % PERPETUAL_EVERY != 0 or not has(player, "perpetual"): return
	var hp_left = float(player.hp) / maxf(1.0, player.max_hp)
	var mp_left = float(player.mp) / maxf(1.0, player.max_mp)
	if hp_left >= 1.0 and mp_left >= 1.0: return
	if hp_left <= mp_left: player.heal(1)
	else: player.mp_heal(1)

# ---------------------------------------------------------------- discovery and display

# Reactions show themselves by name only once they have been made.
static func announce_new(player):
	for id in active(player):
		if player.discovered_reactions.has(id): continue
		player.discovered_reactions.append(id)
		var entry = LinkReactions.info(id)
		var effect = LinkReactions.effect_text(id, player.connector_affinity)
		_log(player, "星が結ばれ、「%s」の星座になった。%s" % [entry.name, effect], Color.CYAN)
		player.announce_link_reaction(entry.name, effect, LinkReactions.recipe_text(id))

# What the reactions are doing right now, for Conditions: [id, name, short, detail, turns, good].
static func conditions(player) -> Array:
	var out = []
	var ids = active(player)
	if ids.is_empty(): return out
	var state: Dictionary = player.link_state
	if ids.has("sidestep") and state.get("riposte", false):
		out.append(["riposte", "見切り", "次の一撃が会心", "相手の攻撃をかわした直後。次に当てる近接攻撃は必ず会心になる。", -1, true])
	if ids.has("charge_chain") and int(state.get("charge", 0)) > 0:
		var charge = int(state.charge)
		var text = "次の一撃が会心" if charge >= CHARGE_FULL else "%d/%d" % [charge, CHARGE_FULL]
		out.append(["charge", "蓄電", text, "近接攻撃を当てるたびに溜まり、満ちると次の一撃が必ず会心になる。", -1, true])
	if ids.has("spellblade") and is_spellblade_lit(player):
		out.append(["spellblade", "魔法剣", "次の近接+%d" % player.get_total_intelligence(), "魔法の余韻が刃に残っている。すぐ次の行動で近接攻撃を当てると、知力ぶんの威力が乗る。", 1, true])
	if (ids.has("bulwark") and is_braced(player)) or (ids.has("last_stand") and is_low(player)):
		out.append(["halved", "堅守", "被害-50%", "星座の力で、受けるダメージが半分になっている。", -1, true])
	if ids.has("molt") and not _ready_at(player, "molt_ready"):
		out.append(["molt", "殻の再生中", "脱皮できない", "脱皮したばかり。殻が戻るまで、力尽きる一撃を防げない。", int(state.molt_ready) - player.turn_counter, false])
	return out

# ---------------------------------------------------------------- helpers

static func _alive(entity) -> bool:
	return is_instance_valid(entity) and not entity.is_queued_for_deletion() and "hp" in entity and entity.hp > 0

static func _hostiles(main, player) -> Array:
	return main.get_tree().get_nodes_in_group("enemies").filter(func(e):
		return _alive(e) and not e.is_in_group("allies") and main._is_hostile(player, e))

static func _reach(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))

# The player's blow of `power` against a creature's defence.
static func _against(player, target, power: int) -> int:
	var defence = 0
	if "defense_power" in target: defence = int(target.defense_power)
	elif "defense" in target: defence = int(target.defense)
	return maxi(1, power - int(float(defence) * (1.0 - player.penetration_rate)))

static func _name(entity) -> String:
	return str(entity.enemy_name) if "enemy_name" in entity else str(entity.name)

static func _refresh_mp(player):
	var hud = player.get_node_or_null("/root/PlayerUi")
	if hud: hud.update_mp(player.mp, player.max_mp)

static func _log(player, text: String, color := TINT):
	var log_ui = player.get_node_or_null("/root/LogUI") if player.is_inside_tree() else null
	if log_ui: log_ui.add_log(text, color)
