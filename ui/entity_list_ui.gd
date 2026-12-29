extends Control

signal ui_visibility_changed

var main_node: Node2D
var panel: PanelContainer
var list_container: VBoxContainer
var is_visible: bool = false
var _refresh_remaining := 0.0
var _text_material := CanvasItemMaterial.new()

const TILE_SIZE = 32
const REST_HEIGHT = 20.0
const AFFINITY_HEIGHT = 20.0
const Mimic = preload("res://actors/enemy/mimic.gd")
const ELEMENT_NAMES = {
	"normal": "通常", "fire": "炎", "ice": "氷", "electric": "雷",
	"water": "水", "blunt": "打撃", "pierce": "刺突", "magic": "魔法",
}

func _ready():
	_text_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_apply_text_material(self)
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = true
	
	# Get main node reference
	main_node = get_tree().get_first_node_in_group("main")
	
	# Get references from scene
	panel = $Panel
	panel.add_theme_font_size_override("font_size", 16)
	panel.add_theme_stylebox_override("panel", _get_panel_style())
	UiPalette.style_heading($Panel/VBox/Header, "IN SIGHT")
	$Panel/VBox/Header.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	list_container = $Panel/VBox/ListContainer
	preload("res://ui/panel_drag.gd").attach(panel, $Panel/VBox/Header)

func _get_panel_style() -> StyleBox:
	return UiPalette.frame(10)

func open():
	if not main_node:
		main_node = get_tree().get_first_node_in_group("main")
	
	is_visible = true
	refresh_list()

func close():
	is_visible = false

func refresh_list():
	if not main_node:
		main_node = get_tree().get_first_node_in_group("main")
		if not main_node:
			return
	
	# Clear existing entries
	for child in list_container.get_children():
		child.queue_free()
	
	# Get player position
	var player = main_node.player
	if not player:
		return
	
	var player_grid = main_node.tile_map.local_to_map(player.position)
	
	# Collect all visible entities
	var entities = []
	
	var tree = get_tree()
	if not tree:
		return
		
	# Enemies
	for enemy in tree.get_nodes_in_group("enemies"):
		if main_node.visibility_manager and main_node.visibility_manager.is_entity_visible_to_player(enemy):
			entities.append({"type": "enemy", "entity": enemy, "name": _get_entity_name(enemy)})
	
	# NPCs
	for npc in tree.get_nodes_in_group("npcs"):
		if main_node.visibility_manager and main_node.visibility_manager.is_entity_visible_to_player(npc):
			entities.append({"type": "npc", "entity": npc, "name": _get_entity_name(npc)})
	
	# Allies
	for ally in tree.get_nodes_in_group("allies"):
		if main_node.visibility_manager and main_node.visibility_manager.is_entity_visible_to_player(ally):
			entities.append({"type": "ally", "entity": ally, "name": _get_entity_name(ally)})
	
	# Items
	for item in tree.get_nodes_in_group("items"):
		if item.visible and main_node.visibility_manager:
			var item_grid = main_node.tile_map.local_to_map(item.position)
			if item_grid.x >= 0 and item_grid.x < main_node.MAP_WIDTH and item_grid.y >= 0 and item_grid.y < main_node.MAP_HEIGHT:
				if main_node.visibility_manager.visible_tiles[item_grid.x][item_grid.y]:
					var item_name = "アイテム"
					if "item_data" in item and item.item_data and "name" in item.item_data:
						item_name = item.item_data.name
						if VillageLife.is_owned(item.item_data):
							item_name += "（%sの持ち物）" % VillageLife.owner_name_of(item.item_data)
					entities.append({"type": "item", "entity": item, "name": item_name})

	for fake in Mimic.hidden_in(main_node):
		if fake.visible and Mimic.prize(fake): entities.append({"type": "item", "entity": fake, "name": Mimic.false_name(Mimic.prize(fake))})

	# Wilderness objects that can still be used (decor stays out of the list)
	if main_node.world_objects:
		for obj in main_node.world_objects.get_visible_usable():
			entities.append({"type": "object", "entity": obj, "name": obj.get_display_name()})
	
	# Sort by distance
	entities.sort_custom(func(a, b):
		var rank_a = _attention_rank(a, player_grid)
		var rank_b = _attention_rank(b, player_grid)
		if rank_a != rank_b: return rank_a < rank_b
		var pos_a = main_node.tile_map.local_to_map(a.entity.position)
		var pos_b = main_node.tile_map.local_to_map(b.entity.position)
		var steps_a = MapDefinitions.steps(player_grid, pos_a)
		var steps_b = MapDefinitions.steps(player_grid, pos_b)
		if steps_a != steps_b: return steps_a < steps_b
		return player_grid.distance_squared_to(pos_a) < player_grid.distance_squared_to(pos_b)
	)
	
	if entities.is_empty():
		var empty_label = Label.new()
		empty_label.text = "辺りに気配はない。"
		empty_label.material = _text_material
		empty_label.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
		list_container.add_child(empty_label)
	else:
		# Only what fits below the map: in a crowd what is not next to you gets a
		# single line, and whatever still finds no place is counted at the foot.
		var room = _room_for_list()
		if not _fill(entities, player_grid, room, false): _fill(entities, player_grid, room, true)

# False if it did not all fit; nothing stays in the list then unless brief.
func _fill(entities: Array, player_grid: Vector2i, room: float, brief: bool) -> bool:
	var gap = list_container.get_theme_constant("separation")
	var made = []
	for i in entities.size():
		var entry = _create_entity_entry(entities[i], player_grid, brief and _attention_rank(entities[i], player_grid) > 1)
		list_container.add_child(entry)
		made.append(entry)
		room -= _height_of(entry) + gap
		var last = i == entities.size() - 1
		if room >= (0.0 if last else REST_HEIGHT + gap) or (brief and i == 0): continue
		if last and not brief and i == 0: continue # nothing to gain from a second try
		for extra in ([entry] if brief else made):
			list_container.remove_child(extra)
			extra.free()
		if brief: list_container.add_child(_make_rest_line(entities.slice(i)))
		return false
	return true

# How tall the rows may grow together: the list's foot stays where it is, and
# its head may rise to the map above it, or else to the top of the screen.
func _room_for_list() -> float:
	var foot = panel.get_parent_area_size().y * panel.anchor_bottom + panel.offset_bottom
	var top = 8.0
	var mine = panel.get_global_rect()
	var map = main_node.minimap_controller.panel_rect() if main_node.minimap_controller else Rect2()
	if map.has_area() and map.position.x < mine.end.x and map.end.x > mine.position.x and map.end.y < foot: top += map.end.y
	var frame = panel.get_theme_stylebox("panel").get_minimum_size().y + 2.0 * $Panel/VBox.get_theme_constant("separation")
	for part in [$Panel/VBox/Header, $Panel/VBox/Separator]: frame += part.get_combined_minimum_size().y
	return foot - top - frame

func _height_of(entry: Control) -> float:
	var width = panel.size.x - 2.0 * panel.get_theme_stylebox("panel").content_margin_left
	var height = 0.0
	for part in entry.get_children():
		if part is HFlowContainer: # its rows are only known once it has been laid out
			var line = 0.0
			var rows = 1
			var tall = 0.0
			for chip in part.get_children():
				var size_of = chip.get_combined_minimum_size()
				if line > 0.0 and line + size_of.x > width:
					rows += 1
					line = 0.0
				line += size_of.x + part.get_theme_constant("h_separation")
				tall = maxf(tall, size_of.y)
			height += rows * (tall + part.get_theme_constant("v_separation"))
		else: height += AFFINITY_HEIGHT if part is RichTextLabel else part.get_combined_minimum_size().y
	return height + entry.get_theme_constant("separation") * (entry.get_child_count() - 1)

func _make_rest_line(rest: Array) -> Label:
	var parts = []
	for group in [["敵", ["enemy"]], ["人", ["npc", "ally"]], ["品", ["item"]], ["設備", ["object"]]]:
		var n = rest.filter(func(data): return data.type in group[1]).size()
		if n > 0: parts.append("%s%d" % [group[0], n])
	var label = Label.new()
	label.set_meta("rest", rest.size())
	label.text = "ほか %d　（%s）" % [rest.size(), "・".join(parts)]
	label.custom_minimum_size.y = REST_HEIGHT
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	label.material = _text_material
	return label

func _get_entity_name(entity) -> String:
	# Use the same logic as the tooltip (X key look mode)
	var name_str = entity.name
	if "enemy_name" in entity and entity.enemy_name != "":
		name_str = entity.enemy_name
	
	# If still empty, try other properties
	if name_str == "" or name_str == "CharacterBody2D":
		if "display_name" in entity and entity.display_name != "":
			name_str = entity.display_name
		elif "entity_name" in entity and entity.entity_name != "":
			name_str = entity.entity_name
		elif "title" in entity and entity.title != "":
			name_str = entity.title
		elif "enemy_type" in entity and entity.enemy_type != "":
			name_str = entity.enemy_type
		elif "type" in entity and entity.type != "":
			name_str = str(entity.type)
	
	# Final fallback to class name if still empty
	if name_str == "" or name_str == "CharacterBody2D":
		var entity_class = entity.get_class()
		if entity_class.ends_with("GDScript"):
			entity_class = entity_class.substr(0, entity_class.length() - 8)
		name_str = entity_class
	
	return name_str

func _create_entity_entry(ent_data: Dictionary, player_grid: Vector2i, brief := false) -> Control:
	var entry = VBoxContainer.new()
	entry.add_theme_constant_override("separation", 1)
	var hbox = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	entry.add_child(hbox)
	
	# The creature or thing itself, as it looks on the map, in a thin frame
	# coloured by what it is to you (foe, resident, ally, item, landmark).
	hbox.add_child(_make_badge(ent_data))
	var worn = ent_data.entity.get_node_or_null("Sprite2D/StarSign")
	if worn: hbox.add_child(_make_sign(worn.texture))
	
	# Name
	var name_label = Label.new()
	name_label.text = ent_data.name
	if _attention_rank(ent_data, player_grid) == 0:
		name_label.text = "▶ " + name_label.text
	name_label.add_theme_color_override("font_color", UiPalette.TEXT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(name_label)
	
	# Distance
	var ent_grid = main_node.tile_map.local_to_map(ent_data.entity.position)
	var dist_label = Label.new()
	dist_label.text = "%dマス" % MapDefinitions.steps(player_grid, ent_grid) # as ranges are counted
	dist_label.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	hbox.add_child(dist_label)
	if brief:
		_apply_text_material(entry)
		return entry
	
	var entity = ent_data.entity
	if ent_data.type == "enemy" and maxi(absi(ent_grid.x - player_grid.x), absi(ent_grid.y - player_grid.y)) <= 1:
		var threat = Label.new()
		threat.text = "隣接 · 近接攻撃に注意"
		threat.add_theme_font_size_override("font_size", 14)
		threat.add_theme_color_override("font_color", UiPalette.BAD)
		entry.add_child(threat)
	if ent_data.type == "object" and maxi(absi(ent_grid.x - player_grid.x), absi(ent_grid.y - player_grid.y)) <= 1:
		var hint = Label.new()
		hint.text = "Enterで%s" % WorldObjectDefs.DEFS[entity.get_kind()].verb
		var whose = main_node.campaign.slumber.whose(entity) if main_node.campaign else ""
		if whose != "": hint.text += "（%s）" % whose
		hint.add_theme_font_size_override("font_size", 14)
		hint.add_theme_color_override("font_color", UiPalette.GOOD)
		entry.add_child(hint)
	if ent_data.type == "npc" and main_node.campaign:
		var mark = main_node.campaign.requests.mark_for(entity)
		if mark.is_empty() and main_node.campaign.works.trade_of(entity) != "": mark = [main_node.campaign.works.trade_of(entity), UiPalette.INFO]
		if mark.is_empty() and VillageTrade.is_shopkeeper(main_node, entity): mark = ["品物を商っている", UiPalette.INFO]
		if not mark.is_empty():
			var word = Label.new()
			word.name = "Request"
			word.text = mark[0]
			word.add_theme_font_size_override("font_size", 14)
			word.add_theme_color_override("font_color", mark[1])
			entry.add_child(word)
	var conditions = Conditions.of_creature(entity, main_node) if ent_data.type in ["enemy", "npc", "ally"] else []
	if not conditions.is_empty(): entry.add_child(_make_condition_row(conditions, ent_data.type == "enemy"))
	# Residents rarely have either; the empty line would only push the list up.
	var plain = ent_data.type == "npc" and entity.weaknesses.is_empty() and entity.resistances.is_empty()
	if not plain and ent_data.type != "item" and ("weaknesses" in entity or "resistances" in entity):
		var affinity_label = RichTextLabel.new()
		affinity_label.bbcode_enabled = true
		affinity_label.fit_content = true
		affinity_label.scroll_active = false
		affinity_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		affinity_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		affinity_label.add_theme_font_size_override("normal_font_size", 14)
		var weak = _format_elements(entity.weaknesses if "weaknesses" in entity else [])
		var resist = _format_elements(entity.resistances if "resistances" in entity else [])
		affinity_label.text = "[color=#c29a86]弱 %s[/color]　[color=#8fa3b8]耐 %s[/color]" % [weak, resist]
		entry.add_child(affinity_label)
	_apply_text_material(entry)
	return entry

# What the creature is suffering or enjoying, with the turns left. Coloured by
# what it means for you: a foe's trouble is good news, an ally's is not.
func _make_condition_row(conditions: Array, foe: bool) -> Control:
	var row = HFlowContainer.new()
	row.name = "Conditions"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("h_separation", 12)
	row.add_theme_constant_override("v_separation", 1)
	for condition in conditions:
		var kind = condition.kind
		if foe and kind != Conditions.MIXED: kind = Conditions.GOOD if kind == Conditions.BAD else Conditions.BAD
		var color = Conditions.color_of(kind)
		var chip = HBoxContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_theme_constant_override("separation", 5)
		chip.set_meta("condition", condition.id)
		var icon = TextureRect.new()
		icon.texture = Conditions.icon_texture(condition.icon, color)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.material = _text_material
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(icon)
		var parts = [[condition.name, color], [condition.short, UiPalette.TEXT_DIM]]
		if condition.turns > 0: parts.append(["あと%d" % condition.turns, UiPalette.TEXT])
		elif condition.turns == 0: parts.append(["次で切れる", UiPalette.TEXT])
		for part in parts:
			var label = Label.new()
			label.text = part[0]
			label.add_theme_font_size_override("font_size", 14)
			label.add_theme_color_override("font_color", part[1])
			chip.add_child(label)
		row.add_child(chip)
	return row

const BADGE_COLORS = {"enemy": UiPalette.BAD, "npc": UiPalette.INFO, "ally": UiPalette.GOOD, "item": UiPalette.ACCENT, "object": UiPalette.GOOD}

func _make_badge(ent_data: Dictionary) -> Control:
	var color: Color = BADGE_COLORS.get(ent_data.type, UiPalette.TEXT_DIM)
	var frame = PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.custom_minimum_size = Vector2(26, 26)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.02, 0.025, 0.9)
	style.border_color = Color(color.r, color.g, color.b, 0.75)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.set_content_margin_all(1)
	frame.add_theme_stylebox_override("panel", style)
	var texture = _entity_texture(ent_data.entity)
	if texture:
		var pic = TextureRect.new()
		pic.texture = texture
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pic.custom_minimum_size = Vector2(24, 24)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(pic)
	else:
		var dot = Label.new()
		dot.text = "◆" if ent_data.type in ["item", "object"] else "●"
		dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		dot.add_theme_font_size_override("font_size", 12)
		dot.add_theme_color_override("font_color", color)
		frame.add_child(dot)
	return frame

# What a keeper bears on its breast, large enough to read.
func _make_sign(sign_of_star: Texture2D) -> Control:
	var pic = TextureRect.new()
	pic.name = "StarSign"
	pic.texture = sign_of_star
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.custom_minimum_size = Vector2(28, 20)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pic

# The first frame of the entity's map sprite, or null when it is drawn by code.
func _entity_texture(entity) -> Texture2D:
	if not is_instance_valid(entity): return null
	var spr = entity.get_node_or_null("Sprite2D")
	if not (spr is Sprite2D) or spr.texture == null or not spr.visible: return null
	if spr.region_enabled or spr.hframes > 1 or spr.vframes > 1:
		var atlas = AtlasTexture.new()
		atlas.atlas = spr.texture
		if spr.region_enabled:
			atlas.region = spr.region_rect
		else:
			var size = spr.texture.get_size() / Vector2(spr.hframes, spr.vframes)
			atlas.region = Rect2(Vector2(spr.frame_coords) * size, size)
		return atlas
	return spr.texture

func _apply_text_material(node: Node):
	if node is Label or node is RichTextLabel:
		node.material = _text_material
	for child in node.get_children():
		_apply_text_material(child)

func _format_elements(elements: Array) -> String:
	var names = PackedStringArray()
	for element in elements:
		var element_name: String = ELEMENT_NAMES.get(element, str(element))
		if not names.has(element_name): names.append(element_name)
	return "・".join(names) if not names.is_empty() else "—"

func _attention_rank(data: Dictionary, player_grid: Vector2i) -> int:
	var grid = main_node.tile_map.local_to_map(data.entity.position)
	if main_node.target_manager and main_node.target_manager.is_active() and main_node.target_manager.keyboard_target_grid == grid:
		return 0
	if data.type == "enemy":
		return 1 if maxi(absi(grid.x - player_grid.x), absi(grid.y - player_grid.y)) <= 1 else 2
	return 3

func _process(delta):
	_refresh_remaining -= delta
	if _refresh_remaining > 0: return
	_refresh_remaining = 0.15
	refresh_list()
