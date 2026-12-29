extends Node

const InputManager = preload("res://autoloads/input_manager.gd")
const GridVisualMotion = preload("res://actors/grid_visual_motion.gd")
const SealWardens = preload("res://world/seal_wardens.gd")
const FallenHeroes = preload("res://world/fallen_heroes.gd")
const NamedStars = preload("res://world/named_stars.gd")
const StarGate = preload("res://world/star_gate.gd")

const FINAL_BRANCH = 90
const CORE_FLOOR = 4
const VILLAGE_FLOOR = 6 # the village deep in each dungeon
const REQUIRED_CORES = 3
const DOMAINS = {
	0: {"name": "石の迷宮", "core": "礎星", "effect": "名なし星の最大HP −90"},
	2: {"name": "水の迷宮", "core": "潮星", "effect": "名なし星の予告攻撃ダメージ −3"},
	3: {"name": "森の迷宮", "core": "芽星", "effect": "天底への初回入場でHP・MP全回復"},
	4: {"name": "火山の迷宮", "core": "熾星", "effect": "天底の衛星が1つしか回らない"},
	5: {"name": "結晶の迷宮", "core": "晶星", "effect": "名なし星の防御 −3"}
}

# Each keeper gives its star back by calling it by its name.
const LAST_WORDS = {
	0: "礎の星守は、もう動かなくてよくなった。「……礎星」",
	2: "潮の星守は、最後に思い出した。「……潮星」",
	3: "芽の星守は、枯れた手を開いた。「……芽星」",
	4: "熾の星守は、やっと息をついた。「……熾星」",
	5: "晶の星守は、自分の名のように呼んだ。「……晶星」",
}

var main
var cores: Array[int] = []
var visited_destinations: Dictionary = {} # dungeons entered at least once: str(branch) -> true
var tutorial_complete := false
var guardian_defeated := false
var furnace_quiet := false
var star_name := "" # what the player called the star; "" in saves from before it could be named
var won := false
var going_on := false # the victory is on record, and this world is still being walked
var final_entered := false
var pylons: Array[bool] = [true, true]
var warning_cells: Array[Vector2i] = []
var kills := 0
var elapsed_turns := 0
var heat: RefCounted # the furnace heating up as turns go by (FurnaceHeat)
var wardens: RefCounted # how the keepers of the cores fight (SealWardens)
var guardian: RefCounted # how the furnace's guardian fights (furnace_guardian.gd)
var arts: RefCounted # what the player has set to go off later (delayed_arts.gd)
var lamps: RefCounted # the light of the star lamps, while it lasts (star_lamps.gd)
var heroes: RefCounted # those who fell in earlier journeys (fallen_heroes.gd)
var heat_line: HBoxContainer
var open_sky # the hour of the day and the weather (world/open_sky.gd)
var hordes # the packs that roam the country (world/hordes.gd)
var slumber: RefCounted # lying down to sleep (world/slumber.gd)
var works # what money is for, and where it is found (world/village_works.gd)
var sky_line: HBoxContainer
var record: Dictionary = {}
var ui: CanvasLayer
var objective: Label
var modal: Control
var naming: Control # the page on which the star is given its name
var goal_lines: Control
var sky: CanvasLayer
var _paused_before := false
var world_overlay: Node2D
var victory_saver: Callable
var requests: ResidentRequests
var request_line: HBoxContainer
var _request_line_key = null
const FURNACE = Vector2i(25, 19)
const PYLON_CELLS = [Vector2i(21, 25), Vector2i(29, 25)]

func setup(owner_main):
	main = owner_main
	requests = ResidentRequests.new(main, self)
	heat = preload("res://world/furnace_heat.gd").new(self)
	open_sky = preload("res://world/open_sky.gd").new(self)
	hordes = preload("res://world/hordes.gd").new(self)
	works = preload("res://world/village_works.gd").new(self)
	slumber = preload("res://world/slumber.gd").new(self)
	wardens = SealWardens.new(self)
	guardian = preload("res://world/furnace_guardian.gd").new(self)
	arts = preload("res://world/delayed_arts.gd").new(self)
	lamps = preload("res://world/star_lamps.gd").new(self)
	heroes = FallenHeroes.new(self)
	victory_saver = _save_victory
	ui = CanvasLayer.new()
	ui.layer = 150
	ui.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(ui)
	# Out of the way of every full screen: it would lie across their headings.
	goal_lines = Control.new()
	goal_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(goal_lines)
	var game_ui = main.get_node_or_null("/root/GameUI")
	if game_ui:
		var screens = [game_ui.unified_ui, game_ui.help_ui, game_ui.status_ui, game_ui.skill_menu_ui, game_ui.settings_ui, game_ui.trade_ui, game_ui.workshop_ui, game_ui.pause_menu].filter(func(screen): return screen != null)
		for screen in screens: screen.visibility_changed.connect(_show_goal_lines.bind(goal_lines, screens))
		_show_goal_lines(goal_lines, screens)
	# The goal line, in the HUD's own voice: a small brass heading, the goal
	# itself a little quieter than panel text, and the key apart from it.
	var bar = HBoxContainer.new()
	bar.position = Vector2(300, 22)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_constant_override("separation", 14)
	goal_lines.add_child(bar)
	var heading = Label.new()
	UiPalette.style_heading(heading, "OBJECTIVE", 12)
	heading.custom_minimum_size.x = 84
	bar.add_child(heading)
	objective = Label.new()
	objective.add_theme_font_size_override("font_size", 15)
	objective.add_theme_color_override("font_color", UiPalette.TEXT.lerp(UiPalette.TEXT_DIM, 0.35))
	bar.add_child(objective)
	var hint = Label.new()
	hint.text = "J　星図帳　　%s　メニュー" % InputManager.cancel_key()
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	bar.add_child(hint)
	for label in [heading, objective, hint]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		label.add_theme_constant_override("outline_size", 3)
	# The furnace's heat, always in view: how far it has come and when it rises again.
	heat_line = HBoxContainer.new()
	heat_line.position = Vector2(300, 46)
	heat_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heat_line.add_theme_constant_override("separation", 14)
	goal_lines.add_child(heat_line)
	var heat_heading = Label.new()
	UiPalette.style_heading(heat_heading, "NIGHT", 12)
	heat_heading.custom_minimum_size.x = 84
	heat_line.add_child(heat_heading)
	for size in [15, 13]:
		var part = Label.new()
		part.add_theme_font_size_override("font_size", size)
		part.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
		heat_line.add_child(part)
	for label in heat_line.get_children():
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		label.add_theme_constant_override("outline_size", 3)
	# Beside it the hour, and out on the surface the weather and how far one sees.
	sky_line = HBoxContainer.new()
	sky_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky_line.add_theme_constant_override("separation", 14)
	goal_lines.add_child(sky_line)
	var sky_heading = Label.new()
	UiPalette.style_heading(sky_heading, "SKY", 12)
	sky_line.add_child(sky_heading)
	for size in [15, 13]:
		var part = Label.new()
		part.add_theme_font_size_override("font_size", size)
		part.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
		sky_line.add_child(part)
	for label in sky_line.get_children():
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		label.add_theme_constant_override("outline_size", 3)
	# Favours in hand sit under the goal, quieter still; hidden when there are none.
	request_line = HBoxContainer.new()
	request_line.position = Vector2(300, 70)
	request_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	request_line.add_theme_constant_override("separation", 14)
	request_line.visible = false
	goal_lines.add_child(request_line)
	world_overlay = preload("res://world/campaign_overlay.gd").new()
	world_overlay.campaign = self
	main.add_child(world_overlay)
	var lamp_lights = preload("res://world/lamp_lights.gd").new()
	lamp_lights.campaign = self
	main.add_child(lamp_lights)
	sky = preload("res://world/star_sky.gd").new()
	sky.campaign = self
	add_child(sky)
	set_process_input(true)
	process_mode = Node.PROCESS_MODE_ALWAYS
	refresh_objective()
	_log("旅の目的：5つの迷宮で道しるべの星を3つ見つけ、天底（てんてい）の星に名前をつけて里へ帰る。Jで星図帳。")

func _show_goal_lines(lines: Control, screens: Array):
	lines.visible = not screens.any(func(screen): return is_instance_valid(screen) and screen.visible)
	if sky: sky.refresh()

func serialize() -> Dictionary:
	var saved = {"cores": cores.duplicate(), "visited_destinations": visited_destinations.duplicate(true), "tutorial_complete": tutorial_complete, "guardian_defeated": guardian_defeated,
		"furnace_quiet": furnace_quiet, "star_name": star_name, "won": won, "going_on": going_on, "final_entered": final_entered, "pylons": pylons.duplicate(),
		"warning_cells": warning_cells.duplicate(), "guardian": guardian.pack(),
		"kills": kills, "elapsed_turns": elapsed_turns, "record": record.duplicate(true),
		"requests": requests.serialize(), "arts": arts.pack(), "lamps": lamps.pack(), "heroes": heroes.pack(), "open_sky": open_sky.pack(), "hordes": hordes.pack(), "works": works.pack()}
	saved.merge(heat.pack_turns())
	return saved

func restore(data: Dictionary):
	visited_destinations.clear()
	for key in data.get("visited_destinations", {}):
		if _is_destination(int(key)): visited_destinations[str(int(key))] = true
	cores.clear()
	for value in data.get("cores", []):
		var branch = int(value)
		if DOMAINS.has(branch) and not cores.has(branch): cores.append(branch)
	tutorial_complete = bool(data.get("tutorial_complete", false))
	guardian_defeated = bool(data.get("guardian_defeated", false))
	furnace_quiet = guardian_defeated and bool(data.get("furnace_quiet", false))
	star_name = NamedStars.clean(str(data.get("star_name", ""))) if furnace_quiet else ""
	won = furnace_quiet and bool(data.get("won", false))
	going_on = won and bool(data.get("going_on", false))
	final_entered = bool(data.get("final_entered", false))
	pylons = [true, true]
	var saved_pylons = data.get("pylons", [])
	if saved_pylons is Array and saved_pylons.size() == 2:
		pylons = [bool(saved_pylons[0]), bool(saved_pylons[1])]
	warning_cells.clear()
	for cell in data.get("warning_cells", []):
		if cell is Vector2i and main._is_grid_in_bounds(cell): warning_cells.append(cell)
	guardian.unpack(data.get("guardian", {}))
	kills = maxi(0, int(data.get("kills", 0)))
	elapsed_turns = maxi(0, int(data.get("elapsed_turns", 0)))
	heat.unpack_turns(data, elapsed_turns)
	record = data.get("record", {}).duplicate(true)
	requests.restore(data.get("requests", {}))
	heroes.unpack(data.get("heroes", {}))
	arts.unpack(data.get("arts", []))
	lamps.unpack(data.get("lamps", {}))
	open_sky.unpack(data.get("open_sky", {}))
	hordes.unpack(data.get("hordes", {}))
	works.unpack(data.get("works", {}))
	refresh_objective()

# The journey is over and waits for what comes next: go on here, or set out again.
func is_finished() -> bool: return won and not going_on

func final_unlocked() -> bool: return cores.size() >= REQUIRED_CORES

func in_home() -> bool:
	return main.current_floor == 0 and not main._is_on_world_map and main._world_player_pos == main._starting_village_pos

# What the star is called in this journey, and any words about it said that way.
func star() -> String: return star_name if star_name != "" else NamedStars.NAMELESS

func told(words: String) -> String: return words.replace(NamedStars.NAMELESS, star())

func refresh_objective():
	if is_instance_valid(sky): sky.refresh()
	if not is_instance_valid(objective): return
	var goal = "道しるべの星 %d/3 · 各迷宮4階の星守を探す" % cores.size()
	if final_unlocked(): goal = "道しるべの星 %dつ · 里から天底へ" % cores.size()
	if main._current_branch == FINAL_BRANCH: goal = "衛星を鎮め、戦って名なし星を落ち着かせる · 衛星の隣でEnter"
	if guardian_defeated: goal = "名なし星が北で待っている · 隣でEnterを押して名前をつける"
	if furnace_quiet: goal = ("%sと名づけた" % star_name if star_name != "" else "星に名前がついた") + " · Jから里へ帰還"
	if won: goal = "空に星が戻った · 旅の続き（%d周目へは里の星図帳から）" % (heat.loop + 2) if going_on else "勝利：空に星が戻った · Jで旅の記録"
	objective.text = goal
	refresh_heat()
	if is_instance_valid(world_overlay): world_overlay.queue_redraw()

func refresh_heat():
	if not is_instance_valid(heat_line): return
	heat_line.visible = not heat.is_over()
	var degree: int = heat.degree()
	var now: Label = heat_line.get_child(1)
	var next: Label = heat_line.get_child(2)
	now.text = "夜の深さ %d" % degree
	now.add_theme_color_override("font_color", UiPalette.TEXT_DIM.lerp(heat.FEVER_COLOR, minf(1.0, degree / 5.0)))
	next.text = "これ以上は深まらない" if degree >= heat.HIGHEST else "次まで %d" % heat.turns_to_next()
	refresh_sky()

func refresh_sky():
	if is_instance_valid(sky): sky.dim()
	if not is_instance_valid(sky_line): return
	sky_line.position = Vector2(596 if heat_line.visible else 300, 46)
	sky_line.get_child(1).text = open_sky.hour_text()
	var out_there = open_sky.is_outside()
	sky_line.get_child(2).visible = out_there
	if out_there: sky_line.get_child(2).text = "%s · 視界 %d" % [open_sky.weather_name(), open_sky.sight()]

# Called a few times a second; rebuilds the line only when it reads differently.
func refresh_requests():
	if sky.visible != sky.is_due(): sky.refresh()
	requests.tick()
	var parts = []
	if not is_finished():
		for request in requests.active:
			parts.append([requests.short_title(request), requests.progress_text(request), requests.is_ready(request)])
	if parts == _request_line_key: return
	_request_line_key = parts
	for child in request_line.get_children():
		request_line.remove_child(child)
		child.queue_free()
	request_line.visible = not parts.is_empty()
	var heading = Label.new()
	UiPalette.style_heading(heading, "REQUEST", 12)
	heading.custom_minimum_size.x = 84
	heading.add_theme_color_override("font_color", UiPalette.ACCENT.lerp(UiPalette.TEXT_DIM, 0.5))
	request_line.add_child(heading)
	for part in parts:
		var pair = HBoxContainer.new()
		pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pair.add_theme_constant_override("separation", 6)
		request_line.add_child(pair)
		for text in [[part[0], UiPalette.TEXT_DIM], [part[1], UiPalette.GOOD if part[2] else UiPalette.TEXT]]:
			var label = Label.new()
			label.text = text[0]
			label.add_theme_font_size_override("font_size", 13)
			label.add_theme_color_override("font_color", text[1])
			pair.add_child(label)
	for label in request_line.find_children("*", "Label", true, false):
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		label.add_theme_constant_override("outline_size", 3)

func _input(event):
	if is_instance_valid(naming): return # it has the keys to itself
	if not event is InputEventKey or not event.pressed or event.is_echo(): return
	if is_instance_valid(modal):
		if event.keycode in [KEY_ESCAPE, KEY_J] and not is_finished(): close_journal()
		# Buttons retain arrows/Enter; other game shortcuts are consumed here.
		var is_nav = event.is_action("ui_up") or event.is_action("ui_down")  # arrows and numpad 8/2, NumLock on or off
		if event.keycode not in [KEY_UP, KEY_DOWN, KEY_TAB, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and not is_nav:
			get_viewport().set_input_as_handled()
		return
	if get_tree().paused or not is_instance_valid(main.player) or main.player.hp <= 0: return
	var game_ui = get_node_or_null("/root/GameUI")
	if game_ui and (game_ui.is_visible or game_ui.is_skill_visible or game_ui.is_status_visible or game_ui.help_ui.visible or game_ui.dialog_menu.visible or game_ui.is_trade_visible): return
	if main.target_manager.is_active() or main._is_processing_action: return
	if event.keycode == KEY_J:
		show_journal()
		get_viewport().set_input_as_handled()
	elif event.keycode in [KEY_ENTER, KEY_KP_ENTER] and interact():
		get_viewport().set_input_as_handled()

# One can set out for it from the journal, once one has been there.
static func _is_destination(branch: int) -> bool: return DOMAINS.has(branch) or branch == MapDefinitions.TOWER

# `moved`: false when a game has just begun or been loaded, where the player is
# still where the last warning was given.
func on_area_changed(fresh: bool = false, moved: bool = true):
	if not main._is_on_world_map and main.current_floor > 0 and _is_destination(main._current_branch):
		var key = str(main._current_branch)
		if not visited_destinations.has(key):
			visited_destinations[key] = true
			_log("%sへの道を記録した。これからは里の星図帳（J）から直接来られる。" % MapDefinitions.dungeon_name(main._current_branch))
	if main._current_branch == 10 and main.current_floor >= 3: tutorial_complete = true
	if main._current_branch != FINAL_BRANCH:
		if moved: warning_cells.clear()
	elif fresh:
		_prepare_arena()
	elif moved and not guardian_defeated:
		var boss = _find_enemy("furnace_guardian")
		if boss: guardian.recover(boss)
	if main.current_floor == CORE_FLOOR and cores.has(main._current_branch): StarGate.make_up_for(main)
	elif main.current_floor == CORE_FLOOR and DOMAINS.has(main._current_branch):
		var id = "seal_warden_%d" % main._current_branch
		if not _find_enemy(id):
			var cell = _farthest_reachable_cell()
			_spawn(id, cell)
			_log("この階には%sを守る星守がいる。倒すと、その場所に星の門が開き、迷宮の入口か里へ抜けられる。" % DOMAINS[main._current_branch].core)
	if moved and main.current_floor == VILLAGE_FLOOR and has_way_home(): _log("この村には見上げの里への帰還路がある。星図帳（J）から帰れる。")
	if main._current_branch == FINAL_BRANCH: guardian.dress()
	heroes.arrive(fresh, moved)
	refresh_objective()
	if furnace_quiet and in_home() and not won: finish_victory()

func after_load():
	requests.settle()
	on_area_changed(false, false)
	if is_finished(): show_journal()

func _farthest_reachable_cell() -> Vector2i:
	var start: Vector2i = main.tile_map.local_to_map(main.player.position)
	var best = start
	var distance = 0
	var frontier: Array[Vector2i] = [start]
	var depths = {start: 0}
	var index = 0
	while index < frontier.size():
		var current = frontier[index]
		index += 1
		for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i(-1,-1), Vector2i(1,-1), Vector2i(-1,1), Vector2i(1,1)]:
			var cell: Vector2i = current + direction
			if depths.has(cell) or not main._astar_grid.region.has_point(cell) or not main._astar_grid.can_step(current, cell): continue
			depths[cell] = depths[current] + 1
			frontier.append(cell)
			# Not on the stairs down here either, which can be the farthest from where someone fell in.
			if depths[cell] > distance and not main._has_hostile_on_tile(cell) and main._map_data[cell.x][cell.y] != MapDefinitions.CellType.STAIRS_UP:
				distance = depths[cell]
				best = cell
	return best

func _find_enemy(id: String):
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion() and enemy.enemy_id == id: return enemy
	return null

func _spawn(id: String, cell: Vector2i, shape := Callable()):
	var enemy = load("res://actors/enemy/enemy.tscn").instantiate()
	enemy.apply_definition(EnemyDatabase.get_enemy_def(id))
	if SealWardens.is_one(enemy): SealWardens.prepare(enemy, cores.size())
	if shape.is_valid(): shape.call(enemy)
	heat.warm(enemy, false)
	enemy.position = Vector2(cell) * 32
	enemy.add_to_group("enemies")
	enemy.add_to_group("entities")
	main.add_child(enemy)
	return enemy

func on_enemy_defeated(enemy):
	if enemy.enemy_id == FallenHeroes.ID: heroes.on_defeated(enemy)
	if is_finished() or enemy.enemy_id in [SealWardens.SPROUT, "ash_heap"]: return
	if SealWardens.is_one(enemy): wardens.fallen(enemy)
	kills += 1
	requests.on_enemy_defeated(enemy)
	if enemy.enemy_id.begins_with("seal_warden_"):
		var branch = int(enemy.enemy_id.trim_prefix("seal_warden_"))
		if main.current_floor == CORE_FLOOR and main._current_branch == branch and DOMAINS.has(branch) and not cores.has(branch):
			_log(LAST_WORDS[branch])
			cores.append(branch)
			_log("%sを見つけた。道しるべの星 %d/3。" % [DOMAINS[branch].core, cores.size()])
			StarGate.open(main, main.tile_map.local_to_map(enemy.position))
			_log("星守の倒れた場所に、星の門が開いた。Enterでくぐると、迷宮の入口か見上げの里へ出られる。")
			if final_unlocked(): _log("天底への道が分かった。里の星図帳から出発できる。")
	elif enemy.enemy_id == "furnace_guardian" and main._current_branch == FINAL_BRANCH:
		guardian_defeated = true
		guardian.calm()
		world_overlay.let_star_rest(enemy.position)
		_log("名なし星は、光るのをやめて、こちらを見ている。")
		_log("北で待つ名なし星の隣でEnterを押して、名前をつけよう。")
	refresh_objective()

func _prepare_arena():
	for group in ["enemies", "npcs", "items", "torches"]:
		for node in get_tree().get_nodes_in_group(group):
			if node.is_in_group("allies"): continue
			for membership in ["enemies", "npcs", "entities", "items", "torches", "allies"]:
				if node.is_in_group(membership): node.remove_from_group(membership)
			node.queue_free()
	main._burning_grass.clear()
	main._traps.clear()
	main._hazards.clear()
	main._frozen_tiles.clear()
	main._steam_tiles.clear()
	main._liquid_state.clear()
	for x in range(main.MAP_WIDTH):
		for y in range(main.MAP_HEIGHT):
			main._map_data[x][y] = MapDefinitions.CellType.FLOOR if x >= 16 and x <= 34 and y >= 16 and y <= 35 else MapDefinitions.CellType.WALL
			main._visible_tiles[x][y] = false
			main._explored_tiles[x][y] = false
	# Cover creates routes around the arena; every device stays reachable.
	for cell in [Vector2i(22, 22), Vector2i(28, 22), Vector2i(22, 29), Vector2i(28, 29)]: main._map_data[cell.x][cell.y] = MapDefinitions.CellType.WALL
	main._map_data[25][34] = MapDefinitions.CellType.STAIRS_UP
	main.player.position = Vector2(25, 32) * 32
	var ally_index = 0
	for ally in get_tree().get_nodes_in_group("allies"):
		ally.position = Vector2(23 + ally_index % 5, 33 + ally_index / 5) * 32
		GridVisualMotion.reset(ally)
		ally_index += 1
	main.camera.position = main.player.position
	main.camera.reset_smoothing()
	main._setup_pathfinding()
	main._update_shadow_cell(Vector2i(22, 22))
	if not final_entered:
		if cores.has(4): pylons[0] = false
		if cores.has(3):
			main.player.hp = main.player.max_hp
			main.player.deep_wound = 0
			main.player.mp = main.player.max_mp
			PlayerUi.update_hp(main.player.hp, main.player.max_hp)
			PlayerUi.update_mp(main.player.mp, main.player.max_mp)
	final_entered = true
	guardian.reset()
	if not guardian_defeated:
		var boss = _spawn("furnace_guardian", Vector2i(25, 23))
		if cores.has(0):
			boss.max_hp -= 90
			boss.hp = boss.max_hp
		if cores.has(5): boss.defense = maxi(0, boss.defense - 3)
	main._calculate_fov()
	main._draw_map()
	_log("天底：床の数字は、光が何ターン後に来るか。先まで見て足場を選ぼう。名なし星の光は炎と同じ。炎に強い装備で和らぐ。南の階段から撤退できるが、離れると名なし星の傷は塞がる。")

func act_guardian(enemy) -> bool:
	return main._current_branch == FINAL_BRANCH and not guardian_defeated and guardian.act(enemy)

func interact() -> bool:
	if main._current_branch != FINAL_BRANCH or main.current_floor != 1: return false
	var player_cell: Vector2i = main.tile_map.local_to_map(main.player.position)
	for index in range(PYLON_CELLS.size()):
		if player_cell.distance_to(PYLON_CELLS[index]) <= 1.5 and pylons[index] and not guardian_defeated:
			pylons[index] = false
			_log("衛星を鎮めた。名なし星の護りが薄れ、光も弱まった！")
			refresh_objective()
			main._end_player_turn(-1, "disable_pylon")
			return true
	if player_cell.distance_to(FURNACE) <= 1.5:
		if not guardian_defeated:
			_log("まだ名前は届かない。先に戦って、名なし星を落ち着かせる必要がある。")
		elif furnace_quiet: _log("%sは、静かに光っている。里への帰還路は開いている。Jから帰還しよう。" % NamedStars.plain(star()))
		else: open_naming()
		return true
	return false

# The star is asked what it would like to be called. Leaving the page changes
# nothing, in this world or in its saves.
func open_naming():
	if is_instance_valid(naming) or furnace_quiet or not guardian_defeated: return
	main._cancel_active_auto_movement()
	get_tree().paused = true
	naming = preload("res://ui/star_naming.gd").new()
	naming.left.connect(_close_naming)
	naming.named.connect(name_star)
	ui.add_child(naming)

func _close_naming():
	if is_instance_valid(naming):
		ui.remove_child(naming)
		naming.queue_free()
	naming = null
	get_tree().paused = false

func name_star(chosen: String):
	_close_naming()
	chosen = NamedStars.clean(chosen)
	if chosen == "" or furnace_quiet or not guardian_defeated: return
	star_name = chosen
	furnace_quiet = true
	warning_cells.clear()
	main._burning_grass.clear()
	main._hazards.clear()
	main._draw_map()
	_log("星に「%s」と名前をつけた。里への帰還路が開いた。Jから帰還しよう。" % NamedStars.plain(star_name))
	if main.named_stars.is_open() and not main.named_stars.write_down(star_name): _log("星の名前を、次の旅に残す記録に書き込めませんでした。")
	refresh_objective()
	main._record_journey()

func travel(branch: int):
	if not in_home() or is_finished() or not visited_destinations.has(str(branch)): return
	close_journal()
	main._change_floor(1, branch)

func enter_final():
	if not in_home() or not final_unlocked() or won: return
	close_journal()
	main._change_floor(1, FINAL_BRANCH)

# Whether a way home stands open here: in the village deep in a dungeon, where a
# keeper has fallen, and at the quiet furnace. From anywhere else it takes a
# scroll, or walking.
func has_way_home() -> bool:
	if is_finished() or main._is_on_world_map or main.current_floor <= 0: return false
	if main._current_branch == FINAL_BRANCH: return furnace_quiet
	return main.current_floor == VILLAGE_FLOOR or (main.current_floor == CORE_FLOOR and cores.has(main._current_branch))

func return_home():
	if has_way_home() and main.player.hp > 0 and not main._is_processing_action: go_home("帰還路を抜け、見上げの里へ帰り着いた。")

# Whether the scroll would take the player home now; says why if not.
func may_read_home() -> bool:
	if is_finished() or main._is_on_world_map or main.player.hp <= 0: return false
	if in_home():
		_log("ここが見上げの里だ。巻物は旅先のために取っておこう。")
		return false
	if main._current_branch == FINAL_BRANCH and not furnace_quiet:
		_log("名なし星の光で文字が揺らぎ、読めない。星に名前をつけるまで、ここからは帰れない。")
		return false
	return true

func go_home(message: String):
	close_journal()
	var game_ui = get_node_or_null("/root/GameUI")
	if game_ui and game_ui.is_visible: game_ui.toggle_ui() # the bag the scroll was read from
	main._change_floor(0, 0, true, false, main._starting_village_pos)
	_log(message)
	if furnace_quiet and in_home(): finish_victory()

# Out to the surface, on the stairs that lead into this dungeon.
func go_to_entrance(message: String):
	main._change_floor(0, 0, true, false, main.dungeon_entrance(main._current_branch))
	_log(message)

func finish_victory():
	if won or not furnace_quiet or not in_home() or main.player.hp <= 0: return
	won = true
	main._cancel_active_auto_movement()
	var equipment: Array = []
	for item in main.player.equipment_component.equipment_data.items: equipment.append(item.name)
	var game_state = get_node_or_null("/root/GameState")
	record = {"name": game_state.player_name if game_state else "旅人", "level": main.player.level, "turns": elapsed_turns, "kills": kills, "cores": cores.duplicate(), "equipment": equipment, "skills": main.player.known_skills.duplicate(), "star": star_name}
	_log("夜が明けて、また夜が来た。今度は、星があった。")
	heroes.forget_own()
	refresh_objective()
	if victory_saver.is_valid(): victory_saver.call()
	show_journal()

# After the victory: stay in this world, with its furnace out and its towers and
# dungeons still standing.
func go_on():
	if not is_finished(): return
	going_on = true
	close_journal()
	refresh_objective()
	_log("この空の星は、もう落ちない。旅はまだ続けられる。次の世界へ旅立つ時は、里の星図帳（J）を開こう。")
	main._record_journey()

# Or leave for a new world with all one has learned and gathered.
func set_out_again():
	if not won or not in_home() or main.player.hp <= 0: return
	var saver = get_node_or_null("/root/SaveManager")
	var game_state = get_node_or_null("/root/GameState")
	if not saver or not game_state: return
	going_on = true
	main._record_journey() # this world can still be gone back to
	game_state.next_journey = {"player": saver.player_data(main.player), "loop": heat.loop + 1}
	close_journal()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://world/main.tscn")

# The first moments in that new world.
func begin_again(carried: Dictionary):
	var player = main.player
	var hero: Dictionary = carried.player.duplicate(true)
	# Nobody here knows them, and nothing of the old road still hurts.
	hero.merge({"position_x": player.position.x, "position_y": player.position.y, "status_effects": {}, "skill_cooldowns": {}, "link_state": {}, "scooped": {},
		"turn_counter": 0, "notoriety": 0, "deep_wound": 0, "hunger": hero.get("max_hunger", 100), "drowsiness": 0, "hp": hero.get("max_hp", 10), "mp": hero.get("max_mp", 5)}, true)
	main._deserialize_player(player, hero)
	heat.begin_loop(int(carried.loop))
	tutorial_complete = true
	if PlayerUi:
		PlayerUi.update_hp(player.hp, player.max_hp)
		PlayerUi.update_mp(player.mp, player.max_mp)
		PlayerUi.update_level(player.level)
	player.call_deferred("_show_growth_selection")
	refresh_objective()
	_log("%d周目の旅が始まる。道しるべの星は集め直し。夜の深さはすでに %d、敵は手ごわく、迷宮はどの階も%d階ぶん深い。" % [heat.loop + 1, heat.degree(), heat.DEEPER_BY * heat.loop])

func _save_victory():
	var save_manager = get_node_or_null("/root/SaveManager")
	if save_manager and not save_manager.save_game(main.player, main):
		_log("勝利記録を保存できませんでした。勝利画面の保存ボタンで再試行できます。")

func show_journal():
	if is_instance_valid(modal): return
	main._cancel_active_auto_movement()
	_paused_before = get_tree().paused
	get_tree().paused = true
	modal = Control.new()
	modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(modal)
	var shade = ColorRect.new()
	shade.color = Color(UiPalette.BG, 0.94)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.add_child(shade)
	var center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.add_child(center)
	var scroll = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(minf(680, main.get_viewport_rect().size.x - 40), 0)
	scroll.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	scroll.custom_minimum_size.y = minf(660, main.get_viewport_rect().size.y - 88)
	var frame = PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UiPalette.modal_style(28))
	center.add_child(frame)
	frame.add_child(scroll)
	var column = VBoxContainer.new()
	var initial_focus: Button
	column.custom_minimum_size.x = scroll.custom_minimum_size.x - 30
	column.add_theme_constant_override("separation", 10)
	scroll.add_child(column)
	var eyebrow = Label.new()
	var over = is_finished()
	UiPalette.style_heading(eyebrow, ("VICTORY" if over else "JOURNAL") + ("　%d周目" % (heat.loop + 1) if heat.loop > 0 else ""), 12)
	eyebrow.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	column.add_child(eyebrow)
	_add_text(column, "空に星が戻った" if won else "空に星を取り戻す", 28, UiPalette.TEXT)
	var rule = ColorRect.new()
	rule.color = UiPalette.ACCENT
	rule.custom_minimum_size = Vector2(40, 1)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(rule)
	if not over:
		if won: _add_text(column, ("空に星が戻った。いちばん明るいのが、%sだ。" % star_name if star_name != "" else "名なし星に名前がつき、空に星が戻った。") + "急ぐ旅ではない。残りの迷宮も星図にない塔も、好きなように歩ける。", 16, UiPalette.TEXT_DIM)
		else: _add_text(column, "道しるべの星3つ → 天底 → 名なし星を落ち着かせる → 名前をつけて帰還\n五つの迷宮は、世界地図に入口が一つずつ。道しるべの星は地下4階の星守が持つ。\n攻略先・順序は自由。一度入った迷宮へは、里でこの星図帳から直接行ける。", 16, UiPalette.TEXT_DIM)
		if not in_home(): initial_focus = _add_way_home(column)
		if not heat.is_over(): _add_heat(column)
		if won and in_home(): _add_next_journey(column)
		_add_requests(column)
	else:
		_add_text(column, "夜が明けて、また夜が来た。今度は、星があった。\n里の人々は戸を開けて、いつまでも空を見上げている。" + ("\nいちばん明るいのが、%sだ。" % star_name if star_name != "" else ""), 20)
	for branch in DOMAINS:
		if over: break
		var domain = DOMAINS[branch]
		_add_text(column, "%s %s：%s" % ["★" if cores.has(branch) else "☆", domain.name, domain.core], 18, UiPalette.ACCENT if cores.has(branch) else UiPalette.TEXT)
		if main._dungeon_sites.has(branch):
			_add_text(column, "入口：見上げの里から%s　/　天底での効果：%s" % [main.world_objects._direction_text(main._starting_village_pos, main._dungeon_sites[branch]), told(domain.effect)], 14, UiPalette.TEXT_DIM)
		if in_home():
			var visited = visited_destinations.has(str(branch))
			var caption = "%sへ向かう" % domain.name if visited else "%s：未訪問（まずは歩いて入口へ）" % domain.name
			var travel_button = _add_button(column, caption, travel.bind(branch))
			travel_button.disabled = not visited
			if visited and not initial_focus: initial_focus = travel_button
	if not over: _add_tower(column)
	if not over: _add_fallen(column)
	if not over: _add_named(column)
	if in_home() and not won:
		var button = _add_button(column, "天底へ出発" if final_unlocked() else "天底（道しるべの星あと%dつ）" % (REQUIRED_CORES - cores.size()), enter_final)
		button.disabled = not final_unlocked()
	if not over and not requests.heard.is_empty():
		_add_heading(column, "聞いた話")
		for topic in requests.heard: _add_text(column, "・%s" % told(ResidentLore.note_of(topic)), 15, UiPalette.TEXT_DIM)
	if over:
		var names: Array = []
		for branch in record.get("cores", []):
			if DOMAINS.has(branch): names.append(DOMAINS[branch].core)
		var skill_names: Array = []
		for id in record.get("skills", []): skill_names.append(SkillDatabase.get_skill_by_id(id).get("name", id))
		var called = "名前をつけた星：%s\n" % record.star if str(record.get("star", "")) != "" else ""
		_add_text(column, "%s · Lv.%d\n%s経過 %dターン / 討伐 %d体\n道しるべの星：%s\n装備：%s\nスキル：%s" % [record.get("name", "Hero"), record.get("level", 1), called, record.get("turns", 0), record.get("kills", 0), "、".join(names), "、".join(record.get("equipment", [])), "、".join(skill_names)], 20)
		_add_heading(column, "このあと")
		initial_focus = _add_button(column, "この世界で旅を続ける", go_on)
		_add_text(column, "星は空にあるまま。残りの迷宮も星図にない塔も歩ける。2周目には、あとから里の星図帳（J）でも旅立てる。".replace("2周目", "%d周目" % (heat.loop + 2)), 14, UiPalette.TEXT_DIM)
		_add_next_journey(column, false)
		_add_button(column, "勝利記録を保存", _save_victory)
		_add_button(column, "タイトルへ戻る", _to_title)
	else:
		var close_button = _add_button(column, "閉じる（J / %s）" % InputManager.cancel_key(), close_journal)
		if not initial_focus: initial_focus = close_button
	if initial_focus: initial_focus.grab_focus()

func _add_heading(parent, text: String):
	var label = Label.new()
	UiPalette.style_heading(label, text, 14)
	parent.add_child(label)

# The tower by the wayside.
func _add_tower(column):
	var branch = MapDefinitions.TOWER
	if not main._dungeon_sites.has(branch): return
	_add_heading(column, "寄り道")
	_add_text(column, "%s（登らなくても、星に名前はつけられる）" % MapDefinitions.dungeon_name(branch), 18, UiPalette.TEXT)
	_add_text(column, "入口：見上げの里から%s　/　五階建て。本編に出すか決めかねている試作の魔物が棲む" % main.world_objects._direction_text(main._starting_village_pos, main._dungeon_sites[branch]), 14, UiPalette.TEXT_DIM)
	if not in_home(): return
	var visited = visited_destinations.has(str(branch))
	var button = _add_button(column, "塔へ向かう" if visited else "塔：未訪問（まずは歩いて入口へ）", travel.bind(branch))
	button.disabled = not visited

# Those who set out in earlier journeys, and where they are now.
func _add_fallen(column):
	var lines = heroes.known()
	if lines.is_empty(): return
	_add_heading(column, "帰らなかった測量士たち")
	for line in lines: _add_text(column, "・%s　%s" % line, 15, UiPalette.TEXT_DIM)

# The stars named so far, in this journey and in earlier ones, the latest first.
func _add_named(column):
	var stars = main.named_stars.records()
	if stars.is_empty(): return
	stars.reverse()
	_add_heading(column, "名前をつけた星")
	_add_text(column, "\n".join(stars.map(func(star): return "・%s　%s（Lv.%d・%d周目）　%s" % [star.name, star.by, star.level, star.loop, star.date])), 15, UiPalette.TEXT_DIM)

# A new world for the same hero, and what awaits them there.
func _add_next_journey(column, headed := true):
	if headed: _add_heading(column, "次の旅")
	_add_button(column, "%d周目へ旅立つ" % (heat.loop + 2), set_out_again)
	_add_text(column, "レベル・能力・スキル・装備・持ち物・お金はそのまま、新しい世界の見上げの里へ。道しるべの星は集め直し。夜の深さは %d から始まり、敵はさらにHP +%d%%・攻撃 +%d%%。迷宮はどの階も%d階ぶん深い敵と品が出る。いまの世界は「前の旅の自動記録」に残る。" % [heat.LOOP_DEGREE, roundi(heat.LOOP_HP * (heat.loop + 1) * 100), roundi(heat.LOOP_ATTACK * (heat.loop + 1) * 100), heat.DEEPER_BY * (heat.loop + 1)], 14, UiPalette.TEXT_DIM)

# How to get back to the starting village from here. Returns the button, if any.
func _add_way_home(column) -> Button:
	_add_heading(column, "里へ帰る")
	var button = _add_button(column, "里への帰還路を使う", return_home) if has_way_home() else null
	var scrolls = 0
	for item in main.player.equipment_component.bag_data.items: if item.id == "scroll_return": scrolls += 1
	var lines = ["・帰郷の巻物を読む：どこからでも帰れる（所持 %d）" % scrolls,
		"・星の門をくぐる：星守を倒した場所に開く。見上げの里か、その迷宮の入口へ出られる",
		"・帰還路を使う：地下6階の村、星守を倒した地下4階、星に名前をつけたあとの天底だけにある" + ("" if button else "（ここにはない）"),
		"・歩いて戻る：階段を上り、地上は世界地図（M）で行き先を選んで歩く"]
	_add_text(column, "\n".join(lines), 14, UiPalette.TEXT_DIM)
	return button

# How hot the furnace is, what that brings already and what comes next.
func _add_heat(column):
	_add_heading(column, "夜の深さ")
	var degree: int = heat.degree()
	var line = "いまの深さ %d" % degree
	line += "　これ以上は深まらない" if degree >= heat.HIGHEST else "　次の段階まで %dターン" % heat.turns_to_next()
	_add_text(column, line, 18, UiPalette.TEXT)
	var lines = []
	if heat.loop > 0: lines.append("・%d周目：迷宮の敵は下の数字に加えてHP +%d%%、攻撃 +%d%%、経験値 +%d%%。どの階も%d階ぶん深い敵と品が出る" % [heat.loop + 1, roundi(heat.LOOP_HP * heat.loop * 100), roundi(heat.LOOP_ATTACK * heat.loop * 100), roundi(heat.LOOP_EXP * heat.loop * 100), heat.DEEPER_BY * heat.loop])
	if degree > 0: lines.append("・新しく会う敵のHP +%d%%、攻撃 +%d%%、経験値 +%d%%" % [roundi(heat.HP * degree * 100), roundi(heat.ATTACK * degree * 100), roundi(heat.EXP * degree * 100)])
	lines.append("・近接攻撃は、どれだけ防御を固めても%d%%が貫通し、深手になる（夜の深さ1段階につき+%d%%）" % [roundi((heat.THROUGH_ARMOUR + heat.THROUGH_PER_DEGREE * degree) * 100), roundi(heat.THROUGH_PER_DEGREE * 100)])
	for step in heat.RULES:
		if step <= degree: lines.append("・%s" % heat.RULES[step])
	if heat.RULES.has(degree + 1): lines.append("次の段階：%s" % heat.RULES[degree + 1])
	lines.append("%dターンごとに深まり、星に名前をつけるまで戻らない。地上を歩くあいだは、敵が見えなければ50歩で1ターンと数える。始まりの迷宮と里には届かない。" % heat.STEP)
	_add_text(column, "\n".join(lines), 14, UiPalette.TEXT_DIM)

# Favours in hand, with who to go back to; or where to find some.
func _add_requests(column):
	_add_heading(column, "頼まれごと")
	if requests.active.is_empty():
		_add_text(column, "今は何も引き受けていない。村の住民に話しかける（V）と、困りごとを聞ける。", 15, UiPalette.TEXT_DIM)
	for request in requests.active:
		var ready = requests.is_ready(request)
		_add_text(column, "%s　%s" % [requests.task_text(request), requests.progress_text(request)], 18, UiPalette.GOOD if ready else UiPalette.TEXT)
		var lines = ["依頼主：%s" % requests.giver_text(request)]
		if requests.where_text(request) != "" and not ready: lines.append("場所：%s" % requests.where_text(request))
		lines.append("お礼：%s" % requests.reward_text(request))
		_add_text(column, "\n".join(lines), 14, UiPalette.TEXT_DIM)
	_add_heading(column, "道しるべの星")

func _add_text(parent, text: String, size: int, color: Color = UiPalette.TEXT):
	var label = Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = parent.custom_minimum_size.x
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)

func _add_button(parent, text: String, callback: Callable) -> Button:
	var button = Button.new()
	button.text = text
	button.custom_minimum_size.y = 38
	button.add_theme_font_size_override("font_size", 16)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	UiPalette.style_button(button)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func close_journal():
	if not is_instance_valid(modal): return
	modal.queue_free()
	modal = null
	get_tree().paused = _paused_before

func _to_title():
	close_journal()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://ui/start_menu.tscn")

func _log(message: String):
	var log_ui = get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(message, Color.GOLD)
