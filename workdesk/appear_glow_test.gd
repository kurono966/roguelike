extends "res://workdesk/delayed_arts_test.gd"

# A foe that comes into view lights up along its outline, once and no more.

const AppearGlow = preload("res://actors/enemy/appear_glow.gd")
const Mimic = preload("res://actors/enemy/mimic.gd")

const RIM = HERE + Vector2i(8, 0) # as far as the player sees
const OUT = HERE + Vector2i(9, 0)

func glows(who) -> bool:
	var glow = who.get_node("Sprite2D").get_node_or_null(AppearGlow.NAME)
	return glow != null and not glow.is_queued_for_deletion()

func over(): await create_timer(AppearGlow.RISE + AppearGlow.HOLD + AppearGlow.FALL + 0.15).timeout

func put(who, cell: Vector2i):
	who.position = Vector2(cell) * 32
	main.visibility_manager.update_single_entity_visibility(who)

func step(way: Vector2i):
	player.position += Vector2(way) * 32
	main._calculate_fov()

func run():
	seed(5)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 10: await process_frame
	main.set_process(false)
	campaign = main.campaign
	arts = campaign.arts
	player = main.player
	player.exp_to_next_level = 1 << 40
	player.max_hp = 500

	# --- the player walks up to it
	hall()
	var enemy = foe(OUT)
	check("out of sight there is nothing to see", not enemy.visible and not glows(enemy))
	step(Vector2i.RIGHT)
	check("a step nearer it is in view and lights up", enemy.visible and glows(enemy))
	var glow = enemy.get_node("Sprite2D").get_node(AppearGlow.NAME)
	var highest = 0.0
	var falls = 0
	var last = 0.0
	var falling = false
	while is_instance_valid(glow) and not glow.is_queued_for_deletion():
		var now = glow.modulate.a
		highest = maxf(highest, now)
		if now < last and not falling: falls += 1
		if now != last: falling = now < last
		last = now
		await process_frame
	check("it rises and falls once", highest > 0.9 and falls == 1, "%f %d" % [highest, falls])
	for i in 3:
		main._calculate_fov()
		await pass_turn()
	check("staying in view it does not light up again", enemy.visible and not glows(enemy))

	# --- it walks up to the player
	hall()
	enemy = foe(OUT)
	await pass_turn()
	put(enemy, RIM)
	check("coming in by itself it lights up as well", enemy.visible and glows(enemy))
	await over()
	put(enemy, OUT)
	check("gone from view", not enemy.visible)
	put(enemy, RIM)
	check("out and in within a round is not gone", enemy.visible and not glows(enemy))
	put(enemy, OUT)
	await pass_turn()
	put(enemy, RIM)
	check("unseen while the player was to move, it lights up again", glows(enemy))
	await over()
	# In the game's own order of things.
	hall()
	enemy = foe(OUT)
	enemy.status_effects.clear()
	enemy.noticed_player = true
	enemy.last_known_player_pos = HERE
	var lit = false
	for i in 6:
		await pass_turn()
		if enemy.visible:
			lit = glows(enemy)
			break
	check("a hunter coming in on its own turn", enemy.visible and lit)

	# --- who does not
	hall()
	var friend = foe(OUT)
	friend.remove_from_group("enemies"); friend.add_to_group("allies")
	step(Vector2i.RIGHT)
	check("a companion does not", friend.visible and not glows(friend))
	friend.free()
	hall()
	var false_one = Mimic.spawn(main, OUT, ItemDatabase.get_random_item(3))
	step(Vector2i.RIGHT)
	check("what passes for an item does not give itself away", Mimic.is_hidden(false_one) and false_one.visible and not glows(false_one))
	hall()
	main._map_data[OUT.x][OUT.y] = C.GRASS
	enemy = foe(OUT)
	for i in 5:
		step(Vector2i.RIGHT)
		if glows(enemy): break
	check("one in the grass does not while it cannot be made out", not enemy.visible and not glows(enemy))
	player.position = Vector2(OUT + Vector2i.LEFT) * 32
	main._calculate_fov()
	check("but does once it can", enemy.visible and glows(enemy))
	enemy.queue_free()
	await over()
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
