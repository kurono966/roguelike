extends RefCounted

# A bar of blocks, one a point: solid for what the player has, hollow for what
# is missing, so the hollow ones count the choices still to be made.

const LEVEL = UiPalette.INFO
const STAT = UiPalette.ACCENT

static func hue(key: String) -> Color:
	return LEVEL if key == "level" else UiPalette.CONNECTOR.get(key, STAT)

# next: how many of the missing blocks the choice on offer would fill.
static func draw(canvas: CanvasItem, at: Vector2, block: Vector2, have: int, need: int, color: Color, next := 0):
	for i in need:
		var rect = Rect2(at + Vector2(i * block.x, 0), Vector2(block.x - 2, block.y))
		if i < have:
			canvas.draw_rect(rect, Color(color, 0.62 * color.a))
		elif i < have + next:
			canvas.draw_rect(rect, UiPalette.TEXT)
		else:
			canvas.draw_rect(rect, Color(color, 0.12 * color.a))
			canvas.draw_rect(rect.grow(-0.5), Color(color, 0.8 * color.a), false, 1.0)

# Marks the goal; drawn rather than typed, so it never depends on the font.
static func draw_goal(canvas: CanvasItem, center: Vector2, radius := 5.0):
	canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(0, -radius), center + Vector2(radius, 0), center + Vector2(0, radius), center + Vector2(-radius, 0)]), UiPalette.ACCENT)
