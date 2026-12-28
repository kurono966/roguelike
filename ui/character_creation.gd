extends Control

@onready var stats_label = $Panel/VBoxContainer/StatsLabel
@onready var class_container = $Panel/VBoxContainer/ClassContainer
@onready var detailed_container = $Panel/VBoxContainer/DetailedContainer
@onready var name_edit = $Panel/VBoxContainer/DetailedContainer/NameEdit
@onready var swim_check = $Panel/VBoxContainer/DetailedContainer/SwimCheck
@onready var growth_option = $Panel/VBoxContainer/DetailedContainer/GrowthOption
@onready var skill_option = $Panel/VBoxContainer/DetailedContainer/SkillOption
@onready var str_value_label = $Panel/VBoxContainer/DetailedContainer/StatGrid/StrValue
@onready var dex_value_label = $Panel/VBoxContainer/DetailedContainer/StatGrid/DexValue
@onready var int_value_label = $Panel/VBoxContainer/DetailedContainer/StatGrid/IntValue
@onready var hp_value_label = $Panel/VBoxContainer/DetailedContainer/StatGrid/HpValue

const CUSTOM_MIN_STAT = 1
const CUSTOM_MAX_STAT = 6
const CUSTOM_STARTING_POINTS = 6

var is_detailed_mode: bool = false
var _leaving := false
var custom_str: int = 2
var custom_dex: int = 2
var custom_int: int = 2
var custom_hp_bonus: int = 1
var _look_preview: TextureRect
var _look_button: Button
var growth_ids: Array[String] = ["balanced", "power", "agility", "magic", "survival"]
var skill_ids: Array[String] = ["", "heal", "blank_shot", "fireball", "teleport", "freeze"]

func _ready():
	UiPalette.push_hud_hidden(get_tree())
	_apply_style()
	var gs = get_node_or_null("/root/GameState")
	is_detailed_mode = gs.detailed_character_creation if gs else false
	growth_option.hide()
	$Panel/VBoxContainer/DetailedContainer/GrowthLabel.hide()
	class_container.visible = not is_detailed_mode
	detailed_container.visible = is_detailed_mode
	
	if gs:
		if is_detailed_mode:
			name_edit.text = gs.player_name
			_setup_detail_options()
			_apply_custom_character()
		else:
			gs.set_class_stats(0)  # Default to Balanced
	_update_ui()
	if is_detailed_mode:
		name_edit.grab_focus()
	else:
		$Panel/VBoxContainer/ClassContainer/BtnBalanced.grab_focus()

func _on_class_selected(class_id: int):
	var gs = get_node("/root/GameState")
	if gs:
		gs.set_class_stats(class_id)
		_update_ui()
	else:
		printerr("GameState autoload not found!")

func _update_ui():
	var gs = get_node_or_null("/root/GameState")
	if not gs: return
	
	if is_detailed_mode:
		var remaining = _get_remaining_points()
		_update_detail_value_labels()
		var txt_custom = "[center][color=#8f8a82]自由に作る[/color]\n\n"
		txt_custom += "残りポイント: %d\n\n" % remaining
		txt_custom += "力: %d\n" % custom_str
		txt_custom += "技: %d\n" % custom_dex
		txt_custom += "知力: %d\n" % custom_int
		txt_custom += "HP補正: %d\n" % custom_hp_bonus
		txt_custom += "最大HP: %d\n" % (10 + custom_hp_bonus + int(custom_str / 3))
		txt_custom += "最大MP: %d\n" % (5 + custom_int * 2)
		if swim_check.button_pressed:
			txt_custom += "[color=#8fa3b8]能力: 泳ぎ[/color]\n"
		txt_custom += "\n成長: レベルアップごとに選ぶ\n"
		txt_custom += "スキル: %s\n" % _get_selected_skill_label()
		txt_custom += "\n%s" % _get_build_summary()
		txt_custom += "[/center]"
		stats_label.text = txt_custom
		return
	
	var txt = "[center][color=#8f8a82]%s の素質[/color]\n\n" % gs.CLASS_NAMES.get(gs.player_class, "見習い測量士")
	txt += "力: %d\n" % gs.initial_str
	txt += "技: %d\n" % gs.initial_dex
	txt += "知力: %d\n" % gs.initial_int
	
	if gs.initial_hp_bonus > 0:
		txt += "HP補正: +%d\n" % gs.initial_hp_bonus
	elif gs.initial_hp_bonus < 0:
		txt += "HP補正: %d\n" % gs.initial_hp_bonus
	else:
		txt += "HP補正: 0\n"
		
	if gs.initial_can_swim:
		txt += "[color=#8fa3b8]能力: 泳ぎ[/color]\n"
		
	if gs.player_class == 0:
		txt += "[color=#8fa3b8]特性: 適応力（敵が視界内にいる時、異なる行動でMP+1）[/color]\n"
	if gs.player_class == 2: # Rogue
		txt += "[color=#8cab8c]能力: 草眼[/color]\n"
	
	if gs.player_class == 3: # Mage
		txt += "[color=#c2a37a]特性: 炎耐性 (炎ダメージ半減)[/color]\n"
	elif gs.player_class == 1: # Warrior
		txt += "[color=#c2a37a]特性: 闘争本能 (隣接敵1体につき攻撃+40%、最大+120%)[/color]\n"
		
	if gs.player_class == 99:
		txt += "[color=#a58fb0]特別: 全スキルと最大能力[/color]\n"
		
	txt += "[/center]"
	stats_label.text = txt

func _get_spent_points() -> int:
	return (custom_str - CUSTOM_MIN_STAT) + (custom_dex - CUSTOM_MIN_STAT) + (custom_int - CUSTOM_MIN_STAT) + max(0, custom_hp_bonus)

func _get_remaining_points() -> int:
	var swim_cost = 1 if swim_check and swim_check.button_pressed else 0
	return CUSTOM_STARTING_POINTS - _get_spent_points() - swim_cost

func _can_increase_stat(stat_name: String) -> bool:
	if _get_remaining_points() <= 0:
		return false
	match stat_name:
		"str":
			return custom_str < CUSTOM_MAX_STAT
		"dex":
			return custom_dex < CUSTOM_MAX_STAT
		"int":
			return custom_int < CUSTOM_MAX_STAT
		"hp":
			return custom_hp_bonus < CUSTOM_MAX_STAT
	return false

func _on_adjust_stat(stat_name: String, amount: int):
	if amount > 0 and not _can_increase_stat(stat_name):
		return
	match stat_name:
		"str":
			custom_str = clamp(custom_str + amount, CUSTOM_MIN_STAT, CUSTOM_MAX_STAT)
		"dex":
			custom_dex = clamp(custom_dex + amount, CUSTOM_MIN_STAT, CUSTOM_MAX_STAT)
		"int":
			custom_int = clamp(custom_int + amount, CUSTOM_MIN_STAT, CUSTOM_MAX_STAT)
		"hp":
			custom_hp_bonus = clamp(custom_hp_bonus + amount, 0, CUSTOM_MAX_STAT)
	_apply_custom_character()
	_update_ui()

func _on_swim_toggled(button_pressed: bool):
	if button_pressed and _get_remaining_points() < 0:
		swim_check.button_pressed = false
		return
	_apply_custom_character()
	_update_ui()

func _on_name_changed(_new_text: String):
	_apply_custom_character()

func _setup_detail_options():
	if growth_option.item_count == 0:
		growth_option.add_item("均等に伸びる")
		growth_option.add_item("力が伸びる")
		growth_option.add_item("技が伸びる")
		growth_option.add_item("知力が伸びる")
		growth_option.add_item("体力が伸びる")
	if skill_option.item_count == 0:
		skill_option.add_item("なし")
		skill_option.add_item("癒やしの光")
		skill_option.add_item("空砲")
		skill_option.add_item("火炎球")
		skill_option.add_item("瞬間移動")
		skill_option.add_item("氷結")

func _update_detail_value_labels():
	str_value_label.text = str(custom_str)
	dex_value_label.text = str(custom_dex)
	int_value_label.text = str(custom_int)
	hp_value_label.text = str(custom_hp_bonus)

func _get_selected_growth_id() -> String:
	return growth_ids[growth_option.selected] if growth_option and growth_option.selected >= 0 else "balanced"

func _get_selected_skill_id() -> String:
	return skill_ids[skill_option.selected] if skill_option and skill_option.selected >= 0 else ""

func _get_selected_growth_label() -> String:
	return growth_option.get_item_text(growth_option.selected) if growth_option and growth_option.selected >= 0 else "均等に伸びる"

func _get_selected_skill_label() -> String:
	return skill_option.get_item_text(skill_option.selected) if skill_option and skill_option.selected >= 0 else "なし"

func _get_build_summary() -> String:
	if custom_str >= custom_dex and custom_str >= custom_int:
		return "傾向: 近接の打撃と頑丈な装備。"
	if custom_dex >= custom_str and custom_dex >= custom_int:
		return "傾向: 命中と会心、身軽な立ち回り。"
	return "傾向: MPとスキルの威力。"

func _on_growth_selected(_index: int):
	_apply_custom_character()
	_update_ui()

func _on_skill_selected(_index: int):
	_apply_custom_character()
	_update_ui()

func _apply_custom_character():
	var gs = get_node_or_null("/root/GameState")
	if gs:
		gs.set_custom_character(
			name_edit.text if name_edit else "旅人",
			custom_str,
			custom_dex,
			custom_int,
			custom_hp_bonus,
			swim_check.button_pressed if swim_check else false,
			_get_selected_skill_id(),
			_get_selected_growth_id()
		)

func _on_start_button_pressed():
	if _leaving:
		return
	_leaving = true
	if is_detailed_mode:
		_apply_custom_character()
	var saver = get_node_or_null("/root/SaveManager")
	if saver: saver.begin_journey()
	# Transition to the main game after a short fade.
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "modulate:a", 0.0, 0.3)
	tw.tween_callback(func():
		if get_tree():
			get_tree().change_scene_to_file("res://world/main.tscn"))

func _exit_tree():
	UiPalette.pop_hud_hidden(get_tree())

func _apply_style():
	var bg := StyleBoxFlat.new()
	bg.bg_color = UiPalette.BG
	$Panel.add_theme_stylebox_override("panel", bg)

	var title: Label = $Panel/VBoxContainer/Title
	title.text = "測量士になる前"
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", UiPalette.TEXT)
	var eyebrow := Label.new()
	UiPalette.style_heading(eyebrow, "CHARACTER", 12)
	eyebrow.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.get_parent().add_child(eyebrow)
	title.get_parent().move_child(eyebrow, title.get_index())
	var rule := ColorRect.new()
	rule.color = UiPalette.ACCENT
	rule.custom_minimum_size = Vector2(40, 1)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	title.get_parent().add_child(rule)
	title.get_parent().move_child(rule, title.get_index() + 1)

	# Class picker: toggle buttons sharing one group so the choice stays marked.
	var group := ButtonGroup.new()
	class_container.add_theme_constant_override("separation", 6)
	for b in class_container.get_children():
		if b is Button:
			b.toggle_mode = true
			b.button_group = group
			b.custom_minimum_size = Vector2(84, 36)
	# The debug class is a developer's tool; an exported game does not offer it.
	var debug_button = class_container.get_node_or_null("BtnDebug")
	if debug_button and not OS.is_debug_build():
		debug_button.hide()
	$Panel/VBoxContainer/ClassContainer/BtnBalanced.button_pressed = true

	stats_label.add_theme_color_override("default_color", UiPalette.TEXT)
	stats_label.add_theme_constant_override("line_separation", 4)

	var start: Button = $Panel/VBoxContainer/StartButton
	start.text = "迷宮へ"
	start.custom_minimum_size = Vector2(240, 52)
	start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	start.add_theme_font_size_override("font_size", 22)
	var start_normal := UiPalette.panel_style(0, true)
	start_normal.border_color = Color(UiPalette.ACCENT, 0.55)
	var start_hover := UiPalette.panel_style(0, true)
	start_hover.border_color = UiPalette.ACCENT
	start_hover.bg_color = Color(0.13, 0.12, 0.105, 0.97)
	start.add_theme_stylebox_override("normal", start_normal)
	start.add_theme_stylebox_override("hover", start_hover)
	start.add_theme_stylebox_override("pressed", start_hover)
	start.add_theme_stylebox_override("focus", start_hover)
	start.add_theme_color_override("font_color", UiPalette.ACCENT)
	start.add_theme_color_override("font_hover_color", UiPalette.TEXT)
	start.add_theme_color_override("font_focus_color", UiPalette.TEXT)

	_build_appearance_row(start)

	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.5)

# 見た目（ドット絵）の確認と編集。描いた絵は user:// に保存され、全キャラクターで共通。
func _build_appearance_row(start: Button):
	var row := HBoxContainer.new()
	row.name = "AppearanceRow"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	var frame := PanelContainer.new()
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.02, 0.02, 0.025)
	bg.border_color = UiPalette.LINE_SOFT
	bg.set_border_width_all(1)
	bg.set_content_margin_all(4)
	frame.add_theme_stylebox_override("panel", bg)
	_look_preview = TextureRect.new()
	_look_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_look_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_look_preview.custom_minimum_size = Vector2(48, 48)
	frame.add_child(_look_preview)
	row.add_child(frame)
	_look_button = Button.new()
	_look_button.text = "見た目を描く"
	_look_button.custom_minimum_size = Vector2(160, 40)
	_look_button.pressed.connect(_open_appearance_editor)
	row.add_child(_look_button)
	start.get_parent().add_child(row)
	start.get_parent().move_child(row, start.get_index())
	_refresh_look_preview()

func _refresh_look_preview():
	var tex := PlayerAppearance.load_texture()
	if tex == null:
		tex = AsciiArtGenerator.create_ascii_sprite("@", Color(1.0, 0.95, 0.70), true)
	_look_preview.texture = tex
	_look_button.text = "見た目を描き直す" if PlayerAppearance.has_custom() else "見た目を描く"

func _open_appearance_editor():
	var editor := PixelSpriteEditor.new()
	editor.closed.connect(func(_saved):
		_refresh_look_preview()
		_look_button.grab_focus())
	add_child(editor)
