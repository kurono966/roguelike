extends Node2D

# Terrain features laid over ordinary ground: cracked floor that gives way,
# shallow water anyone can wade, and oil that burns in one sweep. They sit on
# top of the cell type, so walkability and the old code paths stay as they
# were; everything new about them is decided here.

const C = MapDefinitions.CellType
const TILE = MapDefinitions.TILE_SIZE

const CRACKED = "cracked"
const SHALLOW = "shallow"
const OIL = "oil"

# Ground each feature may lie on. When the ground changes (dug, walled,
# collapsed, burnt away) the feature is gone with it.
const BASE = {
	CRACKED: [C.FLOOR, C.ASH, C.VOLCANIC_ASH, C.CRYSTAL_FLOOR, C.PLANK_FLOOR],
	SHALLOW: [C.FLOOR, C.ASH, C.VOLCANIC_ASH, C.GRASS],
	OIL: [C.FLOOR, C.ASH, C.VOLCANIC_ASH, C.CRYSTAL_FLOOR, C.PLANK_FLOOR],
}

const NAMES = {CRACKED: "ひび割れた床", SHALLOW: "浅瀬", OIL: "油だまり"}
const DESCRIPTIONS = {
	CRACKED: "踏むと崩れ始め、次のターンの終わりに崩落して穴になる。\n駆け抜ければ背後で崩れて追っ手を断てる。上で立ち止まると一緒に落ちる。上にある物も下の階へ落ちる。",
	SHALLOW: "誰でも歩ける浅い水。足を取られて命中率が下がる。\n燃焼が消え、火は燃え広がらない。雷はつながった水全体に伝わる。",
	OIL: "火の攻撃や燃えている敵で引火し、一気に燃え広がって上にいる者を炎上させる。\n火炎球の火だけは、1ターンに1マスずつ燃え広がる。",
}
const FUSE_TURNS = 2 # stepped on -> collapses at the end of the next turn
const SHALLOW_HIT_PENALTY = 0.15
const OIL_FIRE_DAMAGE = 4
const REMEMBERED_TINT = Color(0.32, 0.32, 0.36)

var main
var features := {} # Vector2i -> {"kind": String, "fuse": int}
var _visible_layer: Node2D
var _memory_layer: Node2D

func setup(owner_main):
	main = owner_main
	name = "TerrainFeatures"
	_visible_layer = _Layer.new()
	_visible_layer.owner_features = self
	_visible_layer.remembered = false
	add_child(_visible_layer)
	_memory_layer = _Layer.new()
	_memory_layer.owner_features = self
	_memory_layer.remembered = true
	var mat = CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_memory_layer.material = mat
	_memory_layer.modulate = REMEMBERED_TINT
	add_child(_memory_layer)

# ---------------------------------------------------------------- queries

func kind_at(pos: Vector2i) -> String:
	var data = features.get(pos)
	if data == null: return ""
	if not _ground_supports(pos, data.kind):
		features.erase(pos)
		return ""
	return data.kind

func is_cracked(pos: Vector2i) -> bool: return kind_at(pos) == CRACKED
func is_shallow(pos: Vector2i) -> bool: return kind_at(pos) == SHALLOW
func is_oil(pos: Vector2i) -> bool: return kind_at(pos) == OIL
func is_crumbling(pos: Vector2i) -> bool:
	return is_cracked(pos) and int(features[pos].get("fuse", 0)) > 0

func _ground_supports(pos: Vector2i, kind: String) -> bool:
	if main == null or main._map_data.is_empty(): return true
	if pos.x < 0 or pos.y < 0 or pos.x >= main._map_data.size() or pos.y >= main._map_data[pos.x].size(): return false
	return main._map_data[pos.x][pos.y] in BASE.get(kind, [])

func add(pos: Vector2i, kind: String) -> bool:
	if not _ground_supports(pos, kind): return false
	features[pos] = {"kind": kind, "fuse": 0}
	queue_refresh()
	return true

func remove(pos: Vector2i):
	if features.erase(pos): queue_refresh()

func describe(pos: Vector2i) -> String:
	var kind = kind_at(pos)
	if kind == "": return ""
	var text = "%s\n%s" % [NAMES[kind], DESCRIPTIONS[kind]]
	if is_crumbling(pos): text = "崩れかけの床！\n次のターンの終わりに崩落する。"
	if kind == OIL and main._burning_grass.has(pos): text = "燃えている油\n上にいると炎上する。"
	return text

# Hit-chance penalty for someone attacking from where they stand.
func footing_penalty(entity) -> float:
	if not is_instance_valid(entity): return 0.0
	if "is_flying" in entity and entity.is_flying: return 0.0
	var pos = main.tile_map.local_to_map(entity.position)
	if is_shallow(pos): return SHALLOW_HIT_PENALTY
	return 0.0

# ---------------------------------------------------------------- events

# A creature arrived on pos, by walking or by being pushed.
func on_enter(entity, pos: Vector2i):
	if not is_instance_valid(entity): return
	var kind = kind_at(pos)
	if kind == "": return
	var flying = "is_flying" in entity and entity.is_flying
	match kind:
		CRACKED:
			if flying or int(features[pos].fuse) > 0: return
			features[pos].fuse = FUSE_TURNS
			queue_refresh()
			if main._visible_tiles[pos.x][pos.y]:
				_log("床がみしりと軋んだ……崩れ始めている！", Color(0.95, 0.75, 0.45))
		SHALLOW:
			if flying: return
			if entity.has_method("remove_effect"):
				var had_burn = "status_effects" in entity and entity.status_effects.has("burn")
				entity.remove_effect("burn")
				if had_burn and main._visible_tiles[pos.x][pos.y]:
					_log("%s の火が水で消えた。" % _name_of(entity), Color(0.55, 0.8, 1.0))
		OIL:
			if flying: return
			# Burning creatures set the oil alight.
			if "status_effects" in entity and entity.status_effects.has("burn"):
				ignite(pos, entity.status_effects.burn.get("creeping", false))

# Once per round, before monsters act: lit fuses burn down and floors give way.
func _clear_collapsed_tile(pos: Vector2i):
	main._traps.erase(pos)
	if main.corpse_manager:
		for corpse in main.corpse_manager.corpses.duplicate():
			if is_instance_valid(corpse) and corpse.death_grid == pos: main.corpse_manager.settle(corpse)
	var items = []
	for item in main.get_tree().get_nodes_in_group("items"):
		if is_instance_valid(item) and not item.is_queued_for_deletion() and FallenItems.grid_of(item) == pos:
			if "item_data" in item and FallenItems.drop(main, item.item_data, pos): item.queue_free()
			else: items.append(item)
	if items.is_empty(): return
	# Nothing below to fall to: they roll aside.
	var spot = _nearest_safe_ground(pos)
	for item in items:
		if spot == pos:
			item.queue_free()
		else:
			var offset = item.position - Vector2(pos) * TILE
			item.position = Vector2(spot) * TILE + offset
	if spot != pos and main._visible_tiles[pos.x][pos.y]:
		_log("足元の物が転がって、穴を免れた。", Color(0.8, 0.8, 0.7))

# Closest open floor (not a hazard, not another crack) within a few steps.
func _nearest_safe_ground(origin: Vector2i) -> Vector2i:
	for radius in range(1, 4):
		var best = origin
		var best_d = INF
		for dx in range(-radius, radius + 1):
			for dy in range(-radius, radius + 1):
				var p = origin + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) != radius or not main._is_grid_in_bounds(p): continue
				if main._map_data[p.x][p.y] not in BASE[CRACKED] or is_cracked(p): continue
				var d = Vector2(dx, dy).length()
				if d < best_d:
					best_d = d
					best = p
		if best != origin: return best
	return origin

func _key_enemy_on(pos: Vector2i) -> bool:
	for entity in main.get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(entity) and TerrainTactics.is_key_enemy(entity) and main.tile_map.local_to_map(entity.position) == pos:
			return true
	return false

func process_turn():
	var collapsing: Array[Vector2i] = []
	for pos in features.keys():
		var data = features[pos]
		if data.kind != CRACKED or int(data.fuse) <= 0: continue
		# A guardian's weight is spread by its warding: the floor holds until it moves off.
		if _key_enemy_on(pos):
			data.fuse = maxi(int(data.fuse), 1)
			continue
		data.fuse -= 1
		if data.fuse <= 0: collapsing.append(pos)
	if collapsing.is_empty(): return
	var player_falls = false
	for pos in collapsing:
		features.erase(pos)
		if not main._map_data[pos.x][pos.y] in BASE[CRACKED]: continue
		main._map_data[pos.x][pos.y] = C.PIT
		main._update_astar_tile(pos, false)
		_clear_collapsed_tile(pos)
		if main._visible_tiles[pos.x][pos.y]:
			_log("床が崩れ落ちた！", Color(0.95, 0.6, 0.35))
		for entity in main.get_tree().get_nodes_in_group("entities"):
			if not is_instance_valid(entity) or entity.is_queued_for_deletion() or not ("hp" in entity): continue
			if main.tile_map.local_to_map(entity.position) != pos: continue
			if entity == main.player:
				player_falls = true
			else:
				main._resolve_forced_landing(entity, pos)
	queue_refresh()
	main._draw_map()
	if player_falls:
		main._resolve_forced_landing(main.player, main.tile_map.local_to_map(main.player.position))

# The whole connected slick goes up at once; a creeping fire takes this tile only
# and reaches the next ones turn by turn (hazard_manager.process_burning_grass).
func ignite(pos: Vector2i, creeping: bool = false) -> bool:
	if not is_oil(pos) or main._burning_grass.has(pos): return false
	var queue: Array[Vector2i] = [pos]
	var lit = 0
	var seen_any = false
	while not queue.is_empty():
		var cell = queue.pop_back()
		if main._burning_grass.has(cell) or not is_oil(cell): continue
		main._burning_grass[cell] = {"turns_remaining": 2, "spread_chance": 100, "temporary_floor": true, "oil": true}
		lit += 1
		seen_any = seen_any or main._visible_tiles[cell.x][cell.y]
		if creeping:
			main._burning_grass[cell]["creeping"] = true
			break
		for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			queue.append(cell + d)
	if seen_any:
		_log("[炎] 油に火がついた！" if creeping else "[炎] 油に引火し、一気に燃え上がった！ (%dマス)" % lit, Color.ORANGE_RED)
	queue_refresh()
	main._draw_map()
	return true

func burned_out(pos: Vector2i):
	if is_oil(pos): remove(pos)

# ---------------------------------------------------------------- persistence

func serialize() -> Array:
	var out = []
	for pos in features.keys():
		var data = features[pos]
		out.append({"x": pos.x, "y": pos.y, "kind": data.kind, "fuse": int(data.fuse)})
	return out

func restore(data: Array):
	features.clear()
	for entry in data:
		if typeof(entry) != TYPE_DICTIONARY or not entry.has("kind"): continue
		features[Vector2i(int(entry.x), int(entry.y))] = {"kind": str(entry.kind), "fuse": int(entry.get("fuse", 0))}
	queue_refresh()

func load_generated(data) -> void:
	restore(data if data is Array else [])

func clear_all():
	features.clear()
	queue_refresh()

func queue_refresh():
	if is_instance_valid(_visible_layer):
		_visible_layer.queue_redraw()
		_memory_layer.queue_redraw()

func refresh_visibility():
	queue_refresh()

func _log(text: String, color: Color):
	var log_ui = main.get_node_or_null("/root/LogUI") if main else null
	if log_ui: log_ui.add_log(text, color)

func _name_of(entity) -> String:
	if entity == main.player: return "あなた"
	return entity.enemy_name if "enemy_name" in entity else str(entity.name)

# ---------------------------------------------------------------- generation

static func generate(map_data: Array, rooms: Array, floor_number: int, branch: int, local_type: int, rng: RandomNumberGenerator) -> Array:
	var placed := {}
	if map_data.is_empty(): return []
	if floor_number == 0:
		const W = MapDefinitions.WorldCell
		if local_type in [W.WETLAND, W.SWAMP, W.RIVERBANK, W.LAKESHORE, W.COAST, W.SWAMP_EDGE]:
			_shore_band(map_data, placed, rng, 0.7, 0.35)
		return _to_array(placed)
	if branch == 90 or floor_number == 6: return []
	_shore_band(map_data, placed, rng, 0.6, 0.25)
	var inner_rooms = rooms.slice(1) if rooms.size() > 1 else []
	if branch == 2:
		for i in rng.randi_range(2, 4): _blob_in_room(map_data, placed, inner_rooms, SHALLOW, rng, 4, 10, false)
	var beginner = branch == 10
	if not beginner or floor_number >= 2:
		var cracked_patches = {4: rng.randi_range(2, 3), 10: 1, MapDefinitions.TOWER: 0}.get(branch, rng.randi_range(1, 2))
		for i in cracked_patches: _blob_in_room(map_data, placed, inner_rooms, CRACKED, rng, 3, 7, true)
		var oil_patches = {4: rng.randi_range(2, 3), 2: 0, 3: 0, 10: 1}.get(branch, 1 if rng.randf() < 0.65 else 0)
		for i in oil_patches: _blob_in_room(map_data, placed, inner_rooms, OIL, rng, 4, 9, false)
	return _to_array(placed)

static func _to_array(placed: Dictionary) -> Array:
	var out = []
	for pos in placed: out.append({"x": pos.x, "y": pos.y, "kind": placed[pos], "fuse": 0})
	return out

static func _in_bounds(map_data: Array, pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.y >= 0 and pos.x < map_data.size() and pos.y < map_data[pos.x].size()

# Wadeable margins around standing water.
static func _shore_band(map_data: Array, placed: Dictionary, rng: RandomNumberGenerator, edge_chance: float, grow_chance: float):
	var dirs = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	var band: Array[Vector2i] = []
	for x in map_data.size():
		for y in map_data[x].size():
			var pos = Vector2i(x, y)
			if not map_data[x][y] in BASE[SHALLOW] or placed.has(pos): continue
			for d in dirs:
				var n = pos + d
				if _in_bounds(map_data, n) and map_data[n.x][n.y] == C.WATER:
					if rng.randf() < edge_chance:
						placed[pos] = SHALLOW
						band.append(pos)
					break
	for pos in band:
		for d in dirs:
			var n = pos + d
			if _in_bounds(map_data, n) and not placed.has(n) and map_data[n.x][n.y] in BASE[SHALLOW] and rng.randf() < grow_chance:
				placed[n] = SHALLOW

# A compact random blob inside one room. With keep_margin the room's outer
# ring stays solid, so a collapse never seals the room off.
static func _blob_in_room(map_data: Array, placed: Dictionary, rooms: Array, kind: String, rng: RandomNumberGenerator, min_size: int, max_size: int, keep_margin: bool):
	var candidates = []
	for room in rooms:
		var area: Rect2i = room.grow(-1) if keep_margin else room
		if area.size.x >= 2 and area.size.y >= 2: candidates.append(area)
	if candidates.is_empty(): return
	for attempt in 6:
		var area: Rect2i = candidates[rng.randi_range(0, candidates.size() - 1)]
		var start = Vector2i(rng.randi_range(area.position.x, area.end.x - 1), rng.randi_range(area.position.y, area.end.y - 1))
		if not _in_bounds(map_data, start) or placed.has(start) or not map_data[start.x][start.y] in BASE[kind]: continue
		var target = rng.randi_range(min_size, max_size)
		var blob: Array[Vector2i] = [start]
		placed[start] = kind
		var tries = 0
		while blob.size() < target and tries < target * 8:
			tries += 1
			var from = blob[rng.randi_range(0, blob.size() - 1)]
			var next = from + [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT][rng.randi_range(0, 3)]
			if not area.has_point(next) or placed.has(next) or not _in_bounds(map_data, next): continue
			if not map_data[next.x][next.y] in BASE[kind]: continue
			placed[next] = kind
			blob.append(next)
		return

# ---------------------------------------------------------------- drawing

func _draw_feature(canvas: CanvasItem, pos: Vector2i, data: Dictionary):
	var origin = Vector2(pos) * TILE
	match data.kind:
		CRACKED: _draw_cracked(canvas, origin, pos, int(data.fuse) > 0)
		SHALLOW: _draw_shallow(canvas, origin, pos)
		OIL:
			if not main._burning_grass.has(pos): _draw_oil(canvas, origin, pos)

static func _hash(pos: Vector2i, salt: int) -> float:
	var h = (pos.x * 73856093) ^ (pos.y * 19349663) ^ (salt * 83492791)
	return float(absi(h) % 1000) / 1000.0

func _connected(pos: Vector2i, kind: String) -> int:
	var mask = 0
	var dirs = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	for i in 4:
		var n = pos + dirs[i]
		var other = features.get(n)
		if (other != null and other.kind == kind) or (kind == SHALLOW and main._is_grid_in_bounds(n) and main._map_data[n.x][n.y] == C.WATER):
			mask |= 1 << i
	return mask

func _draw_cracked(canvas: CanvasItem, o: Vector2, pos: Vector2i, crumbling: bool):
	var dark = Color(0.08, 0.06, 0.05, 0.85)
	var light = Color(0.95, 0.72, 0.42, 0.95) if crumbling else Color(0.55, 0.50, 0.44, 0.55)
	if crumbling:
		canvas.draw_rect(Rect2(o, Vector2(TILE, TILE)), Color(0.35, 0.18, 0.08, 0.35))
	var center = o + Vector2(14 + _hash(pos, 1) * 4, 14 + _hash(pos, 2) * 4)
	var rays = 3 + int(_hash(pos, 3) * 2)
	var width = 2.4 if crumbling else 1.6
	for i in rays:
		var angle = TAU * (float(i) / rays) + _hash(pos, 10 + i) * 0.9
		var mid = center + Vector2.from_angle(angle) * (6 + _hash(pos, 20 + i) * 3)
		var tip = mid + Vector2.from_angle(angle + (_hash(pos, 30 + i) - 0.5) * 1.2) * (6 + _hash(pos, 40 + i) * 4)
		tip = tip.clamp(o + Vector2(1, 1), o + Vector2(TILE - 1, TILE - 1))
		canvas.draw_polyline(PackedVector2Array([center, mid, tip]), dark, width + 1.2)
		canvas.draw_polyline(PackedVector2Array([center + Vector2(0.6, 0.6), mid + Vector2(0.6, 0.6), tip + Vector2(0.6, 0.6)]), light, 1.0)
		var fork = mid + Vector2.from_angle(angle + 1.1) * 4
		canvas.draw_line(mid, fork, dark, width)
	canvas.draw_circle(center, 2.2 if crumbling else 1.6, dark)
	if crumbling:
		for i in 5:
			var p = o + Vector2(4 + _hash(pos, 50 + i) * 24, 4 + _hash(pos, 60 + i) * 24)
			canvas.draw_rect(Rect2(p, Vector2(2, 2)), Color(0.75, 0.62, 0.45, 0.9))

func _draw_shallow(canvas: CanvasItem, o: Vector2, pos: Vector2i):
	var water = Color(0.22, 0.45, 0.78, 0.42)
	var mask = _connected(pos, SHALLOW)
	var inset = 3.0
	var rect = Rect2(o + Vector2(0 if mask & 8 else inset, 0 if mask & 1 else inset), Vector2.ZERO)
	rect.end = o + Vector2(TILE - (0 if mask & 2 else inset), TILE - (0 if mask & 4 else inset))
	canvas.draw_rect(rect, water)
	# A pale waterline only where the shallows end, so a pool reads as one sheet.
	var shore = Color(0.62, 0.80, 1.0, 0.5)
	var a = rect.position
	var b = rect.end
	if not mask & 1: canvas.draw_line(a, Vector2(b.x, a.y), shore, 1.0)
	if not mask & 2: canvas.draw_line(Vector2(b.x, a.y), b, shore, 1.0)
	if not mask & 4: canvas.draw_line(Vector2(a.x, b.y), b, shore, 1.0)
	if not mask & 8: canvas.draw_line(a, Vector2(a.x, b.y), shore, 1.0)
	var ripple = Color(0.75, 0.88, 1.0, 0.55)
	for i in 2:
		var c = o + Vector2(8 + _hash(pos, 70 + i) * 16, 8 + _hash(pos, 80 + i) * 16)
		var r = 3.0 + _hash(pos, 90 + i) * 2.5
		canvas.draw_arc(c, r, PI * 1.1, PI * 1.9, 8, ripple, 1.0)

func _draw_oil(canvas: CanvasItem, o: Vector2, pos: Vector2i):
	var mask = _connected(pos, OIL)
	var body = Color(0.14, 0.10, 0.07, 1.0) # opaque: overlapping bridges must not stack
	var center = o + Vector2(TILE, TILE) * 0.5
	canvas.draw_circle(center, TILE * 0.40, body)
	# Bridges toward oil next door, so a slick reads as one pool.
	var half = TILE * 0.5
	var band = TILE * 0.8
	var bridges = [
		Rect2(center.x - band / 2, o.y, band, half), # up
		Rect2(center.x, center.y - band / 2, half, band), # right
		Rect2(center.x - band / 2, center.y, band, half), # down
		Rect2(o.x, center.y - band / 2, half, band), # left
	]
	for i in 4:
		if mask & (1 << i): canvas.draw_rect(bridges[i], body)
	# Fill the corner where four oily tiles meet, so a block has no hole.
	for corner in [[1, 2, Vector2i(1, -1), Vector2(0, -half)], [2, 4, Vector2i(1, 1), Vector2(0, 0)], [4, 8, Vector2i(-1, 1), Vector2(-half, 0)], [8, 1, Vector2i(-1, -1), Vector2(-half, -half)]]:
		if mask & corner[0] and mask & corner[1] and features.get(pos + corner[2], {}).get("kind", "") == OIL:
			canvas.draw_rect(Rect2(center + corner[3], Vector2(half, half)), body)
	# Steady sheen: thin violet / green / gold arcs, like oil on stone.
	var sheen = [Color(0.72, 0.48, 0.95, 0.9), Color(0.45, 0.85, 0.62, 0.8), Color(0.95, 0.80, 0.42, 0.75)]
	for i in 3:
		var c = center + Vector2((_hash(pos, 100 + i) - 0.5) * 10, (_hash(pos, 110 + i) - 0.5) * 10)
		var start = _hash(pos, 120 + i) * TAU
		canvas.draw_arc(c, 4.5 + i * 2.4, start, start + 1.8, 10, sheen[i], 1.6)
	# A small wet highlight so the slick still catches the eye in torchlight.
	canvas.draw_arc(center + Vector2(-3, -3), 5.0, PI * 1.05, PI * 1.45, 6, Color(1.0, 0.96, 0.88, 0.55), 1.4)

class _Layer extends Node2D:
	var owner_features
	var remembered := false
	func _draw():
		var m = owner_features.main
		if m == null or m._explored_tiles.is_empty(): return
		for pos in owner_features.features.keys():
			if pos.x < 0 or pos.y < 0 or pos.x >= m._explored_tiles.size() or pos.y >= m._explored_tiles[pos.x].size(): continue
			if not m._explored_tiles[pos.x][pos.y]: continue
			var seen = m._visible_tiles[pos.x][pos.y]
			if seen == remembered: continue
			var data = owner_features.features[pos]
			if not owner_features._ground_supports(pos, data.kind): continue
			owner_features._draw_feature(self, pos, data)
