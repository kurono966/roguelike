extends SceneTree

# The bag fits its things together again when a new one finds no gap although
# there are cells enough, and tidies up on request.

const BagPacking = preload("res://items/bag_packing.gd")
const Grid = preload("res://items/inventory_grid_data.gd")

var fails := 0

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func thing(cells: Array, id := "thing") -> BaseItem:
	var item = ItemDatabase.get_all_items()[0].duplicate(true)
	item.id = id
	item.display_name = id
	item.connectors.clear()
	var shape: Array[Vector2i] = []
	for cell in cells: shape.append(cell)
	item.shape = shape
	item.grid_position = Vector2i(-1, -1)
	return item

func bar(w: int, h: int, id := "bar") -> BaseItem:
	var cells = []
	for x in w: for y in h: cells.append(Vector2i(x, y))
	return thing(cells, id)

# Every thing exactly once, inside, none on top of another, and the grid agrees.
func sound(bag, count: int) -> bool:
	var seen = {}
	if bag.items.size() != count: return false
	for item in bag.items:
		for cell in item.shape:
			var at = item.grid_position + cell
			if seen.has(at) or at.x < 0 or at.y < 0 or at.x >= bag.size.x or at.y >= bag.size.y or bag.get_item_at(at.x, at.y) != item: return false
			seen[at] = true
	return true

func run():
	seed(3)
	# --- scattered crumbs leave no gap for a sword
	var bag = Grid.new(Vector2i(10, 4))
	for x in [1, 3, 5, 7, 9]:
		for y in [0, 2]: bag.place_item(thing([Vector2i.ZERO], "crumb"), x, y)
		bag.place_item(thing([Vector2i.ZERO], "crumb"), x - 1, 1)
		bag.place_item(thing([Vector2i.ZERO], "crumb"), x - 1, 3)
	var sword = bar(1, 4, "sword")
	check("no gap for the sword", bag.find_free_space(sword).x < 0)
	var changes = [0]
	bag.grid_changed.connect(func(): changes[0] += 1)
	check("it can be made", BagPacking.can_put(bag, sword) and sound(bag, 20) and changes[0] == 0)
	check("and is, in one change", BagPacking.put(bag, sword) and sound(bag, 21) and changes[0] == 1, str(changes[0]))
	check("the sword was not turned without need", sword.shape == bar(1, 4).shape)

	# --- turned only when it must be
	bag = Grid.new(Vector2i(10, 4))
	bag.place_item(bar(10, 3, "slab"), 0, 1)
	var pole = bar(1, 4, "pole")
	check("a pole lies down when it cannot stand", BagPacking.put(bag, pole) and sound(bag, 2) and pole.get_width() == 4)

	# --- what cannot fit
	bag = Grid.new(Vector2i(10, 4))
	for x in 10: bag.place_item(bar(1, 4), x, 0)
	var began = Time.get_ticks_msec()
	check("a full bag stays as it is", not BagPacking.put(bag, thing([Vector2i.ZERO])) and sound(bag, 10) and Time.get_ticks_msec() - began < 20)

	# --- real things, bags getting fuller until nothing goes in; compare with the first gap
	var plain = 0
	var packed = 0
	var slowest = 0
	var pool = ItemDatabase.get_all_items().filter(func(i): return i.shape.size() >= 2)
	for round_number in 12:
		var a = Grid.new(Vector2i(10, 4))
		var b = Grid.new(Vector2i(10, 4))
		var ok = true
		for i in 18:
			var item = pool.pick_random()
			var one = item.duplicate(true)
			one.grid_position = Vector2i(-1, -1)
			if a.find_free_space(one).x >= 0: a.add_item(one)
			var two = item.duplicate(true)
			two.grid_position = Vector2i(-1, -1)
			began = Time.get_ticks_msec()
			if b.find_free_space(two).x >= 0: b.add_item(two)
			else: BagPacking.put(b, two)
			slowest = maxi(slowest, Time.get_ticks_msec() - began)
			ok = ok and sound(b, b.items.size())
		if not ok: check("every bag stays sound", false)
		for item in a.items: plain += item.shape.size()
		for item in b.items: packed += item.shape.size()
	print("INFO cells used of 480: first gap %d, packed %d; slowest %d ms" % [plain, packed, slowest])
	check("packing makes use of more of the bag", packed > plain)
	check("and is quick enough not to be felt", slowest < 250, str(slowest))

	# --- tidying on request
	bag = Grid.new(Vector2i(10, 4))
	bag.place_item(bar(2, 2, "shell"), 7, 1)
	bag.place_item(bar(1, 4, "sword"), 4, 0)
	bag.place_item(thing([Vector2i.ZERO], "a"), 0, 3)
	bag.place_item(thing([Vector2i.ZERO], "b"), 9, 0)
	check("tidying brings things together", BagPacking.tidy(bag) and sound(bag, 4) and BagPacking._width_now(bag) == 2, str(BagPacking._width_now(bag)))
	check("a second time there is nothing left to do", not BagPacking.tidy(bag))
	check("an empty bag is no trouble", not BagPacking.tidy(Grid.new(Vector2i(10, 4))))

	# --- in the game
	var main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 10: await process_frame
	main.set_process(false)
	var gear = main.player.equipment_component
	gear.bag_data.clear()
	# Gear in the bag does nothing until it is worn.
	var keen = ItemDatabase.get_item_by_id("ring").duplicate(true)
	keen.effects = {"crit_bonus": 0.2}
	gear.bag_data.place_item(thing([Vector2i.ZERO], "crumb"), 5, 3)
	var plain_rate = main.player.crit_rate
	gear.bag_data.place_item(keen, 0, 0)
	check("a keen thing in the bag sharpens nothing", is_equal_approx(main.player.crit_rate, plain_rate - 0.05), "%s, not %s" % [main.player.crit_rate, plain_rate])
	gear.bag_data.remove_item(keen)
	gear.equipment_data.clear()
	check("it can be worn", gear.equipment_data.place_item(keen, 0, 0))
	var keen_rate = main.player.crit_rate
	keen.effects = {}
	check("worn it does", is_equal_approx(keen_rate, main.player.crit_rate + 0.2), "%s, %s" % [keen_rate, main.player.crit_rate])
	gear.equipment_data.remove_item(keen)
	gear.bag_data.clear()
	for x in [1, 3, 5, 7, 9]:
		for y in [0, 2]: gear.bag_data.place_item(thing([Vector2i.ZERO], "crumb"), x, y)
		gear.bag_data.place_item(thing([Vector2i.ZERO], "crumb"), x - 1, 1)
		gear.bag_data.place_item(thing([Vector2i.ZERO], "crumb"), x - 1, 3)
	check("picking up packs the bag", main.player.pickup_item(bar(1, 4, "sword")) and sound(gear.bag_data, 21))
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)
