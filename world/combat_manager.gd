class_name CombatManager
extends Node

const FurnaceHeat = preload("res://world/furnace_heat.gd")
const FoeStrength = preload("res://actors/enemy/foe_strength.gd")
const DeepWound = preload("res://actors/deep_wound.gd")
const Holding = preload("res://actors/holding.gd")
const BlowEffect = preload("res://world/blow_effect.gd")
const Epithets = preload("res://actors/enemy/epithets.gd")

const GridVisualMotion = preload("res://actors/grid_visual_motion.gd")

var main_node: Node2D # Reference to main.gd
var tile_map: TileMap
var map_data: Array

func setup(main: Node2D):
	main_node = main
	tile_map = main.tile_map
	# map_data is dynamic in main, so we should access main.map_data directly or update it
	# But for read-access `main._map_data` is OK if public. 
	# Since `_map_data` is private `_`, we might need a getter or just access it if we trust Godot's permissiveness (which usually allows access).
	# Better: main exposes `get_map_data()` or similar. 
	# For now, I'll assume main has `_map_data` and strict mode might complain. 
	# I'll try to use main.get("_map_data") or main.map_data if I rename it.

const CellType = MapDefinitions.CellType
const MAP_WIDTH = MapDefinitions.MAP_WIDTH
const MAP_HEIGHT = MapDefinitions.MAP_HEIGHT
const TILE_SIZE = MapDefinitions.TILE_SIZE

# 根付き状態（rooted）判定。根付いているキャラクターは強制移動されない。
func _is_rooted(entity) -> bool:
	if not is_instance_valid(entity):
		return false
	if entity.has_method("has_status_effect"):
		return entity.has_status_effect("rooted")
	if "status_effects" in entity:
		return entity.status_effects.has("rooted")
	return false


func handle_attack(attacker, defender):
	var action_floor_epoch = main_node._floor_epoch
	var attacker_name = attacker.name
	if "enemy_name" in attacker:
		attacker_name = attacker.enemy_name
	elif attacker == main_node.player:
		attacker_name = "あなた"
		
	var defender_name = defender.name
	if "enemy_name" in defender:
		defender_name = defender.enemy_name
	elif defender == main_node.player:
		defender_name = "あなた"

	# Base Damage calculation
	var damage = 1
	if is_instance_valid(attacker):
		if attacker.get("attack_power") != null:
			damage = attacker.attack_power
		elif attacker.has_method("get_attack_power"):
			damage = attacker.get_attack_power()
		if attacker != main_node.player: damage += Might.attack_of(attacker) # already in the player's own
			
	# Attack Animation (Bump) - always play, even on miss
	var dir = (defender.position - attacker.position).normalized()
	var tween = GridVisualMotion.bump(attacker, dir, 16.0, 0.05, 0.05)

	await tween.finished
	if action_floor_epoch != main_node._floor_epoch: return

	# An enemy that has not noticed you cannot dodge, and takes more.
	var ambush = attacker == main_node.player and TerrainTactics.is_unaware(defender)

	# Nor can the player, lying asleep.
	var sleeping = defender == main_node.player and defender.asleep != ""

	# Hit Check
	if is_instance_valid(attacker) and not ambush and not sleeping:
		var hit_chance = attacker.hit_rate if "hit_rate" in attacker else 0.85
		# Poor footing (shallows, deep water) spoils the swing.
		hit_chance -= TerrainTactics.footing_penalty(main_node, attacker)
		hit_chance -= Epithets.dodge(defender)
		hit_chance = clamp(hit_chance, 0.0, 1.0)
		if randf() > hit_chance and not (attacker == main_node.player and LinkEffects.second_swing(attacker, hit_chance)):
			_log("%s の攻撃は外れた！" % attacker_name, Color(0.7, 0.7, 0.7))
			
			# Play miss sound
			if main_node.has_node("HitSoundPlayer"):
				var miss_player = main_node.get_node("HitSoundPlayer")
				var original_stream = miss_player.stream
				if ResourceLoader.exists("res://assets/sounds/cancel.mp3"):
					miss_player.stream = load("res://assets/sounds/cancel.mp3")
				miss_player.pitch_scale = randf_range(1.2, 1.4)
				miss_player.play()
				miss_player.stream = original_stream
			
			if attacker == main_node.player: LinkEffects.on_melee_miss(main_node, attacker, defender)
			return

	if defender == main_node.player and LinkEffects.sidestep(defender): return

	# Critical Check (if attacker is player)
	var is_crit = false
	if attacker == main_node.player:
		damage += LinkEffects.take_spellblade(attacker)
		var c_rate = attacker.crit_rate if "crit_rate" in attacker else 0.05
		if LinkEffects.take_sure_crit(attacker) or randf() < c_rate:
			is_crit = true
			damage *= 2
	
	# Defense Calculation
	var def = 0
	if is_instance_valid(defender):
		if "defense_power" in defender:
			def = defender.defense_power
		elif "defense" in defender:
			def = defender.defense
			
	var pen = 0.0
	if is_instance_valid(attacker) and "penetration_rate" in attacker:
		pen = attacker.penetration_rate
		
	var effective_def = int(float(def) * (1.0 - pen))
	# Ensure defensive reduction isn't too punishing for player early on
	var final_damage = maxi(maxi(1, FurnaceHeat.least_damage(attacker)), damage - effective_def)
	if defender == main_node.player and is_instance_valid(attacker) and "heat" in attacker:
		final_damage = maxi(final_damage, FoeStrength.through_armour(damage, effective_def, FurnaceHeat.least_share(attacker), FoeStrength.stage(main_node)))
	if ambush:
		final_damage = TerrainTactics.ambush_damage(final_damage)
	# Whatever armour could not keep out goes deep: that heals only with medicine.
	var pierced = mini(final_damage, DeepWound.pierced(damage, int(def), effective_def, FurnaceHeat.least_damage(attacker))) if defender == main_node.player else 0
	
	var crit_text = (" (会心!)" if is_crit else "") + (" (不意打ち!)" if ambush else "") + (" (寝込み!)" if sleeping else "")
	var message = "%s → %s：%dダメージ%s" % [attacker_name, defender_name, final_damage, crit_text]
	if pierced > 0: message += "（うち貫通%d）" % pierced
	var is_player_atk = (attacker == main_node.player) if is_instance_valid(attacker) else false
	var instinct_msg = ""
	if is_player_atk and is_instance_valid(attacker) and attacker.has_method("get_battle_instinct_state"):
		var st = attacker.get_battle_instinct_state()
		var bonus = float(st.get("bonus", 0.0))
		if bonus > 0.0:
			var cnt = int(st.get("count", 0))
			instinct_msg = " [闘争本能 +%d%%(隣接%d)]" % [int(round(bonus * 100.0)), cnt]
	var color = Color(1.0, 0.5, 0.5) if is_crit else (Color.WHITE if is_player_atk else Color.PALE_VIOLET_RED)
	_log(message + instinct_msg, color)


	if is_instance_valid(defender):
		if is_instance_valid(attacker) and attacker.get("enemy_id") in BlowEffect.CLAWED:
			BlowEffect.claw(main_node, attacker.position + Vector2.ONE * TILE_SIZE / 2.0, defender.position + Vector2.ONE * TILE_SIZE / 2.0)
		if defender.has_method("take_damage"):
			if pierced > 0 and "deep_wound" in defender: defender.take_damage(final_damage, attacker, ["normal"], is_crit, pierced)
			else: defender.take_damage(final_damage, attacker, ["normal"], is_crit)
	
	# 3. Apply Effect (Player -> Enemy)
	if attacker == main_node.player and is_instance_valid(defender) and attacker.has_method("get_on_hit_effects") and defender.has_method("apply_effect"):
		var effects_list = attacker.get_on_hit_effects()
		for effects in effects_list:
			if effects.has("burn"):
				var burn_data = effects["burn"]
				var chance = burn_data.get("chance", 0.0)
				if randf() < chance:
					var min_d = burn_data.get("min_duration", 3)
					var max_d = burn_data.get("max_duration", 10)
					var duration = randi_range(min_d, max_d)
					var burn_damage = burn_data.get("damage", 1)
					defender.apply_effect("burn", {"duration": duration, "damage": burn_damage})
		
		# Check Spark Core effect (Water conduction)
		if attacker.has_method("_check_equipment_effect") and attacker._check_equipment_effect("spark_core_effect"):
			var p_grid = tile_map.local_to_map(attacker.position)
			if main_node._is_wet_tile(p_grid):
				var chain_dmg = 4
				if "intelligence" in attacker:
					chain_dmg += attacker.intelligence
				main_node._apply_chain_lightning(attacker, defender, chain_dmg, 3, [])
		LinkEffects.on_melee_hit(main_node, attacker, defender, final_damage, is_crit, ambush)
		Epithets.on_struck(main_node, defender, attacker, final_damage)
	
	# 4. Apply Effect (Enemy -> Player)
	elif is_instance_valid(attacker) and "on_hit_effects" in attacker and not attacker.on_hit_effects.is_empty() and defender == main_node.player:
		# Check for Paralyze
		if attacker.on_hit_effects.has("paralyze"):
			var data = attacker.on_hit_effects["paralyze"]
			if Holding.takes(float(data.get("chance", 0.0))):
				var dur = data.get("duration", 3)
				if main_node.player.has_method("apply_status_effect"):
					main_node.player.apply_status_effect("paralysis", dur)
				else:
					print("ERROR: Player is missing 'apply_status_effect' method!")
					_log("エラー: プレイヤーに効果適用メソッドがありません", Color.RED)
		# Poison and burning bites (水蛇, 熔岩蟹 ...): same effects creatures suffer.
		for dot_id in ["poison", "burn"]:
			if attacker.on_hit_effects.has(dot_id) and main_node.player.has_method("apply_effect"):
				var dot = attacker.on_hit_effects[dot_id]
				if randf() < float(dot.get("chance", 0.0)):
					main_node.player.apply_effect(dot_id, {"duration": int(dot.get("duration", 3)), "damage": int(dot.get("damage", 1))})

	# Joined equipment answers a blow that landed on the player.
	if defender == main_node.player and is_instance_valid(attacker):
		Epithets.on_blow(main_node, attacker, defender, final_damage)
		if attacker.enemy_id == "furnace_guardian" and main_node.campaign: main_node.campaign.guardian.burn_with_fists(attacker, defender)
		await LinkEffects.on_struck(main_node, defender, attacker)
		if action_floor_epoch != main_node._floor_epoch: return

	# Knockback: the defender flies until something stops it, and slams into
	# whatever that is. Pits, lava, water, ice and traps act on the landing.
	if is_instance_valid(attacker) and "has_knockback" in attacker and attacker.has_knockback and is_instance_valid(defender) and defender.hp > 0:
		var att_grid = tile_map.local_to_map(attacker.position)
		var def_grid = tile_map.local_to_map(defender.position)
		var knock_dir = Vector2i(signi(def_grid.x - att_grid.x), signi(def_grid.y - att_grid.y))
		if knock_dir != Vector2i.ZERO and not _is_rooted(defender):
			_log("%s は吹き飛ばされた！" % defender_name, Color(1.0, 0.5, 0.0))
			await TerrainTactics.push(main_node, defender, knock_dir, 9, attacker, TerrainTactics.SLAM_BASE)
			if action_floor_epoch != main_node._floor_epoch: return

	if attacker == main_node.player:
		await LinkEffects.after_melee(main_node, attacker, defender, is_crit)
		if action_floor_epoch != main_node._floor_epoch: return

	# Ensure the main scene redraws and visibility updates after combat
	if main_node:
		if main_node.has_method("_calculate_fov"):
			main_node._calculate_fov()
		if main_node.has_method("_draw_map"):
			main_node._draw_map()
		if main_node.visibility_manager:
			main_node.visibility_manager.update_entity_visibility()

func _log(msg: String, color: Color = Color.WHITE):
	if main_node.has_node("/root/LogUI"):
		main_node.get_node("/root/LogUI").add_log(msg, color)
