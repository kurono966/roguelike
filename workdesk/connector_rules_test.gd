extends SceneTree

# Connector rules (links, prism ports, resonance, harmony) and the equipment
# screen built on them: rotation by key and while dragging, the drop preview
# that predicts links, and the summary/stat texts.
#   godot --headless --path . --script res://workdesk/connector_rules_test.gd

const R = Vector2i.RIGHT
const L = Vector2i.LEFT
const U = Vector2i.UP
const D = Vector2i.DOWN

var failures := 0
var main

func _initialize(): call_deferred("run_test")

func check(label: String, ok: bool, detail := ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func gear(cells: Array, ports: Array, name := "試験装備") -> BaseItem:
	var item = BaseItem.new("test_gear", name, null, EquipmentSlot.EquipmentType.WEAPON)
	item.shape.assign(cells)
	for p in ports:
		item.connectors.append({"cell": p[0], "direction": p[1], "color": p[2]})
	item.connectors_initialized = true
	return item

func pair(color_a: String, color_b: String) -> InventoryGridData:
	var grid = InventoryGridData.new(Vector2i(6, 6))
	grid.place_item(gear([Vector2i.ZERO], [[Vector2i.ZERO, R, color_a]]), 0, 0)
	grid.place_item(gear([Vector2i.ZERO], [[Vector2i.ZERO, L, color_b]]), 1, 0)
	return grid

func run_test():
	check_rules()
	check_generator()
	root.size = Vector2i(1152, 768)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 10: await process_frame
	main.set_process(false)
	check_stats_flow()
	await check_inventory_ui()
	print("FAILURES %d" % failures)
	quit(1 if failures else 0)

func check_rules():
	check("same colours link", ConnectorRules.find_links(pair("red", "red")).size() == 1)
	check("different colours do not", ConnectorRules.find_links(pair("red", "blue")).is_empty())
	var prism_links = ConnectorRules.find_links(pair("prism", "blue"))
	check("prism links with any colour and lends it", prism_links.size() == 1 and prism_links[0].color == "blue")
	var double_prism = ConnectorRules.count_links(ConnectorRules.find_links(pair("prism", "prism")))
	check("prism to prism links but gives no colour", double_prism.total == 1 and double_prism.blue == 0 and double_prism.red == 0)
	var facing_away = InventoryGridData.new(Vector2i(6, 6))
	facing_away.place_item(gear([Vector2i.ZERO], [[Vector2i.ZERO, U, "red"]]), 0, 1)
	facing_away.place_item(gear([Vector2i.ZERO], [[Vector2i.ZERO, L, "red"]]), 1, 1)
	check("ports must face each other", ConnectorRules.find_links(facing_away).is_empty())

	# Tiers: 2 links -> I, 4 -> II (II replaces I); harmony when all four colours link.
	check("resonance steps", ConnectorRules.resonance_tier(1) == 0 and ConnectorRules.resonance_tier(2) == 1 and ConnectorRules.resonance_tier(3) == 1 and ConnectorRules.resonance_tier(4) == 2)
	var blue1 = ConnectorRules.effects({"blue": 2})
	var blue2 = ConnectorRules.effects({"blue": 4})
	check("blue resonance I adds max HP", blue1.max_hp == 5 and blue1.defense == 2, str(blue1))
	check("blue resonance II replaces I", blue2.max_hp == 12 and blue2.defense == 4 + 2, str(blue2))
	var red2 = ConnectorRules.effects({"red": 2}, {"red": 1})
	check("red edges scale with affinity, resonance adds penetration", red2.attack == 4 and is_equal_approx(red2.penetration_bonus, 0.10), str(red2))
	var mixed = ConnectorRules.effects({"red": 1, "blue": 1, "yellow": 1, "purple": 1})
	check("four colours give harmony", ConnectorRules.has_harmony({"red": 1, "blue": 1, "yellow": 1, "purple": 1}) and is_equal_approx(mixed.hit_bonus, 0.03 + 0.05) and is_equal_approx(mixed.crit_bonus, 0.03 + 0.05))
	check("three colours do not", not ConnectorRules.has_harmony({"red": 3, "blue": 1, "yellow": 1}))
	check("stat text", ConnectorRules.format_stats({"attack": 2, "penetration_bonus": 0.1, "max_hp": 0}) == "攻撃+2 貫通+10%", ConnectorRules.format_stats({"attack": 2, "penetration_bonus": 0.1}))
	var next = ConnectorRules.describe_color("red", 3)
	check("next tier hint", next.tier == 1 and next.needed == 1 and next.next.contains("赤共鳴Ⅱ"), next.next)

	# A chain of three items: two links, one group; hypothetical placement.
	var grid = InventoryGridData.new(Vector2i(6, 6))
	var a = gear([Vector2i.ZERO], [[Vector2i.ZERO, R, "red"]])
	var b = gear([Vector2i.ZERO, Vector2i(1, 0)], [[Vector2i.ZERO, L, "red"], [Vector2i(1, 0), R, "red"]])
	var c = gear([Vector2i.ZERO], [[Vector2i.ZERO, L, "red"]])
	grid.place_item(a, 0, 0)
	grid.place_item(b, 1, 0)
	check("preview finds the link a drop would make", ConnectorRules.find_links(grid, null, c, Vector2i(3, 0)).size() == 2 and grid.items.size() == 2)
	grid.place_item(c, 3, 0)
	var links = ConnectorRules.find_links(grid)
	check("each seam counted once", links.size() == 2)
	var groups = ConnectorRules.groups(links)
	check("linked items form one group", groups.size() == 1 and groups[0].size() == 3)
	check("moving an item away (preview) drops its link", ConnectorRules.find_links(grid, c, c, Vector2i(3, 3)).size() == 1)

	# Rotation copies never touch the original.
	var l_shape = gear([Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)], [[Vector2i(0, 0), U, "blue"]])
	var turned = ConnectorRules.rotated_copy(l_shape, 1)
	check("rotated copy turns", turned.connectors[0].direction == R and turned.shape != l_shape.shape)
	check("original untouched", l_shape.connectors[0].direction == U and l_shape.shape[0] == Vector2i(0, 0))
	check("four turns come back", ConnectorRules.rotated_copy(l_shape, 4).shape == l_shape.shape)

func check_generator():
	var base = ItemDatabase.get_item_by_id("long_sword")
	var prisms = 0
	for i in 20:
		var item = base.duplicate(true)
		item.rarity = EquipmentGenerator.Rarity.LEGENDARY
		var rng = RandomNumberGenerator.new()
		rng.seed = i
		EquipmentGenerator._generate_connectors(item, rng)
		for port in item.connectors:
			if port.color == ConnectorRules.PRISM: prisms += 1
		if item.connectors[0].color == ConnectorRules.PRISM: prisms -= 100
	check("legendary gear carries one prism port (never the first)", prisms == 20, "%d" % prisms)
	var common = base.duplicate(true)
	common.rarity = EquipmentGenerator.Rarity.COMMON
	EquipmentGenerator._generate_connectors(common, RandomNumberGenerator.new())
	check("common gear has no prism", common.connectors.size() == 1 and common.connectors[0].color != ConnectorRules.PRISM)

func clear_equipment(eq: EquipmentComponent):
	for item in eq.equipment_data.items.duplicate(): eq.equipment_data.remove_item(item)
	for item in eq.bag_data.items.duplicate(): eq.bag_data.remove_item(item)

func check_stats_flow():
	var player = main.player
	var eq: EquipmentComponent = player.equipment_component
	clear_equipment(eq)
	var hp_before = player.max_hp
	# Three items in a row with two blue links: blue resonance I.
	eq.equipment_data.place_item(gear([Vector2i.ZERO], [[Vector2i.ZERO, R, "blue"]]), 0, 0)
	eq.equipment_data.place_item(gear([Vector2i.ZERO], [[Vector2i.ZERO, L, "blue"], [Vector2i.ZERO, R, "blue"]]), 1, 0)
	eq.equipment_data.place_item(gear([Vector2i.ZERO], [[Vector2i.ZERO, L, "blue"]]), 2, 0)
	var stats = eq.get_total_stats()
	check("resonance reaches the equipment stats", stats.max_hp == 5 and stats.defense == 2, str(stats))
	check("and the player's max HP", player.max_hp == hp_before + 5, "%d -> %d" % [hp_before, player.max_hp])

func check_inventory_ui():
	var player = main.player
	var eq: EquipmentComponent = player.equipment_component
	clear_equipment(eq)
	var gui = root.get_node("GameUI")
	gui.toggle_ui()
	for i in 3: await process_frame
	var inv = gui.unified_ui
	var view = inv.equipment_view
	check("equipment grid uses larger cells", view.cell_size == inv.EQUIPMENT_CELL_SIZE and view.size.x == 6 * inv.EQUIPMENT_CELL_SIZE, str(view.size))

	# Keyboard rotation around the cursor cell; costs a turn.
	var bar = gear([Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2)], [[Vector2i(0, 0), U, "red"]], "棒")
	eq.equipment_data.place_item(bar, 2, 1)
	inv._set_active_view(inv.ActiveView.EQUIPMENT)
	view.set_cursor_pos(Vector2i(2, 2))
	var turns = [0]
	var on_turn = func(): turns[0] += 1
	player.turn_end_triggered.connect(on_turn)
	var turned = inv.rotate_cursor_item(1)
	check("R turns the item under the cursor", turned and bar.get_width() == 3 and bar.connectors[0].direction == R, "w=%d dir=%s" % [bar.get_width(), bar.connectors[0].direction])
	var consistent = true
	for cell in bar.shape:
		consistent = consistent and eq.equipment_data.get_item_at(bar.grid_position.x + cell.x, bar.grid_position.y + cell.y) == bar
	check("it stays on the grid around the cursor", consistent and eq.equipment_data.get_item_at(2, 2) == bar, str(bar.grid_position))
	check("turning costs a turn", turns[0] == 1)
	# Boxed in: no room to turn, nothing changes.
	clear_equipment(eq)
	var tall = gear([Vector2i(0, 0), Vector2i(0, 1)], [], "柱")
	eq.equipment_data.place_item(tall, 0, 0)
	eq.equipment_data.place_item(gear([Vector2i.ZERO], []), 1, 0)
	eq.equipment_data.place_item(gear([Vector2i.ZERO], []), 1, 1)
	view.set_cursor_pos(Vector2i(0, 0))
	var shape_before = tall.shape.duplicate()
	check("no room: the item stays as it was", not inv.rotate_cursor_item(1) and tall.shape == shape_before and tall.grid_position == Vector2i(0, 0))
	check("and no turn is spent", turns[0] == 1)
	player.turn_end_triggered.disconnect(on_turn)

	# Drop preview predicts the link; a rotated drop lands rotated.
	clear_equipment(eq)
	var anchor = gear([Vector2i.ZERO], [[Vector2i.ZERO, R, "red"]], "錨")
	eq.equipment_data.place_item(anchor, 0, 0)
	var stick = gear([Vector2i(0, 0), Vector2i(0, 1)], [[Vector2i(0, 0), U, "red"]], "杖")
	eq.bag_data.place_item(stick, 0, 0)
	var drag = {"item": stick, "origin_grid": inv.bag_view, "click_grid_offset": Vector2i.ZERO, "rotation": 3}
	var spot = (Vector2(1, 0) + Vector2(0.5, 0.5)) * view.cell_size
	check("rotated stick fits beside the anchor", view._can_drop_data(spot, drag))
	var label_text = view._preview_label.text if is_instance_valid(view._preview_label) else ""
	check("preview tells what the drop links", label_text.contains("接続 +1") and label_text.contains("攻撃+1"), label_text)
	view._drop_data(spot, drag)
	check("drop applies the rotation", stick.grid_position == Vector2i(1, 0) and stick.get_width() == 2 and stick.connectors[0].direction == L, "%s %s" % [stick.grid_position, stick.connectors[0].direction])
	check("and the link is live", eq.get_connector_bonus().red == 1)
	await process_frame
	var anchor_view = null
	for child in view.item_container.get_children():
		if child.get("item") == anchor: anchor_view = child
	check("linked ports are drawn as linked", anchor_view != null and anchor_view.linked_ports.size() == 1)
	check("summary explains the next tier", inv.connector_summary.tooltip_text.contains("赤共鳴Ⅰ"), inv.connector_summary.tooltip_text)
	check("stats panel lists the links in Japanese", inv.detailed_stats_label.text.contains("接続") and inv.detailed_stats_label.text.contains("赤") and not inv.detailed_stats_label.text.contains("Strength"))
	# Rotating a live drag updates its preview shape.
	var preview = load("res://ui/item_drag_preview.gd").new()
	preview.setup(stick, view.cell_size)
	preview.set_turns(1)
	check("drag preview turns with R", preview.size == Vector2(1, 2) * view.cell_size, str(preview.size))
	preview.free()
	gui.toggle_ui()
