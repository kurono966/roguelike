extends SceneTree
# Renders every appearance preset at 8x and at map scale onto one sheet.
func _initialize():
	var presets: Array = load("res://actors/appearance_presets.gd").list()
	var scale := 8
	var pad := 16
	var w: int = presets.size() * (32 * scale + pad) + pad
	var sheet := Image.create(w, 32 * scale + pad * 3 + 64, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.08, 0.08, 0.09))
	for i in presets.size():
		var img: Image = presets[i]["image"]
		var big := img.duplicate() as Image
		big.resize(32 * scale, 32 * scale, Image.INTERPOLATE_NEAREST)
		sheet.blend_rect(big, Rect2i(Vector2i.ZERO, big.get_size()), Vector2i(pad + i * (32 * scale + pad), pad))
		var mid := img.duplicate() as Image
		mid.resize(64, 64, Image.INTERPOLATE_NEAREST)
		var x0: int = pad + i * (32 * scale + pad)
		var floor := Image.create(64 + 32 + 8, 64, false, Image.FORMAT_RGBA8)
		floor.fill(Color(0.02, 0.02, 0.025))
		sheet.blit_rect(floor, Rect2i(0, 0, 104, 64), Vector2i(x0, 32 * scale + pad * 2))
		sheet.blend_rect(mid, Rect2i(0, 0, 64, 64), Vector2i(x0, 32 * scale + pad * 2))
		sheet.blend_rect(img, Rect2i(0, 0, 32, 32), Vector2i(x0 + 70, 32 * scale + pad * 2 + 16))
	sheet.save_png("res://workdesk/preset_sheet.png")
	quit()
