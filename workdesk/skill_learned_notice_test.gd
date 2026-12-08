extends SceneTree

var failures := 0
func check(ok: bool, msg: String):
	if not ok:
		failures += 1
		push_error(msg)
	else:
		print("ok: ", msg)

func _initialize(): call_deferred("run_test")

func capture(path: String):
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func run_test():
	root.size = Vector2i(1152, 768)
	var main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 10: await process_frame
	main.set_process(false)
	var p = main.player
	check(root.get_node_or_null("SkillLearnedNotice") == null, "no notice for starting skills")
	var before: int = p.base_known_skills.size()
	p.level = 2
	p.intelligence = 8
	for c in ["red", "blue", "yellow", "purple"]:
		p.connector_affinity[c] = 10
	p._check_skill_learning()
	check(p.base_known_skills.size() > before, "a skill was learned")
	var notice = root.get_node_or_null("SkillLearnedNotice")
	check(notice != null, "notice created")
	await create_timer(0.8).timeout
	check(notice.get_child_count() >= 1, "card and chime are on screen")
	check(notice._chime != null and notice._chime.data.size() > 44100, "chime generated")
	await capture("res://workdesk/skill_learned_notice.png")
	# Learned while paused under the level-up selection: must still show.
	get_root().get_tree().paused = true
	p.level = 4
	p.intelligence = 9
	p._check_skill_learning()
	await create_timer(5.0, true, false, true).timeout
	print("queue after wait: ", notice._queue.size(), " busy: ", notice._busy)
	check(notice._busy, "queued notices keep playing while paused")
	print("FAILURES: ", failures)
	quit(failures)
