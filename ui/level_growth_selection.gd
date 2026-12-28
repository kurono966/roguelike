extends CanvasLayer

const SkillPath = preload("res://skills/skill_path.gd")
const GrowthHint = preload("res://ui/growth_hint.gd")

var player
var title: Label
var summary: Label
var buttons: Array[Button] = []
var choices: VBoxContainer
var hint: Label
var content: CenterContainer
var shade: ColorRect
var _previous_paused = false
var _owns_pause = false

func _ready():
	layer = 125 # Above the HUD layer (GameUI = 120) while this modal pauses play.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_previous_paused = get_tree().paused
	_owns_pause = true
	get_tree().paused = true
	shade = ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = UiPalette.DIM
	add_child(shade)
	content = CenterContainer.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(content)
	var panel = PanelContainer.new()
	panel.theme = load("res://ui/themes/main_theme.tres")
	panel.add_theme_stylebox_override("panel", UiPalette.modal_style(8))
	content.add_child(panel)
	var margin = MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	panel.add_child(margin)
	var column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	title = Label.new()
	title.add_theme_color_override("font_color", UiPalette.ACCENT)
	title.add_theme_font_size_override("font_size", 22)
	column.add_child(title)
	summary = Label.new()
	summary.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	column.add_child(summary)
	choices = VBoxContainer.new()
	choices.add_theme_constant_override("separation", 8)
	column.add_child(choices)
	hint = Label.new()
	hint.add_theme_color_override("font_color", UiPalette.TEXT_FAINT)
	hint.add_theme_font_size_override("font_size", 14)
	column.add_child(hint)
	refresh()

func refresh():
	if not player.has_pending_growth_choices():
		close()
		return
	# Keep the modal/input lock active while hiding choices until audio ends.
	if player.is_level_up_sound_playing():
		shade.color.a = 0.2
		content.hide()
		return
	shade.color.a = UiPalette.DIM.a
	content.show()
	var color_turn = player.is_connector_growth_turn()
	var remaining_levels = maxi(player.pending_growth_choices, player.pending_connector_choices)
	title.text = "LEVEL UP — Lv.%d：%s" % [player.level - remaining_levels + 1, "コネクタの色を選択" if color_turn else "能力を選択"]
	summary.text = "力 %d / 技 %d / 知力 %d　最大HP %d / 最大MP %d\n赤 %d / 青 %d / 黄 %d / 紫 %d\n毎レベル、能力1つ＋色1つを選択（残り%dレベル）" % [player.strength, player.dexterity, player.intelligence, player.max_hp, player.max_mp, player.get_connector_affinity("red"), player.get_connector_affinity("blue"), player.get_connector_affinity("yellow"), player.get_connector_affinity("purple"), remaining_levels]
	for child in choices.get_children():
		choices.remove_child(child)
		child.queue_free()
	buttons.clear()
	var goal = SkillPath.goal(player)
	if goal != "":
		var lack = SkillPath.missing(player, goal)
		var parts = lack.keys().filter(func(key): return key != "level").map(func(key): return "%s+%d" % [SkillPath.LABELS[key], lack[key]])
		summary.text += "\n目標：%s　%s" % [SkillDatabase.get_skill_by_id(goal).name, "残り %s" % "・".join(parts) if not parts.is_empty() else "あとはレベルだけ"]
	var options = player.get_growth_options()
	var aimed: Button = null
	for index in range(options.size()):
		var option = options[index]
		var button = Button.new()
		button.text = "%d. %s — %s" % [index + 1, option.label, option.detail]
		if not color_turn:
			var current = int(player.get(option.key))
			button.text += "  [%d → %d]" % [current, current + 1]
			var stats = player._get_equipment_stats()
			if option.key == "strength":
				var hp_gain = int((player.strength + stats.strength + 1) / 3) - int((player.strength + stats.strength) / 3)
				button.text += " 最大HP %d → %d" % [player.max_hp, player.max_hp + hp_gain]
			elif option.key == "intelligence":
				button.text += " 最大MP %d → %d" % [player.max_mp, player.max_mp + 2]
		button.custom_minimum_size = Vector2(560 + GrowthHint.WIDTH, 70)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if color_turn:
			button.text += "  [%d → %d]" % [player.get_connector_affinity(option.key), player.get_connector_affinity(option.key) + 1]
			button.text += "\n今の装備で：" + growth_effect(player, str(option.key))
			var palette = UiPalette.CONNECTOR
			button.add_theme_color_override("font_color", palette[option.key])
			button.add_theme_color_override("font_focus_color", palette[option.key])
			button.tooltip_text = "習得に関わるスキル（レベル・能力の条件も必要）\n" + player.get_skill_color_requirements_text(str(option.key))
		button.pressed.connect(_choose.bind(str(option.key)))
		choices.add_child(button)
		buttons.append(button)
		if _add_growth_hint(button, str(option.key)): aimed = button
	hint.text = "1～%dキー、または↑↓とEnterで選択。選択中はゲームが停止します。" % options.size()
	hint.text += "\n右は近づくスキル：白いマスが今回増える分、「あと」は習得までのレベル数。"
	hint.text += "◆ が目標です。" if goal != "" else "K の「覚える」で目標を決めると ◆ が付きます。"
	(aimed if aimed else buttons.front()).grab_focus()

# What one more point in the colour does with the equipment worn right now:
# "赤1本 攻撃+4→+5／流れ打ち 威力+4→威力+5".
static func growth_effect(of, color: String) -> String:
	var gear = of.equipment_component
	var now: Dictionary = gear.get_connector_affinities()
	var then = now.duplicate()
	then[color] += 1
	var count = int(gear.get_connector_bonus().get(color, 0))
	var parts = []
	if count > 0:
		parts.append("%s%d本 %s" % [ConnectorRules.NAMES[color], count, ConnectorRules.describe_growth(ConnectorRules.effects({color: count}, now), ConnectorRules.effects({color: count}, then))])
	else:
		parts.append("%sの接続なし（1本つなぐと%s）" % [ConnectorRules.NAMES[color], ConnectorRules.format_stats(ConnectorRules.effects({color: 1}, then))])
	for id in gear.get_link_reaction_ids():
		var entry = LinkReactions.info(id)
		if not entry.has("growth") or not color in [entry.a, entry.b]: continue
		parts.append("%s %s" % [entry.name, LinkReactions.growth_now(id, LinkReactions.crossing_points(id, then))])
	return "／".join(parts)

# Shows on the button which skills the choice brings closer; true if the goal needs it.
func _add_growth_hint(button: Button, key: String) -> bool:
	var stat = SkillPath.STAT_NAMES.find_key(key)
	var parameter = stat if stat else key
	for state in ["normal", "hover", "pressed"]:
		var box = button.get_theme_stylebox(state).duplicate()
		box.content_margin_right = GrowthHint.WIDTH + 12
		button.add_theme_stylebox_override(state, box)
	var chart = GrowthHint.new()
	button.add_child(chart)
	chart.setup(player, parameter)
	var half = chart.custom_minimum_size.y * 0.5
	for side in [[SIDE_RIGHT, 1.0, -6], [SIDE_LEFT, 1.0, -GrowthHint.WIDTH - 6], [SIDE_BOTTOM, 0.5, half], [SIDE_TOP, 0.5, -half]]:
		chart.set_anchor_and_offset(side[0], side[1], side[2])
	var goal = SkillPath.goal(player)
	return goal != "" and SkillPath.missing(player, goal).has(parameter)

func _choose(key: String):
	if not _owns_pause or player.is_level_up_sound_playing(): return
	if player.is_connector_growth_turn():
		player.choose_connector_growth(key)
	else:
		player.choose_level_growth(key)

func _unhandled_key_input(event: InputEvent):
	if not event is InputEventKey or not event.pressed or event.is_echo(): return
	if player.is_level_up_sound_playing():
		get_viewport().set_input_as_handled()
		return
	var options = player.get_growth_options()
	if event.keycode >= KEY_1 and event.keycode < KEY_1 + options.size():
		_choose(str(options[event.keycode - KEY_1].key))
	get_viewport().set_input_as_handled()

func _input(_event: InputEvent):
	if player.is_level_up_sound_playing():
		get_viewport().set_input_as_handled()

func close():
	_release_pause()
	if is_instance_valid(player): player._growth_selection = null
	queue_free()

func _release_pause():
	if _owns_pause and is_inside_tree():
		_owns_pause = false
		get_tree().paused = _previous_paused

func _exit_tree():
	_release_pause()
