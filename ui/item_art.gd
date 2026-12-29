class_name ItemArt
extends RefCounted

# How an item looks on an inventory grid: one merged body per item with a
# rarity edge, and its connector ports as half discs set into the outline.
# Two linked ports meet across the seam and close into one full disc.
# Used by the grid cells, the drag preview and the connector summary.

const RARITY_EDGES = [
	Color(0.46, 0.44, 0.40), # 通常
	Color(0.52, 0.68, 0.50), # 上質
	Color(0.50, 0.64, 0.84), # 希少
	Color(0.70, 0.54, 0.86), # 英雄
	Color(0.90, 0.74, 0.40), # 伝説
]
const PRISM_BANDS = ["red", "yellow", "blue", "purple"]

static func port_color(color: String) -> Color:
	if color == ConnectorRules.PRISM:
		return Color(0.88, 0.87, 0.84)
	return UiPalette.CONNECTOR.get(color, Color.WHITE)

# Hue from the name keeps items recognisable; low saturation keeps them a set.
static func body_color(item: BaseItem) -> Color:
	var code = item.name.hash()
	var hue = Color((code & 0xFF) / 255.0, ((code >> 8) & 0xFF) / 255.0, ((code >> 16) & 0xFF) / 255.0).h
	return Color.from_hsv(hue, 0.30, 0.36, 0.95)

static func edge_color(item: BaseItem) -> Color:
	if not item.is_equippable():
		return body_color(item).lightened(0.22)
	return RARITY_EDGES[clampi(item.rarity, 0, RARITY_EDGES.size() - 1)]

# The body: cell fills, a bevel and the rarity edge along the outline only.
static func draw_body(canvas: CanvasItem, item: BaseItem, cs: float, alpha := 1.0):
	var body = body_color(item)
	body.a *= alpha
	var edge = edge_color(item)
	edge.a *= alpha
	var light = Color(1, 1, 1, 0.10 * alpha)
	var shade = Color(0, 0, 0, 0.28 * alpha)
	var cells = {}
	for cell in item.shape: cells[cell] = true
	for cell in item.shape:
		var r = Rect2(Vector2(cell) * cs, Vector2(cs, cs))
		canvas.draw_rect(r, body)
	for cell in item.shape:
		var o = Vector2(cell) * cs
		if not cells.has(cell + Vector2i.UP):
			canvas.draw_rect(Rect2(o + Vector2(0, 2), Vector2(cs, 1)), light)
		if not cells.has(cell + Vector2i.LEFT):
			canvas.draw_rect(Rect2(o + Vector2(2, 0), Vector2(1, cs)), light)
		if not cells.has(cell + Vector2i.DOWN):
			canvas.draw_rect(Rect2(o + Vector2(0, cs - 3), Vector2(cs, 1)), shade)
		if not cells.has(cell + Vector2i.RIGHT):
			canvas.draw_rect(Rect2(o + Vector2(cs - 3, 0), Vector2(1, cs)), shade)
	for cell in item.shape:
		var o = Vector2(cell) * cs
		if not cells.has(cell + Vector2i.UP): canvas.draw_rect(Rect2(o, Vector2(cs, 2)), edge)
		if not cells.has(cell + Vector2i.DOWN): canvas.draw_rect(Rect2(o + Vector2(0, cs - 2), Vector2(cs, 2)), edge)
		if not cells.has(cell + Vector2i.LEFT): canvas.draw_rect(Rect2(o, Vector2(2, cs)), edge)
		if not cells.has(cell + Vector2i.RIGHT): canvas.draw_rect(Rect2(o + Vector2(cs - 2, 0), Vector2(2, cs)), edge)

	if item.effects.has("grains"): _draw_grains(canvas, item, cs, alpha)

# What is left in a star lamp: a dot for every grain it can hold, along the foot.
static func _draw_grains(canvas: CanvasItem, item: BaseItem, cs: float, alpha: float):
	var full = maxi(1, int(item.effects.get("full", 1)))
	var width = item.get_width() * cs
	var gap = minf(cs * 0.17, (width - 6.0) / full)
	var start = Vector2((width - gap * (full - 1)) / 2.0, item.get_height() * cs - cs * 0.17)
	for i in full:
		var at = start + Vector2(gap * i, 0)
		canvas.draw_circle(at, gap * 0.42, Color(0, 0, 0, 0.6 * alpha))
		canvas.draw_circle(at, gap * 0.3, Color(1.0, 0.93, 0.66, alpha) if i < int(item.effects.grains) else Color(0.42, 0.40, 0.36, alpha))

# `linked` holds the ports (by ConnectorRules.port_key in grid space, from
# `origin`) that are part of a link; the rest are drawn open.
static func draw_ports(canvas: CanvasItem, item: BaseItem, cs: float, linked: Dictionary = {}, origin := Vector2i.ZERO, alpha := 1.0):
	for port in item.connectors:
		var cell: Vector2i = port.get("cell", Vector2i.ZERO)
		var direction: Vector2i = port.get("direction", Vector2i.UP)
		var key = ConnectorRules.port_key(origin + cell, direction)
		var center = (Vector2(cell) + Vector2(0.5, 0.5) + Vector2(direction) * 0.5) * cs
		draw_port(canvas, center, Vector2(direction), str(port.get("color", "")), linked.has(key), cs * 0.17, alpha)

# One port: a half disc on the inner side of the edge at `center`.
static func draw_port(canvas: CanvasItem, center: Vector2, facing: Vector2, color: String, is_linked: bool, radius: float, alpha := 1.0):
	var start = facing.angle() + PI * 0.5
	var tint = port_color(color)
	var fill: Color = tint if is_linked else tint.darkened(0.62)
	fill.a = alpha
	if color == ConnectorRules.PRISM:
		for band in PRISM_BANDS.size():
			var band_color: Color = port_color(PRISM_BANDS[band])
			if not is_linked: band_color = band_color.darkened(0.45)
			band_color.a = alpha
			var a0 = start + PI * band / PRISM_BANDS.size()
			canvas.draw_colored_polygon(_wedge(center, radius, a0, a0 + PI / PRISM_BANDS.size()), band_color)
	else:
		canvas.draw_colored_polygon(_wedge(center, radius, start, start + PI), fill)
	var ring: Color = tint.lightened(0.35) if is_linked else tint
	ring.a = alpha
	canvas.draw_arc(center, radius, start, start + PI, 10, ring, 1.6 if is_linked else 1.4, true)
	if is_linked:
		var inner = center - facing * radius * 0.42
		canvas.draw_circle(inner, radius * 0.22, Color(1, 1, 1, 0.75 * alpha))

static func _wedge(center: Vector2, radius: float, a0: float, a1: float) -> PackedVector2Array:
	var points = PackedVector2Array([center])
	var steps = 8
	for i in steps + 1:
		var a = lerpf(a0, a1, float(i) / steps)
		points.append(center + Vector2(cos(a), sin(a)) * radius)
	return points
