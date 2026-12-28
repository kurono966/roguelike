extends RefCounted

const Credit = preload("res://world/credit.gd")
const MAX_CHARGE = 3
const SEARCH_RADIUS = 6

static func act(enemy, main) -> bool:
	if enemy.flame_charge >= MAX_CHARGE or enemy.fear >= 50: return false
	var origin: Vector2i = main.tile_map.local_to_map(enemy.position)
	var sources: Array = []
	for cell in main._burning_grass:
		if origin.distance_to(cell) <= SEARCH_RADIUS and main._has_line_of_sight(origin, cell):
			sources.append({"cell": cell, "torch": null})
	for torch in main.get_tree().get_nodes_in_group("torches"):
		if not is_instance_valid(torch) or torch.is_queued_for_deletion(): continue
		var cell: Vector2i = main.tile_map.local_to_map(torch.position)
		if origin.distance_to(cell) <= SEARCH_RADIUS and main._has_line_of_sight(origin, cell):
			sources.append({"cell": cell, "torch": torch})
	sources.sort_custom(func(a, b): return origin.distance_squared_to(a.cell) < origin.distance_squared_to(b.cell))
	var best_path: Array = []
	for source in sources:
		var offset: Vector2i = source.cell - origin
		if absi(offset.x) + absi(offset.y) <= 1:
			if source.torch != null:
				source.torch.remove_from_group("torches")
				source.torch.hide()
				source.torch.queue_free()
			else:
				main._burning_grass.erase(source.cell)
			enemy.flame_charge += 1
			enemy.attack_power += 2
			enemy.queue_redraw()
			if main._can_player_recognize_entity(enemy):
				_log(main, "燭台喰いが火を飲み込んだ！ 蓄火 %d/3・攻撃力＋2" % enemy.flame_charge)
			main._calculate_fov()
			main._draw_map()
			return true
		# Torches sit on walls: navigate to a reachable neighbor, not the wall.
		for direction in [Vector2i.ZERO, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var goal: Vector2i = source.cell + direction
			if not main._astar_grid.region.has_point(goal) or main._astar_grid.is_point_solid(goal): continue
			var path: Array = main._astar_grid.get_id_path(origin, goal)
			if path.size() > 1 and (best_path.is_empty() or path.size() < best_path.size()): best_path = path
	if best_path.size() > 1:
		return await main._try_move_character(enemy, Vector2(best_path[1] - origin))
	return false

static func release_fire(enemy, main):
	if enemy.flame_charge <= 0: return
	var center: Vector2i = main.tile_map.local_to_map(enemy.position)
	var radius = 2 if enemy.flame_charge == MAX_CHARGE else 1
	for x in range(center.x - radius, center.x + radius + 1):
		for y in range(center.y - radius, center.y + radius + 1):
			var cell = Vector2i(x, y)
			if not main._is_grid_in_bounds(cell) or not main._has_line_of_sight(center, cell): continue
			var terrain = main._map_data[x][y]
			if not main.hazard_manager.fuel_at(cell).is_empty():
				main._ignite_grass(cell)
			elif terrain in [MapDefinitions.CellType.FLOOR, MapDefinitions.CellType.ASH] and not main._burning_grass.has(cell):
				main._burning_grass[cell] = Credit.mark(main, {"turns_remaining": 2 + enemy.flame_charge, "spread_chance": 30, "temporary_floor": true})
	if main._can_player_recognize_entity(enemy):
		_log(main, "燭台喰いの腹から火が溢れた！ 周囲%dマスに残り火" % radius)
	main._draw_map()

static func _log(main, message: String):
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(message, Color.ORANGE)
