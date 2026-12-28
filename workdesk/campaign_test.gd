extends SceneTree

var failures := 0
var victory_saves := 0
const TEST_SAVE = "user://campaign_integration_test.cfg"

func check(ok: bool, message: String):
	if not ok:
		failures += 1
		push_error(message)

func _initialize(): call_deferred("run_test")

func run_test():
	var main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	await process_frame
	var campaign = main.campaign
	campaign.victory_saver = func(): victory_saves += 1
	var saver = root.get_node("SaveManager")
	root.get_node("GameState").player_name = "勝利試験"
	check(campaign.in_home() and not campaign.final_unlocked(), "New adventure is not at locked starting state")
	campaign.show_journal()
	check(paused and is_instance_valid(campaign.modal), "Journal did not pause world")
	campaign.close_journal()
	check(not paused, "Journal did not release pause")
	main._change_floor(1, campaign.FINAL_BRANCH)
	check(main.current_floor == 0, "Entered final arena without three cores")
	campaign.travel(2)
	check(campaign.in_home() and campaign.visited_destinations.is_empty(), "Fast travel reached an unvisited domain")
	for branch in [0, 2, 4]:
		var entrance_world = main._dungeon_sites[branch]
		# First arrival uses the physical transition, never the journal shortcut.
		main._change_floor(1, branch)
		check(campaign.visited_destinations.has(str(branch)), "Physical arrival did not record destination")
		main._change_floor(0, 0, true, false, main._starting_village_pos)
		campaign.travel(branch)
		check(main.current_floor == 1 and main._current_branch == branch, "Hub expedition did not enter requested domain")
		check(main._world_player_pos == entrance_world, "Fast travel left the entrance of the domain")
		main.take_stairs(MapDefinitions.CellType.STAIRS)
		check(main.current_floor == 2 and main._current_branch == branch, "Ordinary stairs abandoned selected domain")
		main._change_floor(4, branch)
		var boss = campaign._find_enemy("seal_warden_%d" % branch)
		check(is_instance_valid(boss), "Core guardian missing")
		if not is_instance_valid(boss): continue
		var before = campaign.cores.size()
		boss.last_attacker = boss
		boss.hp = 0
		boss.die()
		check(campaign.cores.size() == before + 1 and campaign.cores.has(branch), "Guardian death did not grant unique core")
		campaign.on_enemy_defeated(boss)
		check(campaign.cores.size() == before + 1, "Duplicate guardian reward duplicated core")
		campaign.return_home()
		check(campaign.in_home(), "Core return route did not reach starting village")
		await process_frame
	check(campaign.final_unlocked(), "Three distinct cores did not unlock final arena")
	check(saver.save_game(main.player, main, TEST_SAVE), "Could not save campaign to isolated test file")
	var save = saver.load_game(TEST_SAVE)
	campaign.restore({})
	check(not campaign.final_unlocked() and campaign.visited_destinations.is_empty(), "Legacy save default not reset")
	campaign.restore(save.world.campaign)
	check(campaign.cores.size() == 3 and campaign.final_unlocked(), "Disk roundtrip lost campaign progress")
	check(campaign.visited_destinations.size() == 3, "Disk roundtrip lost discovered destinations")
	campaign.enter_final()
	check(main._current_branch == campaign.FINAL_BRANCH and main.current_floor == 1, "Final entry failed")
	check(not campaign.pylons[0] and campaign.pylons[1], "Fire core did not disable one amplifier")
	var guardian = campaign._find_enemy("furnace_guardian")
	check(is_instance_valid(guardian) and guardian.max_hp == 350, "Earth core did not reduce boss HP")
	# Dynamic defenses (including the crystal-core reduction) must survive saves.
	guardian.defense = 2
	var guardian_save = saver._serialize_enemy(guardian)
	main._deserialize_enemy(guardian_save)
	var restored_guardian = get_nodes_in_group("enemies").back()
	check(restored_guardian.defense == 2, "Saved guardian defense reduction was lost")
	restored_guardian.remove_from_group("enemies")
	restored_guardian.remove_from_group("entities")
	restored_guardian.queue_free()
	var initial_hp = main.player.hp
	main.player.position = Vector2(25, 26) * 32
	campaign.guardian.rest = 0
	check(campaign.act_guardian(guardian), "Guardian did not telegraph")
	check(not campaign.warning_cells.is_empty() and main.player.hp == initial_hp, "Telegraph dealt damage before response turn")
	var warning_copy = campaign.warning_cells.duplicate()
	check(saver.save_game(main.player, main, TEST_SAVE), "Could not save telegraph")
	await main._load_game(TEST_SAVE)
	await process_frame
	check(root.get_node("GameState").player_name == "勝利試験", "Reload lost player name for victory record")
	guardian = campaign._find_enemy("furnace_guardian")
	check(is_instance_valid(guardian) and guardian.defense == 2 and guardian.max_hp == 350, "Full game load lost boss or core effects")
	check(campaign.warning_cells == warning_copy, "Reload lost pending warning")
	# Retreat to a cell outside all warned tiles before resolving the attack.
	main.player.position = Vector2(27, 30) * 32
	check(campaign.act_guardian(guardian), "Pending heat wave did not resolve")
	check(main.player.hp == initial_hp and campaign.warning_cells.is_empty(), "Dodged attack still damaged player")
	# Stopping an amplifier costs a turn and is only allowed next to the device.
	main.player.position = Vector2(25, 30) * 32
	check(not campaign.interact() and campaign.pylons[1], "Disabled amplifier remotely")
	main.player.position = Vector2(29, 26) * 32
	check(campaign.interact() and not campaign.pylons[1], "Adjacent device interaction failed")
	await process_frame
	# No victory merely for collecting cores or killing the guardian.
	guardian.last_attacker = guardian
	guardian.hp = 0
	guardian.die()
	check(campaign.guardian_defeated and not campaign.won and not campaign.furnace_quiet, "Guardian kill skipped furnace/return")
	main.player.position = Vector2(campaign.FURNACE + Vector2i.DOWN) * 32
	check(campaign.interact() and is_instance_valid(campaign.naming) and paused and not campaign.furnace_quiet, "The star was not asked for its name first")
	campaign.naming.named.emit("ひかり")
	check(campaign.furnace_quiet and campaign.star_name == "ひかり" and not paused and not campaign.won, "Furnace interaction did not open return route")
	campaign.return_home()
	check(campaign.won and campaign.in_home() and paused, "Return did not trigger victory ending")
	check(victory_saves == 1 and not campaign.record.is_empty(), "Victory record was not created exactly once")
	check(campaign.record.get("name", "") == "勝利試験", "Victory record lost player name")
	campaign.finish_victory()
	check(victory_saves == 1, "Victory repeated its save/record")
	check(saver.save_game(main.player, main, TEST_SAVE), "Could not persist victory")
	var victory = saver.load_game(TEST_SAVE).world.campaign
	campaign.close_journal()
	campaign.restore(victory)
	check(campaign.won and campaign.record == victory.record, "Victory record did not survive reload")
	check(main._current_branch == 0 and main.current_floor == 0, "Ending is not at home")
	main.queue_free()
	await process_frame
	print("CAMPAIGN_TEST failures=", failures)
	quit(1 if failures else 0)
