extends Node2D

var _elapsed = 0.0
var _frame = 0

func _init():
	# Above elevation/vegetation (1), below dropped items (4) and actors (5).
	z_index = 2

# For a tile where the thing that stands there burns, too: before it, not behind.
static func on(main, cell: Vector2i) -> Node2D:
	var fire = new()
	fire.position = Vector2(cell) * MapDefinitions.TILE_SIZE
	if main.world_objects and main.world_objects.burnable_at(cell): fire.z_index = main.world_objects.z_index
	return fire

func _process(delta: float):
	_elapsed += delta
	if _elapsed < 0.12: return
	_elapsed = 0.0
	_frame = (_frame + 1) % 4
	queue_redraw()

func _draw():
	var size = float(MapDefinitions.TILE_SIZE)
	# The glow on the ground and around it is painted by TerrainLook; here is
	# only the thin red of the fire itself.
	draw_rect(Rect2(Vector2.ZERO, Vector2.ONE * size), Color(1.0, 0.22, 0.02, 0.13))
	for base in [Vector2(9, 29), Vector2(23, 27)]:
		var sway = float(_frame % 3 - 1)
		draw_colored_polygon(PackedVector2Array([
			base + Vector2(-5, 0), base + Vector2(-6, -5),
			base + Vector2(-2, -10), base + Vector2(sway, -18),
			base + Vector2(3, -10), base + Vector2(6, -5), base + Vector2(5, 0)
		]), Color(1.0, 0.40, 0.025, 0.95))
		draw_colored_polygon(PackedVector2Array([
			base + Vector2(-3, 0), base + Vector2(-2, -6),
			base + Vector2(sway, -11), base + Vector2(3, -4), base + Vector2(3, 0)
		]), Color(1.0, 0.91, 0.32, 0.95))
