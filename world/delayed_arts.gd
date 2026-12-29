extends RefCounted

# The player's arts that go off a few turns after they are set, and the blast
# some foes leave behind when they fall (see Epithets). The number on a
# mark is how many more times the player acts before it does; it goes off once
# the others have moved, so whoever walked onto it is caught.
#
# On the same turn the whirl draws in first, then the player is taken back, and
# only then the rune bursts: gather them on it, and be gone when it goes.

const SkillDatabase = preload("res://skills/skill_database.gd")
const StrikeEffect = preload("res://world/strike_effect.gd")
const TerrainTactics = preload("res://world/terrain_tactics.gd")
const GridVisualMotion = preload("res://actors/grid_visual_motion.gd")
const Credit = preload("res://world/credit.gd")
const C = MapDefinitions.CellType
const TILE = MapDefinitions.TILE_SIZE

const WHIRL = "pull_vortex"
const RECALL = "recall"
const RUNE = "rune_mark"
const BLAST = "death_blast" # a foe's, so marked in red; there may be several
const ORDER = [WHIRL, RECALL, RUNE, BLAST]
const TINT = {WHIRL: Color("b3a6ff"), RECALL: Color("7be8d8"), RUNE: Color("7fc4ff"), BLAST: Color("ff5a36")}

var campaign
var main
var pending: Array = [] # {id, cell, turns, fresh, damage}; of the player's, one of a kind at most

func _init(owner_campaign):
	campaign = owner_campaign
	main = campaign.main

func find(id: String):
	for art in pending: if art.id == id: return art
	return null

func clear(): pending.clear()

# Why it cannot be set there; "" when it can.
func refusal(skill: Dictionary, cell: Vector2i) -> String:
	if find(skill.id) != null: return "先に使った%sがまだ残っている。" % skill.name
	if skill.id == RECALL: return "根付いていて使えない！" if main.player.has_status_effect("rooted") else ""
	var here: Vector2i = _player_cell()
	if not main._is_grid_in_bounds(cell): return "そこには使えない。"
	if MapDefinitions.steps(here, cell) > skill.range: return "射程が足りない！"
	if not main._visible_tiles[cell.x][cell.y] or not main._has_line_of_sight(here, cell): return "そこは見えない！"
	if main._map_data[cell.x][cell.y] in TerrainTactics.SOLID: return "そこには使えない。"
	return ""

# Sets it; paying for it and ending the turn are the caller's.
func cast(skill: Dictionary, cell: Vector2i) -> bool:
	var why = refusal(skill, cell)
	if why != "":
		_log(why, Color.GRAY)
		return false
	pending.append({"id": skill.id, "cell": cell, "turns": int(skill.delay), "fresh": true, Credit.MARK: true})
	_log({WHIRL: "引き渦を仕掛けた。次の行動のあと、周りの敵を引き寄せる。",
		RECALL: "この場所に時を結んだ。%dターン後にここへ戻る。" % skill.delay,
		RUNE: "刻印を刻んだ。%dターン後に爆発する。自分も巻き込まれる。" % skill.delay}[skill.id], TINT[skill.id])
	return true

# A foe has fallen that bursts: whoever is next to it has one action to leave.
func leave_blast(cell: Vector2i, damage: int):
	pending.append(Credit.mark(main, {"id": BLAST, "cell": cell, "turns": 1, "fresh": true, "damage": damage}))

func name_of(art: Dictionary) -> String:
	return "爆発" if art.id == BLAST else SkillDatabase.get_skill_by_id(art.id).name

# The tiles it touches. Rock and trees are left out.
func cells_of(art: Dictionary) -> Array:
	var radius = 1 if art.id == BLAST else int(SkillDatabase.get_skill_by_id(art.id).get("radius", 0))
	var cells = []
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			var cell: Vector2i = art.cell + Vector2i(x, y)
			if main._is_grid_in_bounds(cell) and not main._map_data[cell.x][cell.y] in TerrainTactics.SOLID: cells.append(cell)
	return cells

# Once a turn, after everybody else has acted.
func tick():
	if pending.is_empty(): return
	var epoch = main._floor_epoch
	var due = []
	for art in pending:
		if art.fresh: art.fresh = false
		else:
			art.turns -= 1
			if art.turns <= 0: due.append(art)
	pending = pending.filter(func(art): return art.turns > 0)
	due.sort_custom(func(a, b): return ORDER.find(a.id) < ORDER.find(b.id))
	for art in due:
		if epoch != main._floor_epoch or main.player.hp <= 0: return
		var before = Credit.lend(main, art.id != BLAST or Credit.is_marked(art))
		match art.id:
			WHIRL: await _draw_in(art)
			RECALL: _take_back(art)
			RUNE: _burst(art)
			BLAST: _blow_up(art)
		Credit.give_back(main, before)
	var rune = find(RUNE)
	if rune != null and rune.turns == 1 and _player_cell() in cells_of(rune):
		main._cancel_active_auto_movement()
		_log("刻印の上にいる！ 次の行動で離れないと巻き込まれる。", Color(1.0, 0.7, 0.4))

# ---------------------------------------------------------------- the rune

func _burst(art: Dictionary):
	var skill = SkillDatabase.get_skill_by_id(RUNE)
	var damage = main._calculate_skill_damage(skill, null)
	var is_crit = randf() < main.player.crit_rate
	if is_crit: damage *= 2
	_log("刻印が爆発した！", TINT[RUNE])
	StrikeEffect.strike(main, cells_of(art), "rune")
	main._burst_at(art.cell, int(skill.radius), damage, skill, is_crit)

# Nobody strikes the blow: it takes friend and foe alike.
func _blow_up(art: Dictionary):
	var cells = cells_of(art)
	StrikeEffect.strike(main, cells, "burst")
	if main._visible_tiles[art.cell.x][art.cell.y]: _log("残された体が爆発した！", TINT[BLAST])
	for x in range(-1, 2): for y in range(-1, 2): main._ignite_grass(art.cell + Vector2i(x, y)) # trees and wooden walls too
	for actor in main.get_tree().get_nodes_in_group("entities"):
		if not is_instance_valid(actor) or actor.is_queued_for_deletion() or not actor.has_method("take_damage"): continue
		if cells.has(_cell(actor)) and not main._is_fire_immune(actor) and not main.CrystalWard.keeps_off(main, actor, "爆炎"): actor.take_damage(int(art.damage), null, ["fire"])

# ---------------------------------------------------------------- the whirl

# The heaviest creature (by max HP) it can move.
func pull_limit() -> int:
	return 40 + (main.player.get_total_dexterity() + main.player.get_total_intelligence()) * 4

func holds_fast(enemy) -> bool:
	return TerrainTactics.is_key_enemy(enemy) or int(enemy.ai_type) == TerrainTactics.IMMOBILE_AI or enemy.status_effects.has("rooted") or int(enemy.max_hp) > pull_limit()

func _draw_in(art: Dictionary):
	var epoch = main._floor_epoch
	var middle: Vector2i = art.cell
	var radius = int(SkillDatabase.get_skill_by_id(WHIRL).radius)
	StrikeEffect.strike(main, cells_of(art), "vortex", middle)
	var caught = main.get_tree().get_nodes_in_group("enemies").filter(func(enemy):
		if enemy.is_queued_for_deletion() or enemy.hp <= 0 or enemy.disguised or enemy.is_in_group("allies") or not main._is_hostile(main.player, enemy): return false
		var gap = (_cell(enemy) - middle).abs()
		return maxi(gap.x, gap.y) <= radius)
	caught.sort_custom(func(a, b): return _cell(a).distance_squared_to(middle) < _cell(b).distance_squared_to(middle))
	var moved = []
	for enemy in caught:
		if not is_instance_valid(enemy) or enemy.hp <= 0: continue
		if holds_fast(enemy):
			if enemy.visible: _log("%s は渦に耐えた。" % enemy.enemy_name, Color(0.75, 0.7, 0.6))
			continue
		var walk = _way_in(enemy, middle)
		if walk.to == _cell(enemy): continue
		TerrainTactics.notice(enemy, main)
		var slide = GridVisualMotion.slide(enemy, Vector2(walk.to) * TILE, 0.2)
		if main._map_data[walk.to.x][walk.to.y] in [C.PIT, C.LAVA] and not enemy.is_flying:
			# Out of the way (or down) before the next one comes.
			await slide.finished
			if epoch != main._floor_epoch: return
			if is_instance_valid(enemy): TerrainTactics.land(main, enemy, walk.to, walk.way)
		else: moved.append([enemy, walk])
	if not moved.is_empty():
		await main.get_tree().create_timer(0.22).timeout
		if epoch != main._floor_epoch: return
		for pair in moved:
			if is_instance_valid(pair[0]) and pair[0].hp > 0: TerrainTactics.land(main, pair[0], pair[1].to, pair[1].way)
	main._calculate_fov()
	_log("渦が巻き、周りの敵を引き寄せた！" if not caught.is_empty() else "渦が巻いたが、何も掛からなかった。", TINT[WHIRL])

# Ring by ring towards the middle, by whichever free tile is nearest to it.
func _way_in(enemy, middle: Vector2i) -> Dictionary:
	var at = _cell(enemy)
	var way = Vector2i.ZERO
	while at != middle:
		var ring = maxi(absi(at.x - middle.x), absi(at.y - middle.y))
		var best = null
		for x in range(-1, 2):
			for y in range(-1, 2):
				var next = at + Vector2i(x, y)
				if maxi(absi(next.x - middle.x), absi(next.y - middle.y)) >= ring or not _is_open(next, enemy): continue
				if best == null or next.distance_squared_to(middle) < best.distance_squared_to(middle): best = next
		if best == null: break
		way = best - at
		at = best
		var ground = main._map_data[at.x][at.y]
		if not enemy.is_flying and (ground in [C.PIT, C.LAVA] or (ground == C.WATER and not main._frozen_tiles.has(at) and not enemy.can_swim)): break
	return {"to": at, "way": way}

func _is_open(cell: Vector2i, mover) -> bool:
	return main._is_grid_in_bounds(cell) and not main._map_data[cell.x][cell.y] in TerrainTactics.SOLID and TerrainTactics.creature_at(main, cell, mover) == null

# ---------------------------------------------------------------- the return

func _take_back(art: Dictionary):
	var player = main.player
	var here = _player_cell()
	if player.has_status_effect("rooted"):
		_log("根付いていて、時を戻れなかった！", Color.YELLOW)
		return
	var there = _room_at(art.cell)
	if there == here:
		_log("時が戻った。もう元の場所にいる。", TINT[RECALL])
		return
	if there == null:
		_log("戻る場所がふさがっていて、時を戻れなかった！", Color.YELLOW)
		return
	main._cancel_active_auto_movement()
	GridVisualMotion.reset(player)
	player.position = Vector2(there) * TILE
	main._calculate_fov()
	main._draw_map()
	StrikeEffect.strike(main, [here, there], "recall")
	_log("時が戻り、元の場所へ帰った！", TINT[RECALL])
	TerrainTactics.land(main, player, there)

# The spot itself, or a free tile beside it when somebody stands there.
func _room_at(cell: Vector2i):
	if _can_stand(cell): return cell
	var around = []
	for x in range(-1, 2):
		for y in range(-1, 2):
			var next = cell + Vector2i(x, y)
			if next != cell and _can_stand(next) and not main._traps.has(next) and not main._burning_grass.has(next): around.append(next)
	around.sort_custom(func(a, b): return a.distance_squared_to(cell) < b.distance_squared_to(cell))
	return around[0] if not around.is_empty() else null

func _can_stand(cell: Vector2i) -> bool:
	return main._is_walkable(cell, main.player.can_swim) and _is_open(cell, main.player)

# ---------------------------------------------------------------- the save

func pack() -> Array: return pending.duplicate(true)

func unpack(data):
	pending.clear()
	if not data is Array: return
	for art in data:
		if art is Dictionary and art.get("id") in ORDER and art.get("cell") is Vector2i and main._is_grid_in_bounds(art.cell) and (art.id == BLAST or find(art.id) == null):
			pending.append({"id": art.id, "cell": art.cell, "turns": maxi(1, int(art.get("turns", 1))), "fresh": bool(art.get("fresh", false)), "damage": int(art.get("damage", 0)), Credit.MARK: Credit.is_marked(art)})

func _player_cell() -> Vector2i: return _cell(main.player)

func _cell(entity) -> Vector2i: return main.tile_map.local_to_map(entity.position)

func _log(text: String, color: Color):
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, color)
