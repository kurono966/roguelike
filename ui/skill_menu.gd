extends Control

signal skill_selected(skill_id: String)

@onready var skill_list = $Panel/HBoxContainer/SkillListContainer/SkillList
@onready var description_label = $Panel/HBoxContainer/DescriptionContainer/DescriptionLabel
@onready var use_button = $Panel/HBoxContainer/DescriptionContainer/UseButton
@onready var mp_label = $Panel/HBoxContainer/DescriptionContainer/MPLabel
@onready var cd_label = $Panel/HBoxContainer/DescriptionContainer/CDLabel

const SkillDatabase = preload("res://skills/skill_database.gd")
const TerrainScoop = preload("res://world/terrain_scoop.gd")
const GrowthView = preload("res://ui/skill_growth_view.gd")

enum Page { USE, LEARN }
const PAGE_NAMES = ["使う", "覚える"]
const OBJECTIVE_H := 50.0 # the campaign's objective line at the top of the screen
var page := Page.USE
var growth_view: Control
var _tabs: Array[Button] = []

var selected_skill_id: String = ""
var player_ref = null

# ドラッグ状態
var _drag_start_pos: Vector2 = Vector2.ZERO
var _is_dragging: bool = false
var _drag_threshold: float = 8.0  # ドラッグと判定する最小移動距離

func _ready():
	visible = false
	_apply_style()
	use_button.pressed.connect(_on_use_button_pressed)
	skill_list.item_selected.connect(_on_skill_selected)
	visibility_changed.connect(_on_visibility_changed)
	
	# スキルリストのGUI入力を処理してドラッグを検出
	skill_list.gui_input.connect(_on_skill_list_gui_input)
	_add_pages()
	get_viewport().size_changed.connect(_fit_panel)

func _add_pages():
	growth_view = GrowthView.new()
	$Panel.add_child(growth_view)
	growth_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	growth_view.offset_left = 26
	growth_view.offset_top = 52
	growth_view.offset_right = -26
	growth_view.offset_bottom = -12
	for i in PAGE_NAMES.size():
		var tab := Button.new()
		tab.text = PAGE_NAMES[i]
		tab.focus_mode = Control.FOCUS_NONE
		tab.size = Vector2(110, 32)
		tab.position = Vector2(120 + i * 118, 14)
		tab.pressed.connect(show_page.bind(i))
		$Panel.add_child(tab)
		_tabs.append(tab)
	var hint := Label.new()
	hint.text = "Tab か ←→ で切り替え"
	hint.position = Vector2(120 + PAGE_NAMES.size() * 118 + 6, 18)
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", UiPalette.TEXT_FAINT)
	$Panel.add_child(hint)
	show_page(page)

func show_page(which: int):
	page = which as Page
	$Panel/HBoxContainer.visible = page == Page.USE
	growth_view.visible = page == Page.LEARN
	for i in _tabs.size(): UiPalette.style_button(_tabs[i], i == page)
	_fit_panel()
	if not visible: return
	if page == Page.LEARN:
		growth_view.show_for(player_ref)
		growth_view.grab_focus()
	else:
		skill_list.grab_focus()

func _fit_panel():
	var view = get_viewport_rect().size
	var wanted = Vector2(750, 450)
	# The learning page takes what there is, below the objective line.
	if page == Page.LEARN: wanted = Vector2(clampf(view.x - 40, 480, 1160), clampf(view.y - OBJECTIVE_H - 10, 360, 700))
	var top = maxf(OBJECTIVE_H, (view.y - wanted.y) * 0.5) - view.y * 0.5
	$Panel.offset_left = -wanted.x * 0.5
	$Panel.offset_right = wanted.x * 0.5
	$Panel.offset_top = top
	$Panel.offset_bottom = top + wanted.y

func _input(event):
	if not visible or not event is InputEventKey or not event.pressed: return
	if event.keycode == KEY_TAB or event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		show_page((page + 1) % PAGE_NAMES.size())
		get_viewport().set_input_as_handled()

func _apply_style():
	var dim := ColorRect.new()
	dim.color = UiPalette.DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	move_child(dim, 0)
	$Panel.add_theme_stylebox_override("panel", UiPalette.modal_style())
	var title: Label = $Panel/Label
	UiPalette.style_heading(title, "SKILLS")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.offset_left = 30
	mp_label.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	use_button.text = "使う"
	use_button.custom_minimum_size = Vector2(0, 44)
	UiPalette.style_button(use_button, true)
	$Panel/HBoxContainer.add_theme_constant_override("separation", 28)


func _on_visibility_changed():
	if visible:
		if player_ref:
			_refresh_skill_list()
		# フォーカスをスキルリストに設定
		if skill_list.item_count > 0:
			skill_list.grab_focus()
			skill_list.select(0)
			_on_skill_selected(0)
		show_page(page)

func initialize(player):
	player_ref = player
	_refresh_skill_list()
	show_page(page)

func _refresh_skill_list():
	skill_list.clear()
	description_label.text = "スキルを選択してください。"
	use_button.disabled = true
	mp_label.text = ""
	cd_label.text = ""
	selected_skill_id = ""
	
	if not player_ref: return
	
	if "known_skills" in player_ref:
		for skill_id in player_ref.known_skills:
			var skill = TerrainScoop.stage(player_ref, SkillDatabase.get_skill_by_id(skill_id))
			if skill.is_empty(): continue
			
			var index = skill_list.add_item(skill.name)
			skill_list.set_item_metadata(index, skill_id)
			
			# Check logic for enabling/disabling visually?
			# Maybe change color if not enough MP
			if LinkEffects.blood_price(player_ref, skill.mp_cost, skill.get("hp_cost", 0)) < 0:
				skill_list.set_item_custom_fg_color(index, UiPalette.BAD)
			
			# Check cooldown
			if "skill_cooldowns" in player_ref and player_ref.skill_cooldowns.has(skill_id):
				skill_list.set_item_text(index, skill.name + " (CD)")
				skill_list.set_item_custom_fg_color(index, UiPalette.TEXT_FAINT)

func _on_skill_selected(index: int):
	selected_skill_id = skill_list.get_item_metadata(index)
	var skill = TerrainScoop.stage(player_ref, SkillDatabase.get_skill_by_id(selected_skill_id))
	
	var txt = "[b]%s[/b]\n\n" % skill.name
	
	if skill.get("is_magic", false):
		txt += "[color=cyan][魔法][/color]\n"
	
	txt += "%s\n\n" % skill.description
	
	txt += "消費MP: %d\n" % skill.mp_cost
	txt += "タイプ: %s\n" % skill.type
	
	if player_ref:
		if skill.get("damage", 0.0) > 0.0:
			if skill.get("is_magic", false):
				var dmg = int(skill.damage) + preload("res://world/spell_focus.gd").power(player_ref, skill)
				txt += "威力: %d [color=cyan](知力・レベル込)[/color]\n" % dmg
			else:
				var pct = int(skill.damage * 100)
				txt += "威力: %d%% (通常攻撃力基準)\n" % pct
			
		if skill.get("heal_amount", 0) > 0:
			var heal = skill.heal_amount
			if skill.get("is_magic", false):
				heal += player_ref.intelligence
				txt += "回復量: %d [color=cyan](知力補正込)[/color]\n" % heal
			else:
				txt += "回復量: %d\n" % heal
	else:
		if skill.get("damage", 0.0) > 0.0:
			if skill.get("is_magic", false):
				txt += "威力: %d\n" % int(skill.damage)
			else:
				var pct = int(skill.damage * 100)
				txt += "威力: %d%%\n" % pct
		if skill.get("heal_amount", 0) > 0:
			txt += "回復量: %d\n" % skill.heal_amount
	
	if skill.get("range", 0) > 0:
			txt += "射程: %d\n" % skill.range
	
	# ドラッグ操作の説明を追記
	txt += "\n[color=gray][右下のショートカットへドラッグして、好きなキーに置ける][/color]"
		
	description_label.text = UiPalette.mute_bbcode(txt)
	
	# Check usability
	var can_use = true
	var status_msg = ""
	
	var blood = LinkEffects.blood_price(player_ref, skill.mp_cost, skill.get("hp_cost", 0))
	if blood < 0:
		can_use = false
		status_msg += "[color=red]MPが足りません[/color]\n"
	elif blood > 0:
		status_msg += "[color=orange]血の触媒: 不足分をHP%dで補う[/color]\n" % blood
	
	if "skill_cooldowns" in player_ref and player_ref.skill_cooldowns.has(selected_skill_id):
		can_use = false
		var turns = player_ref.skill_cooldowns[selected_skill_id]
		status_msg += "[color=gray]クールダウン中 (あと%dターン)[/color]\n" % turns

	if skill.type == "passive":
		can_use = false
		status_msg += "[color=gray]使わなくても、いつも働いている[/color]\n"

	if skill.get("requires_water", false):
		var on_water: bool = player_ref.get("is_on_water") == true
		if not on_water:
			can_use = false
			status_msg += "[color=cyan]水中でのみ使用可能[/color]\n"
		
	cd_label.text = UiPalette.mute_bbcode(status_msg)
	use_button.disabled = !can_use

func _on_use_button_pressed():
	if selected_skill_id != "" and player_ref:
		hide()
		skill_selected.emit(selected_skill_id)
		if player_ref.has_method("use_skill"):
			player_ref.use_skill(selected_skill_id)

# ---- ドラッグ開始ハンドリング ----

func _on_skill_list_gui_input(event: InputEvent):
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				# ドラッグ開始候補位置を記録
				_drag_start_pos = event.global_position
				_is_dragging = false
			else:
				# マウスを離した
				_is_dragging = false
	
	elif event is InputEventMouseMotion:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not _is_dragging:
			# ドラッグ閾値を超えたらドラッグ開始
			var dist = event.global_position.distance_to(_drag_start_pos)
			if dist >= _drag_threshold and selected_skill_id != "":
				_is_dragging = true
				_begin_drag_to_skill_bar()

func _begin_drag_to_skill_bar():
	"""スキルメニューからスキルバーへのドラッグを開始"""
	if selected_skill_id == "": return
	
	# PlayerUIのdrag開始を呼ぶ
	var player_ui = get_node_or_null("/root/PlayerUi")
	if player_ui and player_ui.has_method("start_drag_from_menu"):
		player_ui.start_drag_from_menu(selected_skill_id)

func _unhandled_input(event):
	if visible:
		# Close menu
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("toggle_inventory") or event.is_action_pressed("toggle_skills"):
			hide()
			get_viewport().set_input_as_handled()
			return
		
		# Use skill with Enter key
		if page == Page.USE and event.is_action_pressed("ui_accept") or (page == Page.USE and event is InputEventKey and event.pressed and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER)):
			if selected_skill_id != "" and player_ref and not use_button.disabled:
				_on_use_button_pressed()
				get_viewport().set_input_as_handled()
			return
