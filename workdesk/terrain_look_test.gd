extends SceneTree

# The ground painted under the glyphs: it must know every tile, tell the player
# nothing that has not been seen, and leave no place easier to see in than
# another. Also the patches of shadow under creatures and things.

const Look = preload("res://world/terrain_look.gd")
const GroundShadow = preload("res://actors/ground_shadow.gd")
const Mimic = preload("res://actors/enemy/mimic.gd")
const C = MapDefinitions.CellType

var fails := 0
var main

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func painted() -> Image: return main.terrain_look.map_image

func kind_at(cell: Vector2i) -> int:
	var from = main.terrain_look.seen_material.get_shader_parameter("cells_from")
	return painted().get_pixelv(cell - Vector2i(from)).r8

func heat_at(cell: Vector2i) -> int:
	var from = main.terrain_look.seen_material.get_shader_parameter("cells_from")
	return painted().get_pixelv(cell - Vector2i(from)).g8

func redraw():
	main.visibility_manager.draw_map()
	await process_frame
	await process_frame

func run():
	# --- the script and the shader speak of the same kinds
	var source = FileAccess.get_file_as_string("res://assets/shaders/terrain_look.gdshaderinc")
	var script: Script = Look
	var constants = script.get_script_constant_map()
	var differ = []
	for kind in ["WALL", "FLOOR", "STAIRS", "WATER", "GRASS", "DOOR_SHUT", "DOOR_OPEN", "ICE", "LAVA", "ROAD", "ASH", "CRYSTAL", "PIT", "PLANK", "TREE", "ROCK", "WOOD_WALL", "SHALLOW", "LAND"]:
		if not "const int %s = %d;" % [kind, constants[kind]] in source: differ.append(kind)
	for laid in Look.Floor:
		if not "const int %s = %d;" % [laid, Look.Floor[laid]] in source: differ.append(laid)
	check("script and shader number the grounds alike", differ.is_empty(), str(differ))
	check("the shader holds a colour for every kind", "uniform vec3 ground[%d];" % Look.KINDS in source and Look.LAND + WorldMapTiles.LOOKS.size() <= Look.KINDS)

	# --- no place is darker than another
	var lumas = {}
	for place in Look.PLACES:
		var colors = Look.colors_of(place)
		for kind in [Look.FLOOR, Look.WALL]:
			var c = Color(colors[kind].x, colors[kind].y, colors[kind].z)
			lumas["%s %d" % [place, kind]] = snappedf(c.get_luminance(), 0.001)
	check("floors are equally bright everywhere", lumas.keys().filter(func(k): return k.ends_with(" 2")).all(func(k): return is_equal_approx(lumas[k], snappedf(Look.FLOOR_LUMA, 0.001))), str(lumas))
	check("so are walls", lumas.keys().filter(func(k): return k.ends_with(" 1")).all(func(k): return is_equal_approx(lumas[k], snappedf(Look.WALL_LUMA, 0.001))), str(lumas))

	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	check("the map is painted by the look", main.tile_map.material == main.terrain_look.seen_material and main.memory_tile_map.material == main.terrain_look.memory_material)

	# --- the surface reaches beyond its border
	check("on the surface the neighbours are included", main.terrain_look._size == Vector2i(150, 150) and main.terrain_look.seen_material.get_shader_parameter("cells_from") == Vector2(-50, -50))

	main._change_floor(3, 4)
	main.set_process(false)
	for i in 6: await process_frame
	check("a dungeon is exactly its own map", main.terrain_look._size == Vector2i(50, 50))
	check("the volcano has its own floor", main.terrain_look.seen_material.get_shader_parameter("floor_kind") == Look.Floor.BASALT)

	# --- every kind of ground, in view, remembered and unseen
	main._traps.clear()
	main.terrain_features.features.clear()
	for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT:
		main._map_data[x][y] = C.FLOOR
		main._visible_tiles[x][y] = false
		main._explored_tiles[x][y] = false
	var expected = {C.WALL: Look.WALL, C.FLOOR: Look.FLOOR, C.WATER: Look.WATER, C.GRASS: Look.GRASS, C.LAVA: Look.LAVA, C.ICE: Look.ICE, C.ASH: Look.ROAD, C.VOLCANIC_ASH: Look.ASH, C.CRYSTAL_FLOOR: Look.CRYSTAL, C.PIT: Look.PIT, C.PLANK_FLOOR: Look.PLANK, C.TREE: Look.TREE, C.TREE_FRUIT: Look.TREE, C.ROCK: Look.ROCK, C.WOOD_WALL: Look.WOOD_WALL, C.DOOR_CLOSED: Look.DOOR_SHUT, C.DOOR_LOCKED: Look.DOOR_SHUT, C.DOOR_OPEN: Look.DOOR_OPEN, C.STAIRS: Look.STAIRS, C.STAIRS_UP: Look.STAIRS, C.STAIRS_GOLD: Look.STAIRS, C.STAIRS_BLUE: Look.FLOOR}
	var i = 0
	for cell in expected:
		var at = Vector2i(5 + i * 2, 10)
		main._map_data[at.x][at.y] = cell
		main._map_data[at.x][at.y + 4] = cell
		main._map_data[at.x][at.y + 8] = cell
		main._explored_tiles[at.x][at.y] = true
		main._visible_tiles[at.x][at.y] = true
		main._explored_tiles[at.x][at.y + 4] = true
		i += 1
	await redraw()
	var wrong = []
	var told = []
	i = 0
	for cell in expected:
		var at = Vector2i(5 + i * 2, 10)
		if kind_at(at) != expected[cell] or kind_at(at + Vector2i(0, 4)) != expected[cell]: wrong.append(C.find_key(cell))
		if kind_at(at + Vector2i(0, 8)) != 0: told.append(C.find_key(cell))
		i += 1
	check("every ground is known, seen or remembered", wrong.is_empty(), str(wrong))
	check("what was never seen stays unknown", told.is_empty() and kind_at(Vector2i(40, 40)) == 0, str(told))
	check("molten rock is hot, water is not", heat_at(Vector2i(5 + expected.keys().find(C.LAVA) * 2, 10)) == Look.HOT and heat_at(Vector2i(5 + expected.keys().find(C.WATER) * 2, 10)) == 0)

	# --- shallows and fire
	for x in range(20, 24):
		main._explored_tiles[x][30] = true
		main._visible_tiles[x][30] = true
	main._map_data[23][30] = C.GRASS
	main.terrain_features.add(Vector2i(20, 30), "shallow")
	main.terrain_features.add(Vector2i(21, 32), "shallow") # not seen
	main._burning_grass[Vector2i(23, 30)] = 4
	await redraw()
	check("shallow water is painted as water one can wade", kind_at(Vector2i(20, 30)) == Look.SHALLOW and kind_at(Vector2i(21, 30)) == Look.FLOOR)
	check("unseen shallows are not given away", kind_at(Vector2i(21, 32)) == 0)
	check("a burning tile glows", heat_at(Vector2i(23, 30)) == Look.HOT)
	main._burning_grass.clear()
	await redraw()
	check("and stops when it is out", heat_at(Vector2i(23, 30)) == 0)

	# --- shadows under creatures and things
	var hero = main.player.get_node("Sprite2D")
	check("the player stands on a shadow", hero.has_node(GroundShadow.NAME) and hero.get_node(GroundShadow.NAME).show_behind_parent)
	var foes = get_nodes_in_group("enemies").filter(func(e): return not e.disguised)
	check("so does every creature", not foes.is_empty() and foes.all(func(e): return e.get_node("Sprite2D").has_node(GroundShadow.NAME) and not e.has_node(GroundShadow.NAME)))
	var lying = get_nodes_in_group("items").filter(func(n): return n is WorldItem and n.item_data)
	check("a thing lies on one", not lying.is_empty() and lying.all(func(n): return n.has_node(GroundShadow.NAME)))
	if not lying.is_empty():
		var fake = Mimic.spawn(main, main.find_nearest_empty_cell(Vector2i(30, 30)), lying[0].item_data)
		if fake == null: fake = Mimic.hidden_in(main)[0]
		await process_frame
		var a = fake.get_node_or_null(GroundShadow.NAME)
		var b = lying[0].get_node(GroundShadow.NAME)
		check("a false thing cannot be told by its shadow", a != null and a.texture == b.texture and a.position == b.position and a.modulate == b.modulate and not fake.get_node("Sprite2D").has_node(GroundShadow.NAME))
		Mimic.reveal(fake)
		await process_frame
		check("once found out it stands on its own", not fake.has_node(GroundShadow.NAME) and fake.get_node("Sprite2D").has_node(GroundShadow.NAME))

	# --- the world map
	main.set_process(true)
	main._change_floor(0, 0) if main.current_floor != 0 else null
	for k in 6: await process_frame
	main._zoom_out_to_world_map()
	for k in 10: await process_frame
	var lands = 0
	for x in 50: for y in 50: if painted().get_pixel(x, y).r8 >= Look.LAND: lands += 1
	check("the world map is all land and sea", lands == 2500, str(lands))
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
