extends RefCounted

# Packs that roam the country: one who leads and a handful who follow. The open
# land itself stays as quiet as ever; the crowd is where a pack is, and nowhere
# else. They are drawn on the world map, so whoever looks can walk round them,
# lie in wait for them, or go and get what their leader wears.
#
# A pack is a note on the map (at) as long as nobody is there. In the player's
# land it is made of flesh (out), each of its members knowing where it belongs
# (enemy.horde). Left behind they stay with that land, and are gathered up again
# when the pack moves on. It lives as long as its leader does.

const EnemyScene = preload("res://actors/enemy/enemy.tscn")
const Epithets = preload("res://actors/enemy/epithets.gd")
const Evolution = preload("res://actors/enemy/evolution.gd")
const Placement = preload("res://world/placement.gd")
const W = MapDefinitions.WorldCell
const C = MapDefinitions.CellType
const SIZE = MapDefinitions.MAP_WIDTH
const TILE = MapDefinitions.TILE_SIZE

const GREEN = [W.GRASS, W.GRASSLAND_EDGE, W.FOREST, W.FOREST_EDGE, W.DEEP_FOREST, W.HIGHLAND]
const WOODS = [W.FOREST, W.FOREST_EDGE, W.DEEP_FOREST, W.CONIFER_FOREST]
const WET = [W.WETLAND, W.SWAMP, W.SWAMP_EDGE, W.COAST, W.RIVERBANK, W.LAKESHORE]
const DRY = [W.DESERT, W.DESERT_EDGE, W.DRYLAND, W.WASTELAND, W.ROCKLAND]
const COLD = [W.SNOWLAND, W.SNOWLAND_EDGE, W.FROZEN_LAND, W.CONIFER_FOREST]

# tier: from which to which stage of the journey (ResidentRequests._tier). lands:
# where they are at home, else anywhere. night: they lie still by day. stars: how
# many guiding stars it takes to meet them.
const KINDS = {
	"swarm": {"name": "雑魚虫の群れ", "tier": [0, 1], "of": ["zakomushi"], "lead": "zakomushi"},
	"slimes": {"name": "若葉粘液の群れ", "tier": [0, 1], "of": ["leaf_slime"], "lead": "leaf_slime", "lands": GREEN},
	"bats": {"name": "大コウモリの群れ", "tier": [0, 1], "of": ["bat"], "lead": "bat", "night": true},
	"goblins": {"name": "小鬼の一団", "tier": [1, 2], "of": ["goblin"], "lead": "orc"},
	"merfolk": {"name": "半魚人の一団", "tier": [1, 2], "of": ["water_snake", "merman"], "lead": "merman", "lands": WET, "fewer": 2},
	"lizards": {"name": "火の粉トカゲの群れ", "tier": [1, 2], "of": ["ember_lizard"], "lead": "lava_crab", "lands": DRY},
	"shards": {"name": "水晶のかけらの群れ", "tier": [1, 2], "of": ["crystal_shard"], "lead": "crystal_shard", "lands": COLD},
	"bones": {"name": "骸骨の行列", "tier": [2, 2], "of": ["skeleton", "skeleton", "skeleton_archer"], "lead": "armored_skeleton", "night": true, "fewer": 3},
	"ogres": {"name": "大鬼の群れ", "tier": [2, 2], "of": ["orc"], "lead": "red_orc", "fewer": 3, "stars": 2},
	"mantises": {"name": "大カマキリの群れ", "tier": [2, 2], "of": ["giant_mantis"], "lead": "giant_mantis", "lands": WOODS, "fewer": 3},
}
const FOLLOWERS = [[3, 4], [4, 6], [5, 7]] # by tier, less what a kind has fewer
const BOTH_TITLES = 0.3    # for a leader of the last tier

# How many there are around the player, and how near and how far off.
const ABOUT = [3, 5, 6]
const NEAREST = 3          # lands off, when the journey begins
const NOT_BEFORE_YOUR_EYES = 5 # and later
const FARTHEST = 9
const LOST = 18            # from here on they are somebody else's trouble
const BORN_EVERY = 150     # turns
const FROM_HOME = 4        # lands they roam from where they began
const FROM_THE_FIRST_VILLAGE = 4

# Turns for a land. A traveller takes about fifty.
const ROAMS = 90
const CHASES = 45
const FOLLOWS = 10         # after whoever has just slipped over the border
const NOTICES = 2          # lands off; one in fog and the like
const GIVES_UP = 4         # lands of chase
const SULKS = 250          # turns, afterwards
const LAST_STEPS = 8       # at most, after a long sleep

const CLEAR = 12           # tiles between them and the player, and out of sight
const CLOSE = 7            # when they come in over a border the player stands at
const ROOM = 6             # tiles around the leader
const SCATTER = 0.7        # of the followers take to their heels when the leader falls
const HOARD = [15, 35, 60] # gold
const AVOIDED = 4.0        # what their land weighs for somebody travelling
const STEPS = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const COLOR = Color("ffb27a")
const ANGRY = Color("ff6a4a")

var campaign
var main
var packs: Array = [] # {id, kind, tier, at, home, pack: [{id, share}], lead: {id, share, titles}, out, due, chase, calm_until, told}
var quiet := false    # no packs at all, for trials of other things
var rng := RandomNumberGenerator.new()
var _next_id := 1
var _next_birth := -1
var _was_in := Vector2i(-1, -1)
var _looks := {}      # kind -> what its leader looks like

func _init(owner_campaign):
	campaign = owner_campaign
	main = campaign.main

func pack() -> Dictionary: return {"packs": packs.duplicate(true), "next_id": _next_id, "next_birth": _next_birth, "was_in": _was_in}

func unpack(data: Dictionary):
	packs.clear()
	for one in data.get("packs", []):
		if one is Dictionary and KINDS.has(one.get("kind")) and one.get("at") is Vector2i: packs.append(one.duplicate(true))
	_next_id = int(data.get("next_id", 1))
	_next_birth = int(data.get("next_birth", -1))
	_was_in = data.get("was_in", Vector2i(-1, -1))

# ----------------------------------------------------------------- the passing turn

# After everybody has moved, wherever the player is.
func tick():
	if quiet or main._is_on_world_map or main.player.hp <= 0: return
	if campaign.is_finished() or campaign.furnace_quiet: return _disperse()
	var now: int = campaign.elapsed_turns
	var outside: bool = campaign.open_sky.is_outside()
	var here: Vector2i = main._world_player_pos
	if outside and here != _was_in:
		for one in packs: if one.at == _was_in and one.out: _slipped_away_from(one, now)
		_was_in = here
	_settle_new_ones(now)
	for one in packs.duplicate():
		var steps = 0
		while now >= one.due and packs.has(one) and steps < LAST_STEPS:
			steps += 1
			_move(one, now, outside)
		if one.due <= now: one.due = now + ROAMS
	if not outside: return
	for one in packs: if one.at == here and not one.out and now >= int(one.get("waits", 0)): _appear(one, Vector2i.ZERO)
	_tell_signs(here)

# The sky is at rest, and so is what roamed beneath it.
func _disperse():
	if packs.is_empty(): return
	for foe in _members(): foe.horde = []
	packs.clear()

func at(area: Vector2i):
	for one in packs: if one.at == area: return one
	return null

# In the land where the player is, with a pack about, nobody else turns up.
func is_here() -> bool: return campaign.open_sky.is_outside() and at(main._world_player_pos) != null

# ------------------------------------------------------------------ coming and going

func _settle_new_ones(now: int):
	var here: Vector2i = main._world_player_pos
	packs = packs.filter(func(one): return MapDefinitions.steps(one.at, here) <= LOST or one.out and one.at == here)
	var most: int = ABOUT[_tier()]
	if _next_birth < 0:
		rng.seed = hash([main.countryside().key, "hordes"])
		while packs.size() < most and _bear(NEAREST, now): pass
		_next_birth = now + BORN_EVERY
	elif now >= _next_birth:
		_next_birth = now + BORN_EVERY
		if packs.size() < most: _bear(NOT_BEFORE_YOUR_EYES, now)

func _tier() -> int: return campaign.requests._tier()

func _bear(nearest: int, now: int) -> bool:
	var here: Vector2i = main._world_player_pos
	for attempt in 60:
		var area = here + Vector2i(rng.randi_range(-FARTHEST, FARTHEST), rng.randi_range(-FARTHEST, FARTHEST))
		if MapDefinitions.steps(area, here) < nearest or not lets_in(area) or main._world_map_data[area.x][area.y] == W.ROAD: continue
		if MapDefinitions.steps(area, main._starting_village_pos) < FROM_THE_FIRST_VILLAGE: continue
		if packs.any(func(one): return MapDefinitions.steps(one.at, area) <= 2): continue
		var kind = _kind_for(area)
		if kind == "": continue
		raise(kind, area, now)
		return true
	return false

func _kind_for(area: Vector2i) -> String:
	var land = main.countryside().land(area)
	var tier = _tier()
	var fitting = []
	for kind in KINDS:
		var what = KINDS[kind]
		if tier < what.tier[0] or tier > what.tier[1] or campaign.cores.size() < int(what.get("stars", 0)): continue
		if not what.has("lands"): fitting.append(kind)
		elif land in what.lands: fitting.append_array([kind, kind]) # those at home here come first
	return fitting[rng.randi() % fitting.size()] if not fitting.is_empty() else ""

func raise(kind: String, area: Vector2i, now: int) -> Dictionary:
	var what = KINDS[kind]
	var tier = clampi(_tier(), what.tier[0], what.tier[1])
	var followers = maxi(2, rng.randi_range(FOLLOWERS[tier][0], FOLLOWERS[tier][1]) - int(what.get("fewer", 0)))
	var one = {"id": _next_id, "kind": kind, "tier": tier, "at": area, "home": area, "out": false, "chase": 0, "calm_until": 0, "told": false,
		"pack": range(followers).map(func(_i): return {"id": what.of[rng.randi() % what.of.size()], "share": 1.0}),
		"lead": {"id": what.lead, "share": 1.0, "titles": {}}, "due": now + rng.randi_range(ROAMS / 2, ROAMS)}
	_next_id += 1
	packs.append(one)
	return one

# Villages and the ways down belong to others.
func lets_in(area: Vector2i) -> bool:
	return main._is_grid_in_bounds(area) and main.countryside().is_passable(area) and not main._world_map_data[area.x][area.y] in [W.VILLAGE, W.DUNGEON]

func is_awake(one: Dictionary) -> bool: return not KINDS[one.kind].get("night", false) or campaign.open_sky.is_night()

# Sees the player from the land it is in, and means to have them.
func is_after(one: Dictionary, now: int, outside: bool) -> bool:
	if not outside or one.tier == 0 or now < one.calm_until or not is_awake(one) or not lets_in(main._world_player_pos): return false
	return MapDefinitions.steps(one.at, main._world_player_pos) <= (NOTICES if campaign.open_sky.sight() > 5 else 1)

func _slipped_away_from(one: Dictionary, now: int):
	if one.tier > 0 and _kept(one).any(func(data): return data.get("noticed_player", false)): one.due = mini(one.due, now + FOLLOWS)

# One land on, if it goes anywhere.
func _move(one: Dictionary, now: int, outside: bool):
	var here: Vector2i = main._world_player_pos
	var from: Vector2i = one.at
	one.due = maxi(one.due, now - ROAMS * LAST_STEPS) + ROAMS
	if outside and from == here: return # it is here, in the flesh
	if one.out and not _gather(one): return
	if not is_awake(one): return
	var hunts = is_after(one, now, outside)
	if hunts and one.chase >= GIVES_UP:
		one.chase = 0
		one.calm_until = now + SULKS
		one.home = from
		_log("%sは追うのをあきらめた。" % KINDS[one.kind].name)
		hunts = false
	var ways = STEPS.filter(func(step): return lets_in(from + step) and at(from + step) == null)
	if hunts:
		ways = ways.filter(func(step): return _off(from + step) < _off(from))
		if ways.is_empty(): return
		one.due = now + CHASES
		one.chase += 1
		if one.chase == 1: _warn("%sの土地から、%sがこちらへ向かってくる！" % [heading(here, from), KINDS[one.kind].name])
	else:
		one.chase = 0
		ways = ways.filter(func(step): return MapDefinitions.steps(from + step, one.home) <= FROM_HOME and (not outside or from + step != here))
		var at_home = ways.filter(func(step): return main.countryside().land(from + step) in KINDS[one.kind].get("lands", GREEN))
		if not at_home.is_empty(): ways = at_home
		if ways.is_empty(): return
	var step: Vector2i = ways[rng.randi() % ways.size()]
	one.at = from + step
	if outside and one.at == here: _appear(one, -step)

# How far from the player, on foot.
func _off(area: Vector2i) -> int:
	var gap: Vector2i = (area - main._world_player_pos).abs()
	return gap.x + gap.y

# "北東", as seen from here.
static func heading(from: Vector2i, to: Vector2i) -> String:
	var way = (to - from).sign()
	return {-1: "北", 0: "", 1: "南"}[way.y] + {-1: "西", 0: "", 1: "東"}[way.x]

# What one notices of a pack in a land next to this one, once.
func _tell_signs(here: Vector2i):
	for one in packs:
		var off = MapDefinitions.steps(one.at, here)
		if off > NOTICES: one.told = false
		elif off == 1 and not one.told:
			one.told = true
			if one.chase == 0: _log("%sの土地に、%sの気配がある。" % [heading(here, one.at), KINDS[one.kind].name])

# ------------------------------------------------------------------ in the flesh

func _members() -> Array:
	return main.get_tree().get_nodes_in_group("enemies").filter(func(foe): return is_instance_valid(foe) and not foe.is_queued_for_deletion() and "horde" in foe and not foe.horde.is_empty())

# Those of a pack that lie with the land it is in, while the player is elsewhere.
func _kept(one: Dictionary) -> Array:
	return main._floor_caches.get(_key(one.at), {}).get("enemies", []).filter(func(data): return _belongs(data, one))

static func _belongs(data: Dictionary, one: Dictionary) -> bool:
	var horde = data.get("heat", {}).get("horde", [])
	return horde.size() == 2 and int(horde[0]) == one.id

static func _key(area: Vector2i) -> String: return "local_overworld_%d_%d" % [area.x, area.y]

# Takes them up from the land they were left in. False when nobody leads them any more.
func _gather(one: Dictionary) -> bool:
	var kept = _kept(one)
	var leads = kept.filter(func(data): return bool(data.heat.horde[1]))
	if leads.is_empty():
		for data in kept: data.heat.horde = []
		packs.erase(one)
		return false
	var cache: Dictionary = main._floor_caches[_key(one.at)]
	cache.enemies = cache.enemies.filter(func(data): return not _belongs(data, one))
	cache.erase("packed") # what was put ready for the save no longer holds (JourneyRecord)
	if main.next_door: main.next_door.forget(one.at)
	var share = func(data): return clampf(float(data.hp) / maxf(1, data.max_hp), 0.05, 1.0)
	one.lead.share = share.call(leads[0])
	one.lead.titles = leads[0].get("titles", {}).duplicate()
	one.lead.from = leads[0].heat.get("growth", {}).get("from", []).duplicate()
	one.lead.id = str(leads[0].enemy_id)
	one.pack = []
	for data in kept: if not bool(data.heat.horde[1]): one.pack.append({"id": str(data.enemy_id), "share": share.call(data), "from": data.heat.get("growth", {}).get("from", []).duplicate()})
	one.out = false
	return true

# The pack is in the player's land. `side`: where it has just come over the
# border; then it knows where to go. Else it was here before the player was.
func _appear(one: Dictionary, side: Vector2i):
	var cells = _room_for(one, side)
	if cells.is_empty(): # nowhere to stand unseen: a little later, then
		one["waits"] = campaign.elapsed_turns + 5
		return
	_make(one, one.lead, cells[0], true, side != Vector2i.ZERO)
	for i in one.pack.size(): _make(one, one.pack[i], cells[i + 1], false, side != Vector2i.ZERO)
	one.pack = []
	one.out = true
	one.told = true
	var name = KINDS[one.kind].name
	if side != Vector2i.ZERO: _warn("%sから、%sがこの土地に入ってきた！" % [heading(Vector2i.ZERO, side), name])
	else: _warn("この土地には%sがいる。主を倒せば、群れは散る。" % name)

func _make(one: Dictionary, who: Dictionary, cell: Vector2i, leads: bool, hunts: bool):
	var foe = EnemyScene.instantiate()
	# Those that have evolved go the same way again.
	var line: Array = who.get("from", []) + [who.id]
	foe.apply_definition(EnemyDatabase.get_enemy_def(line[0]))
	campaign.heat.warm(foe, false)
	for id in line.slice(1): Evolution.become(foe, id, main)
	if leads:
		if who.titles.is_empty():
			var first = rng.randf() < 0.5
			var both = one.tier == 2 and rng.randf() < BOTH_TITLES
			Epithets.bestow(foe, Epithets._draw(Epithets.PREFIXES, foe) if both or first else "", Epithets._draw(Epithets.SUFFIXES, foe) if both or not first else "")
		else:
			Epithets.bestow(foe, str(who.titles.prefix), str(who.titles.suffix))
			foe.titles.told = bool(who.titles.get("told", false))
	foe.hp = clampi(roundi(foe.max_hp * who.share), 1, foe.max_hp)
	foe.horde = [one.id, leads]
	foe.hunting = hunts
	foe.position = Vector2(cell) * TILE
	foe.add_to_group("enemies")
	foe.add_to_group("entities")
	main.add_child(foe)

# Tiles for all of them, the leader's first; empty if there are none to be had.
func _room_for(one: Dictionary, side: Vector2i) -> Array:
	var player: Vector2i = main.tile_map.local_to_map(main.player.position)
	var taken = Placement._taken(main)
	var swims: bool = KINDS[one.kind].of.all(func(id): return EnemyDatabase.get_enemy_def(id).get("swim", false))
	for clear in [CLEAR, CLOSE] if side != Vector2i.ZERO else [CLEAR]:
		var good = func(cell: Vector2i) -> bool:
			if not main._is_grid_in_bounds(cell) or main._visible_tiles[cell.x][cell.y] or taken.has(cell) or MapDefinitions.steps(cell, player) < clear: return false
			var ground = main._map_data[cell.x][cell.y]
			return ground in Placement.GROUND or swims and ground == C.WATER
		for middle in _middles(side):
			if not good.call(middle) or main._map_data[middle.x][middle.y] == C.WATER: continue
			if main._astar_grid.get_id_path(player, middle).is_empty(): continue
			var cells = _around(middle, good)
			if cells.size() <= one.pack.size(): continue
			var others = cells.slice(1)
			others.sort_custom(func(a, b): return hash(a) < hash(b)) # loosely, not in a block
			return [middle] + others
	return []

# Where a leader may stand, the likeliest first.
func _middles(side: Vector2i) -> Array:
	var spots = []
	if side == Vector2i.ZERO:
		for i in 30: spots.append(Vector2i(rng.randi_range(6, SIZE - 7), rng.randi_range(6, SIZE - 7)))
		return spots
	var gate = main.countryside().gate(main._world_player_pos, side) - Vector2(main._world_player_pos) * SIZE
	for depth in [1, 3]:
		for along in range(2, SIZE - 2, 2):
			var edge = depth if side.x < 0 or side.y < 0 else SIZE - 1 - depth
			spots.append(Vector2i(edge, along) if side.x != 0 else Vector2i(along, edge))
	spots.sort_custom(func(a, b): return Vector2(a).distance_squared_to(gate) < Vector2(b).distance_squared_to(gate))
	return spots.slice(0, 30)

func _around(middle: Vector2i, good: Callable) -> Array:
	var cells = [middle]
	var seen = {middle: true}
	var next = 0
	while next < cells.size():
		for step in STEPS:
			var cell = cells[next] + step
			if seen.has(cell): continue
			seen[cell] = true
			if MapDefinitions.steps(cell, middle) <= ROOM / 2 and good.call(cell): cells.append(cell)
		next += 1
	return cells

# Called for whoever falls. With its leader the pack is no more.
func on_death(foe):
	if foe.horde.is_empty() or not bool(foe.horde[1]): return
	var id = int(foe.horde[0])
	var one = null
	for other in packs: if other.id == id: one = other
	if one == null: return
	packs.erase(one)
	var left = _members().filter(func(other): return int(other.horde[0]) == id and other != foe)
	left.shuffle()
	for i in left.size():
		left[i].horde = []
		left[i].hunting = false
		if i < ceili(left.size() * SCATTER): left[i].fear = 100
	_log("群れの主が倒れた！ %s" % ("群れはもうない。" if left.is_empty() else "残りは散り散りになって逃げていく。"), UiPalette.GOOD)
	if not foe.hurt_by_player: return
	var gold: int = HOARD[one.tier] + rng.randi_range(0, HOARD[one.tier] / 3)
	main.player.gold += gold
	_log("群れが貯めこんでいた%dGを手に入れた。" % gold, UiPalette.GOOD)

# --------------------------------------------------------------- on the world map

func size_of(one: Dictionary) -> int:
	if not one.out: return one.pack.size() + 1
	if campaign.open_sky.is_outside() and one.at == main._world_player_pos: return _members().filter(func(foe): return int(foe.horde[0]) == one.id).size()
	return _kept(one).size()

func tooltip(area: Vector2i) -> String:
	var one = at(area)
	if one == null or quiet: return ""
	var what = KINDS[one.kind]
	var does = "この土地にいる。" if area == main._world_player_pos else "こちらを追っている！" if one.chase > 0 else "夜になると動き出す。" if not is_awake(one) else "あたりをうろついている。"
	return "\n%s（%d体・主は%s）\n%s" % [what.name, size_of(one), EnemyDatabase.get_enemy_def(what.lead).name, does]

# On the way to somewhere: "" if it leads past all of them.
func on_the_way(areas: Array) -> String:
	for one in packs: if areas.has(one.at): return "\n途中に%sがいる。" % KINDS[one.kind].name
	return ""

# What they look like, asked for once: not while something is being drawn.
func prepare_looks():
	for one in packs:
		if _looks.has(one.kind): continue
		var model = EnemyScene.instantiate()
		model.apply_definition(EnemyDatabase.get_enemy_def(KINDS[one.kind].lead))
		main.add_child(model)
		_looks[one.kind] = model.sprite.texture
		model.free()

# A plate with the leader's likeness and the number of heads. It does not move:
# a red rim for those who are after the player.
func draw_over_map(overlay: Node2D):
	var font = ThemeDB.fallback_font
	for one in packs:
		if not _looks.has(one.kind): continue
		var rim = ANGRY if one.chase > 0 or one.at == main._world_player_pos else COLOR
		var corner = Vector2(one.at) * TILE + Vector2(-6, -6)
		overlay.draw_rect(Rect2(corner, Vector2(44, 44)), Color(0.05, 0.03, 0.03, 0.92))
		overlay.draw_rect(Rect2(corner, Vector2(44, 44)), rim, false, 3)
		overlay.draw_texture_rect(_looks[one.kind], Rect2(corner + Vector2(3, 1), Vector2(32, 32)), false)
		var count = str(size_of(one))
		var pos = corner + Vector2(41 - font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x, 40)
		overlay.draw_string_outline(font, pos, count, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 7, Color.BLACK)
		overlay.draw_string(font, pos, count, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, rim)

# Over the head of whoever leads.
func draw_leaders(overlay: Node2D):
	var font = ThemeDB.fallback_font
	for foe in _members():
		if not bool(foe.horde[1]) or not foe.visible: continue
		var pos = foe.position + Vector2(16 - font.get_string_size("群れの主", HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x / 2.0, -7)
		overlay.draw_string_outline(font, pos, "群れの主", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color.BLACK)
		overlay.draw_string(font, pos, "群れの主", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, COLOR)

# --------------------------------------------------------------------------- words

# Something to stop for, whatever the player was about.
func _warn(text: String):
	_log(text)
	main._is_butchering = false
	if main.travel.walking: main.travel.disturbed()
	main._cancel_active_auto_movement()

func _log(text: String, color := COLOR):
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, color)
