extends Node2D

# Shows out in the open how far one sees when the light is poor: whatever is in
# view just now lies in a faint light, and a thin line runs where the sight ends.
# Nothing of it moves or blinks; it follows the player's own steps. In broad
# daylight there is none of it, nor below ground.

const TILE = 32
const LIGHT = Color(0.42, 0.52, 0.78)
const LINE = Color(0.62, 0.74, 1.0)
const LIFT = 0.085      # how much brighter the seen ground is at the darkest
const LINE_SHOWS = 0.46 # and how clear the line
const WIDTH = 2.0
# Each side of a tile: the way out of it, and the two corners between which it runs.
const SIDES = [[Vector2i.UP, Vector2(0, 0), Vector2(1, 0)], [Vector2i.RIGHT, Vector2(1, 0), Vector2(1, 1)], [Vector2i.DOWN, Vector2(0, 1), Vector2(1, 1)], [Vector2i.LEFT, Vector2(0, 0), Vector2(0, 1)]]

var main

func setup(owner_main):
	main = owner_main
	name = "SightEdge"
	z_index = 3 # over the ground, fire and gas; under things and creatures
	var glow = CanvasItemMaterial.new()
	glow.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = glow

# 0 in broad daylight and below ground, 1 on a dark night.
func strength() -> float:
	if main == null or main.campaign == null or not main.campaign.open_sky.is_outside(): return 0.0
	var sky = main.campaign.open_sky
	var lost = float(sky.DAY_SIGHT - main.visibility_manager.current_fov_radius) / (sky.DAY_SIGHT - sky.NIGHT_SIGHT)
	return 0.0 if lost <= 0.0 else clampf(lost, 0.3, 1.0)

func sees(cell: Vector2i) -> bool:
	return main._visible_tiles[cell.x][cell.y] if main._is_grid_in_bounds(cell) else main.is_seen_beyond(cell)

func seen_cells() -> Array:
	var from: Vector2i = main.tile_map.local_to_map(main.player.position)
	var reach = maxi(main.visibility_manager.current_fov_radius, main.campaign.open_sky.FAR) # fires show from farther off
	var cells = []
	for x in range(from.x - reach, from.x + reach + 1):
		for y in range(from.y - reach, from.y + reach + 1):
			if sees(Vector2i(x, y)): cells.append(Vector2i(x, y))
	return cells

# Where the sight ends for want of light; not where a tree or a wall is in the way.
func ends() -> Array:
	var from = Vector2(main.tile_map.local_to_map(main.player.position))
	var reach: int = main.visibility_manager.current_fov_radius
	var lines = []
	for cell in seen_cells():
		for side in SIDES:
			var next: Vector2i = cell + side[0]
			if from.distance_to(Vector2(next)) > reach and not sees(next): lines.append([(Vector2(cell) + side[1]) * TILE, (Vector2(cell) + side[2]) * TILE])
	return lines

func _draw():
	if main == null or not is_instance_valid(main.player): return
	var much = strength()
	if much <= 0.0: return
	for cell in seen_cells(): draw_rect(Rect2(Vector2(cell) * TILE, Vector2.ONE * TILE), Color(LIGHT, LIFT * much))
	for line in ends(): draw_line(line[0], line[1], Color(LINE, LINE_SHOWS * much), WIDTH)
