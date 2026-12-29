extends Node2D

const MARKED := Color(0.95, 0.6, 0.25)

# Only currently visible cells participate: previews never map unseen terrain.
var main
var hint: Label
var route := PackedVector2Array()
var marks: Array[Vector2i] = []
var mark_tint := MARKED
var notice: Label
var notice_time := 0.0
var refresh_time := 0.0
var focus_cell = null

func setup(owner_main):
	main = owner_main
	z_index = 90
	hint = _make_label()
	add_child(hint)
	notice = _make_label()
	add_child(notice)

func _make_label() -> Label:
	var label = Label.new()
	# Keep text at its chosen brightness even under CanvasModulate/2D lights.
	var text_material = CanvasItemMaterial.new()
	text_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	label.material = text_material
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 5)
	return label

func show_notice(message: String):
	notice.text = message
	notice.modulate = Color("fff0b3")
	notice_time = 2.8

func known(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < main._visible_tiles.size() and cell.y < main._visible_tiles[cell.x].size() and main._visible_tiles[cell.x][cell.y]

func _process(delta):
	if not is_instance_valid(main.player): return
	notice_time = maxf(0, notice_time - delta)
	notice.visible = notice_time > 0
	notice.position = main.player.position + Vector2(20, -58)
	notice.modulate.a = minf(1, notice_time * 3)
	refresh_time -= delta
	if refresh_time > 0: return
	refresh_time = 0.1
	refresh()

func refresh(target_override = null):
	route.clear()
	marks.clear()
	mark_tint = MARKED
	focus_cell = null
	hint.hide()
	queue_redraw()
	var ui = get_node_or_null("/root/GameUI")
	if main._is_on_world_map or (ui and (ui.is_visible or ui.is_skill_visible or ui.is_status_visible or ui.help_ui.visible or ui.dialog_menu.visible or ui.is_trade_visible)): return
	var tm = main.target_manager
	if tm.is_active():
		if tm.targeting_skill is Dictionary and tm.targeting_skill.get("id", "") == main.TerrainScoop.ID and not tm.targeting_skill.has("throws"):
			marks.assign(main.TerrainScoop.within_reach(main))
		if tm.targeting_skill is Dictionary and tm.targeting_skill.has("lamp"):
			mark_tint = main.campaign.lamps.TINT[tm.targeting_skill.lamp.effects.lamp]
			marks.assign(main.campaign.lamps.outline(tm.targeting_skill.lamp, tm.keyboard_target_grid).filter(known))
		if known(tm.keyboard_target_grid): focus_cell = tm.keyboard_target_grid
		if tm.is_attack_targeting() and tm.aoe_radius > 0:
			for x in range(-tm.aoe_radius, tm.aoe_radius + 1):
				for y in range(-tm.aoe_radius, tm.aoe_radius + 1):
					var cell = tm.keyboard_target_grid + Vector2i(x, y)
					if known(cell): marks.append(cell)
		return
	if main._current_game_state != 0 or main._is_processing_action: return
	var target: Vector2i = main.tile_map.local_to_map(main.get_global_mouse_position()) if target_override == null else target_override
	if not known(target): return
	var start = main.tile_map.local_to_map(main.player.position)
	if target == start: return
	var grid = main._astar_grid_swim if main.player.can_swim else main._astar_grid
	if not grid.region.has_point(start) or not grid.region.has_point(target): return
	# Use exactly the gameplay path, but suppress it if any section is unseen.
	grid.allow_corner_cutting = true # same corner rule as numpad steps
	var cells = grid.get_id_path(start, target)
	grid.allow_corner_cutting = false
	if main.InLava.holds(main, main.player): cells = main.InLava.route(main, target) if main._is_walkable(target, main.player.can_swim) else []
	for cell in cells:
		if not known(cell):
			cells = []
			break
	var text = "視界内で経路を確認できません"
	var warning = false
	if cells.size() > 1:
		for cell in cells:
			route.append(Vector2(cell) * 32 + Vector2(16, 16))
			if main._burning_grass.has(cell) or (main._traps.has(cell) and main._traps[cell].get("is_revealed", false)): warning = true
		text = "可視経路 %d歩" % (cells.size() - 1)
		if warning: text += " · 経路に炎／既知の罠"
		if main._has_hostile_on_tile(target): text += " · 接敵時に攻撃して停止"
	hint.text = text
	hint.modulate = Color("fff0b3") if warning else Color("e0f7ff")
	hint.position = Vector2(target) * 32 + Vector2(24, 24)
	hint.show()

func _draw():
	if route.size() > 1: draw_polyline(route, Color(0.55, 0.78, 0.85, 0.6), 2, true)
	if focus_cell != null:
		draw_rect(Rect2(Vector2(focus_cell) * 32 + Vector2(1, 1), Vector2(30, 30)), Color("edc887"), false, 2)
	for cell in marks:
		draw_rect(Rect2(Vector2(cell) * 32 + Vector2(2, 2), Vector2(28, 28)), Color(mark_tint, 0.22 if mark_tint == MARKED else 0.34))
		draw_rect(Rect2(Vector2(cell) * 32 + Vector2(2, 2), Vector2(28, 28)), Color(mark_tint, 0.65 if mark_tint == MARKED else 0.95), false, 1)
