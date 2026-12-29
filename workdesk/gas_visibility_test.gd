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

# Which sides of its tile the rim runs along; "+" is a mere corner, small letters
# are the sides where it is dotted.
func rims(main, at: Vector2i) -> String:
	main._draw_map()
	for overlay in active_gases():
		if Vector2i(overlay.position / 32) != at: continue
		var rim_node = overlay.get_node_or_null("Rim")
		check((rim_node != null) == not (overlay.get_meta("rims") + overlay.get_meta("dotted")).is_empty(), "What is rimmed has a rim to blink")
		if rim_node: check("TIME" in rim_node.material.shader.code and overlay.material != rim_node.material, "The rim blinks by the clock, the haze stays")
		var sides = ""
		for rim in overlay.get_meta("rims"):
			if rim.size.x == rim.size.y: sides += "+"
			elif rim.size.x == 32: sides += "N" if rim.position.y == 0 else "S"
			else: sides += "W" if rim.position.x == 0 else "E"
			check(Rect2(0, 0, 32, 32).encloses(rim), "The rim must stay on the tile that has the gas")
		for rim in overlay.get_meta("dotted"):
			if rim.size.x == 32: sides += "n" if rim.position.y == 0 else "s"
			else: sides += "w" if rim.position.x == 0 else "e"
		return sides
	return "none"

func check_rims(main, gas: Dictionary):
	for x in range(20, 32):
		for y in range(20, 32):
			main._map_data[x][y] = main.CellType.FLOOR
			main._visible_tiles[x][y] = true
			main._explored_tiles[x][y] = true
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
	check(without == "NSWe" and rims(main, a) == without, "Gas out of sight is given away: %s %s" % [without, rims(main, a)])
	# From within a cloud that hides what lies behind it, the rim still closes.
	main._visible_tiles[24][25] = false
	lay.call([a - r, a, a + r])
	check(rims(main, a) == "NSew", "The outline has a gap: " + rims(main, a))
	main._visible_tiles[24][25] = true
	main._map_data[26][25] = main.CellType.WALL
	lay.call([a])
	check(rims(main, a) == "NESW", "A wall that is known ends the cloud: " + rims(main, a))
	gas.clear()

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
		check(overlays.filter(func(node): return node.get_meta("gas") == "poison").size() == 2, "Two tiles of poison, one of steam")
		for overlay in overlays:
			var at = Vector2i(overlay.position / 32)
			var tiles = main._poison_gas_tiles if overlay.get_meta("gas") == "poison" else main._steam_tiles
			check(overlay.position == Vector2(at) * 32 and tiles.has(at), "The haze must lie exactly on its tile")
			check(overlay.material.light_mode == CanvasItemMaterial.LIGHT_MODE_UNSHADED, "The haze must be as plain in the dark")
		for overlay in overlays:
			check(overlay.z_index > 1 and overlay.z_index < 4, "Gas must render above grass and below items")
			check(overlay.position != Vector2(27, 25) * 32, "Unseen gas leaked")
	main._poison_gas_tiles.clear()
	main._steam_tiles.clear()
	check_rims(main, main._poison_gas_tiles)
	check_rims(main, main._steam_tiles)
	for tiles in [main._poison_gas_tiles, main._steam_tiles]: tiles[Vector2i(22, 22)] = {"density": 1, "turns_remaining": 5}
	main._draw_map()
	var turns = active_gases().map(func(node): return node.get_node("Rim").material.get_shader_parameter("late"))
	check(turns.size() == 2 and turns[0] != turns[1], "Where two gases mix their rims light up by turns: %s" % [turns])
	main._poison_gas_tiles.clear()
	main._steam_tiles.clear()
	main._draw_map()
	check(active_gases().is_empty(), "Expired gas remained visible")
	print("GAS_VISIBILITY_TEST failures=", failures)
	quit(1 if failures else 0)
