extends SceneTree

# Enemy projectiles (arrows, fireballs, ...) hit the first creature standing
# between the shooter and its target; floor items do not block them.

var failures := 0
var main

func _initialize(): call_deferred("run_test")

func check(label: String, ok: bool, detail := ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func spawn(id: String, grid: Vector2i) -> Node2D:
	var e = load("res://actors/enemy/enemy.tscn").instantiate()
	e.position = Vector2(grid) * main.TILE_SIZE
	e.apply_definition(EnemyDatabase.get_enemy_def(id))
	e.add_to_group("enemies")
	e.add_to_group("entities")
	main.add_child(e)
	return e

func clear_row(o: Vector2i):
	for x in range(o.x - 1, o.x + 8):
		for y in range(o.y - 1, o.y + 2):
			main._map_data[x][y] = main.CellType.FLOOR
			if main._height_data.size() > x: main._height_data[x][y] = ElevationMap.NORMAL

func run_test():
	root.size = Vector2i(1152, 768)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 10: await process_frame
	main._change_floor(1, 0)
	for i in 8: await process_frame
	for e in get_nodes_in_group("enemies"): e.free()
	for n in get_nodes_in_group("npcs"): n.free()
	var o = Vector2i(20, 20)
	clear_row(o)
	var p = o + Vector2i(5, 0)
	main.player.position = Vector2(p) * main.TILE_SIZE
	main.player.hp = main.player.max_hp

	for kind in ["arrow", "fire"]:
		# 1. a creature in the line takes the shot; the player is untouched.
		var archer = spawn("skeleton_archer", o)
		var blocker = spawn("skeleton_archer", o + Vector2i(2, 0))
		var hp_player = main.player.hp
		var hp_blocker = blocker.hp
		await main._handle_ranged_attack(archer, p, 6, kind)
		for i in 5: await process_frame
		check("%s: blocker hit" % kind, is_instance_valid(blocker) and blocker.hp < hp_blocker, "hp %d -> %d" % [hp_blocker, blocker.hp if is_instance_valid(blocker) else -1])
		check("%s: player spared" % kind, main.player.hp == hp_player, "hp %d -> %d" % [hp_player, main.player.hp])
		if is_instance_valid(blocker): blocker.free()

		# 2. an item in the line does not stop the shot.
		var item = Node2D.new()
		item.position = Vector2(o + Vector2i(3, 0)) * main.TILE_SIZE
		item.add_to_group("items")
		item.add_to_group("entities")
		main.add_child(item)
		hp_player = main.player.hp
		await main._handle_ranged_attack(archer, p, 6, kind)
		for i in 5: await process_frame
		check("%s: item does not block, player hit" % kind, main.player.hp < hp_player, "hp %d -> %d" % [hp_player, main.player.hp])
		item.free()
		archer.free()
		main.player.hp = main.player.max_hp

	print("FAILURES: ", failures)
	quit(failures)
