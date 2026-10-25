extends Node2D

var campaign

func _ready():
	z_index = 85
	var unshaded = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded

func _process(_delta): queue_redraw()

func _draw():
	if campaign.main._is_on_world_map or campaign.main._current_branch != campaign.FINAL_BRANCH: return
	for cell in campaign.warning_cells:
		if not _visible(cell): continue
		draw_rect(Rect2(Vector2(cell) * 32 + Vector2(1, 1), Vector2(30, 30)), Color(1, 0.25, 0.12, 0.5))
		draw_rect(Rect2(Vector2(cell) * 32 + Vector2(1, 1), Vector2(30, 30)), Color("fff0b3"), false, 2)
	_marker(campaign.FURNACE, "◎", "鎮まった炉" if campaign.furnace_quiet else "深層の炉", Color("fff0b3"))
	for index in range(campaign.PYLON_CELLS.size()):
		_marker(campaign.PYLON_CELLS[index], "◇", "増幅装置 · Enter" if campaign.pylons[index] else "停止済み", Color("ffa88b") if campaign.pylons[index] else Color("b3d2e5"))

func _visible(cell: Vector2i) -> bool:
	return campaign.main._is_grid_in_bounds(cell) and campaign.main._visible_tiles[cell.x][cell.y]

func _marker(cell: Vector2i, glyph: String, caption: String, color: Color):
	if not _visible(cell): return
	var pos = Vector2(cell) * 32
	var font = ThemeDB.fallback_font
	draw_string_outline(font, pos + Vector2(2, 27), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, 5, Color.BLACK)
	draw_string(font, pos + Vector2(2, 27), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, color)
	draw_string_outline(font, pos + Vector2(-25, -8), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 5, Color.BLACK)
	draw_string(font, pos + Vector2(-25, -8), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, color)
