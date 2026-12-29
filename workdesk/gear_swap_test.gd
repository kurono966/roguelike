extends SceneTree

# Swapping and comparing gear: one move puts a thing on and what it replaces
# away, by menu, key, mouse or keyboard carrying, and the comparison tells the
# truth about the result before it happens.

const R = Vector2i.RIGHT
const L = Vector2i.LEFT
var fails := 0
var main
var player
var gear
var inv
var turns := 0

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func thing(kind: int, shape: Array, stats := {}, ports := [], title := "品") -> BaseItem:
	var item = BaseItem.new("test_%d" % randi(), title, null, kind)
	item.shape.assign(shape)
	for stat in stats: item.set(stat, stats[stat])
	for port in ports: item.connectors.append({"cell": port[0], "direction": port[1], "color": port[2]})
	item.connectors_initialized = true
	if ports.is_empty(): item.connectors.append({"cell": shape[0], "direction": Vector2i.UP, "color": "yellow"})
	return item

func strip():
	inv.stop_carrying()
	gear.equipment_data.clear()
	gear.bag_data.clear()
	turns = 0

# Every cell of every grid names an item that is really there, and the reverse.
func sound() -> bool:
	for grid in [gear.equipment_data, gear.bag_data]:
		var held = 0
		for item in grid.items:
			for cell in item.shape:
				var at = item.grid_position + cell
				if grid.get_item_at(at.x, at.y) != item: return false
				held += 1
		for x in grid.size.x:
			for y in grid.size.y:
				if grid.get_item_at(x, y) != null: held -= 1
		if held != 0: return false
	return true

func press(code: int, shift := false):
	var event = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.shift_pressed = shift
	event.pressed = true
	root.push_input(event)
	for i in 2: await process_frame

func select(view, item):
	inv._set_active_view([inv.equipment_view, inv.bag_view, inv.floor_view].find(view))
	view.set_cursor_pos(item.grid_position + item.shape[0])

func full_equipment(except: Rect2i):
	for x in 6:
		for y in 6:
			if not except.has_point(Vector2i(x, y)): gear.equipment_data.place_item(thing(2, [Vector2i.ZERO]), x, y)

const COLUMN = [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2)]
const BLOCK = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]

func run():
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	main.set_process(false)
	player = main.player
	gear = player.equipment_component
	for n in get_nodes_in_group("items"): n.queue_free()
	# Turns are counted, not played out.
	for link in player.turn_end_triggered.get_connections(): player.turn_end_triggered.disconnect(link.callable)
	player.turn_end_triggered.connect(func(): turns += 1)
	var gui = root.get_node("GameUI")
	gui.toggle_ui()
	for i in 3: await process_frame
	inv = gui.unified_ui

	check_menu()
	check_drops()
	await check_keys()
	await check_carrying()
	await check_shifting()
	await check_comparison()
	await check_floor()
	await check_mouse()
	await check_real_drag()
	await check_turning_is_shown()
	print("GEAR_SWAP_TEST ", "passed" if fails == 0 else "FAILED %d" % fails)
	quit(1 if fails else 0)

# All that is worn goes one way as one: what is linked stays linked.
func check_shifting():
	strip()
	var worn = gear.equipment_data
	var blade = thing(0, COLUMN, {"attack": 5}, [[Vector2i.ZERO, R, "red"]], "剣")
	var guard = thing(2, BLOCK, {"defense": 3}, [[Vector2i.ZERO, L, "red"]], "盾")
	worn.place_item(blade, 1, 1)
	worn.place_item(guard, 2, 1)
	var links = ConnectorRules.find_links(worn).size()
	var strength = [player.attack_power, player.defense_power, player.max_hp]
	select(inv.equipment_view, guard)
	var said = root.get_node("LogUI").log_rich_label.get_parsed_text().length()
	await press(KEY_RIGHT, true)
	check("Shift and an arrow move all that is worn", blade.grid_position == Vector2i(2, 1) and guard.grid_position == Vector2i(3, 1) and sound(), "%s %s" % [blade.grid_position, guard.grid_position])
	check("the links stay, and what they give", links == 1 and ConnectorRules.find_links(worn).size() == 1 and strength == [player.attack_power, player.defense_power, player.max_hp])
	check("it takes no time and says nothing", turns == 0 and root.get_node("LogUI").log_rich_label.get_parsed_text().length() == said)
	check("the cursor goes along", inv.equipment_view.get_cursor_item() == guard)
	await press(KEY_RIGHT, true)
	check("on to the edge", guard.grid_position == Vector2i(4, 1))
	check("where the button to that side goes out", inv._shift_buttons[R].disabled and not inv._shift_buttons[L].disabled)
	await press(KEY_RIGHT, true)
	check("and no further", guard.grid_position == Vector2i(4, 1) and blade.grid_position == Vector2i(3, 1) and sound())
	inv._shift_buttons[L].pressed.emit()
	inv._shift_buttons[Vector2i.DOWN].pressed.emit()
	for i in 2: await process_frame
	check("the buttons do the same", blade.grid_position == Vector2i(2, 2) and sound() and turns == 0, str(blade.grid_position))
	var shown = inv.equipment_view.item_container.get_children().filter(func(c): return c.get("item") == blade)
	check("and it is drawn where it lies", shown.size() == 1 and shown[0].position == Vector2(2, 2) * inv.equipment_view.cell_size)
	# From the bag, with something in hand that needs the room.
	var axe = thing(0, [Vector2i.ZERO, Vector2i(1, 0)], {"attack": 1}, [], "斧")
	gear.bag_data.place_item(axe, 0, 0)
	select(inv.bag_view, axe)
	await press(KEY_LEFT, true)
	check("it works from the bag as well", blade.grid_position == Vector2i(1, 2) and inv.bag_view.get_cursor_item() == axe)
	await press(KEY_M)
	await press(KEY_LEFT, true)
	check("and with an item in hand", blade.grid_position == Vector2i(0, 2) and not inv.carried.is_empty())
	inv.stop_carrying()
	await press(KEY_LEFT)
	strip()
	check("with nothing on there is nothing to move", not inv.shift_equipment(R) and inv._shift_buttons.values().all(func(b): return b.disabled))

func check_menu():
	strip()
	var sword = thing(0, COLUMN, {"attack": 5})
	gear.bag_data.place_item(sword, 4, 0)
	inv.bag_view.on_item_right_click(sword)
	check("the menu puts gear on and leaves no ghost in the bag", sword in gear.equipment_data.items and gear.bag_data.items.is_empty() and sound(), str(sword.grid_position))
	check("it lies on the grid, not outside it", sword.grid_position.x >= 0)
	check("and it costs one turn", turns == 1, str(turns))
	inv.equipment_view.on_item_right_click(sword)
	check("the menu takes it off again", sword in gear.bag_data.items and gear.equipment_data.items.is_empty() and sound() and turns == 2)
	inv._on_context_menu_action("equip", sword) # as the keyboard's menu, without a source view
	check("the menu needs to know where the item lies", not sword in gear.equipment_data.items)
	inv.context_menu_source_view = inv.bag_view
	inv._on_context_menu_action("equip", sword)
	check("the keyboard's menu puts it on too", sword in gear.equipment_data.items and sound())

func check_drops():
	strip()
	var old = thing(0, COLUMN, {"attack": 3}, [], "古い剣")
	var fresh = thing(0, COLUMN, {"attack": 8}, [], "新しい剣")
	gear.equipment_data.place_item(old, 2, 1)
	gear.bag_data.place_item(fresh, 5, 0)
	var drag = {"item": fresh, "origin_grid": inv.bag_view, "rotation": 0}
	check("dropping onto worn gear is allowed", inv.equipment_view.preview_drop(drag, Vector2i(2, 1)))
	var label = inv.equipment_view._preview_label.text
	check("the preview tells who gives way and what changes", label.contains("古い剣 → 鞄") and label.contains("攻撃+5"), label.replace("\n", " / "))
	inv.equipment_view.drop_at(drag, Vector2i(2, 1))
	check("they change places", fresh.grid_position == Vector2i(2, 1) and fresh in gear.equipment_data.items and old in gear.bag_data.items and old.grid_position == Vector2i(5, 0) and sound(), str(old.grid_position))
	check("in one turn", turns == 1, str(turns))
	# From the equipment onto something in the bag: the same exchange.
	inv.bag_view.drop_at({"item": fresh, "origin_grid": inv.equipment_view, "rotation": 0}, Vector2i(5, 0))
	check("and back the other way", old in gear.equipment_data.items and old.grid_position == Vector2i(2, 1) and fresh in gear.bag_data.items and sound())
	# Dropping it where it was is not a move.
	turns = 0
	inv.equipment_view.drop_at({"item": old, "origin_grid": inv.equipment_view, "rotation": 0}, Vector2i(2, 1))
	check("putting it back where it was costs nothing", turns == 0)
	# One big thing over several small ones.
	strip()
	var plate = thing(1, BLOCK, {"defense": 6}, [], "板")
	for i in 3: gear.equipment_data.place_item(thing(2, [Vector2i.ZERO], {}, [], "輪%d" % i), i % 2, i / 2)
	gear.bag_data.place_item(plate, 0, 0)
	inv.equipment_view.drop_at({"item": plate, "origin_grid": inv.bag_view, "rotation": 0}, Vector2i(0, 0))
	check("several things give way at once", gear.equipment_data.items == [plate] and gear.bag_data.items.size() == 3 and sound())
	# No room for what is pushed out: nothing happens, and the preview says why.
	strip()
	var wall = thing(1, BLOCK, {"defense": 2}, [], "大盾")
	var pin = thing(2, [Vector2i.ZERO], {}, [], "指輪")
	gear.equipment_data.place_item(wall, 0, 0)
	gear.bag_data.place_item(pin, 0, 0)
	for x in 10:
		for y in 4:
			if Vector2i(x, y) != Vector2i.ZERO: gear.bag_data.place_item(thing(-1, [Vector2i.ZERO]), x, y)
	drag = {"item": pin, "origin_grid": inv.bag_view, "rotation": 0}
	check("no room for the old one: refused", not inv.equipment_view.preview_drop(drag, Vector2i(0, 0)) and inv.equipment_view._preview_label.text.contains("大盾"))
	check("and nothing moved", not inv.equipment_view.drop_at(drag, Vector2i(0, 0)) and wall in gear.equipment_data.items and pin in gear.bag_data.items and sound())
	# Rearranging worn gear: they trade places and nothing comes off.
	strip()
	var a = thing(2, [Vector2i.ZERO], {}, [], "甲")
	var b = thing(2, [Vector2i.ZERO], {}, [], "乙")
	gear.equipment_data.place_item(a, 0, 0)
	gear.equipment_data.place_item(b, 5, 5)
	inv.equipment_view.drop_at({"item": a, "origin_grid": inv.equipment_view, "rotation": 0}, Vector2i(5, 5))
	check("worn things trade places", a.grid_position == Vector2i(5, 5) and b.grid_position == Vector2i(0, 0) and sound())
	# Things to use never end up on the equipment grid.
	var potion = ItemDatabase.get_item_by_id("potion")
	gear.bag_data.place_item(potion, 0, 0)
	inv.bag_view.drop_at({"item": a, "origin_grid": inv.equipment_view, "rotation": 0}, Vector2i(0, 0))
	check("taking off onto a potion moves the potion aside", a in gear.bag_data.items and potion in gear.bag_data.items and sound())
	# HP is not lost to a moment without armour.
	strip()
	var coat = thing(1, BLOCK, {"max_hp": 20}, [], "古着")
	var robe = thing(1, BLOCK, {"max_hp": 20}, [], "新着")
	gear.equipment_data.place_item(coat, 0, 0)
	gear.bag_data.place_item(robe, 0, 0)
	player.hp = player.max_hp
	var hp = player.hp
	inv.equipment_view.drop_at({"item": robe, "origin_grid": inv.bag_view, "rotation": 0}, Vector2i(0, 0))
	check("changing armour does not cost HP", player.hp == hp and player.max_hp == hp, "%d of %d, was %d" % [player.hp, player.max_hp, hp])

func check_keys():
	strip()
	var old = thing(0, COLUMN, {"attack": 3}, [], "古い剣")
	var fresh = thing(0, COLUMN, {"attack": 8}, [], "新しい剣")
	full_equipment(Rect2i(0, 0, 1, 3))
	gear.equipment_data.place_item(old, 0, 0)
	gear.bag_data.place_item(fresh, 0, 0)
	select(inv.bag_view, fresh)
	await press(KEY_E)
	check("E swaps for the same kind when there is no room", fresh.grid_position == Vector2i(0, 0) and fresh in gear.equipment_data.items and old in gear.bag_data.items and sound())
	check("one key, one turn", turns == 1, str(turns))
	await press(KEY_E)
	check("E again takes the old one back", old in gear.equipment_data.items and fresh in gear.bag_data.items)
	select(inv.equipment_view, old)
	await press(KEY_E)
	check("E on worn gear takes it off", old in gear.bag_data.items and sound())
	# With room and a worn one: 1 adds, 2 exchanges.
	strip()
	gear.equipment_data.place_item(old, 0, 0)
	gear.bag_data.place_item(fresh, 0, 0)
	select(inv.bag_view, fresh)
	await press(KEY_2)
	check("2 follows the second line: the exchange", gear.equipment_data.items == [fresh] and old in gear.bag_data.items)
	select(inv.bag_view, old)
	await press(KEY_1)
	check("1 follows the first: both worn", gear.equipment_data.items.size() == 2 and gear.bag_data.items.is_empty() and sound())
	# The best free place is where the ports meet, turned if need be.
	strip()
	var anchor = thing(0, [Vector2i.ZERO], {}, [[Vector2i.ZERO, R, "red"]], "錨")
	var partner = thing(0, [Vector2i(0, 0), Vector2i(0, 1)], {}, [[Vector2i(0, 0), Vector2i.UP, "red"]], "杖")
	gear.equipment_data.place_item(anchor, 2, 2)
	gear.bag_data.place_item(partner, 0, 0)
	select(inv.bag_view, partner)
	await press(KEY_E)
	check("E links what it can", gear.get_connector_bonus().red == 1 and sound(), str(partner.grid_position))
	var potion = ItemDatabase.get_item_by_id("potion")
	gear.bag_data.place_item(potion, 0, 0)
	select(inv.bag_view, potion)
	turns = 0
	await press(KEY_E)
	check("E does nothing to a potion", potion in gear.bag_data.items and turns == 0)
	# The cursor steps over a whole item at once.
	strip()
	var wide = thing(1, BLOCK, {}, [], "鎧")
	gear.bag_data.place_item(wide, 0, 0)
	select(inv.bag_view, wide)
	await press(KEY_RIGHT)
	check("one step leaves a wide item", inv.bag_view.cursor_pos == Vector2i(2, 0), str(inv.bag_view.cursor_pos))
	inv.bag_view.set_cursor_pos(Vector2i(0, 1))
	await press(KEY_UP)
	check("and at the edge goes on to the next grid", inv.active_view_mode == inv.ActiveView.EQUIPMENT)

func check_carrying():
	strip()
	var old = thing(0, COLUMN, {"attack": 3}, [], "古い剣")
	var fresh = thing(0, COLUMN, {"attack": 8}, [], "新しい剣")
	gear.equipment_data.place_item(old, 3, 3)
	gear.bag_data.place_item(fresh, 3, 0)
	select(inv.bag_view, fresh)
	await press(KEY_M)
	check("M takes the item in hand", not inv.carried.is_empty() and inv.bag_view.preview_container.visible)
	await press(KEY_UP)
	check("up from the bag: over the equipment", inv.active_view_mode == inv.ActiveView.EQUIPMENT and inv.equipment_view.cursor_pos == Vector2i(3, 3), str(inv.equipment_view.cursor_pos))
	check("the preview is there and only there", inv.equipment_view.preview_container.visible and not inv.bag_view.preview_container.visible and inv.equipment_view._preview_label.text.contains("古い剣 → 鞄"))
	check("nothing has moved yet", fresh in gear.bag_data.items and turns == 0)
	var told: String = inv.compare.body.get_parsed_text()
	check("the comparison speaks of this very place", told.contains("ここに置くと") and told.contains("攻撃+5") and inv.compare.options.is_empty(), told.replace("\n", " / "))
	await press(KEY_ENTER)
	check("Enter puts it down and swaps", fresh in gear.equipment_data.items and fresh.grid_position == Vector2i(3, 3) and old in gear.bag_data.items and inv.carried.is_empty() and turns == 1 and sound())
	select(inv.equipment_view, fresh)
	await press(KEY_M)
	await press(KEY_R)
	await press(KEY_LEFT)
	await press(KEY_ENTER)
	check("R turns it in hand", fresh.get_width() == 3 and fresh.get_height() == 1 and fresh.grid_position == Vector2i(2, 3) and sound(), str(fresh.grid_position))
	turns = 0
	await press(KEY_M)
	await press(KEY_LEFT)
	await press(KEY_ESCAPE)
	check("and the comparison goes back to choices", inv.compare.body.get_parsed_text().contains("外す"))
	check("Esc puts it back without a turn", inv.carried.is_empty() and turns == 0 and fresh.grid_position == Vector2i(2, 3) and inv.visible and not inv.equipment_view.preview_container.visible)
	var potion = ItemDatabase.get_item_by_id("potion")
	gear.bag_data.place_item(potion, 0, 0)
	select(inv.bag_view, potion)
	await press(KEY_M)
	await press(KEY_UP)
	await press(KEY_ENTER)
	check("a potion cannot be put on; it stays in hand", not inv.carried.is_empty() and potion in gear.bag_data.items and turns == 0)
	inv.visible = false
	check("closing the screen lets go", inv.carried.is_empty())
	inv.visible = true
	await process_frame

func check_comparison():
	strip()
	player.strength = 1
	var old = thing(0, COLUMN, {"attack": 3}, [], "古い剣")
	var fresh = thing(0, COLUMN, {"attack": 8, "dexterity": 2}, [[Vector2i(0, 0), L, "red"]], "新しい剣")
	var ring = thing(2, [Vector2i.ZERO], {"max_hp": 5}, [[Vector2i.ZERO, R, "red"]], "指輪")
	gear.equipment_data.place_item(old, 1, 0)
	gear.equipment_data.place_item(ring, 0, 0)
	gear.bag_data.place_item(fresh, 0, 0)
	select(inv.bag_view, fresh)
	await process_frame
	var panel = inv.compare
	var text: String = panel.body.get_parsed_text()
	check("choosing an item compares it", text.contains("新しい剣") and text.contains("空いた所に足す") and text.contains("古い剣と入れ替え"), text.replace("\n", " / "))
	check("both ways are on offer", panel.options.size() == 2, str(panel.options.map(func(o): return o.label)))
	# Told before, true after: every number of every line.
	for choice in panel.options.size():
		var told = GearSwap.outcome(player, panel.options[choice].plan)
		var worn = gear.equipment_data.items.duplicate()
		var spots = worn.map(func(i): return [i.grid_position, i.shape.duplicate(), i.connectors.duplicate(true)])
		var bag_spot = fresh.grid_position
		var keep = [fresh.shape.duplicate(), fresh.connectors.duplicate(true)]
		inv.quick_move(fresh, inv.bag_view, choice)
		var real = GearSwap.measure(player, gear.equipment_data, gear.bag_data)
		check("line %d told the truth" % (choice + 1), str(told) == str(real) and real.attack == player.attack_power and real.max_hp == player.max_hp, "%s / %s" % [told, real])
		gear.equipment_data.clear()
		gear.bag_data.clear()
		for i in worn.size():
			worn[i].shape.assign(spots[i][1])
			worn[i].connectors.assign(spots[i][2])
			gear.equipment_data.place_item(worn[i], spots[i][0].x, spots[i][0].y)
		fresh.shape.assign(keep[0])
		fresh.connectors.assign(keep[1])
		gear.bag_data.place_item(fresh, bag_spot.x, bag_spot.y)
	var before = [player.attack_power, player.max_hp, gear.equipment_data.items.duplicate()]
	GearSwap.options(player, fresh, gear.bag_data, gear.bag_data)
	check("comparing changes nothing", before == [player.attack_power, player.max_hp, gear.equipment_data.items] and sound())
	select(inv.equipment_view, old)
	await process_frame
	text = panel.body.get_parsed_text()
	check("worn gear shows what taking it off costs", text.contains("装備中") and text.contains("外す") and text.contains("攻撃-3"), text.replace("\n", " / "))
	var potion = ItemDatabase.get_item_by_id("potion")
	gear.bag_data.place_item(potion, 5, 0)
	select(inv.bag_view, potion)
	await process_frame
	check("a potion shows its description", panel.body.get_parsed_text().contains(potion.name) and panel.options.is_empty())
	inv.bag_view.set_cursor_pos(Vector2i(9, 3))
	await process_frame
	check("an empty cell shows no old numbers", not panel.body.get_parsed_text().contains(potion.name) and panel.options.is_empty())
	# Fast enough to follow the cursor through a full set of gear.
	strip()
	for id in ["plate_armor", "round_shield", "long_sword", "life_ring", "ring", "goblin_arm", "leather_armor"]:
		var item = ItemDatabase.get_item_by_id(id)
		item.ensure_connectors()
		inv.quick_move(item, inv.bag_view) if gear.add_to_bag(item) else null
	var next = ItemDatabase.get_item_by_id("fire_sword")
	gear.add_to_bag(next)
	var started = Time.get_ticks_usec()
	for i in 5: GearSwap.options(player, next, gear.bag_data, gear.bag_data)
	var ms = (Time.get_ticks_usec() - started) / 5000.0
	print("  one comparison: %.1f ms with %d worn" % [ms, gear.equipment_data.items.size()])
	check("a comparison is quick", ms < 80.0, "%.1f ms" % ms)

func check_floor():
	strip()
	var old = thing(0, COLUMN, {"attack": 3}, [], "古い剣")
	var found = thing(0, COLUMN, {"attack": 8}, [], "落ちていた剣")
	full_equipment(Rect2i(0, 0, 1, 3))
	gear.equipment_data.place_item(old, 0, 0)
	for x in 10:
		for y in 4: gear.bag_data.place_item(thing(-1, [Vector2i.ZERO]), x, y)
	main.place_item_at_player(found)
	inv._refresh_floor_items()
	check("the thing underfoot is on the floor grid", found in inv.floor_view.grid_data.items)
	select(inv.floor_view, found)
	await press(KEY_E)
	check("with a full bag the old one is left on the floor", found in gear.equipment_data.items and not old in gear.equipment_data.items and not old in gear.bag_data.items and sound())
	check("and shows there", old in inv.floor_view.grid_data.items and not found in inv.floor_view.grid_data.items)
	check("only one of each remains", get_nodes_in_group("items").filter(func(n): return n.item_data in [old, found]).size() == 1)

	# A villager's thing, taken straight from the floor, is a theft like any other.
	strip()
	for n in get_nodes_in_group("items"): n.free()
	var goods = thing(0, COLUMN, {"attack": 9}, [], "村の剣")
	VillageLife.mark_owned(goods, "nobody", "村人")
	main.place_item_at_player(goods)
	inv._refresh_floor_items()
	inv.quick_move(goods, inv.floor_view)
	check("taking a villager's thing from the floor counts as taking it", goods in gear.equipment_data.items and not VillageLife.is_owned(goods) and goods.has_meta(VillageLife.STOLEN_AT))

func check_mouse():
	strip()
	var a = thing(0, COLUMN, {"attack": 3}, [], "甲")
	var b = thing(1, BLOCK, {"defense": 3}, [], "乙")
	gear.bag_data.place_item(a, 0, 0)
	gear.bag_data.place_item(b, 4, 1)
	select(inv.bag_view, a)
	await process_frame
	for child in inv.bag_view.item_container.get_children():
		if child.get("item") != b: continue
		var still = InputEventMouseMotion.new()
		child._gui_input(still)
		check("a resting mouse does not choose", inv.bag_view.get_cursor_item() == a)
		var move = InputEventMouseMotion.new()
		move.relative = Vector2(2, 0)
		move.position = Vector2(40, 40)
		child._gui_input(move)
		check("moving over an item chooses it", inv.bag_view.get_cursor_item() == b and inv.bag_view.cursor_pos == Vector2i(5, 2), str(inv.bag_view.cursor_pos))
		var drag = {"item": b, "origin_grid": inv.bag_view, "rotation": 0, "held": 3}
		check("the grabbed corner stays under the mouse", inv.equipment_view._drop_position(Vector2(3.5, 3.5) * 40, drag) == Vector2i(2, 2))
		check("near the edge it slides inside", inv.equipment_view._drop_position(Vector2(0.5, 0.5) * 40, drag) == Vector2i(0, 0))
		var click = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.double_click = true
		child._gui_input(click)
		break
	check("a double click puts it on", b in gear.equipment_data.items and a in gear.bag_data.items and sound())

func mouse_to(at: Vector2, from: Vector2):
	var move = InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	move.relative = at - from
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(move)
	await process_frame

func mouse_button(at: Vector2, down: bool):
	var click = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = at
	click.global_position = at
	click.pressed = down
	click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(click)
	await process_frame

# Picked up with real mouse events, then handed to the item under the pointer as
# the engine would: it takes the spot from the real pointer, which stays alone.
func check_real_drag():
	strip()
	var old = thing(0, COLUMN, {"attack": 3}, [], "古い剣")
	var fresh = thing(0, COLUMN, {"attack": 8}, [], "新しい剣")
	gear.equipment_data.place_item(old, 2, 2)
	gear.bag_data.place_item(fresh, 3, 0)
	for i in 3: await process_frame
	var start: Vector2 = inv.bag_view.get_global_transform() * (Vector2(3.5, 2.5) * inv.bag_view.cell_size) # held by its foot
	await mouse_button(start, true)
	await mouse_to(start + Vector2(0, -30), start)
	check("a mouse drag is under way", root.gui_is_dragging())
	var data = root.gui_get_drag_data()
	check("it knows which end is held", data is Dictionary and data.get("item") == fresh and data.get("held") == 2)
	var under = inv.equipment_view.item_container.get_children().filter(func(n): return n.get("item") == old)[0]
	var foot = Vector2(0.5, 2.5) * inv.equipment_view.cell_size
	check("worn gear lets it be dropped on it", under._can_drop_data(foot, data))
	await process_frame
	var told: String = inv.compare.body.get_parsed_text()
	check("dragging speaks of the place under the mouse", told.contains("ここに置くと") and told.contains("古い剣 → 鞄") and told.contains("攻撃+5"), told.replace("\n", " / "))
	under._drop_data(foot, data)
	await mouse_button(start + Vector2(0, -30), false)
	check("letting go over worn gear swaps them", gear.equipment_data.items == [fresh] and fresh.grid_position == Vector2i(2, 2) and gear.bag_data.items == [old] and turns == 1 and sound(), "%s %s turns %d" % [gear.equipment_data.items.map(func(i): return i.name), fresh.grid_position, turns])
	check("and nothing is left in the air", not root.gui_is_dragging() and not inv.equipment_view.preview_container.visible)

func note_of(data) -> String:
	var note = data.preview.note
	return note.text if note != null else ""

func ghost_note() -> String:
	for child in inv.equipment_view.preview_container.get_children():
		if "note" in child and not child.is_queued_for_deletion(): return child.note.text if child.note else ""
	return "-"

# That gear can be turned, and when it is worth it, is said where one looks.
func check_turning_is_shown():
	strip()
	# Worn: a block whose red port looks right. In the bag: a sword whose red port
	# looks up, so it links only when turned to look left.
	var worn = thing(1, [Vector2i.ZERO], {"defense": 1}, [[Vector2i.ZERO, R, "red"]], "胸当て")
	var sword = thing(0, COLUMN, {"attack": 5}, [[Vector2i.ZERO, Vector2i.UP, "red"]], "剣")
	gear.equipment_data.place_item(worn, 1, 3)
	gear.bag_data.place_item(sword, 3, 0)
	for i in 3: await process_frame
	var cs: int = inv.bag_view.cell_size
	var start: Vector2 = inv.bag_view.get_global_transform() * (Vector2(3.5, 0.5) * cs)
	await mouse_button(start, true)
	await mouse_to(start + Vector2(0, -30), start)
	var data = root.gui_get_drag_data()
	check("a dragged sword says it can be turned", data is Dictionary and note_of(data) == "R / ホイールで回す", str(note_of(data)))
	var eq = inv.equipment_view
	var beside = Vector2(2.5, 3.5) * eq.cell_size
	eq._can_drop_data(beside, data)
	check("where turning would link it, it says so", note_of(data) == "回すと接続（R / ホイール）", note_of(data))
	eq._can_drop_data(Vector2(5.5, 0.5) * eq.cell_size, data)
	check("elsewhere it does not", note_of(data) == "R / ホイールで回す", note_of(data))
	eq._can_drop_data(beside, data)
	data.rotation = 3
	data.preview.set_turns(3)
	eq._can_drop_data(beside, data)
	check("once it links there is nothing to promise", eq._links_made(eq._preview_plan).size() == 1 and note_of(data) == "R / ホイールで回す", note_of(data))
	data.rotation = 0
	eq._can_drop_data(beside, data)
	inv.bag_view._can_drop_data(Vector2(5.5, 0.5) * cs, data)
	check("the bag promises nothing", note_of(data) == "R / ホイールで回す", note_of(data))
	await mouse_button(start + Vector2(0, -30), false)
	for i in 2: await process_frame

	# With the keyboard.
	strip()
	gear.equipment_data.place_item(worn, 1, 3)
	gear.equipment_data.place_item(sword, 2, 3)
	select(inv.equipment_view, sword)
	await press(KEY_M)
	check("in hand it says the same", ghost_note() == "回すと接続（R）", ghost_note())
	await press(KEY_R, true)
	check("turned the right way it links", eq._links_made(eq._preview_plan).size() == 1 and ghost_note() == "Rで回す", ghost_note())
	await press(KEY_ESCAPE)
	var potion = ItemDatabase.get_item_by_id("potion").duplicate(true)
	gear.bag_data.place_item(potion, 0, 0)
	select(inv.bag_view, potion)
	await press(KEY_M)
	var silent = true
	for child in inv.bag_view.preview_container.get_children(): if "note" in child and child.note != null: silent = false
	check("a potion has no sides to turn", silent and not potion.can_turn())
	await press(KEY_ESCAPE)

	# The promise is kept, and never forgotten: any layout, any place.
	var rng = RandomNumberGenerator.new()
	rng.seed = 5
	var kept = 0; var wrong = []
	for n in 400:
		strip()
		for k in 4:
			var shape = [[Vector2i.ZERO], [Vector2i.ZERO, R], [Vector2i.ZERO, R, Vector2i.DOWN]][rng.randi() % 3]
			var piece = thing(1, shape, {}, [[shape[rng.randi() % shape.size()], [Vector2i.UP, R, Vector2i.DOWN, L][rng.randi() % 4], ["red", "blue"][rng.randi() % 2]]])
			var at = Vector2i(rng.randi() % 5, rng.randi() % 5)
			if gear.equipment_data.can_place_item(piece, at.x, at.y): gear.equipment_data.place_item(piece, at.x, at.y)
		var one = thing(0, COLUMN, {}, [[COLUMN[rng.randi() % 3], [L, R][rng.randi() % 2], ["red", "blue"][rng.randi() % 2]]])
		gear.bag_data.place_item(one, 0, 0)
		var held = rng.randi() % 3
		var moving = {"item": one, "origin_grid": inv.bag_view, "click_grid_offset": Vector2i.ZERO, "held": held, "rotation": 0}
		var spot = (Vector2(rng.randi() % 6, rng.randi() % 6) + Vector2(0.5, 0.5)) * eq.cell_size
		var fits = eq._can_drop_data(spot, moving)
		var linked = fits and not eq._links_made(eq._preview_plan).is_empty()
		var pushed = eq._preview_plan.displaced.map(func(d): return d.item) if fits else []
		var promised = eq._links_if_turned
		var found = false
		for t in [1, 2, 3]:
			moving.rotation = t
			if eq._can_drop_data(spot, moving) and eq._preview_plan.displaced.all(func(d): return pushed.has(d.item)) and not eq._links_made(eq._preview_plan).is_empty(): found = true
		if promised: kept += 1
		if promised != (found and not linked): wrong.append(n)
		eq.clear_preview()
	check("the promise is true every time it is made, and made every time it is true (%d of 400)" % kept, wrong.is_empty() and kept > 10, str(wrong))

	# The menu.
	strip()
	gear.bag_data.place_item(sword, 2, 0)
	gear.bag_data.place_item(potion, 0, 0)
	for i in 3: await process_frame
	var offered = func(item, where):
		var menu = load("res://ui/context_menu.tscn").instantiate()
		root.add_child(menu)
		menu.show_context_menu(item, Vector2.ZERO, where)
		var texts = range(menu.item_count).map(func(i): return menu.get_item_text(i))
		menu.free()
		return "回す（R）" in texts
	check("the menu offers it for what can be turned", offered.call(sword, "inventory") and offered.call(sword, "equipment") and not offered.call(potion, "inventory") and not offered.call(sword, "floor"))
	var lying = inv.bag_view.item_container.get_children().filter(func(c): return c.get("item") == sword)[0]
	lying._menu_cell = Vector2i(0, 1)
	var wide = sword.get_width()
	lying._on_context_action("turn", sword)
	for i in 3: await process_frame
	check("the mouse's menu turns it", sword.get_width() != wide and turns == 1 and sound(), "%d turns %d" % [sword.get_width(), turns])
	inv._on_context_menu_action("turn", sword)
	check("so does the keyboard's", sword.get_width() == wide and sound())

	# However often it is turned: one turn.
	strip()
	var axe = thing(0, COLUMN, {"attack": 2}, [], "斧")
	sword = thing(0, COLUMN, {"attack": 5}, [], "別の剣") # the other one is still being turned
	gear.equipment_data.place_item(sword, 1, 1)
	gear.equipment_data.place_item(axe, 4, 2)
	select(inv.equipment_view, sword)
	for i in 5: await press(KEY_R)
	check("turning on and on costs one turn", turns == 1 and sound(), "turns %d" % turns)
	select(inv.equipment_view, axe)
	await press(KEY_R)
	check("another item costs its own", turns == 2 and sound(), "turns %d" % turns)
	check("the cursor stays on what is turned", inv.equipment_view.get_cursor_item() == axe)
	select(inv.equipment_view, sword)
	await press(KEY_R)
	check("even where there is no room to turn it about the cursor", inv.equipment_view.get_cursor_item() == sword, "%s %s" % [inv.equipment_view.cursor_pos, sword.grid_position])
	check("and time has passed for the first", turns == 3 and sound(), "turns %d" % turns)
	await press(KEY_E)
	check("(taken off)", turns == 4 and sword in gear.bag_data.items, "turns %d" % turns)
	select(inv.bag_view, sword)
	await press(KEY_R)
	check("anything else done in between ends it", turns == 5 and sound(), "turns %d" % turns)
