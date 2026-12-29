extends PanelContainer

# The column beside the grids: what the chosen item is, and what putting it on
# (or taking it off) would change in the end. One look instead of remembering
# the numbers, moving things about and moving them back.

const InputManager = preload("res://autoloads/input_manager.gd")
const WIDTH = 260
const ROW_WIDTH = 218.0 # what fits on an indented line of it
const HINTS = "E / ダブルクリック　装備・外す\n1～3　上の番号のとおりに装備\nM　持って動かす　　R　回す\nShift＋矢印　装備をまとめてずらす\nT　鞄の中を整える\nEnter / 右クリック　メニュー\n重ねて置くと入れ替わる"
const CARRY_HINTS = "矢印　動かす（端から隣の枠へ）\nR　回す\nEnter / M　置く\nShift＋矢印　装備をまとめてずらす\n%s　やめる"

var title_label: Label
var body: RichTextLabel
var hint_label: Label
# The choices on show, for the number keys: [{label, plan, changes}].
var options: Array = []

func _init():
	name = "ComparePanel"
	custom_minimum_size = Vector2(WIDTH, 0)
	add_theme_stylebox_override("panel", UiPalette.modal_style(14))
	var column = VBoxContainer.new()
	add_child(column)
	title_label = Label.new()
	UiPalette.style_heading(title_label, "COMPARE")
	column.add_child(title_label)
	body = RichTextLabel.new()
	body.bbcode_enabled = true
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_color_override("default_color", UiPalette.TEXT)
	body.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(body)
	hint_label = Label.new()
	hint_label.add_theme_font_size_override("font_size", 12)
	hint_label.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	column.add_child(hint_label)
	show_hints(false)

func show_hints(carrying: bool):
	hint_label.text = CARRY_HINTS % InputManager.cancel_key() if carrying else HINTS

# While something is in hand: what letting go of it here would do.
func show_placement(plan: Dictionary):
	options = []
	var lines = ["[font_size=17]%s[/font_size]" % plan.item.name, _dim("ここに置くと"), ""]
	if not plan.ok: lines.append(_tinted(plan.reason, UiPalette.BAD))
	else:
		lines.append_array(GearSwap.displaced_lines(plan))
		lines.append(_changes_text(plan.get("changes", [])))
	body.text = "\n".join(lines)

func show_item(player, item: BaseItem, source_view, equipped: bool):
	options = []
	if item == null or player == null or player.equipment_component == null:
		body.text = _dim("品を選ぶと、装備したときの変化をここに並べます。")
		return
	var lines = ["[font_size=17]%s[/font_size]" % item.name]
	if not item.is_equippable():
		lines.append(_dim("使う品"))
		if item.charge_text() != "": lines.append("残り　" + item.charge_text())
		if item.restore_text() != "": lines.append(_tinted("回復　" + item.restore_text(), UiPalette.GOOD))
		if item.description != "": lines.append(item.description)
		body.text = "\n".join(lines)
		return
	lines.append(_dim("%s%s" % [GearSwap.KIND_NAMES[GearSwap.kind(item)], "・装備中" if equipped else ""]))
	lines.append_array(GearSwap.facts(item))
	lines.append("")
	var gear = player.equipment_component
	if equipped:
		var plan = GearSwap.take_off(item, gear.equipment_data, gear.bag_data)
		if plan.ok:
			var before = GearSwap.measure(player, gear.equipment_data, gear.bag_data)
			options = [{"label": "外す", "plan": plan, "changes": GearSwap.changes(before, GearSwap.outcome(player, plan), GearSwap._known(player))}]
		else: lines.append(_tinted(plan.reason, UiPalette.BAD))
	else:
		var from = source_view.grid_data
		options = GearSwap.options(player, item, from, null if source_view.is_floor_view else from)
		if options.is_empty(): lines.append(_tinted("装備できる場所がない", UiPalette.BAD))
	for i in options.size():
		lines.append("[color=#%s]%d[/color]　%s" % [UiPalette.ACCENT.to_html(false), i + 1, options[i].label])
		lines.append(_changes_text(options[i].changes))
	body.text = "\n".join(lines)

func _changes_text(changes: Array) -> String:
	if changes.is_empty(): return "[indent]%s[/indent]" % _dim("変化なし")
	# Lines end between the changes, never inside one.
	var font = body.get_theme_font("normal_font")
	var font_size = body.get_theme_font_size("normal_font_size")
	var rows = [[]]
	var used = 0.0
	for change in changes:
		var now = "→" + change.now if change.now != "" else ""
		var wide = font.get_string_size(change.text + now + "  ", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if used > 0.0 and used + wide > ROW_WIDTH:
			rows.append([])
			used = 0.0
		used += wide
		var tint = UiPalette.TEXT if change.good == null else (UiPalette.GOOD if change.good else UiPalette.BAD)
		rows[-1].append(_tinted(change.text, tint) + (_dim(now) if now != "" else ""))
	return "[indent]%s[/indent]" % "\n".join(rows.map(func(row): return "  ".join(row)))

static func _tinted(text: String, tint: Color) -> String: return "[color=#%s]%s[/color]" % [tint.to_html(false), text]
static func _dim(text: String) -> String: return _tinted(text, UiPalette.TEXT_DIM)
