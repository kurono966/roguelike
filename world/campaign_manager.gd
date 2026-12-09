extends Node

const GridVisualMotion = preload("res://actors/grid_visual_motion.gd")

const FINAL_BRANCH = 90
const CORE_FLOOR = 4
const REQUIRED_CORES = 3
const DOMAINS = {
	0: {"name": "石の迷宮", "core": "礎の核", "effect": "守護者の最大HP −15"},
	2: {"name": "水の迷宮", "core": "潮の核", "effect": "炉の予告攻撃ダメージ −2"},
	3: {"name": "森の迷宮", "core": "芽の核", "effect": "最終迷宮への初回入場でHP・MP全回復"},
	4: {"name": "火山の迷宮", "core": "熾の核", "effect": "炉の増幅装置を1基停止した状態で開始"},
	5: {"name": "結晶の迷宮", "core": "晶の核", "effect": "守護者の防御 −3"}
}

var main
var cores: Array[int] = []
var visited_destinations: Dictionary = {}
var tutorial_complete := false
var guardian_defeated := false
var furnace_quiet := false
var won := false
var final_entered := false
var pylons: Array[bool] = [true, true]
var warning_cells: Array[Vector2i] = []
var boss_cooldown := 1
var kills := 0
var elapsed_turns := 0
var record: Dictionary = {}
var ui: CanvasLayer
var objective: Label
var modal: Control
var _paused_before := false
var world_overlay: Node2D
var victory_saver: Callable
const FURNACE = Vector2i(25, 19)
const PYLON_CELLS = [Vector2i(21, 25), Vector2i(29, 25)]

func setup(owner_main):
	main = owner_main
	victory_saver = _save_victory
	ui = CanvasLayer.new()
	ui.layer = 150
	ui.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(ui)
	objective = Label.new()
	objective.position = Vector2(300, 16)
	objective.custom_minimum_size.x = maxf(240, main.get_viewport_rect().size.x - 320)
	objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objective.add_theme_font_size_override("font_size", 17)
	objective.add_theme_color_override("font_color", Color(0.84, 0.8, 0.72))
	objective.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	objective.add_theme_constant_override("outline_size", 4)
	ui.add_child(objective)
	world_overlay = preload("res://world/campaign_overlay.gd").new()
	world_overlay.campaign = self
	main.add_child(world_overlay)
	set_process_input(true)
	process_mode = Node.PROCESS_MODE_ALWAYS
	refresh_objective()
	_log("冒険の目的：5つの迷宮から封印核を3個集め、深層の炉を鎮めて里へ帰還する。Jで冒険手帳。")

func serialize() -> Dictionary:
	return {"cores": cores.duplicate(), "visited_destinations": visited_destinations.duplicate(true), "tutorial_complete": tutorial_complete, "guardian_defeated": guardian_defeated,
		"furnace_quiet": furnace_quiet, "won": won, "final_entered": final_entered, "pylons": pylons.duplicate(),
		"warning_cells": warning_cells.duplicate(), "boss_cooldown": boss_cooldown,
		"kills": kills, "elapsed_turns": elapsed_turns, "record": record.duplicate(true)}

func restore(data: Dictionary):
	visited_destinations.clear()
	for key in data.get("visited_destinations", {}):
		var branch = int(key)
		var destination = data.visited_destinations[key]
		if DOMAINS.has(branch) and destination is Dictionary and destination.get("world_pos") is Vector2i and int(destination.get("floor", 0)) > 0:
			visited_destinations[str(branch)] = destination.duplicate(true)
	cores.clear()
	for value in data.get("cores", []):
		var branch = int(value)
		if DOMAINS.has(branch) and not cores.has(branch): cores.append(branch)
	tutorial_complete = bool(data.get("tutorial_complete", false))
	guardian_defeated = bool(data.get("guardian_defeated", false))
	furnace_quiet = guardian_defeated and bool(data.get("furnace_quiet", false))
	won = furnace_quiet and bool(data.get("won", false))
	final_entered = bool(data.get("final_entered", false))
	pylons = [true, true]
	var saved_pylons = data.get("pylons", [])
	if saved_pylons is Array and saved_pylons.size() == 2:
		pylons = [bool(saved_pylons[0]), bool(saved_pylons[1])]
	warning_cells.clear()
	for cell in data.get("warning_cells", []):
		if cell is Vector2i and main._is_grid_in_bounds(cell): warning_cells.append(cell)
	boss_cooldown = maxi(0, int(data.get("boss_cooldown", 1)))
	kills = maxi(0, int(data.get("kills", 0)))
	elapsed_turns = maxi(0, int(data.get("elapsed_turns", 0)))
	record = data.get("record", {}).duplicate(true)
	refresh_objective()

func final_unlocked() -> bool: return cores.size() >= REQUIRED_CORES

func in_home() -> bool:
	return main.current_floor == 0 and not main._is_on_world_map and main._world_player_pos == main._starting_village_pos

func refresh_objective():
	if not is_instance_valid(objective): return
	var goal = "封印核 %d/3 · 各迷宮4階の守護者を探す" % cores.size()
	if final_unlocked(): goal = "封印核 %d個 · 里から深層の炉へ" % cores.size()
	if main._current_branch == FINAL_BRANCH: goal = "装置を止め、炉の守護者を倒す · 装置／炉の隣でEnter"
	if guardian_defeated: goal = "守護者撃破 · 炉の隣でEnterを押して鎮める"
	if furnace_quiet: goal = "炉は鎮まった · Jから里へ帰還"
	if won: goal = "勝利：里の灯が戻った · Jで冒険の記録"
	objective.text = goal + "　[J 冒険手帳]"
	if is_instance_valid(world_overlay): world_overlay.queue_redraw()

func _input(event):
	if not event is InputEventKey or not event.pressed or event.is_echo(): return
	if is_instance_valid(modal):
		if event.keycode in [KEY_ESCAPE, KEY_J] and not won: close_journal()
		# Buttons retain arrows/Enter; other game shortcuts are consumed here.
		var is_nav = event.is_action("ui_up") or event.is_action("ui_down")  # arrows and numpad 8/2, NumLock on or off
		if event.keycode not in [KEY_UP, KEY_DOWN, KEY_TAB, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and not is_nav:
			get_viewport().set_input_as_handled()
		return
	if get_tree().paused or not is_instance_valid(main.player) or main.player.hp <= 0: return
	var game_ui = get_node_or_null("/root/GameUI")
	if game_ui and (game_ui.is_visible or game_ui.is_skill_visible or game_ui.is_status_visible or game_ui.help_ui.visible or game_ui.dialog_menu.visible): return
	if main.target_manager.is_active() or main._is_processing_action: return
	if event.keycode == KEY_J:
		show_journal()
		get_viewport().set_input_as_handled()
	elif event.keycode in [KEY_ENTER, KEY_KP_ENTER] and interact():
		get_viewport().set_input_as_handled()

func on_area_changed(fresh: bool = false):
	if not main._is_on_world_map and main.current_floor > 0 and DOMAINS.has(main._current_branch):
		var key = str(main._current_branch)
		if not visited_destinations.has(key):
			visited_destinations[key] = {"world_pos": main._world_player_pos, "floor": main.current_floor}
			_log("%sへの道を記録した。里から訪問済みの入口へ再訪できる。" % DOMAINS[main._current_branch].name)
	if main._current_branch == 10 and main.current_floor >= 3: tutorial_complete = true
	if main._current_branch != FINAL_BRANCH:
		warning_cells.clear()
	elif fresh:
		_prepare_arena()
	if main.current_floor == CORE_FLOOR and DOMAINS.has(main._current_branch) and not cores.has(main._current_branch):
		var id = "seal_warden_%d" % main._current_branch
		if not _find_enemy(id):
			var cell = _farthest_reachable_cell()
			_spawn(id, cell)
			_log("この階には%sを守る守護者がいる。倒すと里への帰還路が開く。" % DOMAINS[main._current_branch].core)
	refresh_objective()
	if furnace_quiet and in_home() and not won: finish_victory()

func after_load():
	on_area_changed(false)
	if won: show_journal()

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
			if depths[cell] > distance and not main._has_hostile_on_tile(cell):
				distance = depths[cell]
				best = cell
	return best

func _find_enemy(id: String):
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion() and enemy.enemy_id == id: return enemy
	return null

func _spawn(id: String, cell: Vector2i):
	var enemy = load("res://actors/enemy/enemy.tscn").instantiate()
	enemy.apply_definition(EnemyDatabase.get_enemy_def(id))
	enemy.position = Vector2(cell) * 32
	enemy.add_to_group("enemies")
	enemy.add_to_group("entities")
	main.add_child(enemy)
	return enemy

func on_enemy_defeated(enemy):
	if won: return
	kills += 1
	if enemy.enemy_id.begins_with("seal_warden_"):
		var branch = int(enemy.enemy_id.trim_prefix("seal_warden_"))
		if main.current_floor == CORE_FLOOR and main._current_branch == branch and DOMAINS.has(branch) and not cores.has(branch):
			cores.append(branch)
			_log("%sを獲得！ 封印核 %d/3。Jから里へ帰還できる。" % [DOMAINS[branch].core, cores.size()])
			if final_unlocked(): _log("深層の炉への道が開いた。里の冒険手帳から出発できる！")
	elif enemy.enemy_id == "furnace_guardian" and main._current_branch == FINAL_BRANCH:
		guardian_defeated = true
		warning_cells.clear()
		_log("炉の守護者を倒した。北の炉（◎）の隣でEnterを押して鎮めよう。")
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
			main.player.mp = main.player.max_mp
			PlayerUi.update_hp(main.player.hp, main.player.max_hp)
			PlayerUi.update_mp(main.player.mp, main.player.max_mp)
	final_entered = true
	warning_cells.clear()
	if not guardian_defeated:
		var boss = _spawn("furnace_guardian", Vector2i(25, 23))
		if cores.has(0):
			boss.max_hp -= 15
			boss.hp = boss.max_hp
		if cores.has(5): boss.defense = maxi(0, boss.defense - 3)
	main._calculate_fov()
	main._draw_map()
	_log("深層の炉：赤い予告マスから退避しよう。増幅装置（◇）は隣でEnterを押すと停止できる。南の階段から撤退可能。")

func act_guardian(enemy) -> bool:
	if main._current_branch != FINAL_BRANCH or guardian_defeated: return false
	if not warning_cells.is_empty():
		var hit_cells = warning_cells.duplicate()
		warning_cells.clear()
		var damage = maxi(1, 4 + 2 * int(pylons[0]) + 2 * int(pylons[1]) - (2 if cores.has(2) else 0))
		for actor in get_tree().get_nodes_in_group("entities"):
			if not is_instance_valid(actor) or actor.is_queued_for_deletion() or actor == enemy or not actor.has_method("take_damage"): continue
			if hit_cells.has(main.tile_map.local_to_map(actor.position)):
				actor.take_damage(damage, enemy, ["fire"])
		_log("炉の熱波が予告された場所を焼いた！")
		boss_cooldown = 1
		refresh_objective()
		return true
	if boss_cooldown > 0:
		boss_cooldown -= 1
		return false
	var start: Vector2i = main.tile_map.local_to_map(enemy.position)
	var target: Vector2i = main.tile_map.local_to_map(main.player.position)
	if start.distance_to(target) > 8 or not main._has_line_of_sight(start, target): return false
	# A five-cell strip always leaves an ordinary one-step escape perpendicular to it.
	var strip = Vector2i.RIGHT if absi(target.y - start.y) >= absi(target.x - start.x) else Vector2i.DOWN
	for offset in range(-2, 3):
		var cell: Vector2i = target + strip * offset
		if main._is_grid_in_bounds(cell) and main._is_walkable(cell, true): warning_cells.append(cell)
	_log("炉の守護者が熱波を溜めている！ 次の敵行動で赤いマスに攻撃。")
	main._cancel_active_auto_movement()
	refresh_objective()
	return true

func interact() -> bool:
	if main._current_branch != FINAL_BRANCH or main.current_floor != 1: return false
	var player_cell: Vector2i = main.tile_map.local_to_map(main.player.position)
	for index in range(PYLON_CELLS.size()):
		if player_cell.distance_to(PYLON_CELLS[index]) <= 1.5 and pylons[index] and not furnace_quiet:
			pylons[index] = false
			_log("増幅装置を停止した。炉の熱波が弱まった！")
			refresh_objective()
			main._end_player_turn(-1, "disable_pylon")
			return true
	if player_cell.distance_to(FURNACE) <= 1.5:
		if not guardian_defeated:
			_log("守護者が炉を守っている。先に倒す必要がある。")
		else:
			furnace_quiet = true
			warning_cells.clear()
			main._cancel_active_auto_movement()
			main._burning_grass.clear()
			main._hazards.clear()
			main._draw_map()
			_log("深層の炉は静まり、里への帰還路が開いた。Jから帰還しよう。")
			refresh_objective()
		return true
	return false

func travel(branch: int):
	if not in_home() or won or not visited_destinations.has(str(branch)): return
	var destination = visited_destinations[str(branch)]
	close_journal()
	main._change_floor(int(destination.floor), branch, false, false, destination.world_pos)

func enter_final():
	if not in_home() or not final_unlocked() or won: return
	close_journal()
	main._change_floor(1, FINAL_BRANCH)

func return_home():
	if won: return
	var can_return = (main.current_floor >= CORE_FLOOR and cores.has(main._current_branch)) or (main._current_branch == FINAL_BRANCH and furnace_quiet)
	if not can_return or main.player.hp <= 0 or main._is_processing_action: return
	close_journal()
	main._change_floor(0, 0, true, false, main._starting_village_pos)
	if furnace_quiet and in_home(): finish_victory()

func finish_victory():
	if won or not furnace_quiet or not in_home() or main.player.hp <= 0: return
	won = true
	main._cancel_active_auto_movement()
	var equipment: Array = []
	for item in main.player.equipment_component.equipment_data.items: equipment.append(item.name)
	var game_state = get_node_or_null("/root/GameState")
	record = {"name": game_state.player_name if game_state else "Hero", "level": main.player.level, "turns": elapsed_turns, "kills": kills, "cores": cores.duplicate(), "equipment": equipment, "skills": main.player.known_skills.duplicate()}
	_log("里の灯が戻った。人々はあなたの帰還を迎えた。冒険達成！")
	refresh_objective()
	if victory_saver.is_valid(): victory_saver.call()
	show_journal()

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
	scroll.custom_minimum_size.y = minf(660, main.get_viewport_rect().size.y - 48)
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
	UiPalette.style_heading(eyebrow, "JOURNAL" if not won else "VICTORY", 12)
	eyebrow.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	column.add_child(eyebrow)
	_add_text(column, "里の灯を取り戻す" if not won else "里の灯が戻った", 28, UiPalette.TEXT)
	var rule = ColorRect.new()
	rule.color = UiPalette.ACCENT
	rule.custom_minimum_size = Vector2(40, 1)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(rule)
	if not won:
		_add_text(column, "封印核3個 → 深層の炉 → 守護者撃破 → 炉を鎮めて帰還\n封印核は各迷宮4階の守護者から獲得。攻略先・順序は自由。\n初回は地上の洞窟入口や迷宮内の色付き階段を探そう。\n一度到達した入口だけ、里から再訪できる。", 16, UiPalette.TEXT_DIM)
	else:
		_add_text(column, "深層の炉は静まり、里に灯が戻った。\n帰還を迎える人々の声が、長い冒険の終わりを告げる。", 20)
	for branch in DOMAINS:
		if won: break
		var domain = DOMAINS[branch]
		_add_text(column, "%s %s：%s" % ["✓" if cores.has(branch) else "○", domain.name, domain.core], 18, UiPalette.ACCENT if cores.has(branch) else UiPalette.TEXT)
		_add_text(column, "最終攻略の効果：%s" % domain.effect, 14, UiPalette.TEXT_DIM)
		if in_home() and not won:
			var visited = visited_destinations.has(str(branch))
			var caption = "%sの記録した入口へ再訪" % domain.name if visited else "%s：未訪問（現地の入口から探索）" % domain.name
			var travel_button = _add_button(column, caption, travel.bind(branch))
			travel_button.disabled = not visited
			if visited and not initial_focus: initial_focus = travel_button
	if in_home() and not won:
		var button = _add_button(column, "深層の炉へ出発" if final_unlocked() else "深層の炉（封印核あと%d個）" % (REQUIRED_CORES - cores.size()), enter_final)
		button.disabled = not final_unlocked()
	if not in_home() and not won and ((cores.has(main._current_branch) and main.current_floor >= CORE_FLOOR) or (main._current_branch == FINAL_BRANCH and furnace_quiet)):
		initial_focus = _add_button(column, "里への帰還路を使う", return_home)
	if won:
		var names: Array = []
		for branch in record.get("cores", []):
			if DOMAINS.has(branch): names.append(DOMAINS[branch].core)
		var skill_names: Array = []
		for id in record.get("skills", []): skill_names.append(SkillDatabase.get_skill_by_id(id).get("name", id))
		_add_text(column, "%s · Lv.%d\n経過 %dターン / 討伐 %d体\n封印核：%s\n装備：%s\nスキル：%s" % [record.get("name", "Hero"), record.get("level", 1), record.get("turns", 0), record.get("kills", 0), "、".join(names), "、".join(record.get("equipment", [])), "、".join(skill_names)], 20)
		_add_button(column, "勝利記録を保存", _save_victory)
		initial_focus = _add_button(column, "タイトルへ戻る", _to_title)
	else:
		var close_button = _add_button(column, "閉じる（J / Esc）", close_journal)
		if not initial_focus: initial_focus = close_button
	if initial_focus: initial_focus.grab_focus()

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
