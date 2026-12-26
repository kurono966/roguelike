extends SceneTree

# Blows that are announced a turn ahead show themselves when they fall: on the
# very tiles that were marked, once, and without holding up the game.

const Wardens = preload("res://world/seal_wardens.gd")
const Strike = preload("res://world/strike_effect.gd")
const C = MapDefinitions.CellType
const HERE = Vector2i(20, 20)

var fails := 0
var main
var campaign
var player

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func effects() -> Array: return get_nodes_in_group("strike_effects").filter(func(e): return not e.is_queued_for_deletion())

func hall(branch: int):
	for group in ["enemies", "strike_effects"]: for node in get_nodes_in_group(group): node.free()
	main._traps.clear(); main._burning_grass.clear(); main._frozen_tiles.clear(); main._liquid_state.clear()
	main.terrain_features.clear_all()
	campaign.warning_cells.clear()
	main._current_branch = branch
	main.current_floor = 4
	for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT: main._map_data[x][y] = C.FLOOR if x > 5 and x < 44 and y > 5 and y < 44 else C.WALL
	player.position = Vector2(HERE) * 32
	player.hp = player.max_hp
	player.status_effects.clear()
	main._setup_pathfinding()
	main._calculate_fov()

func same(a: Array, b: Array) -> bool: return a.size() == b.size() and a.all(func(cell): return b.has(cell))

func run():
	seed(3)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 10: await process_frame
	main.set_process(false)
	campaign = main.campaign
	player = main.player
	player.max_hp = 500

	for branch in {0: "stone", 2: "water", 3: "vine", 4: "fire", 5: "light"}:
		var kind = {0: "stone", 2: "water", 3: "vine", 4: "fire", 5: "light"}[branch]
		hall(branch)
		var keeper = campaign._spawn("seal_warden_%d" % branch, HERE + Vector2i(3, 0))
		keeper.warden["did"] = 1 # the forest's keeper plants first
		main._calculate_fov()
		for i in 12:
			await campaign.wardens.act(keeper)
			if not keeper.warden.get("aim", []).is_empty(): break
		var marked: Array = keeper.warden.aim.duplicate()
		check("%s: the announcement alone shows nothing yet" % kind, not marked.is_empty() and effects().is_empty())
		await campaign.wardens.act(keeper)
		var shown = effects()
		check("%s: when it falls, it is seen on the marked tiles" % kind, shown.size() == 1 and shown[0].kind == kind and same(shown[0].cells, marked), str(shown.map(func(e): return [e.kind, e.cells, marked])))
		if branch == 4:
			keeper.warden["embers"] = 3
			player.position = Vector2(HERE + Vector2i(1, 0)) * 32
			for effect in effects(): effect.free()
			for i in 4:
				await campaign.wardens.act(keeper)
				if not effects().is_empty(): break
			shown = effects()
			check("fire: bursting looks different", shown.size() == 1 and shown[0].kind == "burst" and shown[0].cells.size() == 8, str(shown.map(func(e): return [e.kind, e.cells.size()])))

	# --- the furnace's wave and the last guardian
	hall(0)
	campaign.warning_cells.assign([HERE, HERE + Vector2i(1, 0)])
	campaign.heat.burn()
	check("the furnace's wave is seen", effects().size() == 1 and effects()[0].kind == "fire" and same(effects()[0].cells, [HERE, HERE + Vector2i(1, 0)]))
	hall(0)
	main._current_branch = campaign.FINAL_BRANCH
	var guardian = campaign._spawn("furnace_guardian", HERE + Vector2i(4, 0))
	campaign.warning_cells.assign([HERE, HERE + Vector2i(0, 1)])
	check("so is the guardian's", campaign.act_guardian(guardian) and effects().size() == 1 and effects()[0].cells.size() == 2)

	# --- what is out of sight stays there
	hall(0)
	check("nothing is given away behind a wall", Strike.strike(main, [Vector2i(2, 2)], "fire") == null and effects().is_empty())

	# --- once up, once down, then gone
	var ups = range(0, 100).map(func(i): return Strike.reach(i / 100.0))
	var turns = 0
	for i in range(1, 99): if signf(ups[i + 1] - ups[i]) < 0 and signf(ups[i] - ups[i - 1]) >= 0: turns += 1
	check("it rises once and falls once", turns == 1 and ups.max() == 1.0 and ups.back() == 0.0, str(turns))
	for kind in Strike.COLORS:
		var effect = Strike.strike(main, [HERE, HERE + Vector2i(1, 0), HERE + Vector2i(2, 0)], kind, HERE - Vector2i(2, 0), Vector2i(1, 0))
		for i in 3: await process_frame
		check("%s can be drawn" % kind, is_instance_valid(effect) and effect.age > 0.0)
	await create_timer(1.6).timeout
	for i in 30: await process_frame
	check("nothing of it is left after a moment", effects().is_empty(), str(effects().size()))
	Strike.strike(main, [HERE], "fire")
	main._floor_epoch += 1
	for i in 3: await process_frame
	check("nor on another floor", effects().is_empty())
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)
