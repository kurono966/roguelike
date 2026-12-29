extends Node2D

# The moment a blow that was announced a turn ago goes off: every marked tile
# lights up once and something rises out of it, in the shape and colours of
# what it is. One rise and one fall, about a second, never in the way of play.
#
# Kinds: "fire" (streaks of flame), "burst" (outwards from its middle), "star"
# and "starburst" (the nameless star's, in pillars of white light), "water"
# (rolls along its way), "stone", "vine", "light" (a ray),
# and the player's own: "rune", "vortex" (winds in on its middle), "recall",
# "swap".

const RISE = 0.09
const HOLD = 0.24
const FALL = 0.36
const GLOW = 1.0 # how long the ground keeps shining
const BLOCK = 4 # everything is built of squares this big, eight to a tile
const TILE = 32
const COLORS = { # from the ground to the tip; the last one tints the ground
	"fire": [Color("fff3bf"), Color("ffb43c"), Color("f2502a"), Color("ff7a30")],
	"burst": [Color("ffffff"), Color("ffe08a"), Color("ff7a30"), Color("ffd27a")],
	"star": [Color("e6eeff"), Color("a5bff2"), Color("6c8fd8"), Color("8fb0ee")],
	"starburst": [Color("f2f6ff"), Color("b4caf6"), Color("7598de"), Color("9dbaf0")],
	"water": [Color("2f66cf"), Color("66b0ff"), Color("eefaff"), Color("4f97f5")],
	"stone": [Color("6b665d"), Color("9c9484"), Color("f2e8d2"), Color("4a443b")],
	"vine": [Color("2f7a3b"), Color("5fbf62"), Color("d2f7a8"), Color("79cf74")],
	"light": [Color("ffffff"), Color("ecd9ff"), Color("b98aff"), Color("c9a2ff")],
	"rune": [Color("ffffff"), Color("a8dcff"), Color("4a8cff"), Color("7fc4ff")],
	"vortex": [Color("ffffff"), Color("cfc6ff"), Color("8f7dff"), Color("b3a6ff")],
	"recall": [Color("ffffff"), Color("a9f5e8"), Color("3fc4b2"), Color("7be8d8")],
	"swap": [Color("ffffff"), Color("f0ccff"), Color("b45fe0"), Color("e3a8ff")],
	"lamp": [Color("ffffff"), Color("fff3cf"), Color("cfd8ff"), Color("e9ecff")],
}
const HEIGHT = {"fire": 11, "burst": 13, "star": 13, "starburst": 15, "water": 8, "stone": 10, "vine": 12, "light": 6, "rune": 13, "vortex": 0, "recall": 18, "swap": 16, "lamp": 7} # blocks
const SPIKE = [0.0, 0.35, 0.7, 1.0, 0.8, 0.5, 0.25, 0.0]
const PITCH = {"fire": 1.0, "burst": 0.75, "star": 1.0, "starburst": 0.75, "water": 1.25, "stone": 0.6, "vine": 1.5, "light": 2.0, "rune": 0.85, "vortex": 1.8, "recall": 2.4, "swap": 2.1, "lamp": 2.7}
const SHAKE = {"burst": 6.0, "starburst": 6.0, "stone": 5.0, "rune": 6.0, "vortex": 0.0, "recall": 0.0, "swap": 0.0, "lamp": 0.0}
static var _sound: AudioStreamWAV

var main
var kind := ""
var cells: Array = []
var delays := {} # cell -> seconds until it goes off
var origin := Vector2i.ZERO
var age := 0.0
var _epoch := 0
var _last := 0.0

# Shows it on those of the cells that are in sight; null when none is.
static func strike(main_node, struck: Array, what: String, from := Vector2i(-1, -1), way := Vector2i.ZERO):
	var seen = struck.filter(func(cell): return main_node._is_grid_in_bounds(cell) and main_node._visible_tiles[cell.x][cell.y])
	if seen.is_empty(): return null
	var effect = new()
	effect.main = main_node
	effect.kind = what
	effect.cells = seen
	effect.origin = from
	effect._epoch = main_node._floor_epoch
	for cell in seen:
		var wait = 0.0
		if what == "water" and way != Vector2i.ZERO: wait = 0.06 * absi((cell - struck[0]).x * way.x + (cell - struck[0]).y * way.y)
		elif what == "light": wait = 0.015 * seen.find(cell)
		effect.delays[cell] = wait
		effect._last = maxf(effect._last, wait)
	# Nearer rows are drawn over those behind them.
	effect.cells.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	main_node.add_child(effect)
	if main_node.has_method("shake_camera") and SHAKE.get(what, 3.0) > 0.0: main_node.shake_camera(SHAKE.get(what, 3.0), 0.2)
	effect._play()
	return effect

func _ready():
	z_index = 86 # over the marks and the creatures
	add_to_group("strike_effects")
	var unshaded = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded

func _process(delta):
	age += minf(delta, 0.05) # a slow frame does not swallow it
	if age > _last + GLOW or main._floor_epoch != _epoch: queue_free()
	else: queue_redraw()

# How far up it is, 0 to 1, so many seconds after going off.
static func reach(t: float) -> float:
	if t <= 0.0: return 0.0
	if t < RISE: return t / RISE
	if t < RISE + HOLD: return 1.0
	return clampf(1.0 - (t - RISE - HOLD) / FALL, 0.0, 1.0)

func _draw():
	var tints: Array = COLORS[kind]
	for cell in cells:
		var t = age - delays[cell]
		var corner = Vector2(cell) * TILE
		if t < 0.0: # it has not got here yet
			draw_rect(Rect2(corner, Vector2(TILE, TILE)), Color(1, 0.25, 0.12, 0.42))
			continue
		draw_rect(Rect2(corner, Vector2(TILE, TILE)), Color(tints[3], (0.35 if kind == "vortex" else 0.75) * clampf(1.0 - t / GLOW, 0.0, 1.0)))
	if kind == "light": _draw_ray(tints)
	if kind == "vortex":
		_draw_whirl(tints)
		return
	for cell in cells:
		var t = age - delays[cell]
		if t >= 0.0: _draw_rising(cell, t, tints)

func _draw_rising(cell: Vector2i, t: float, tints: Array):
	var up = reach(t)
	var foot = Vector2(cell) * TILE + Vector2(0, TILE)
	for column in 8:
		var chance = _chance(cell, column)
		var tall = 0
		match kind:
			"fire", "burst", "rune": tall = roundi(HEIGHT[kind] * (0.55 + 0.45 * chance) * (1.0 - absf(column - 3.5) / 6.0) * up)
			"star", "starburst": tall = roundi(HEIGHT[kind] * (0.7 + 0.3 * chance) * up) if column in [2, 3, 4, 5] else 0
			"water": tall = roundi(HEIGHT.water * (0.8 + 0.2 * chance) * up)
			"stone": tall = roundi(HEIGHT.stone * SPIKE[column] * up)
			"vine": tall = roundi(HEIGHT.vine * (0.6 + 0.4 * chance) * up) if column in [1, 3, 6] else 0
			"recall", "swap": tall = roundi(HEIGHT[kind] * (0.6 + 0.4 * chance) * up) if column in [2, 3, 4, 5] else 0
		for row in tall:
			var part = float(row) / tall
			var tint: Color = tints[0] if part < 0.4 else (tints[1] if part < 0.78 else tints[2])
			if kind == "stone": tint = tints[2] if row == tall - 1 else tints[1 if column < 4 else 0] # lit from the left
			var bend = roundi(sin(row * 0.6 + column) * 1.2) if kind == "vine" else 0
			draw_rect(Rect2(foot + Vector2((column + bend) * BLOCK, -(row + 1) * BLOCK), Vector2(BLOCK, BLOCK)), tint)
	# A few bits thrown up from it.
	var alpha = clampf(1.0 - t / 0.75, 0.0, 1.0)
	for i in 4:
		var chance = _chance(cell, i + 20)
		var place = foot + Vector2(4 + i * 7 + (chance - 0.5) * 30.0 * t, -10 - (60 + 50 * chance) * t + 60.0 * t * t)
		draw_rect(Rect2((place / 2.0).round() * 2.0, Vector2(BLOCK, BLOCK)), Color(tints[1] if kind in ["burst", "starburst"] else tints[2], alpha))

# Four arms that wind in on the middle, once.
func _draw_whirl(tints: Array):
	var middle = Vector2(origin) * TILE + Vector2(TILE, TILE) / 2.0
	var alpha = clampf((0.75 - age) / 0.3, 0.0, 1.0)
	for arm in 4:
		for i in 16:
			var far = (6.0 + i * 5.0) * (1.0 - 0.75 * clampf(age / 0.6, 0.0, 1.0))
			var place = middle + Vector2.from_angle(arm * TAU / 4.0 + i * 0.2 + age * 7.0) * far
			draw_rect(Rect2((place / BLOCK).round() * BLOCK - Vector2(2, 2), Vector2(BLOCK, BLOCK)), Color(tints[0 if i < 4 else (1 if i < 10 else 2)], alpha))

func _draw_ray(tints: Array):
	var ordered = cells.duplicate()
	ordered.sort_custom(func(a, b): return delays[a] < delays[b])
	var half = Vector2(TILE, TILE) / 2.0
	var from = Vector2(origin if origin.x >= 0 else ordered[0]) * TILE + half
	var to = Vector2(ordered.back()) * TILE + half
	var up = reach(age)
	if up <= 0.0: return
	draw_line(from, to, Color(tints[2], 0.65), 26.0 * up)
	draw_line(from, to, tints[1], 14.0 * up)
	draw_line(from, to, tints[0], 6.0 * up)

# The same for a column of a tile every time it is drawn.
static func _chance(cell: Vector2i, n: int) -> float: return float(absi(hash(Vector3i(cell.x, cell.y, n))) % 1000) / 1000.0

func _play():
	if _sound == null: _sound = _make_sound()
	var voice = AudioStreamPlayer.new()
	voice.stream = _sound
	voice.pitch_scale = PITCH[kind]
	voice.volume_db = -9.0
	add_child(voice)
	voice.play()

# A short dull boom: noise that loses its hiss, over a sinking tone.
static func _make_sound() -> AudioStreamWAV:
	var rate = 22050
	var count = int(rate * 0.5)
	var data = PackedByteArray()
	data.resize(count * 2)
	var rng = RandomNumberGenerator.new()
	rng.seed = 7
	var low = 0.0
	var phase = 0.0
	for i in count:
		var part = float(i) / count
		low += (rng.randf_range(-1.0, 1.0) - low) * lerpf(0.35, 0.04, part)
		phase += TAU * lerpf(120.0, 45.0, part) / rate
		var level = pow(1.0 - part, 2.2) * minf(1.0, i / 60.0)
		data.encode_s16(i * 2, int(clampf((low * 1.1 + sin(phase) * 0.45) * level, -1.0, 1.0) * 30000))
	var stream = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	return stream
