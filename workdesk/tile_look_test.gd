extends SceneTree

# What is drawn is what is there: only stairs look like stairs, all of them do,
# and both routines that draw the map show every kind of ground the same way.

const C = MapDefinitions.CellType
const STAIRS = [C.STAIRS, C.STAIRS_UP, C.STAIRS_GOLD, C.STAIRS_BLUE, C.STAIRS_GREEN, C.STAIRS_RED, C.STAIRS_PURPLE]
const DRAWN_OVER = [C.STAIRS_BLUE, C.STAIRS_GREEN, C.STAIRS_RED, C.STAIRS_PURPLE] # a sprite on the floor tile
const AT = Vector2i(26, 24)
const SIDES = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var fails := 0
var main

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func picture(atlas: Image, index: int) -> PackedByteArray:
	return atlas.get_region(Rect2i(index * 32, 0, 32, 32)).get_data()

func overlays() -> int:
	return get_nodes_in_group("fire_overlays").filter(func(n): return n is Sprite2D and not n.is_queued_for_deletion() and n.position == Vector2(AT) * 32 + Vector2(16, 16)).size()

# Tile and number of sprites over it, in view or remembered, by one of the routines.
func drawn(routine: Callable, in_view: bool) -> Array:
	main._visible_tiles[AT.x][AT.y] = in_view
	main._explored_tiles[AT.x][AT.y] = true
	routine.call()
	var tile = main.tile_map.get_cell_atlas_coords(main.LAYER_VISIBLE, AT).x if in_view else main.memory_tile_map.get_cell_atlas_coords(0, AT).x
	return [tile, overlays()]

func run():
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	main.set_process(false)
	main._floor_caches.clear()
	main._change_floor(2, 5)
	for i in 5: await process_frame
	main._traps.clear()
	for x in range(15, 35): for y in range(15, 35): main._map_data[x][y] = C.FLOOR
	# Only the tile looked at is drawn.
	for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT:
		main._visible_tiles[x][y] = false
		main._explored_tiles[x][y] = false
	var atlas = main.tile_map.tile_set.get_source(0).texture.get_image()
	var stair_pictures = [17, 35, 44, 45, 77, 79].map(func(i): return picture(atlas, i))
	var differ = []
	var false_stairs = []
	var hidden_stairs = []
	for name in C:
		var kind = C[name]
		main._map_data[AT.x][AT.y] = kind
		for mask in 16:
			for i in 4: main._map_data[AT.x + SIDES[i].x][AT.y + SIDES[i].y] = kind if mask & (1 << i) else C.FLOOR
			for in_view in [true, false]:
				if mask > 0 and mask < 15 and not in_view: continue
				var a = drawn(main._draw_map, in_view)
				var b = drawn(main.visibility_manager.draw_map, in_view)
				if a != b: differ.append("%s %d: %s %s" % [name, mask, a, b])
				for look in [a, b]:
					var like_stairs = picture(atlas, look[0]) in stair_pictures
					if not kind in STAIRS and (like_stairs or look[1] > 0): false_stairs.append("%s %d" % [name, mask])
					if kind in STAIRS and not like_stairs and not (kind in DRAWN_OVER and look[1] == 1): hidden_stairs.append("%s %d" % [name, mask])
		await process_frame
		for step in SIDES: main._map_data[AT.x + step.x][AT.y + step.y] = C.FLOOR
	check("both routines draw every kind of ground alike", differ.is_empty(), str(differ.slice(0, 6)))
	check("nothing but stairs looks like stairs", false_stairs.is_empty(), str(false_stairs.slice(0, 6)))
	check("all stairs look like stairs", hidden_stairs.is_empty(), str(hidden_stairs.slice(0, 6)))
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
