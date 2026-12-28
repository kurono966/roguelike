class_name WorldObjectDefs
extends RefCounted

# Things that stand in the wilderness: scenery that only gives the land texture,
# and places the player can use with Enter (standing on them or beside them).
# Each surface area gets its own set at generation; their state then travels with
# the area's floor cache and the save file. See world_object_manager.gd.

const CellType = MapDefinitions.CellType
const WorldCell = MapDefinitions.WorldCell
const MAP_WIDTH = MapDefinitions.MAP_WIDTH
const MAP_HEIGHT = MapDefinitions.MAP_HEIGHT

# mode: "decor" (look only), "once" (spent after use), "cooldown" (renews after
# `cooldown` turns), "consume" (disappears), "info" (free, any number of times).
# spot: "open" walkable ground, "near_water" ground beside water, "roadside" ground
# beside a road, "rock" an existing boulder beside open ground (blocks movement),
# "solid_rock" / "solid_water": open ground turned into a boulder / water, only
# where all 8 neighbours are open so no passage can be cut.
const DEFS = {
	# --- scenery ---
	"flowers": {"name": "野の花", "mode": "decor", "spot": "open", "variants": 4,
		"desc": "風に揺れる小さな花。"},
	"stump": {"name": "切り株", "mode": "decor", "spot": "open",
		"desc": "誰かが木を伐った跡。年輪が残っている。"},
	"fallen_log": {"name": "倒木", "mode": "decor", "spot": "open",
		"desc": "苔むした倒木。またいで通れる。"},
	"reeds": {"name": "葦の群れ", "mode": "decor", "spot": "near_water",
		"desc": "水辺に群れる葦。穂が揺れている。"},
	"cactus": {"name": "サボテン", "mode": "decor", "spot": "open",
		"desc": "乾いた土地に根を張るサボテン。"},
	"dead_bush": {"name": "枯れ草の茂み", "mode": "decor", "spot": "open",
		"desc": "からからに乾いた茂み。"},
	"pebbles": {"name": "小石の山", "mode": "decor", "spot": "open",
		"desc": "転がる小石。足元に気をつけよう。"},
	"snow_mound": {"name": "雪だまり", "mode": "decor", "spot": "open",
		"desc": "吹き溜まった雪。"},
	"crystal_shard": {"name": "浮かぶ結晶片", "mode": "decor", "spot": "open", "light": Color(0.5, 0.85, 1.0), "light_energy": 0.35,
		"desc": "かすかに光りながら宙に浮く結晶。"},
	# --- places to use ---
	"herb": {"name": "薬草", "mode": "cooldown", "cooldown": 300, "spot": "open", "verb": "摘む",
		"desc": "苦みのある薬草。噛むと傷も深手も癒え、毒が抜ける。", "spent_desc": "摘まれた薬草。また芽吹くまで待とう。"},
	"berry_bush": {"name": "木の実の茂み", "mode": "cooldown", "cooldown": 250, "spot": "open", "verb": "摘む",
		"desc": "赤い木の実がなっている。", "spent_desc": "実を摘み終えた茂み。"},
	"mushroom": {"name": "キノコ", "mode": "consume", "spot": "open", "verb": "食べる",
		"desc": "見慣れないキノコ。食べられるかどうかは運次第。"},
	"beehive": {"name": "蜂の巣", "mode": "cooldown", "cooldown": 400, "spot": "open", "verb": "蜜を取る",
		"desc": "甘い蜜が詰まった巣。蜂が見張っている。", "spent_desc": "蜜を取られた巣。蜂が戻るのを待とう。"},
	"chest": {"name": "古びた宝箱", "mode": "once", "spot": "open", "verb": "開ける",
		"desc": "誰かが隠した宝箱。罠がないとは限らない。", "spent_desc": "空になった宝箱。"},
	"bones": {"name": "旅人の亡骸", "mode": "once", "spot": "open", "verb": "調べる",
		"desc": "行き倒れた旅人の骨。荷物が残っているかもしれない。", "spent_desc": "調べ終えた亡骸。安らかに。"},
	"frozen_traveler": {"name": "氷漬けの冒険者", "mode": "once", "spot": "open", "verb": "氷を砕く",
		"desc": "氷に閉じ込められた冒険者。装備がそのまま残っている。", "spent_desc": "砕けた氷の塊。"},
	"campfire": {"name": "焚き火", "mode": "cooldown", "cooldown": 150, "spot": "open", "verb": "休む", "light": Color(1.0, 0.62, 0.28), "light_energy": 0.9,
		"desc": "まだ燃えている焚き火。あたれば体が休まり、深手も癒える。", "spent_desc": "燃え尽きかけた焚き火。また火が育つまで待とう。"},
	"signpost": {"name": "道標", "mode": "info", "spot": "roadside", "verb": "読む",
		"desc": "行き先が刻まれた古い道標。"},
	"shrine": {"name": "星見の祠", "mode": "cooldown", "cooldown": 600, "spot": "open", "verb": "祈る", "light": Color(1.0, 0.78, 0.45), "light_energy": 0.45,
		"desc": "昔の旅人が、星に無事を祈った祠。灯明がともっている。祈れば深手まで癒える。", "spent_desc": "灯明の消えた祠。"},
	"stele": {"name": "古い石碑", "mode": "info", "spot": "solid_rock", "verb": "読む", "light": Color(0.55, 0.85, 1.0), "light_energy": 0.25,
		"desc": "古い文字が刻まれた石碑。この一帯の地形も彫られている。"},
	"ore": {"name": "鉱脈", "mode": "once", "spot": "rock", "verb": "掘る",
		"desc": "岩肌に金色の鉱石がのぞいている。", "spent_desc": "掘り尽くされた鉱脈。"},
	"well": {"name": "古井戸", "mode": "cooldown", "cooldown": 120, "spot": "solid_water", "verb": "水を飲む",
		"desc": "石組みの古い井戸。冷たい水が湧いている。", "spent_desc": "水位の下がった井戸。しばらく待とう。"},
	"wisp": {"name": "鬼火", "mode": "consume", "spot": "open", "verb": "触れる", "light": Color(0.55, 0.8, 1.0), "light_energy": 0.6,
		"desc": "ゆらゆらと漂う青白い火。触れると何が起きるかわからない。"},
}

# Those that fire takes hold of: for how many turns, and how readily they hand
# it on each turn (%). Nothing is left of them. A cactus is too full of water for
# it; a chest is bound in iron.
const BURNS = {
	"flowers": {"turns": 4, "spread": 50}, "reeds": {"turns": 4, "spread": 50},
	"dead_bush": {"turns": 4, "spread": 70}, "herb": {"turns": 4, "spread": 50},
	"mushroom": {"turns": 4, "spread": 30}, "berry_bush": {"turns": 6, "spread": 50},
	"stump": {"turns": 8, "spread": 30}, "fallen_log": {"turns": 8, "spread": 30},
	"beehive": {"turns": 6, "spread": 30}, "signpost": {"turns": 8, "spread": 30},
}

# Lines carved on a stele; one is chosen per stone.
const STELE_LORE = [
	"「五つの迷宮に、落ちた星が一つずつ眠る」",
	"「星の落ちた夜、空には何も残らなかった」",
	"「旅人よ、水と火の道を急ぐなかれ」",
	"「星守は、己が守る星の名を忘れた」",
	"「北の雪に眠る者、氷の下で剣を抱く」",
	"「深き森の鬼火は、迷う者を導き、また惑わす」",
	"「魔物とは、落ちた星のかけらを呑んだものなり」",
	"「名のない星は、呼ばれるのを待っている」",
	"「測った者の線は、帰らぬ後も道となる」",
]

# Biome families: which scenery fills them and which places may appear.
# "places": [kind, chance a given area gets any, min, max]
const FAMILIES = {
	"meadow": {"decor": [["flowers", 6], ["stump", 1], ["pebbles", 1]], "decor_count": [12, 20],
		"places": [["herb", 0.6, 1, 2], ["berry_bush", 0.5, 1, 2], ["beehive", 0.25, 1, 1], ["well", 0.2, 1, 1],
			["campfire", 0.2, 1, 1], ["chest", 0.2, 1, 1], ["shrine", 0.08, 1, 1]]},
	"forest": {"decor": [["stump", 3], ["fallen_log", 3], ["flowers", 2]], "decor_count": [10, 18],
		"places": [["herb", 0.6, 1, 2], ["berry_bush", 0.5, 1, 2], ["mushroom", 0.8, 2, 4], ["beehive", 0.35, 1, 1],
			["campfire", 0.15, 1, 1], ["chest", 0.2, 1, 1], ["shrine", 0.08, 1, 1], ["wisp", 0.06, 1, 1]]},
	"wet": {"decor": [["reeds", 5], ["fallen_log", 1], ["flowers", 1]], "decor_count": [10, 18],
		"places": [["herb", 0.5, 1, 2], ["mushroom", 0.7, 1, 3], ["bones", 0.2, 1, 1], ["chest", 0.15, 1, 1], ["wisp", 0.15, 1, 1]]},
	"dry": {"decor": [["cactus", 3], ["dead_bush", 4], ["pebbles", 2]], "decor_count": [10, 16],
		"places": [["bones", 0.6, 1, 2], ["well", 0.3, 1, 1], ["chest", 0.2, 1, 1], ["stele", 0.25, 1, 1], ["campfire", 0.15, 1, 1]]},
	"rock": {"decor": [["pebbles", 5], ["dead_bush", 1], ["stump", 1]], "decor_count": [10, 16],
		"places": [["ore", 0.8, 1, 3], ["stele", 0.3, 1, 1], ["bones", 0.25, 1, 1], ["chest", 0.15, 1, 1], ["shrine", 0.08, 1, 1]]},
	"cold": {"decor": [["snow_mound", 6], ["pebbles", 1], ["dead_bush", 1]], "decor_count": [12, 20],
		"places": [["frozen_traveler", 0.35, 1, 1], ["ore", 0.4, 1, 2], ["campfire", 0.25, 1, 1], ["chest", 0.15, 1, 1], ["stele", 0.1, 1, 1]]},
	"shore": {"decor": [["reeds", 4], ["pebbles", 2], ["flowers", 2]], "decor_count": [10, 16],
		"places": [["herb", 0.3, 1, 1], ["bones", 0.2, 1, 1], ["chest", 0.2, 1, 1], ["campfire", 0.2, 1, 1]]},
	"strange": {"decor": [["crystal_shard", 6], ["pebbles", 1]], "decor_count": [10, 16],
		"places": [["wisp", 0.9, 1, 3], ["stele", 0.5, 1, 1], ["chest", 0.25, 1, 1]]},
	"road": {"decor": [["flowers", 3], ["pebbles", 2], ["stump", 1]], "decor_count": [8, 14],
		"places": [["signpost", 0.9, 1, 1], ["campfire", 0.35, 1, 1], ["well", 0.2, 1, 1], ["bones", 0.15, 1, 1], ["shrine", 0.15, 1, 1]]},
	"dungeon": {"decor": [["pebbles", 3], ["dead_bush", 2]], "decor_count": [8, 12],
		"places": [["bones", 0.4, 1, 1], ["campfire", 0.4, 1, 1], ["signpost", 0.3, 1, 1], ["stele", 0.2, 1, 1]]},
}

static func family_of(local_type: int) -> String:
	match local_type:
		WorldCell.GRASS, WorldCell.GRASSLAND_EDGE:
			return "meadow"
		WorldCell.FOREST, WorldCell.FOREST_EDGE, WorldCell.DEEP_FOREST, WorldCell.CONIFER_FOREST:
			return "forest"
		WorldCell.WETLAND, WorldCell.SWAMP, WorldCell.SWAMP_EDGE:
			return "wet"
		WorldCell.DRYLAND, WorldCell.DESERT, WorldCell.DESERT_EDGE, WorldCell.WASTELAND:
			return "dry"
		WorldCell.ROCKLAND, WorldCell.HIGHLAND, WorldCell.MOUNTAIN:
			return "rock"
		WorldCell.SNOWLAND, WorldCell.SNOWLAND_EDGE, WorldCell.FROZEN_LAND:
			return "cold"
		WorldCell.COAST, WorldCell.RIVERBANK, WorldCell.LAKESHORE:
			return "shore"
		WorldCell.ANOMALY_ZONE:
			return "strange"
		WorldCell.ROAD:
			return "road"
		WorldCell.DUNGEON:
			return "dungeon"
	return ""

static func is_interactive(kind: String) -> bool:
	return DEFS.has(kind) and DEFS[kind].mode != "decor"

# ---------------------------------------------------------------- placement

const OPEN_GROUND = [CellType.FLOOR, CellType.GRASS, CellType.VOLCANIC_ASH]
const EDGE_MARGIN = 1 # the land runs on over the border; only the neighbours of a spot must be within

# Picks spots on a freshly generated surface area. May turn a few open cells into
# a boulder (stele) or water (well); returns [{kind, x, y, variant}].
const MIN_USABLE_PER_AREA = 2

static func place(map_data: Array, rooms: Array, local_type: int, rng: RandomNumberGenerator) -> Array:
	var family = family_of(local_type)
	if family == "":
		return []
	var spec: Dictionary = FAMILIES[family]
	var taken = {}
	var spots = _collect_spots(map_data, rooms)
	var result = []
	for place_spec in spec.places:
		if rng.randf() >= float(place_spec[1]):
			continue
		var count = rng.randi_range(int(place_spec[2]), int(place_spec[3]))
		for i in count:
			var cell = _take_spot(spots, DEFS[place_spec[0]].spot, taken, rng)
			if cell.x < 0:
				break
			result.append(_make_entry(map_data, place_spec[0], cell, rng))
	# Every area offers at least a couple of things to use: when the rolls above
	# came up short, top up from the area's own usable kinds.
	var usable = 0
	for entry in result:
		if is_interactive(entry.kind): usable += 1
	var pool = []
	for place_spec in spec.places:
		if is_interactive(place_spec[0]): pool.append(place_spec[0])
	var tries = 0
	while usable < MIN_USABLE_PER_AREA and not pool.is_empty() and tries < 8:
		tries += 1
		var kind = pool[rng.randi_range(0, pool.size() - 1)]
		var cell = _take_spot(spots, DEFS[kind].spot, taken, rng)
		if cell.x < 0: continue
		result.append(_make_entry(map_data, kind, cell, rng))
		usable += 1
	var decor_total = rng.randi_range(int(spec.decor_count[0]), int(spec.decor_count[1]))
	var weights_total = 0
	for d in spec.decor: weights_total += int(d[1])
	for i in decor_total:
		var roll = rng.randi_range(1, weights_total)
		var kind = spec.decor[0][0]
		for d in spec.decor:
			roll -= int(d[1])
			if roll <= 0:
				kind = d[0]
				break
		var cell = _take_spot(spots, DEFS[kind].spot, taken, rng)
		if cell.x < 0 and DEFS[kind].spot != "open":
			cell = _take_spot(spots, "open", taken, rng)
		if cell.x < 0:
			continue
		result.append(_make_entry(map_data, kind, cell, rng))
	return result

static func _make_entry(map_data: Array, kind: String, cell: Vector2i, rng: RandomNumberGenerator) -> Dictionary:
	match DEFS[kind].spot:
		"solid_rock":
			map_data[cell.x][cell.y] = CellType.ROCK
		"solid_water":
			map_data[cell.x][cell.y] = CellType.WATER
	var variant = rng.randi_range(0, int(DEFS[kind].get("variants", 1)) - 1)
	if kind == "stele":
		variant = rng.randi_range(0, STELE_LORE.size() - 1)
	return {"kind": kind, "x": cell.x, "y": cell.y, "variant": variant}

static func _collect_spots(map_data: Array, rooms: Array) -> Dictionary:
	var spots = {"open": [], "near_water": [], "roadside": [], "rock": [], "solid_rock": [], "solid_water": []}
	# rooms[0] is the arrival area at the centre; the rest are buildings.
	var keep_clear: Array = []
	for i in rooms.size():
		keep_clear.append((rooms[i] as Rect2i).grow(3 if i == 0 else 1))
	for x in range(EDGE_MARGIN, MAP_WIDTH - EDGE_MARGIN):
		for y in range(EDGE_MARGIN, MAP_HEIGHT - EDGE_MARGIN):
			var pos = Vector2i(x, y)
			var cleared = false
			for rect in keep_clear:
				if rect.has_point(pos):
					cleared = true
					break
			if cleared:
				continue
			var cell = map_data[x][y]
			if cell == CellType.ROCK:
				if _count_open_neighbours(map_data, pos, false) > 0:
					spots.rock.append(pos)
				continue
			if not cell in OPEN_GROUND:
				continue
			spots.open.append(pos)
			var by_water = false
			var by_road = false
			for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
				var n = map_data[x + d.x][y + d.y]
				by_water = by_water or n == CellType.WATER
				by_road = by_road or n == CellType.ASH
			if by_water: spots.near_water.append(pos)
			if by_road: spots.roadside.append(pos)
			if _count_open_neighbours(map_data, pos, true) == 8:
				spots.solid_rock.append(pos)
				spots.solid_water.append(pos)
	return spots

static func _count_open_neighbours(map_data: Array, pos: Vector2i, include_roads: bool) -> int:
	var count = 0
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			if dx == 0 and dy == 0: continue
			var cell = map_data[pos.x + dx][pos.y + dy]
			if cell in OPEN_GROUND or (include_roads and cell == CellType.ASH):
				count += 1
	return count

# A spot nobody has taken, with a one-tile gap around anything placed before.
static func _take_spot(spots: Dictionary, spot_kind: String, taken: Dictionary, rng: RandomNumberGenerator) -> Vector2i:
	var pool: Array = spots.get(spot_kind, [])
	for attempt in 24:
		if pool.is_empty():
			break
		var pos: Vector2i = pool[rng.randi_range(0, pool.size() - 1)]
		var crowded = false
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				if taken.has(pos + Vector2i(dx, dy)):
					crowded = true
		if crowded:
			continue
		taken[pos] = true
		return pos
	return Vector2i(-1, -1)

# ------------------------------------------------------------------- pixel art
# 16x16, drawn at 2x. "." is transparent; other letters index PALETTE.

const PALETTE = {
	"k": Color(0.07, 0.06, 0.07), "g": Color(0.30, 0.62, 0.25), "G": Color(0.15, 0.40, 0.16),
	"l": Color(0.55, 0.80, 0.35), "b": Color(0.45, 0.29, 0.16), "B": Color(0.28, 0.17, 0.09),
	"w": Color(0.72, 0.55, 0.32), "t": Color(0.56, 0.40, 0.22), "s": Color(0.55, 0.55, 0.58),
	"S": Color(0.33, 0.33, 0.37), "h": Color(0.76, 0.76, 0.79), "y": Color(0.98, 0.85, 0.25),
	"o": Color(0.98, 0.55, 0.15), "r": Color(0.86, 0.18, 0.16), "R": Color(0.55, 0.10, 0.10),
	"u": Color(0.36, 0.56, 0.95), "c": Color(0.58, 0.90, 1.00), "C": Color(0.25, 0.55, 0.75),
	"v": Color(0.70, 0.45, 0.95), "W": Color(0.96, 0.96, 0.92), "e": Color(0.86, 0.82, 0.70),
	"E": Color(0.60, 0.56, 0.46), "a": Color(0.78, 0.68, 0.44), "n": Color(0.92, 0.95, 1.00),
	"N": Color(0.68, 0.76, 0.90), "i": Color(0.70, 0.88, 0.97), "d": Color(0.15, 0.12, 0.10),
	"f": Color(1.00, 0.94, 0.60), "q": Color(1.00, 0.80, 0.22), "Q": Color(0.70, 0.50, 0.10),
	"x": Color(0.16, 0.30, 0.58), "z": Color(0.42, 0.42, 0.45),
}

# Flower petal colours per variant ("P" in the art).
const PETALS = [Color(0.90, 0.30, 0.35), Color(0.98, 0.85, 0.30), Color(0.50, 0.62, 1.00), Color(0.95, 0.95, 0.95)]

const ART = {
	"flowers": [
		"................",
		"................",
		"...P.......P....",
		"..PyP.....PyP...",
		"...P...P...P....",
		"...g..PyP..g....",
		"...g...P...g..P.",
		"....g..g..g..PyP",
		".P..g..g..g...P.",
		"PyP.g..g.g...g..",
		".P..gg.g.g..g...",
		"..g..g.gg..g....",
		"...g.ggggg.g....",
		"....gGgGgGg.....",
		".....GGGGG......",
		"................",
	],
	"stump": [
		"................",
		"................",
		"................",
		"................",
		"................",
		"....kkkkkkkk....",
		"...kwwwwwwwwk...",
		"..kwwttttttwwk..",
		"..kwtwwwwwwtwk..",
		"..kwwttttttwwk..",
		"..kbwwwwwwwwbk..",
		"..kbbBbbbBbbbk..",
		"..kbbBbbbBbbbk..",
		".kbbbBbbbBbbbbk.",
		"kGkkkkkkkkkkkkGk",
		"................",
	],
	"fallen_log": [
		"................",
		"................",
		"................",
		"................",
		"................",
		"..gl......l.....",
		".kkkkkkkkkkkkk..",
		"kwbbbBbbbbBbbbk.",
		"kttbBbbbBbbbbbBk",
		"kwtbbbbBbbbbBbbk",
		"kwwbBbbbbbBbbbBk",
		".kkbbbbBbbbbbbk.",
		"..lkkkkkkkkkkkl.",
		"..g..l.....g....",
		"................",
		"................",
	],
	"reeds": [
		"................",
		"...b.......b....",
		"...B...b...B....",
		"...g...B...g..b.",
		"..g....g..g...B.",
		"..g...g...g...g.",
		".g....g..g...g..",
		".g...g...g...g..",
		".g...g..g...g...",
		"..g..g..g...g...",
		"..g..g.g...g....",
		"...g.g.g..g.....",
		"...g.ggg.g......",
		"....gGgGg.......",
		"..xxxGGGxxxx....",
		"................",
	],
	"cactus": [
		"................",
		"......kkk.......",
		".....kgGgk......",
		".....kglGk......",
		".kk..kglGk......",
		"kgGk.kglGk..kk..",
		"kglk.kglGk.kgGk.",
		"kglkkkglGk.kglk.",
		".kglgglGGkkkglk.",
		"..kkkkglGgglGgk.",
		".....kglGkkkkk..",
		".....kglGk......",
		".....kglGk......",
		"....kaaaaak.....",
		"...kaaaaaaak....",
		"................",
	],
	"dead_bush": [
		"................",
		"................",
		"................",
		"....B.....B.....",
		".B...B...B..B...",
		"..B..B..B..B....",
		"...B.B.B..B..B..",
		"B...BB.B.B..B...",
		".B...BBBBB.B....",
		"..BB..BBB.B.....",
		"....BB.B.BB.....",
		"......BBB.......",
		".....aBBBa......",
		"...aaaaaaaaa....",
		"................",
		"................",
	],
	"pebbles": [
		"................",
		"................",
		"................",
		"................",
		"................",
		"................",
		"................",
		"......kkk.......",
		".....khsSk......",
		"..kk.ksssSk.kk..",
		".khsk.kSSk.khsk.",
		".ksSk..kk..kSSk.",
		"..kk.kkk....kk..",
		".....khSk.......",
		".....kSSk.......",
		"......kk........",
	],
	"snow_mound": [
		"................",
		"................",
		"................",
		"................",
		"................",
		"................",
		"......kkkk......",
		"....kknnnnkk....",
		"...knnnWnnnNk...",
		"..knnWnnnnnNNk..",
		".knnnnnnnnnNNNk.",
		".knnnnnnnnNNNNk.",
		"kNnnnnnnnNNNNNNk",
		"kNNNNNNNNNNNNNNk",
		".kkkkkkkkkkkkkk.",
		"................",
	],
	"crystal_shard": [
		"................",
		"........k.......",
		".......kck......",
		"......kcWck.....",
		"......kccCk.....",
		"..k...kccCk.....",
		".kck..kcWCk..k..",
		".kcCk.kccCk.kck.",
		".kcCk.kccCk.kcCk",
		"..kCk.kcCCk.kCk.",
		"...kk.kcCCk.kk..",
		"......kcCk......",
		".....kvvvvk.....",
		"....kvvvvvvk....",
		"................",
		"................",
	],
	"herb": [
		"................",
		"................",
		"................",
		"......W.W.......",
		".....WyWyW......",
		"......W.W.......",
		"...l...g...l....",
		"..lgl..g..lgl...",
		"...gl.lgl.lg....",
		"....g.lgl.g.....",
		".lgl.ggGgg.lgl..",
		"..lggGgGgGggl...",
		"....gGgGgGg.....",
		".....GGGGG......",
		"................",
		"................",
	],
	"herb_spent": [
		"................",
		"................",
		"................",
		"................",
		"................",
		"................",
		"................",
		"................",
		"................",
		"................",
		"................",
		"......g..g......",
		".....gGgGg......",
		".....GGGGG......",
		"................",
		"................",
	],
	"berry_bush": [
		"................",
		"................",
		"................",
		".....kkkkkk.....",
		"...kkgglggGkk...",
		"..kglgrgggrgGk..",
		"..kglRgglgRgGk..",
		".kgglgggrggggGk.",
		".kglgrgggRgglGk.",
		".kgglRgglgggrGk.",
		".kgggggrggglgGk.",
		"..kGggRggggGGk..",
		"..kkGGGGGGGGkk..",
		"....kkbBbbkk....",
		"................",
		"................",
	],
	"mushroom": [
		"................",
		"................",
		"................",
		"................",
		"....kkkkk.......",
		"...krWrrrk......",
		"..krrrrWrrk.....",
		"..kRrrrrrRk.kkk.",
		"...kkkeekk.krWrk",
		".....keEk.kRrrRk",
		".....keEk..kkekk",
		".....keEk...kEk.",
		"....GkeEkG..kEk.",
		"...GgGGGGgG.GgG.",
		"................",
		"................",
	],
	"beehive": [
		"................",
		"..y.........y...",
		"......kkkk......",
		".....kqyyqk..y..",
		"....kQyyyyQk....",
		"....kqqqqqqk....",
		"...kQyyyyyyQk...",
		"...kqqqqqqqqk...",
		"..kQyyyyyyyyQk..",
		"..kqqqkddkqqqk..",
		"..kQyykddkyyQk..",
		"..kqqqqqqqqqqk..",
		"..kkkkkkkkkkkk..",
		"...GgG....GgG...",
		"................",
		"................",
	],
	"chest": [
		"................",
		"................",
		"................",
		"................",
		"...kkkkkkkkkk...",
		"..kbwwwwwwwwbk..",
		"..kwbbbbbbbbwk..",
		"..kQqqqqqqqqQk..",
		"..kbbbbkqkbbbk..",
		"..kwbbbkQkbbwk..",
		"..kwbbbbkbbbwk..",
		"..kwbbbbbbbbwk..",
		"..kQqqqqqqqqQk..",
		"..kkkkkkkkkkkk..",
		"................",
		"................",
	],
	"chest_spent": [
		"................",
		"...kkkkkkkkkk...",
		"..kbBBBBBBBBbk..",
		"..kbwwwwwwwwbk..",
		"..kQqqqqqqqqQk..",
		"..kddddddddddk..",
		"..kQqqqqqqqqQk..",
		"..kbbbbbbbbbbk..",
		"..kwbbbbbbbbwk..",
		"..kwbbbbbbbbwk..",
		"..kwbbbbbbbbwk..",
		"..kwbbbbbbbbwk..",
		"..kQqqqqqqqqQk..",
		"..kkkkkkkkkkkk..",
		"................",
		"................",
	],
	"bones": [
		"................",
		"................",
		"................",
		"................",
		"................",
		"....kkkk........",
		"...keeeek.......",
		"...kdeedk...k...",
		"...keeeek..kek..",
		"....kEEk..kek...",
		".....kk..kek....",
		"..k.....kek..kk.",
		".kek...kek..keek",
		"..keeeeeeek.kEk.",
		"...kkkkkkk...k..",
		"................",
	],
	"frozen_traveler": [
		"................",
		"...kkkkkkkkkk...",
		"..kiiiiiiiiiNk..",
		"..kiccceecciNk..",
		"..kiccceecciNk..",
		"..kicccuucciNk..",
		"..kicuuuuuciNk..",
		"..kicsuuuuscNk..",
		"..kicuuuuuciNk..",
		"..kiccucucciNk..",
		"..kiccucucciNk..",
		"..kiccbcbcciNk..",
		"..kNNNNNNNNNNk..",
		"...kkkkkkkkkk...",
		"................",
		"................",
	],
	"frozen_traveler_spent": [
		"................",
		"................",
		"................",
		"................",
		"................",
		"................",
		"................",
		"......k.........",
		".....kik...kk...",
		"..kk.kiNk.kick..",
		".kiik.kk.kicNk..",
		".kicNk...kkkk...",
		"..kkk..kk.......",
		"......kiNk......",
		".......kk.......",
		"................",
	],
	"campfire": [
		"................",
		"................",
		"................",
		".......f........",
		"......ofo.......",
		".....oyfyo......",
		".....oyffo..o...",
		"....ooyfyoo.....",
		"....rooyoor.....",
		"....krrooork....",
		"..kbBkrrrrkBbk..",
		".kbbwBkkkkBwbbk.",
		"..kBbbwbbwbbBk..",
		".s.kkkkkkkkkk.s.",
		"ss.s..s..s..s.ss",
		"................",
	],
	"campfire_b": [
		"................",
		"................",
		"........f.......",
		".......ofo......",
		"......oyfo......",
		"..o..oyffyo.....",
		".....oyfyo......",
		"....ooyfyoo.....",
		"....rooyoor.....",
		"....krrooork....",
		"..kbBkrrrrkBbk..",
		".kbbwBkkkkBwbbk.",
		"..kBbbwbbwbbBk..",
		".s.kkkkkkkkkk.s.",
		"ss.s..s..s..s.ss",
		"................",
	],
	"campfire_spent": [
		"................",
		"................",
		"................",
		"................",
		"........z.......",
		".......z........",
		"........z.......",
		".......z........",
		"................",
		"......kddk......",
		"..kbBkdRddkBbk..",
		".kbbwBkkkkBwbbk.",
		"..kBbbwbbwbbBk..",
		".s.kkkkkkkkkk.s.",
		"ss.s..s..s..s.ss",
		"................",
	],
	"signpost": [
		"................",
		".......kk.......",
		"..kkkkkkkkkkk...",
		"..kwwwwwwwwwwk..",
		"..kwtwttwtwwwwk.",
		"..kwwwwwwwwwwk..",
		"..kkkkkkkkkkk...",
		"...kkkkkkkkkkk..",
		"..kwwwwwwwwwwk..",
		".kwwwwttwtwtwk..",
		"..kwwwwwwwwwwk..",
		"...kkkkkkkkkkk..",
		".......kbk......",
		".......kbk......",
		"......kBbBk.....",
		".....GgGgGgG....",
	],
	"shrine": [
		"................",
		"......kkkk......",
		"....kkRRRRkk....",
		"..kkRRrrrrRRkk..",
		".kRRrrrrrrrrRRk.",
		"kkkkkkkkkkkkkkkk",
		"..khhhhhhhhhhk..",
		"..khsddddddshk..",
		"..khsddfoddshk..",
		"..khsddyoddshk..",
		"..khsddeeddshk..",
		"..khsssssssshk..",
		".kSSSSSSSSSSSSk.",
		"kSSSSSSSSSSSSSSk",
		"kkkkkkkkkkkkkkkk",
		"................",
	],
	"shrine_spent": [
		"................",
		"......kkkk......",
		"....kkRRRRkk....",
		"..kkRRrrrrRRkk..",
		".kRRrrrrrrrrRRk.",
		"kkkkkkkkkkkkkkkk",
		"..khhhhhhhhhhk..",
		"..khsddddddshk..",
		"..khsddddddshk..",
		"..khsddddddshk..",
		"..khsddeeddshk..",
		"..khsssssssshk..",
		".kSSSSSSSSSSSSk.",
		"kSSSSSSSSSSSSSSk",
		"kkkkkkkkkkkkkkkk",
		"................",
	],
	"stele": [
		"................",
		".....kkkkkk.....",
		"....khhhhhsk....",
		"....khscshSk....",
		"....khsssssk....",
		"....khscccsk....",
		"....khsssSSk....",
		"....khcscsSk....",
		"....khsssSSk....",
		"....khsccsSk....",
		"....khsssSSk....",
		"....khsssSSk....",
		"...kSsssssSSk...",
		"..kSSSSSSSSSSk..",
		"..kkkkkkkkkkkk..",
		"................",
	],
	"ore": [
		"................",
		"................",
		"......kkkk......",
		"....kkshhskk....",
		"...kshhsqssSk...",
		"..kshsqQssssSk..",
		"..khsssssqsSSk..",
		".kshssqqsssSSSk.",
		".khsssQssssqSSk.",
		".kssqssssqQsSSk.",
		".kssssssssssSSk.",
		"..kSssssqsSSSk..",
		"..kkSSSSSSSSkk..",
		"....kkkkkkkk....",
		"................",
		"................",
	],
	"well": [
		"................",
		"...kkkkkkkkkk...",
		"..kBbbbbbbbbBk..",
		"..k.k......k.k..",
		"..k.k......k.k..",
		"...kkkkkkkkkk...",
		"..khhshhshhshk..",
		".khssssssssssSk.",
		".kskxxxxxxxxkSk.",
		".kskxxuxxxxxkSk.",
		".kskxxxxxuxxkSk.",
		".khssssssssssSk.",
		"..kSSsSSsSSsSk..",
		"...kkkkkkkkkk...",
		"................",
		"................",
	],
	"wisp": [
		"................",
		"................",
		".......c........",
		"......cWc.......",
		".....cWWWc......",
		"....cWWcWWc.....",
		"....cWcvcWc.....",
		"....cWcvvWc.....",
		".....cWvvc......",
		"......cvc.......",
		".......v........",
		"................",
		"....v.....c.....",
		"................",
		"................",
		"................",
	],
	"wisp_b": [
		"................",
		"................",
		"................",
		"........c.......",
		".......cWc......",
		"......cWWWc.....",
		".....cWWcWWc....",
		".....cWcvvWc....",
		"......cWvvc.....",
		".......cvc......",
		"........v.......",
		"..c.............",
		"..........v.....",
		"................",
		"................",
		"................",
	],
}

# Spent versions that only drop colours (no separate drawing).
const SPENT_RECOLOR = {
	"berry_bush": {"r": "g", "R": "G"},
	"beehive": {"y": "a", "q": "E", "Q": "E"},
	"ore": {"q": "s", "Q": "S"},
	"well": {"u": "x"},
	"bones": {"e": "E"},
}

static var _texture_cache: Dictionary = {}

# frame: 0/1 for the flickering ones; spent: show the used-up look.
static func get_texture(kind: String, variant: int = 0, spent: bool = false, frame: int = 0) -> Texture2D:
	var key = "%s/%d/%s/%d" % [kind, variant, spent, frame]
	if _texture_cache.has(key):
		return _texture_cache[key]
	var art_key = kind
	if spent and ART.has(kind + "_spent"):
		art_key = kind + "_spent"
	elif frame == 1 and not spent and ART.has(kind + "_b"):
		art_key = kind + "_b"
	var rows: Array = ART.get(art_key, ART["pebbles"])
	var recolor: Dictionary = SPENT_RECOLOR.get(kind, {}) if spent else {}
	var img = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in rows.size():
		var row: String = rows[y]
		for x in mini(row.length(), 16):
			var ch = row[x]
			if ch == ".": continue
			ch = recolor.get(ch, ch)
			var color: Color
			if ch == "P":
				color = PETALS[variant % PETALS.size()]
			else:
				color = PALETTE.get(ch, Color.MAGENTA)
			img.set_pixel(x, y, color)
	var tex = ImageTexture.create_from_image(img)
	_texture_cache[key] = tex
	return tex
