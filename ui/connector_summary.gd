extends Control

# The strip under the equipment grid: per colour how many links there are,
# what they give, how far the resonance has come, and whether all four
# colours are linked (harmony). Steady drawing only; nothing blinks.

const ROW_HEIGHT = 19
const FONT_SIZE = 13
const PIP = 7
const PIP_GAP = 3

var counts: Dictionary = {}
var affinity: Dictionary = {}

func _ready():
	mouse_filter = MOUSE_FILTER_PASS
	custom_minimum_size = Vector2(0, ROW_HEIGHT * 5 + 6)

func refresh(p_counts: Dictionary, p_affinity: Dictionary):
	counts = p_counts
	affinity = p_affinity
	tooltip_text = _details()
	queue_redraw()

func _details() -> String:
	var lines = ["接続：同じ色の端子を向かい合わせると成立（虹はどの色とも）"]
	for color in ConnectorRules.COLORS:
		var n = int(counts.get(color, 0))
		var points = int(affinity.get(color, 0))
		var info = ConnectorRules.describe_color(color, n, points)
		var line = "%s（適性%d）%d本：%s" % [ConnectorRules.NAMES[color], points, n, ConnectorRules.format_stats(ConnectorRules.effects({color: n}, affinity))]
		if line.ends_with("："): line += "なし"
		if info.next != "": line += "／" + info.next
		lines.append(line)
	lines.append("レベルアップで上げた色ほど、その色の接続・共鳴・混線が強くなる")
	var harmony = ConnectorRules.format_stats(ConnectorRules.HARMONY)
	lines.append("四色調和（全色1本以上）：%s%s" % [harmony, "（達成）" if ConnectorRules.has_harmony(counts) else ""])
	lines.append("混線（違う色どうし）：数値は伸びないが、変わった星座ができる")
	lines.append("星座：性質の合う装備をつなぐと固有の効果が生まれる（◆の印）")
	return "\n".join(lines)

func _draw():
	var font = get_theme_font("font", "Label")
	var w = size.x
	var dim = UiPalette.TEXT_DIM
	for i in ConnectorRules.COLORS.size():
		var color = ConnectorRules.COLORS[i]
		var n = int(counts.get(color, 0))
		var tint = ItemArt.port_color(color)
		var y = i * ROW_HEIGHT + 3
		var mid = y + ROW_HEIGHT * 0.5
		# Port disc: lit when the colour has any link.
		if n > 0:
			draw_circle(Vector2(7, mid), 5, tint)
			draw_circle(Vector2(7, mid), 1.6, Color(1, 1, 1, 0.75))
		else:
			draw_arc(Vector2(7, mid), 4.5, 0, TAU, 16, Color(tint, 0.7), 1.4, true)
		var base_line = mid + FONT_SIZE * 0.36
		draw_string(font, Vector2(18, base_line), ConnectorRules.NAMES[color], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, tint if n > 0 else Color(tint, 0.6))
		draw_string(font, Vector2(36, base_line), "%d本" % n, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, UiPalette.TEXT if n > 0 else dim)
		var effect = ConnectorRules.format_stats(ConnectorRules.effects({color: n}, affinity))
		var tier = ConnectorRules.resonance_tier(n)
		# Resonance pips at the right: two per tier, with a gap between tiers.
		var pips_width = 4 * (PIP + PIP_GAP) + 4
		var px = w - pips_width
		for p in 4:
			var x = px + p * (PIP + PIP_GAP) + (4 if p >= 2 else 0)
			var r = Rect2(x, mid - PIP * 0.5, PIP, PIP)
			if p < n:
				draw_rect(r, tint)
			else:
				draw_rect(r, Color(tint, 0.45), false, 1.0)
		var mark_x = px - 14
		if tier > 0:
			draw_string(font, Vector2(mark_x, base_line), ConnectorRules.TIER_MARKS[tier], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, UiPalette.ACCENT)
		if effect != "":
			draw_string(font, Vector2(70, base_line), effect, HORIZONTAL_ALIGNMENT_LEFT, mark_x - 74, FONT_SIZE, dim)
	# Harmony: four small discs, lit per colour that has a link.
	var hy = 4 * ROW_HEIGHT + 3
	var hmid = hy + ROW_HEIGHT * 0.5
	var achieved = ConnectorRules.has_harmony(counts)
	draw_line(Vector2(0, hy), Vector2(w, hy), UiPalette.LINE_SOFT)
	for i in ConnectorRules.COLORS.size():
		var color = ConnectorRules.COLORS[i]
		var lit = int(counts.get(color, 0)) > 0
		var c = Vector2(4 + i * 7, hmid)
		if lit: draw_circle(c, 2.6, ItemArt.port_color(color))
		else: draw_arc(c, 2.4, 0, TAU, 10, Color(ItemArt.port_color(color), 0.5), 1.0, true)
	var hbase = hmid + FONT_SIZE * 0.36
	draw_string(font, Vector2(36, hbase), "四色調和", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, UiPalette.ACCENT if achieved else dim)
	draw_string(font, Vector2(98, hbase), ConnectorRules.format_stats(ConnectorRules.HARMONY), HORIZONTAL_ALIGNMENT_LEFT, w - 98, FONT_SIZE, UiPalette.TEXT if achieved else UiPalette.TEXT_FAINT)
