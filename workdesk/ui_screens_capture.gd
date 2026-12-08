extends SceneTree

func _initialize(): call_deferred("run_test")

func capture(name: String):
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://workdesk/ui_%s_%s.png" % [name, OS.get_environment("UI_TAG")])

func run_test():
	root.size = Vector2i(1152, 768)
	var main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 10: await process_frame
	main.set_process(false)
	var gui = root.get_node("GameUI")
	gui.toggle_ui(); await capture("inventory"); gui.toggle_ui()
	gui.toggle_skills(); await capture("skills"); gui.toggle_skills()
	gui.toggle_status(); await capture("status"); gui.toggle_status()
	gui.toggle_settings(); await capture("settings"); gui.toggle_settings()
	gui.toggle_help(); await capture("help"); gui.toggle_help()
	gui.show_dialog_menu("村の長老", ["話す", "取引", "立ち去る"]); await capture("dialog")
	gui.dialog_menu.visible = false
	main.campaign.show_journal(); await capture("journal"); main.campaign.close_journal()
	main.player.pending_growth_choices = 1
	main.player._show_growth_selection(); await capture("growth")
	quit()
