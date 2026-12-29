class_name TargetManager
extends Node

var main_node: Node2D
var tile_map: TileMap

# Targeting State
var targeting_item = null
var targeting_skill = null
var targeting_is_ranged_weapon = false
var targeting_range = 0
var source_pos = Vector2.ZERO
var line_mode = false # For raycasts like wands/arrows
var aoe_radius = 0 # For explosions
var targeting_look: bool = false
var targeting_talk: bool = false
var targeting_travel: bool = false # looking over the world map for somewhere to go (Travel)

# Cursor
var keyboard_target_grid = Vector2i.ZERO
# What the camera is centred on while the keys look over the world map, which
# is wider than the screen; null: the player, as always.
var view_center = null

# Visuals
var cursor_sprite: Sprite2D
var path_line: Line2D
var aoe_sprite: Sprite2D # Optional
var pointer_polygon: Polygon2D
var range_label: Label

const TILE_SIZE = 32 # Assuming 32, or use MapDefinitions
const Mimic = preload("res://actors/enemy/mimic.gd")

func setup(main: Node2D):
	main_node = main
	tile_map = main.tile_map
	_create_visuals()

func _create_visuals():
	# Cursor - Simple box or crosshair
	cursor_sprite = Sprite2D.new()
	# Use a placeholder texture or create one on the fly if needed. 
	# For now, create a simple ColorRect based sprite or load if available.
	# We'll use a simple CanvasItem draw in _draw instead? No, Sprite is easier to manage.
	# Let's try to load the common selector if it exists, otherwise visible rect.
	# Assuming 'res://assets/ui/selector.png' exists. If not, we use a colored rect.
	if ResourceLoader.exists("res://assets/ui/selector.png"):
		cursor_sprite.texture = load("res://assets/ui/selector.png")
	else:
		# Create a placeholder texture
		var img = Image.create(TILE_SIZE, TILE_SIZE, false, Image.FORMAT_RGBA8)
		img.fill(Color(1, 1, 0, 0.5))
		cursor_sprite.texture = ImageTexture.create_from_image(img)
		
	cursor_sprite.visible = false
	cursor_sprite.z_index = 100 # On top
	add_child(cursor_sprite)
	
	# Dynamic target pointer (v)
	pointer_polygon = Polygon2D.new()
	# Relative coordinates: tip is at (0, 0), top-left at (-6, -10), top-right at (6, -10)
	pointer_polygon.polygon = PackedVector2Array([
		Vector2(-6, -10),
		Vector2(6, -10),
		Vector2(0, 0)
	])
	pointer_polygon.color = Color(1.0, 0.25, 0.25) # Default Red
	pointer_polygon.z_index = 1 # Drawn above the cursor sprite
	
	# Add black outline to the pointer for high contrast
	var pointer_outline = Line2D.new()
	pointer_outline.points = PackedVector2Array([
		Vector2(-6, -10),
		Vector2(6, -10),
		Vector2(0, 0),
		Vector2(-6, -10)
	])
	pointer_outline.width = 1.0
	pointer_outline.default_color = Color(0, 0, 0, 0.8) # Semi-transparent black outline
	pointer_polygon.add_child(pointer_outline)
	
	cursor_sprite.add_child(pointer_polygon)
	
	# Path Line
	path_line = Line2D.new()
	path_line.width = 2.0
	path_line.default_color = Color(1, 0, 0, 0.5)
	path_line.visible = false
	path_line.z_index = 99
	add_child(path_line)

	range_label = Label.new()
	var text_material = CanvasItemMaterial.new()
	text_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	range_label.material = text_material
	range_label.visible = false
	range_label.z_index = 101
	range_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	range_label.add_theme_font_size_override("font_size", 24)
	range_label.add_theme_color_override("font_outline_color", Color.BLACK)
	range_label.add_theme_constant_override("outline_size", 5)
	add_child(range_label)

func start_targeting(source_position: Vector2, range_val: int, item=null, skill_id=null, is_ranged=false, aoe=0, line=false):
	targeting_look = false
	targeting_talk = false
	targeting_item = item
	targeting_skill = skill_id
	targeting_is_ranged_weapon = is_ranged
	targeting_range = range_val
	source_pos = source_position
	aoe_radius = aoe
	line_mode = line
	
	# Initial cursor position logic
	var player_grid = tile_map.local_to_map(source_position)
	keyboard_target_grid = player_grid
	
	# Auto-target nearest visible enemy
	var enemies = get_tree().get_nodes_in_group("enemies")
	var nearest_enemy = null
	var min_dist = INF
	
	for enemy in enemies:
		if is_instance_valid(enemy) and main_node.has_method("_can_player_recognize_entity") and main_node._can_player_recognize_entity(enemy):
			var e_grid = tile_map.local_to_map(enemy.position)
			# By steps, as the range is; of several as near the one straight ahead.
			var dist = MapDefinitions.steps(player_grid, e_grid) * 1000 + player_grid.distance_squared_to(e_grid)
			
			if dist < min_dist:
				min_dist = dist
				nearest_enemy = enemy
	
	if nearest_enemy:
		keyboard_target_grid = tile_map.local_to_map(nearest_enemy.position)
		
	_update_visuals()
	
	# Set game state in Main
	main_node.set("_current_game_state", 2) 
	

func start_look_targeting(source_position: Vector2):
	targeting_travel = false
	targeting_look = true
	source_pos = source_position
	
	# Initial cursor position logic (player's tile)
	var player_grid = tile_map.local_to_map(source_position)
	keyboard_target_grid = player_grid
	
	# Look for nearest target in "enemies", "npcs", "allies" (nobody is on the world map)
	var targets = [] if main_node._is_on_world_map else get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("npcs") + get_tree().get_nodes_in_group("allies")
	var nearest_target = null
	var min_dist_sq = 999999.0
	
	for target in targets:
		if is_instance_valid(target) and target != main_node.player:
			if main_node.has_method("_can_player_recognize_entity") and main_node._can_player_recognize_entity(target):
				var t_grid = tile_map.local_to_map(target.position)
				var d_sq = Vector2(player_grid).distance_squared_to(Vector2(t_grid))
				
				if d_sq < min_dist_sq:
					min_dist_sq = d_sq
					nearest_target = target
	
	if nearest_target:
		keyboard_target_grid = tile_map.local_to_map(nearest_target.position)
		
	_update_visuals()
	
	# Set game state to TARGETING (2)
	main_node.set("_current_game_state", 2)
	
	# Force updating tooltip immediately so user sees the info of the focused target right away!
	main_node._update_tooltip()
	

func start_talk_targeting(source_position: Vector2):
	targeting_talk = true
	source_pos = source_position
	
	# Initial cursor position logic (player's tile or nearest NPC/Ally)
	var player_grid = tile_map.local_to_map(source_position)
	keyboard_target_grid = player_grid
	
	# Look for nearest target in "npcs" and "allies"
	var targets = get_tree().get_nodes_in_group("npcs") + get_tree().get_nodes_in_group("allies")
	var nearest_target = null
	var min_dist_sq = 999999.0
	
	for target in targets:
		if is_instance_valid(target) and target != main_node.player:
			if main_node.has_method("_can_player_recognize_entity") and main_node._can_player_recognize_entity(target):
				var t_grid = tile_map.local_to_map(target.position)
				var d_sq = Vector2(player_grid).distance_squared_to(Vector2(t_grid))
				
				if d_sq < min_dist_sq:
					min_dist_sq = d_sq
					nearest_target = target
	
	if nearest_target:
		keyboard_target_grid = tile_map.local_to_map(nearest_target.position)
		
	_update_visuals()
	
	# Set game state to TARGETING (2)
	main_node.set("_current_game_state", 2)
	
	# Force updating tooltip
	if main_node.has_method("_update_tooltip"):
		main_node._update_tooltip()
	

func cancel_targeting():
	view_center = null
	targeting_travel = false
	targeting_item = null
	targeting_skill = null
	targeting_look = false
	targeting_talk = false
	cursor_sprite.visible = false
	path_line.visible = false
	range_label.visible = false
	targeting_is_ranged_weapon = false
	
	# Restore Game State to PLAYER_TURN (0)
	main_node.set("_current_game_state", 0) 
	
	# Clear tooltip position override and hide tooltip
	if GameUI:
		if GameUI.has_method("hide_tooltip"):
			GameUI.hide_tooltip()
		if "tooltip_override_position" in GameUI:
			GameUI.tooltip_override_position = null
			

func move_cursor(direction: Vector2i):
	keyboard_target_grid = _on_map(keyboard_target_grid + direction)
	if targeting_look and main_node._is_on_world_map: view_center = get_target_pos_global()
	_update_visuals()

func point_at(cell: Vector2i):
	keyboard_target_grid = _on_map(cell)
	_update_visuals()

# While what was aimed is on its way.
func hide_cursor():
	for part in [cursor_sprite, path_line, range_label]: part.visible = false

func update_cursor_mouse(global_pos: Vector2):
	keyboard_target_grid = _on_map(tile_map.local_to_map(global_pos))
	_update_visuals()

# There is nothing beyond the edge of the world map; from a local map one looks
# on into the neighbouring land.
func _on_map(cell: Vector2i) -> Vector2i:
	if not main_node._is_on_world_map: return cell
	return cell.clamp(Vector2i.ZERO, Vector2i(MapDefinitions.MAP_WIDTH - 1, MapDefinitions.MAP_HEIGHT - 1))

func _update_visuals():
	cursor_sprite.visible = true
	var target_pixel_pos = Vector2(keyboard_target_grid) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	cursor_sprite.position = target_pixel_pos
	var out_of_range = is_target_out_of_range()
	var insufficient_resources = false
	cursor_sprite.modulate = Color(1.0, 0.35, 0.35, 0.8) if out_of_range else Color.WHITE
	range_label.visible = is_attack_targeting()
	range_label.position = target_pixel_pos + Vector2(20, -38)
	range_label.text = "%s  %d / %dマス" % ["射程外" if out_of_range else "射程内", get_target_distance(), targeting_range]
	if targeting_skill is Dictionary and targeting_skill.has("lamp"):
		range_label.text += "\n%s %s" % [targeting_skill.name, targeting_skill.lamp.charge_text()]
	elif targeting_skill is Dictionary:
		var mp_cost = int(targeting_skill.get("mp_cost", 0))
		var hp_cost = int(targeting_skill.get("hp_cost", 0))
		var blood = LinkEffects.blood_price(main_node.player, mp_cost, hp_cost)
		range_label.text += "\n消費 MP %d / HP %d" % [mini(mp_cost, main_node.player.mp) if blood > 0 else mp_cost, hp_cost + maxi(0, blood)]
		if blood < 0:
			insufficient_resources = true
			range_label.text += " · MP不足"
		elif main_node.player.hp <= hp_cost:
			insufficient_resources = true
			range_label.text += " · HP不足"
	if aoe_radius > 0:
		range_label.text += "\n効果範囲 %d×%dマス" % [aoe_radius * 2 + 1, aoe_radius * 2 + 1]
	if targeting_skill is Dictionary and targeting_skill.has("delay"):
		range_label.text += "\n%dターン後に発動" % targeting_skill.delay
	var set_down = targeting_skill is Dictionary and targeting_skill.has("delay")
	var needs_sight = line_mode or targeting_skill is Dictionary and targeting_skill.get("type", "") == "point" and not set_down and main_node.place_art(targeting_skill) == null
	if needs_sight and main_node._is_grid_in_bounds(keyboard_target_grid) and main_node._visible_tiles[keyboard_target_grid.x][keyboard_target_grid.y] and not main_node._has_line_of_sight(tile_map.local_to_map(source_pos), keyboard_target_grid):
		range_label.text += "\n見通しなし · 射線を確認"
	var turned = main_node.CrystalWard.warning(main_node, targeting_skill, keyboard_target_grid, aoe_radius) if targeting_skill is Dictionary and not out_of_range else ""
	if turned != "": range_label.text += "\n" + turned
	# Skills whose use depends on what is there say beforehand what they would do.
	var art = main_node.place_art(targeting_skill) if targeting_skill is Dictionary else null
	var why = ""
	if art != null and not out_of_range:
		why = art.refusal(main_node, targeting_skill, keyboard_target_grid)
		range_label.text += "\n" + (why if why != "" else art.promise(main_node, targeting_skill, keyboard_target_grid))
	elif set_down and not out_of_range:
		why = main_node.campaign.arts.refusal(targeting_skill, keyboard_target_grid)
		if why != "": range_label.text += "\n" + why
	# The tooltip opens right below: further lines go upwards, not under it.
	range_label.position.y -= maxi(0, range_label.text.count("\n") - 1) * (range_label.get_line_height() + range_label.get_theme_constant("line_spacing"))
	if art != null and why == "" and targeting_skill.has("lamp") and main_node.campaign.lamps.comes_back(targeting_skill.lamp, keyboard_target_grid): turned = "back"
	range_label.add_theme_color_override("font_color", Color("ffaca6") if out_of_range or insufficient_resources or why != "" or turned != "" else Color("d0ffdb"))
	
	if line_mode:
		path_line.visible = true
		path_line.clear_points()
		# From source center
		var src_center = source_pos + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
		path_line.add_point(src_center)
		path_line.add_point(target_pixel_pos)
		
		# Valid range color check
		if out_of_range:
			path_line.default_color = Color(1.0, 0.25, 0.2, 0.9)
		else:
			path_line.default_color = Color(1, 0, 0, 0.5)
	else:
		path_line.visible = false

	# Update pointer color based on context
	if is_instance_valid(pointer_polygon):
		# On the world map it would cover the names written above the places.
		pointer_polygon.visible = not main_node._is_on_world_map
		if targeting_talk:
			pointer_polygon.color = Color(0.25, 1.0, 0.25) # Green for talk
		elif targeting_look:
			# If looking, check what's there
			var target_entity = null
			for entity in get_tree().get_nodes_in_group("entities"):
				if is_instance_valid(entity) and entity != main_node.player and not entity.is_in_group("items") and main_node._can_player_recognize_entity(entity): # its colour gives nobody away
					var e_grid = tile_map.local_to_map(entity.position)
					if e_grid == keyboard_target_grid:
						target_entity = entity
						break
			
			if target_entity:
				if target_entity.is_in_group("enemies"):
					pointer_polygon.color = Color(1.0, 0.25, 0.25) # Red for enemies
				elif target_entity.is_in_group("allies") or target_entity.is_in_group("npcs"):
					pointer_polygon.color = Color(0.25, 1.0, 0.25) # Green for allies
				else:
					pointer_polygon.color = Color(1.0, 0.85, 0.1) # Gold
			else:
				# Check if there is an item
				var has_item = false
				for item in get_tree().get_nodes_in_group("items") + Mimic.hidden_in(main_node):
					if is_instance_valid(item):
						var i_grid = tile_map.local_to_map(item.position)
						if i_grid == keyboard_target_grid:
							has_item = true
							break
				if has_item:
					pointer_polygon.color = Color(1.0, 0.85, 0.1) # Gold for items
				else:
					pointer_polygon.color = Color(0.2, 0.75, 1.0) # Blue/cyan for empty ground
		else:
			# General skill/item/ranged weapon targeting
			# Check if target is out of range
			if out_of_range:
				pointer_polygon.color = Color(1.0, 0.25, 0.2)
			else:
				# Within range: check what kind of entity we are targeting
				var target_entity = null
				for entity in get_tree().get_nodes_in_group("entities"):
					if is_instance_valid(entity) and entity != main_node.player and not entity.is_in_group("items") and main_node._can_player_recognize_entity(entity):
						var e_grid = tile_map.local_to_map(entity.position)
						if e_grid == keyboard_target_grid:
							target_entity = entity
							break
				
				if target_entity:
					if target_entity.is_in_group("enemies"):
						pointer_polygon.color = Color(1.0, 0.15, 0.15) # Strong Red for enemy targets
					elif target_entity.is_in_group("allies") or target_entity.is_in_group("npcs"):
						pointer_polygon.color = Color(0.25, 1.0, 0.25) # Green for allies
					else:
						pointer_polygon.color = Color(1.0, 0.6, 0.1) # Orange
				else:
					pointer_polygon.color = Color(1.0, 0.6, 0.1) # Orange/yellow for empty ground/AOE

	# Inspection and attack cursors share the same target information panel.
	if is_active() and main_node and main_node.has_method("_update_tooltip"):
		main_node._update_tooltip()

func is_attack_targeting() -> bool:
	return not targeting_look and not targeting_talk and (targeting_item != null or targeting_skill != null)

func get_target_distance() -> int:
	return MapDefinitions.steps(tile_map.local_to_map(source_pos), keyboard_target_grid)

func is_target_out_of_range() -> bool:
	return is_attack_targeting() and get_target_distance() > targeting_range

func _process(delta: float):
	if is_instance_valid(pointer_polygon) and is_instance_valid(cursor_sprite) and cursor_sprite.visible:
		# Held still just above the tile: markers do not bob or pulse.
		pointer_polygon.position = Vector2(0, -TILE_SIZE / 2.0 - 10.0)

func get_target_pos_global() -> Vector2:
	return Vector2(keyboard_target_grid) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)

func is_active() -> bool:
	return targeting_item != null or targeting_skill != null or targeting_look or targeting_talk
