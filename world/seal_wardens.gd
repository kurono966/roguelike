extends RefCounted

# The five keepers of the seal cores. Each guards itself in its own way, and
# each way has an answer; each also has one great blow, shown on the ground a
# turn before it falls. What a keeper is doing lives in `enemy.warden`, so it
# is kept with the creature in saves and on floors left behind:
#   wait  turns until the next great blow      aim   the marked cells
#   way   where a marked wave is running       did   how many blows so far
# and whatever its own nature needs (see the functions below).

const C := MapDefinitions.CellType
const FurnaceHeat = preload("res://world/furnace_heat.gd")

const STONE := 0
const WATER := 2
const FOREST := 3
const FIRE := 4
const CRYSTAL := 5

const HP := 200
const HP_PER_CORE := 100
const ATTACK := 11
const ATTACK_PER_CORE := 3
# Its guard makes the crystal one last long enough as it is.
const SHARE_OF_HP := {CRYSTAL: 0.7}
const EXP := 40
const EXP_PER_CORE := 15

const EVERY := 5 # turns between great blows
const REACH := 7
const BLOW := {STONE: 8, WATER: 5, FOREST: 6, FIRE: 11, CRYSTAL: 9}
const PILLARS := 6 # standing at a time; the oldest falls when more are raised
const WAVE_LENGTH := 4
const TIDE_HEAL := 0.04
const SPROUT := "warden_sprout"
const SPROUTS := 6 # planted in a whole fight
const GROWS_AFTER := 5
const GROWN := ["leaf_slime", "poison_mushroom", "forest_zakomushi", "root_eater"]
const EMBERS := 3 # blows it swallows before it bursts
const COOLING := 2

# What to say about it: how it is guarded, and what to do about that.
const NATURE := {
	STONE: "岩に触れているあいだ、受ける傷が半分になる。壁や柱のない所へ誘い出すか、柱を掘り崩そう（D）。",
	WATER: "水の中で一息つくと、傷が癒える。攻め続けるか、水のない所へ誘い出すか、水を凍らせよう。",
	FOREST: "若芽を植え、放っておくと魔物に育つ。育つ前に摘むか、草ごと焼こう。",
	FIRE: "傷を受けるたびに熱を溜め、3つで爆ぜる。予告が出たら離れよう。爆ぜた直後は脆い。冷気や水なら熱が抜ける。",
	CRYSTAL: "同じ攻め方が続くと、傷が半分、3分の1と減っていく。攻め方を変えるか、一拍おこう。",
}
const KINDS := {"near": "近くからの攻撃", "far": "遠くからの攻撃", "fire": "炎", "ice": "冷気", "electric": "雷", "water": "水"}

var campaign
var main

func _init(owner_campaign):
	campaign = owner_campaign
	main = owner_campaign.main

static func is_one(enemy) -> bool:
	return str(enemy.enemy_id).begins_with("seal_warden_")

static func branch_of(enemy) -> int:
	return int(str(enemy.enemy_id).trim_prefix("seal_warden_"))

# Each core already taken makes the remaining keepers sturdier.
static func prepare(enemy, cores: int):
	enemy.max_hp = roundi((HP + HP_PER_CORE * cores) * SHARE_OF_HP.get(branch_of(enemy), 1.0))
	enemy.hp = enemy.max_hp
	enemy.attack_power = ATTACK + ATTACK_PER_CORE * cores
	enemy.exp_reward = EXP + EXP_PER_CORE * cores
	enemy.warden = {"wait": 2, "aim": []}

# ------------------------------------------------------------- how it guards

# What is left of a hit. Called from the creature itself, for every source.
static func soften(enemy, amount: int, attacker, elements: Array) -> int:
	var state: Dictionary = enemy.warden
	var main = enemy.get_parent()
	if main == null or not "campaign" in main or main.campaign == null: return amount
	state["struck"] = true
	match branch_of(enemy):
		STONE:
			if touches_rock(main, enemy):
				var left = maxi(1, amount / 2)
				_tell(main, enemy, "岩が衝撃を受け止めた。（%dに半減）" % left)
				return left
		FIRE:
			if state.get("cooling", 0) > 0:
				_tell(main, enemy, "冷えて脆くなった体に深く入った！（%dに倍増）" % (amount * 2))
				return amount * 2
			if "ice" in elements or "water" in elements:
				if state.get("embers", 0) > 0: _tell(main, enemy, "溜め込んだ熱が抜けた。")
				state["embers"] = 0
				if state.get("bursting", false): _calm(state)
			else: state["embers"] = mini(EMBERS, int(state.get("embers", 0)) + 1)
		CRYSTAL:
			var kind = _kind_of(enemy, attacker, elements)
			var row = int(state.get("row", 0)) if state.get("kind", "") == kind else 0
			state["kind"] = kind
			state["row"] = mini(2, row + 1)
			if row > 0:
				var left = maxi(1, amount / (row + 1))
				_tell(main, enemy, "%sに身を合わせている。（%dに軽減）" % [KINDS[kind], left])
				return left
	return amount

static func touches_rock(main, enemy) -> bool:
	var at: Vector2i = main.tile_map.local_to_map(enemy.position)
	return FurnaceHeat.AROUND.any(func(way): return main._is_grid_in_bounds(at + way) and main._map_data[at.x + way.x][at.y + way.y] == C.WALL)

static func _kind_of(enemy, attacker, elements: Array) -> String:
	for element in elements:
		if KINDS.has(element): return element
	if attacker == null or not is_instance_valid(attacker): return "far"
	var gap = ((attacker.position - enemy.position) / 32.0).round().abs()
	return "near" if maxf(gap.x, gap.y) <= 1.0 else "far"

# A few characters above its head: what its guard is doing just now.
static func mark(main, enemy) -> String:
	var state: Dictionary = enemy.warden
	match branch_of(enemy):
		STONE: return "硬" if touches_rock(main, enemy) else ""
		WATER: return "癒" if _in_water(main, enemy) and not state.get("struck", false) and enemy.hp < enemy.max_hp else ""
		FIRE:
			if state.get("cooling", 0) > 0: return "脆"
			var embers = int(state.get("embers", 0))
			return "●".repeat(embers) + "○".repeat(EMBERS - embers) if embers > 0 else ""
		CRYSTAL: return "%s×%s" % [{"near": "近", "far": "遠", "fire": "炎", "ice": "氷", "electric": "雷", "water": "水"}[state.kind], ["", "½", "1/3"][int(state.row)]] if int(state.get("row", 0)) > 0 else ""
	return ""

# ---------------------------------------------------------------- its turn

# True when the turn is spent; otherwise it walks and strikes like any other.
func act(enemy) -> bool:
	var state: Dictionary = enemy.warden
	var branch = branch_of(enemy)
	var sees = main.turn_manager.can_actor_see(enemy, main.player)
	if sees and not state.get("met", false):
		state["met"] = true
		_say("%s――%s" % [enemy.enemy_name, NATURE[branch]])
	_between(enemy, state, branch)
	if not state.get("aim", []).is_empty():
		await _strike(enemy, state, branch)
		return true
	state["wait"] = int(state.get("wait", 2)) - 1
	if not sees or not _may_threaten(): return false
	if branch == FIRE and int(state.get("embers", 0)) >= EMBERS:
		if _mark(state, _burst_cells(enemy)):
			state["bursting"] = true
			_say("%sの体が白く灼けている。爆ぜる前に離れよう！" % enemy.enemy_name)
			return true
	if state.wait > 0 or _distance(enemy) > REACH: return false
	if branch == FOREST and int(state.get("did", 0)) % 2 == 0 and _plant(enemy, state):
		state["did"] = int(state.get("did", 0)) + 1
		state["wait"] = EVERY
		return true
	if not _mark(state, _aim(enemy, state, branch)): return false
	_say({STONE: "%sが地を踏み鳴らした。足元から岩がせり出す！", WATER: "%sの背後で水が盛り上がる。波が来る！ 懐へ踏み込めば避けられる。",
		FOREST: "%sの蔓が足元を探っている！", FIRE: "%sの足元から赤い筋が走る！", CRYSTAL: "%sに光が集まっていく！"}[branch] % enemy.enemy_name)
	return true

# What goes on by itself between its deeds.
func _between(enemy, state: Dictionary, branch: int):
	match branch:
		WATER:
			if not state.get("struck", false) and enemy.hp < enemy.max_hp and _in_water(main, enemy):
				var healed = mini(enemy.max_hp - enemy.hp, maxi(2, roundi(enemy.max_hp * TIDE_HEAL)))
				enemy.hp += healed
				enemy.queue_redraw()
				if main.turn_manager.can_actor_see(enemy, main.player): _say("%sの傷が水に洗われて癒えた。（+%d）" % [enemy.enemy_name, healed])
		FIRE: state["cooling"] = maxi(0, int(state.get("cooling", 0)) - 1)
		CRYSTAL:
			if not state.get("struck", false): state["row"] = 0
	state["struck"] = false

func _strike(enemy, state: Dictionary, branch: int):
	var epoch = main._floor_epoch
	var cells: Array = state.aim.duplicate()
	var way: Vector2i = state.get("way", Vector2i.ZERO)
	var bursting = bool(state.get("bursting", false))
	_calm(state)
	state["wait"] = EVERY
	state["did"] = int(state.get("did", 0)) + 1
	if bursting:
		state["embers"] = 0
		state["cooling"] = COOLING
	var element = {STONE: "blunt", WATER: "water", FOREST: "normal", FIRE: "fire", CRYSTAL: "normal"}[branch]
	var damage = roundi(BLOW[branch] * (1.0 + FurnaceHeat.ATTACK * enemy.heat))
	if branch == FIRE and not bursting: damage = roundi(damage * 0.6)
	var hit = []
	for actor in main.get_tree().get_nodes_in_group("entities"):
		if not is_instance_valid(actor) or actor.is_queued_for_deletion() or actor == enemy or not actor.has_method("take_damage"): continue
		if not cells.has(main.tile_map.local_to_map(actor.position)) or (element == "fire" and main._is_fire_immune(actor)): continue
		if actor != main.player and not actor.is_in_group("allies"): continue # its own floor does not suffer for it
		hit.append(actor)
	_say({STONE: "岩の柱が突き上げた！", WATER: "波が打ち寄せた！", FOREST: "蔓が地を打った！", FIRE: "%sが爆ぜた！ 今なら脆い。" % enemy.enemy_name if bursting else "赤い筋が燃え上がった！", CRYSTAL: "光の束が駆け抜けた！"}[branch])
	var looks = {STONE: "stone", WATER: "water", FOREST: "vine", FIRE: "burst" if bursting else "fire", CRYSTAL: "light"}[branch]
	FurnaceHeat.StrikeEffect.strike(main, cells, looks, main.tile_map.local_to_map(enemy.position), way)
	# Rock and vines are not to be turned; water, fire and light are.
	if branch in [WATER, FIRE, CRYSTAL]:
		var ward = main.CrystalWard.new(main, enemy, damage, [element])
		hit = hit.filter(func(actor): return not ward.turns(actor))
	for actor in hit:
		if not is_instance_valid(actor): continue
		actor.take_damage(damage, enemy, [element])
		if branch == FIRE and is_instance_valid(actor) and actor.has_method("apply_effect") and not main._is_fire_immune(actor): actor.apply_effect("burn", {"duration": 3, "damage": 1})
	await main.player.wait_for_growth_choices()
	if epoch != main._floor_epoch or not is_instance_valid(enemy): return
	match branch:
		STONE: _raise_pillars(enemy, state, cells)
		FOREST:
			for cell in cells:
				if main._map_data[cell.x][cell.y] == C.FLOOR: main._map_data[cell.x][cell.y] = C.GRASS
		FIRE: main.hazard_manager.scorch(cells)
		WATER:
			for cell in cells: main.terrain_features.add(cell, main.terrain_features.SHALLOW)
			for actor in hit:
				if is_instance_valid(actor) and actor.hp > 0 and not main._is_rooted(actor): await _wash_away(enemy, actor, way)
				if epoch != main._floor_epoch: return
	main._calculate_fov()
	main._draw_map()

static func _calm(state: Dictionary):
	state["aim"] = []
	state["bursting"] = false
	state.erase("way")

# ------------------------------------------------------------ where it falls

func _aim(enemy, state: Dictionary, branch: int) -> Array:
	var at: Vector2i = main.tile_map.local_to_map(main.player.position)
	var from: Vector2i = main.tile_map.local_to_map(enemy.position)
	var towards = at - from
	var across = Vector2i.RIGHT if absi(towards.y) >= absi(towards.x) else Vector2i.DOWN
	match branch:
		STONE: return [at - across, at, at + across]
		FOREST: return [at, at + Vector2i.UP, at + Vector2i.DOWN, at + Vector2i.LEFT, at + Vector2i.RIGHT]
		FIRE: return range(-2, 3).map(func(i): return at + across * i)
		WATER:
			# Three wide, from the player onwards, away from the keeper: the way out
			# is a step towards it.
			var way = Vector2i(0, signi(towards.y)) if across == Vector2i.RIGHT else Vector2i(signi(towards.x), 0)
			state["way"] = way
			var cells = []
			for along in range(0, WAVE_LENGTH):
				for beside in range(-1, 2): cells.append(at + way * along + across * beside)
			return cells
		CRYSTAL: return _ray(from, at)
	return []

# From the keeper through the player, until rock stops it.
func _ray(from: Vector2i, at: Vector2i) -> Array:
	var cells = []
	var gap = Vector2(at - from)
	var step = gap / maxf(absf(gap.x), absf(gap.y))
	for i in range(1, REACH + 3):
		var cell = Vector2i((Vector2(from) + step * i).round())
		if not main._is_grid_in_bounds(cell) or not main._is_walkable(cell, true): break
		cells.append(cell)
	return cells

func _burst_cells(enemy) -> Array:
	var at: Vector2i = main.tile_map.local_to_map(enemy.position)
	return FurnaceHeat.AROUND.map(func(way): return at + way)

# Marked only if one step leads out of it.
func _mark(state: Dictionary, wanted: Array) -> bool:
	var cells = wanted.filter(func(cell): return main._is_grid_in_bounds(cell) and main._is_walkable(cell, true))
	if cells.is_empty() or not _has_way_out(cells):
		state.erase("way")
		return false
	state["aim"] = cells
	main._is_butchering = false
	main._cancel_active_auto_movement()
	return true

func _has_way_out(cells: Array) -> bool:
	var at: Vector2i = main.tile_map.local_to_map(main.player.position)
	if not cells.has(at): return true
	return FurnaceHeat.AROUND.any(func(way):
		var to: Vector2i = at + way
		return not cells.has(to) and main._is_grid_in_bounds(to) and (main._map_data[to.x][to.y] in FallenItems.GROUND or main._map_data[to.x][to.y] == C.ICE or _can_stay_in(to)) \
			and TerrainTactics.creature_at(main, to) == null and main._astar_grid_swim.can_step(at, to) and not main._burning_grass.has(to) and not main._is_revealed_trap(to))

# Never while the player cannot step aside, nor on top of the furnace's wave.
func _may_threaten() -> bool:
	return campaign.warning_cells.is_empty() and not FurnaceHeat.HELPLESS.any(func(state): return main.player.has_status_effect(state))

func _distance(enemy) -> int:
	var gap: Vector2i = (main.tile_map.local_to_map(enemy.position) - main.tile_map.local_to_map(main.player.position)).abs()
	return maxi(gap.x, gap.y)

# Someone on this floor has marked the ground (the furnace's wave waits then).
func is_threatening() -> bool:
	return main.get_tree().get_nodes_in_group("enemies").any(func(e): return is_instance_valid(e) and not e.is_queued_for_deletion() and not e.warden.get("aim", []).is_empty())

# ------------------------------------------------------------------ its nature

static func _in_water(main, enemy) -> bool:
	var at: Vector2i = main.tile_map.local_to_map(enemy.position)
	return main._map_data[at.x][at.y] == C.WATER or main.terrain_features.is_shallow(at)

# Rock stands where the blow fell, unless something is there. The oldest
# pillars give way, so a long fight does not wall anyone in.
func _raise_pillars(enemy, state: Dictionary, cells: Array):
	var pillars: Array = state.get("pillars", [])
	var things = {}
	for group in ["entities", "items"]:
		for node in main.get_tree().get_nodes_in_group(group):
			if is_instance_valid(node) and not node.is_queued_for_deletion(): things[main.tile_map.local_to_map(node.position)] = true
	for cell in cells:
		if things.has(cell) or not main._map_data[cell.x][cell.y] in FallenItems.GROUND or main._traps.has(cell): continue
		pillars.append([cell, main._map_data[cell.x][cell.y]])
		main._burning_grass.erase(cell)
		main.terrain_features.remove(cell)
		_set_cell(cell, C.WALL)
		# In a passage a pillar would part the two for good: it sinks back.
		if main._astar_grid.get_id_path(main.tile_map.local_to_map(main.player.position), main.tile_map.local_to_map(enemy.position)).is_empty():
			_lower(pillars.pop_back())
	while pillars.size() > PILLARS: _lower(pillars.pop_front())
	state["pillars"] = pillars

func _lower(pillar: Array):
	var cell: Vector2i = pillar[0]
	if main._map_data[cell.x][cell.y] == C.WALL: _set_cell(cell, int(pillar[1])) # else it was dug away

func _set_cell(cell: Vector2i, kind: int):
	main._map_data[cell.x][cell.y] = kind
	main._update_shadow_cell(cell)
	main._update_astar_tile(cell, false)

# Deep water is no place to step into, except for a swimmer.
func _can_stay_in(cell: Vector2i) -> bool:
	return main._map_data[cell.x][cell.y] == C.WATER and main.player.can_swim

# Along with the wave, but never into a pit, lava or the deep.
func _wash_away(enemy, actor, way: Vector2i):
	if way == Vector2i.ZERO: return
	for distance in [3, 2, 1]:
		var landing: Vector2i = TerrainTactics.plan_push(main, actor, way, distance).landing
		var ground = main._map_data[landing.x][landing.y]
		if ground in [C.PIT, C.LAVA] or (ground == C.WATER and not main._frozen_tiles.has(landing) and not actor.can_swim): continue
		await TerrainTactics.push(main, actor, way, distance, enemy, TerrainTactics.SLAM_BASE)
		return

# Two seedlings near the keeper; false when there is no more to plant.
func _plant(enemy, state: Dictionary) -> bool:
	var planted = int(state.get("planted", 0))
	if planted >= SPROUTS: return false
	var from: Vector2i = main.tile_map.local_to_map(enemy.position)
	var spots = []
	for x in range(-3, 4):
		for y in range(-3, 4):
			var cell = from + Vector2i(x, y)
			if main._is_grid_in_bounds(cell) and main._map_data[cell.x][cell.y] in FallenItems.GROUND and main._visible_tiles[cell.x][cell.y] and TerrainTactics.creature_at(main, cell) == null and not main._traps.has(cell): spots.append(cell)
	if spots.is_empty(): return false
	spots.shuffle()
	for cell in spots.slice(0, mini(2, SPROUTS - planted)):
		var sprout = campaign._spawn(SPROUT, cell)
		sprout.warden = {"grows": GROWS_AFTER}
		planted += 1
	state["planted"] = planted
	_say("%sが若芽を植えた。%dターンで魔物に育つ。" % [enemy.enemy_name, GROWS_AFTER])
	main._calculate_fov()
	return true

# A seedling's turn: it only grows.
func grow(sprout):
	var left = int(sprout.warden.get("grows", GROWS_AFTER)) - 1
	sprout.warden["grows"] = left
	if left > 0: return
	var cell: Vector2i = main.tile_map.local_to_map(sprout.position)
	sprout.remove_from_group("enemies")
	sprout.remove_from_group("entities")
	sprout.queue_free()
	var grown = campaign._spawn(GROWN.pick_random(), cell)
	grown.noticed_player = true
	grown.last_known_player_pos = main.tile_map.local_to_map(main.player.position)
	if main._visible_tiles[cell.x][cell.y]: _say("若芽が %s に育った！" % grown.enemy_name)
	main._calculate_fov()

# What it made goes with it.
func fallen(enemy):
	for pillar in enemy.warden.get("pillars", []): _lower(pillar)
	for other in main.get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(other) and other.enemy_id == SPROUT and not other.is_queued_for_deletion():
			other.remove_from_group("enemies")
			other.remove_from_group("entities")
			other.queue_free()
	enemy.warden = {}
	main._draw_map.call_deferred()

static func _tell(main, enemy, text: String):
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log("%s：%s" % [enemy.enemy_name, text], DungeonSites.COLORS[branch_of(enemy)])

func _say(text: String):
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, DungeonSites.COLORS.get(main._current_branch, UiPalette.ACCENT))
