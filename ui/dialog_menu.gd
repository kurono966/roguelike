extends Control

signal option_selected(option: String)

var options: Array = []
var option_buttons: Array = []

func _ready():
	hide()
	$Panel.add_theme_stylebox_override("panel", UiPalette.modal_style(20))
	var vbox: VBoxContainer = $Panel/VBoxContainer
	vbox.offset_left = 20
	vbox.offset_top = 18
	vbox.offset_right = -20
	vbox.offset_bottom = -18
	var title: Label = $Panel/VBoxContainer/TitleLabel
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.add_theme_color_override("font_color", UiPalette.ACCENT)
	title.add_theme_font_size_override("font_size", 18)
	# Get predefined option buttons (if any)
	for child in $Panel/VBoxContainer/OptionsContainer.get_children():
		if child is Button:
			option_buttons.append(child)
			child.pressed.connect(_on_option_pressed.bind(child.text))
			_style_option(child)

func show_dialog(title: String, dialog_options: Array):
	$Panel/VBoxContainer/TitleLabel.autowrap_mode = 2 # AUTOWRAP_WORD_SMART
	$Panel/VBoxContainer/TitleLabel.text = title
	options = dialog_options
	
	# Clear existing buttons
	for child in $Panel/VBoxContainer/OptionsContainer.get_children():
		child.queue_free()
	option_buttons.clear()
	
	# Create new buttons
	for option in options:
		var button = Button.new()
		button.text = option
		button.pressed.connect(_on_option_pressed.bind(option))
		_style_option(button)
		$Panel/VBoxContainer/OptionsContainer.add_child(button)
		option_buttons.append(button)
	
	show()
	
	# Focus the first option
	if not option_buttons.is_empty():
		option_buttons[0].grab_focus()

func _style_option(button: Button):
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = 38
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.content_margin_left = 14
	var active := StyleBoxFlat.new()
	active.bg_color = Color(UiPalette.ACCENT, 0.08)
	active.border_width_left = 2
	active.border_color = UiPalette.ACCENT
	active.content_margin_left = 18
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", active)
	button.add_theme_stylebox_override("pressed", active)
	button.add_theme_stylebox_override("focus", active)
	button.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	button.add_theme_color_override("font_hover_color", UiPalette.TEXT)
	button.add_theme_color_override("font_focus_color", UiPalette.TEXT)
	button.mouse_entered.connect(button.grab_focus)

func _input(event):
	if not visible:
		return
	
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE):
		hide()
		option_selected.emit("キャンセル")
		get_viewport().set_input_as_handled()

func _on_option_pressed(option: String):
	hide()
	option_selected.emit(option)

