class_name DeathScreen
extends CanvasLayer

# When the player falls: the world dims slowly and a short epitaph says who
# fell, where, to what, and how far they had come, in the same quiet style as
# the journal and the victory record. Stays until the player chooses to go on.

const SHADE_SECONDS := 1.6

var _shade: ColorRect
var _column: VBoxContainer
var _button: Button # the one in focus
var _record_path := ""
var epitaph := "" # the lines shown, for tests

func present(player):
	layer = 150
	process_mode = Node.PROCESS_MODE_ALWAYS
	var main = player.get_tree().get_first_node_in_group("main") if player.is_inside_tree() else null
	if main and is_instance_valid(main.get("area_title")): main.area_title.dismiss()
	if main and is_instance_valid(main.get("ambience")): main.ambience.fade_out()
	var root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	_shade = ColorRect.new()
	_shade.color = Color(0.012, 0.012, 0.016, 0.0)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(_shade)

	var center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	_column = VBoxContainer.new()
	_column.custom_minimum_size.x = 520
	_column.add_theme_constant_override("separation", 10)
	_column.modulate.a = 0.0
	center.add_child(_column)

	var eyebrow = Label.new()
	UiPalette.style_heading(eyebrow, "FALLEN", 12)
	eyebrow.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	_column.add_child(eyebrow)
	_add_text("星図は、ここで途切れている。", 32, UiPalette.TEXT)
	var rule = ColorRect.new()
	rule.color = UiPalette.BAD
	rule.custom_minimum_size = Vector2(40, 1)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_column.add_child(rule)

	var gs = player.get_node_or_null("/root/GameState")
	var who = gs.player_name if gs else "旅人"
	var role = gs.CLASS_NAMES.get(gs.player_class, "") if gs else ""
	var place = ""
	if main and main.has_method("area_display_name"):
		var area = main.area_display_name()
		place = ("%s %s" % [area[0], area[1]]).strip_edges() if area[0] != "地上" else "地上"
		if area[1] == "地上": place = area[0]
	var lines = []
	lines.append("%s%sは、%sで倒れた。" % [who, "（%s）" % role if role != "" else "", place if place != "" else "旅の途中"])
	var cause = str(player.last_damage_cause) if "last_damage_cause" in player else ""
	if cause != "":
		lines.append("最後に受けたのは、%sの一撃だった。" % cause if not cause in ["炎", "毒", "雷", "冷気", "溶岩"] else "%sに蝕まれ、立ち上がれなかった。" % cause)
	epitaph = "\n".join(lines)
	_add_text(epitaph, 18, UiPalette.TEXT_DIM)

	var turns = int(main._turn_count) if main and "_turn_count" in main else 0
	var kills = 0
	var cores = 0
	if main and main.get("campaign"):
		kills = int(main.campaign.kills)
		cores = main.campaign.cores.size()
	_add_text("Lv.%d　%dターン　討伐 %d体　道しるべの星 %d/3" % [player.level, turns, kills, cores], 16, UiPalette.TEXT)
	var remains: Dictionary = main.campaign.heroes.newest if main and main.get("campaign") else {}
	if not remains.is_empty(): _add_text("亡骸は %s に残る。次の旅で、墓守に蘇らされる前に弔おう。" % MapDefinitions.floor_label(remains.floor, remains.branch), 14, UiPalette.TEXT_DIM)

	var spacer = Control.new()
	spacer.custom_minimum_size.y = 8
	_column.add_child(spacer)
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_column.add_child(row)
	_button = _add_button(row, "タイトルへ戻る", _to_title)
	# This journey's latest record, if it has one: no need to begin from nothing.
	var saver = player.get_node_or_null("/root/SaveManager")
	if saver and saver.autosave_enabled and main:
		for record in saver.records():
			if int(record.summary.get("run_id", 0)) != main.run_id: continue
			_record_path = record.path
			var retry = _add_button(row, "最後の記録からやり直す", _retry)
			row.move_child(retry, 0)
			_button = retry
			_add_text("記録：%s" % record.summary.place, 14, UiPalette.TEXT_DIM)
			break

	var t = create_tween()
	t.tween_property(_shade, "color:a", 0.86, SHADE_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(_column, "modulate:a", 1.0, 1.0).set_delay(SHADE_SECONDS * 0.5)
	t.tween_callback(_button.grab_focus)

func _add_button(row: Control, text: String, action: Callable) -> Button:
	var b = Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(220, 38)
	b.add_theme_font_size_override("font_size", 16)
	UiPalette.style_button(b)
	b.pressed.connect(action)
	row.add_child(b)
	return b

func _add_text(text: String, size: int, color: Color):
	var label = Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = _column.custom_minimum_size.x
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	_column.add_child(label)

func _unhandled_input(event):
	if _column.modulate.a < 0.9: return
	# Accept belongs to the button in focus; without one it goes on as before.
	if event.is_action_pressed("ui_cancel") or (event.is_action_pressed("ui_accept") and get_viewport().gui_get_focus_owner() == null):
		get_viewport().set_input_as_handled()
		_to_title()

func _retry():
	var tree = get_tree()
	if tree == null or _record_path == "": return
	tree.root.get_node("GameState").resume_path = _record_path
	tree.paused = false
	queue_free()
	tree.change_scene_to_file("res://world/main.tscn")

func _to_title():
	var tree = get_tree()
	if tree == null: return
	tree.paused = false
	queue_free()
	tree.change_scene_to_file("res://ui/start_menu.tscn")
