extends SceneTree

# Brush-up pass: one vocabulary (no stray English in names), one dungeon name
# per branch, a distinct picture per creature, themed spawn tables, and the
# same burn/poison rules for the player as for every creature.

var failures := 0
var main

func _initialize(): call_deferred("run_test")

func check(label: String, ok: bool, detail := ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func has_latin(text: String) -> bool:
	var re = RegEx.new()
	re.compile("[A-Za-z]")
	return re.search(text) != null

func data_checks():
	check("floor label names the dungeon", MapDefinitions.floor_label(3, 2) == "水の迷宮 地下3階", MapDefinitions.floor_label(3, 2))
	check("surface label", MapDefinitions.floor_label(0, 0) == "地上")

	var enemies = EnemyDatabase._get_enemy_map()
	var latin = []
	for id in enemies:
		if has_latin(str(enemies[id].get("name", ""))): latin.append(id)
	check("no enemy name mixes in English", latin.is_empty(), str(latin))
	latin = []
	for item in ItemDatabase.get_all_items():
		if has_latin(item.name): latin.append(item.id)
	check("no item name mixes in English", latin.is_empty(), str(latin))
	latin = []
	for skill in SkillDatabase.get_all_skills():
		if has_latin(str(skill.get("name", ""))): latin.append(skill.id)
	check("no skill name mixes in English", latin.is_empty(), str(latin))
	check("renames applied", enemies["orc"].name == "大鬼" and ItemDatabase.get_item_by_id("ether").name == "霊水", "%s / %s" % [enemies["orc"].name, ItemDatabase.get_item_by_id("ether").name])

	# Spawn tables: every id exists; volcano and crystal keep to their theme.
	var missing = []
	for branch in EnemyDatabase.SPAWN_TABLES:
		for entry in EnemyDatabase.SPAWN_TABLES[branch]:
			for id in entry.pool:
				if not enemies.has(id): missing.append(id)
	check("spawn tables only name real enemies", missing.is_empty(), str(missing))
	var off_theme = []
	for entry in EnemyDatabase.SPAWN_TABLES[4]:
		for id in entry.pool:
			if id in ["forest_zakomushi", "trent", "kuragen_giant", "poison_mushroom"]: off_theme.append(id)
	for entry in EnemyDatabase.SPAWN_TABLES[5]:
		if "kuragen_giant" in entry.pool: off_theme.append("kuragen_giant@5")
	check("volcano / crystal pools keep to their theme", off_theme.is_empty(), str(off_theme))
	var crab = EnemyDatabase.get_enemy_def("lava_crab")
	check("lava crab loads from its data file", crab.get("name", "") == "熔岩蟹" and crab.get("fire_immune", false) and crab.get("on_hit", {}).has("burn"), str(crab.keys()))
	check("goblin and bat no longer ignore all defence", float(enemies["goblin"].get("penetration", 0)) < 0.5 and float(enemies["bat"].get("penetration", 0)) < 0.5)

func glyph_checks():
	var seen = {}
	var clashes = []
	var no_picture = []
	var ids = EnemyDatabase._get_enemy_map().keys()
	for id in ids:
		var def = EnemyDatabase.get_enemy_def(id)
		if def.get("is_npc", false): continue
		var e = load("res://actors/enemy/enemy.tscn").instantiate()
		e.enemy_id = id
		e.enemy_name = def.get("name", "")
		var ch = e._get_ascii_char()
		e.free()
		if not AsciiArtGenerator.GLYPHS.has(ch): no_picture.append("%s:%s" % [id, ch])
		if id.begins_with("seal_warden_"): ch += "#warden"  # the five wardens share one body on purpose; their signs differ
		if seen.has(ch) and not id.begins_with("seal_warden_"): clashes.append("%s/%s" % [seen[ch], id])
		seen[ch] = id
	check("every creature has its own picture", clashes.is_empty(), str(clashes))
	check("every creature's picture exists", no_picture.is_empty(), str(no_picture))
	# One style for all: every sprite is a single glyph of at most 9x9 cells in one
	# hue. Lit candles (the candle eater's charge) are the only second colour.
	var odd = []
	for id in ids:
		var def = EnemyDatabase.get_enemy_def(id)
		if def.get("is_npc", false): continue
		var e = load("res://actors/enemy/enemy.tscn").instantiate()
		e.apply_definition(def)
		e.enemy_id = id
		root.add_child(e)
		var glow = AsciiArtGenerator.create_ascii_sprite(e._get_ascii_char(), e.base_color.lightened(0.25), true).get_image().get_data()
		var plain = AsciiArtGenerator.create_ascii_sprite(e._get_ascii_char(), e.base_color.lightened(0.25), false).get_image().get_data()
		var shown = e.get_node("Sprite2D").texture.get_image().get_data()
		if id.begins_with("seal_warden_"):
			var branch = int(id.trim_prefix("seal_warden_"))
			glow = AsciiArtGenerator.create_warden_sprite(e.base_color.lightened(0.25), branch, true).get_image().get_data()
			plain = AsciiArtGenerator.create_warden_sprite(e.base_color.lightened(0.25), branch, false).get_image().get_data()
		if id == "furnace_guardian": plain = AsciiArtGenerator.create_star_sprite("dark").get_image().get_data() # its glyph, dark, with a pale rim
		if shown != glow and shown != plain: odd.append(id)
		if id == "candle_eater":
			e.flame_charge = 2
			var lit = e.get_node("Sprite2D").texture.get_image()
			check("a fed candle eater shows one lit candle per fire", lit.get_pixel(8, 4).is_equal_approx(AsciiArtGenerator.CANDLE_FLAME) and lit.get_pixel(16, 4).is_equal_approx(AsciiArtGenerator.CANDLE_FLAME) and not lit.get_pixel(24, 4).is_equal_approx(AsciiArtGenerator.CANDLE_FLAME))
		e.free()
	check("every creature is drawn in the same glyph style", odd.is_empty(), str(odd))

func status_checks():
	root.size = Vector2i(1152, 768)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 10: await process_frame
	var p = main.player
	p.hp = p.max_hp
	p.is_on_water = false
	p.apply_effect("burn", {"duration": 3, "damage": 2})
	var before = p.hp
	p.process_status_effects()
	check("burning hurts the player each turn", p.hp == before - 2, "%d -> %d" % [before, p.hp])
	p.is_on_water = true
	before = p.hp
	p.process_status_effects()
	check("water puts the flames out", not p.has_status_effect("burn") and p.hp == before, "hp %d -> %d" % [before, p.hp])
	p.is_on_water = false
	p.status_effects.clear()
	p.apply_effect("poison", {"duration": 2, "damage": 1})
	before = p.hp
	p.process_status_effects()
	p.process_status_effects()
	check("poison runs its course", p.hp == before - 2 and not p.has_status_effect("poison"), "hp %d -> %d" % [before, p.hp])

	# A poisonous bite now poisons.
	p.status_effects.clear()
	p.hp = p.max_hp
	for e in get_nodes_in_group("enemies"): e.free()
	var snake = load("res://actors/enemy/enemy.tscn").instantiate()
	snake.apply_definition(EnemyDatabase.get_enemy_def("water_snake"))
	snake.on_hit_effects = {"poison": {"chance": 1.0, "duration": 3, "damage": 1}}
	snake.hit_rate = 1.0
	var pg = main.tile_map.local_to_map(p.position)
	snake.position = Vector2(pg + Vector2i(1, 0)) * main.TILE_SIZE
	snake.add_to_group("enemies")
	snake.add_to_group("entities")
	main.add_child(snake)
	await main.combat_manager.handle_attack(snake, p)
	check("a water snake's bite poisons", p.has_status_effect("poison"))

	# Combat log speaks of the player in Japanese.
	var log_ui = root.get_node_or_null("LogUI")
	var found_english = false
	var mentions_you = false
	for m in log_ui.log_history:
		if "Player" in str(m): found_english = true
		if "あなた" in str(m): mentions_you = true
	check("combat log says あなた, not Player", mentions_you and not found_english, str(log_ui.log_history.slice(-3)))

func run_test():
	data_checks()
	glyph_checks()
	await status_checks()
	print("FAILURES: ", failures)
	quit(failures)
