extends Control
const InputManager = preload("res://autoloads/input_manager.gd")

signal ui_visibility_changed

var panel: PanelContainer
var is_visible: bool = false

var master_volume_slider: HSlider
var master_volume_label: Label
var sfx_volume_slider: HSlider
var sfx_volume_label: Label
var ambience_volume_slider: HSlider
var ambience_volume_label: Label
var ambience_bus_index: int = -1

var master_bus_index: int = -1
var sfx_bus_index: int = -1

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	
	# Get bus indices
	master_bus_index = AudioServer.get_bus_index("Master")
	sfx_bus_index = AudioServer.get_bus_index("SFX")
	ambience_bus_index = Ambience.ensure_bus()
	
	# Create panel - use absolute positioning to ensure centering
	panel = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.position = Vector2.ZERO
	panel.custom_minimum_size = Vector2(300, 0)
	panel.add_theme_stylebox_override("panel", _get_panel_style())
	add_child(panel)
	
	# Center the panel after it's added to the scene
	call_deferred("_center_panel")
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)
	
	# Header
	var header = Label.new()
	UiPalette.style_heading(header, "SETTINGS")
	vbox.add_child(header)
	
	# Master Volume
	var master_vbox = VBoxContainer.new()
	master_vbox.add_theme_constant_override("separation", 2)
	vbox.add_child(master_vbox)
	
	var master_label = Label.new()
	master_label.text = "マスター"
	master_label.add_theme_color_override("font_color", UiPalette.TEXT)
	master_vbox.add_child(master_label)
	
	var master_hbox = HBoxContainer.new()
	master_hbox.add_theme_constant_override("separation", 6)
	master_vbox.add_child(master_hbox)
	
	master_volume_slider = HSlider.new()
	master_volume_slider.min_value = -80
	master_volume_slider.max_value = 0
	master_volume_slider.step = 1
	master_volume_slider.custom_minimum_size = Vector2(90, 0)
	master_volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	master_volume_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	master_volume_slider.value_changed.connect(_on_master_volume_changed)
	master_hbox.add_child(master_volume_slider)
	
	master_volume_label = Label.new()
	master_volume_label.text = "0 dB"
	master_volume_label.custom_minimum_size = Vector2(35, 0)
	master_volume_label.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	master_hbox.add_child(master_volume_label)
	
	# SFX Volume
	var sfx_vbox = VBoxContainer.new()
	sfx_vbox.add_theme_constant_override("separation", 2)
	vbox.add_child(sfx_vbox)
	
	var sfx_label = Label.new()
	sfx_label.text = "効果音"
	sfx_label.add_theme_color_override("font_color", UiPalette.TEXT)
	sfx_vbox.add_child(sfx_label)
	
	var sfx_hbox = HBoxContainer.new()
	sfx_hbox.add_theme_constant_override("separation", 6)
	sfx_vbox.add_child(sfx_hbox)
	
	sfx_volume_slider = HSlider.new()
	sfx_volume_slider.min_value = -80
	sfx_volume_slider.max_value = 0
	sfx_volume_slider.step = 1
	sfx_volume_slider.custom_minimum_size = Vector2(90, 0)
	sfx_volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sfx_volume_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sfx_volume_slider.value_changed.connect(_on_sfx_volume_changed)
	sfx_hbox.add_child(sfx_volume_slider)
	
	sfx_volume_label = Label.new()
	sfx_volume_label.text = "0 dB"
	sfx_volume_label.custom_minimum_size = Vector2(35, 0)
	sfx_volume_label.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	sfx_hbox.add_child(sfx_volume_label)
	
	# Ambience (the place's background sound)
	var amb_row = _volume_row(vbox, "環境音")
	ambience_volume_slider = amb_row[0]
	ambience_volume_label = amb_row[1]
	ambience_volume_slider.value_changed.connect(_on_ambience_volume_changed)

	var close_button = Button.new()
	close_button.text = "閉じる (%s)" % InputManager.cancel_key()
	close_button.custom_minimum_size.y = 36
	UiPalette.style_button(close_button)
	close_button.pressed.connect(close)
	vbox.add_child(close_button)

	# Initialize values
	_load_volume_settings()
	ambience_volume_slider.value = AudioServer.get_bus_volume_db(ambience_bus_index)
	_on_ambience_volume_changed(ambience_volume_slider.value)

func _volume_row(parent: Control, title: String) -> Array:
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	parent.add_child(box)
	var label = Label.new()
	label.text = title
	label.add_theme_color_override("font_color", UiPalette.TEXT)
	box.add_child(label)
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	var slider = HSlider.new()
	slider.min_value = -80
	slider.max_value = 0
	slider.step = 1
	slider.custom_minimum_size = Vector2(90, 0)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var value_label = Label.new()
	value_label.text = "0 dB"
	value_label.custom_minimum_size = Vector2(35, 0)
	value_label.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	row.add_child(value_label)
	return [slider, value_label]

func _on_ambience_volume_changed(value: float):
	if ambience_bus_index < 0: return
	AudioServer.set_bus_volume_db(ambience_bus_index, value)
	AudioServer.set_bus_mute(ambience_bus_index, value <= -80)
	ambience_volume_label.text = "ミュート" if value <= -80 else "%d dB" % int(value)

func _get_panel_style() -> StyleBox:
	return UiPalette.frame(20)

func _center_panel():
	var viewport_size = get_viewport().get_visible_rect().size
	panel.position = (viewport_size - panel.size) / 2

func _load_volume_settings():
	if master_bus_index >= 0:
		var vol = AudioServer.get_bus_volume_db(master_bus_index)
		master_volume_slider.value = vol
		_update_master_label(vol)
	
	if sfx_bus_index >= 0:
		var vol = AudioServer.get_bus_volume_db(sfx_bus_index)
		sfx_volume_slider.value = vol
		_update_sfx_label(vol)

func _on_master_volume_changed(value: float):
	if master_bus_index >= 0:
		AudioServer.set_bus_volume_db(master_bus_index, value)
		_update_master_label(value)

func _on_sfx_volume_changed(value: float):
	if sfx_bus_index >= 0:
		AudioServer.set_bus_volume_db(sfx_bus_index, value)
		_update_sfx_label(value)

func _update_master_label(value: float):
	if value <= -80:
		master_volume_label.text = "ミュート"
	else:
		master_volume_label.text = str(int(value)) + " dB"

func _update_sfx_label(value: float):
	if value <= -80:
		sfx_volume_label.text = "ミュート"
	else:
		sfx_volume_label.text = str(int(value)) + " dB"

func open():
	visible = true
	is_visible = true
	_load_volume_settings()
	call_deferred("_center_panel")
	ui_visibility_changed.emit()

func close():
	visible = false
	is_visible = false
	ui_visibility_changed.emit()

func _input(event):
	if not visible:
		return
	
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
