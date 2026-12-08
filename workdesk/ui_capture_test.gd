extends SceneTree

func _initialize(): call_deferred("run_test")

func capture(path: String):
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func run_test():
	root.size = Vector2i(1152, 768)
	var tag = OS.get_environment("UI_TAG")
	var start = load("res://ui/start_menu.tscn").instantiate()
	root.add_child(start)
	await create_timer(1.4).timeout
	await capture("res://workdesk/ui_start_%s.png" % tag)
	start.queue_free()
	var cc = load("res://ui/character_creation.tscn").instantiate()
	root.add_child(cc)
	await create_timer(0.8).timeout
	await capture("res://workdesk/ui_create_%s.png" % tag)
	root.get_node("GameState").detailed_character_creation = true
	cc.queue_free()
	await process_frame
	var cc2 = load("res://ui/character_creation.tscn").instantiate()
	root.add_child(cc2)
	await create_timer(0.8).timeout
	await capture("res://workdesk/ui_create2_%s.png" % tag)
	cc2.queue_free()
	await process_frame
	var main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 10: await process_frame
	main.set_process(false)
	await capture("res://workdesk/ui_game_%s.png" % tag)
	quit()
