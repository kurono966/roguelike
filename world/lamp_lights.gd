extends Node2D

# What the star lamps leave on the ground: bridges of light, points of a
# triangle, lures. All of it lies still, over the terrain and under every thing
# and creature on it; a small number says how many turns are left.

var campaign

func _ready():
	z_index = 2
	var unshaded = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded

func _process(_delta): queue_redraw()

func _draw():
	if campaign.main._is_on_world_map: return
	var lamps = campaign.lamps
	var glow: Color = lamps.TINT[lamps.BRIDGE]
	for cell in lamps.bridges:
		if not _known(cell): continue
		var corner = Vector2(cell) * 32
		draw_rect(Rect2(corner, Vector2(32, 32)), Color(0.05, 0.10, 0.14, 0.92))
		draw_rect(Rect2(corner, Vector2(32, 32)), Color(glow, 0.20))
		for i in 4: draw_rect(Rect2(corner + Vector2(2, 2 + i * 8), Vector2(28, 4)), Color(glow, 0.42 if lamps.bridges[cell].turns > lamps.FADING else 0.20))
		_turns_left(cell, lamps.bridges[cell].turns, glow)
	glow = lamps.TINT[lamps.SURVEY]
	if lamps.points.size() == 2: draw_line(_middle(lamps.points[0].cell), _middle(lamps.points[1].cell), Color(glow, 0.55), 2)
	for point in lamps.points:
		var at = _middle(point.cell)
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, -12), at + Vector2(12, 9), at + Vector2(-12, 9)]), Color(glow, 0.30))
		draw_polyline(PackedVector2Array([at + Vector2(0, -12), at + Vector2(12, 9), at + Vector2(-12, 9), at + Vector2(0, -12)]), glow, 2)
		_turns_left(point.cell, point.turns, glow)
	glow = lamps.TINT[lamps.LURE]
	for light in lamps.lights:
		if not _known(light.cell): continue
		var at = _middle(light.cell)
		draw_rect(Rect2(Vector2(light.cell) * 32, Vector2(32, 32)), Color(glow, 0.26))
		for way in 8: draw_line(at + Vector2.from_angle(way * PI / 4.0) * 9.0, at + Vector2.from_angle(way * PI / 4.0) * (15.0 if way % 2 == 0 else 12.0), glow, 2)
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, -7), at + Vector2(7, 0), at + Vector2(0, 7), at + Vector2(-7, 0)]), glow.lightened(0.5))
		_turns_left(light.cell, light.turns, glow)

func _middle(cell: Vector2i) -> Vector2: return Vector2(cell) * 32 + Vector2(16, 16)
func _known(cell: Vector2i) -> bool: return campaign.main._explored_tiles[cell.x][cell.y]

# In the lower corner, where most of it still shows beside whoever stands there.
func _turns_left(cell: Vector2i, turns: int, tint: Color):
	var font = ThemeDB.fallback_font
	var text = str(maxi(1, turns))
	var pos = Vector2(cell) * 32 + Vector2(30 - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x, 30)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, Color.BLACK)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, tint.lightened(0.4))
