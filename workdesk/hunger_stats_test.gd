extends SceneTree

# Hunger weakens the player only at 0: never on the way down, and the log says so once.

var failures = 0

func _initialize(): call_deferred("run")

func check(label: String, ok: bool, detail: String = ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func weak_lines() -> int:
	var count = 0
	for entry in root.get_node("LogUI").log_history:
		if "空腹で力が入らない" in str(entry): count += 1
	return count

func run():
	var main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	for i in 5: await process_frame
	for group in ["enemies", "npcs", "allies"]:
		for actor in get_nodes_in_group(group): actor.remove_from_group(group)
	root.get_node("GameState").player_class = 0
	var player = main.player
	player.strength = 20
	player.dexterity = 40
	player.max_hp = 500
	player.hp = 500

	player.hunger = 100
	var attack = player.attack_power
	var defense = player.defense_power
	var moved = []
	for value in range(1, 101):
		player.hunger = value
		if player.attack_power != attack or player.defense_power != defense: moved.append(value)
	check("attack and defence are the same from 1 to 100", moved.is_empty(), str(moved))
	player.hunger = 0
	check("both drop at 0", player.attack_power < attack and player.defense_power < defense, "%d->%d, %d->%d" % [attack, player.attack_power, defense, player.defense_power])

	# Running out by simply letting turns pass.
	player.hunger = 2
	player._was_starving = false
	var before = weak_lines()
	for i in 4: player.on_turn_end()
	check("no warning while something is left", player.hunger == 1 and weak_lines() == before, str(player.hunger))
	for i in 24: player.on_turn_end()
	check("the weakness is announced once", player.hunger == 0 and weak_lines() == before + 1, str(weak_lines() - before))

	# One bite brings full strength back, and running out again is announced again.
	player.hunger = 1
	check("one point of food restores full strength", player.attack_power == attack and player.defense_power == defense)
	player.on_turn_end()
	player.hunger = 0 # e.g. spent by digging, outside the turn's own hunger step
	player.on_turn_end()
	check("running out again is announced again", weak_lines() == before + 2, str(weak_lines() - before))

	print("HUNGER_STATS_TEST failures=%d" % failures)
	main.queue_free()
	await process_frame
	quit(1 if failures else 0)
