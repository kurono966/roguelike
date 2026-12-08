extends SceneTree

var failures := 0
func check(ok: bool, msg: String):
	if not ok:
		failures += 1
		push_error(msg)
	else:
		print("ok: ", msg)

func _initialize(): call_deferred("run_test")

func hud_visible() -> bool:
	return root.get_node("PlayerUi").visible and root.get_node("LogUI").visible and root.get_node("GameUI").visible

func run_test():
	change_scene_to_file("res://ui/start_menu.tscn")
	await create_timer(0.3).timeout
	check(not hud_visible(), "HUD hidden on start menu")
	current_scene._on_character_create_pressed()
	await create_timer(0.8).timeout
	check(current_scene.name == "CharacterCreation", "reached creation")
	check(not hud_visible(), "HUD hidden on creation")
	current_scene._on_start_button_pressed()
	await create_timer(1.0).timeout
	check(current_scene.name != "CharacterCreation", "left creation")
	check(hud_visible(), "HUD visible in game")
	print("FAILURES: ", failures)
	quit(failures)
