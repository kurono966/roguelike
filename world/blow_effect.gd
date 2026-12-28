extends Node2D

# Blows that have to be seen coming from someone: a bolt of lightning that leaps
# from whoever calls it to whoever it strikes, and on from body to body, and the
# claws of a dragon. It strikes once, stays long enough to be followed by the
# eye, and fades; nothing flickers, and play never waits for it.

const StrikeEffect = preload("res://world/strike_effect.gd")

const TILE = 32
const BLOCK = 2 # built of squares as fine as the creatures' own
const REACH_TIME = 0.07 # from one end to the other
const HOLD = 0.34
const FALL = 0.4
const GLOW = 1.0 # how long the struck tile keeps shining
const CORE = Color("ffffff")
const BOLT = [Color("fff27a"), Color("8f7bff")] # around the core, and around that
const BOLT_GROUND = Color("ffe75a")
const CLAW = [Color("ffb43c"), Color("e8321e")]
const CLAW_GROUND = Color("ff4a2a")
const CLEAR = 9.0 # it stops this short of the middle, so whoever is struck can be seen
const SWAY = 9.0 # how far a bolt strays from the straight line
const CLAWED = ["dragon"] # whose bare blows leave marks

var main
var core := {} # square -> how far along, 0 to 1
var rings: Array = [{}, {}]
var tints: Array = BOLT
var ground := BOLT_GROUND
var struck: Array[Vector2i] = []
var source := Vector2i(-1, -1)
var age := 0.0
var _floor: Node2D # the lit tiles, under the creatures
var _epoch := 0

# Lightning from one point of the map to another. `main_blow`: called down by
# someone, not merely leaping on; then it is heard and felt as well.
static func bolt(main_node, from: Vector2, to: Vector2, main_blow := false):
	var a: Vector2i = main_node.tile_map.local_to_map(from)
	var b: Vector2i = main_node.tile_map.local_to_map(to)
	if not _seen(main_node, a) and not _seen(main_node, b): return null
	var effect = _begin(main_node, b)
	if main_blow: effect.source = a
	var middle = to
	from += (to - from).normalized() * CLEAR
	to -= (to - from).normalized() * CLEAR
	var way = to - from
	var steps = maxi(1, roundi(way.length() / 14.0))
	var side = way.normalized().orthogonal()
	var points = [from]
	for i in range(1, steps):
		points.append(from + way * (float(i) / steps) + side * SWAY * (1.0 if i % 2 == 0 else -1.0) * randf_range(0.35, 1.0))
	points.append(to)
	for i in points.size() - 1: effect._stroke(points[i], points[i + 1], float(i) / (points.size() - 1), float(i + 1) / (points.size() - 1))
	# Splinters off its turnings, and all around where it lands.
	for i in range(2, points.size() - 1, 3):
		var aside = points[i] + (way.normalized() * 0.6 + side * (1.0 if randf() < 0.5 else -1.0)).normalized() * randf_range(14.0, 22.0)
		effect._stroke(points[i], aside, float(i) / points.size(), float(i) / points.size() + 0.1, 1)
	if main_blow:
		for i in 6:
			var ray = Vector2.from_angle(TAU * (i + 0.5) / 6.0)
			effect._stroke(middle + ray * 15.0, middle + ray * randf_range(23.0, 31.0), 0.9, 1.0)
	effect._ring()
	if main_blow: effect._sound(2.6, -6.0, 4.0)
	return effect

# Three strokes of a claw across a tile, slanting the way the blow came.
static func claw(main_node, from: Vector2, to: Vector2):
	var cell: Vector2i = main_node.tile_map.local_to_map(to)
	if not _seen(main_node, cell): return null
	var effect = _begin(main_node, cell)
	effect.tints = CLAW
	effect.ground = CLAW_GROUND
	var lean = -1.0 if from.x > to.x else 1.0
	for i in 3:
		var middle = to + Vector2((i - 1) * 13.0, 0)
		var half = Vector2(9.0 * lean, 22.0 if i == 1 else 17.0)
		effect._stroke(middle - half, middle + half, i * 0.15, 0.7 + i * 0.15, 1)
	effect._ring()
	effect._sound(1.4, -7.0, 3.0)
	return effect

static func _seen(main_node, cell: Vector2i) -> bool: return main_node._is_grid_in_bounds(cell) and main_node._visible_tiles[cell.x][cell.y]

static func _begin(main_node, cell: Vector2i):
	var effect = new()
	effect.main = main_node
	effect._epoch = main_node._floor_epoch
	effect.struck.append(cell)
	main_node.add_child(effect)
	return effect

func _ready():
	z_index = 86 # with the other strikes: over the marks and the creatures
	add_to_group("strike_effects")
	var unshaded = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded
	_floor = Node2D.new()
	_floor.z_as_relative = false
	_floor.z_index = 4
	_floor.material = unshaded
	_floor.draw.connect(_light_floor)
	add_child(_floor)

func _process(delta):
	age += minf(delta, 0.05) # a slow frame does not swallow it
	if age > GLOW or main._floor_epoch != _epoch: queue_free()
	else:
		queue_redraw()
		_floor.queue_redraw()

func _stroke(from: Vector2, to: Vector2, begins: float, ends: float, wide := 2):
	var steps = maxi(1, ceili(from.distance_to(to) / 1.5))
	for i in steps + 1:
		var part = float(i) / steps
		var square = Vector2i((from.lerp(to, part) / BLOCK).floor())
		for x in wide: for y in wide:
			var place = square + Vector2i(x, y)
			if not core.has(place): core[place] = lerpf(begins, ends, part)

# Two layers of colour around the bright middle.
func _ring():
	var inner = core
	for layer in 2:
		for square in inner:
			for way in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var next = square + way
				if core.has(next) or rings[0].has(next) or rings[layer].has(next): continue
				rings[layer][next] = inner[square]
		inner = rings[layer]

# How strongly it shows, 1 to 0, once it is all there.
static func strength(t: float) -> float: return clampf(1.0 - (t - REACH_TIME - HOLD) / FALL, 0.0, 1.0)

func _draw():
	var left = strength(age)
	if left <= 0.0: return
	var come = age / REACH_TIME
	for layer in [1, 0]:
		var tint = Color(tints[layer], (0.55 if layer == 1 else 0.95) * left)
		for square in rings[layer]: if rings[layer][square] <= come: draw_rect(Rect2(Vector2(square) * BLOCK, Vector2(BLOCK, BLOCK)), tint)
	var bright = Color(CORE, left)
	for square in core: if core[square] <= come: draw_rect(Rect2(Vector2(square) * BLOCK, Vector2(BLOCK, BLOCK)), bright)

func _light_floor():
	var shine = clampf(1.0 - age / GLOW, 0.0, 1.0)
	if source.x >= 0 and _seen(main, source): _light(source, 0.55 * shine)
	if age >= REACH_TIME * 0.7: for cell in struck: _light(cell, 0.85 * shine)

func _light(cell: Vector2i, alpha: float): _floor.draw_rect(Rect2(Vector2(cell) * TILE, Vector2(TILE, TILE)), Color(ground, alpha))

func _sound(pitch: float, volume: float, shake: float):
	if main.has_method("shake_camera"): main.shake_camera(shake, 0.2)
	if StrikeEffect._sound == null: StrikeEffect._sound = StrikeEffect._make_sound()
	var voice = AudioStreamPlayer.new()
	voice.stream = StrikeEffect._sound
	voice.pitch_scale = pitch
	voice.volume_db = volume
	add_child(voice)
	voice.play()
