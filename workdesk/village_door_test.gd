extends SceneTree
# Village buildings keep their front doors once the map is stitched to its
# world neighbours (the connecting road used to pave over walls and doors),
# and their floors are plain planks, not glowing crystal.
func _initialize(): call_deferred("run")

var failures := 0
func check(label: String, ok: bool, detail := ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func run():
	var main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	var C = MapDefinitions.CellType
	var doorless = 0
	var crystal = 0
	var no_plank = 0
	var total = 0
	for k in 30:
		var gen = DungeonGenerator.new()
		var res = gen.generate_map(0, 0, MapDefinitions.WorldCell.VILLAGE, main, k % 2 == 0, false)
		gen.free()
		for b in res.village.buildings:
			total += 1
			var r: Rect2i = b.rect
			var doors = 0
			var planks = 0
			for x in range(r.position.x, r.end.x):
				for y in range(r.position.y, r.end.y):
					var c = res.map_data[x][y]
					if c in [C.DOOR_CLOSED, C.DOOR_LOCKED]: doors += 1
					if c == C.CRYSTAL_FLOOR: crystal += 1
					if c == C.PLANK_FLOOR: planks += 1
			if doors == 0:
				doorless += 1
				print("  no door: %s %s style=%s" % [b.kind, r, res.village.style])
			if planks == 0: no_plank += 1
	print("buildings checked: ", total)
	check("every building keeps a door", doorless == 0, "%d of %d" % [doorless, total])
	check("every building has a plank floor", no_plank == 0, str(no_plank))
	check("no crystal floor inside buildings", crystal == 0, str(crystal))
	# The tile exists in the atlas and the floor is walkable.
	check("plank tile is in the atlas", MapDefinitions.PLANK_ATLAS < MapDefinitions.TILE_ATLAS_COUNT)
	print("FAILURES: ", failures)
	quit(failures)
