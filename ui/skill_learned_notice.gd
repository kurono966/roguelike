extends CanvasLayer

## Announces newly learned skills: a quiet card near the top of the screen
## plus a soft two-note chime. Several skills learned at once queue up.
## Runs while the game is paused (e.g. under the level-up selection).
## With the inventory open the card stands beside it, clear of the grids.

const SHOW_SECONDS := 3.2
const FADE_SECONDS := 0.35
const SIDE_GAP := 12.0
const SIDE_MIN_WIDTH := 200.0

var _queue: Array[Dictionary] = []
var _busy := false
var _chime: AudioStreamWAV
var _growl: AudioStreamWAV
var _player: Node


func _ready():
	layer = 126 # Above the HUD (120) and the level-up selection (125).
	process_mode = Node.PROCESS_MODE_ALWAYS


## player: used to wait for the level-up jingle so the two sounds never overlap.
## eyebrow and hint are the small lines above and below (link reactions use their own).
func announce(skill_name: String, description: String, player: Node = null, eyebrow: String = "SKILL ACQUIRED　—　スキル習得", hint: String = "K でスキルメニュー", sound: String = "chime") -> void:
	_player = player
	_queue.append({"name": skill_name, "desc": description, "eyebrow": eyebrow, "hint": hint, "sound": sound})
	if not _busy:
		_show_next()


func _show_next() -> void:
	if _queue.is_empty():
		_busy = false
		return
	_busy = true
	var entry: Dictionary = _queue.pop_front()
	if is_instance_valid(_player) and _player.has_method("is_level_up_sound_playing") and _player.is_level_up_sound_playing():
		await _player.level_up_audio_finished
	if entry.sound == "growl": _play(_growl_sound())
	else: _play_chime()

	var side := _space_beside_inventory()
	var card := _build_card(entry, side.size.x)
	add_child(card)
	await get_tree().process_frame
	var view := get_viewport().get_visible_rect().size
	card.position = Vector2((view.x - card.size.x) * 0.5, 84)
	if side.has_area():
		card.position = side.position
	card.modulate.a = 0.0
	var rest_y := card.position.y
	card.position.y = rest_y - 10

	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "modulate:a", 1.0, FADE_SECONDS)
	tw.tween_property(card, "position:y", rest_y, FADE_SECONDS + 0.15)
	await tw.finished
	await get_tree().create_timer(SHOW_SECONDS, true, false, true).timeout
	var out := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	out.tween_property(card, "modulate:a", 0.0, FADE_SECONDS)
	await out.finished
	card.queue_free()
	_show_next()


## The free strip to the right of the open inventory; empty when it is closed
## or the window is too narrow.
func _space_beside_inventory() -> Rect2:
	var game_ui := get_node_or_null("/root/GameUI")
	var inventory = game_ui.get("unified_ui") if game_ui else null
	if inventory == null or not inventory.visible:
		return Rect2()
	var layout: Control = inventory.get_node_or_null("Layout")
	if layout == null:
		return Rect2()
	var taken := layout.get_global_rect()
	var width := minf(get_viewport().get_visible_rect().size.x - taken.end.x - SIDE_GAP * 2.0, 320.0)
	if width < SIDE_MIN_WIDTH:
		return Rect2()
	return Rect2(taken.end.x + SIDE_GAP, taken.position.y, width, taken.size.y)


## width: fixed card width; 0 lets the text decide.
func _build_card(entry: Dictionary, width := 0.0) -> PanelContainer:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := UiPalette.panel_style(0, true)
	var margin := 28.0 if width <= 0.0 else 14.0
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = 16
	style.content_margin_bottom = 18
	style.border_color = Color(UiPalette.ACCENT, 0.6)
	card.add_theme_stylebox_override("panel", style)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 6)
	card.add_child(column)

	var eyebrow := Label.new()
	UiPalette.style_heading(eyebrow, entry.eyebrow, 12)
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if width > 0.0:
		eyebrow.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(eyebrow)

	var title := Label.new()
	title.text = entry.name
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", UiPalette.TEXT)
	column.add_child(title)

	var rule := ColorRect.new()
	rule.color = UiPalette.ACCENT
	rule.custom_minimum_size = Vector2(36, 1)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(rule)

	var summary := SkillDatabase.first_line(entry.desc)
	if summary != "":
		var desc := Label.new()
		desc.text = summary
		desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size.x = 360.0 if width <= 0.0 else width - margin * 2.0
		desc.add_theme_font_size_override("font_size", 15)
		desc.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
		column.add_child(desc)

	var hint := Label.new()
	hint.text = entry.hint
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", UiPalette.TEXT_FAINT)
	column.add_child(hint)
	return card


func _play_chime() -> void:
	if _chime == null:
		_chime = _make_chime()
	_play(_chime)


func _play(sound: AudioStream) -> void:
	var audio := AudioStreamPlayer.new()
	audio.stream = sound
	audio.volume_db = -4.0
	if AudioServer.get_bus_index("SFX") >= 0:
		audio.bus = "SFX"
	audio.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(audio)
	audio.finished.connect(audio.queue_free)
	audio.play()


## Something grows somewhere: two low notes sinking by a half step. Not loud.
func _growl_sound() -> AudioStreamWAV:
	if _growl == null:
		_growl = _ring([[0.0, 155.56], [0.30, 146.83], [0.30, 220.0]], 2.4, 0.22)
	return _growl


## Soft bell: a rising fifth then the octave (G5, D6, G6), sine + a quiet
## overtone, each note ringing out under the next. Gentle, not a fanfare.
func _make_chime() -> AudioStreamWAV:
	return _ring([[0.0, 783.99], [0.11, 1174.66], [0.24, 1567.98]], 3.2, 0.16)


## notes: [when, frequency]; fade: how fast each dies away.
func _ring(notes: Array, fade: float, level: float) -> AudioStreamWAV:
	var rate := 44100
	var duration := 1.4
	var count := int(rate * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i) / rate
		var s := 0.0
		for n in notes:
			var dt: float = t - n[0]
			if dt < 0.0:
				continue
			var attack := minf(dt / 0.006, 1.0)
			var env := attack * exp(-dt * fade)
			var f: float = n[1]
			s += env * (sin(TAU * f * dt) + 0.25 * sin(TAU * f * 2.0 * dt) * exp(-dt * 6.0))
		s *= level
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream
