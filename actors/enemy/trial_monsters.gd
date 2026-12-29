extends RefCounted

# Monsters on trial. They live in the tower (DungeonSites.TOWER) and nowhere
# else until it is settled which of them the real dungeons get. Everything about
# them is in this file and in StarBeasts, which has the ways of the later eight.
# To take one into the game, add its id to a pool in EnemyDatabase.SPAWN_TABLES;
# to drop one, take it out of FLOORS and KINDS.
#
# Each has one way of its own and one answer to it. What one of them is doing
# lives in `enemy.warden`, as with the keepers, so it is kept in saves.

const C := MapDefinitions.CellType
const FurnaceHeat = preload("res://world/furnace_heat.gd")
const StarBeasts = preload("res://actors/enemy/star_beasts.gd")

const MOCHI := "splitting_mochi"
const MIRROR := "mirror_walker"
const ASHEN := "ash_returner"
const ASHES := "ash_heap"
const HOOK := "hook_puller"
const COUNTER := "counting_oni"
const SHIELD := "shield_hand"
const TIDE := "tide_caller"
const WEAVER := "path_weaver"
# Out of the star surveyors' world (StarBeasts).
const CHART := "chart_eater"
const SHOOTING := "shooting_star"
const COMPASS := "mad_compass"
const TWIN := "twin_star"
const FALLING := "falling_star"
const NAMER := "name_eater"
const SURVEYOR := "lost_surveyor"
const HEAVY := "heavy_star"

const KINDS := {
	MOCHI: {"name": "裂け餅", "hp": 26, "atk": 5, "def": 0, "exp": 8, "weak": ["fire"], "loot": {"gummy": 0.3}, "color": Color(0.93, 0.86, 0.72)},
	MIRROR: {"name": "鏡歩き", "hp": 24, "atk": 11, "def": 2, "exp": 11, "weak": ["blunt"], "resist": ["magic"], "loot": {"ether": 0.1}, "color": Color(0.62, 0.86, 0.92)},
	ASHEN: {"name": "灰還り", "hp": 22, "atk": 8, "def": 2, "exp": 12, "weak": ["water"], "resist": ["fire"], "loot": {"potion": 0.15}, "color": Color(0.86, 0.52, 0.40)},
	ASHES: {"name": "灰の山", "hp": 3, "atk": 0, "def": 0, "exp": 0, "ai": 3, "color": Color(0.62, 0.60, 0.60)},
	HOOK: {"name": "鉤引き", "hp": 32, "atk": 8, "def": 2, "exp": 13, "loot": {"potion": 0.15}, "color": Color(0.80, 0.64, 0.34)},
	COUNTER: {"name": "数え鬼", "hp": 48, "atk": 8, "def": 3, "exp": 16, "weak": ["ice"], "loot": {"potion": 0.15}, "color": Color(0.94, 0.36, 0.48)},
	SHIELD: {"name": "庇い手", "hp": 46, "atk": 5, "def": 6, "exp": 18, "weak": ["electric"], "resist": ["pierce"], "loot": {"round_shield": 0.08}, "color": Color(0.48, 0.62, 0.92)},
	TIDE: {"name": "潮呼び", "hp": 36, "atk": 7, "def": 2, "exp": 18, "swim": true, "weak": ["electric"], "resist": ["water"], "loot": {"ether": 0.15}, "color": Color(0.24, 0.66, 0.86)},
	WEAVER: {"name": "道編み", "hp": 38, "atk": 9, "def": 1, "exp": 16, "weak": ["fire"], "loot": {"gummy": 0.3}, "color": Color(0.60, 0.80, 0.30)},
	CHART: {"name": "図喰い", "hp": 18, "atk": 4, "def": 0, "exp": 9, "weak": ["fire"], "loot": {"scroll_mapping": 0.12}, "color": Color(0.74, 0.76, 0.50)},
	SHOOTING: {"name": "流れ星", "hp": 9, "atk": 0, "def": 2, "exp": 30, "loot": {"golden_gummy": 0.2, "silver_gummy": 0.5, "gummy": 1.0}, "color": Color(1.0, 0.94, 0.66)},
	COMPASS: {"name": "狂い羅針", "hp": 30, "atk": 9, "def": 4, "exp": 14, "weak": ["electric"], "resist": ["pierce"], "loot": {"ether": 0.12}, "color": Color(0.84, 0.44, 0.34)},
	TWIN: {"name": "双子星", "hp": 18, "atk": 7, "def": 1, "exp": 8, "weak": ["blunt"], "resist": ["magic"], "loot": {"gummy": 0.2}, "color": Color(0.66, 0.78, 1.0)},
	FALLING: {"name": "落ち星", "hp": 42, "atk": 10, "def": 4, "exp": 19, "weak": ["ice"], "resist": ["fire"], "loot": {"potion": 0.15}, "color": Color(1.0, 0.62, 0.34)},
	NAMER: {"name": "名喰い", "hp": 38, "atk": 7, "def": 2, "exp": 18, "weak": ["fire"], "loot": {"ether": 0.15}, "color": Color(0.68, 0.46, 0.88)},
	SURVEYOR: {"name": "帰らぬ測量士", "hp": 40, "atk": 9, "def": 2, "exp": 21, "weak": ["blunt"], "loot": {"scroll_mapping": 0.2, "lamp_survey": 0.35}, "color": Color(0.52, 0.72, 0.66)},
	HEAVY: {"name": "重い星", "hp": 56, "atk": 10, "def": 5, "exp": 23, "weak": ["magic"], "resist": ["blunt"], "loot": {"potion": 0.2}, "color": Color(0.44, 0.44, 0.84)},
}
const GLYPHS := {MOCHI: "o", MIRROR: "d", ASHEN: "a", ASHES: "ashes", HOOK: "s", COUNTER: "N", SHIELD: "H", TIDE: "u", WEAVER: "f",
	CHART: "chart", SHOOTING: "meteor", COMPASS: "compass", TWIN: "twin", FALLING: "fallen", NAMER: "namer", SURVEYOR: "surveyor", HEAVY: "heavy"}
const GLOWING := [SHOOTING, TWIN, FALLING] # seen by their own light
# They go out, or fall to pieces: nothing is left of them to cut up.
const BODILESS := [ASHES, SHOOTING, COMPASS, TWIN, FALLING, SURVEYOR, HEAVY]
# Who lives on which floor of the tower; those of the floors below stay on.
const FLOORS := [[MOCHI, MIRROR, CHART, SHOOTING], [ASHEN, HOOK, COMPASS, TWIN], [COUNTER, SHIELD, FALLING, NAMER], [TIDE, WEAVER, SURVEYOR, HEAVY], []]
const ABOUT := {
	MOCHI: "傷つくと、残った体力を分けて二つに裂ける（二度まで）。強い一撃でまとめて倒すか、狭い所で一つずつ相手にしよう。",
	MIRROR: "こちらが動いた時だけ、鏡のように逆へ動く。隣り合えば強く打つ。間の空きが偶数の時に踏み込めば、先に殴れる。",
	ASHEN: "倒れると灰になり、4ターンで蘇る（二度まで）。灰を崩せば、もう戻らない。水で倒した灰も戻らない。",
	ASHES: "放っておくと灰還りが蘇る。殴れば崩れる。",
	HOOK: "鉤の筋を示した次のターン、その上の者を手元まで引き寄せる。筋から外れるか、間に別の敵を挟もう。",
	COUNTER: "数がなくなると、周りを敵も味方もなく吹き飛ばす。傷を受けるたびに数が一つ戻る。殴り続けるか、敵の群れに残して離れよう。",
	SHIELD: "2マス以内の仲間が受ける傷を、半分にして引き受ける。先に倒すか、押して（P）引き離そう。",
	TIDE: "足元から浅瀬を広げ、水の魔物を呼ぶ（三度まで）。早めに倒すか、広がった水に雷を流そう。",
	WEAVER: "歩いた跡に木の壁を残し、逃げ道をふさぐ。壁は燃やすか掘れる（D）。倒せば枯れる。",
	CHART: "噛みつくと、歩いた地図を食べて逃げていく。目の前の景色までは食べられない。倒せば、食べられた分はみな戻る。",
	SHOOTING: "誰も襲わず、まっすぐ逃げて、やがて消える。壁に当たるまで曲がらない。行く手に立ってぶつければ目を回す。倒せば金平糖を落とす。",
	COMPASS: "その場で針を回し、指した先を光で貫く（敵も味方も）。針は毎ターン八方の一つ隣へ動き、傷を受けるたびに逆へ回る。",
	TWIN: "二つで現れ、あいだに光の糸を張る。糸は次のターンに焼ける。糸から外れるか、壁をはさもう。片方を倒せば、もう張れない。",
	FALLING: "高く昇り、次のターン、しるしの所へ落ちてくる。落ちたあとは3ターンめり込んで動けず、受ける傷が2倍になる。",
	NAMER: "噛みつくと、技の名を一つ食べる（三つまで）。食べられた技は使えず、食べた分だけ力が増す。倒せばみな戻る。",
	SURVEYOR: "離れて杭を打ち、三本そろった次のターンに、囲まれた所を焼く（敵も味方も）。杭は踏めば抜ける。倒すと、まわりの地図が残る。",
	HEAVY: "しるしを出した次のターン、その内の者を敵も味方もなく引き寄せ、隣に来た者を潰す。歩みは遅い。外へ出るか、敵が集まったところを狙おう。",
}
const COLOR := Color("e6c9ff")

const SPLITS := 2
const RETURNS := 2
const RETURNS_AFTER := 4
const RETURNS_WITH := 0.6
const HOOK_REACH := 5
const HOOK_EVERY := 5
const COUNT := 6
const STANDS_FROM := 2       # of its count: from here on it stands and shows what it will hit
const BLAST_REACH := 2
const BLAST := 14
const COVERS := 2
const TIDE_EVERY := 5
const TIDE_REACH := 2
const TIDE_CALLS := 3
const CALLED := ["baby_jellyfish", "water_snake"]
const TREES := 5

static func is_one(enemy) -> bool: return KINDS.has(str(enemy.enemy_id))

static func pool(floor_number: int) -> Array:
	var ids = []
	for i in mini(floor_number, FLOORS.size()): ids.append_array(FLOORS[i])
	return ids

# Those one meets for the first time on that floor.
static func newcomers(floor_number: int) -> Array: return FLOORS[floor_number - 1] if floor_number >= 1 and floor_number <= FLOORS.size() else []

static func describe(enemy) -> String: return "【試作】" + ABOUT[enemy.enemy_id]

# Over its head: only what one has to count.
static func mark(enemy) -> String:
	if enemy.enemy_id == COUNTER and enemy.warden.has("count"): return str(int(enemy.warden.count))
	if enemy.enemy_id == ASHES: return "蘇るまで %d" % int(enemy.warden.get("left", RETURNS_AFTER))
	return StarBeasts.mark(enemy)

# ---------------------------------------------------------------- its turn

# True when the turn is spent; otherwise it walks and strikes like any other.
static func act(enemy, main) -> bool:
	match str(enemy.enemy_id):
		MIRROR: return await _mirror(enemy, main)
		ASHES: return _smoulder(enemy, main)
		HOOK: return await _hook(enemy, main)
		COUNTER: return _count_down(enemy, main)
		SHIELD: return await _stay_close(enemy, main)
		TIDE: return _call_tide(enemy, main)
		WEAVER: return await _weave(enemy, main)
	return await StarBeasts.act(enemy, main)

static func _mirror(enemy, main) -> bool:
	if not enemy.noticed_player: return true
	var victim = _within_reach(enemy, main)
	if victim:
		await main._handle_attack(enemy, victim)
		return true
	var player = main.player
	if player.last_action_id == "move" and player.gaze != Vector2i.ZERO and _sees(enemy, main):
		await main._try_move_character(enemy, Vector2(-player.gaze.sign()))
	return true

static func _smoulder(heap, main) -> bool:
	var left = int(heap.warden.get("left", RETURNS_AFTER)) - 1
	heap.warden["left"] = left
	if left > 0: return true
	var cell = _cell(main, heap)
	var returns = int(heap.warden.get("returns", 1))
	var owed = heap.exp_reward
	var hurt = heap.hurt_by_player
	_remove(heap)
	var risen = main.campaign._spawn(ASHEN, cell)
	risen.hp = maxi(1, roundi(risen.max_hp * RETURNS_WITH))
	risen.exp_reward = owed
	risen.hurt_by_player = hurt
	risen.warden = {"returns": returns}
	_wake(risen, main)
	if _is_seen(main, cell): _say(main, "灰の中から、%sが蘇った！" % risen.enemy_name)
	main._calculate_fov()
	return true

static func _hook(enemy, main) -> bool:
	var state: Dictionary = enemy.warden
	var aim: Array = state.get("aim", [])
	if not aim.is_empty():
		state["aim"] = []
		state["wait"] = HOOK_EVERY
		var from = _cell(main, enemy)
		FurnaceHeat.StrikeEffect.strike(main, aim, "vine", from)
		for i in aim.size():
			var caught = TerrainTactics.creature_at(main, aim[i], enemy)
			if caught == null: continue
			_say(main, "%sの鉤が%sを捕らえ、引き寄せた！" % [enemy.enemy_name, _name(main, caught)])
			var way = (from - aim[i]).sign()
			if i > 0 and not main._is_rooted(caught): await TerrainTactics.push(main, caught, way, i, enemy, 0)
			if is_instance_valid(caught) and caught.hp > 0: caught.take_damage(maxi(1, enemy.attack_power / 2), enemy, ["pierce"])
			return true
		_say(main, "%sの鉤は空を切った。" % enemy.enemy_name)
		return true
	state["wait"] = int(state.get("wait", 1)) - 1
	if state.wait > 0 or not _sees(enemy, main) or FurnaceHeat.HELPLESS.any(func(id): return main.player.has_status_effect(id)): return false
	var from = _cell(main, enemy)
	var to = _cell(main, main.player) - from
	var far = maxi(absi(to.x), absi(to.y))
	if far < 2 or far > HOOK_REACH or not (to.x == 0 or to.y == 0 or absi(to.x) == absi(to.y)): return false
	var line = []
	for i in range(1, HOOK_REACH + 1):
		var cell = from + to.sign() * i
		if not main._is_grid_in_bounds(cell) or not main._is_walkable(cell, true): break
		line.append(cell)
	if line.size() < far: return false
	state["aim"] = line
	_say(main, "%sが鉤を構えた！ 筋の上にいると引き寄せられる。" % enemy.enemy_name)
	main._is_butchering = false
	main._cancel_active_auto_movement()
	return true

static func _count_down(enemy, main) -> bool:
	var state: Dictionary = enemy.warden
	if not enemy.noticed_player or not (_sees(enemy, main) or state.has("aim")): return false
	var count = int(state.get("count", COUNT + 1)) - 1
	state["count"] = count
	if count > STANDS_FROM: return false
	if count > 0:
		if not state.has("aim"):
			state["aim"] = _around(enemy, main, BLAST_REACH)
			_say(main, "%sが数を詰めた。%d……周りが吹き飛ぶ前に離れよう！" % [enemy.enemy_name, count])
			main._is_butchering = false
			main._cancel_active_auto_movement()
		return true
	var cells: Array = state.get("aim", _around(enemy, main, BLAST_REACH))
	state.erase("aim")
	state["count"] = COUNT
	_say(main, "%sが数え終えた！ 辺りが吹き飛んだ。" % enemy.enemy_name)
	FurnaceHeat.StrikeEffect.strike(main, cells, "burst", _cell(main, enemy))
	for actor in main.get_tree().get_nodes_in_group("entities"):
		if not is_instance_valid(actor) or actor.is_queued_for_deletion() or actor == enemy or not actor.has_method("take_damage"): continue
		if cells.has(_cell(main, actor)): actor.take_damage(roundi(BLAST * (1.0 + FurnaceHeat.ATTACK * enemy.heat)), enemy, ["blunt"])
	return true

# It keeps near its fellows, for that is where it is of use.
static func _stay_close(enemy, main) -> bool:
	if not enemy.noticed_player or _within_reach(enemy, main): return false
	var from = _cell(main, enemy)
	var fellow = null
	var nearest = 99
	for other in main.get_tree().get_nodes_in_group("enemies"):
		if not _can_be_covered(other) or other == enemy or not other.visible: continue
		var gap = _gap(from, _cell(main, other))
		if gap < nearest and main._has_line_of_sight(from, _cell(main, other)):
			nearest = gap
			fellow = other
	if fellow == null or nearest < COVERS: return false
	var path = main._astar_grid.get_id_path(from, _cell(main, fellow), true)
	return path.size() > 1 and await main._try_move_character(enemy, Vector2(path[1] - from))

static func _call_tide(enemy, main) -> bool:
	var state: Dictionary = enemy.warden
	if not enemy.noticed_player or not _sees(enemy, main): return false
	state["wait"] = int(state.get("wait", 2)) - 1
	if state.wait > 0: return false
	state["wait"] = TIDE_EVERY
	var pool = []
	for cell in _around(enemy, main, TIDE_REACH) + [_cell(main, enemy)]:
		if main.terrain_features.is_shallow(cell) or (main._map_data[cell.x][cell.y] in FallenItems.GROUND and main.terrain_features.add(cell, main.terrain_features.SHALLOW)): pool.append(cell)
	if pool.is_empty(): return false
	FurnaceHeat.StrikeEffect.strike(main, pool, "water", _cell(main, enemy))
	var calls = int(state.get("calls", 0))
	var free = pool.filter(func(cell): return TerrainTactics.creature_at(main, cell) == null)
	if calls < TIDE_CALLS and not free.is_empty():
		state["calls"] = calls + 1
		var called = main.campaign._spawn(CALLED.pick_random(), free.pick_random())
		_wake(called, main)
		_say(main, "%sが潮を呼んだ！ 広がった浅瀬から、%sが現れた。" % [enemy.enemy_name, called.enemy_name])
	else: _say(main, "%sの足元から、浅瀬が広がった。" % enemy.enemy_name)
	main._calculate_fov()
	main._draw_map()
	return true

# A blow, then a step round its prey, and so on; a wall of wood grows behind it.
static func _weave(enemy, main) -> bool:
	if not enemy.noticed_player: return false
	var state: Dictionary = enemy.warden
	var from = _cell(main, enemy)
	var victim = _within_reach(enemy, main)
	if victim and not state.get("circling", false):
		state["circling"] = true
		await main._handle_attack(enemy, victim)
		return true
	state["circling"] = false
	var goal = _cell(main, victim if victim else main.player)
	var steps = []
	if victim:
		steps = FurnaceHeat.AROUND.filter(func(way): return _gap(from + way, goal) == 1)
		steps.shuffle()
	elif _sees(enemy, main):
		var path = main._astar_grid.get_id_path(from, goal, true)
		if path.size() > 1: steps = [path[1] - from]
	for way in steps:
		if not await main._try_move_character(enemy, Vector2(way)): continue
		if is_instance_valid(enemy) and enemy.hp > 0 and _cell(main, enemy) != from: _plant(enemy, main, from)
		return true
	if not victim: return false
	await main._handle_attack(enemy, victim) # no room to go round
	return true

static func _plant(enemy, main, cell: Vector2i):
	if not main._map_data[cell.x][cell.y] in FallenItems.GROUND or main._traps.has(cell) or TerrainTactics.creature_at(main, cell) != null: return
	for item in main.get_tree().get_nodes_in_group("items"):
		if is_instance_valid(item) and not item.is_queued_for_deletion() and FallenItems.grid_of(item) == cell: return
	var trees: Array = enemy.warden.get("trees", [])
	trees.append([cell, main._map_data[cell.x][cell.y]])
	main.terrain_features.remove(cell)
	_set_cell(main, cell, C.WOOD_WALL)
	# Never between the two for good.
	if main._astar_grid.get_id_path(_cell(main, main.player), _cell(main, enemy), true).is_empty(): _wither(main, trees.pop_back())
	while trees.size() > TREES: _wither(main, trees.pop_front())
	enemy.warden["trees"] = trees
	main._calculate_fov()
	main._draw_map()

static func _wither(main, tree: Array):
	var cell: Vector2i = tree[0]
	if main._map_data[cell.x][cell.y] == C.WOOD_WALL and not main._burning_grass.has(cell): _set_cell(main, cell, int(tree[1])) # else it was dug away or is ablaze

static func _set_cell(main, cell: Vector2i, kind: int):
	main._map_data[cell.x][cell.y] = kind
	main._update_shadow_cell(cell)
	main._update_astar_tile(cell, false)

# ------------------------------------------------------------ when it is hurt

# The one who takes a blow meant for `struck`, or null. Poison, burns and the
# like have no attacker: against those nobody can step in.
static func cover_for(struck, attacker):
	var main = struck.get_parent()
	if attacker == null or main == null or not "campaign" in main or not _can_be_covered(struck): return null
	for other in main.get_tree().get_nodes_in_group("enemies"):
		if other == attacker or not is_instance_valid(other) or other.is_queued_for_deletion() or other.enemy_id != SHIELD or other.hp <= 0 or other.is_paralyzed(): continue
		if _covers(main, other, struck): return other
	return null

static func _covers(main, shield, other) -> bool:
	return _gap(_cell(main, shield), _cell(main, other)) <= COVERS and main._has_line_of_sight(_cell(main, shield), _cell(main, other))

static func _can_be_covered(other) -> bool:
	return is_instance_valid(other) and not other.is_queued_for_deletion() and other.is_in_group("enemies") and not other.is_npc and not other.disguised and not other.enemy_id in [SHIELD, ASHES] and other.hp > 0

static func take_for(shield, struck, amount: int, attacker, elements):
	var left = maxi(1, amount / 2)
	_say(shield.get_parent(), "%sが%sを庇った！ （%dに半減）" % [shield.enemy_name, struck.enemy_name, left])
	shield.take_damage(left, attacker, elements)

# Those whom one shields just now, for the lines on the map.
static func covered_by(main, shield) -> Array:
	if shield.is_paralyzed(): return []
	return main.get_tree().get_nodes_in_group("enemies").filter(func(other): return other != shield and _can_be_covered(other) and other.visible and _covers(main, shield, other))

static func on_hurt(enemy, main, elements: Array):
	if main == null or not "campaign" in main or main.campaign == null: return
	match str(enemy.enemy_id):
		ASHEN: enemy.warden["wet"] = "water" in elements
		COUNTER:
			if enemy.hp <= 0 or not enemy.warden.has("count"): return
			enemy.warden["count"] = mini(COUNT, int(enemy.warden.count) + 1)
			if enemy.warden.count > STANDS_FROM: enemy.warden.erase("aim")
		MOCHI: _split(enemy, main)
		_: StarBeasts.on_hurt(enemy)

static func _split(enemy, main):
	var splits = int(enemy.warden.get("splits", 0))
	if enemy.hp < 2 or splits >= SPLITS: return
	var at = _cell(main, enemy)
	var room = FurnaceHeat.AROUND.map(func(way): return at + way).filter(func(cell): return main._is_grid_in_bounds(cell) and main._is_walkable(cell, false) and main._astar_grid.can_step(at, cell) and TerrainTactics.creature_at(main, cell) == null)
	if room.is_empty(): return
	var half = main.campaign._spawn(MOCHI, room.pick_random())
	half.hp = enemy.hp / 2
	enemy.hp -= half.hp
	half.attack_power = enemy.attack_power
	half.hurt_by_player = enemy.hurt_by_player
	var share = enemy.max_hp / 2
	var worth = maxi(1, enemy.exp_reward / 2)
	for piece in [enemy, half]:
		piece.max_hp = maxi(share, piece.hp)
		piece.exp_reward = worth
		piece.warden["splits"] = splits + 1
		piece.loot_table = {}
		piece.queue_redraw()
	_wake(half, main)
	if _is_seen(main, at): _say(main, "%sが二つに裂けた！" % enemy.enemy_name)
	main._calculate_fov()

# ------------------------------------------------------------- when it falls

# True when it leaves ashes in place of a body.
static func on_fall(enemy, main) -> bool:
	if main == null or not "campaign" in main or main.campaign == null: return false
	if enemy.enemy_id == WEAVER:
		for tree in enemy.warden.get("trees", []): _wither(main, tree)
		enemy.warden = {}
		main._draw_map.call_deferred()
	StarBeasts.on_fall(enemy, main)
	if enemy.enemy_id != ASHEN: return false
	var returns = int(enemy.warden.get("returns", 0))
	if enemy.warden.get("wet", false):
		_say(main, "濡れた灰は、もう戻らない。")
		return false
	if returns >= RETURNS: return false
	var heap = main.campaign._spawn(ASHES, _cell(main, enemy))
	heap.max_hp = KINDS[ASHES].hp
	heap.hp = heap.max_hp
	heap.warden = {"left": RETURNS_AFTER, "returns": returns + 1}
	heap.exp_reward = enemy.exp_reward # earned only once it is over
	heap.hurt_by_player = enemy.hurt_by_player
	enemy.exp_reward = 0
	_say(main, "%sは灰になって崩れた。%dターンで蘇る。その前に灰を崩そう。" % [enemy.enemy_name, RETURNS_AFTER])
	return true

# It crumbles to nothing.
static func has_no_body(enemy) -> bool: return enemy.enemy_id in BODILESS

# ------------------------------------------------------------------- helpers

static func _around(enemy, main, reach: int) -> Array:
	var at = _cell(main, enemy)
	var cells = []
	for x in range(-reach, reach + 1):
		for y in range(-reach, reach + 1):
			var cell = at + Vector2i(x, y)
			if cell != at and main._is_grid_in_bounds(cell) and main._is_walkable(cell, true) and main._has_line_of_sight(at, cell): cells.append(cell)
	return cells

static func _within_reach(enemy, main):
	var victim = main.turn_manager._get_closest_hostile(enemy)
	return victim if is_instance_valid(victim) and _gap(_cell(main, victim), _cell(main, enemy)) <= 1 else null

static func _sees(enemy, main) -> bool: return main.turn_manager.can_actor_see(enemy, main.player)

static func _wake(enemy, main):
	enemy.noticed_player = true
	enemy.last_known_player_pos = _cell(main, main.player)

static func _remove(enemy):
	enemy.remove_from_group("enemies")
	enemy.remove_from_group("entities")
	enemy.queue_free()

static func _name(main, who) -> String: return "あなた" if who == main.player else str(who.enemy_name) if "enemy_name" in who else "仲間"
static func _is_seen(main, cell: Vector2i) -> bool: return main._is_grid_in_bounds(cell) and main._visible_tiles[cell.x][cell.y]
static func _cell(main, node) -> Vector2i: return main.tile_map.local_to_map(node.position)
static func _gap(a: Vector2i, b: Vector2i) -> int: return maxi(absi(a.x - b.x), absi(a.y - b.y))

static func _say(main, text: String):
	var log_ui = main.get_node_or_null("/root/LogUI") if main else null
	if log_ui: log_ui.add_log(text, COLOR)
