extends SceneTree

# Killing townsfolk has consequences: witnesses, bodies found later,
# notoriety that makes people refuse you and guards hunt you, burial.

var failures := 0
var main

func _initialize(): call_deferred("run_test")

func check(label: String, ok: bool, detail := ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func place(actor, grid: Vector2i):
	actor.position = Vector2(grid) * main.TILE_SIZE

func last_logs(n := 6) -> String:
	var log_ui = root.get_node_or_null("LogUI")
	if not log_ui: return ""
	var h = log_ui.log_history
	var out = []
	for i in range(maxi(0, h.size() - n), h.size()):
		out.append(str(h[i].get("text", h[i])) if h[i] is Dictionary else str(h[i]))
	return " | ".join(out)

func kill_by_player(victim):
	victim.last_attacker = main.player
	victim.hp = 0
	victim.die()

func run_test():
	root.size = Vector2i(1152, 768)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 12: await process_frame
	var C = MapDefinitions.CellType
	for e in get_nodes_in_group("enemies"): e.free()
	for x in range(2, 48):
		for y in range(2, 48):
			main._map_data[x][y] = C.FLOOR
			main._height_data[x][y] = ElevationMap.NORMAL
	main._setup_pathfinding()
	main.corpse_manager.clear_all()
	var p = main.player
	p.notoriety = 0
	var folk = []
	for n in get_nodes_in_group("npcs"):
		if n.is_npc and not n.is_in_group("allies"): folk.append(n)
	# The village rolls its own population (residents plus 1-3 wanderers), which can
	# be fewer than six; top it up the same way wanderers spawn so the roll never matters.
	while folk.size() < 6:
		folk.append(main._spawn_single_npc(EnemyDatabase.get_enemy_def("villager"), Vector2(45, 45) * main.TILE_SIZE))
	var victim = folk[0]
	var guard = folk[1]
	var bystander = folk[2]
	var finder = folk[3]
	var later = folk[4]
	guard.enemy_id = "guard"
	bystander.enemy_id = "villager"
	for n in folk: place(n, Vector2i(45, 45))  # all far away and out of sight
	finder.position = Vector2(4, 45) * main.TILE_SIZE
	later.position = Vector2(45, 4) * main.TILE_SIZE

	# 1. A killing in front of witnesses.
	place(p, Vector2i(10, 10))
	place(victim, Vector2i(11, 10))
	place(guard, Vector2i(14, 10))
	place(bystander, Vector2i(10, 14))
	kill_by_player(victim)
	await process_frame
	check("witnessed killing adds notoriety", p.notoriety == 2, str(p.notoriety))
	check("a fighter who saw it turns hostile", guard.is_in_group("enemies") and guard.is_hostile_to_player_only)
	check("a villager who saw it flees in terror", bystander.fear >= 80 and bystander.is_npc, "fear %d" % bystander.fear)
	check("the log names the witnesses", "目撃" in last_logs(), last_logs(3))
	var seen_corpse = main.corpse_manager.corpses.back()
	check("the body is marked as a person, already reported", seen_corpse.person and seen_corpse.reported)
	guard.free(); bystander.free()
	main.corpse_manager.clear_all()

	# 2. An unseen killing, then the body is found with the player nearby.
	p.notoriety = 0
	var v2 = finder
	var v3 = later
	var victim2 = folk[5]
	place(p, Vector2i(20, 20))
	place(victim2, Vector2i(21, 20))
	place(v2, Vector2i(45, 45))
	place(v3, Vector2i(4, 4))
	kill_by_player(victim2)
	await process_frame
	check("an unseen killing costs nothing yet", p.notoriety == 0, str(p.notoriety))
	check("the player is told nobody saw", "誰にも見られていない" in last_logs())
	var body = main.corpse_manager.corpses.back()
	check("the hidden body is unreported", body.person and not body.reported)
	place(v2, Vector2i(25, 20))  # sees the body, and the player standing by it
	var spent = NpcCrime.on_resident_turn(main, v2)
	check("a resident finding the body spends the turn", spent)
	check("being near the body makes the player a suspect", p.notoriety == 1 and v2.affection == -100, "noto %d aff %d" % [p.notoriety, v2.affection])
	check("the body is now reported", body.reported)
	check("a body is reported only once", not NpcCrime.on_resident_turn(main, v2))

	# 3. A body found while the player is far away: a scream, no suspicion.
	p.notoriety = 0
	main.corpse_manager.clear_all()
	var far_body = main.corpse_manager.add_corpse("villager", "村人", Vector2(30, 30) * main.TILE_SIZE)
	far_body.person = true
	place(p, Vector2i(3, 3))
	place(v3, Vector2i(33, 30))
	var fear_before = v3.fear
	var aff_before = v3.affection
	NpcCrime.on_resident_turn(main, v3)
	check("a body found far from the player raises fear only", p.notoriety == 0 and v3.fear > fear_before and v3.is_npc, "fear %d" % v3.fear)
	check("the scream is logged", "悲鳴" in last_logs())

	# 4. Burying hides a person's body and yields no meat.
	var grave = main.corpse_manager.add_corpse("villager", "村人", Vector2(5, 3) * main.TILE_SIZE)
	grave.person = true
	var items_before = get_nodes_in_group("items").size()
	check("a person is buried, not butchered", main.corpse_manager.action_name(grave) == "埋葬")
	main.corpse_manager.finish_butchering(grave, {"turns": 1, "success": 1.0, "special": 1.0})
	await process_frame
	check("burial removes the body", not main.corpse_manager.corpses.has(grave))
	check("burial leaves no meat", get_nodes_in_group("items").size() == items_before)

	# 5. Notoriety: cold greetings, refusal to join, guards on sight.
	p.notoriety = 0
	v3.affection = 0
	check("a clean record: no refusal", NpcCrime.recruit_refusal(main, v3) == "")
	p.notoriety = 2
	check("rumours make residents refuse to join", NpcCrime.recruit_refusal(main, v3) != "", NpcCrime.recruit_refusal(main, v3))
	check("and greet coldly", NpcCrime.greeting_override(main, v3) != "")
	p.notoriety = NpcCrime.WANTED_AT
	v3.enemy_id = "guard"
	v3.fear = 0
	place(p, Vector2i(30, 30))
	place(v3, Vector2i(33, 30))
	NpcCrime.on_resident_turn(main, v3)
	check("a guard attacks a wanted killer on sight", v3.is_in_group("enemies"))

	# 6. Save data carries the evidence.
	var b2 = main.corpse_manager.add_corpse("villager", "村人", Vector2(8, 8) * main.TILE_SIZE)
	b2.person = true
	b2.murder_turn = 42
	var saved = main.corpse_manager.serialize()
	main.corpse_manager.restore(saved)
	var restored = main.corpse_manager.corpses.back()
	check("a saved body keeps being a person", restored.person and restored.murder_turn == 42 and not restored.reported)

	print("FAILURES: ", failures)
	quit(failures)
