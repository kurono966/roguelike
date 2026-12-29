extends SceneTree

# Where a star warden falls a gate opens: out to the entrance of its dungeon, or
# home to the starting village.

const StarGate = preload("res://world/star_gate.gd")
const TerrainScoop = preload("res://world/terrain_scoop.gd")
const C = MapDefinitions.CellType

var fails := 0
var main
var campaign
var player
var log_ui

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func settle(frames := 2):
	for i in frames: await process_frame

func go(floor_number: int, branch: int):
	main._change_floor(floor_number, branch)
	await settle()

func here() -> Vector2i: return main.tile_map.local_to_map(player.position)

func fell(one):
	one.last_attacker = player
	one.hp = 0
	one.die()
	await settle(3)

func keeper(): return campaign._find_enemy("seal_warden_%d" % main._current_branch)

func stand(cell: Vector2i):
	player.position = Vector2(cell) * 32
	main._last_player_grid_pos = cell
	main._calculate_fov()
	main.world_objects.refresh_visibility()

func said(words: String, mark := 0) -> bool: return log_ui.log_history.slice(mark).any(func(line): return words in str(line))

# Presses Enter in front of the gate and picks an answer.
func through(answer: int):
	var event = InputEventKey.new()
	event.keycode = KEY_ENTER
	event.pressed = true
	Input.parse_input_event(event)
	await settle(2)
	var menu = root.get_node("GameUI").dialog_menu
	if not menu.visible: return false
	menu.option_buttons[answer].pressed.emit()
	await settle(4)
	return true

func run():
	seed(7)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle(10)
	main.set_process(false)
	campaign = main.campaign
	campaign.victory_saver = func(): pass
	player = main.player
	player.max_hp = 9999; player.hp = 9999
	player.exp_to_next_level = 1 << 40
	log_ui = root.get_node("LogUI")
	preload("res://actors/enemy/epithets.gd").chance = 0.0

	# --- each of the five, where it fell
	for branch in campaign.DOMAINS:
		var name = MapDefinitions.dungeon_name(branch)
		await go(4, branch)
		check("%s: no gate while its keeper stands" % name, keeper() != null and StarGate.on_floor(main) == null)
		var at: Vector2i = main.tile_map.local_to_map(keeper().position)
		var fell_at = at
		var bears = StarGate._bears(main, at) # not a doorway, a trap or water
		var mark = log_ui.log_history.size()
		await fell(keeper())
		var gate = StarGate.on_floor(main)
		check("%s: it opens on the spot, or right beside it" % name, gate != null and (gate.get_grid() == at if bears else MapDefinitions.steps(gate.get_grid(), at) <= 2), str([at, bears, main._map_data[at.x][at.y], gate.get_grid() if gate else null]))
		at = gate.get_grid()
		check("%s: its body lies before it, not behind" % name, main.corpse_manager.corpses.any(func(body): return body.death_grid == fell_at) and gate.z_index + main.world_objects.z_index < main.corpse_manager.z_index)
		check("%s: and one is told" % name, said("星の門が開いた", mark))
		check("%s: it stands on ground one can walk on" % name, main._map_data[at.x][at.y] in FallenItems.GROUND and not main._astar_grid.is_point_solid(at))
		for foe in get_nodes_in_group("enemies"): foe.free()

		# out to the entrance
		stand(at)
		var turn = main._turn_count
		var asked = await through(0)
		var under = here()
		check("%s: out to its own entrance" % name, asked and main.current_floor == 0 and main._world_player_pos == main._dungeon_sites[branch] and not main._is_on_world_map, str([asked, main.current_floor, main._world_player_pos]))
		check("%s: on the stairs that lead back in" % name, main._map_data[under.x][under.y] == main.entrance_stairs(main._world_player_pos), str(main._map_data[under.x][under.y]))
		check("%s: at no cost of time, and one can act" % name, main._turn_count == turn and not main._is_processing_action and main._current_game_state == main.TurnPhase.PLAYER_TURN)
		main.take_stairs(main._map_data[under.x][under.y])
		await settle()
		check("%s: which do lead back in" % name, main.current_floor == 1 and main._current_branch == branch)

		# the gate is still there, and leads home too
		await go(4, branch)
		var same = StarGate.on_floor(main)
		check("%s: the gate stays" % name, same != null and same.get_grid() == at and main.world_objects.objects.filter(func(o): return o.get_kind() == StarGate.KIND).size() == 1)
		check("%s: and no keeper comes back" % name, keeper() == null)
		for foe in get_nodes_in_group("enemies"): foe.free()
		stand(at)
		await through(1)
		check("%s: home to the village" % name, campaign.in_home() and not main._is_processing_action)

	# --- changing one's mind
	await go(4, 0)
	var gate = StarGate.on_floor(main)
	for foe in get_nodes_in_group("enemies"): foe.free()
	var beside = null
	for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var cell = gate.get_grid() + d
		if beside == null and main._map_data[cell.x][cell.y] in FallenItems.GROUND: beside = cell
	if main.world_objects.object_at(beside): main.world_objects.remove_object(main.world_objects.object_at(beside))
	stand(beside)
	var turn = main._turn_count
	var asked = await through(2)
	check("one can stay, asked from beside it", asked and main.current_floor == 4 and here() == beside and main._turn_count == turn and not main._is_processing_action)
	main.world_objects._spawn({"kind": "bones", "x": beside.x, "y": beside.y, "used": true})
	check("what is used up does not keep one from it", main.world_objects.find_interaction_target() == gate)
	main.world_objects.object_at(beside).entry.used = false
	check("what is not comes first where one stands on it", main.world_objects.find_interaction_target().get_kind() == "bones")
	main.world_objects.remove_object(main.world_objects.object_at(beside))
	check("it is in the list of what is in sight", main.world_objects.get_visible_usable().has(gate))
	check("and says what it does", "迷宮の入口" in main.world_objects.describe(gate) and "Enterでくぐる" in main.world_objects.describe(gate))

	# --- nobody takes it away
	for thing in get_nodes_in_group("items"): thing.free()
	check("it cannot be scooped up, nor its ground", not TerrainScoop.things_at(main, gate.get_grid()).any(func(thing): return thing.kind in [TerrainScoop.OBJECT, TerrainScoop.WALL, TerrainScoop.FLOOR]) and "すくえない" in TerrainScoop._why_plain_stays(main, gate.get_grid()), str(TerrainScoop.things_at(main, gate.get_grid())))
	check("nor burnt", main.world_objects.burnable_at(gate.get_grid()) == null)
	var minimap = main.minimap_controller
	stand(beside)
	minimap.update_minimap()
	var colour = preload("res://ui/minimap_controller.gd").GATE_COLOR
	var marks = 0
	for x in minimap._minimap_image.get_width(): for y in minimap._minimap_image.get_height(): if minimap._minimap_image.get_pixel(x, y).is_equal_approx(Color8(colour.r8, colour.g8, colour.b8)): marks += 1
	check("the small map marks it", marks == 1, str(marks))

	# --- where the keeper fell over water, or on the stairs
	var where = gate.get_grid()
	for ground in [C.WATER, C.LAVA, C.PIT, C.STAIRS]:
		main.world_objects.remove_object(StarGate.on_floor(main))
		var was = main._map_data[where.x][where.y]
		main._map_data[where.x][where.y] = ground
		StarGate.open(main, where)
		var now = StarGate.on_floor(main).get_grid()
		check("not in what lies there (%d), but close by" % ground, now != where and MapDefinitions.steps(now, where) <= 2 and main._map_data[now.x][now.y] in FallenItems.GROUND, str([where, now]))
		main._map_data[where.x][where.y] = was

	# --- saved on the spot, and read again
	var packed = main.world_objects.serialize()
	main.world_objects.restore(packed)
	check("it is saved with its floor", StarGate.on_floor(main) != null)

	# --- journeys from before there were gates
	main.world_objects.remove_object(StarGate.on_floor(main))
	await go(3, 0)
	var mark = log_ui.log_history.size()
	await go(4, 0)
	var made = StarGate.on_floor(main)
	check("where the keeper fell long ago there is one too", made != null and keeper() == null and said("星の門が開いている", mark))
	check("within reach", made != null and not main._astar_grid.get_point_path(here(), made.get_grid()).is_empty())
	mark = log_ui.log_history.size()
	var spot = made.get_grid()
	await go(3, 0)
	await go(4, 0)
	check("and it is made only once", StarGate.on_floor(main).get_grid() == spot and not said("星の門が開いている", mark))
	for place in [[3, 0], [5, 0], [4, MapDefinitions.TOWER]]:
		await go(place[0], place[1])
		if StarGate.on_floor(main) != null: check("none on floor %d of %d" % place, false)

	# --- into the dungeon by another way than its entrance: that land has never been seen
	await go(4, 0)
	main._floor_caches.erase(main._floor_key(0, 0))
	for foe in get_nodes_in_group("enemies"): foe.free()
	stand(StarGate.on_floor(main).get_grid())
	await through(0)
	check("the entrance is found even if one never came by it", main.current_floor == 0 and main._world_player_pos == main._dungeon_sites[0] and main._map_data[here().x][here().y] == main.entrance_stairs(main._world_player_pos), str([here(), main._map_data[here().x][here().y]]))
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)
