extends Control

signal option_selected(option: String)

var options: Array = []
var option_buttons: Array = []
var body: Label

const WIDTH = 468.0
const MARGIN = Vector2(24, 20)
const OPTION_HEIGHT = 38.0
const BODY_SIZE = 17

func _ready():
	hide()
	$Panel.add_theme_stylebox_override("panel", UiPalette.modal_style(20))
	var vbox: VBoxContainer = $Panel/VBoxContainer
	vbox.offset_left = MARGIN.x
	vbox.offset_top = MARGIN.y
	vbox.offset_right = -MARGIN.x
	vbox.offset_bottom = -MARGIN.y
	var title: Label = $Panel/VBoxContainer/TitleLabel
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.add_theme_color_override("font_color", UiPalette.ACCENT)
	title.add_theme_font_size_override("font_size", 18)
	body = Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_color_override("font_color", UiPalette.TEXT)
	body.add_theme_font_size_override("font_size", BODY_SIZE)
	vbox.add_child(body)
	vbox.move_child(body, 1)
	# Get predefined option buttons (if any)
	for child in $Panel/VBoxContainer/OptionsContainer.get_children():
		if child is Button:
			option_buttons.append(child)
			child.pressed.connect(_on_option_pressed.bind(child.text))
			_style_option(child)

func show_dialog(title: String, dialog_options: Array):
	$Panel/VBoxContainer/TitleLabel.autowrap_mode = 2 # AUTOWRAP_WORD_SMART
	# "[name]\nwords": who speaks stands apart from what they say.
	var cut = title.find("]\n") if title.begins_with("[") else -1
	$Panel/VBoxContainer/TitleLabel.text = title if cut < 0 else title.substr(1, cut - 1)
	body.text = "" if cut < 0 else title.substr(cut + 2)
	body.visible = cut >= 0
	options = dialog_options
	
	# Clear existing buttons
	for child in $Panel/VBoxContainer/OptionsContainer.get_children():
		$Panel/VBoxContainer/OptionsContainer.remove_child(child)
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
	
	_fit_panel()
	show()
	
	# Focus the first option
	if not option_buttons.is_empty():
		option_buttons[0].grab_focus()

# Centred, and tall enough for the words and every choice.
func _fit_panel():
	var text_width = WIDTH - MARGIN.x * 2
	var height = MARGIN.y * 2 + options.size() * (OPTION_HEIGHT + 5.0) - 5.0
	for label in [$Panel/VBoxContainer/TitleLabel, body]:
		if label.text == "": continue
		var font: Font = label.get_theme_font("font")
		var font_size: int = label.get_theme_font_size("font_size")
		var spacing: int = label.get_theme_constant("line_spacing")
		var size = font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, text_width, font_size)
		var lines = roundf(size.y / font.get_height(font_size))
		height += size.y + lines * spacing + 10.0
	$Panel.offset_left = -WIDTH / 2.0
	$Panel.offset_right = WIDTH / 2.0
	$Panel.offset_top = -roundf(height / 2.0)
	$Panel.offset_bottom = roundf(height / 2.0)

func _style_option(button: Button):
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = OPTION_HEIGHT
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

