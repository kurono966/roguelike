extends RefCounted

# Being in lava. Whoever falls in stays there until they walk out by themselves:
# nobody can step into it from solid ground, but from inside every neighbouring
# tile is open, lava included. The fall burns, and so does every turn that ends
# with them still in it. Creatures make for the nearest shore before anything
# else. Flyers are never in it; what fire cannot hurt just stands there.

const C = MapDefinitions.CellType
const Credit = preload("res://world/credit.gd")
const TILE = MapDefinitions.TILE_SIZE
const AROUND = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]

# Shares of the maximum HP, and the least it does: [player, everybody else].
const FALL = [[0.25, 5], [0.4, 8]]
const STAY = [[0.15, 3], [0.2, 4]]
const BURN = [1, 2]
const ELEMENTS = ["lava", "fire"] # the first is what a death is put down to

# They have not had a turn since they fell: no burn for staying yet.
const FRESH = "lava_fresh"
# It was the player who got them into it.
const MARK = "lava_by_player"

const TINT = Color(1.0, 0.5, 0.25)

# The lava they stand in, drawn over their feet in the glyphs' own cells.
const SKIN = "LavaSkin"
const CELL = 4
const DEPTH = [3, 2, 3, 3, 2, 2, 3, 2] # cells, from the bottom of the tile up
const MELT = Color("8c1f08")
const EDGE = Color("ff7a24")

static func cell_of(main, who) -> Vector2i: return main.tile_map.local_to_map(who.position)

static func is_lava(main, cell: Vector2i) -> bool:
	return not main._is_on_world_map and main._is_grid_in_bounds(cell) and main._map_data[cell.x][cell.y] == C.LAVA

static func holds(main, who) -> bool:
	if not is_instance_valid(who) or "is_flying" in who and who.is_flying: return false
	return is_lava(main, cell_of(main, who))

static func unharmed(main, who) -> bool:
	return main._is_fire_immune(who) or who == main.player and who._check_equipment_effect("fire_immune")

# What one more turn in it does, before resistances.
static func harm(main, who, share := STAY) -> int:
	var of = share[0 if who == main.player else 1]
	return maxi(of[1], int(who.max_hp * of[0]))

# ---------------------------------------------------------------- getting in

# From now on they are in it, whichever way it came about.
static func sink(main, who):
	who.set_meta(FRESH, true)
	if Credit.is_players(main): who.set_meta(MARK, true)
	dress(main, who)

# Thrown, pushed or put down on it. `from` is the tile they came over.
static func fall(main, who, from: Vector2i):
	var its_name = TerrainTactics._name_of(main, who)
	var deeper = from != cell_of(main, who) and is_lava(main, from)
	sink(main, who)
	if unharmed(main, who): _log(main, who, "%s は溶岩に落ちたが、平然としている。" % its_name)
	elif deeper: _log(main, who, "%s は溶岩の奥へ押し込まれた！" % its_name)
	else:
		_scorch(main, who, FALL, "%s は溶岩に落ちた！ (%d)")
		if who == main.player and who.hp > 0: _log(main, who, "動いて陸に上がるまで、毎ターン焼かれる！")

static func _scorch(main, who, share: Array, text: String):
	var damage = harm(main, who, share)
	_log(main, who, text % [TerrainTactics._name_of(main, who), damage], Color.ORANGE_RED)
	who.take_damage(damage, null, ELEMENTS)
	if is_instance_valid(who) and who.hp > 0 and who.has_method("apply_effect"):
		who.apply_effect("burn", {"duration": 3, "damage": BURN[0 if who == main.player else 1]})

# ---------------------------------------------------------------- staying in

# Their turn has come: from here on it is their own affair if they stay.
static func has_a_turn(who):
	if who.has_meta(FRESH): who.remove_meta(FRESH)

# At the end of every turn, when everybody has moved.
static func tick(main):
	if main._is_on_world_map: return
	var epoch = main._floor_epoch
	for who in main.get_tree().get_nodes_in_group("entities"):
		if not is_instance_valid(who) or who.is_queued_for_deletion() or not "hp" in who or who.hp <= 0: continue
		if not holds(main, who):
			forget(who)
			continue
		dress(main, who)
		if who.has_meta(FRESH) or unharmed(main, who): continue
		var before = Credit.lend(main, who.has_meta(MARK))
		_scorch(main, who, STAY, "%s は溶岩に焼かれている！ (%d)")
		Credit.give_back(main, before)
		if epoch != main._floor_epoch: return

static func forget(who):
	for mark in [FRESH, MARK]:
		if who.has_meta(mark): who.remove_meta(mark)
	dress(null, who)

# Everybody on a floor that has just been entered or loaded.
static func dress_all(main):
	for who in main.get_tree().get_nodes_in_group("entities"):
		if "hp" in who and not who.is_queued_for_deletion(): dress(main, who)

# Lava up to the knees, or, without `main`, none.
static func dress(main, who):
	var skin = who.get_node_or_null(SKIN)
	if main != null and holds(main, who):
		if skin == null: who.add_child(_new_skin())
	elif skin != null:
		skin.name = "Gone"
		skin.queue_free()

static func _new_skin() -> Node2D:
	var skin = Node2D.new()
	skin.name = SKIN
	skin.material = CanvasItemMaterial.new() # it glows by itself, like the lava around it
	skin.material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	skin.draw.connect(func():
		for x in DEPTH.size():
			var top = TILE - DEPTH[x] * CELL
			skin.draw_rect(Rect2(x * CELL, top, CELL, TILE - top), MELT)
			skin.draw_rect(Rect2(x * CELL, top, CELL, CELL), EDGE))
	return skin

# ---------------------------------------------------------------- getting out

# After a step of their own that began in lava.
static func after_step(main, who):
	if holds(main, who): return
	forget(who)
	_log(main, who, "%s は溶岩から陸に上がった。" % TerrainTactics._name_of(main, who), Color(0.9, 0.75, 0.55))

# The steps to the nearest free ground, through lava only; among equals the one
# nearest to `towards`, and rather not into a fire. Empty with no way out.
static func way_out(main, who, towards: Vector2i) -> Array:
	var start = cell_of(main, who)
	var came = {start: start}
	var ring = [start]
	while not ring.is_empty():
		var shore = []
		var deeper = []
		for at in ring:
			for step in AROUND:
				var next = at + step
				if came.has(next) or not _is_open(main, who, at, next): continue
				came[next] = at
				if is_lava(main, next): deeper.append(next)
				else: shore.append(next)
		if not shore.is_empty():
			var goal = _nearest(main, shore, towards)
			var way = []
			while goal != start:
				way.push_front(goal)
				goal = came[goal]
			return way
		ring = deeper
	return []

static func _nearest(main, cells: Array, to: Vector2i) -> Vector2i:
	var cost = func(cell): return cell.distance_squared_to(to) + (10000 if main._burning_grass.has(cell) or main._hazards.has(cell) else 0)
	var best = cells[0]
	for cell in cells: if cost.call(cell) < cost.call(best): best = cell
	return best

static func _is_open(main, who, from: Vector2i, to: Vector2i) -> bool:
	if not main._is_grid_in_bounds(to) or main._is_revealed_trap(to): return false
	if not is_lava(main, to) and not _is_ground(main, who, to): return false
	# Only the player slips past corners.
	if who != main.player and from.x != to.x and from.y != to.y:
		for side in [Vector2i(from.x, to.y), Vector2i(to.x, from.y)]:
			if main._map_data[side.x][side.y] in TerrainTactics.SOLID: return false
	var other = TerrainTactics.creature_at(main, to, who)
	return other == null or who == main.player and not main._can_player_recognize_entity(other)

static func _is_ground(main, who, cell: Vector2i) -> bool:
	return not main._map_data[cell.x][cell.y] in TerrainTactics.SOLID and main._is_walkable(cell, "can_swim" in who and who.can_swim)

# A creature's turn in lava: one step on its way out. False when that is not
# what it does: it cannot move, every way is taken, or the heat is nothing to it
# and there is somebody to strike.
static func wade(main, who) -> bool:
	if not holds(main, who) or main._is_rooted(who) or int(who.ai_type) == TerrainTactics.IMMOBILE_AI: return false
	var here = cell_of(main, who)
	if unharmed(main, who):
		var foe = main.turn_manager._get_closest_hostile(who)
		if is_instance_valid(foe) and here.distance_to(cell_of(main, foe)) <= maxf(1.5, who.attack_range): return false
	var way = way_out(main, who, cell_of(main, main.player))
	if way.is_empty(): return false
	if not await main._try_move_character(who, Vector2(way[0] - here)): return false
	if is_instance_valid(who) and main.visibility_manager: main.visibility_manager.update_single_entity_visibility(who)
	return true

# Where to go to get at somebody who is in lava: the free ground nearest to them.
# Any other place is its own answer, and so is one with no such ground.
static func shore_of(main, who, cell: Vector2i) -> Vector2i:
	if not is_lava(main, cell) or "is_flying" in who and who.is_flying: return cell
	var seen = {cell: true}
	var ring = [cell]
	while not ring.is_empty():
		var shore = []
		var further = []
		for at in ring:
			for step in AROUND:
				var next = at + step
				if seen.has(next) or not main._is_grid_in_bounds(next): continue
				seen[next] = true
				if is_lava(main, next): further.append(next)
				elif _is_ground(main, who, next) and TerrainTactics.creature_at(main, next, who) == null: shore.append(next)
		if not shore.is_empty(): return _nearest(main, shore, cell_of(main, who))
		ring = further
	return cell

# The player's route to a tile: out by the shortest way first, then over land.
static func route(main, target: Vector2i) -> Array:
	var here = cell_of(main, main.player)
	if maxi(absi(target.x - here.x), absi(target.y - here.y)) == 1: return [here, target]
	var way = way_out(main, main.player, target)
	if way.is_empty(): return []
	var rest = [way.back()] if way.back() == target else main._land_route(way.back(), target)
	return [] if rest.is_empty() else [here] + way.slice(0, -1) + rest

# Why the player cannot do something that takes a while, "" when they can.
static func refusal(main, what: String) -> String:
	if not holds(main, main.player) or unharmed(main, main.player): return ""
	return "溶岩の中では%s！ まず動いて陸に上がろう。" % what

static func _log(main, who, text: String, color := TINT):
	var cell = cell_of(main, who)
	if who == main.player or main._visible_tiles[cell.x][cell.y]: TerrainTactics._log(main, text, color)
