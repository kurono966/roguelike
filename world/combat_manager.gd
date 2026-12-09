class_name CombatManager
extends Node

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
			
	# Attack Animation (Bump) - always play, even on miss
	var dir = (defender.position - attacker.position).normalized()
	var tween = GridVisualMotion.bump(attacker, dir, 16.0, 0.05, 0.05)

	await tween.finished
	if action_floor_epoch != main_node._floor_epoch: return

	# Hit Check
	if is_instance_valid(attacker):
		var hit_chance = attacker.hit_rate if "hit_rate" in attacker else 0.85
		hit_chance = clamp(hit_chance, 0.0, 1.0)
		if randf() > hit_chance:
			print("Attack Missed! (Hit Rate: ", hit_chance, ")")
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
			
			return

	# Critical Check (if attacker is player)
	var is_crit = false
	if attacker == main_node.player:
		var c_rate = attacker.crit_rate if "crit_rate" in attacker else 0.05
		if randf() < c_rate:
			is_crit = true
			damage *= 2
			print("Critical Hit! (Rate: ", c_rate, ")")
	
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
	var final_damage = max(1, damage - effective_def)
	
	print(attacker_name, " attacks ", defender_name, " for ", final_damage, " damage!")
	var crit_text = " (会心!)" if is_crit else ""
	var message = "%s → %s：%dダメージ%s" % [attacker_name, defender_name, final_damage, crit_text]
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
		if defender.has_method("take_damage"):
			defender.take_damage(final_damage, attacker, ["normal"], is_crit)
	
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
			if main_node._map_data[p_grid.x][p_grid.y] == CellType.WATER:
				var chain_dmg = 4
				if "intelligence" in attacker:
					chain_dmg += attacker.intelligence
				main_node._apply_chain_lightning(attacker, defender, chain_dmg, 3, [])
	
	# 4. Apply Effect (Enemy -> Player)
	elif is_instance_valid(attacker) and "on_hit_effects" in attacker and not attacker.on_hit_effects.is_empty() and defender == main_node.player:
		# Check for Paralyze
		if attacker.on_hit_effects.has("paralyze"):
			var data = attacker.on_hit_effects["paralyze"]
			var chance = data.get("chance", 0.0)
			var roll = randf()
			print("Paralyze check: Risk %.2f vs Roll %.2f" % [chance, roll])
			
			if roll < chance:
				var dur = data.get("duration", 3)
				if main_node.player.has_method("apply_status_effect"):
					main_node.player.apply_status_effect("paralysis", dur)
					print("Applied paralysis to player")
				else:
					print("ERROR: Player is missing 'apply_status_effect' method!")
					_log("エラー: プレイヤーに効果適用メソッドがありません", Color.RED)
		# Poison and burning bites (水蛇, 熔岩蟹 ...): same effects creatures suffer.
		for dot_id in ["poison", "burn"]:
			if attacker.on_hit_effects.has(dot_id) and main_node.player.has_method("apply_effect"):
				var dot = attacker.on_hit_effects[dot_id]
				if randf() < float(dot.get("chance", 0.0)):
					main_node.player.apply_effect(dot_id, {"duration": int(dot.get("duration", 3)), "damage": int(dot.get("damage", 1))})

	# Knockback Logic (Enemy -> Player)
	if is_instance_valid(attacker) and "has_knockback" in attacker and attacker.has_knockback:
		var att_grid = tile_map.local_to_map(attacker.position)
		var def_grid = tile_map.local_to_map(defender.position)
		var knock_dir = def_grid - att_grid
		
		# Ensure valid direction (clamp to -1, 0, 1)
		knock_dir = Vector2i(sign(knock_dir.x), sign(knock_dir.y))
		
		print("Knockback Debug: Attacker ", att_grid, " Defender ", def_grid, " Dir ", knock_dir)
		
		if knock_dir != Vector2i.ZERO and not _is_rooted(defender):
			var current_check = def_grid
			var land_pos = current_check
			
			# Check up to 10 tiles (or until map bounds)
			for i in range(1, 10):
				var next = current_check + knock_dir * i
				if next.x < 0 or next.x >= MAP_WIDTH or next.y < 0 or next.y >= MAP_HEIGHT:
					break
				
				# Use dynamic access to main._map_data
				var cell = main_node._map_data[next.x][next.y]
				# Stop at Walls, closed doors, or locked doors
				if cell in [CellType.WALL, CellType.WOOD_WALL] or cell == CellType.DOOR_CLOSED or cell == CellType.DOOR_LOCKED:
					print("Knockback hit wall/door at ", next)
					break
				
				land_pos = next
				# A pit is a valid forced-movement destination, but stops further travel.
				if cell == CellType.PIT:
					break
			
			if land_pos != Vector2i(defender.position / TILE_SIZE):
				var target_pixel_pos = Vector2(land_pos) * TILE_SIZE
				
				# Animate Knockback
				var kb_tween = GridVisualMotion.slide(defender, target_pixel_pos, 0.5)
				
				print("Knockback! Pushed to ", land_pos)
				_log("%s は吹き飛ばされた！" % defender_name, Color(1.0, 0.5, 0.0))
				
				await kb_tween.finished
				if action_floor_epoch != main_node._floor_epoch: return
				var landed_in_pit = false
				if main_node.has_method("_resolve_forced_landing"):
					landed_in_pit = main_node._resolve_forced_landing(defender, land_pos)
				if defender == main_node.player and not landed_in_pit:
					if main_node.has_method("_calculate_fov"):
						main_node._calculate_fov()
					if main_node.has_method("_draw_map"):
						main_node._draw_map()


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
