extends Control

# The skill menu's 覚える page. Above: every skill learnt by growing and what it
# asks for, in blocks. Below: the way to the chosen one, level by level.

const SkillPath = preload("res://skills/skill_path.gd")
const PointBar = preload("res://ui/point_bar.gd")
const SkillDatabase = preload("res://skills/skill_database.gd")

const GROUPS = [["level"], SkillPath.STATS, SkillPath.COLORS]
const GROUP_TITLES = ["", "能力（レベルごとに1つ）", "コネクタの色（レベルごとに1つ）"]
const HEAD := 44.0
const DETAIL := 142.0
const NAME_W := 122.0
const LEVELS_W := 72.0
const SHORT_W := 34.0 # the "+3" after a bar
const GROUP_GAP := 12.0

var player_ref = null
var rows: Array = []
var selected := ""
var goal_button: Button
var _hover := -1

func _ready():
	focus_mode = Control.FOCUS_ALL
	goal_button = Button.new()
	goal_button.focus_mode = Control.FOCUS_NONE
	UiPalette.style_button(goal_button, true)
	goal_button.pressed.connect(toggle_goal)
	add_child(goal_button)
	resized.connect(refresh)
	mouse_exited.connect(_set_hover.bind(-1))

func show_for(player):
	player_ref = player
	selected = ""
	refresh()

func refresh():
	if not player_ref: return
	rows = SkillPath.all(player_ref)
	if not rows.any(func(row): return row.id == selected):
		var goal = SkillPath.goal(player_ref)
		selected = goal if goal != "" else rows[0].id
	var row = selected_row()
	goal_button.visible = not row.learned
	goal_button.text = "目標をやめる (Enter)" if SkillPath.goal(player_ref) == selected else "目標にする (Enter)"
	goal_button.size = Vector2(200, 34)
	goal_button.position = Vector2(size.x - 200, _detail_top() + 6)
	queue_redraw()

func selected_row() -> Dictionary:
	for row in rows:
		if row.id == selected: return row
	return {}

func select(id: String):
	selected = id
	refresh()

func toggle_goal():
	if selected_row().learned: return
	player_ref.skill_goal = "" if SkillPath.goal(player_ref) == selected else selected
	refresh()

# ---------------------------------------------------------------- layout

func _row_height() -> float: return clampf(floorf((size.y - HEAD - DETAIL) / maxi(1, rows.size())), 14.0, 26.0)
func _detail_top() -> float: return HEAD + _row_height() * rows.size() + 10.0
func _row_at(at: Vector2) -> int:
	var index = int(floorf((at.y - HEAD) / _row_height()))
	return index if at.y >= HEAD and index < rows.size() else -1

# Longest bar of each column; every block is as wide as any other, since each
# costs one choice.
func _longest() -> Dictionary:
	var longest = {}
	for row in rows:
		for key in row.need: longest[key] = maxi(longest.get(key, 0), row.need[key])
	return longest

# {key: left edge}, plus the width of a block under "block".
func _columns() -> Dictionary:
	var longest = _longest()
	var blocks = 0
	for key in longest: blocks += longest[key]
	var room = size.x - NAME_W - LEVELS_W - SHORT_W * longest.size() - GROUP_GAP * 2.0
	var block = clampf(floorf(room / blocks), 4.0, 10.0)
	var columns = {"block": block}
	var x = NAME_W + LEVELS_W
	for group in GROUPS:
		for key in group:
			columns[key] = x
			x += longest.get(key, 0) * block + SHORT_W
		x += GROUP_GAP
	return columns

# ---------------------------------------------------------------- drawing

func _text(text: String, at: Vector2, font_size: int, color: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT):
	draw_string(get_theme_font("font", "Label"), at, text, align, width, font_size, color)

func _draw():
	if rows.is_empty(): return
	var columns = _columns()
	_draw_head(columns)
	for i in rows.size(): _draw_row(i, columns)
	_draw_detail()

func _draw_head(columns: Dictionary):
	for i in GROUPS.size():
		var left: float = columns[GROUPS[i][0]]
		var right: float = columns[GROUPS[i + 1][0]] - GROUP_GAP if i + 1 < GROUPS.size() else size.x
		_text(GROUP_TITLES[i], Vector2(left, 14), 13, UiPalette.TEXT_DIM)
		if GROUP_TITLES[i] != "": draw_rect(Rect2(left, 19, right - left - 8, 1), UiPalette.LINE)
	_text("習得まで", Vector2(NAME_W, 38), 14, UiPalette.TEXT_DIM)
	for group in GROUPS:
		for key in group:
			_text("%s %d" % [SkillPath.LABELS[key], SkillPath.have(player_ref, key)], Vector2(columns[key], 38), 16, PointBar.hue(key))

func _draw_row(index: int, columns: Dictionary):
	var row = rows[index]
	var height = _row_height()
	var top = HEAD + index * height
	var letters = mini(16, int(height) - 2) # so that crowded rows do not touch
	var base = top + height * 0.5 + letters * 0.375
	var is_goal = SkillPath.goal(player_ref) == row.id
	if row.id == selected: draw_rect(Rect2(0, top, size.x, height), Color(UiPalette.ACCENT, 0.13))
	elif index == _hover: draw_rect(Rect2(0, top, size.x, height), Color(1, 1, 1, 0.05))
	elif index % 2 == 1: draw_rect(Rect2(0, top, size.x, height), Color(1, 1, 1, 0.014))
	if is_goal: PointBar.draw_goal(self, Vector2(7, top + height * 0.5))
	_text(row.name, Vector2(17, base), letters, UiPalette.TEXT_FAINT if row.learned else (UiPalette.TEXT if row.id == selected or is_goal else Color(UiPalette.TEXT, 0.8)))
	if row.learned:
		_text("習得済", Vector2(NAME_W, base), mini(15, letters), UiPalette.TEXT_FAINT)
	else:
		_text("あと%d" % row.levels, Vector2(NAME_W, base), letters, UiPalette.ACCENT if row.levels <= 3 else UiPalette.TEXT_DIM)
	var block = Vector2(columns.block, minf(12.0, height - 8.0))
	for key in row.need:
		var hue = PointBar.hue(key)
		if row.learned: hue.a = 0.35
		var at = Vector2(columns[key], top + (height - block.y) * 0.5)
		var full = row.need[key] if row.learned else SkillPath.have(player_ref, key)
		PointBar.draw(self, at, block, full, row.need[key], hue)
		if not row.learned and row.missing.has(key):
			_text("+%d" % row.missing[key], Vector2(at.x + row.need[key] * block.x + 3, base), 14, hue)

func _draw_detail():
	var row = selected_row()
	var top = _detail_top()
	draw_rect(Rect2(0, top - 4, size.x, 1), UiPalette.LINE)
	var font = get_theme_font("font", "Label")
	_text(row.name, Vector2(0, top + 26), 22, UiPalette.TEXT)
	var x = font.get_string_size(row.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 18
	var state = "習得済み" if row.learned else "あと%dレベルで覚えられる" % row.levels if row.levels > 0 else "いま選べば覚えられる"
	_text(state, Vector2(x, top + 26), 17, UiPalette.ACCENT)
	x += font.get_string_size(state, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 18
	_text(SkillDatabase.summary(row.id), Vector2(x, top + 26), 15, UiPalette.TEXT_DIM, maxf(10.0, size.x - x - 210))
	if not row.learned: _draw_steps(row, top + 44)

# One column a level: what to pick at each, up to the one the skill comes with.
func _draw_steps(row: Dictionary, top: float):
	var steps = SkillPath.steps(player_ref, row.id)
	if steps.is_empty(): return
	var left = 70.0
	var width = clampf(floorf((size.x - left - 60) / steps.size()), 22.0, 44.0)
	var shown = mini(steps.size(), int((size.x - left - 60) / width))
	for line in [["レベル", 14], ["能力", 36], ["色", 60]]: _text(line[0], Vector2(0, top + line[1]), 15, UiPalette.TEXT_DIM)
	for i in shown:
		var x = left + i * width
		_text(str(steps[i].level), Vector2(x, top + 14), 15, UiPalette.TEXT_DIM, width - 4, HORIZONTAL_ALIGNMENT_CENTER)
		_draw_pick(steps[i].stat, Rect2(x, top + 21, width - 4, 20))
		_draw_pick(steps[i].color, Rect2(x, top + 45, width - 4, 20))
	var end = left + shown * width + 4
	if shown < steps.size(): _text("… Lv%d" % steps.back().level, Vector2(end, top + 48), 15, UiPalette.TEXT_DIM)
	else:
		PointBar.draw_goal(self, Vector2(end + 8, top + 43), 6)
		_text("習得", Vector2(end + 20, top + 48), 15, UiPalette.ACCENT)
	var note = "" if steps.all(func(step): return step.stat != "" and step.color != "") else "□ は好きなものを選べる。"
	var others = SkillPath.on_the_way(player_ref, row.id)
	if not others.is_empty(): note = "途中で覚える：%s　" % "・".join(others.map(func(o): return "%s(Lv%d)" % [o.name, o.level])) + note
	_text(note, Vector2(0, top + 88), 15, UiPalette.TEXT_DIM, size.x)

func _draw_pick(pick, box: Rect2):
	if pick == null: return
	if pick == "":
		draw_rect(box.grow(-0.5), UiPalette.LINE, false, 1.0)
		return
	var hue = PointBar.hue(pick)
	draw_rect(box, Color(hue, 0.3))
	draw_rect(box.grow(-0.5), hue, false, 1.0)
	_text(SkillPath.LABELS[pick].left(1), Vector2(box.position.x, box.position.y + 16), 15, UiPalette.TEXT, box.size.x, HORIZONTAL_ALIGNMENT_CENTER)

# ---------------------------------------------------------------- input

func _set_hover(index: int):
	if index == _hover: return
	_hover = index
	queue_redraw()

func _gui_input(event: InputEvent):
	if rows.is_empty(): return
	if event is InputEventMouseMotion:
		_set_hover(_row_at(event.position))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var index = _row_at(event.position)
		if index >= 0:
			select(rows[index].id)
			if event.double_click: toggle_goal()
	elif event.is_action_pressed("ui_down", true): _move(1)
	elif event.is_action_pressed("ui_up", true): _move(-1)
	elif event.is_action_pressed("ui_accept"): toggle_goal()
	else: return
	accept_event()

func _move(by: int):
	var index = rows.find(selected_row())
	select(rows[posmod(index + by, rows.size())].id)
