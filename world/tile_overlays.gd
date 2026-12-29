extends RefCounted

# What lies over a tile for a while: steam, poison gas and frost, drawn in the
# glyphs' own 4 px cells.

const TILE = MapDefinitions.TILE_SIZE
const CELL = 4
const LOOKS = 4 # how many different frosts there are

# How far a gas reaches matters, whether it hurts or blinds. So it is shown to the
# tile: a haze that fills its tiles exactly, and around the whole cloud a rim that
# slowly blinks - a dotted one where the cloud leaves the view and may go on. Its
# own light keeps it as plain in the dark as next to a torch.
# body and wisp: colours of the haze; thick: from thin to dense, how opaque the
# body is and from where on there are wisps; late: how far its blinking lags, in
# parts of a round, so that where two gases mix the rims show by turns.
const POISON = {"name": "poison", "body": Color("8f35c4"), "wisp": Color("c274f0"), "rim": Color("e29bff"), "late": 0.0,
	"thick": [[0.30, 0.50], [0.40, 0.32], [0.50, 0.14]]}
const STEAM = {"name": "steam", "body": Color("8d979f"), "wisp": Color("c3ccd3"), "rim": Color("f4f8ff"), "late": 0.5,
	"thick": [[0.26, 0.50], [0.36, 0.32], [0.46, 0.14]]}
const RIM_WIDTH = 3.0
const DOT = 4
enum {GOES_ON, ENDS, UNSEEN} # what a cloud does beyond a side of its tile
const ROUND = 1.3 # seconds from one lighting up to the next
const FAINTEST = 0.12
# It goes by the clock, not by the node: clouds are drawn anew with every step.
const BLINK = """shader_type canvas_item;
render_mode unshaded;
uniform float round_time;
uniform float faintest;
uniform float late;
void fragment() {
	COLOR.a *= mix(faintest, 1.0, smoothstep(-0.45, 0.45, sin((TIME / round_time - late) * TAU)));
}"""
const HAZE_TILES = 8 # the pattern repeats after so many tiles
const SIDES = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

static var _hazes := {} # by gas: thin to dense
static var _blinks := {} # by gas
static var _own_light: CanvasItemMaterial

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

static func _haze(gas: Dictionary, density: int) -> Texture2D:
	if not _hazes.has(gas.name):
		var side = HAZE_TILES * TILE / CELL
		var noise = _noise(120, 4.2)
		var swirl = noise.get_seamless_image(side, side)
		_hazes[gas.name] = gas.thick.map(func(look):
			var image = Image.create(side, side, false, Image.FORMAT_RGBA8)
			for x in side:
				for y in side:
					var n = swirl.get_pixel(x, y).r * 2.0 - 1.0
					var color: Color = gas.wisp if n > look[1] else gas.body
					color.a = look[0] + n * 0.08 + (0.10 if n > look[1] else 0.0)
					image.set_pixel(x, y, color)
			return ImageTexture.create_from_image(image))
	return _hazes[gas.name][clampi(density, 1, gas.thick.size()) - 1]

static func _blink(gas: Dictionary) -> ShaderMaterial:
	if not _blinks.has(gas.name):
		var shader = Shader.new()
		shader.code = BLINK
		var blink = ShaderMaterial.new()
		blink.shader = shader
		blink.set_shader_parameter("round_time", ROUND)
		blink.set_shader_parameter("faintest", FAINTEST)
		blink.set_shader_parameter("late", gas.late)
		_blinks[gas.name] = blink
	return _blinks[gas.name]

# One tile of POISON or STEAM. beyond tells for a tile next to it whether the gas
# GOES_ON there, ENDS or is UNSEEN.
static func gas(pos: Vector2i, kind: Dictionary, density: int, beyond: Callable) -> Node2D:
	if _own_light == null:
		_own_light = CanvasItemMaterial.new()
		_own_light.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	var haze = _haze(kind, density)
	var rims: Array[Rect2] = []
	var dotted: Array[Rect2] = []
	var there = SIDES.map(func(side): return beyond.call(pos + side))
	for i in SIDES.size():
		match there[i]:
			ENDS: rims.append(_strip(SIDES[i]))
			UNSEEN: dotted.append(_strip(SIDES[i]))
		# Where the rim turns around a corner next door, it passes through this one.
		var next = (i + 1) % SIDES.size()
		if there[i] == GOES_ON and there[next] == GOES_ON and beyond.call(pos + SIDES[i] + SIDES[next]) != GOES_ON:
			rims.append(_strip(SIDES[i]).intersection(_strip(SIDES[next])))
	var cloud = Node2D.new()
	cloud.position = Vector2(pos) * TILE
	cloud.material = _own_light
	cloud.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cloud.set_meta("gas", kind.name)
	cloud.set_meta("rims", rims)
	cloud.set_meta("dotted", dotted)
	cloud.draw.connect(func():
		var cells = TILE / CELL
		var from = Vector2(posmod(pos.x, HAZE_TILES), posmod(pos.y, HAZE_TILES)) * cells
		cloud.draw_texture_rect_region(haze, Rect2(0, 0, TILE, TILE), Rect2(from, Vector2(cells, cells))))
	if not rims.is_empty() or not dotted.is_empty():
		var rim = Node2D.new()
		rim.name = "Rim"
		rim.material = _blink(kind)
		rim.draw.connect(func():
			# The ends of an upright strip belong to those across, or they would shine twice.
			var top = RIM_WIDTH if there[0] == ENDS else 0.0
			var between = Rect2(0, top, TILE, TILE - top - (RIM_WIDTH if there[2] == ENDS else 0.0))
			for strip in rims: rim.draw_rect(strip.intersection(between) if strip.size.y == TILE else strip, kind.rim)
			for strip in dotted:
				for at in range(0, TILE, DOT * 2):
					var dot = strip.intersection(Rect2(at, 0, DOT, TILE) if strip.size.x == TILE else Rect2(0, at, TILE, DOT))
					rim.draw_rect(dot, kind.rim))
		cloud.add_child(rim)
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
