class_name TurnManager
extends Node

var main_node: Node2D
var player
var tile_map: TileMap

const Mimic = preload("res://actors/enemy/mimic.gd")
const TurnbackStatue = preload("res://actors/enemy/turnback_statue.gd")
const TrialMonsters = preload("res://actors/enemy/trial_monsters.gd")
const FallenHeroes = preload("res://world/fallen_heroes.gd")
const SealWardens = preload("res://world/seal_wardens.gd")
const Evolution = preload("res://actors/enemy/evolution.gd")
const Epithets = preload("res://actors/enemy/epithets.gd")
const Habits = preload("res://actors/enemy/habits.gd")
const Household = preload("res://world/household.gd")
const LampMarks = preload("res://actors/lamp_marks.gd")
const CellType = MapDefinitions.CellType
const Credit = preload("res://world/credit.gd")
const AppearGlow = preload("res://actors/enemy/appear_glow.gd")
const HeldCreature = preload("res://world/held_creature.gd")
const MAP_WIDTH = MapDefinitions.MAP_WIDTH
const MAP_HEIGHT = MapDefinitions.MAP_HEIGHT
const TILE_SIZE = MapDefinitions.TILE_SIZE

func setup(main: Node2D):
	main_node = main
	player = main.player
	tile_map = main.tile_map

func end_player_turn(action_id: String = ""):
	var floor_epoch = main_node._floor_epoch
	await player.wait_for_growth_choices()
	if floor_epoch != main_node._floor_epoch: return
	var pending_action = player.take_pending_action()
	var committed_action = action_id if action_id != "" else pending_action
	var sees_enemy = false
	if not main_node._is_on_world_map:
		for enemy in main_node._get_enemies_of_concern():
			if enemy.hp > 0 and main_node._is_hostile(player, enemy):
				sees_enemy = true
				break
	player.record_action(committed_action, sees_enemy)
	# A step over open country, with nothing to fear: see Travel.
	var on_the_road = committed_action == "move" and main_node.current_floor == 0 and not sees_enemy
	# Check for bonus action (e.g. Speed Bonus)
	if player and ("bonus_action_available" in player and player.bonus_action_available):
		player.bonus_action_available = false
		
		# Set cooldown to prevent immediate subsequent bonus
		main_node._swimmer_cooldown = true
		
		if main_node.has_node("/root/LogUI"):
			main_node.get_node("/root/LogUI").add_log("スイマーボーナス: もう1回行動できる！", Color(0.3, 0.8, 1.0))
		
		AppearGlow.take_stock(main_node)
		main_node._current_game_state = main_node.TurnPhase.PLAYER_TURN
		return

	# Normal turn end - Reset cooldown
	main_node._swimmer_cooldown = false
	main_node.InLava.has_a_turn(player)

	if player and player.has_method("on_turn_end"):
		player.on_turn_end(on_the_road)
	
	Credit.begin_world_turn(main_node)
	main_node._current_game_state = main_node.TurnPhase.ENEMY_TURN
	main_node._turn_count += 1
	var arrival_every = main_node.SPAWN_INTERVAL
	if main_node.campaign:
		main_node.campaign.elapsed_turns += 1
		main_node.campaign.heat.advance() # turn for turn, on the road and asleep as well
		main_node.campaign.heroes.advance()
		arrival_every = main_node.campaign.open_sky.arrivals(main_node.campaign.heat.arrival_every())
	
	# Periodic Enemy Spawning
	if main_node._turn_count % arrival_every == 0:
		main_node._try_spawn_periodic_enemy()
		
	# 影の行動再現（1ターン遅れ）
	if main_node.shadow_clone_manager:
		await main_node.shadow_clone_manager.replay_pending()
		if floor_epoch != main_node._floor_epoch: return

	await process_enemy_turns()
	if floor_epoch != main_node._floor_epoch: return

	# 影のターン処理（存続時間の経過）
	if main_node.shadow_clone_manager:
		main_node.shadow_clone_manager.tick()

func start_player_turn():
	var floor_epoch = main_node._floor_epoch
	await player.wait_for_growth_choices()
	if floor_epoch != main_node._floor_epoch: return
	if player.hp <= 0: return

	main_node._check_drowning()
	
	if player and player.has_method("has_status_effect"):
		if player.has_status_effect("paralysis"):
			if main_node.has_node("/root/LogUI"):
				main_node.get_node("/root/LogUI").add_log("体が麻痺して動けない！", Color.YELLOW)
			print("Player is paralyzed. Skipping turn.")
			
			# 麻痺時のウェイト (0.15秒)
			await main_node.get_tree().create_timer(0.15).timeout
			if floor_epoch != main_node._floor_epoch: return
			
			await end_player_turn("disabled:paralysis")
			if floor_epoch != main_node._floor_epoch: return
			return
		elif player.has_status_effect("sleep"):
			if main_node.has_node("/root/LogUI"):
				main_node.get_node("/root/LogUI").add_log("眠りこけていて動けない！", Color.YELLOW)
			print("Player is asleep. Skipping turn.")
			
			# ウェイト (0.15秒)
			await main_node.get_tree().create_timer(0.15).timeout
			if floor_epoch != main_node._floor_epoch: return
			
			await end_player_turn("disabled:sleep")
			if floor_epoch != main_node._floor_epoch: return
			return

	Credit.end_world_turn(main_node)
	AppearGlow.take_stock(main_node)
	main_node._current_game_state = main_node.TurnPhase.PLAYER_TURN

func process_enemy_turns():
	var floor_epoch = main_node._floor_epoch
	await player.wait_for_growth_choices()
	if floor_epoch != main_node._floor_epoch: return
	tile_map.clear_layer(main_node.LAYER_DEBUG)
	
	if main_node.has_method("_check_and_pull_neighbor_enemies"):
		main_node._check_and_pull_neighbor_enemies()
		
	var player_grid_pos = tile_map.local_to_map(player.position)
	
	main_node._process_hazards()
	if floor_epoch != main_node._floor_epoch: return
	main_node._process_burning_grass()
	if floor_epoch != main_node._floor_epoch: return
	main_node._process_steam()
	if floor_epoch != main_node._floor_epoch: return
	main_node._process_poison_gas()
	if floor_epoch != main_node._floor_epoch: return
	main_node._process_frozen_tiles()
	if floor_epoch != main_node._floor_epoch: return
	if main_node.liquid_manager:
		main_node.liquid_manager.process_turn()
	# Floors that were stepped on give way now.
	if main_node.terrain_features:
		main_node.terrain_features.process_turn()
		if floor_epoch != main_node._floor_epoch: return
	
	var all_actors = []
	all_actors.append_array(main_node.get_tree().get_nodes_in_group("enemies"))
	all_actors.append_array(main_node.get_tree().get_nodes_in_group("npcs"))
	
	var has_acted = {}
	for child in Epithets.in_order(all_actors):
		await player.wait_for_growth_choices()
		if floor_epoch != main_node._floor_epoch: return
		# GLOBAL DEATH CHECK
		if player.hp <= 0:
			print("Player is dead. Stopping enemy turns.")
			return

		if not is_instance_valid(child) or child.is_queued_for_deletion(): continue
		
		# Skip allies - they will be processed separately
		if child.is_in_group("allies"):
			continue

		# A second go is for closing in alone: nothing of the turn passes again.
		var again = has_acted.has(child)
		has_acted[child] = true
		if again and not Epithets.steps_again(child, _get_closest_hostile(child), main_node): continue

		# Recovery advances every world turn, even without a visible target.
		if child.skill_cooldown > 0 and not again:
			child.skill_cooldown -= 1
		main_node.InLava.has_a_turn(child)
		
		# Process status effects (DOT)
		if child.has_method("process_turn_effects") and not again:
			child.process_turn_effects()
		await player.wait_for_growth_choices()
		if floor_epoch != main_node._floor_epoch: return
			
		# Check if enemy died from DOT
		if not is_instance_valid(child) or child.is_queued_for_deletion(): continue
			
		# Skip turn if paralyzed
		if child.has_method("is_paralyzed") and child.is_paralyzed():
			continue
			
		var enemy = child
		if enemy.enemy_id == Mimic.ID and not enemy.is_npc and Mimic.act(enemy, main_node): continue
		# Out of the lava before anything else, except for a statue that is being watched.
		if not (enemy.enemy_id == TurnbackStatue.ID and TurnbackStatue.is_watched(enemy, main_node)):
			var waded = await main_node.InLava.wade(main_node, enemy)
			if floor_epoch != main_node._floor_epoch: return
			if waded: continue
		if enemy.is_npc and main_node.campaign and main_node.campaign.open_sky.is_abed(enemy): continue
		# Seeing you (or losing you for long enough) decides who can be ambushed.
		TerrainTactics.update_awareness(enemy, can_actor_see(enemy, player))
		# Drawn here by the furnace's heat: it comes to where you are until it has seen you.
		if enemy.hunting:
			if enemy.noticed_player: enemy.hunting = false
			else: enemy.last_known_player_pos = player_grid_pos
		# Residents notice bodies and wanted killers before anything else.
		if enemy.is_npc and NpcCrime.on_resident_turn(main_node, enemy): continue
		if enemy.is_npc and main_node.campaign and main_node.campaign.slumber.is_intruding():
			var went_to_wake = await main_node.campaign.slumber.found_by(enemy)
			if floor_epoch != main_node._floor_epoch: return
			if went_to_wake: continue
		if enemy.enemy_id == "furnace_guardian" and main_node.campaign:
			if main_node.campaign.act_guardian(enemy): continue
		if enemy.enemy_id == SealWardens.SPROUT:
			main_node.campaign.wardens.grow(enemy)
			continue
		if SealWardens.is_one(enemy) and main_node.campaign:
			var great_blow = await main_node.campaign.wardens.act(enemy)
			if floor_epoch != main_node._floor_epoch: return
			if great_blow: continue
		# A light from a lamp draws it: it does nothing else then.
		var beckoning = main_node.campaign.lamps.light_for(enemy) if main_node.campaign and not enemy.is_npc else null
		if beckoning != null:
			await main_node.campaign.lamps.draw_in(enemy, beckoning)
			if floor_epoch != main_node._floor_epoch: return
			if is_instance_valid(enemy) and main_node.visibility_manager: main_node.visibility_manager.update_single_entity_visibility(enemy)
			continue
		if TrialMonsters.is_one(enemy):
			var had_its_way = await TrialMonsters.act(enemy, main_node)
			if floor_epoch != main_node._floor_epoch: return
			if had_its_way or not is_instance_valid(enemy) or enemy.hp <= 0: continue
		if enemy.enemy_id == TurnbackStatue.ID:
			await TurnbackStatue.act(enemy, main_node)
			if floor_epoch != main_node._floor_epoch: return
			continue
		if enemy.enemy_id == "candle_eater":
			var ate_or_moved = await preload("res://actors/enemy/candle_eater.gd").act(enemy, main_node)
			if floor_epoch != main_node._floor_epoch: return
			if ate_or_moved: continue
		if enemy.enemy_id == FallenHeroes.ID and main_node.campaign and main_node.campaign.heroes.drink(enemy): continue
		if (enemy.is_gravekeeper or FallenHeroes.raises(enemy)) and main_node.corpse_manager:
			var corpse_action = await main_node.corpse_manager.act(enemy)
			if floor_epoch != main_node._floor_epoch: return
			if corpse_action: continue
		if _try_eat_grass(enemy):
			continue
		var went_for_the_dead = await Evolution.act(enemy, main_node)
		if floor_epoch != main_node._floor_epoch: return
		if went_for_the_dead: continue
		
		# --- Target Selection ---
		var target_node = _get_closest_hostile(enemy)
		var target_visible_to_enemy = false
		var target_grid_pos = Vector2i.ZERO
		var dist_to_target = INF
		var enemy_grid_pos = tile_map.local_to_map(enemy.position)
		
		if is_instance_valid(target_node):
			target_grid_pos = tile_map.local_to_map(target_node.position)
			dist_to_target = Vector2(enemy_grid_pos).distance_to(Vector2(target_grid_pos))
			
			target_visible_to_enemy = can_actor_see(enemy, target_node)

		# AI Decision Making
		var moved = false
		var acted = false
		var is_terrified = "fear" in enemy and enemy.fear >= 50
		
		# Its kind may have a way of its own; if not, it does what everybody does.
		if is_terrified: Habits.calm(enemy)
		else:
			if target_visible_to_enemy and is_instance_valid(target_node): enemy.last_known_player_pos = target_grid_pos
			var had_its_habit = await Habits.act(enemy, target_node, target_visible_to_enemy, main_node, again)
			if floor_epoch != main_node._floor_epoch: return
			if not is_instance_valid(enemy) or enemy.is_queued_for_deletion(): continue
			if had_its_habit:
				if main_node.visibility_manager: main_node.visibility_manager.update_single_entity_visibility(enemy)
				continue
		
		# Skip attack if target is hidden
		if not is_terrified and target_visible_to_enemy and is_instance_valid(target_node):
			if enemy.skill_id == "flame_scatter":
				var can_fireball = dist_to_target <= enemy.attack_range and main_node._has_line_of_sight(enemy_grid_pos, target_grid_pos)
				if enemy.skill_cooldown <= 0 and main_node._flame_scatter_has_grass(enemy):
					await main_node._execute_flame_scatter(enemy)
					if floor_epoch != main_node._floor_epoch: return
					enemy.skill_cooldown = randi_range(7, enemy.max_skill_cooldown)
					acted = true
				elif can_fireball:
					await main_node._execute_enemy_fireball(enemy, target_grid_pos)
					if floor_epoch != main_node._floor_epoch: return
					acted = true
			
			# Check Attack Range
			if not acted and dist_to_target <= maxf(1.5, enemy.attack_range):
				var has_skill = enemy.skill_id != ""
				var skill_ready = enemy.skill_cooldown <= 0
				var can_attack_now = true
				
				# Line of Sight Check for Ranged
				if enemy.attack_range > 1.5:
					if not main_node._has_line_of_sight(enemy_grid_pos, target_grid_pos):
						can_attack_now = false
				
				if can_attack_now:
					if has_skill and skill_ready:
						await main_node._execute_enemy_skill_v2(enemy, target_grid_pos) # target_grid_pos works as arg
						if floor_epoch != main_node._floor_epoch: return
						acted = true
					elif dist_to_target <= 1.5:
						await main_node._handle_attack(enemy, target_node)
						if floor_epoch != main_node._floor_epoch: return
						acted = true
		
		# Update Memory
		if is_instance_valid(enemy) and target_visible_to_enemy and is_instance_valid(target_node):
			if "last_known_player_pos" in enemy:
				enemy.last_known_player_pos = target_grid_pos
		
		# Safety check before AI processing
		if not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
			continue

		# Determine movement target
		# AI uses player_grid_pos for backward compatibility, but we send the generic target. 
		# If no target, we pass enemy_grid_pos just to not break it.
		var ai_target_input = target_grid_pos if is_instance_valid(target_node) else enemy_grid_pos
		var ai_decision = EnemyAI.determine_move_target(enemy, ai_target_input, main_node._map_data, main_node, target_visible_to_enemy)
		var move_target = ai_decision.move_target
		
		# Override move target if target is hidden and no memory
		if not target_visible_to_enemy:
			if "last_known_player_pos" in enemy and enemy.last_known_player_pos != null:
				move_target = enemy.last_known_player_pos
			else:
				move_target = null
		# Someone in lava is waited for on the shore.
		if move_target != null: move_target = main_node.InLava.shore_of(main_node, enemy, Vector2i(move_target))
				
		var flee_target = ai_decision.flee_target
		if is_terrified:
			move_target = null # nor back to where it saw the player last
			flee_target = flee_target or dist_to_target <= EnemyAI.DREAD
		
		# Move/Wander if still valid and not acted
		if is_instance_valid(enemy):
			# Flee Logic
			if not acted and flee_target and is_terrified:
				for way in EnemyAI.ways_out(enemy, ai_target_input):
					moved = await main_node._try_move_character(enemy, way)
					if floor_epoch != main_node._floor_epoch: return
					if moved: break
				moved = true # with its back to the wall it stays there
			elif not acted and flee_target:
				var flee_dir = EnemyAI.get_flee_direction(enemy, ai_target_input, main_node._map_data, main_node)
				if flee_dir != Vector2.ZERO:
					if enemy.skill_id == "flame_scatter":
						var grass_dir = main_node._get_grass_preferred_direction(enemy, flee_dir)
						if grass_dir != Vector2.ZERO:
							flee_dir = grass_dir
					moved = await main_node._try_move_character(enemy, flee_dir)
					if floor_epoch != main_node._floor_epoch: return

			# Move if not acted (and didn't flee)
			if not acted and not moved and move_target != null:
				var path = []
				
				if "is_flying" in enemy and enemy.is_flying:
					path = main_node._astar_grid_fly.get_point_path(enemy_grid_pos, move_target)
				elif "can_swim" in enemy and enemy.can_swim:
					path = main_node._astar_grid_swim.get_point_path(enemy_grid_pos, move_target)
				else:
					path = main_node._astar_grid.get_point_path(enemy_grid_pos, move_target)
				
				if path.size() > 1:
					var move_direction = path[1] - Vector2(enemy_grid_pos)
					if enemy.skill_id == "flame_scatter":
						var grass_dir = main_node._get_grass_preferred_direction(enemy, move_direction)
						if grass_dir != Vector2.ZERO:
							move_direction = grass_dir
					moved = await main_node._try_move_character(enemy, move_direction)
					if floor_epoch != main_node._floor_epoch: return
					
					# Avoidance Logic
					if not moved:
						var target_vec = (Vector2(move_target) - Vector2(enemy_grid_pos)).normalized()
						var alternatives = []
						
						for dx in range(-1, 2):
							for dy in range(-1, 2):
								if dx == 0 and dy == 0: continue
								var dir = Vector2(dx, dy)
								if dir == move_direction: continue
								
								if dir.dot(target_vec) > 0.0:
									alternatives.append(dir)
						
						alternatives.shuffle()
						
						for alt_dir in alternatives:
							var alternative_moved = await main_node._try_move_character(enemy, alt_dir)
							if floor_epoch != main_node._floor_epoch: return
							if alternative_moved:
								moved = true
								break
			
			# Residents have things to see to.
			if not moved and not acted and enemy.is_npc:
				moved = await Household.act(main_node, enemy)
				if floor_epoch != main_node._floor_epoch: return
				if not is_instance_valid(enemy) or enemy.is_queued_for_deletion(): continue

			# Wander Randomly if not chased/moved
			if not moved and not acted:
				var directions = [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT, 
								  Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]
				directions.shuffle()
				directions = VillageLife.homebound_directions(main_node, enemy, directions)
				for random_dir in directions:
					var wander_moved = await main_node._try_move_character(enemy, random_dir)
					if floor_epoch != main_node._floor_epoch: return
					if wander_moved:
						break
			
			if main_node.visibility_manager:
				main_node.visibility_manager.update_single_entity_visibility(enemy)
	
	# Process ally turns (following player)
	var allies = main_node.get_tree().get_nodes_in_group("allies")
	for ally in allies:
		if not is_instance_valid(ally) or ally.is_queued_for_deletion(): continue
		
		await player.wait_for_growth_choices()
		if floor_epoch != main_node._floor_epoch: return
		main_node.InLava.has_a_turn(ally)
		# Process status effects
		if ally.has_method("process_turn_effects"):
			ally.process_turn_effects()
		await player.wait_for_growth_choices()
		if floor_epoch != main_node._floor_epoch: return
		if not is_instance_valid(ally) or ally.is_queued_for_deletion(): continue
		
		# Skip if paralyzed
		if ally.has_method("is_paralyzed") and ally.is_paralyzed():
			continue
		
		var ally_waded = await main_node.InLava.wade(main_node, ally)
		if floor_epoch != main_node._floor_epoch: return
		if ally_waded: continue
		
		# Get ally and player positions
		if _try_eat_grass(ally):
			continue
		var ally_grid_pos = tile_map.local_to_map(ally.position)
		var ally_player_grid_pos = tile_map.local_to_map(player.position)
		var dist_to_player = ally_grid_pos.distance_to(ally_player_grid_pos)
		
		# Attack nearby enemies
		var nearby_enemies = []
		for enemy in main_node.get_tree().get_nodes_in_group("enemies"):
			if not is_instance_valid(enemy) or enemy.is_queued_for_deletion(): continue
			var enemy_grid_pos = tile_map.local_to_map(enemy.position)
			var dist = ally_grid_pos.distance_to(enemy_grid_pos)
			if enemy == ally or enemy.is_in_group("allies"): continue
			if dist <= ally.attack_range and can_actor_see(ally, enemy):
				nearby_enemies.append({"enemy": enemy, "dist": dist, "pos": enemy_grid_pos})
		
		# Sort by distance and attack closest
		nearby_enemies.sort_custom(func(a, b): return a.dist < b.dist)
		if nearby_enemies.size() > 0:
			var target = nearby_enemies[0]
			await main_node._handle_attack(ally, target.enemy)
			if floor_epoch != main_node._floor_epoch: return
		# Follow into the player's previous tile so allies stay adjacent behind the player.
		elif dist_to_player > 1.5:
			var follow_target = main_node._last_player_grid_pos
			if follow_target == Vector2i.ZERO or follow_target.distance_to(ally_player_grid_pos) > 1.5:
				follow_target = ally_player_grid_pos
			var path = []
			if "is_flying" in ally and ally.is_flying:
				path = main_node._astar_grid_fly.get_point_path(ally_grid_pos, follow_target)
			elif "can_swim" in ally and ally.can_swim:
				path = main_node._astar_grid_swim.get_point_path(ally_grid_pos, follow_target)
			else:
				path = main_node._astar_grid.get_point_path(ally_grid_pos, follow_target)
			
			var moved = false
			if path.size() > 1:
				var move_direction = path[1] - Vector2(ally_grid_pos)
				moved = await main_node._try_move_character(ally, move_direction)
				if floor_epoch != main_node._floor_epoch: return
			
			# Fallback: try direct direction if pathfinding fails
			if not moved:
				var best_dir = Vector2.ZERO
				var best_score = -INF
				
				# Try all 8 directions and pick the one that reduces distance most
				for dx in range(-1, 2):
					for dy in range(-1, 2):
						if dx == 0 and dy == 0: continue
						var test_dir = Vector2(dx, dy)
						var test_pos = ally_grid_pos + Vector2i(int(test_dir.x), int(test_dir.y))
						if main_node._is_revealed_trap(test_pos):
							continue
						
						# Check if position is valid
						if test_pos.x >= 0 and test_pos.x < main_node.MAP_WIDTH and test_pos.y >= 0 and test_pos.y < main_node.MAP_HEIGHT:
							var cell_type = main_node._map_data[test_pos.x][test_pos.y]
							var is_fly = "is_flying" in ally and ally.is_flying
							var is_swim = "can_swim" in ally and ally.can_swim
							
							var is_walkable_dir = false
							if cell_type == main_node.CellType.WALL:
								is_walkable_dir = false
							elif cell_type == main_node.CellType.WATER:
								is_walkable_dir = is_fly or is_swim
							elif cell_type == main_node.CellType.LAVA or cell_type == main_node.CellType.PIT:
								is_walkable_dir = is_fly
							else:
								is_walkable_dir = true
								
							if is_walkable_dir:
								var new_dist = test_pos.distance_to(follow_target)
								var score = (ally_grid_pos.distance_to(follow_target) - new_dist)
								if score > best_score:
									best_score = score
									best_dir = test_dir
				
				if best_dir != Vector2.ZERO:
					await main_node._try_move_character(ally, best_dir)
					if floor_epoch != main_node._floor_epoch: return

	# What the player set a while ago goes off now that everybody has moved.
	if main_node.campaign:
		await main_node.campaign.arts.tick()
		if floor_epoch != main_node._floor_epoch: return
		main_node.campaign.lamps.tick()
		if floor_epoch != main_node._floor_epoch: return
	main_node.InLava.tick(main_node)
	if floor_epoch != main_node._floor_epoch: return
	if main_node.campaign: main_node.campaign.open_sky.tick()
	if floor_epoch != main_node._floor_epoch: return
	if main_node.campaign: main_node.campaign.hordes.tick()
	if main_node.campaign: main_node.campaign.works.tick()
	Epithets.announce(main_node)
	Evolution.tick(main_node)
	HeldCreature.tick(main_node)

	await start_player_turn()
	if floor_epoch != main_node._floor_epoch: return

func _get_closest_hostile(actor: Node2D) -> Node2D:
	var hostiles = []
	if "fear" in actor and actor.fear >= 50:
		return player
	if "is_hostile_to_player_only" in actor and actor.is_hostile_to_player_only:
		return player
	if actor.is_in_group("enemies"):
		hostiles.append_array(main_node.get_tree().get_nodes_in_group("npcs"))
		hostiles.append(player)
	elif actor.is_in_group("npcs"):
		for enemy in main_node.get_tree().get_nodes_in_group("enemies"):
			if "is_hostile_to_player_only" in enemy and enemy.is_hostile_to_player_only:
				continue
			hostiles.append(enemy)
		
	var closest = null
	var min_dist = INF
	
	for h in hostiles:
		if not is_instance_valid(h) or h.is_queued_for_deletion(): continue
		if ("hp" in h and h.hp <= 0): continue
		if not can_actor_see(actor, h): continue
		var d = actor.position.distance_to(h.position)
		if d < min_dist:
			min_dist = d
			closest = h
			
	return closest

func can_actor_see(actor: Node2D, target: Node2D) -> bool:
	if not is_instance_valid(actor) or not is_instance_valid(target) or target.is_queued_for_deletion(): return false
	if target == player and LampMarks.forgets(actor): return false
	var origin = tile_map.local_to_map(actor.position)
	var destination = tile_map.local_to_map(target.position)
	var distance = Vector2(origin).distance_to(Vector2(destination))
	var open_sky = main_node.campaign.open_sky if main_node.campaign else null
	if open_sky and open_sky.is_abed(actor): return false
	var vision_range = 1.0 if actor.has_method("is_blinded") and actor.is_blinded() else open_sky.foe_sight(actor, destination) if open_sky else 10.0
	if Evolution.is_eating(actor): vision_range = minf(vision_range, Evolution.ABSORBED)
	if distance > vision_range or not main_node._has_line_of_sight(origin, destination): return false
	# Keep existing player grass concealment for hostile observers.
	if target == player and main_node._map_data[destination.x][destination.y] == CellType.GRASS and distance > 1.5:
		return false
	return true

# Eating uses one action, even when HP is already above its normal maximum.
func _try_eat_grass(actor) -> bool:
	if main_node._is_on_world_map: return false
	if not is_instance_valid(actor) or actor.is_queued_for_deletion() or actor.hp <= 0: return false
	if actor.grass_heal <= 0 or actor.is_paralyzed(): return false
	var origin = tile_map.local_to_map(actor.position)
	for offset in [Vector2i.ZERO, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		var pos = origin + offset
		if not main_node._is_grid_in_bounds(pos): continue
		if main_node._map_data[pos.x][pos.y] != CellType.GRASS: continue
		if main_node._burning_grass.has(pos) or main_node._frozen_tiles.has(pos): continue
		if not main_node.can_step_height(origin, pos): continue
		main_node._map_data[pos.x][pos.y] = CellType.FLOOR
		main_node.map_controller.update_pathfinding_tile(pos)
		actor.heal(actor.grass_heal, true)
		if pos == tile_map.local_to_map(player.position):
			player.update_terrain_info(false, false, false)
		if main_node._visible_tiles[origin.x][origin.y] or main_node._visible_tiles[pos.x][pos.y]:
			var log_ui = main_node.get_node_or_null("/root/LogUI")
			if log_ui:
				log_ui.add_log("%s は草を食べてHPを%d回復した！" % [actor.enemy_name, actor.grass_heal], Color(0.6, 0.95, 0.35))
		main_node._calculate_fov()
		main_node._draw_map()
		return true
	return false
