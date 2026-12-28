extends RefCounted

# What lies over a tile for a while: steam, poison gas and frost. Drawn in the
# glyphs' own 4 px cells with ragged edges, so a cloud reads as a cloud and not
# as a coloured square; neighbouring tiles run into one another.

const TILE = MapDefinitions.TILE_SIZE
const CELL = 4
const LOOKS = 4 # how many different puffs and frosts there are
const REACH = 8 # px a puff spills over its tile

# Poison is something to keep out of, so unlike steam it is shown to the tile: a
# haze that fills its tiles exactly, with a rim around the whole cloud. Its own
# light keeps it as plain in the dark as next to a torch.
const HAZE = Color("8f35c4")
const WISP = Color("c274f0")
const RIM = Color("b565e6")
const RIM_WIDTH = 3.0
const HAZE_TILES = 8 # the pattern repeats after so many tiles
const THIN_TO_THICK = [[0.30, 0.50], [0.40, 0.32], [0.50, 0.14]] # how dense: body, from where on wisps
const SIDES = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

static var _hazes := []
static var _own_light: CanvasItemMaterial

static var _puffs := []
static var _frosts := []

static func _pick(pos: Vector2i) -> int:
	return absi((pos.x * 73856093) ^ (pos.y * 19349663)) % LOOKS

static func _noise(seed_value: int, size: float) -> FastNoiseLite:
	var noise = FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_VALUE_CUBIC
	noise.frequency = 1.0 / size
	return noise

static func _bake(side: int, paint: Callable) -> ImageTexture:
	var image = Image.create(side * CELL, side * CELL, false, Image.FORMAT_RGBA8)
	for x in side:
		for y in side:
			image.fill_rect(Rect2i(x * CELL, y * CELL, CELL, CELL), paint.call(x, y))
	return ImageTexture.create_from_image(image)

# White with a soft, uneven body: thick in the middle, gone at the rim.
static func _puff(look: int) -> Texture2D:
	if _puffs.is_empty():
		var side = (TILE + REACH * 2) / CELL
		for i in LOOKS:
			var noise = _noise(40 + i, 3.4)
			_puffs.append(_bake(side, func(x, y):
				var out = Vector2(x + 0.5, y + 0.5).distance_to(Vector2.ONE * side * 0.5) / (side * 0.5)
				var body = clampf(1.35 - out * 1.15, 0.0, 1.0) * (0.78 + 0.55 * noise.get_noise_2d(x, y))
				return Color(1, 1, 1, clampf(body, 0.0, 1.0))))
	return _puffs[look]

# Rime: a pale film with brighter needles.
static func _frost(look: int) -> Texture2D:
	if _frosts.is_empty():
		var side = TILE / CELL
		for i in LOOKS:
			var noise = _noise(80 + i, 2.6)
			_frosts.append(_bake(side, func(x, y):
				var n = noise.get_noise_2d(x, y)
				var needle = (x + y + i * 3) % 5 == 0 and n > -0.15 or (x - y + i * 2 + 16) % 7 == 0 and n > 0.05
				return Color(0.82, 0.95, 1.0, 0.62) if needle else Color(0.50, 0.78, 1.0, clampf(0.34 + n * 0.3, 0.16, 0.5))))
	return _frosts[look]

static func gas(pos: Vector2i, tint: Color) -> Sprite2D:
	var cloud = Sprite2D.new()
	cloud.texture = _puff(_pick(pos))
	cloud.position = Vector2(pos) * TILE + Vector2.ONE * TILE * 0.5
	cloud.modulate = tint
	return cloud

static func _haze(thickness: int) -> Texture2D:
	if _hazes.is_empty():
		var side = HAZE_TILES * TILE / CELL
		var noise = _noise(120, 4.2)
		var swirl = noise.get_seamless_image(side, side)
		for look in THIN_TO_THICK:
			var image = Image.create(side, side, false, Image.FORMAT_RGBA8)
			for x in side:
				for y in side:
					var n = swirl.get_pixel(x, y).r * 2.0 - 1.0
					var color = WISP if n > look[1] else HAZE
					color.a = look[0] + n * 0.08 + (0.10 if n > look[1] else 0.0)
					image.set_pixel(x, y, color)
			_hazes.append(ImageTexture.create_from_image(image))
	return _hazes[thickness]

# ends_at tells for a tile whether the cloud is known not to reach there.
static func poison(pos: Vector2i, density: int, ends_at: Callable) -> Node2D:
	if _own_light == null:
		_own_light = CanvasItemMaterial.new()
		_own_light.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	var haze = _haze(clampi(density, 1, THIN_TO_THICK.size()) - 1)
	var rims: Array[Rect2] = []
	var open = SIDES.map(func(side): return ends_at.call(pos + side))
	for i in SIDES.size():
		if open[i]: rims.append(_strip(SIDES[i]))
		# Where the rim turns around a corner next door, it passes through this one.
		var next = (i + 1) % SIDES.size()
		if not open[i] and not open[next] and ends_at.call(pos + SIDES[i] + SIDES[next]):
			rims.append(_strip(SIDES[i]).intersection(_strip(SIDES[next])))
	var cloud = Node2D.new()
	cloud.position = Vector2(pos) * TILE
	cloud.material = _own_light
	cloud.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cloud.set_meta("rims", rims)
	cloud.draw.connect(func():
		var cells = TILE / CELL
		var from = Vector2(posmod(pos.x, HAZE_TILES), posmod(pos.y, HAZE_TILES)) * cells
		cloud.draw_texture_rect_region(haze, Rect2(0, 0, TILE, TILE), Rect2(from, Vector2(cells, cells)))
		for rim in rims: cloud.draw_rect(rim, RIM))
	return cloud

# The strip along one side of a tile, within it.
static func _strip(side: Vector2i) -> Rect2:
	var size = Vector2(RIM_WIDTH if side.x else float(TILE), RIM_WIDTH if side.y else float(TILE))
	return Rect2(Vector2(maxi(side.x, 0), maxi(side.y, 0)) * (Vector2(TILE, TILE) - size), size)

static func frost(pos: Vector2i) -> Sprite2D:
	var rime = Sprite2D.new()
	rime.texture = _frost(_pick(pos))
	rime.centered = false
	rime.position = Vector2(pos) * TILE
	return rime
