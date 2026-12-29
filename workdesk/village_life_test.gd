extends SceneTree

# Villages: varied layouts whose buildings are all reachable, each with an
# owner and belongings; taking a belonging in the owner's sight may turn them
# hostile, and walking over one never takes it.

var failures := 0
var main
const C = MapDefinitions.CellType

func _initialize(): call_deferred("run_test")

func check(label: String, ok: bool, detail := ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func walkable(cell: int, locked_ok: bool) -> bool:
	if cell in [C.FLOOR, C.GRASS, C.ASH, C.PLANK_FLOOR, C.DOOR_CLOSED, C.DOOR_OPEN, C.STAIRS, C.STAIRS_GOLD, C.STAIRS_BLUE]:
		return true
	return locked_ok and cell == C.DOOR_LOCKED

func reach(map: Array, start: Vector2i, locked_ok: bool) -> Dictionary:
	var seen = {start: true}
	var queue = [start]
	var head = 0
	while head < queue.size():
		var p: Vector2i = queue[head]
		head += 1
		for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var n = p + d
			if n.x < 0 or n.y < 0 or n.x >= 50 or n.y >= 50 or seen.has(n):
				continue
			if walkable(map[n.x][n.y], locked_ok):
				seen[n] = true
				queue.append(n)
	return seen

func generation_checks():
	var styles = {}
	var shortfalls = 0
	var without_inn = 0
	var unreachable_owner = 0
	var unreachable_item = 0
	var bad_spots = 0
	var total_buildings = 0
	var maps = 80
	var samples = {}
	for i in range(maps):
		var gen = DungeonGenerator.new()
		var res = gen.generate_map(0, 0, MapDefinitions.WorldCell.VILLAGE, null, false)
		gen.free()
		var village: Dictionary = res.get("village", {})
		var style = str(village.get("style", ""))
		styles[style] = styles.get(style, 0) + 1
		if not samples.has(style): samples[style] = res
		var map: Array = res.map_data
		var buildings: Array = village.get("buildings", [])
		total_buildings += buildings.size()
		if buildings.size() < VillageBuilder.STYLES[style].required.size():
			shortfalls += 1
		if not buildings.any(func(b): return b.kind == "inn"): without_inn += 1
		var start = Vector2i(25, 25)
		var open = reach(map, start, false)
		var open_locked = reach(map, start, true)
		for b in buildings:
			if map[b.owner_cell.x][b.owner_cell.y] != C.PLANK_FLOOR: bad_spots += 1
			if not open.has(b.owner_cell): unreachable_owner += 1
			for c in b.item_cells:
				if map[c.x][c.y] != C.PLANK_FLOOR: bad_spots += 1
				if not open_locked.has(c): unreachable_item += 1
	print("styles: ", styles, "  buildings/village: %.1f" % (float(total_buildings) / maps))
	check("all five village styles occur", styles.size() == 5, str(styles.keys()))
	check("villages get their required buildings (>=90%)", shortfalls <= maps / 10, "short %d of %d" % [shortfalls, maps])
	check("hardly any village is without a bed for the night", without_inn <= maps / 20, "%d of %d" % [without_inn, maps])
	check("owner and item spots are indoor floor", bad_spots == 0, str(bad_spots))
	check("every owner can be reached from the square", unreachable_owner == 0, str(unreachable_owner))
	check("every belonging can be reached (locked doors by lockpick)", unreachable_item == 0, str(unreachable_item))
	render_sheet(samples)

func render_sheet(samples: Dictionary):
	var scale = 6
	var keys = samples.keys()
	keys.sort()
	var img = Image.create(50 * scale * keys.size() + 10 * (keys.size() - 1), 50 * scale, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.1, 0.1, 0.1))
	var colors = {
		C.WALL: Color(0.45, 0.45, 0.5), C.WOOD_WALL: Color(0.55, 0.33, 0.15), C.FLOOR: Color(0.62, 0.55, 0.4),
		C.GRASS: Color(0.3, 0.55, 0.25), C.ASH: Color(0.75, 0.73, 0.68), C.PLANK_FLOOR: Color(0.8, 0.62, 0.38),
		C.WATER: Color(0.2, 0.4, 0.85), C.DOOR_CLOSED: Color(0.9, 0.5, 0.1), C.DOOR_LOCKED: Color(0.9, 0.1, 0.9),
		C.TREE: Color(0.1, 0.35, 0.12), C.TREE_FRUIT: Color(0.45, 0.6, 0.1), C.ROCK: Color(0.3, 0.3, 0.3),
	}
	for k in range(keys.size()):
		var res = samples[keys[k]]
		var ox = k * (50 * scale + 10)
		for x in 50:
			for y in 50:
				var col = colors.get(res.map_data[x][y], Color(1, 1, 1))
				img.fill_rect(Rect2i(ox + x * scale, y * scale, scale, scale), col)
		for b in res.village.buildings:
			img.fill_rect(Rect2i(ox + b.owner_cell.x * scale + 1, b.owner_cell.y * scale + 1, scale - 2, scale - 2), Color(1, 0.1, 0.1))
			for c in b.item_cells:
				img.fill_rect(Rect2i(ox + c.x * scale + 2, c.y * scale + 2, scale - 4, scale - 4), Color(1, 1, 0.2))
	img.save_png("res://workdesk/village_styles.png")
	print("sheet order: ", keys)

func spawn_owner(grid: Vector2i, tag: String, anger: float) -> Node:
	var npc = main._spawn_single_npc(EnemyDatabase.get_enemy_def("villager"), Vector2(grid) * main.TILE_SIZE)
	npc.owner_tag = tag
	npc.theft_anger = anger
	npc.visible = true
	return npc

func owned_potion(tag: String) -> BaseItem:
	var item: BaseItem = ItemDatabase.get_item_by_id("potion").duplicate(true)
	VillageLife.mark_owned(item, tag, "村人")
	return item

func game_checks():
	root.size = Vector2i(1152, 768)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame

	# The starting village is lived in.
	var residents = 0
	for n in get_nodes_in_group("npcs"):
		if n.owner_tag != "": residents += 1
	var owned = 0
	for it in get_nodes_in_group("items"):
		if "item_data" in it and VillageLife.is_owned(it.item_data): owned += 1
	check("starting village has resident owners", residents >= 3, str(residents))
	check("starting village has owned belongings", owned >= 3, str(owned))
	var cache_key = "village_life_test"
	main._save_current_floor_to_cache_with_key(cache_key)
	var cached_tags = 0
	for nd in main._floor_caches[cache_key].npcs:
		if str(nd.get("owner_tag", "")) != "" and nd.get("home_rect", Rect2i()).size != Vector2i.ZERO: cached_tags += 1
	check("floor cache keeps owner tag and home", cached_tags == residents, "%d/%d" % [cached_tags, residents])

	# A clean field for controlled thefts.
	for n in get_nodes_in_group("npcs"): n.free()
	for it in get_nodes_in_group("items"): it.free()
	for e in get_nodes_in_group("enemies"): e.free()
	for x in range(8, 30):
		for y in range(8, 20):
			main._map_data[x][y] = C.FLOOR
			main._height_data[x][y] = ElevationMap.NORMAL
	main._setup_pathfinding()
	var p = Vector2i(14, 12)
	main.player.position = Vector2(p) * main.TILE_SIZE

	# 1. Seen by an angry owner: hostile.
	var o1 = spawn_owner(Vector2i(12, 12), "t1", 1.0)
	var i1 = owned_potion("t1")
	check("owned item is not auto-picked", i1.auto_pickup_ignored)
	main.player.pickup_item(i1)
	check("seen theft (anger 1.0) turns owner hostile", o1.is_in_group("enemies") and not o1.is_npc)
	check("taken item is no longer owned", not VillageLife.is_owned(i1) and not i1.auto_pickup_ignored)

	# 2. Seen by a forgiving owner: only a warning, then a second theft angers.
	var o2 = spawn_owner(Vector2i(12, 14), "t2", 0.0)
	var r2 = VillageLife.on_item_taken(main, owned_potion("t2"))
	check("first seen theft (anger 0) is a warning", r2 == "warned" and o2.is_npc and o2.affection == -20, "%s aff %d" % [r2, o2.affection])
	o2.theft_anger = 0.85
	var r2b = VillageLife.on_item_taken(main, owned_potion("t2"))
	check("repeat theft raises the chance (0.85+0.2)", r2b == "hostile" and not o2.is_npc, r2b)

	# 3. Behind a wall the owner sees nothing.
	for y in range(8, 20): main._map_data[17][y] = C.WALL
	var o3 = spawn_owner(Vector2i(19, 12), "t3", 1.0)
	var r3 = VillageLife.on_item_taken(main, owned_potion("t3"))
	check("unseen theft leaves owner calm", r3 == "unseen" and o3.is_npc, r3)

	# 4. Owner far away (out of sight range).
	for y in range(8, 20): main._map_data[17][y] = C.FLOOR
	var o4 = spawn_owner(Vector2i(28, 18), "t4", 1.0)
	o4.position = Vector2(28, 18) * main.TILE_SIZE
	var r4 = VillageLife.on_item_taken(main, owned_potion("t4"))
	check("owner beyond sight range does not notice", r4 == "unseen" and o4.is_npc, "%s dist %.1f" % [r4, Vector2(p).distance_to(Vector2(28, 18))])

	# 5. Walking onto an owned item leaves it; G picks it up and is judged.
	var o5 = spawn_owner(Vector2i(10, 10), "t5", 1.0)
	var i5 = owned_potion("t5")
	var wi = main.WorldItemScene.instantiate()
	wi.position = Vector2(p + Vector2i(1, 0)) * main.TILE_SIZE
	wi.set_item(i5)
	wi.add_to_group("items")
	wi.add_to_group("entities")
	main.add_child(wi)
	await main._try_move_character(main.player, Vector2.RIGHT)
	for i in 3: await process_frame
	var here = main.tile_map.local_to_map(main.player.position)
	check("player stepped onto the item tile", here == p + Vector2i(1, 0), str(here))
	check("walking over an owned item leaves it on the floor", is_instance_valid(wi) and not wi.is_queued_for_deletion() and VillageLife.is_owned(i5))
	await main._handle_pickup()
	for i in 3: await process_frame
	check("G pickup takes it and the owner reacts", not VillageLife.is_owned(i5) and not o5.is_npc)

	# 6. Residents keep to their building.
	var o6 = spawn_owner(Vector2i(24, 14), "t6", 0.5)
	o6.home_rect = Rect2i(10, 10, 5, 5)
	var dirs = [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT, Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]
	var back = VillageLife.homebound_directions(main, o6, dirs)
	check("a stray resident heads home", not back.is_empty() and back[0].x < 0, str(back))
	o6.position = Vector2(12, 12) * main.TILE_SIZE
	var ok_inside = true
	for i in 30:
		for d in VillageLife.homebound_directions(main, o6, dirs):
			if not o6.home_rect.grow(1).has_point(Vector2i(12, 12) + Vector2i(d)): ok_inside = false
	check("a resident at home wanders only around it", ok_inside)

func run_test():
	generation_checks()
	await game_checks()
	print("FAILURES: ", failures)
	quit(failures)
