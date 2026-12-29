extends RefCounted

# 星灯: lanterns the star surveyors carried, with a few grains of stardust in
# them. Each shot takes a grain, costs a turn and no MP, and never misses: the
# light flies to the tile aimed at, or to the first foe on its way there.
# Friends and townsfolk let it pass. What it does depends on the lamp:
#
#   FORGET  takes a foe's title away, turns one that has evolved back a stage,
#           and makes any other forget the player for a while
#   BRIDGE  holes, lava and water it passes over bear weight for some turns; it
#           reaches as far as the player can see
#   SURVEY  three points; every foe in the triangle between them is burnt, the
#           more the smaller it is
#   WEIGHT  whoever flies falls, and nobody leaps, charges or starts back
#   LURE    stays where it falls, and foes that see it come to it
#
# Thrown, a lamp breaks and all its grains go off at once, on the nine tiles
# around. It can be filled again (on a night when stardust falls, or by a mage),
# each time with room for one grain less. Being light, it comes back from
# whoever stands on crystal floor: then it does its work on the player.
#
# The lamp itself is an item like any other; its grains are in item.effects:
#   lamp (which of the kinds), grains, full, shot (since it was last filled).

const TerrainTactics = preload("res://world/terrain_tactics.gd")
const CrystalWard = preload("res://world/crystal_ward.gd")
const StrikeEffect = preload("res://world/strike_effect.gd")
const Credit = preload("res://world/credit.gd")
const Mimic = preload("res://actors/enemy/mimic.gd")
const Epithets = preload("res://actors/enemy/epithets.gd")
const Evolution = preload("res://actors/enemy/evolution.gd")
const Habits = preload("res://actors/enemy/habits.gd")
const StarBeasts = preload("res://actors/enemy/star_beasts.gd")
const SealWardens = preload("res://world/seal_wardens.gd")
const TurnbackStatue = preload("res://actors/enemy/turnback_statue.gd")
const LampMarks = preload("res://actors/lamp_marks.gd")
const C = MapDefinitions.CellType
const TILE = MapDefinitions.TILE_SIZE

const ID := "star_lamp" # as what is being aimed (main.place_art)
const FORGET := "forget"
const BRIDGE := "bridge"
const SURVEY := "survey"
const WEIGHT := "weight"
const LURE := "lure"
const ORDER := [FORGET, BRIDGE, SURVEY, WEIGHT, LURE]
const TINT := {FORGET: Color("cdbcff"), BRIDGE: Color("a5ecff"), SURVEY: Color("ffd88a"), WEIGHT: Color("d0b48c"), LURE: Color("ffa9c8")}

const RANGE := 6
const FORGETS_FOR := 5       # turns
const WEIGHS_FOR := 10
const BRIDGE_TURNS := 8      # at least: a longer one lasts till one is over it
const ASHORE := 2            # the step off it, and one to spare
const LURE_TURNS := 8
const MORE_TURNS := 4        # for every further grain of a broken lamp
const POINT_TURNS := 30
const SEEN_FROM := 8         # tiles from which a light draws them
const FOLLOWS := 16          # the longest way round they take to it
const ROOTED_FOR := 3        # turns the player cannot walk when WEIGHT comes back
const FADING := 2            # turns left when the player on a bridge is warned
const HOLLOW := [C.PIT, C.LAVA, C.WATER]
const STAYING := [3, 5]      # AiType.IMMOBILE, GRASS_SCATTER

# What burns within the triangle: PER_WIT is for a point of intelligence.
const POWER := 5.0
const PER_LEVEL := 1.6
const PER_WIT := 0.8
const DENSE := 10.0          # tiles; with as many it is twice as strong as in a vast one
const MOST_DENSE := 3.0

const FILL_PRICE := 15       # for a grain

var main
var campaign
var last := ""               # the kind used last, for the quick key
var bridges := {}            # tile -> {turns, was (the ground beneath), fresh}
var points: Array = []       # {cell, turns, fresh}, two at most: the third sets them off
var lights: Array = []       # {cell, turns, fresh, drawn: id -> its hp then, lost: ids}
var drawn = null             # the foe that is just walking to a light: it minds no trap

func _init(owner_campaign):
	campaign = owner_campaign
	main = campaign.main

# ---------------------------------------------------------------- the lamp itself

static func is_lamp(item) -> bool: return item is BaseItem and item.effects.has("lamp")
static func kind(item: BaseItem) -> String: return str(item.effects.lamp)
static func grains(item: BaseItem) -> int: return int(item.effects.get("grains", 0))
static func full(item: BaseItem) -> int: return int(item.effects.get("full", 0))

# Filled anew it holds one grain less than before, but never none at all.
static func full_next(item: BaseItem) -> int: return maxi(1, full(item) - 1) if item.effects.get("shot", false) else full(item)
static func room(item: BaseItem) -> int: return maxi(0, full_next(item) - grains(item))

static func fill(item: BaseItem, count: int) -> int:
	var given = mini(count, room(item))
	if given <= 0: return 0
	item.effects.full = full_next(item)
	item.effects.erase("shot")
	item.effects.grains = grains(item) + given
	return given

func carried() -> Array:
	return main.player.equipment_component.bag_data.items.filter(is_lamp)

# ---------------------------------------------------------------- taking aim

func skill_for(item: BaseItem) -> Dictionary:
	return {"id": ID, "name": item.name, "type": "point", "range": reach(item), "mp_cost": 0, "lamp": item}

# How far its light flies.
func reach(item: BaseItem) -> int: return main.visibility_manager.current_fov_radius if kind(item) == BRIDGE else RANGE

# For the quick key: the lamp used last, or the one after that being aimed.
func next_to_aim(aimed = null) -> BaseItem:
	var ready = carried().filter(func(item): return grains(item) > 0)
	if ready.is_empty(): return null
	if aimed != null: return ready[(ready.find(aimed) + 1) % ready.size()]
	for item in ready: if kind(item) == last: return item
	return ready[0]

# Where the cursor starts when that is not at the nearest foe: a bridge goes over
# the nearest gap, as far as this is wide.
func first_cell(item: BaseItem):
	if kind(item) != BRIDGE: return null
	var here = _here()
	var near = []
	var far = reach(item)
	for x in range(-far, far + 1): for y in range(-far, far + 1):
		var cell = here + Vector2i(x, y)
		if _is_hollow(cell) and main._visible_tiles[cell.x][cell.y]: near.append(cell)
	if near.is_empty(): return null
	near.sort_custom(func(a, b): return a.distance_squared_to(here) < b.distance_squared_to(here))
	var goal: Vector2i = near[0]
	var way = (goal - here).sign()
	while _is_hollow(goal + way) and why_not(item, goal + way) == "": goal += way
	return goal

# The way of the light: {cells it passes, end, foe}. `as_seen`: as far as the
# player can tell; somebody unseen may be standing in it.
func _way(cell: Vector2i, as_seen: bool) -> Dictionary:
	var passed = []
	for at in main._get_line_points(_here(), cell).slice(1):
		var foe = _foe_at(at)
		if foe != null and not (as_seen and (Mimic.is_hidden(foe) or not main._can_player_recognize_entity(foe))): return {"cells": passed, "end": at, "foe": foe}
		passed.append(at)
	return {"cells": passed, "end": cell, "foe": null}

# Why it does nothing there; "" when it does. No grain is spent then.
static func refusal(main_node, skill: Dictionary, cell: Vector2i) -> String: return main_node.campaign.lamps.why_not(skill.lamp, cell)
static func promise(main_node, skill: Dictionary, cell: Vector2i) -> String: return main_node.campaign.lamps.forecast(skill.lamp, cell)
static func perform(main_node, skill: Dictionary, cell: Vector2i): await main_node.campaign.lamps.shoot(skill.lamp, cell)

func why_not(item: BaseItem, cell: Vector2i) -> String:
	if grains(item) <= 0: return "粒が残っていない。"
	if not main._is_grid_in_bounds(cell): return "そこには使えない。"
	if MapDefinitions.steps(_here(), cell) > reach(item): return "射程が足りない！"
	if not main._visible_tiles[cell.x][cell.y] or not main._has_line_of_sight(_here(), cell): return "そこは見えない！"
	var way = _way(cell, true)
	match kind(item):
		FORGET, WEIGHT: return "光の先に敵がいない。" if way.foe == null else why_unmoved(kind(item), way.foe)
		BRIDGE: return "光の通る所に、穴も溶岩も水もない。" if way.cells.filter(_is_hollow).is_empty() else ""
		SURVEY: return _why_no_point(way.end)
		LURE: return "自分の足元には置けない。" if cell == _here() else ""
	return ""

# Why that light does nothing to them; "" when it does.
func why_unmoved(which: String, foe) -> String:
	var its_name = foe.enemy_name
	if which == FORGET:
		if foe.enemy_id == "furnace_guardian": return campaign.told("名なし星には、消す名がない。")
		if SealWardens.is_one(foe): return "星守は、もう自分の名を忘れている。"
		if foe.enemy_id == SealWardens.SPROUT: return "%s には、名も覚えもない。" % its_name
		return ""
	if TerrainTactics.is_key_enemy(foe): return "%s はびくともしない。" % its_name
	if LampMarks.is_weighed(foe): return "%s はもう重くなっている。" % its_name
	return "" if _is_light_footed(foe) else "%s は、重くしても変わらない。" % its_name

static func _is_light_footed(foe) -> bool:
	return foe.is_flying or Habits.is_light_footed(foe) or Epithets.has(foe, "swift")

# Whether whoever is hit there sends it back to the player.
func comes_back(item: BaseItem, cell: Vector2i) -> bool:
	if why_not(item, cell) != "": return false
	if kind(item) == SURVEY: return points.size() == 2 and _foes_in(_triangle(_way(cell, true).end)).any(func(foe): return _is_known(foe) and CrystalWard.guards(main, foe))
	return kind(item) in [FORGET, WEIGHT, LURE] and _way(cell, true).foe != null and CrystalWard.guards(main, _way(cell, true).foe)

# What the cursor says over a tile where it works.
func forecast(item: BaseItem, cell: Vector2i) -> String:
	var way = _way(cell, true)
	var whom = "" if way.foe == null else str(way.foe.enemy_name)
	var before = "手前の" if way.end != cell else ""
	match kind(item):
		FORGET:
			if CrystalWard.guards(main, way.foe): return "結晶床が跳ね返す：この階の地図を忘れてしまう"
			var parts = []
			if Epithets.is_titled(way.foe): parts.append("二つ名を消す")
			if Evolution.has_evolved(way.foe): parts.append("%sに戻す" % EnemyDatabase.get_enemy_def(way.foe.growth.from.back()).get("name", "前の姿"))
			return "%s%s：%s" % [before, whom, "・".join(parts) if not parts.is_empty() else "%dターン、あなたを忘れさせる" % FORGETS_FOR]
		WEIGHT:
			if CrystalWard.guards(main, way.foe): return "結晶床が跳ね返す：%dターン、自分が歩けなくなる" % ROOTED_FOR
			var ground = main._map_data[way.end.x][way.end.y]
			var below = {C.PIT: "・穴に落とす", C.LAVA: "・溶岩に落とす", C.WATER: "・水に落とす"}.get(ground, "・地面に落とす") if way.foe.is_flying else ""
			return "%s%s：%dターン重くする%s" % [before, whom, WEIGHS_FOR, below]
		BRIDGE: return "%dマスに、%dターンの橋を架ける%s" % [way.cells.filter(_is_hollow).size(), _lasts(way.cells), "（%sの手前まで）" % whom if whom != "" else ""]
		LURE:
			if way.foe != null and CrystalWard.guards(main, way.foe): return "結晶床が跳ね返す：自分の足元に光が落ちる"
			var near = main.get_tree().get_nodes_in_group("enemies").filter(func(foe): return _is_known(foe) and _would_come(foe, way.end)).size()
			return "%dターン光る　寄ってくる敵 %d体" % [LURE_TURNS, near]
		SURVEY:
			if points.size() < 2: return "三角点を打つ（%d / 3）" % (points.size() + 1)
			var cells = _triangle(way.end)
			return "三角形 %dマス　中の敵%d体に、およそ%dの傷" % [cells.size(), _foes_in(cells).filter(_is_known).size(), triangle_damage(cells.size())]
	return ""

# The tiles it would take in, for the marks on the map while aiming.
func outline(item: BaseItem, cell: Vector2i) -> Array:
	if why_not(item, cell) != "": return []
	var way = _way(cell, true)
	match kind(item):
		BRIDGE: return way.cells.filter(_is_hollow)
		SURVEY: return _triangle(way.end) if points.size() == 2 else [way.end]
	return [way.end]

# ---------------------------------------------------------------- the shot

func shoot(item: BaseItem, cell: Vector2i):
	var epoch = main._floor_epoch
	var which = kind(item)
	var here = _here()
	var way = _way(cell, false)
	main._cancel_active_auto_movement()
	item.effects.grains = grains(item) - 1
	item.effects.shot = true
	last = which
	await _fly(here, way.end, which)
	if epoch != main._floor_epoch: return
	var foe = way.foe
	if foe != null and Mimic.is_hidden(foe): Mimic.reveal(foe)
	if foe != null and which in [FORGET, WEIGHT, LURE] and CrystalWard.guards(main, foe):
		CrystalWard.announce(main, foe, main.player)
		await _fly(way.end, here, which)
		if epoch == main._floor_epoch: _come_back(which)
	else:
		match which:
			FORGET, WEIGHT:
				if foe != null: _touch(which, foe)
			BRIDGE: _lay(way.cells.filter(_is_hollow), _lasts(way.cells))
			SURVEY: _set_point(way.end)
			LURE: _set_light(way.end, LURE_TURNS)
	if grains(item) == 0: _log("%s の粒を使い切った。星屑の降る夜に外を歩くか、魔道士に頼むと、また入る。" % item.name, UiPalette.TEXT_DIM)

# Broken where it was thrown: what is left in it goes off at once.
func shatter(item: BaseItem, at: Vector2i):
	var which = kind(item)
	var count = grains(item)
	var cells = []
	for y in range(-1, 2): for x in range(-1, 2):
		var cell = at + Vector2i(x, y)
		if main._is_grid_in_bounds(cell) and not main._map_data[cell.x][cell.y] in TerrainTactics.SOLID: cells.append(cell)
	StrikeEffect.strike(main, cells, "lamp")
	_log("%s が割れ、残っていた%d粒の光があふれた！" % [item.name, count], UiPalette.ACCENT)
	last = which
	match which:
		FORGET, WEIGHT:
			var foes = _foes_in(cells)
			for foe in foes: if Mimic.is_hidden(foe): Mimic.reveal(foe)
			foes = foes.filter(func(foe): return why_unmoved(which, foe) == "")
			foes.sort_custom(func(a, b): return _cell(a).distance_squared_to(at) < _cell(b).distance_squared_to(at))
			for foe in foes.slice(0, count): _touch(which, foe)
			if foes.is_empty(): _log("しかし、何も起きなかった。", Color.GRAY)
		BRIDGE: _lay(cells.filter(_is_hollow), BRIDGE_TURNS + MORE_TURNS * (count - 1))
		LURE: _set_light(at, LURE_TURNS + MORE_TURNS * (count - 1))
		SURVEY: _burn(cells, maxi(1, roundi(triangle_damage(cells.size()) * count / 3.0)), false)

func _touch(which: String, foe):
	if why_unmoved(which, foe) != "":
		_log(why_unmoved(which, foe), Color.GRAY)
		return
	if which == FORGET: _unname(foe)
	else: _weigh(foe)

# It has come back from the crystal.
func _come_back(which: String):
	var player = main.player
	match which:
		FORGET:
			for x in main._explored_tiles.size():
				for y in main._explored_tiles[x].size(): main._explored_tiles[x][y] = main._visible_tiles[x][y]
			main._calculate_fov()
			main._draw_map()
			if main.minimap_controller: main.minimap_controller.update_minimap()
			_log("名忘れの光を浴びた！ ここまで歩いてきた道を忘れてしまった。", UiPalette.BAD)
		WEIGHT:
			if player.has_status_effect("rooted"): return
			player.status_effects["rooted"] = {"duration": ROOTED_FOR, "heavy": true}
			_log("重りの光を浴びた！ %dターンのあいだ、体が重くて歩けない。" % ROOTED_FOR, UiPalette.BAD)
		LURE: _set_light(_here(), LURE_TURNS)

# ---------------------------------------------------------------- 名忘れ

func _unname(foe):
	var was: String = foe.enemy_name
	var titled = Epithets.is_titled(foe)
	var evolved = Evolution.has_evolved(foe)
	if titled: Epithets.strip(foe)
	if evolved: Evolution.revert(foe, main)
	if titled or evolved:
		_log("%s は名を忘れた。ただの %s に戻っていく。" % [was, foe.enemy_name], UiPalette.ACCENT)
		return
	foe.add_effect(LampMarks.FORGETFUL, FORGETS_FOR + 1) # the first is spent before its turn
	foe.noticed_player = false
	foe.hunting = false
	foe.last_known_player_pos = null
	foe.fear = 0
	Habits.calm(foe)
	_log("%s は、あなたのことを忘れた。気づかれる前に打てば、不意打ちになる。" % was, UiPalette.ACCENT)

# ---------------------------------------------------------------- 重り

func _weigh(foe):
	var flew = foe.is_flying
	foe.add_effect(LampMarks.WEIGHED, WEIGHS_FOR + 1)
	Habits.calm(foe)
	for plan in ["away", "swoops"]: foe.habit.erase(plan)
	TerrainTactics.notice(foe, main)
	_log("%s が重くなった！%s" % [foe.enemy_name, " 羽ばたいても浮かばず、地に落ちた。" if flew else " もう跳ぶことも、駆けることもできない。"], UiPalette.ACCENT)
	if flew: TerrainTactics.land(main, foe, _cell(foe))

# ---------------------------------------------------------------- 三角点

func _why_no_point(cell: Vector2i) -> String:
	if points.any(func(point): return point.cell == cell): return "そこには、もう三角点がある。"
	return "3つの点が一直線に並んでしまう。" if points.size() == 2 and _is_straight(points[0].cell, points[1].cell, cell) else ""

static func _is_straight(a: Vector2i, b: Vector2i, c: Vector2i) -> bool:
	return (b.x - a.x) * (c.y - a.y) == (b.y - a.y) * (c.x - a.x)

func _triangle(third: Vector2i) -> Array:
	return StarBeasts.enclosed(main, [points[0].cell, points[1].cell, third]).filter(func(cell): return main._is_grid_in_bounds(cell) and not main._map_data[cell.x][cell.y] in TerrainTactics.SOLID)

func triangle_damage(tiles: int) -> int:
	var player = main.player
	return roundi((POWER + PER_LEVEL * player.level + PER_WIT * player.get_total_intelligence()) * minf(MOST_DENSE, 1.0 + DENSE / maxi(1, tiles)))

func _set_point(cell: Vector2i):
	var why = _why_no_point(cell) # somebody unseen may have caught the light
	if why != "":
		_log(why + " 光は散ってしまった。", Color.GRAY)
		return
	if points.size() < 2:
		points.append({"cell": cell, "turns": POINT_TURNS, "fresh": true})
		_log("三角点を打った。（%d / 3）" % points.size(), UiPalette.ACCENT)
		return
	var cells = _triangle(cell)
	points.clear()
	_log("三角形が閉じた！ 囲まれた%dマスが燃え上がる。" % cells.size(), UiPalette.ACCENT)
	_burn(cells, triangle_damage(cells.size()), true)

func _burn(cells: Array, damage: int, turned: bool):
	StrikeEffect.strike(main, cells, "star")
	var ward = CrystalWard.new(main, main.player, damage, ["magic"])
	var foes = _foes_in(cells)
	if foes.is_empty(): _log("しかし、中には誰もいなかった。", Color.GRAY)
	for foe in foes:
		if not is_instance_valid(foe) or foe.is_queued_for_deletion() or foe.hp <= 0: continue
		if turned and ward.turns(foe): continue
		if _is_known(foe): _log("星の光が %s を焼いた！ (%d)" % [foe.enemy_name, damage], UiPalette.ACCENT)
		foe.take_damage(damage, main.player, ["magic"])

# ---------------------------------------------------------------- 渡し

func _is_hollow(cell: Vector2i) -> bool:
	return main._is_grid_in_bounds(cell) and (bridges.has(cell) or main._map_data[cell.x][cell.y] in HOLLOW and not main._frozen_tiles.has(cell))

# Long enough to walk from here to its far end and off it.
func _lasts(way: Array) -> int:
	var steps = 0
	for i in way.size(): if _is_hollow(way[i]): steps = i + 1
	return maxi(BRIDGE_TURNS, steps + ASHORE)

func is_bridge(cell: Vector2i) -> bool: return bridges.has(cell)

func _lay(cells: Array, turns: int):
	if cells.is_empty():
		_log("しかし、渡すところがなかった。", Color.GRAY)
		return
	for cell in cells:
		if bridges.has(cell):
			bridges[cell].turns = maxi(bridges[cell].turns, turns)
			bridges[cell].fresh = true
			continue
		bridges[cell] = {"turns": turns, "was": main._map_data[cell.x][cell.y], "fresh": true}
		main._map_data[cell.x][cell.y] = C.FLOOR
	StrikeEffect.strike(main, cells, "lamp")
	_ground_changed(cells)
	_log("光の橋が架かった。%dターンのあいだ、上を歩ける。敵も渡れる。" % turns, UiPalette.ACCENT)

func _ground_changed(cells: Array):
	for cell in cells: main._update_shadow_cell(cell)
	main._setup_pathfinding()
	main.terrain_features.queue_refresh()
	main._calculate_fov()
	main._draw_map()
	var at = _here()
	if at in cells: main.player.update_terrain_info(false, main._map_data[at.x][at.y] == C.WATER, false)

# The map as it will be again: for what is kept of a floor.
func bare(map: Array):
	for cell in bridges: if map[cell.x][cell.y] == C.FLOOR: map[cell.x][cell.y] = bridges[cell].was

# The other way about, once such a map has been put back.
func lay_again():
	for cell in bridges.keys():
		if main._map_data[cell.x][cell.y] == bridges[cell].was: main._map_data[cell.x][cell.y] = C.FLOOR
		else: bridges.erase(cell)

# Whoever walks along by himself does not start over one that is about to go.
func is_risky(from: Vector2i, cell: Vector2i) -> bool:
	return bridges.has(cell) and not bridges.has(from) and bridges[cell].turns <= _span(cell)

# How many tiles hang together there.
func _span(cell: Vector2i) -> int:
	var seen = {cell: true}
	var edge = [cell]
	while not edge.is_empty():
		var at: Vector2i = edge.pop_back()
		for way in Habits.AROUND:
			if not bridges.has(at + way) or seen.has(at + way): continue
			seen[at + way] = true
			edge.append(at + way)
	return seen.size()

func _is_held_up(cell: Vector2i) -> bool:
	var other = TerrainTactics.creature_at(main, cell, main.player)
	return other != null and TerrainTactics.is_key_enemy(other) # the keepers are never lost to a hole

func _take_down(cells: Array):
	var gone = []
	for cell in cells:
		var was = bridges[cell].was
		bridges.erase(cell)
		if main._map_data[cell.x][cell.y] != C.FLOOR: continue # somebody has built something here
		main.terrain_features.remove(cell)
		main._traps.erase(cell)
		if main._hazards.erase(cell): main._remove_hazard_visual(cell)
		main._map_data[cell.x][cell.y] = was
		gone.append(cell)
	if gone.is_empty(): return
	_ground_changed(gone)
	if gone.any(func(cell): return main._visible_tiles[cell.x][cell.y]): _log("光の橋が消えた。", UiPalette.ACCENT)
	var before = Credit.lend(main, true) # it was the player's bridge
	for cell in gone:
		if main._map_data[cell.x][cell.y] == C.PIT: main.terrain_features._clear_collapsed_tile(cell)
		var other = TerrainTactics.creature_at(main, cell, main.player)
		if other != null: TerrainTactics.land(main, other, cell)
	Credit.give_back(main, before)
	if _here() in gone: TerrainTactics.land(main, main.player, _here())

# ---------------------------------------------------------------- 誘い

func _set_light(cell: Vector2i, turns: int):
	lights = lights.filter(func(light): return light.cell != cell)
	lights.append({"cell": cell, "turns": turns, "fresh": true, "drawn": {}, "lost": []})
	StrikeEffect.strike(main, [cell], "lamp")
	_log("誘いの光が%s灯った。%dターンのあいだ、見えた敵が寄ってくる。" % ["足元に" if cell == _here() else "", turns], UiPalette.ACCENT)

# Who can be drawn at all.
func _can_be_drawn(foe) -> bool:
	return _is_foe(foe) and not Mimic.is_hidden(foe) and not TerrainTactics.is_key_enemy(foe) and not int(foe.ai_type) in STAYING and foe.enemy_id != TurnbackStatue.ID and not main._is_rooted(foe) and foe.fear < 50

func _would_come(foe, cell: Vector2i) -> bool:
	return _can_be_drawn(foe) and not foe.is_blinded() and MapDefinitions.steps(_cell(foe), cell) <= SEEN_FROM and main._has_line_of_sight(_cell(foe), cell) and _field(foe, cell).has(_cell(foe))

# The light it is after, on its turn; null when there is none, or when it has
# come to its senses: by a wound, or because the player stands right by it.
func light_for(foe):
	if lights.is_empty() or not _can_be_drawn(foe) or not foe.warden.get("aim", []).is_empty(): return null
	var id = foe.get_instance_id()
	var near = lights.duplicate()
	near.sort_custom(func(a, b): return a.cell.distance_squared_to(_cell(foe)) < b.cell.distance_squared_to(_cell(foe)))
	for light in near:
		if id in light.lost: continue
		if not light.drawn.has(id):
			if not _would_come(foe, light.cell): continue
			light.drawn[id] = foe.hp
		if foe.hp < int(light.drawn[id]) or MapDefinitions.steps(_cell(foe), _here()) <= 1 and main.turn_manager.can_actor_see(foe, main.player):
			light.lost.append(id)
			if _is_known(foe): _log("%s は、光から目を離した。" % foe.enemy_name, UiPalette.TEXT_DIM)
			continue
		light.drawn[id] = foe.hp
		return light
	return null

# One step nearer; whoever cannot get nearer stands and looks.
func draw_in(foe, light: Dictionary):
	Habits.calm(foe)
	Evolution.stop(foe)
	var field = _field(foe, light.cell)
	var at = _cell(foe)
	var ways = Habits.AROUND.filter(func(way): return field.get(at + way, INF) < field.get(at, INF) and main.can_step_height(at, at + way) and TerrainTactics.creature_at(main, at + way, foe) == null)
	ways.sort_custom(func(a, b): return field[at + a] < field[at + b])
	for way in ways:
		drawn = foe
		var went = await main._try_move_character(foe, Vector2(way))
		drawn = null
		if went or not is_instance_valid(foe): return

# How many steps it is to the light from every tile around it, for one that goes
# on foot, swims or flies. It sees no trap and no fire for the light, but does
# not walk into a hole.
func _field(foe, goal: Vector2i) -> Dictionary:
	var steps = {goal: 0}
	var edge = [goal]
	while not edge.is_empty():
		var cell: Vector2i = edge.pop_front()
		if steps[cell] >= FOLLOWS: continue
		for way in Habits.AROUND:
			var next = cell + way
			if steps.has(next) or not main._is_grid_in_bounds(next) or not main.can_step_height(next, cell): continue
			if not MapController._can_path_through(main._map_data[next.x][next.y], main._frozen_tiles.has(next), foe.can_swim, foe.is_flying): continue
			steps[next] = steps[cell] + 1
			edge.append(next)
	return steps

# ---------------------------------------------------------------- the turns

func tick():
	if main._is_on_world_map: return
	for thing in points + lights + bridges.values():
		if thing.get("fresh", false): thing.fresh = false
		else: thing.turns -= 1
	if points.any(_is_over):
		points = points.filter(func(point): return not _is_over(point))
		_log("三角点の光が、ひとつ消えた。", UiPalette.ACCENT)
	if lights.any(_is_over):
		lights = lights.filter(func(light): return not _is_over(light))
		_log("誘いの光が消えた。", UiPalette.ACCENT)
	var over = bridges.keys().filter(func(cell): return _is_over(bridges[cell]) and not _is_held_up(cell))
	var here = _here()
	if bridges.has(here) and not here in over and bridges[here].turns <= FADING:
		main._cancel_active_auto_movement()
		_log("足元の光が薄れてきた！ あと%dターンで橋が消える。" % maxi(1, bridges[here].turns), Color(1.0, 0.7, 0.4))
	if not over.is_empty(): _take_down(over)

static func _is_over(thing: Dictionary) -> bool: return thing.turns <= 0

# ---------------------------------------------------------------- filling it up

# Stardust that falls into an open lamp. True when there was room for it.
func gather() -> bool:
	for item in carried():
		if fill(item, 1) == 0: continue
		_log("降ってきた星屑が、%s に入った。%s" % [item.name, item.charge_text()], UiPalette.ACCENT)
		return true
	return false

func missing() -> int:
	var count = 0
	for item in carried(): count += room(item)
	return count

func fill_all(count: int):
	for item in carried(): count -= fill(item, count)

# ---------------------------------------------------------------- the save

func clear():
	bridges.clear()
	points.clear()
	lights.clear()

func pack() -> Dictionary:
	return {"last": last, "points": points.duplicate(true),
		"bridges": bridges.keys().map(func(cell): return [cell, bridges[cell].turns, bridges[cell].was, bridges[cell].fresh]),
		"lights": lights.map(func(light): return {"cell": light.cell, "turns": light.turns, "fresh": light.fresh})}

func unpack(data):
	clear()
	if not data is Dictionary: return
	last = str(data.get("last", ""))
	for point in data.get("points", []):
		if _is_sound(point) and points.size() < 2: points.append({"cell": point.cell, "turns": int(point.get("turns", 1)), "fresh": bool(point.get("fresh", false))})
	for light in data.get("lights", []):
		if _is_sound(light): lights.append({"cell": light.cell, "turns": int(light.get("turns", 1)), "fresh": bool(light.get("fresh", false)), "drawn": {}, "lost": []})
	for span in data.get("bridges", []):
		if span is Array and span.size() == 4 and span[0] is Vector2i and main._is_grid_in_bounds(span[0]) and int(span[2]) in HOLLOW: bridges[span[0]] = {"turns": int(span[1]), "was": int(span[2]), "fresh": bool(span[3])}

func _is_sound(thing) -> bool: return thing is Dictionary and thing.get("cell") is Vector2i and main._is_grid_in_bounds(thing.cell)

# What lies on a tile, for whoever points at it.
func describe(cell: Vector2i) -> String:
	var lines = []
	if bridges.has(cell): lines.append("光の橋（あと%dターン）\n消えたとき上にいる者は、敵も味方も下へ落ちる。" % bridges[cell].turns)
	for point in points: if point.cell == cell: lines.append("三角点（あと%dターン）\n3つそろうと、囲んだ中の敵を焼く。" % point.turns)
	for light in lights: if light.cell == cell: lines.append("誘いの光（あと%dターン）\n見えた敵が寄ってくる。傷つくか、あなたがそばに立つと正気に戻る。" % light.turns)
	return "\n".join(lines)

# ---------------------------------------------------------------- helpers

func _here() -> Vector2i: return _cell(main.player)
func _cell(who) -> Vector2i: return main.tile_map.local_to_map(who.position)
func _is_known(foe) -> bool: return main._can_player_recognize_entity(foe) and not Mimic.is_hidden(foe)

func _is_foe(who) -> bool:
	return is_instance_valid(who) and not who.is_queued_for_deletion() and "enemy_id" in who and who.hp > 0 and who.is_in_group("enemies") and not who.is_in_group("allies") and main._is_hostile(main.player, who)

func _foe_at(cell: Vector2i):
	for foe in main.get_tree().get_nodes_in_group("enemies"): if _is_foe(foe) and _cell(foe) == cell: return foe
	return null

func _foes_in(cells: Array) -> Array:
	return main.get_tree().get_nodes_in_group("enemies").filter(func(foe): return _is_foe(foe) and _cell(foe) in cells)

const FLIGHT := 0.14 # seconds
const FADE := 0.3

func _fly(from: Vector2i, to: Vector2i, which: String):
	if from == to: return
	var half = Vector2.ONE * TILE / 2.0
	var start = Vector2(from) * TILE + half
	var goal = Vector2(to) * TILE + half
	var unshaded = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	for look in [[12.0, Color(TINT[which], 0.4)], [4.0, TINT[which].lightened(0.5)]]:
		var ray = Line2D.new()
		ray.width = look[0]
		ray.default_color = look[1]
		ray.material = unshaded
		ray.z_index = 86
		ray.points = PackedVector2Array([start, start])
		main.add_child(ray)
		var flight = ray.create_tween()
		flight.tween_method(func(share: float): ray.set_point_position(1, start.lerp(goal, share)), 0.0, 1.0, FLIGHT)
		flight.tween_property(ray, "modulate:a", 0.0, FADE)
		flight.tween_callback(ray.queue_free)
	await main.get_tree().create_timer(FLIGHT).timeout

func _log(text: String, color: Color):
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, color)
