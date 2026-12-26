extends CanvasLayer

# Covers the screen while a record is being read, then lifts.

var _root: Control

func _init():
	layer = 145
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var shade = ColorRect.new()
	shade.color = UiPalette.BG
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)
	var center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var label = Label.new()
	label.text = "記録を読み込んでいます"
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	center.add_child(label)

func lift():
	var t = create_tween()
	t.tween_property(_root, "modulate:a", 0.0, 0.45).set_trans(Tween.TRANS_SINE)
	t.tween_callback(queue_free)
