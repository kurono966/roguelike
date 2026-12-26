class_name MinimapController
extends Node

const CellType = MapDefinitions.CellType
const MINIMAP_TILE_SIZE: int = 3
const MINIMAP_PADDING: int = 4
const MINIMAP_MARGIN: int = 12
const MINIMAP_TOP_OFFSET: int = 72

var _minimap_layer: CanvasLayer
var _minimap_panel: PanelContainer
var _minimap_texture_rect: TextureRect
var _minimap_image: Image
var _minimap_texture: ImageTexture
var _floor_label: Label
var _height_legend: Label
var _current_height_label: Label

var main_scene: Node2D

func setup(p_main_scene: Node2D):
	main_scene = p_main_scene
	_setup_minimap()

func _setup_minimap():
	var map_px_size = Vector2i(MapDefinitions.MAP_WIDTH * MINIMAP_TILE_SIZE, MapDefinitions.MAP_HEIGHT * MINIMAP_TILE_SIZE)

	_minimap_layer = CanvasLayer.new()
	_minimap_layer.layer = 110
	main_scene.add_child(_minimap_layer)

	_minimap_panel = PanelContainer.new()
	_minimap_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_minimap_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_minimap_panel.offset_right = -MINIMAP_MARGIN
	_minimap_panel.offset_top = MINIMAP_MARGIN + MINIMAP_TOP_OFFSET

	var panel_style = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.066, 0.064, 0.062, 0.9) # Very dark gray-blue, translucent
	panel_style.set_border_width_all(1)
	panel_style.border_color = Color(0.21, 0.2, 0.19, 1.0) # Muted metallic
	panel_style.set_corner_radius_all(2)
	panel_style.set_content_margin_all(8)
	_minimap_panel.add_theme_stylebox_override("panel", panel_style)
	_minimap_layer.add_child(_minimap_panel)

	var vbox = VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 6)
	_minimap_panel.add_child(vbox)

	var header_hbox = HBoxContainer.new()
	header_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(header_hbox)

	var map_title = Label.new()
	UiPalette.style_heading(map_title, "MAP")
	header_hbox.add_child(map_title)

	var spacer = Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_hbox.add_child(spacer)

	_floor_label = Label.new()
	_floor_label.text = "地上"
	_floor_label.add_theme_color_override("font_color", Color(0.9, 0.88, 0.85)) # Warm off-white
	header_hbox.add_child(_floor_label)
	map_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_floor_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preload("res://ui/panel_drag.gd").attach(_minimap_panel, header_hbox)

	var sep = ColorRect.new()
	sep.color = Color(0.21, 0.2, 0.19, 0.6)
	sep.custom_minimum_size = Vector2(0, 1)
	vbox.add_child(sep)

	_minimap_texture_rect = TextureRect.new()
	_minimap_texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap_texture_rect.custom_minimum_size = map_px_size
	_minimap_texture_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_minimap_texture_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	vbox.add_child(_minimap_texture_rect)
	_current_height_label = Label.new()
	_current_height_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_current_height_label)
	_height_legend = Label.new()
	_height_legend.text = "▲ 高地　・通常　▼ 低地\n勾配：黄 → 緑 → 青\n縞の崖：直接移動不可"
	_height_legend.add_theme_font_size_override("font_size", 12)
	_height_legend.add_theme_color_override("font_color", Color(0.78, 0.77, 0.72))
	vbox.add_child(_height_legend)

const WorldCell = MapDefinitions.WorldCell

func _get_minimap_tile_color(cell_type: int, is_visible: bool) -> Color:
	var base := Color(0.0, 0.0, 0.0, 0.0)
	match cell_type:
		CellType.WALL:
			base = Color(0.22, 0.22, 0.22, 1.0)
		CellType.WOOD_WALL:
			base = Color(0.48, 0.28, 0.12, 1.0)
		CellType.FLOOR:
			base = Color(0.48, 0.48, 0.48, 1.0)
		CellType.PLANK_FLOOR:
			base = Color(0.50, 0.36, 0.22, 1.0)
		CellType.WATER:
			base = Color(0.20, 0.35, 0.75, 1.0)
		CellType.LAVA:
			base = Color(0.72, 0.22, 0.06, 1.0)
		CellType.GRASS:
			base = Color(0.25, 0.55, 0.25, 1.0)
		CellType.STAIRS:
			base = Color(0.92, 0.86, 0.20, 1.0)
		CellType.STAIRS_BLUE:
			base = Color(0.25, 0.60, 1.00, 1.0)
		CellType.STAIRS_GREEN:
			base = Color(0.25, 0.90, 0.45, 1.0)
		CellType.STAIRS_RED:
			base = Color(1.00, 0.42, 0.28, 1.0)
		CellType.STAIRS_PURPLE:
			base = Color(0.72, 0.45, 1.00, 1.0)
		CellType.STAIRS_GOLD:
			base = Color(0.95, 0.74, 0.25, 1.0)
		_:
			base = Color(0.40, 0.40, 0.40, 1.0)

	if is_visible:
		return base.lightened(0.25)
	return base.darkened(0.35)

func _get_world_minimap_tile_color(cell_type: int) -> Color:
	# Same palette as the world map itself.
	return WorldMapTiles.minimap_color(cell_type)

func update_minimap():
	if not _minimap_texture_rect:
		return

	var map_w = MapDefinitions.MAP_WIDTH
	var map_h = MapDefinitions.MAP_HEIGHT

	if _minimap_image == null or _minimap_image.get_width() != map_w or _minimap_image.get_height() != map_h:
		_minimap_image = Image.create(map_w, map_h, false, Image.FORMAT_RGBA8)
		_minimap_texture = ImageTexture.create_from_image(_minimap_image)
		_minimap_texture_rect.texture = _minimap_texture

	var is_world = main_scene._is_on_world_map
	_height_legend.visible = ElevationMap.ENABLED and not is_world
	_current_height_label.visible = ElevationMap.ENABLED and not is_world

	for x in range(map_w):
		for y in range(map_h):
			var color = Color(0.0, 0.0, 0.0, 0.82)
			if is_world:
				color = _get_world_minimap_tile_color(main_scene._world_map_data[x][y])
			else:
				if main_scene._explored_tiles[x][y]:
					var is_visible = main_scene._visible_tiles[x][y]
					color = _get_minimap_tile_color(main_scene._map_data[x][y], is_visible)
					if ElevationMap.is_land(main_scene._map_data[x][y]) and not main_scene._is_stairs_cell(main_scene._map_data[x][y]):
						var height = main_scene.get_tile_height(Vector2i(x, y))
						if height == ElevationMap.LOW: color = color.darkened(0.3).lerp(Color(0.12, 0.27, 0.46), 0.25)
						elif height == ElevationMap.HIGH: color = color.lightened(0.25).lerp(Color(0.75, 0.62, 0.32), 0.2)
			_minimap_image.set_pixel(x, y, color)

	if is_instance_valid(main_scene.player):
		var p = main_scene.tile_map.local_to_map(main_scene.player.position)
		if p.x >= 0 and p.x < map_w and p.y >= 0 and p.y < map_h:
			_minimap_image.set_pixel(p.x, p.y, Color(1.0, 0.2, 0.2, 1.0))
			_current_height_label.text = "現在：%s" % ["▼ 低地", "・通常", "▲ 高地"][main_scene.get_movement_height(p)]

	_minimap_texture.update(_minimap_image)

# Where the panel lies on the screen; empty while it is not shown.
func panel_rect() -> Rect2:
	return _minimap_panel.get_global_rect() if _minimap_panel and _minimap_panel.is_visible_in_tree() else Rect2()

func update_floor_label(floor_str: String):
	if _floor_label:
		_floor_label.text = floor_str
