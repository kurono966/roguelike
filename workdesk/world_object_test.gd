extends SceneTree

# Wilderness objects: placement per biome, pixel art, using them with Enter,
# regrowth, visibility memory, and their state surviving the area cache and
# the save-file serialization.
#   godot --headless --path . --script res://workdesk/world_object_test.gd

const Defs = preload("res://world/world_object_defs.gd")
const WorldCell = MapDefinitions.WorldCell
const C = MapDefinitions.CellType

var failures := 0
var main

func _initialize(): call_deferred("run_test")

func check(label: String, ok: bool, detail := ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func last_logs(n := 4) -> String:
	var log_ui = root.get_node_or_null("LogUI")
	if not log_ui: return ""
	var h = log_ui.log_history
	var out = []
	for i in range(maxi(0, h.size() - n), h.size()):
		out.append(str(h[i].get("text", h[i])) if h[i] is Dictionary else str(h[i]))
	return " | ".join(out)

func player_grid() -> Vector2i:
	return main.tile_map.local_to_map(main.player.position)

func obj_of(kind: String):
	for obj in main.world_objects.objects:
		if obj.get_kind() == kind: return obj
	return null

func run_test():
	root.size = Vector2i(1152, 768)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	for e in get_nodes_in_group("enemies"): e.free()

	check_art()
	check_placement()
	await check_interactions()
	check_visibility()
	check_serialize_roundtrip()
	await check_area_cache()

	print("FAILURES %d" % failures)
	quit(1 if failures else 0)

func check_art():
	var bad = []
	for key in Defs.ART:
		var rows: Array = Defs.ART[key]
		if rows.size() != (22 if key == "star_gate" else 16): bad.append("%s rows=%d" % [key, rows.size()])
		for row in rows:
			if (row as String).length() != 16: bad.append("%s width" % key)
			for ch in (row as String):
				if ch != "." and ch != "P" and ch != "p" and not Defs.PALETTE.has(ch): bad.append("%s char %s" % [key, ch])
	check("art rows are 16x16 (the star gate is higher) with known colours", bad.is_empty(), str(bad))
	var missing = []
	for kind in Defs.DEFS:
		if not Defs.ART.has(kind): missing.append(kind)
		for spent in [false, true]:
			var tex = Defs.get_texture(kind, 0, spent)
			if tex == null or tex.get_width() != 16: missing.append("%s tex" % kind)
	check("every kind has art and a texture", missing.is_empty(), str(missing))
	var used = {}
	for family in Defs.FAMILIES.values():
		for d in family.decor: used[d[0]] = true
		for p in family.places: used[p[0]] = true
	var orphan = []
	for kind in Defs.DEFS:
		if not used.has(kind) and not Defs.is_furniture(kind) and kind != "star_gate": orphan.append(kind)
	check("every kind appears in some biome", orphan.is_empty(), str(orphan))

func check_placement():
	var biomes = [WorldCell.GRASS, WorldCell.FOREST, WorldCell.DEEP_FOREST, WorldCell.DESERT, WorldCell.ROCKLAND,
		WorldCell.SWAMP, WorldCell.SNOWLAND, WorldCell.COAST, WorldCell.ANOMALY_ZONE, WorldCell.ROAD, WorldCell.DUNGEON, WorldCell.WASTELAND]
	var seen_kinds = {}
	var problems = []
	var interactive_total = 0
	var samples = 0
	for biome in biomes:
		for round in 6:
			var generator = DungeonGenerator.new()
			var result = generator.generate_map(0, 0, biome, main, false)
			generator.free()
			var entries: Array = result.get("world_objects", [])
			var map_data: Array = result["map_data"]
			var arrival: Rect2i = (result["rooms"][0] as Rect2i).grow(3)
			samples += 1
			if entries.size() < 6: problems.append("biome %d only %d objects" % [biome, entries.size()])
			var cells = {}
			for e in entries:
				var cell = Vector2i(e.x, e.y)
				seen_kinds[e.kind] = true
				if Defs.is_interactive(e.kind): interactive_total += 1
				if cells.has(cell): problems.append("two objects on %s" % cell)
				cells[cell] = true
				if cell.x < 1 or cell.y < 1 or cell.x >= 49 or cell.y >= 49: problems.append("%s on the edge %s" % [e.kind, cell])
				if arrival.has_point(cell): problems.append("%s in arrival area %s" % [e.kind, cell])
				var tile = map_data[cell.x][cell.y]
				match Defs.DEFS[e.kind].spot:
					"rock", "solid_rock":
						if tile != C.ROCK: problems.append("%s not on rock" % e.kind)
					"solid_water":
						if tile != C.WATER: problems.append("%s not on water" % e.kind)
					_:
						if not tile in Defs.OPEN_GROUND: problems.append("%s on blocked tile %d" % [e.kind, tile])
	check("placement rules hold across %d areas" % samples, problems.is_empty(), str(problems.slice(0, 6)))
	check("areas average 2+ usable objects", interactive_total >= samples * 2, "%d over %d areas" % [interactive_total, samples])
	check("variety: 18+ kinds seen", seen_kinds.size() >= 18, "%d: %s" % [seen_kinds.size(), seen_kinds.keys()])
	var generator = DungeonGenerator.new()
	var village = generator.generate_map(0, 0, WorldCell.VILLAGE, main, false)
	generator.free()
	check("villages get no wilderness objects", village.get("world_objects", []).is_empty())

	# Converting a cell for a stele/well never closes a passage: all 8 neighbours were open.
	var map = []
	for x in 50:
		map.append([])
		for y in 50: map[x].append(C.GRASS)
	for y in 50: map[25][y] = C.TREE # a wall with one gap at (25, 30)
	map[25][30] = C.GRASS
	var rng = RandomNumberGenerator.new()
	rng.seed = 7
	var spots = Defs._collect_spots(map, [Rect2i(0, 0, 1, 1)])
	check("the only gap in a wall is never a solid spot", not spots.solid_rock.has(Vector2i(25, 30)) and not spots.solid_rock.has(Vector2i(24, 30)))

func setup_objects(entries: Array):
	main.world_objects.load_generated(entries)
	main.visibility_manager.calculate_fov()

func check_interactions():
	var player = main.player
	var g = player_grid()
	var right = g + Vector2i(1, 0)
	var left = g + Vector2i(-1, 0)
	var up = g + Vector2i(0, -1)
	var wm = main.world_objects

	# Chest beside the player: gold and an item, then it stays empty.
	setup_objects([{"kind": "chest", "x": right.x, "y": right.y, "variant": 0}])
	var chest = obj_of("chest")
	check("adjacent chest is the Enter target", wm.find_interaction_target() == chest)
	var gold0 = player.gold
	var bag0 = player.inventory.get_all_items().size() if player.get("inventory") and player.inventory.has_method("get_all_items") else -1
	var used_turn = await wm.interact(chest)
	check("opening a chest spends a turn and pays gold", used_turn and player.gold > gold0, "gold %d->%d | %s" % [gold0, player.gold, last_logs(3)])
	check("chest is spent and drawn open", wm.is_spent(chest) and chest.spent)
	var gold1 = player.gold
	var again = await wm.interact(chest)
	check("an empty chest gives nothing and costs no turn", not again and player.gold == gold1)
	check("spent chest leaves the IN SIGHT list", not wm.get_visible_usable().has(chest))

	# Object under the player beats one beside them; herbs heal and regrow.
	setup_objects([{"kind": "herb", "x": g.x, "y": g.y, "variant": 0}, {"kind": "berry_bush", "x": right.x, "y": right.y, "variant": 0}])
	var herb = obj_of("herb")
	check("object underfoot is preferred", wm.find_interaction_target() == herb)
	player.hp = 1
	player.apply_effect("poison", {"duration": 5, "damage": 1})
	await wm.interact(herb)
	check("herb heals and cures poison", player.hp > 1 and not player.has_status_effect("poison"), "hp %d" % player.hp)
	check("herb is waiting to regrow", wm.is_spent(herb) and int(herb.entry.ready_turn) > main._turn_count)
	main._turn_count = int(herb.entry.ready_turn)
	wm.refresh_visibility()
	check("herb regrows after its cooldown", not wm.is_spent(herb) and not herb.spent)

	# Mushrooms are eaten (gone); campfire restores; signpost and old stele readings are free.
	setup_objects([{"kind": "mushroom", "x": right.x, "y": right.y, "variant": 0}])
	await wm.interact(obj_of("mushroom"))
	check("a mushroom is gone once eaten", obj_of("mushroom") == null and wm.objects.is_empty())

	setup_objects([{"kind": "campfire", "x": right.x, "y": right.y, "variant": 0}])
	player.hp = 1
	player.mp = 0
	await wm.interact(obj_of("campfire"))
	check("campfire restores HP and MP", player.hp > 1 and player.mp > 0, "hp %d mp %d" % [player.hp, player.mp])
	check("burnt-out campfire turns its light off", obj_of("campfire").spent and not obj_of("campfire")._light.enabled)

	setup_objects([{"kind": "signpost", "x": right.x, "y": right.y, "variant": 0}, {"kind": "stele", "x": left.x, "y": left.y, "variant": 2}])
	var turn0 = main._turn_count
	var read = await wm.interact(obj_of("signpost"))
	check("reading a signpost is free and points somewhere", not read and main._turn_count == turn0 and last_logs(1).contains("道標"), last_logs(1))
	main._explored_tiles[45][45] = false
	await wm.interact(obj_of("stele"))
	check("first stele reading maps the area", main._explored_tiles[45][45] == true and obj_of("stele").entry.get("revealed", false))
	var turn1 = main._turn_count
	var reread = await wm.interact(obj_of("stele"))
	check("re-reading a stele is free", not reread and main._turn_count == turn1 and last_logs(1).contains("石碑"), last_logs(1))

	# Enter key, through the real input path.
	setup_objects([{"kind": "bones", "x": up.x, "y": up.y, "variant": 0}])
	var key = InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	main.world_objects._input(key)
	for i in 30:
		await process_frame
		if obj_of("bones").entry.get("used", false): break
	check("Enter beside bones searches them", obj_of("bones").entry.get("used", false), last_logs(2))
	check("action lock is released afterwards", not main._is_processing_action)

	# Decor is look-only.
	setup_objects([{"kind": "flowers", "x": right.x, "y": right.y, "variant": 2}])
	check("decor is not an Enter target", wm.find_interaction_target() == null)
	check("decor has a tooltip", wm.describe(obj_of("flowers")).contains("野の花"))

func check_visibility():
	var wm = main.world_objects
	var far = Vector2i(5, 5)
	setup_objects([{"kind": "chest", "x": far.x, "y": far.y, "variant": 0}])
	var chest = obj_of("chest")
	main._visible_tiles[far.x][far.y] = false
	wm.refresh_visibility()
	check("an unseen object stays hidden", not chest.visible)
	main._visible_tiles[far.x][far.y] = true
	wm.refresh_visibility()
	check("a seen object is shown and discovered", chest.visible and chest.entry.discovered and chest.modulate == Color.WHITE)
	main._visible_tiles[far.x][far.y] = false
	wm.refresh_visibility()
	check("out of sight it is remembered, dimmed", chest.visible and chest.modulate != Color.WHITE)
	check("remembered objects bypass the scene darkness", chest.material is CanvasItemMaterial and chest.material.light_mode == CanvasItemMaterial.LIGHT_MODE_UNSHADED)
	main._is_on_world_map = true
	wm.refresh_visibility()
	check("hidden on the world map", not chest.visible)
	main._is_on_world_map = false
	wm.refresh_visibility()

func check_serialize_roundtrip():
	var wm = main.world_objects
	setup_objects([{"kind": "chest", "x": 6, "y": 6, "variant": 0}, {"kind": "well", "x": 8, "y": 6, "variant": 0}])
	obj_of("chest").entry["used"] = true
	obj_of("well").entry["ready_turn"] = main._turn_count + 50
	var data = wm.serialize()
	wm.clear_all()
	check("clear_all empties the area", wm.objects.is_empty())
	wm.restore(data)
	check("restore brings objects back with their state",
		wm.objects.size() == 2 and obj_of("chest").entry.used and wm.is_spent(obj_of("well")))
	wm.restore([{"kind": "no_such_thing", "x": 1, "y": 1}])
	check("unknown kinds from old saves are skipped", wm.objects.is_empty())

func check_area_cache():
	# Walk into a wilderness area through the world map, loot something, leave and come back.
	var target = Vector2i(-1, -1)
	for x in main.MAP_WIDTH:
		for y in main.MAP_HEIGHT:
			var cell = main._world_map_data[x][y]
			var enterable = BiomeDefinitions.get_biome_data(cell).get("walkable", true) # highland/mountain are not
			if target.x < 0 and enterable and Defs.family_of(cell) in ["meadow", "forest", "rock", "cold", "wet", "dry"]:
				target = Vector2i(x, y)
	check("world has a wilderness area", target.x >= 0)
	if target.x < 0: return
	main._zoom_out_to_world_map()
	for i in 3: await process_frame
	check("leaving an area forgets its objects", main.world_objects.objects.is_empty())
	main._world_player_pos = target
	main._zoom_in_to_local_map()
	for i in 3: await process_frame
	for e in get_nodes_in_group("enemies"): e.free()
	var wm = main.world_objects
	check("zoomed into the area", not main._is_on_world_map)
	check("a wilderness area has objects", wm.objects.size() > 0, "%d" % wm.objects.size())
	if wm.objects.is_empty(): return
	var before = wm.serialize()
	var marked = wm.objects[0]
	marked.entry["used"] = true
	marked.entry["ready_turn"] = 99999
	var marked_cell = marked.get_grid()
	var tile_before = main._map_data[marked_cell.x][marked_cell.y]
	main._zoom_out_to_world_map()
	for i in 3: await process_frame
	main._world_player_pos = target
	main._zoom_in_to_local_map()
	for i in 3: await process_frame
	var back = wm.object_at(marked_cell)
	check("returning restores the same objects", wm.objects.size() == before.size(), "%d vs %d" % [wm.objects.size(), before.size()])
	check("and remembers what was used", back != null and back.entry.get("used", false) and int(back.entry.get("ready_turn", 0)) == 99999)
	check("terrain under objects survives the trip", main._map_data[marked_cell.x][marked_cell.y] == tile_before)
