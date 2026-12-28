extends SceneTree

var failures = 0

func check(ok: bool, message: String):
	if not ok:
		failures += 1
		push_error(message)

func _initialize():
	call_deferred("run_test")

func active_gases() -> Array:
	return get_nodes_in_group("gas_overlays").filter(func(node): return not node.is_queued_for_deletion())

# Which sides of its tile the rim runs along; "+" is a mere corner.
func rims(main, at: Vector2i) -> String:
	main._draw_map()
	for overlay in active_gases():
		if not overlay.has_meta("rims") or Vector2i(overlay.position / 32) != at: continue
		var sides = ""
		for rim in overlay.get_meta("rims"):
			if rim.size.x == rim.size.y: sides += "+"
			elif rim.size.x == 32: sides += "N" if rim.position.y == 0 else "S"
			else: sides += "W" if rim.position.x == 0 else "E"
			check(Rect2(0, 0, 32, 32).encloses(rim), "The rim must stay on the tile that has the gas")
		return sides
	return "none"

func check_rims(main):
	for x in range(20, 32):
		for y in range(20, 32):
			main._map_data[x][y] = main.CellType.FLOOR
			main._visible_tiles[x][y] = true
			main._explored_tiles[x][y] = true
	var gas = main._poison_gas_tiles
	var lay = func(tiles: Array):
		gas.clear()
		for at in tiles: gas[at] = {"density": 1, "turns_remaining": 5}
	var a = Vector2i(25, 25)
	var r = Vector2i.RIGHT
	var d = Vector2i.DOWN
	lay.call([a])
	check(rims(main, a) == "NESW", "A tile alone is rimmed all around: " + rims(main, a))
	lay.call([a, a + r])
	check(rims(main, a) == "NSW" and rims(main, a + r) == "NES", "No rim within the cloud: %s %s" % [rims(main, a), rims(main, a + r)])
	lay.call([a, a + r, a + d])
	check(rims(main, a) == "N+W", "The rim passes the inner corner: " + rims(main, a))
	lay.call([a, a + r, a + d, a + r + d])
	check(rims(main, a) == "NW", "And not where the cloud goes on: " + rims(main, a))
	# What cannot be seen must look the same whether there is gas or not.
	main._visible_tiles[26][25] = false
	lay.call([a])
	var without = rims(main, a)
	lay.call([a, a + r])
	check(without == "NSW" and rims(main, a) == without, "Gas out of sight is given away: %s %s" % [without, rims(main, a)])
	main._map_data[26][25] = main.CellType.WALL
	lay.call([a])
	check(rims(main, a) == "NESW", "A wall that is known ends the cloud: " + rims(main, a))

func run_test():
	var main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	await process_frame
	main._is_on_world_map = false
	main._steam_tiles.clear()
	main._poison_gas_tiles.clear()
	for x in range(main.MAP_WIDTH):
		for y in range(main.MAP_HEIGHT):
			main._visible_tiles[x][y] = false
			main._explored_tiles[x][y] = false
	for x in range(25, 28):
		main._map_data[x][25] = main.CellType.GRASS if x != 26 else main.CellType.FLOOR
		main._visible_tiles[x][25] = x != 27
		main._explored_tiles[x][25] = true
		main._height_data[x][25] = x - 25
		main._poison_gas_tiles[Vector2i(x, 25)] = {"density": 2, "turns_remaining": 3}
	main._steam_tiles[Vector2i(25, 25)] = {"density": 1, "turns_remaining": 3}
	for alternate in [false, true]:
		if alternate:
			main.visibility_manager.map_data = main._map_data
			main.visibility_manager.visible_tiles = main._visible_tiles
			main.visibility_manager.explored_tiles = main._explored_tiles
			main.visibility_manager.draw_map()
		else:
			main._draw_map()
		var overlays = active_gases()
		check(overlays.size() == 3, "Both renderers must draw grass/floor gas and steam, hiding unseen gas")
		var poison = overlays.filter(func(node): return node.has_meta("rims"))
		check(poison.size() == 2, "Only the poison has a rim")
		for overlay in poison:
			var at = Vector2i(overlay.position / 32)
			check(overlay.position == Vector2(at) * 32 and main._poison_gas_tiles.has(at), "The haze must lie exactly on its tile")
			check(overlay.material.light_mode == CanvasItemMaterial.LIGHT_MODE_UNSHADED, "The haze must be as plain in the dark")
		for overlay in overlays:
			check(overlay.z_index > 1 and overlay.z_index < 4, "Gas must render above grass and below items")
			check(overlay.position != Vector2(27, 25) * 32, "Unseen gas leaked")
	check_rims(main)
	main._poison_gas_tiles.clear()
	main._steam_tiles.clear()
	main._draw_map()
	check(active_gases().is_empty(), "Expired gas remained visible")
	print("GAS_VISIBILITY_TEST failures=", failures)
	quit(1 if failures else 0)
