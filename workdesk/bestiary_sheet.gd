extends SceneTree

# Lays out every enemy's map sprite with its name on a dark floor, for checking
# that each creature reads as its own thing (shape and colour).

func _initialize(): call_deferred("run")

func run():
	root.size = Vector2i(1400, 760)
	for hud in root.get_children():
		if hud is CanvasLayer: hud.visible = false
	var bg = ColorRect.new()
	bg.color = Color(0.05, 0.05, 0.06)
	bg.size = Vector2(root.size)
	root.add_child(bg)
	var ids = EnemyDatabase._get_enemy_map().keys()
	ids.sort()
	var col = 0
	var row = 0
	for id in ids:
		var def = EnemyDatabase.get_enemy_def(id)
		if def.get("is_npc", false): continue
		var e = load("res://actors/enemy/enemy.tscn").instantiate()
		e.apply_definition(def)
		e.enemy_id = id
		e.position = Vector2(20 + col * 175, 20 + row * 62)
		root.add_child(e)
		e._load_enemy_sprite()
		var label = Label.new()
		label.text = def.get("name", id)
		label.position = e.position + Vector2(40, 4)
		label.add_theme_font_size_override("font_size", 14)
		root.add_child(label)
		col += 1
		if col >= 8:
			col = 0
			row += 1
	# The candle eater again with one to three fires swallowed.
	for charge in range(1, 4):
		var e = load("res://actors/enemy/enemy.tscn").instantiate()
		e.apply_definition(EnemyDatabase.get_enemy_def("candle_eater"))
		e.enemy_id = "candle_eater"
		e.position = Vector2(20 + col * 175, 20 + row * 62)
		root.add_child(e)
		e.flame_charge = charge
		var label = Label.new()
		label.text = "蓄火 %d" % charge
		label.position = e.position + Vector2(40, 4)
		label.add_theme_font_size_override("font_size", 14)
		root.add_child(label)
		col += 1
		if col >= 8:
			col = 0
			row += 1
	for i in 20: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://workdesk/bestiary_sheet.png")
	quit(0)
