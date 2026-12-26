extends SceneTree

# A thing lies on exactly the tile it was put on, however it got there, and
# everything that asks "what is on this tile?" gets the right answer.

const T = 32
const UP = Vector2i.UP
var C = MapDefinitions.CellType
var fails := 0
var main
var home := Vector2i(30, 30)

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func item(id := "potion") -> BaseItem: return ItemDatabase.get_item_by_id(id)
func things() -> Array: return get_nodes_in_group("items").filter(func(n): return not n.is_queued_for_deletion())
func cells() -> Array: return things().map(func(n): return main.tile_map.local_to_map(n.position))
func stand(cell: Vector2i): main.player.position = Vector2(cell) * T

func arena():
	for n in get_nodes_in_group("items"): n.free()
	for x in range(20, 41):
		for y in range(20, 41): main._map_data[x][y] = C.FLOOR
	stand(home)

func run():
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	main.set_process(false)
	main._change_floor(2, 0)
	for i in 3: await process_frame
	for e in get_nodes_in_group("enemies") + get_nodes_in_group("npcs"): e.free()
	main._traps.clear()

	arena()
	main.place_item_at_player(item())
	var lying = main.get_item_at_player_position()
	check("a thing put down is underfoot", lying != null and lying.position == Vector2(home) * T, str(cells()))
	stand(home + UP)
	check("and not on the tile above", main.get_item_at_player_position() == null and main.get_item_at_grid(home + UP) == null)
	stand(home)

	# Everything put down on one spot spreads over free tiles, nearest first.
	for i in 4: main.place_item_at_player(item())
	var around = cells()
	check("five things take five tiles", around.size() == 5 and around.all(func(c): return around.count(c) == 1), str(around))
	check("right next to it", around.all(func(c): return absi(c.x - home.x) + absi(c.y - home.y) <= 1), str(around))

	# Nothing jumps over a wall, even when that would be nearer.
	arena()
	for y in range(20, 41):
		main._map_data[home.x + 1][y] = C.WALL
		main._map_data[home.x - 1][y] = C.WALL
	for i in 5: main.place_item_at_player(item())
	check("in a corridor they stay in the corridor", cells().size() == 5 and cells().all(func(c): return c.x == home.x), str(cells()))
	arena()
	for step in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]: main._map_data[home.x + step.x][home.y + step.y] = C.WALL
	for i in 2: main.place_item_at_player(item())
	check("walled in, they share the tile", cells() == [home, home], str(cells()))

	# Thrown things land where they were thrown.
	arena()
	var stone = item("berry")
	var goal = home + Vector2i(3, 0)
	main.player.equipment_component.bag_data.clear()
	main.player.equipment_component.add_to_bag(stone)
	main.start_throw_targeting(stone)
	await main._execute_throw(Vector2(goal) * T + Vector2(16, 16))
	for i in 5: await process_frame
	var thrown = things().filter(func(n): return n.item_data == stone)
	check("a thrown thing lies where it fell", thrown.size() == 1 and thrown[0].position == Vector2(goal) * T and main.get_item_at_grid(goal) == thrown[0], str(cells()))

	# Leaving the floor and coming back.
	main.player.hp = main.player.max_hp
	arena()
	var kept = item("long_sword")
	main.spawn_world_item(kept, Vector2(home + Vector2i(2, 2)) * T)
	main._change_floor(3, 0)
	main._change_floor(2, 0)
	for i in 5: await process_frame
	var found = things().filter(func(n): return n.item_data and n.item_data.id == "long_sword" and main.tile_map.local_to_map(n.position) == home + Vector2i(2, 2))
	check("it is on the same tile after coming back", found.size() == 1 and found[0].position == Vector2(home + Vector2i(2, 2)) * T)
	arena()
	for n in get_nodes_in_group("items"): n.free()
	main._deserialize_world_item({"position_x": home.x * T, "position_y": home.y * T - 4, "item": root.get_node("SaveManager")._serialize_item(item())})
	check("an old save's thing is put straight", cells() == [home] and things()[0].position == Vector2(home) * T, str(cells()))

	# The inventory: refused only when something really is underfoot.
	var gui = root.get_node("GameUI")
	gui.toggle_ui()
	for i in 3: await process_frame
	var inv = gui.unified_ui
	var bag = main.player.equipment_component.bag_data
	bag.clear()
	for id in ["berry", "potion"]: main.player.equipment_component.add_to_bag(item(id))
	for link in main.player.turn_end_triggered.get_connections(): main.player.turn_end_triggered.disconnect(link.callable)
	stand(home + UP)
	inv._refresh_floor_items()
	var berry = bag.items[0]
	var drag = {"item": berry, "origin_grid": inv.bag_view, "rotation": 0}
	check("one tile above a thing the floor is free", inv.floor_view.preview_drop(drag, Vector2i.ZERO))
	inv.floor_view.drop_at(drag, Vector2i.ZERO)
	check("and takes what is put down", not berry in bag.items and main.get_item_at_player_position() != null and main.get_item_at_player_position().item_data == berry)
	var potion = bag.items[0]
	drag = {"item": potion, "origin_grid": inv.bag_view, "rotation": 0}
	check("a second one is shown as refused", not inv.floor_view.preview_drop(drag, Vector2i.ZERO) and inv.floor_view._preview_label.text.contains("足元に物がある"))
	inv.floor_view.drop_at(drag, Vector2i.ZERO)
	check("and stays in the bag", potion in bag.items and things().size() == 2)
	# With the keyboard: the same answer, and the comparison stays with what is held.
	inv._set_active_view(inv.ActiveView.BAG)
	inv.bag_view.set_cursor_pos(potion.grid_position)
	inv.pick_up_cursor_item()
	inv._set_active_view(inv.ActiveView.FLOOR)
	inv._show_carried()
	await process_frame
	var told: String = inv.compare.body.get_parsed_text()
	check("the comparison stays with the item in hand", told.contains(potion.name) and not told.contains(berry.name), told.replace("\n", " / "))
	check("the keyboard is refused too and keeps hold of it", not inv.put_down() and not inv.carried.is_empty() and potion in bag.items)
	inv.stop_carrying()
	print("ITEM_CELL_TEST ", "passed" if fails == 0 else "FAILED %d" % fails)
	quit(1 if fails else 0)
