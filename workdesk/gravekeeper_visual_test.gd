extends SceneTree

func _initialize():
	call_deferred("run_test")

func run_test():
	var scene = load("res://actors/enemy/enemy.tscn")
	var keeper = scene.instantiate()
	keeper.apply_definition(EnemyDatabase.get_enemy_def("gravekeeper"))
	root.add_child(keeper)
	var sprite_image = keeper.get_node("Sprite2D").texture.get_image()
	assert(sprite_image.get_size() == Vector2i(32, 32))
	# Drawn like every other creature: its own glyph, in the shared one-colour style.
	assert(keeper._get_ascii_char() == "V", "Keeper lost its own glyph")
	assert(sprite_image.get_data() == AsciiArtGenerator.create_ascii_sprite("V", keeper.base_color.lightened(0.25)).get_image().get_data(), "Keeper is not drawn in the shared glyph style")
	keeper._load_enemy_sprite()
	assert(sprite_image.get_data() == keeper.get_node("Sprite2D").texture.get_image().get_data(), "Refreshing appearance changed the sprite")
	if "--preview" in OS.get_cmdline_user_args():
		sprite_image.resize(320, 320, Image.INTERPOLATE_NEAREST)
		print("PREVIEW_DATA:", Marshalls.raw_to_base64(sprite_image.save_png_to_buffer()))
	print("GRAVEKEEPER_VISUAL_TEST passed")
	quit()
