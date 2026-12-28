extends SceneTree

# Link reactions: what joined equipment does beyond numbers. Detection (natures,
# crossed colours, rings and chains, drop preview), every effect in a real
# fight, discovery with its notice, saving, and the screens that show them.
#   godot --headless --path . --script res://workdesk/link_reactions_test.gd

const R = Vector2i.RIGHT
const L = Vector2i.LEFT
const U = Vector2i.UP
const D = Vector2i.DOWN
const O = Vector2i(20, 20) # where the player stands in the arena

var failures := 0
var main
var player
var C = MapDefinitions.CellType

func _initialize(): call_deferred("run_test")

func check(label: String, ok: bool, detail := ""):
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: failures += 1

func piece(cells: Array, ports: Array, id := "test_gear") -> BaseItem:
	var item = BaseItem.new(id, "試験装備", null, EquipmentSlot.EquipmentType.WEAPON)
	item.shape.assign(cells)
	return with_ports(item, ports)

func with_ports(item: BaseItem, ports: Array) -> BaseItem:
	item.connectors.clear()
	for p in ports: item.connectors.append({"cell": p[0], "direction": p[1], "color": p[2]})
	item.connectors_initialized = true
	return item

# Two items side by side, joined at the top row.
func joined(grid: InventoryGridData, id_a: String, id_b: String, color_a := "red", color_b := "red") -> Array:
	var a = ItemDatabase.get_item_by_id(id_a)
	var b = ItemDatabase.get_item_by_id(id_b)
	with_ports(a, [[Vector2i(a.get_width() - 1, 0), R, color_a]])
	with_ports(b, [[Vector2i.ZERO, L, color_b]])
	grid.place_item(a, 0, 0)
	grid.place_item(b, a.get_width(), 0)
	return [a, b]

func ids(grid) -> Array: return LinkReactions.ids_of(LinkReactions.find(grid))

func new_grid() -> InventoryGridData: return InventoryGridData.new(Vector2i(6, 6))

# Puts a joined pair on the player; `aim` and `crit` fix the dice.
func wear(id_a: String, id_b: String, color_a := "red", color_b := "red", aim := 5.0, crit := -5.0):
	var grid = player.equipment_component.equipment_data
	for item in grid.items.duplicate(): grid.remove_item(item)
	player.link_state.clear()
	player.status_effects.clear()
	player.last_action_id = "attack"
	var pair = joined(grid, id_a, id_b, color_a, color_b)
	pair[0].effects["hit_bonus"] = aim
	pair[0].effects["crit_bonus"] = crit
	player.hp = player.max_hp
	player.mp = player.max_mp

func spawn(offset: Vector2i, hp := 200) -> Node2D:
	var e = load("res://actors/enemy/enemy.tscn").instantiate()
	e.position = Vector2(O + offset) * main.TILE_SIZE
	e.apply_definition(EnemyDatabase.get_enemy_def("zakomushi"))
	e.max_hp = hp
	e.hp = hp
	e.defense = 0
	e.hit_rate = 1.0
	e.attack_power = 6
	e.noticed_player = true
	e.add_to_group("enemies")
	e.add_to_group("entities")
	main.add_child(e)
	return e

func arena():
	for e in get_nodes_in_group("enemies"): e.free()
	for n in get_nodes_in_group("npcs"): n.free()
	main.terrain_features.clear_all()
	main._burning_grass.clear()
	main._frozen_tiles.clear()
	main._traps.clear()
	main._steam_tiles.clear()
	main._hazards.clear()
	for x in range(8, 42):
		for y in range(8, 42):
			var edge = x == 8 or y == 8 or x == 41 or y == 41
			main._map_data[x][y] = C.WALL if edge else C.FLOOR
			main._explored_tiles[x][y] = true
			if main._height_data.size() > x: main._height_data[x][y] = ElevationMap.NORMAL
	player.position = Vector2(O) * main.TILE_SIZE
	player.max_hp = 40
	player.hp = 40
	main._setup_pathfinding()
	main._calculate_fov()

func cell_of(e) -> Vector2i: return main.tile_map.local_to_map(e.position)

func gone(e) -> bool: return not is_instance_valid(e) or e.is_queued_for_deletion()

func shoot(target: Vector2i):
	main.target_manager.targeting_item = player._get_ranged_weapon()
	await main._execute_ranged_attack(Vector2(target) * main.TILE_SIZE + Vector2(16, 16))

func run_test():
	check_detection()
	check_shapes()
	root.size = Vector2i(1152, 768)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 10: await process_frame
	main._change_floor(1, 0)
	for i in 8: await process_frame
	main.set_process(false)
	player = main.player
	preload("res://actors/holding.gd").chance = 1.0 # how often it takes hold: see holding_test
	player.dexterity = 20 # shots: 0.70 + 0.03 per point, capped at 0.95
	player.strength = 5
	await check_swings()
	await check_struck()
	check_soaking()
	await check_shots()
	check_spells_and_turns()
	check_discovery_and_save()
	await check_screens()
	print("FAILURES %d" % failures)
	quit(1 if failures else 0)

func check_detection():
	var every = LinkReactions.all_ids()
	check("reaction ids are unique", every.size() == LinkReactions.PAIRS.size() + LinkReactions.CROSSINGS.size() + LinkReactions.CIRCUITS.size(), str(every.size()))
	var bad = []
	for id in every:
		var e = LinkReactions.info(id)
		if e.name == "" or e.effect == "" or LinkReactions.recipe_text(id) == "" or LinkReactions.hint_text(id) == "": bad.append(id)
	check("each has a name, effect, recipe and hint", bad.is_empty(), str(bad))
	# Each pair must be reachable with items that exist.
	var by_nature = {}
	for item in ItemDatabase.get_all_items():
		for n in LinkReactions.natures(item):
			if not by_nature.has(n): by_nature[n] = []
			by_nature[n].append(item.id)
	var unreachable = []
	for e in LinkReactions.PAIRS:
		if not by_nature.has(e.a) or not by_nature.has(e.b): unreachable.append(e.id)
	check("every pair can be made from existing items", unreachable.is_empty(), str(unreachable))
	check("potions have no nature", LinkReactions.natures(ItemDatabase.get_item_by_id("potion")).is_empty())
	var ember = ItemDatabase.get_item_by_id("round_shield")
	ember.id = "round_shield_generated_7"
	ember.effects["burn"] = {"chance": 0.2}
	check("generated gear keeps its nature and gains fire from its prefix", LinkReactions.natures(ember) == ["shield", "fire"], LinkReactions.nature_text(ember))

	var same = new_grid()
	joined(same, "fire_sword", "round_shield", "red", "red")
	check("a pair reacts over a matching link", ids(same) == ["searing_shield"], str(ids(same)))
	var crossed = new_grid()
	joined(crossed, "fire_sword", "round_shield", "red", "blue")
	check("crossed colours join the pair and clash too", ids(crossed).has("searing_shield") and ids(crossed).has("counter_spark"), str(ids(crossed)))
	check("a crossing gives no numbers", ConnectorRules.find_links(crossed).is_empty() and ConnectorRules.find_crossings(crossed).size() == 1)
	var prism = new_grid()
	joined(prism, "fire_sword", "round_shield", "prism", "blue")
	check("a prism links, never crosses", ConnectorRules.find_crossings(prism).is_empty() and ConnectorRules.find_links(prism).size() == 1)
	var loose = new_grid()
	loose.place_item(with_ports(ItemDatabase.get_item_by_id("fire_sword"), []), 0, 0)
	loose.place_item(with_ports(ItemDatabase.get_item_by_id("round_shield"), []), 1, 0)
	check("touching without ports does nothing", ids(loose).is_empty())
	for e in LinkReactions.CROSSINGS:
		var g = new_grid()
		joined(g, "long_sword", "mage_robe", e.b, e.a)
		if not ids(g).has(e.id): check("crossing %s" % e.id, false, str(ids(g)))
	var preview = new_grid()
	preview.place_item(with_ports(ItemDatabase.get_item_by_id("fire_sword"), [[Vector2i.ZERO, R, "red"]]), 0, 0)
	var shield = with_ports(ItemDatabase.get_item_by_id("round_shield"), [[Vector2i.ZERO, L, "red"]])
	check("a drop is previewed without placing it", LinkReactions.ids_of(LinkReactions.find(preview, null, shield, Vector2i(1, 0))) == ["searing_shield"] and preview.items.size() == 1)

func check_shapes():
	var ring = new_grid()
	ring.place_item(piece([Vector2i(0, 0), Vector2i(1, 0)], [[Vector2i(0, 0), D, "red"], [Vector2i(1, 0), D, "red"]]), 0, 0)
	ring.place_item(piece([Vector2i.ZERO], [[Vector2i.ZERO, U, "red"], [Vector2i.ZERO, R, "red"]]), 0, 1)
	var last = piece([Vector2i.ZERO], [[Vector2i.ZERO, U, "red"], [Vector2i.ZERO, L, "red"]])
	ring.place_item(last, 1, 1)
	check("three items in a ring", ids(ring) == ["perpetual"], str(ids(ring)))
	last.connectors.pop_back()
	check("an open ring is nothing", ids(ring).is_empty())
	var twice = new_grid()
	twice.place_item(piece([Vector2i(0, 0), Vector2i(1, 0)], [[Vector2i(0, 0), D, "red"], [Vector2i(1, 0), D, "red"]]), 0, 0)
	twice.place_item(piece([Vector2i(0, 0), Vector2i(1, 0)], [[Vector2i(0, 0), U, "red"], [Vector2i(1, 0), U, "red"]]), 0, 1)
	twice.place_item(piece([Vector2i.ZERO], []), 2, 0)
	check("two seams between two items are no ring", ids(twice).is_empty())
	var chain = new_grid()
	for i in 4: chain.place_item(piece([Vector2i.ZERO], [[Vector2i.ZERO, L, "blue"], [Vector2i.ZERO, R, "blue"]]), i, 0)
	check("four in a row make a chain", ids(chain) == ["charge_chain"], str(ids(chain)))
	chain.remove_item(chain.items[3])
	check("three do not", ids(chain).is_empty())

func check_swings():
	arena()
	var foe = spawn(R)
	# 双爪: one swing, a full blow and a half one.
	wear("ge_claw", "mirrored_ge_claw")
	var power = player.attack_power
	await main._handle_attack(player, foe)
	check("双爪 strikes again at half", 200 - foe.hp == power + power / 2, "%d for power %d" % [200 - foe.hp, power])

	# 流れ打ち: a hopeless swing still reaches the neighbour.
	wear("long_sword", "hunter_ring", "red", "yellow", -5.0)
	var beside = spawn(U)
	foe.hp = 200
	await main._handle_attack(player, foe)
	check("流れ打ち carries a miss into a neighbour", foe.hp == 200 and beside.hp < 200, "%d / %d" % [foe.hp, beside.hp])
	beside.free()

	# 二の太刀 at even odds: about three swings in four land instead of two.
	wear("long_sword", "rusty_sword")
	var landed = 0
	for i in 400:
		if randf() <= 0.5 or LinkEffects.second_swing(player, 0.5): landed += 1
	check("二の太刀 gives a miss one more chance", landed > 260 and landed < 340, "%d/400" % landed)
	wear("long_sword", "round_shield")
	check("and only with two blades", not range(50).any(func(_i): return LinkEffects.second_swing(player, 1.0)))

	# 魔法剣: spent by the next blow.
	wear("mage_robe", "long_sword")
	foe.hp = 200
	player.on_skill_executed({"id": "test", "mp_cost": 0, "is_magic": true}, false)
	power = player.attack_power
	var wit = player.get_total_intelligence()
	await main._handle_attack(player, foe)
	check("魔法剣 adds intelligence after a spell", 200 - foe.hp == power + wit, "%d = %d + %d" % [200 - foe.hp, power, wit])
	foe.hp = 200
	await main._handle_attack(player, foe)
	check("once", 200 - foe.hp == power, str(200 - foe.hp))
	var glow = func(): return LinkEffects.conditions(player).filter(func(c): return c[0] == "spellblade")
	player.on_skill_executed({"id": "test", "mp_cost": 0, "is_magic": true}, false)
	player.on_turn_end()
	check("it is still there for the action after the spell, and says for how long", glow.call().size() == 1 and glow.call()[0][4] == 1, str(glow.call()))
	foe.hp = 200
	await main._handle_attack(player, foe)
	check("and strikes then", 200 - foe.hp == power + wit, str(200 - foe.hp))
	player.on_skill_executed({"id": "test", "mp_cost": 0, "is_magic": true}, false)
	player.on_turn_end()
	player.on_turn_end() # anything else but a blow
	foe.hp = 200
	check("one action later it is gone", glow.call().is_empty() and not player.link_state.has("spellblade"), str(player.link_state))
	await main._handle_attack(player, foe)
	check("and adds nothing", 200 - foe.hp == power, str(200 - foe.hp))
	for i in 2:
		player.on_skill_executed({"id": "test", "mp_cost": 0, "is_magic": true}, false)
		player.on_turn_end()
	foe.hp = 200
	await main._handle_attack(player, foe)
	check("a second spell in a row lights it anew", 200 - foe.hp == power + wit, str(200 - foe.hp))
	player.link_state["spellblade"] = true # as saved before it was given a term
	foe.hp = 200
	await main._handle_attack(player, foe)
	check("an older save's lasting glow has run out", 200 - foe.hp == power, str(200 - foe.hp))

	# 影縫い: only a blow that was not seen coming.
	wear("thief_cloak", "long_sword")
	await main._handle_attack(player, foe)
	check("影縫い needs an ambush", not foe.status_effects.has("paralyze"))
	foe.noticed_player = false
	await main._handle_attack(player, foe)
	check("影縫い pins an unaware enemy", foe.status_effects.has("paralyze"))
	foe.status_effects.clear()

	# 雷走り: from the struck enemy to its neighbour, never to the player.
	wear("spark_core", "long_sword", "red", "red", 5.0, 5.0)
	var next = spawn(R * 2)
	var hp = player.hp
	foe.hp = 200
	await main._handle_attack(player, foe)
	check("雷走り arcs to the enemy behind on a critical", next.hp < 200 and player.hp == hp, "%d, player %d/%d" % [next.hp, player.hp, hp])
	next.free()

	# 回り込み: to the far side, and the enemy loses a turn.
	wear("hunter_ring", "mage_robe", "yellow", "purple", 5.0, 5.0)
	foe.hp = 200
	foe.status_effects.clear()
	await main._handle_attack(player, foe)
	check("回り込み ends behind the enemy", cell_of(player) == O + R * 2 and foe.status_effects.has("paralyze"), str(cell_of(player) - O))
	player.position = Vector2(O) * main.TILE_SIZE
	main._map_data[O.x + 2][O.y] = C.LAVA
	await main._handle_attack(player, foe)
	check("but never into lava", cell_of(player) == O)
	main._map_data[O.x + 2][O.y] = C.FLOOR

	# 蓄電連鎖: three hits fill it, the fourth is critical, then it starts over.
	var grid = player.equipment_component.equipment_data
	for item in grid.items.duplicate(): grid.remove_item(item)
	for i in 4:
		var link = piece([Vector2i.ZERO], [[Vector2i.ZERO, L, "blue"], [Vector2i.ZERO, R, "blue"]])
		if i == 0: link.effects = {"hit_bonus": 5.0, "crit_bonus": -5.0}
		grid.place_item(link, i, 0)
	player.link_state.clear()
	var blows = []
	for i in 8:
		foe.hp = 200
		await main._handle_attack(player, foe)
		blows.append(200 - foe.hp)
	power = player.attack_power
	check("蓄電連鎖 makes every fourth blow critical", blows == [power, power, power, power * 2, power, power, power, power * 2], str(blows))

	# On a kill: 手癖 and 血吸い.
	wear("goblin_arm", "ring")
	player.gold = 0
	foe.hp = 1
	await main._handle_attack(player, foe)
	check("手癖 picks the dead enemy's pocket", gone(foe) and player.gold >= 2, str(player.gold))
	wear("life_ring", "long_sword")
	foe = spawn(R, 60)
	foe.hp = 1
	player.hp = 10
	await main._handle_attack(player, foe)
	check("血吸い heals a tenth of its max HP", player.hp == 16, str(player.hp))

func check_struck():
	arena()
	var foe = spawn(R)
	wear("fire_sword", "swimsuit")
	await main._handle_attack(foe, player)
	check("蒸気噴き blinds the attacker in steam", foe.status_effects.has("blind") and main._steam_tiles.has(O + R))
	foe.status_effects.clear()
	await main._handle_attack(foe, player)
	check("and then needs a rest", not foe.status_effects.has("blind"))
	main._steam_tiles.clear()

	wear("fire_sword", "round_shield")
	const Credit = preload("res://world/credit.gd")
	Credit.begin_world_turn(main) # as when a foe strikes in its own turn
	await main._handle_attack(foe, player)
	check("焼け盾 sets the attacker alight", foe.status_effects.has("burn"))
	check("which is the player's doing, though it is the foe's turn", Credit.is_marked(foe.status_effects.get("burn", {})) and not Credit.is_players(main))
	Credit.end_world_turn(main)
	foe.status_effects.clear()

	wear("slime_leg", "leather_armor")
	await main._handle_attack(foe, player)
	check("粘膜鎧 leaves acid under the attacker", main._hazards.has(O + R) and not main._hazards.has(O))
	main._hazards.clear()

	wear("long_sword", "leather_armor", "red", "blue")
	foe.hp = 200
	await main._handle_attack(foe, player)
	check("返し火花 hits back at a quarter of the power", player.attack_power >= 8 and 200 - foe.hp == player.attack_power / 4, "%d of %d" % [200 - foe.hp, player.attack_power])

	wear("minotaur_horn", "round_shield")
	await main._handle_attack(foe, player)
	check("角盾 cannot move what is too heavy to shove", cell_of(foe) == O + R)
	foe.free()
	foe = spawn(R, 60)
	await main._handle_attack(foe, player)
	check("角盾 throws the attacker back two tiles", cell_of(foe) == O + R * 3, str(cell_of(foe) - O))
	foe.position = Vector2(O + R) * main.TILE_SIZE
	main._map_data[O.x + 2][O.y] = C.PIT
	player.turn_counter += LinkEffects.RAM_REST
	await main._handle_attack(foe, player)
	check("into a pit, if there is one", gone(foe))
	main._map_data[O.x + 2][O.y] = C.FLOOR

	# 見切り: about one blow in five, and the answer is critical.
	wear("round_shield", "hunter_ring", "blue", "yellow")
	var dodged = 0
	for i in 600:
		if LinkEffects.sidestep(player): dodged += 1
	check("見切り dodges about one in five", dodged > 80 and dodged < 165, "%d/600" % dodged)
	foe = spawn(R)
	player.link_state["riposte"] = true
	await main._handle_attack(player, foe)
	check("and the next blow is critical", 200 - foe.hp == player.attack_power * 2, str(200 - foe.hp))
	player.status_effects["paralysis"] = {"duration": 3}
	check("not while paralysed", not range(60).any(func(_i): return LinkEffects.sidestep(player)))
	player.status_effects.clear()

func check_soaking():
	wear("round_shield", "round_shield")
	player.last_action_id = "wait"
	player.hp = 30
	player.take_damage(10)
	check("不動の構え halves damage after waiting", player.hp == 25, str(player.hp))
	player.last_action_id = "move"
	player.take_damage(10)
	check("but not after moving", player.hp == 15, str(player.hp))

	wear("life_ring", "leather_armor")
	player.max_hp = 40
	player.hp = 30
	player.take_damage(10)
	check("火事場の鎧 sleeps while healthy", player.hp == 20, str(player.hp))
	player.hp = 10
	player.take_damage(6)
	check("and halves damage when low", player.hp == 7, str(player.hp))

	wear("round_shield", "mage_robe", "blue", "purple")
	player.hp = 30
	player.mp = 2
	player.take_damage(12)
	check("魔力の殻 trades MP for damage", player.hp == 22 and player.mp == 0, "%d HP %d MP" % [player.hp, player.mp])
	player.take_damage(12)
	check("until the MP is gone", player.hp == 10, str(player.hp))

	wear("spark_core", "slime_leg")
	player.hp = 20
	player.mp = 0
	player.take_damage(9, null, ["electric"])
	check("生体電池 turns lightning into MP", player.hp == 20 and player.mp == 3, "%d HP %d MP" % [player.hp, player.mp])

	wear("spider_leg", "zakomushi_shell")
	player.hp = 5
	player.take_damage(50)
	check("脱皮 survives a killing blow once", player.hp == 1, str(player.hp))
	check("and must rest before the next", not LinkEffects.try_molt(player))
	player.turn_counter += LinkEffects.MOLT_REST
	check("for a long while", LinkEffects.try_molt(player))
	player.hp = player.max_hp

func check_shots():
	arena()
	# A bow at 95% may still miss; try until it lands.
	var foe = spawn(R * 3)
	wear("fire_sword", "wooden_bow")
	for i in 12:
		if foe.status_effects.has("burn"): break
		player.ranged_weapon_cooldown = 0
		await shoot(cell_of(foe))
	check("焼夷弾 ignites the target", foe.status_effects.has("burn"))
	foe.free()
	main._map_data[O.x + 3][O.y] = C.GRASS
	player.ranged_weapon_cooldown = 0
	await shoot(O + R * 3)
	check("and the grass it lands in", main._burning_grass.has(O + R * 3))
	arena()

	foe = spawn(R * 3)
	var behind = spawn(R * 5)
	wear("spark_core", "wooden_bow")
	for i in 12:
		if behind.hp < 200: break
		foe.position = Vector2(O + R * 3) * main.TILE_SIZE
		behind.position = Vector2(O + R * 5) * main.TILE_SIZE
		player.ranged_weapon_cooldown = 0
		await shoot(O + R * 3)
	check("電磁弾 reaches the enemy behind", behind.hp < 200 and foe.hp < 200)
	arena()

	foe = spawn(R * 5, 60)
	wear("spider_leg", "wooden_bow")
	main._map_data[O.x + 4][O.y] = C.PIT
	for i in 12:
		if gone(foe): break
		player.ranged_weapon_cooldown = 0
		foe.position = Vector2(O + R * 5) * main.TILE_SIZE
		await LinkEffects.on_shot_hit(main, player, foe, O + R * 5, 4, false)
	check("糸引き弾 drags the target into the pit between", gone(foe))
	arena()
	foe = spawn(R * 5, 60)
	await LinkEffects.on_shot_hit(main, player, foe, O + R * 5, 4, false)
	check("or two tiles closer on open ground", cell_of(foe) == O + R * 3, str(cell_of(foe) - O))

	wear("thief_cloak", "wooden_bow")
	foe.noticed_player = true
	await LinkEffects.on_shot_hit(main, player, foe, O + R * 3, 4, true)
	check("闇討ち leaves the target unaware", not foe.noticed_player)
	arena()

	wear("mage_robe", "pistol")
	var gun = player._get_ranged_weapon()
	player.ranged_weapon_shots_fired = 10
	player.ranged_weapon_cooldown = 0
	player.mp = 2
	player.turn_counter = 0
	await shoot(O + R * 3)
	check("魔弾 fires an empty gun for 1 MP", player.mp == 1 and player.ranged_weapon_shots_fired == 10, "%d MP, %d fired" % [player.mp, player.ranged_weapon_shots_fired])
	player.mp = 0
	check("and stops without MP", not LinkEffects.can_mana_shot(player) and LinkEffects.gun_is_spent(player, gun))
	player.ranged_weapon_shots_fired = 0

func check_spells_and_turns():
	wear("long_sword", "mage_robe", "red", "purple")
	player.hp = 30
	player.mp = 1
	check("血の触媒 prices the missing MP in HP", LinkEffects.blood_price(player, 4) == 6)
	player.on_skill_executed({"id": "test", "mp_cost": 4}, false)
	check("and takes it", player.hp == 24 and player.mp == 0, "%d HP %d MP" % [player.hp, player.mp])
	player.hp = 6
	check("never the last of it", LinkEffects.blood_price(player, 3) == -1)
	wear("long_sword", "mage_robe", "red", "red")
	player.mp = 1
	check("without the crossing it cannot be paid", LinkEffects.blood_price(player, 4) == -1 and LinkEffects.blood_price(player, 1) == 0)

	var grid = player.equipment_component.equipment_data
	for item in grid.items.duplicate(): grid.remove_item(item)
	grid.place_item(piece([Vector2i(0, 0), Vector2i(1, 0)], [[Vector2i(0, 0), D, "red"], [Vector2i(1, 0), D, "red"]]), 0, 0)
	grid.place_item(piece([Vector2i.ZERO], [[Vector2i.ZERO, U, "red"], [Vector2i.ZERO, R, "red"]]), 0, 1)
	grid.place_item(piece([Vector2i.ZERO], [[Vector2i.ZERO, U, "red"], [Vector2i.ZERO, L, "red"]]), 1, 1)
	player.max_hp = 40
	player.hp = 10
	player.mp = player.max_mp
	var turn = player.turn_counter
	for i in 6:
		player.turn_counter += 1
		LinkEffects.on_turn_end(player)
	player.turn_counter = turn
	check("永久機関 restores 1 every third turn", player.hp == 12, str(player.hp))

func check_discovery_and_save():
	var grid = player.equipment_component.equipment_data
	for item in grid.items.duplicate(): grid.remove_item(item)
	player.discovered_reactions.clear()
	wear("fire_sword", "round_shield")
	check("making a reaction records it", player.discovered_reactions == ["searing_shield"], str(player.discovered_reactions))
	check("with a notice", root.get_node_or_null("SkillLearnedNotice") != null)
	var notice = root.get_node("SkillLearnedNotice")
	var waiting = notice._queue.size()
	wear("fire_sword", "round_shield")
	check("only the first time", player.discovered_reactions.size() == 1 and notice._queue.size() == waiting)
	player.link_state = {"molt_ready": 321, "charge": 2}
	var saver = load("res://save_manager.gd").new()
	root.add_child(saver)
	var path = "user://link_reactions_test.cfg"
	check("saves", saver.save_game(player, main, path))
	var config = ConfigFile.new()
	config.load(path)
	var data = {}
	for key in config.get_section_keys("player"): data[key] = config.get_value("player", key)
	player.discovered_reactions.clear()
	player.link_state = {}
	waiting = notice._queue.size()
	main._deserialize_player(player, data)
	check("and loads the record and the state quietly", player.discovered_reactions == ["searing_shield"] and int(player.link_state.get("molt_ready", 0)) == 321 and notice._queue.size() == waiting, str(player.link_state))
	for key in ["discovered_reactions", "link_state"]: data.erase(key)
	main._deserialize_player(player, data)
	check("an old save starts an empty record and finds what is worn", player.discovered_reactions == ["searing_shield"] and player.link_state.is_empty())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	saver.free()

func check_screens():
	wear("fire_sword", "round_shield", "red", "blue")
	var gui = root.get_node("GameUI")
	gui.toggle_ui()
	for i in 3: await process_frame
	var inv = gui.unified_ui
	var text: String = inv.detailed_stats_label.text
	check("the stats panel names the reactions", text.contains("焼け盾") and text.contains("返し火花"))
	var beside = root.get_node("SkillLearnedNotice")._space_beside_inventory()
	check("a notice stands clear of the open inventory", beside.has_area() and not beside.intersects(inv.get_node("Layout").get_global_rect()), str(beside))
	var view = inv.equipment_view
	check("a crossing is drawn as a joint", view.connected_group_overlays.size() == 1 and view.connected_group_overlays[0].find_children("CrossingBridge*", "Line2D", false, false).size() == 3)
	check("a reaction carries its mark", view.connected_group_overlays[0].find_children("ReactionMark*", "Polygon2D", false, false).size() == 2)
	var tip = ""
	for child in view.item_container.get_children():
		if child is Control and child.tooltip_text.contains("性質"): tip += child.tooltip_text
	check("tooltips give nature and reaction", tip.contains("性質：盾") and tip.contains("◆焼け盾"))
	# Dragging: a known reaction by name, a new one as a mystery.
	var shield = player.equipment_component.equipment_data.items[1]
	player.equipment_component.equipment_data.remove_item(shield)
	player.discovered_reactions.assign(["searing_shield"])
	view.preview_drop({"item": shield, "origin_grid": inv.bag_view}, Vector2i(1, 0))
	var label = view._preview_label.text
	check("the drop preview hints at what is new", label.contains("◆焼け盾") and label.contains("◆未知の反応") and not label.contains("返し火花"), label.replace("\n", " / "))
	player.equipment_component.equipment_data.place_item(shield, 1, 0)
	gui.toggle_ui()
	player.link_state = {"charge": 3, "molt_ready": player.turn_counter + 5}
	player.last_action_id = "wait"
	wear("round_shield", "round_shield")
	player.last_action_id = "wait"
	var names = Conditions.list(player, main).map(func(c): return c.name)
	check("the HUD list shows what a reaction is doing", names.has("堅守") and not names.has("蓄電"), str(names))
	var status = gui.find_child("StatusUI", true, false)
	if status == null: status = gui.get("status_ui")
	if status and status.has_method("_reaction_record"):
		var record: String = status._reaction_record(player)
		check("the record lists known and unknown", record.contains("発動中") and record.contains("未発見") and not record.contains("永久機関"), "")
	else: check("status screen found", false)
