extends SceneTree

# Appearance editor: painting tools, resolution changes, presets, the named
# library, and the drawn look on the map. The player's own saved look and
# library are backed up first and restored afterwards.

var failures := 0
var _backup_look: PackedByteArray
var _backup_library := {}

func _initialize(): call_deferred("run_test")

func check(label: String, ok: bool, detail := ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.01 and absf(a.g - b.g) < 0.01 and absf(a.b - b.b) < 0.01 and absf(a.a - b.a) < 0.01

func snap(path: String):
	for i in 6: await process_frame
	root.get_texture().get_image().save_png(path)

func mouse(canvas, ed, at: Vector2i, pressed: bool, button := MOUSE_BUTTON_LEFT):
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = pressed
	ev.position = Vector2(at) * ed.cell + Vector2(1, 1)
	canvas._gui_input(ev)

func drag(canvas, ed, at: Vector2i):
	var ev := InputEventMouseMotion.new()
	ev.position = Vector2(at) * ed.cell + Vector2(1, 1)
	canvas._gui_input(ev)

func click(canvas, ed, at: Vector2i, button := MOUSE_BUTTON_LEFT):
	mouse(canvas, ed, at, true, button)
	mouse(canvas, ed, at, false, button)

func backup():
	if FileAccess.file_exists(PlayerAppearance.PATH):
		_backup_look = FileAccess.get_file_as_bytes(PlayerAppearance.PATH)
	for n in PlayerAppearance.list_library():
		_backup_library[n] = FileAccess.get_file_as_bytes(PlayerAppearance._library_path(n))
		PlayerAppearance.delete_from_library(n)
	PlayerAppearance.clear()

func restore():
	PlayerAppearance.clear()
	for n in PlayerAppearance.list_library():
		PlayerAppearance.delete_from_library(n)
	if not _backup_look.is_empty():
		FileAccess.open(PlayerAppearance.PATH, FileAccess.WRITE).store_buffer(_backup_look)
	for n in _backup_library:
		FileAccess.open(PlayerAppearance._library_path(n), FileAccess.WRITE).store_buffer(_backup_library[n])

func run_test():
	root.size = Vector2i(1152, 768)
	backup()
	var cc = load("res://ui/character_creation.tscn").instantiate()
	root.add_child(cc)
	for i in 40: await process_frame
	check("creation shows look button", cc._look_button.text == "見た目を描く")
	cc._open_appearance_editor()
	await process_frame
	var ed: PixelSpriteEditor = cc.get_children().filter(func(n): return n is PixelSpriteEditor)[0]
	var canvas = ed._canvas
	check("starts from 16x16 template", ed.get_resolution() == 16 and not PlayerAppearance.is_blank(ed.image))

	# Tools.
	ed._on_clear()
	ed.set_color(Color(0.78, 0.26, 0.24))
	mouse(canvas, ed, Vector2i(1, 1), true); drag(canvas, ed, Vector2i(5, 1)); mouse(canvas, ed, Vector2i(5, 1), false)
	var row_ok := true
	for x in range(1, 6): row_ok = row_ok and near(ed.image.get_pixel(x, 1), Color(0.78, 0.26, 0.24))
	check("pen drag paints a continuous line", row_ok)
	ed._mirror_check.button_pressed = true
	click(canvas, ed, Vector2i(2, 4))
	check("mirror paints both sides", ed.image.get_pixel(2, 4).a > 0 and ed.image.get_pixel(13, 4).a > 0)
	ed._mirror_check.button_pressed = false
	click(canvas, ed, Vector2i(1, 1), MOUSE_BUTTON_RIGHT)
	check("right click erases", ed.image.get_pixel(1, 1).a == 0.0)
	ed.undo()
	check("undo restores", ed.image.get_pixel(1, 1).a > 0.0)
	ed.set_tool(PixelSpriteEditor.Tool.FILL)
	ed.set_color(Color(0.32, 0.44, 0.62))
	click(canvas, ed, Vector2i(8, 12))
	check("fill covers empty area", near(ed.image.get_pixel(0, 15), Color(0.32, 0.44, 0.62)))
	ed.undo()
	ed.set_tool(PixelSpriteEditor.Tool.PICKER)
	click(canvas, ed, Vector2i(3, 1))
	check("picker takes colour", near(ed.current_color, Color(0.78, 0.26, 0.24)) and ed.tool == PixelSpriteEditor.Tool.PEN)

	# Resolution.
	ed._size_option.select(4); ed._size_option.item_selected.emit(4)
	check("resolution 64 keeps the drawing", ed.get_resolution() == 64 and near(ed.image.get_pixel(4 * 3 + 1, 4 * 1 + 2), Color(0.78, 0.26, 0.24)), "res %d" % ed.get_resolution())
	check("canvas fits the area at 64", ed._canvas.custom_minimum_size.x <= PixelSpriteEditor.CANVAS_PX and ed.cell == 7, "cell %d" % ed.cell)
	click(canvas, ed, Vector2i(63, 63))
	check("can paint the far corner at 64", ed.image.get_pixel(63, 63).a > 0)
	ed.undo(); ed.undo()
	check("undo returns to 16", ed.get_resolution() == 16 and ed._size_option.selected == 0)

	# Presets.
	var presets := AppearancePresets.list()
	check("presets are 32x32 and drawn", presets.size() >= 4 and presets.all(func(p): return p["image"].get_width() == 32 and not PlayerAppearance.is_blank(p["image"])))
	ed.load_drawing(presets[0]["image"])
	check("preset loads at 32", ed.get_resolution() == 32 and ed._size_option.selected == 2)
	await snap("res://workdesk/pixel_editor_preset.png")

	# Library.
	check("library starts empty", PlayerAppearance.list_library().is_empty() and ed._library_empty.visible)
	check("blank name refused", not ed.save_to_library("  "))
	check("save to library", ed.save_to_library("ぴんく") and PlayerAppearance.library_has("ぴんく"))
	ed.load_drawing(presets[1]["image"])
	ed.save_to_library("ねこ")
	await process_frame
	check("library lists both", PlayerAppearance.list_library().size() == 2 and ed._library_grid.get_child_count() == 2, str(PlayerAppearance.list_library()))
	ed._on_clear()
	check("load from library", ed.load_from_library("ぴんく") and ed.get_resolution() == 32 and near(ed.image.get_pixel(16, 20), presets[0]["image"].get_pixel(16, 20)))
	ed.set_color(Color(0.1, 0.1, 0.12)); ed.set_tool(PixelSpriteEditor.Tool.PEN)
	click(canvas, ed, Vector2i(0, 31))
	check("overwrite keeps one entry", ed.save_to_library("ぴんく") and PlayerAppearance.list_library().size() == 2 and PlayerAppearance.load_from_library("ぴんく").get_pixel(0, 31).a > 0)
	ed._name_edit.text = "ねこ"; ed._update_delete_button()
	check("delete enabled for saved name", not ed._delete_button.disabled)
	ed.delete_from_library("ねこ")
	await process_frame
	check("delete removes it", not PlayerAppearance.library_has("ねこ") and PlayerAppearance.list_library() == ["ぴんく"])
	await snap("res://workdesk/pixel_editor_library.png")

	# Apply a 48x48 look and check it on the map.
	ed.load_drawing(presets[2]["image"])
	ed.set_resolution(48)
	var applied: Image = ed.image.duplicate()
	ed._on_save()
	await process_frame
	check("creation button relabelled", cc._look_button.text == "見た目を描き直す")
	cc.queue_free()
	await process_frame
	var main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	var spr: Sprite2D = main.player.get_node("Sprite2D")
	check("map sprite uses 48px drawing", spr.texture.get_width() == 48 and near(spr.texture.get_image().get_pixel(24, 30), applied.get_pixel(24, 30)))
	check("48px look fills one tile", is_equal_approx(main.player._base_scale.x * 48.0, 32.0), "base %.4f" % main.player._base_scale.x)
	main.change_view_zoom(2.5)
	for i in 60: await process_frame
	await snap("res://workdesk/pixel_editor_ingame.png")

	PlayerAppearance.clear()
	main.player._load_class_sprite()
	check("reset falls back to @", is_equal_approx(main.player._base_scale.x, 1.0) and spr.texture.get_width() == 32)
	restore()
	print("FAILURES: ", failures)
	quit(failures)
