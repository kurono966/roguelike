extends SceneTree

func _initialize(): call_deferred("run_test")

func capture(path: String):
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func run_test():
	root.size = Vector2i(1152, 768)
	var main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.set_process(false)
	var campaign = main.campaign
	campaign.victory_saver = func(): return true
	campaign.show_journal()
	await capture("res://workdesk/campaign_journal.png")
	campaign.close_journal()
	campaign.cores.assign([0, 2, 4])
	campaign.enter_final()
	main.player.position = Vector2(25, 26) * 32
	main.camera.position = main.player.position
	main.camera.reset_smoothing()
	main._calculate_fov()
	main._draw_map()
	campaign.boss_cooldown = 0
	campaign.act_guardian(campaign._find_enemy("furnace_guardian"))
	await capture("res://workdesk/campaign_arena.png")
	campaign.guardian_defeated = true
	campaign.furnace_quiet = true
	campaign.return_home()
	await capture("res://workdesk/campaign_victory.png")
	campaign.close_journal()
	main.queue_free()
	await process_frame
	quit()
