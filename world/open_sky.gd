extends RefCounted

# What hangs over the land: the hour of the day and the weather. Both are felt
# only out on the surface; the dungeons have no sky, though the hours go by
# there as well.
#
# The clock is the journey's own count of turns. The weather is worked out from
# the place and the hour (and the one number every land is made from), so that
# rain drifts over the country, can be seen coming on the world map, and need
# not be saved.

const FurnaceHeat = preload("res://world/furnace_heat.gd")
const StrikeEffect = preload("res://world/strike_effect.gd")
const ResidentLore = preload("res://world/resident_lore.gd")
const Furnishing = preload("res://world/furnishing.gd")
const W = MapDefinitions.WorldCell
const C = MapDefinitions.CellType
const TILE = MapDefinitions.TILE_SIZE

const TURNS_AN_HOUR = 20
const SETS_OUT_AT = 4.0 # in the morning: under an empty sky, just before it grows light
const CALM_HOURS = 6 # the day of departure begins fair

# ------------------------------------------------------------------- the hours

const PHASES = {"dawn": "明け方", "morning": "朝", "noon": "昼", "evening": "夕方", "night": "夜"}
const NIGHT_FROM = 19.0
const NIGHT_UNTIL = 4.0
const LONGER = 0.3 # hours at either end, for each degree the night has deepened
const DAWN_LASTS = 2.0
const DUSK_LASTS = 3.0

# How far the player sees, in tiles. Below ground it is always PLAIN_SIGHT; under
# the sky it grows and shrinks with the daylight, between the two others.
const PLAIN_SIGHT = 8
const DAY_SIGHT = 15 # about as far as the screen shows, up and down
const NIGHT_SIGHT = 6
const LEAST_SIGHT = 4
const FAR = 10 # what is lit is seen from here, and as far does a foe look
const FOES_SIGHT = {"dawn": 9, "morning": 10, "noon": 10, "evening": 9, "night": 7}
const NIGHT_EYES = ["bat", "hitodama", "gravekeeper", "skeleton", "skeleton_archer", "armored_skeleton", "shadow", "grim_reaper", "spider", "blood_bat", "widow_spider", "fallen_hero"]
const GLOW_REACH = 2.0 # tiles around a fire that it lights up

# Who else is about at night, by how far the player has come.
const NIGHT_KINDS = [["bat", "hitodama", "gravekeeper"], ["skeleton", "skeleton_archer"], ["shadow"]]
const NIGHT_HURRY = 0.6 # of the turns between two newcomers

# ----------------------------------------------------------------- the weather

# sight: the share of it left to the player; brighter, foes: added to how far the
# player and the foes see; cap: nobody sees farther than this. fire: how readily fire spreads; quench: the chance each
# turn that rain or snow puts a burning tile out. gas: turns it loses on top.
const WEATHER = {
	"clear": {"name": "晴れ"},
	"cloud": {"name": "曇り"},
	"rain": {"name": "雨", "sight": 0.75, "foes": -2, "fire": 0.3, "quench": 0.35, "gas": 1, "wet": true},
	"storm": {"name": "嵐", "sight": 0.6, "foes": -3, "fire": 0.2, "quench": 0.5, "gas": 2, "wet": true},
	"fog": {"name": "霧", "cap": 5, "foes_cap": 4, "fire": 0.7},
	"snow": {"name": "雪", "sight": 0.7, "foes": -2, "fire": 0.4, "quench": 0.2},
	"sand": {"name": "砂嵐", "cap": 5, "foes_cap": 5, "fire": 1.5, "gas": 2},
	"stars": {"name": "星屑", "brighter": 2},
}
const WET_THUNDER = 1.25 # for whoever stands in the rain
const WET_FIRE = 0.75
const STARS_GIVE_EVERY = 8 # turns, 1 MP
const GRAIN_EVERY = 15     # turns, a grain for a star lamp

const COLD = [W.SNOWLAND_EDGE, W.SNOWLAND, W.FROZEN_LAND, W.CONIFER_FOREST]
const DRY = [W.DESERT, W.DESERT_EDGE, W.DRYLAND, W.WASTELAND, W.ROCKLAND]
const MISTY = [W.WETLAND, W.SWAMP, W.SWAMP_EDGE, W.COAST, W.RIVERBANK, W.LAKESHORE, W.DEEP_FOREST, W.FOREST]
const DRIFT = 0.55 # areas the clouds move in an hour, eastwards
const TURNOVER = 0.22 # how fast they change while they do

# From here on, on a scale from 0 to 1 that every hour of every land falls on evenly.
const CLOUD_FROM = 0.60
const RAIN_FROM = 0.79
const STORM_FROM = 0.95 # whatever the land
const FOG_FROM = 0.45
const SAND_FROM = 0.78
const STARS_FROM = 0.78
const DAMP = 0.2 # how much a wet land shifts it

const TELLS = {
	"rain": "雨が降り出した。見通しが少し悪くなる。火は消えやすく、雷はよく効く。",
	"storm": "嵐になった。里の外ではときどき雷が落ちる。赤い予告マスから離れよう。",
	"fog": "霧が出てきた。こちらからも敵からも、近くしか見えない。",
	"snow": "雪が降り出した。見通しが悪くなり、水面が少しずつ凍っていく。",
	"sand": "砂嵐だ。近くしか見えず、火は燃え広がりやすい。",
	"stars": "空から星屑が降っている。いつもより遠くが見え、MPが少しずつ戻り、使った星灯に粒が入る。",
}
const GOES = {"rain": "雨が上がった。", "storm": "嵐が過ぎていった。", "fog": "霧が晴れた。", "snow": "雪がやんだ。", "sand": "砂嵐がおさまった。", "stars": "星屑は降りやんだ。"}

# Lightning in a storm. Marked a turn before, like everything that falls here.
const BOLT_EVERY = 10
const BOLT_AROUND = 6
const BOLT = 12
const BOLT_SHARE = 0.2 # of the player's own HP, at most BOLT_MOST
const BOLT_MOST = 20
const CROSS = [Vector2i.ZERO, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

# People go to bed.
const BED_FROM = 3.0 # hours after nightfall; up again when the night is over
const STIRS = 0.2 # chance that a sleeper wakes when something is taken close by
const STIRS_WITHIN = 3
const ILL_HUMOUR = 5 # what waking somebody costs of their regard
const WOKEN_LINE = "「……ん、こんな夜更けに何だい。」"

# A bed at the inn.
const STAY = "朝まで泊まる（%dG）"
const NAP = "日暮れまで休む（%dG）"
const BACK = "寝床に戻る（支払いずみ）"
const INN_PRICES = [12, 20, 30]
const MORNING = 7.0

const COLOR = Color(0.72, 0.80, 0.92)

var campaign
var main
var paid := {} # {"until", "at", "whole"}: a bed at the inn, up to that turn of the journey
var held := {} # {"hour", "weather"}: kept as they are, for trials
var marks: Array = [] # where lightning is about to strike
var _phase_told := ""
var _weather_told := ""
var _land_told := Vector2i(-1, -1)
var _noises := []
var _noises_of := 0
var _lands := {} # area -> the land under roads and houses
var _roofs := {}
var _roofs_of := []
var _lit := {} # tiles in the light of a fire or a lamp
var _over_map := {} # what the world map shows, and for which hour

func _init(owner_campaign):
	campaign = owner_campaign
	main = campaign.main

static func of(main_node):
	return main_node.campaign.open_sky if is_instance_valid(main_node) and "campaign" in main_node and main_node.campaign else null

func pack() -> Dictionary: return {"phase": _phase_told, "weather": _weather_told, "paid": paid.duplicate()}

func unpack(data: Dictionary):
	_phase_told = str(data.get("phase", ""))
	_weather_told = str(data.get("weather", ""))
	paid = data.get("paid", {}).duplicate()
	marks.clear()

# ------------------------------------------------------------------- the hours

# Counted on without a break from midnight before the journey began.
func hours() -> float: return SETS_OUT_AT + float(campaign.elapsed_turns) / TURNS_AN_HOUR

func hour_of_day() -> float: return float(held.hour) if held.has("hour") else fposmod(hours(), 24.0)

# Every degree of the night's depth makes the nights themselves longer.
func night_from() -> float: return NIGHT_FROM - LONGER * campaign.heat.degree()

func night_until() -> float: return NIGHT_UNTIL + LONGER * campaign.heat.degree()

func phase() -> String: return phase_at(hour_of_day())

func phase_at(hour: float) -> String:
	if hour < night_until() or hour >= night_from(): return "night"
	if hour < night_until() + DAWN_LASTS: return "dawn"
	if hour >= night_from() - DUSK_LASTS: return "evening"
	return "morning" if hour < 10.0 else "noon"

func is_night() -> bool: return phase() == "night"

# From now until it is that hour again: a whole day, if it is so just now.
func turns_to(hour: float) -> int:
	var turns = ceili(fposmod(hour - hour_of_day(), 24.0) * TURNS_AN_HOUR)
	return turns if turns > 0 else 24 * TURNS_AN_HOUR

func turns_to_next_phase() -> int:
	var now = phase()
	for turns in range(1, 24 * TURNS_AN_HOUR):
		if phase_at(fposmod(hour_of_day() + float(turns) / TURNS_AN_HOUR, 24.0)) != now: return turns
	return 24 * TURNS_AN_HOUR

static func _clock(hour: float) -> String: return "%d時" % int(hour)

func hour_text() -> String: return "%s %s" % [PHASES[phase()], _clock(hour_of_day())]

# The hour after so many more turns, as the world map puts it.
func hour_text_in(turns: int) -> String:
	var hour = fposmod(hour_of_day() + float(turns) / TURNS_AN_HOUR, 24.0)
	return "%s %s" % [PHASES[phase_at(hour)], _clock(hour)]

# 0 at night, 1 in the day, and what lies between around sunrise and sunset.
func daylight() -> float:
	var hour = hour_of_day()
	var up = smoothstep(night_until() - 0.5, night_until() + DAWN_LASTS + 0.5, hour)
	var down = smoothstep(night_from() - DUSK_LASTS + 0.5, night_from() + 0.5, hour)
	return clampf(up - down, 0.0, 1.0)

# ----------------------------------------------------------------- the weather

func is_outside() -> bool: return main.current_floor == 0 and not main._is_on_world_map

func in_village() -> bool:
	return main._is_grid_in_bounds(main._world_player_pos) and not main._world_map_data.is_empty() and main._world_map_data[main._world_player_pos.x][main._world_player_pos.y] == W.VILLAGE

# Over the player's head; "" below ground.
func weather() -> String:
	if main.current_floor != 0: return ""
	return str(held.weather) if held.has("weather") else over(main._world_player_pos)

func over(area: Vector2i) -> String: return weather_at(area, hours())

func weather_at(area: Vector2i, hour: float) -> String:
	if hour < SETS_OUT_AT + CALM_HOURS and campaign.heat.loop == 0: return "clear"
	if main._world_map_data.is_empty(): return "clear"
	hour = floorf(hour)
	var land = _land(area)
	var clouds = _evenly(0, area, hour)
	var wet = clouds + (_moisture(land) - 0.5) * DAMP
	var time = fposmod(hour, 24.0)
	if wet >= RAIN_FROM: return "snow" if land in COLD else "storm" if clouds >= STORM_FROM else "rain"
	if land in DRY and _evenly(1, area, hour) >= SAND_FROM: return "sand"
	if land in MISTY and time >= night_until() - 1.0 and time < night_until() + 4.0 and _evenly(1, area, hour) >= FOG_FROM: return "fog"
	if wet >= CLOUD_FROM: return "cloud"
	if phase_at(time) == "night" and _evenly(2, area, hour) >= (STARS_FROM - 0.3 if land == W.ANOMALY_ZONE else STARS_FROM): return "stars"
	return "clear"

func _land(area: Vector2i) -> int:
	if not _lands.has(area): _lands[area] = main.countryside().land(area)
	return _lands[area]

static func _moisture(land: int) -> float:
	var between = BiomeDefinitions.BiomeData.get(land, {}).get("moisture_range", [0.3, 0.7])
	return (between[0] + between[1]) / 2.0

# Noise that drifts by, put on a scale on which every value is as likely as any other.
func _evenly(which: int, area: Vector2i, hour: float) -> float:
	var key = main.countryside().key
	if _noises_of != key or _noises.is_empty():
		_noises.clear()
		_noises_of = key
		_lands.clear()
		for i in 3:
			var noise = FastNoiseLite.new()
			noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			noise.fractal_type = FastNoiseLite.FRACTAL_NONE
			noise.frequency = [0.085, 0.11, 0.06][i]
			noise.seed = absi(hash([key, "sky", i])) % 1000000
			_noises.append(noise)
	var value = _noises[which].get_noise_3d(area.x - hour * DRIFT, area.y, hour * TURNOVER)
	return clampf(0.5 + 0.5 * signf(value) * pow(absf(value) / 0.86, 0.72), 0.0, 1.0)

func _spec(what := "", fallback = null):
	return WEATHER.get(weather(), {}).get(what, fallback)

# ------------------------------------------------------------------- the roofs

# Whatever the open country cannot reach without passing a wall or a door.
func under_sky(cell: Vector2i) -> bool:
	if not is_outside(): return false
	var here = [main._floor_epoch, main._world_player_pos]
	if _roofs_of != here:
		_roofs_of = here
		_find_roofs()
	return not _roofs.has(cell)

func _find_roofs():
	_roofs.clear()
	var land: Array = main._map_data
	if land.is_empty(): return
	var shut = [C.WALL, C.WOOD_WALL, C.DOOR_CLOSED, C.DOOR_OPEN, C.DOOR_LOCKED]
	var size = Vector2i(land.size(), land[0].size())
	if not land.any(func(column): return C.WOOD_WALL in column or C.WALL in column): return
	var open := {}
	var edge: Array[Vector2i] = []
	for x in size.x: for y in size.y:
		if (x == 0 or y == 0 or x == size.x - 1 or y == size.y - 1) and not land[x][y] in shut:
			open[Vector2i(x, y)] = true
			edge.append(Vector2i(x, y))
	while not edge.is_empty():
		var at = edge.pop_back()
		for step in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next = at + step
			if next.x < 0 or next.y < 0 or next.x >= size.x or next.y >= size.y or open.has(next) or land[next.x][next.y] in shut: continue
			open[next] = true
			edge.append(next)
	for x in size.x: for y in size.y:
		if not open.has(Vector2i(x, y)): _roofs[Vector2i(x, y)] = true

# ---------------------------------------------------------------------- seeing

# How many tiles the player sees just now.
func sight() -> int:
	if not is_outside(): return PLAIN_SIGHT
	var reach = NIGHT_SIGHT if is_night() else roundi(lerpf(NIGHT_SIGHT, DAY_SIGHT, daylight()))
	if is_night():
		# The guiding stars found so far give their light back, and all of the sky does in the end.
		reach = mini(PLAIN_SIGHT, reach + campaign.cores.size() / 2 + (2 if campaign.furnace_quiet else 0))
	if in_village() or not is_night(): reach = maxi(reach, PLAIN_SIGHT) # lamps in the windows
	return maxi(LEAST_SIGHT, mini(roundi(reach * float(_spec("sight", 1.0))) + int(_spec("brighter", 0)), int(_spec("cap", DAY_SIGHT))))

# By day the player sees farther than any foe does. One that is beyond their
# sight and minds its own business need not stop a walk, a rest or a journey.
func is_of_concern(foe) -> bool:
	return not is_outside() or foe.noticed_player or foe.hunting or Vector2(_cell(foe)).distance_to(Vector2(_cell(main.player))) <= FAR

# Whoever turns up in an area just entered does so out of the player's sight.
func unseen_from() -> int: return maxi(FAR, sight() + 1) if is_outside() else FAR

# How far one of the others sees the target; the player is seen by a fire as in broad day.
func foe_sight(foe, target_cell: Vector2i) -> float:
	if not is_outside(): return FAR
	var reach: int = FAR if "enemy_id" in foe and str(foe.enemy_id) in NIGHT_EYES else FOES_SIGHT[phase()]
	if in_village(): reach = maxi(reach, PLAIN_SIGHT)
	reach += int(_spec("foes", 0))
	if _lit.has(target_cell): reach = FAR
	return maxi(LEAST_SIGHT, mini(reach, int(_spec("foes_cap", FAR))))

# Fires and lamps are seen from afar at night, with whoever stands by them.
# Worked out anew with every look around.
func look_for_lights(from: Vector2i) -> Dictionary:
	_lit.clear()
	if not is_outside() or phase() != "night" or sight() >= FAR or _spec("cap") != null: return _lit
	var sources := {}
	for cell in main._burning_grass: sources[cell] = true
	if main.world_objects:
		for thing in main.world_objects.objects:
			if is_instance_valid(thing) and thing.Defs.DEFS.get(thing.get_kind(), {}).has("light") and not main.world_objects.is_spent(thing): sources[thing.get_grid()] = true
	var around = int(GLOW_REACH)
	for source in sources:
		if Vector2(source).distance_to(Vector2(from)) > FAR + GLOW_REACH: continue
		for x in range(source.x - around, source.x + around + 1):
			for y in range(source.y - around, source.y + around + 1):
				var cell = Vector2i(x, y)
				if Vector2(cell).distance_to(Vector2(source)) <= GLOW_REACH + 0.3 and main._is_grid_in_bounds(cell): _lit[cell] = true
	return _lit

# The light that lies over everything, that of the player's lamp, and how strong the lamp seems.
const NIGHT_LIGHT = Color(0.185, 0.205, 0.300)
const DAY_LIGHT = Color(0.98, 1.0, 0.96)
const SUNRISE = Color(0.60, 0.50, 0.52)
const SUNSET = Color(0.66, 0.48, 0.36)
const UNDER_CLOUDS = {"cloud": 0.86, "rain": 0.72, "storm": 0.58, "fog": 0.84, "snow": 0.88, "sand": 0.80}
const CAST = {"rain": Color(0.92, 0.98, 1.08), "storm": Color(0.90, 0.96, 1.10), "fog": Color(1.0, 1.01, 1.02), "snow": Color(0.97, 1.0, 1.07), "sand": Color(1.16, 1.0, 0.78)}

func light(night: Color, lamp: Color, energy: float) -> Array:
	var day = daylight()
	var lies = night.lerp(DAY_LIGHT, day)
	var low = 1.0 - absf(day * 2.0 - 1.0) # the sun near the horizon
	if low > 0.0: lies = lies.lerp(SUNRISE if hour_of_day() < 12.0 else SUNSET, low * 0.75)
	var over_us = weather()
	var dimmed = lerpf(1.0, UNDER_CLOUDS.get(over_us, 1.0), day)
	var cast: Color = Color.WHITE.lerp(CAST.get(over_us, Color.WHITE), 0.4 + 0.6 * day)
	lies = Color(lies.r * dimmed * cast.r, lies.g * dimmed * cast.g, lies.b * dimmed * cast.b)
	return [lies, lamp.lerp(Color(1.0, 0.96, 0.90), day), energy * lerpf(1.0, 0.30, day)]

# --------------------------------------------------------- what it does to things

# Damage by fire or lightning to someone out in the rain.
func weigh(who, amount: int, elements: Array) -> int:
	if amount <= 0 or not ("electric" in elements or "fire" in elements) or not soaks(_cell(who)): return amount
	var share = 1.0
	if "electric" in elements: share *= WET_THUNDER
	if "fire" in elements: share *= WET_FIRE
	return maxi(1, roundi(amount * share))

func soaks(cell: Vector2i) -> bool: return _spec("wet", false) and under_sky(cell)

func fire_spreads(chance: float, cell: Vector2i) -> float: return chance * float(_spec("fire", 1.0)) if under_sky(cell) else chance

func puts_out(cell: Vector2i) -> bool:
	return is_outside() and _spec("quench") != null and under_sky(cell) and randf() < float(_spec("quench"))

# Turns a gas loses at once, on top of the one that passes.
func thins_gas(cell: Vector2i) -> int: return int(_spec("gas", 0)) if is_outside() and under_sky(cell) else 0

func arrivals(every: int) -> int: return roundi(every * NIGHT_HURRY) if is_outside() and is_night() else every

# The kinds that live here, and at night those that come out besides.
func company(kinds: Array) -> Array:
	if not is_outside() or not is_night() or in_village(): return kinds
	var more = []
	for step in campaign.requests._tier() + 1: more.append_array(NIGHT_KINDS[step])
	return kinds + more.map(func(id): return EnemyDatabase.get_enemy_def(id)).filter(func(kind): return not kind.is_empty())

# --------------------------------------------------------------- the passing turn

# After everybody has moved.
func tick():
	if main._is_on_world_map or main.player.hp <= 0: return
	if tell():
		main._calculate_fov()
		main._draw_map()
	if not is_outside():
		marks.clear()
		return
	_strike()
	match weather():
		"storm": _aim()
		"snow": _freeze()
		"stars": if under_sky(_cell(main.player)):
			if campaign.elapsed_turns % STARS_GIVE_EVERY == 0: _give_mp(1)
			if campaign.elapsed_turns % GRAIN_EVERY == 0: campaign.lamps.gather()
	if _spec("wet", false): _wash()

func _cell(who) -> Vector2i: return main.tile_map.local_to_map(who.position)

func _give_mp(amount: int):
	if main.player.mp >= main.player.max_mp: return
	main.player.mp = mini(main.player.max_mp, main.player.mp + amount)

# Says what has changed overhead, and lets it be seen and heard. True if anything has.
func tell() -> bool:
	campaign.refresh_sky()
	main.light_the_sky()
	if not is_outside(): return false
	for npc in main.get_tree().get_nodes_in_group("npcs"):
		if not is_instance_valid(npc) or not "dozing" in npc: continue
		npc.dozing = is_abed(npc)
		if npc.dozing: Furnishing.to_bed(main, npc)
	var now = phase()
	var falls = weather()
	var changed = now != _phase_told or falls != _weather_told
	if now != _phase_told:
		var first = _phase_told == ""
		_phase_told = now
		if not first or now == "night": _tell_phase(now)
	if falls != _weather_told:
		var before = _weather_told
		_weather_told = falls
		if TELLS.has(falls): _log(TELLS[falls])
		elif GOES.has(before): _log(GOES[before])
	if changed: main.air_changed()
	return changed

func _tell_phase(now: String):
	match now:
		"dawn": _log("東の空が白んできた。")
		"morning": _log("朝になった。%s（見える範囲 %dマス）" % ["遠くまで見渡せる。" if sight() >= FAR else "", sight()])
		"evening": _log("日が傾いてきた。（見える範囲 %dマス）" % sight())
		"night":
			_log("日が暮れた。" + ("家々の灯りで、里の中は見通せる。" if in_village() else "見える範囲は%dマス。たいていの敵からも見つかりにくいが、夜の魔物がうろつき始める。" % sight()))
			main.travel.night_falls()

# Whoever burns out there stops burning.
func _wash():
	for who in main.get_tree().get_nodes_in_group("entities"):
		if not is_instance_valid(who) or who.is_queued_for_deletion() or not "status_effects" in who or not who.status_effects.has("burn") or not soaks(_cell(who)): continue
		if who == main.player: who.remove_status_effect("burn")
		else: who.status_effects.erase("burn")
		if who == main.player or who.visible: _log("雨に打たれて、%sの火が消えた。" % ("体" if who == main.player else who.enemy_name))

# Ponds close from the rim.
func _freeze():
	var from = _cell(main.player)
	var rim := []
	var taken := {}
	for who in main.get_tree().get_nodes_in_group("entities"):
		if is_instance_valid(who): taken[_cell(who)] = true
	for x in range(from.x - 12, from.x + 13):
		for y in range(from.y - 12, from.y + 13):
			var cell = Vector2i(x, y)
			if not main._is_grid_in_bounds(cell) or main._map_data[x][y] != C.WATER or taken.has(cell) or not under_sky(cell): continue
			for step in CROSS.slice(1):
				var beside = cell + step
				if main._is_grid_in_bounds(beside) and main._map_data[beside.x][beside.y] != C.WATER:
					rim.append(cell)
					break
	if rim.is_empty(): return
	rim.shuffle()
	for cell in rim.slice(0, 2):
		main._map_data[cell.x][cell.y] = C.ICE
		main._frozen_tiles[cell] = {"permanent": true}
		main._update_astar_tile(cell, false)
	main._calculate_fov()
	main._draw_map()

# ------------------------------------------------------------------- lightning

func _aim():
	if not marks.is_empty() or in_village() or randi() % BOLT_EVERY != 0: return
	var from = _cell(main.player)
	var tall := []
	var any := []
	for x in range(from.x - BOLT_AROUND, from.x + BOLT_AROUND + 1):
		for y in range(from.y - BOLT_AROUND, from.y + BOLT_AROUND + 1):
			var cell = Vector2i(x, y)
			if not main._is_grid_in_bounds(cell) or not main._visible_tiles[x][y] or not under_sky(cell): continue
			# Nobody who walks along by himself is struck without having had a say.
			if main._walks_by_itself or main.travel.walking or not _can_step_aside():
				if MapDefinitions.steps(from, cell) < 4: continue
			any.append(cell)
			if main._map_data[x][y] in [C.TREE, C.TREE_FRUIT] or main._is_wet_tile(cell): tall.append(cell)
	if any.is_empty(): return
	aim_at(tall.pick_random() if not tall.is_empty() and randf() < 0.5 else any.pick_random())

func aim_at(cell: Vector2i):
	marks = CROSS.map(func(step): return cell + step).filter(func(at): return main._is_grid_in_bounds(at) and main._map_data[at.x][at.y] != C.WALL)
	if _cell(main.player) in marks:
		_log("空が光った。次の自分の行動で、赤いマスから離れよう。")
		main._is_butchering = false
		main._cancel_active_auto_movement()

func _can_step_aside() -> bool:
	return not FurnaceHeat.HELPLESS.any(func(state): return main.player.has_status_effect(state))

func _strike():
	if marks.is_empty(): return
	var cells = marks.duplicate()
	marks.clear()
	StrikeEffect.strike(main, cells, "light")
	if cells.any(func(cell): return main._visible_tiles[cell.x][cell.y]): _log("雷が落ちた！")
	if is_instance_valid(main.ambience): main.ambience.thunder()
	var struck := {}
	for who in main.get_tree().get_nodes_in_group("entities"):
		if not is_instance_valid(who) or who.is_queued_for_deletion() or not who.has_method("take_damage") or not _cell(who) in cells: continue
		if main.CrystalWard.keeps_off(main, who, "落雷"): continue
		struck[who] = true
	for who in struck:
		var hurt = clampi(roundi(who.max_hp * BOLT_SHARE), 4, BOLT_MOST) if who == main.player else BOLT
		who.take_damage(hurt, null, ["electric"])
	main.hazard_manager.scorch([cells[0]])

# ------------------------------------------------------------------- the people

static func _is_of_a_house(npc) -> bool:
	return is_instance_valid(npc) and "is_npc" in npc and npc.is_npc and not npc.is_in_group("allies") and npc.home_rect.size != Vector2i.ZERO

func _night_number() -> int: return floori((hours() + 12.0) / 24.0)

func is_bedtime(hour: float = hour_of_day()) -> bool:
	var from = night_from() + BED_FROM
	var until = night_until()
	return hour >= from or hour < until

func is_abed(npc) -> bool:
	if not is_outside() or not _is_of_a_house(npc) or not is_bedtime(): return false
	if str(npc.enemy_id) == "guard" or ResidentLore.role_of(npc) == "innkeeper" or npc.hp < npc.max_hp or npc.fear >= 50: return false
	return int(npc.get_meta("woken", -1)) != _night_number()

func wake(npc):
	npc.set_meta("woken", _night_number())
	npc.dozing = false

# Something was taken in a sleeper's home. True if they have noticed.
func stirs(npc) -> bool:
	if MapDefinitions.steps(_cell(npc), _cell(main.player)) > STIRS_WITHIN or randf() >= STIRS: return false
	wake(npc)
	_log("物音で、%sが目を覚ました！" % npc.enemy_name)
	return true

# Talked to: who was asleep is up now, and not pleased.
func rouse(npc) -> String:
	if not is_abed(npc): return ""
	wake(npc)
	npc.affection = clampi(npc.affection - ILL_HUMOUR, -100, 100)
	return WOKEN_LINE

# ---------------------------------------------------------------------- the inn

func inn_price() -> int: return INN_PRICES[campaign.requests._tier()]

func inn_offers(npc) -> Array:
	if not is_outside() or ResidentLore.role_of(npc) != "innkeeper" or not _is_of_a_house(npc): return []
	if has_bed(): return [BACK]
	var offers = [STAY % inn_price()]
	if phase() in ["morning", "noon"]: offers.append(NAP % ceili(inn_price() / 2.0))
	return offers

# True when it was one of the inn's offers and a bed was taken: Slumber.stay()
# is to follow.
func takes_bed(option: String) -> bool:
	if not main._get_enemies_of_concern().is_empty():
		_log("敵が近くにいるので眠れない。")
		return false
	if option == BACK: return has_bed()
	var whole = option == STAY % inn_price()
	if not whole and option != NAP % ceili(inn_price() / 2.0): return false
	var price = inn_price() if whole else ceili(inn_price() / 2.0)
	if main.player.gold < price:
		_log("所持金が足りない。（%dG必要）" % price)
		return false
	main.player.gold -= price
	paid = {"until": campaign.elapsed_turns + turns_to(maxf(MORNING, night_until() + 0.5) if whole else night_from()), "at": VillageLife.village_key(main), "whole": whole}
	return true

# Whether a bed is still the player's here, for what they have paid.
func has_bed() -> bool: return not paid.is_empty() and campaign.elapsed_turns < int(paid.until) and str(paid.at) == VillageLife.village_key(main)

# They have slept all through what was paid for (Slumber). Returns how to say so.
func slept_well() -> String:
	var player = main.player
	var whole = bool(paid.get("whole", true))
	paid = {}
	player.heal(player.max_hp, true)
	_give_mp(player.max_mp)
	player.Drowsiness.ease_off(player, player.drowsiness)
	player.skill_cooldowns.clear()
	player._update_skill_ui()
	if is_instance_valid(main.area_title): main.area_title.announce(PHASES[phase()], main.area_display_name()[0])
	return "宿で%sまで眠った。%s傷も深手も癒え、MPも戻り、眠気もすっかり抜けた。" % ["朝" if whole else "日暮れ", "" if whole else "ひと休みして、"]

# ------------------------------------------------------------- on the world map

const MAP_INK = {"rain": Color(0.62, 0.80, 1.0, 0.75), "storm": Color(0.98, 0.90, 0.45, 0.85), "snow": Color(1.0, 1.0, 1.0, 0.85), "fog": Color(0.88, 0.92, 0.94, 0.55), "sand": Color(0.98, 0.84, 0.52, 0.80), "stars": Color(1.0, 0.95, 0.78, 0.55)}
const MAP_STROKES = {
	"rain": [[11, 8, 8, 15], [21, 11, 18, 18], [14, 19, 11, 26], [25, 21, 22, 28]],
	"storm": [[18, 5, 12, 15], [12, 15, 19, 15], [19, 15, 13, 27]],
	"snow": [[8, 9, 12, 9], [10, 7, 10, 11], [20, 15, 24, 15], [22, 13, 22, 17], [10, 23, 14, 23], [12, 21, 12, 25]],
	"fog": [[5, 10, 19, 10], [12, 16, 27, 16], [6, 22, 21, 22]],
	"sand": [[4, 10, 12, 7], [12, 7, 20, 10], [20, 10, 28, 7], [4, 19, 12, 16], [12, 16, 20, 19], [20, 19, 28, 16]],
	"stars": [[13, 15, 19, 15], [16, 12, 16, 18]],
}

# Where it rains or snows just now, over every land.
func draw_over_map(overlay: Node2D):
	var now = [floori(hours()), held.hash(), main.countryside().key, campaign.heat.degree()]
	if _over_map.get("of") != now:
		_over_map = {"of": now, "lines": {}}
		for x in main._world_map_data.size():
			for y in main._world_map_data[x].size():
				if main._world_map_data[x][y] in [W.SEA, W.MOUNTAIN]: continue # nobody goes there
				var falls = weather() if Vector2i(x, y) == main._world_player_pos else over(Vector2i(x, y))
				if not MAP_STROKES.has(falls): continue
				if not _over_map.lines.has(falls): _over_map.lines[falls] = PackedVector2Array()
				var at = Vector2(x, y) * TILE
				for stroke in MAP_STROKES[falls]: _over_map.lines[falls].append_array([at + Vector2(stroke[0], stroke[1]), at + Vector2(stroke[2], stroke[3])])
	for falls in _over_map.lines:
		overlay.draw_multiline(_over_map.lines[falls], Color(0, 0, 0, MAP_INK[falls].a * 0.6), 5.0)
		overlay.draw_multiline(_over_map.lines[falls], MAP_INK[falls], 2.0)

func tooltip(area: Vector2i, steps := 0) -> String:
	if not main._is_grid_in_bounds(area) or main._world_map_data[area.x][area.y] in [W.SEA, W.MOUNTAIN]: return ""
	var falls = weather() if area == main._world_player_pos else over(area)
	return "\n天気：" + WEATHER[falls].name if steps <= 0 else "\n着くころ：%s" % hour_text_in(steps)

func weather_name() -> String: return WEATHER[weather()].name if WEATHER.has(weather()) else ""

func _log(text: String):
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, COLOR)
