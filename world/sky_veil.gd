extends Node2D

# Rain, snow, sand, star dust and fog, as far as they fall where the player can
# see: never over unseen dark, and not under a roof. Thin and quiet, built from
# the map's own coarse pixels. Each drop falls and is gone; nothing blinks, and
# the fog barely moves.

const TILE = 32
const PIXEL = 4.0 # one glyph cell
const LOOK = {
	# drops for every hundred tiles in view, seconds one takes, how far it comes (px), its own size, colour
	"rain": {"drops": 34, "time": 0.55, "way": Vector2(-26, 150), "size": Vector2(2, 14), "color": Color(0.74, 0.85, 0.98, 0.46)},
	"storm": {"drops": 58, "time": 0.42, "way": Vector2(-64, 170), "size": Vector2(2, 17), "color": Color(0.74, 0.84, 0.98, 0.48)},
	"snow": {"drops": 46, "time": 5.5, "way": Vector2(-22, 120), "size": Vector2(4, 4), "color": Color(0.95, 0.97, 1.0, 0.60)},
	"sand": {"drops": 44, "time": 1.5, "way": Vector2(260, 26), "size": Vector2(10, 2), "color": Color(1.0, 0.90, 0.66, 0.50)},
	"stars": {"drops": 9, "time": 9.0, "way": Vector2(14, 90), "size": Vector2(3, 3), "color": Color(1.0, 0.94, 0.76, 0.80)},
}
const FOG = {"fog": Color(0.78, 0.84, 0.88, 0.44), "sand": Color(0.86, 0.70, 0.44, 0.34)}
const CORNERS = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]
const FOG_DRIFT = Vector2(3.0, 0.8) # px a second

var main
var falls := ""
var _age := 0.0
var _mist: ImageTexture

func setup(owner_main):
	main = owner_main
	name = "SkyVeil"
	z_index = 13 # in front of creatures and specks, under every mark
	var unshaded = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	visible = false

func show_weather(kind: String):
	falls = kind if LOOK.has(kind) or FOG.has(kind) else ""
	visible = falls != ""
	queue_redraw()

func _process(delta):
	if not visible: return
	_age += minf(delta, 0.1)
	queue_redraw()

func _sees(cell: Vector2i) -> bool:
	var here = main._is_grid_in_bounds(cell)
	return main._visible_tiles[cell.x][cell.y] and main.campaign.open_sky.under_sky(cell) if here else main.is_seen_beyond(cell)

func _draw():
	if not is_instance_valid(main.player) or not main.campaign or not main.campaign.open_sky.is_outside(): return
	var from = Vector2i(((main.player.position + Vector2(16, 16)) / TILE).floor())
	var reach: int = main.campaign.open_sky.sight()
	var seen := {}
	for x in range(from.x - reach, from.x + reach + 1):
		for y in range(from.y - reach, from.y + reach + 1):
			var cell = Vector2i(x, y)
			if _sees(cell): seen[cell] = true
	if FOG.has(falls): _draw_fog(seen, from, reach)
	if LOOK.has(falls): _draw_drops(seen, from, reach)

func _draw_drops(seen: Dictionary, from: Vector2i, reach: int):
	var look = LOOK[falls]
	var wide = reach * 2 + 1
	var drops = look.drops * wide * wide / 100
	var way: Vector2 = look.way
	for i in drops:
		var turn = _age / look.time + _chance(i, 0, 7) # each at a time of its own
		var round_ = floori(turn)
		var t = turn - round_
		# Where it will come down; places stay put in the land as the player walks.
		var cell = Vector2i(posmod(hash(Vector3i(i, round_, 1)), wide), posmod(hash(Vector3i(i, round_, 2)), wide))
		cell = from - Vector2i(reach, reach) + Vector2i(posmod(cell.x - from.x, wide), posmod(cell.y - from.y, wide))
		if not seen.has(cell): continue
		var down = Vector2(cell) * TILE + Vector2(_chance(i, round_, 3), _chance(i, round_, 4)) * TILE
		var at = down - way * (1.0 - t)
		if falls in ["snow", "stars"]: at.x += sin(t * 5.0 + i) * 7.0
		if not seen.has(Vector2i((at / TILE).floor())): continue
		var ink: Color = look.color
		ink.a *= minf(1.0, minf(t, 1.0 - t) * 5.0) # comes and goes softly
		if falls in ["rain", "storm"]:
			draw_line(at, at + way.normalized() * look.size.y, ink, look.size.x)
		else:
			draw_rect(Rect2(at.round(), look.size), ink)

# Thin around the player, thickest where the view ends, and lost again over what
# is only remembered: worked out at the corners of the tiles, so that none shows
# an edge.
const FOG_BEYOND = 5
func _draw_fog(seen: Dictionary, from: Vector2i, reach: int):
	seen = seen.duplicate()
	for x in range(from.x - reach - FOG_BEYOND, from.x + reach + FOG_BEYOND + 1):
		for y in range(from.y - reach - FOG_BEYOND, from.y + reach + FOG_BEYOND + 1):
			var cell = Vector2i(x, y)
			if main._is_grid_in_bounds(cell) and main._explored_tiles[x][y] and main.campaign.open_sky.under_sky(cell): seen[cell] = true
	if _mist == null: _mist = ImageTexture.create_from_image(mist())
	var size = Vector2(_mist.get_size()) * PIXEL
	var shift = FOG_DRIFT * _age * (6.0 if falls == "sand" else 1.0)
	var thick := {}
	var middle = Vector2(from) + Vector2(0.5, 0.5)
	for cell in seen:
		for step in CORNERS:
			var corner: Vector2i = cell + step
			if thick.has(corner): continue
			var inside = CORNERS.all(func(back): return seen.has(corner - back))
			var far = Vector2(corner).distance_to(middle)
			thick[corner] = lerpf(0.2, 1.0, smoothstep(0.0, reach, far)) * (1.0 - smoothstep(reach - 1.0, reach + FOG_BEYOND, far)) if inside else 0.0
	for cell in seen:
		var points := PackedVector2Array()
		var inks := PackedColorArray()
		var parts := PackedVector2Array()
		for step in CORNERS:
			var at = Vector2(cell + step) * TILE
			points.append(at)
			parts.append((at - shift) / size)
			inks.append(Color(FOG[falls], FOG[falls].a * thick[cell + step]))
		draw_polygon(points, inks, parts, _mist)

# Soft patches that join on every side.
static func mist() -> Image:
	var noise = FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.035
	noise.fractal_octaves = 3
	var side = 96
	var image = Image.create(side, side, false, Image.FORMAT_RGBA8)
	for x in side: for y in side:
		var u = float(x) / side
		var v = float(y) / side
		var value = lerpf(lerpf(noise.get_noise_2d(x, y), noise.get_noise_2d(x - side, y), u), lerpf(noise.get_noise_2d(x, y - side), noise.get_noise_2d(x - side, y - side), u), v)
		image.set_pixel(x, y, Color(1, 1, 1, clampf(0.62 + value * 1.5, 0.25, 1.0)))
	return image

static func _chance(i: int, round_: int, salt: int) -> float: return float(posmod(hash(Vector3i(i, round_, salt)), 1009)) / 1009.0
