extends Control

# Beside a level-up choice: the skills it brings closer, with the block this
# point would fill lit up.

const SkillPath = preload("res://skills/skill_path.gd")
const PointBar = preload("res://ui/point_bar.gd")
const WIDTH := 352.0
const LINE_H := 20.0
const LINES := 3
const BLOCK := Vector2(6, 11)

var player
var key := ""
var entries: Array = []

func setup(of, parameter: String):
	player = of
	key = parameter
	entries = SkillPath.helped_by(player, key)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(WIDTH, LINE_H * LINES)
	queue_redraw()

func _draw():
	var font = get_theme_font("font", "Label")
	draw_rect(Rect2(-8, 0, 1, size.y), UiPalette.LINE)
	if entries.is_empty():
		draw_string(font, Vector2(14, 16), "これで近づくスキルはない", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiPalette.TEXT_FAINT)
		return
	var goal = SkillPath.goal(player)
	for i in mini(LINES, entries.size()):
		var row = entries[i]
		var base = i * LINE_H + 16
		var aimed = row.id == goal
		if aimed: PointBar.draw_goal(self, Vector2(6, base - 5))
		draw_string(font, Vector2(14, base), row.name, HORIZONTAL_ALIGNMENT_LEFT, 92, 15, UiPalette.TEXT if aimed else UiPalette.TEXT_DIM)
		var hue = PointBar.hue(key)
		PointBar.draw(self, Vector2(112, base - 11), BLOCK, SkillPath.have(player, key), row.need[key], hue, 1)
		var state = "あと%d" % row.levels if row.levels > 0 else "今回で習得"
		draw_string(font, Vector2(WIDTH - 90, base), state + (" ほか%d" % (entries.size() - LINES) if i == LINES - 1 and entries.size() > LINES else ""), HORIZONTAL_ALIGNMENT_LEFT, 90, 15, UiPalette.TEXT if row.levels == 0 else UiPalette.TEXT_DIM)
