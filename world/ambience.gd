class_name Ambience
extends Node

# The sound of the place you are in: a quiet looping bed (cave air, wind over
# open land, lapping water, the volcano's rumble, crystals humming) and, now
# and then, a small sound on top (a drip, crickets, a crackle, a chime).
# Everything is synthesised once on first use, so no audio files are needed.
# Plays on the "Ambience" bus (its own slider in the settings).

const BUS := "Ambience"
const RATE := 11025 # beds are low and soft; accents use RATE_HI
const RATE_HI := 22050
const LOOP_SECONDS := 8.0
const BED_DB := -17.0
const FADE_SECONDS := 1.6

# kind -> [accent names, min gap, max gap]
const ACCENTS = {
	"cave": [["drip", "drip", "drip", "stone"], 5.0, 14.0],
	"water": [["drip", "drip", "drip"], 2.5, 7.0],
	"forest_cave": [["drip", "rustle"], 5.0, 12.0],
	"fire": [["crackle", "crackle", "stone"], 1.5, 5.0],
	"crystal": [["chime", "drip"], 6.0, 15.0],
	"wild": [["crickets"], 3.0, 9.0],
	"village": [["crickets"], 6.0, 14.0],
	"world": [[], 0.0, 0.0],
	"wild_day": [["bird", "bird", "rustle"], 7.0, 18.0],
	"village_day": [["bird"], 9.0, 22.0],
	"rain": [["drip"], 6.0, 14.0],
	"storm": [["rumble"], 14.0, 30.0],
	"sand": [[], 0.0, 0.0],
	"still": [[], 0.0, 0.0], # fog and snow swallow the small sounds
}

static var _beds := {}
static var _accents := {}

var kind := ""
var _players: Array[AudioStreamPlayer] = []
var _active := 0
var _accent_player: AudioStreamPlayer
var _accent_timer := 0.0
var _rng := RandomNumberGenerator.new()
var _enabled := true
var _pending := {} # a bed being synthesised a slice per frame
var _step_players: Array[AudioStreamPlayer] = []
var _step_turn := 0
var _last_step_ms := 0
const STEP_DB := -22.0
const SAMPLES_PER_FRAME := 6000

static func ensure_bus() -> int:
	var index = AudioServer.get_bus_index(BUS)
	if index < 0:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, BUS)
		AudioServer.set_bus_send(index, "Master")
	return index

func setup():
	name = "Ambience"
	# No sound card in headless runs (tests): skip the synthesis entirely.
	_enabled = DisplayServer.get_name() != "headless"
	ensure_bus()
	_rng.randomize()
	for i in 2:
		var p = AudioStreamPlayer.new()
		p.bus = BUS
		p.volume_db = -80.0
		add_child(p)
		_players.append(p)
	_accent_player = AudioStreamPlayer.new()
	_accent_player.bus = BUS
	add_child(_accent_player)
	for i in 2:
		var sp = AudioStreamPlayer.new()
		sp.bus = BUS
		add_child(sp)
		_step_players.append(sp)

# What the ground underfoot sounds like.
static func surface_for(main, pos: Vector2i) -> String:
	if not main._is_grid_in_bounds(pos): return "stone"
	var C = MapDefinitions.CellType
	var cell = main._map_data[pos.x][pos.y]
	if cell == C.WATER and not main._frozen_tiles.has(pos): return "water"
	if main.terrain_features and main.terrain_features.is_shallow(pos): return "water"
	if cell == C.ICE or main._frozen_tiles.has(pos): return "ice"
	if cell == C.GRASS: return "grass"
	if cell in [C.PLANK_FLOOR, C.DOOR_OPEN]: return "wood"
	if cell == C.CRYSTAL_FLOOR: return "crystal"
	return "stone"

# A soft footfall; quick runs of steps (auto-explore) are thinned out.
func footstep(surface: String):
	if not _enabled: return
	var now = Time.get_ticks_msec()
	if now - _last_step_ms < 110: return
	_last_step_ms = now
	var p = _step_players[_step_turn]
	_step_turn = 1 - _step_turn
	p.stream = _accent("step_" + surface)
	p.pitch_scale = _rng.randf_range(0.9, 1.12)
	p.volume_db = STEP_DB + _rng.randf_range(-2.5, 1.0) + (2.0 if surface == "water" else 0.0)
	p.play()

# Which bed fits where the player is.
static func kind_for(main) -> String:
	if main._is_on_world_map: return "world"
	if main.current_floor <= 0:
		if not main._world_map_data.is_empty() and main._is_grid_in_bounds(main._world_player_pos):
			if main._world_map_data[main._world_player_pos.x][main._world_player_pos.y] == MapDefinitions.WorldCell.VILLAGE:
				return "village"
		return "wild"
	match main._current_branch:
		2: return "water"
		3: return "forest_cave"
		4: return "fire"
		5, 90: return "crystal"
	return "cave"

# The same out on the surface, by the hour and the weather: crickets at night,
# birds by day, rain on everything.
static func air_for(main) -> String:
	var place = kind_for(main)
	if not place in ["wild", "village"] or not main.campaign: return place
	var sky = main.campaign.open_sky
	match sky.weather():
		"rain", "storm", "sand": return sky.weather()
		"fog", "snow": return "still"
	return place if sky.phase() in ["night", "evening"] else place + "_day"

# Close by: lightning has struck.
func thunder():
	if not _enabled: return
	_accent_player.stream = _accent("rumble")
	_accent_player.pitch_scale = 1.15
	_accent_player.volume_db = -7.0
	_accent_player.play()
	_accent_timer = _next_gap()

func set_kind(new_kind: String):
	if new_kind == kind or not _enabled: return
	kind = new_kind
	if _beds.has(new_kind):
		_pending = {}
		_start_bed(_beds[new_kind])
	else:
		_pending = _bed_job(new_kind)
	_accent_timer = _next_gap()

# Everything goes quiet (the player has fallen). Keeps working while paused.
func fade_out(seconds: float = 2.5):
	process_mode = Node.PROCESS_MODE_ALWAYS
	kind = ""
	_pending = {}
	var t = create_tween().set_parallel(true)
	for p in _players:
		if p.playing: t.tween_property(p, "volume_db", -60.0, seconds)

func _start_bed(stream: AudioStreamWAV):
	var old = _players[_active]
	_active = 1 - _active
	var now = _players[_active]
	now.stream = stream
	now.volume_db = -60.0
	now.play(_rng.randf() * LOOP_SECONDS)
	var t = create_tween().set_parallel(true)
	t.tween_property(now, "volume_db", BED_DB, FADE_SECONDS).set_trans(Tween.TRANS_SINE)
	if old.playing:
		t.tween_property(old, "volume_db", -60.0, FADE_SECONDS).set_trans(Tween.TRANS_SINE)
		t.chain().tween_callback(old.stop)

func _next_gap() -> float:
	var spec = ACCENTS.get(kind, ACCENTS.cave)
	if spec[0].is_empty(): return INF
	return _rng.randf_range(spec[1], spec[2])

func _process(delta):
	if not _enabled or kind == "": return
	if not _pending.is_empty():
		_advance_job(_pending)
		if _pending.done:
			_beds[_pending.kind] = _pending.stream
			var stream = _pending.stream
			var for_kind = _pending.kind
			_pending = {}
			if for_kind == kind: _start_bed(stream)
	_accent_timer -= delta
	if _accent_timer > 0.0: return
	_accent_timer = _next_gap()
	var names: Array = ACCENTS.get(kind, ACCENTS.cave)[0]
	if names.is_empty(): return
	var accent = names[_rng.randi_range(0, names.size() - 1)]
	_accent_player.stream = _accent(accent)
	_accent_player.pitch_scale = _rng.randf_range(0.85, 1.18)
	_accent_player.volume_db = _rng.randf_range(-24.0, -15.0)
	_accent_player.play()

# ---------------------------------------------------------------- synthesis

static func _wav(samples: PackedFloat32Array, rate: int, loop: bool) -> AudioStreamWAV:
	var data = PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var stream = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	return stream

# A bed is length + fade samples from gen(i, t); the tail is folded over the
# head so the loop has no seam. Rendered a slice per frame (see _process).
func _bed_job(kind_name: String) -> Dictionary:
	var n = int(RATE * LOOP_SECONDS)
	var fade = int(RATE * 1.0)
	var raw = PackedFloat32Array()
	raw.resize(n + fade)
	return {"kind": kind_name, "gen": _bed_generator(kind_name), "raw": raw, "i": 0, "n": n, "fade": fade, "done": false, "stream": null}

static func _advance_job(job: Dictionary, budget: int = SAMPLES_PER_FRAME):
	var total = job.n + job.fade
	var stop = mini(total, job.i + budget)
	var gen: Callable = job.gen
	var raw: PackedFloat32Array = job.raw
	for i in range(job.i, stop):
		raw[i] = gen.call(i, float(i) / RATE)
	job.raw = raw
	job.i = stop
	if stop < total: return
	var out = PackedFloat32Array()
	out.resize(job.n)
	for i in job.n:
		out[i] = raw[i]
	for i in job.fade:
		var w = float(i) / job.fade
		out[i] = raw[i] * w + raw[job.n + i] * (1.0 - w)
	job.stream = _wav(out, RATE, true)
	job.done = true

# Whole bed at once (tests and tools).
func render_bed(kind_name: String) -> AudioStreamWAV:
	var job = _bed_job(kind_name)
	while not job.done: _advance_job(job, 1 << 30)
	return job.stream

static func _bed_generator(kind_name: String) -> Callable:
	var rng = RandomNumberGenerator.new()
	rng.seed = hash(kind_name)
	var s = {"brown": 0.0, "lp": 0.0, "lp2": 0.0, "b0": 0.0, "b1": 0.0, "b2": 0.0, "crackle": 0.0}
	var gen: Callable
	match kind_name:
		"world", "wild", "village", "wild_day", "village_day", "sand", "still":
			var strength = {"world": 1.0, "wild": 0.8, "village": 0.55, "wild_day": 0.8, "village_day": 0.55, "sand": 1.7, "still": 0.35}[kind_name]
			gen = func(_i, t):
				var w = rng.randf_range(-1.0, 1.0)
				s.b0 = 0.99765 * s.b0 + w * 0.0990460
				s.b1 = 0.96300 * s.b1 + w * 0.2965164
				s.b2 = 0.57000 * s.b2 + w * 1.0526913
				var pink = (s.b0 + s.b1 + s.b2 + w * 0.1848) * 0.11
				# Gusts: the cutoff and the level breathe together.
				var gust = 0.55 + 0.25 * sin(t * TAU / 8.0) + 0.2 * sin(t * TAU / 2.6 + 1.3)
				s.lp += (pink - s.lp) * (0.05 + 0.12 * gust)
				return s.lp * gust * 1.6 * strength
		"rain", "storm":
			var heavy = 1.0 if kind_name == "storm" else 0.62
			gen = func(_i, t):
				# A soft hiss without the lowest and the highest, and single drops close by.
				var w = rng.randf_range(-1.0, 1.0)
				s.lp += (w - s.lp) * 0.45
				s.lp2 += (s.lp - s.lp2) * 0.06
				if rng.randf() < 0.004: s.crackle = rng.randf_range(0.10, 0.22)
				s.crackle *= 0.86
				var swell = 0.86 + 0.14 * sin(t * TAU / 8.0)
				return ((s.lp - s.lp2) * 0.30 * swell + w * s.crackle) * heavy
		"fire":
			gen = func(_i, t):
				var w = rng.randf_range(-1.0, 1.0)
				s.brown = (s.brown + 0.02 * w) / 1.02
				s.lp += (s.brown * 3.5 - s.lp) * 0.05
				var rumble = s.lp * (0.8 + 0.2 * sin(t * TAU / 4.0))
				# Sparse crackles in the bed itself.
				if rng.randf() < 0.0009: s.crackle = rng.randf_range(0.25, 0.5)
				s.crackle *= 0.93
				return rumble * 0.9 + w * s.crackle
		_:
			var airy = {"cave": 0.0, "water": 0.35, "forest_cave": 0.2, "crystal": 0.1}.get(kind_name, 0.0)
			gen = func(_i, t):
				var w = rng.randf_range(-1.0, 1.0)
				s.brown = (s.brown + 0.02 * w) / 1.02
				s.lp += (s.brown * 3.5 - s.lp) * 0.08
				var drone = s.lp * (0.75 + 0.25 * sin(t * TAU / 8.0))
				var v = drone * 0.85
				if airy > 0.0:
					# Water lapping / leaves: soft noise swells at an uneven pace.
					s.lp2 += (w - s.lp2) * 0.06
					var lap = maxf(0.0, sin(t * TAU / 2.0) * 0.6 + sin(t * TAU / 4.0 + 0.7) * 0.4)
					v += s.lp2 * lap * airy * 1.4
				if kind_name == "crystal":
					var shimmer = 0.5 + 0.5 * sin(t * TAU / 4.0)
					v += (sin(t * TAU * 1318.5) + 0.6 * sin(t * TAU * 1975.5)) * 0.012 * shimmer
				return v
	return gen

static func _accent(name: String) -> AudioStreamWAV:
	if _accents.has(name): return _accents[name]
	var rng = RandomNumberGenerator.new()
	rng.seed = hash(name)
	var out = PackedFloat32Array()
	match name:
		"drip":
			# A falling blip with a faint echo off the walls.
			var n = int(RATE_HI * 0.6)
			out.resize(n)
			var phase = 0.0
			for i in n:
				var t = float(i) / RATE_HI
				var f = 900.0 + 900.0 * exp(-t * 60.0)
				phase += TAU * f / RATE_HI
				out[i] = sin(phase) * exp(-t * 28.0) * 0.8
			var delay = int(RATE_HI * 0.17)
			for i in range(n - 1, delay - 1, -1):
				out[i] += out[i - delay] * 0.28
		"stone":
			# Grit settling somewhere in the dark.
			var n = int(RATE_HI * 0.5)
			out.resize(n)
			var lp = 0.0
			for i in n:
				var t = float(i) / RATE_HI
				lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.04
				out[i] = lp * 3.0 * exp(-t * 9.0) * (1.0 if rng.randf() < 0.6 else 0.4)
		"crackle":
			var n = int(RATE_HI * 0.35)
			out.resize(n)
			for pop in 4:
				var at = rng.randi_range(0, int(n * 0.7))
				var amp = rng.randf_range(0.4, 0.9)
				for k in int(RATE_HI * 0.012):
					if at + k < n:
						out[at + k] += rng.randf_range(-1.0, 1.0) * amp * exp(-float(k) / (RATE_HI * 0.003))
		"chime":
			var n = int(RATE_HI * 1.6)
			out.resize(n)
			for i in n:
				var t = float(i) / RATE_HI
				out[i] = (sin(TAU * 2093.0 * t) * 0.6 + sin(TAU * 3136.0 * t) * 0.3 + sin(TAU * 4186.0 * t) * 0.15) * exp(-t * 3.2) * minf(1.0, t * 200.0) * 0.5
		"bird":
			# Two or three short notes, falling.
			var n = int(RATE_HI * 0.8)
			out.resize(n)
			for note in 3:
				var start = int(RATE_HI * note * 0.21)
				var phase = 0.0
				for k in int(RATE_HI * 0.12):
					if start + k >= n: break
					var t = float(k) / RATE_HI
					phase += TAU * (3300.0 - note * 280.0 - 5200.0 * t) / RATE_HI
					out[start + k] = sin(phase) * sin(PI * t / 0.12) * 0.28
		"rumble":
			var n = int(RATE_HI * 2.6)
			out.resize(n)
			var lp = 0.0
			var lp2 = 0.0
			for i in n:
				var t = float(i) / RATE_HI
				lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.035
				lp2 += (lp - lp2) * 0.10
				out[i] = lp2 * 7.0 * minf(1.0, t * 14.0) * exp(-t * 1.5) * (0.7 + 0.3 * sin(t * TAU * 2.1))
		"crickets":
			# Two short trills of a field cricket.
			var n = int(RATE_HI * 0.9)
			out.resize(n)
			for trill in 2:
				for pulse in 4:
					var start = int(RATE_HI * (trill * 0.45 + pulse * 0.045))
					for k in int(RATE_HI * 0.03):
						if start + k >= n: break
						var t = float(k) / RATE_HI
						var env = sin(PI * t / 0.03)
						out[start + k] += sin(TAU * 4400.0 * t) * env * 0.35
		"step_stone", "step_crystal":
			# A dull scuff on rock.
			var n = int(RATE_HI * 0.09)
			out.resize(n)
			var lp = 0.0
			for i in n:
				var t = float(i) / RATE_HI
				lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.18
				out[i] = lp * 1.6 * exp(-t * 55.0) + sin(TAU * 110.0 * t) * 0.25 * exp(-t * 70.0)
			if name == "step_crystal":
				for i in n:
					var t = float(i) / RATE_HI
					out[i] += sin(TAU * 2637.0 * t) * 0.06 * exp(-t * 30.0)
		"step_grass":
			var n = int(RATE_HI * 0.13)
			out.resize(n)
			var hp_prev = 0.0
			var lp = 0.0
			for i in n:
				var t = float(i) / RATE_HI
				var w = rng.randf_range(-1.0, 1.0)
				lp += ((w - hp_prev) - lp) * 0.35
				hp_prev = w
				out[i] = lp * 0.55 * sin(PI * t / 0.13)
		"step_water":
			var n = int(RATE_HI * 0.2)
			out.resize(n)
			var lp = 0.0
			for i in n:
				var t = float(i) / RATE_HI
				lp += (rng.randf_range(-1.0, 1.0) - lp) * (0.25 * exp(-t * 8.0) + 0.04)
				out[i] = lp * 1.3 * exp(-t * 14.0) * minf(1.0, t * 300.0)
			for k in 3:
				var at = rng.randi_range(int(n * 0.2), int(n * 0.7))
				var f = rng.randf_range(700.0, 1300.0)
				for j in int(RATE_HI * 0.03):
					if at + j < n:
						var tt = float(j) / RATE_HI
						out[at + j] += sin(TAU * (f + 3000.0 * tt) * tt) * 0.12 * exp(-tt * 120.0)
		"step_wood":
			var n = int(RATE_HI * 0.08)
			out.resize(n)
			for i in n:
				var t = float(i) / RATE_HI
				out[i] = (sin(TAU * 190.0 * t) * 0.5 + sin(TAU * 330.0 * t) * 0.25) * exp(-t * 60.0) + rng.randf_range(-1.0, 1.0) * 0.25 * exp(-t * 300.0)
		"step_ice":
			var n = int(RATE_HI * 0.07)
			out.resize(n)
			var prev = 0.0
			for i in n:
				var t = float(i) / RATE_HI
				var w = rng.randf_range(-1.0, 1.0)
				out[i] = (w - prev) * 0.35 * exp(-t * 70.0) + sin(TAU * 2400.0 * t) * 0.05 * exp(-t * 50.0)
				prev = w
		"rustle":
			var n = int(RATE_HI * 0.7)
			out.resize(n)
			var hp_prev = 0.0
			for i in n:
				var t = float(i) / RATE_HI
				var w = rng.randf_range(-1.0, 1.0)
				var hp = w - hp_prev
				hp_prev = w
				out[i] = hp * 0.25 * sin(PI * t / 0.7) * (0.6 + 0.4 * sin(t * TAU * 9.0))
	var stream = _wav(out, RATE_HI, false)
	_accents[name] = stream
	return stream
