extends SceneTree

# Terrain tactics: shoving into walls, creatures, pits, lava, water, ice and
# traps; knockback that slams; cracked floor that gives way; oil that goes
# up in one sheet; shallows that carry lightning and spoil footing; ambushes
# on enemies that have not noticed you; generation and persistence.
#   godot --headless --path . --script res://workdesk/terrain_tactics_test.gd

const R = Vector2i.RIGHT
const TF = preload("res://world/terrain_features.gd")

var failures := 0
var main
var C = MapDefinitions.CellType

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

func gone(e) -> bool:
	return not is_instance_valid(e) or e.is_queued_for_deletion()

func put_player(grid: Vector2i):
	main.player.position = Vector2(grid) * main.TILE_SIZE
	main.player.hp = main.player.max_hp

func grid_of(e) -> Vector2i:
	return main.tile_map.local_to_map(e.position)

# A clean stone arena: floor inside, wall ring, nothing lying around.
func arena():
	for e in get_nodes_in_group("enemies"): e.free()
	for n in get_nodes_in_group("npcs"): n.free()
	main.terrain_features.clear_all()
	main._burning_grass.clear()
	main._frozen_tiles.clear()
	main._traps.clear()
	for x in range(8, 42):
		for y in range(8, 42):
			var edge = x == 8 or y == 8 or x == 41 or y == 41
			main._map_data[x][y] = C.WALL if edge else C.FLOOR
			main._explored_tiles[x][y] = true
	main._setup_pathfinding()
	main._calculate_fov()

func run_test():
	root.size = Vector2i(1152, 768)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	for i in 10: await process_frame
	main._change_floor(1, 0)
	for i in 8: await process_frame
	check_generated_floor()
	check_generation_rules()
	# Flyers ignore pits and cracks, so the resource data must keep their wings.
	var flyers = []
	for id in ["bat", "hitodama", "dragon", "ice_spirit"]:
		if EnemyDatabase.get_enemy_def(id).get("fly", false): flyers.append(id)
	check("flying enemies keep their wings", flyers.size() == 4, str(flyers))
	main.set_process(false)

	await check_shove()
	await check_knockback()
	await check_cracked_floor()
	check_oil()
	await check_shallows()
	await check_ambush()
	check_persistence()
	await check_guardians()
	await check_balance_fixes()
	await check_player_falls() # last: it changes the floor
	print("FAILURES: ", failures)
	quit(failures)

func check_generated_floor():
	var tf = main.terrain_features
	var kinds = {}
	for pos in tf.features: kinds[tf.features[pos].kind] = true
	check("a fresh dungeon floor has terrain features", tf.features.size() > 0, str(kinds.keys()))
	var bad = 0
	for pos in tf.features:
		if not main._map_data[pos.x][pos.y] in TF.BASE[tf.features[pos].kind]: bad += 1
	check("features lie only on ground that supports them", bad == 0, "%d bad" % bad)
	var cache = {}
	main._save_current_floor_to_cache_with_key("tt_probe")
	cache = main._floor_caches.get("tt_probe", {})
	check("floor cache keeps the features", cache.get("terrain_features", []).size() == tf.features.size())

func check_generation_rules():
	var gen = load("res://world/dungeon_generator.gd").new()
	var stats = {"cracked_in_start": 0, "cracked_on_room_edge": 0, "total": 0, "oil_in_water_branch": 0}
	for trial in 6:
		var branch = [0, 1, 2, 4, 5, 3][trial]
		var res = gen.generate_map(3, branch, -1, null)
		var rooms: Array = res.rooms
		for entry in res.terrain_features:
			var pos = Vector2i(entry.x, entry.y)
			stats.total += 1
			if not res.map_data[pos.x][pos.y] in TF.BASE[entry.kind]: stats["bad_base"] = stats.get("bad_base", 0) + 1
			if entry.kind == TF.CRACKED:
				if rooms[0].has_point(pos): stats.cracked_in_start += 1
				var inside_margin = false
				for room in rooms.slice(1):
					if room.grow(-1).has_point(pos): inside_margin = true
				if not inside_margin: stats.cracked_on_room_edge += 1
			if entry.kind == TF.OIL and branch == 2: stats.oil_in_water_branch += 1
	gen.free()
	check("generated features sit on valid ground", not stats.has("bad_base"), str(stats))
	check("no cracked floor in the arrival room", stats.cracked_in_start == 0, str(stats))
	check("cracked floor keeps a solid ring along room walls", stats.cracked_on_room_edge == 0, str(stats))
	check("no oil in the water dungeon", stats.oil_in_water_branch == 0)
	var dry = TF.generate([[C.FLOOR, C.FLOOR], [C.FLOOR, C.FLOOR]], [], 0, 0, MapDefinitions.WorldCell.GRASS, RandomNumberGenerator.new())
	check("plains on the surface get no features", dry.is_empty())

func check_shove():
	arena()
	var p = Vector2i(20, 20)
	put_player(p)
	var str_slam = TerrainTactics.SLAM_BASE + TerrainTactics.strength_of(main.player)

	# Into a wall: stays put, takes the slam, the shove costs the turn.
	main._map_data[p.x + 2][p.y] = C.WALL
	var e = spawn("goblin", p + R)
	var hp = e.hp
	var used = await TerrainTactics.shove(main, R)
	check("shove into a wall slams", used and e.hp == hp - TerrainTactics.slam_damage_against(e, str_slam) and grid_of(e) == p + R, "hp %d -> %d" % [hp, e.hp])
	check("a shoved enemy notices you", not TerrainTactics.is_unaware(e))
	e.free()
	main._map_data[p.x + 2][p.y] = C.FLOOR

	# Into another creature: both take it, nobody overlaps.
	var a = spawn("goblin", p + R)
	var b = spawn("orc", p + R * 2)
	var hp_a = a.hp
	var hp_b = b.hp
	await TerrainTactics.shove(main, R)
	check("shove into a creature hurts both", a.hp == hp_a - TerrainTactics.slam_damage_against(a, str_slam) and b.hp == hp_b - TerrainTactics.slam_damage_against(b, str_slam) and grid_of(a) == p + R, "%d/%d" % [a.hp, b.hp])
	a.free(); b.free()

	# Open floor: one tile, no damage.
	e = spawn("goblin", p + R)
	hp = e.hp
	await TerrainTactics.shove(main, R)
	check("shove onto open floor moves one tile", grid_of(e) == p + R * 2 and e.hp == hp)
	e.free()

	# Into a pit: gone.
	main._map_data[p.x + 2][p.y] = C.PIT
	e = spawn("goblin", p + R)
	await TerrainTactics.shove(main, R)
	await process_frame
	check("shove into a pit drops the enemy", gone(e))
	main._map_data[p.x + 2][p.y] = C.FLOOR

	# Over ice: keeps sliding until off it.
	for i in [2, 3, 4]: main._map_data[p.x + i][p.y] = C.ICE
	e = spawn("goblin", p + R)
	var plan = TerrainTactics.plan_push(main, e, R, 1)
	await TerrainTactics.shove(main, R)
	check("shove onto ice slides to the far side", grid_of(e) == p + R * 5 and plan.slid == 3, "at %s slid %d" % [grid_of(e), plan.slid])
	e.free()
	for i in [2, 3, 4]: main._map_data[p.x + i][p.y] = C.FLOOR

	# Into deep water: a non-swimmer flounders and loses its next turn.
	main._map_data[p.x + 2][p.y] = C.WATER
	e = spawn("goblin", p + R)
	await TerrainTactics.shove(main, R)
	check("shove into water: floundering", grid_of(e) == p + R * 2 and e.is_paralyzed())
	e.process_turn_effects()
	check("floundering costs exactly one turn", e.is_paralyzed())
	e.process_turn_effects()
	check("and then it is over", not e.is_paralyzed())
	e.free()
	main._map_data[p.x + 2][p.y] = C.FLOOR

	# Into lava: burnt, and in there until it walks out (see in_lava_test).
	main._map_data[p.x + 2][p.y] = C.LAVA
	e = spawn("goblin", p + R)
	e.weaknesses = [] # fire-weak creatures simply die in lava
	hp = e.hp
	await TerrainTactics.shove(main, R)
	await process_frame
	check("shove into lava burns and leaves it in there", is_instance_valid(e) and e.hp <= hp - 10 and grid_of(e) == p + R * 2 and e.status_effects.has("burn"), "hp %d -> %d" % [hp, e.hp if is_instance_valid(e) else -1])
	e.free()
	main._map_data[p.x + 2][p.y] = C.FLOOR

	# Onto a hidden trap: it goes off.
	main.hazard_manager.spawn_trap(p + R * 2, "poison_gas")
	e = spawn("goblin", p + R)
	await TerrainTactics.shove(main, R)
	check("shove onto a trap springs it", main._is_revealed_trap(p + R * 2))
	e.free()
	main._traps.clear()

	# Too heavy: refused, no turn spent.
	e = spawn("minotaur", p + R)
	used = await TerrainTactics.shove(main, R)
	check("heavy enemies resist and the turn is kept", not used and grid_of(e) == p + R, TerrainTactics.shove_resistance(main, e))
	check("only one shove target is offered", TerrainTactics.adjacent_shove_targets(main).size() == 1)
	e.free()
	used = await TerrainTactics.shove(main, R)
	check("shoving thin air costs nothing", not used)

func check_knockback():
	arena()
	var p = Vector2i(20, 25)
	put_player(Vector2i(30, 35))
	var brute = spawn("goblin", p)
	brute.has_knockback = true
	brute.hit_rate = 1.0
	var victim = spawn("orc", p + R)
	victim.max_hp = 999
	victim.hp = 999
	var blocker = spawn("goblin", p + R * 4)
	var hp_blocker = blocker.hp
	for attempt in 12:
		await main._handle_attack(brute, victim)
		if grid_of(victim) != p + R: break
	check("knockback stops at the creature in the way", grid_of(victim) == p + R * 3, str(grid_of(victim)))
	check("and the creature it hits takes the slam", blocker.hp == hp_blocker - TerrainTactics.slam_damage_against(blocker, TerrainTactics.SLAM_BASE), "%d -> %d" % [hp_blocker, blocker.hp])
	for e in [brute, victim, blocker]: e.free()

func step(dir: Vector2i):
	main.player.is_moving = false
	await main._try_move_character(main.player, Vector2(dir))
	for i in 3: await process_frame
	main.player.is_moving = false

func check_cracked_floor() -> void:
	arena()
	var floor_before = main.current_floor
	var tf = main.terrain_features
	var c = Vector2i(25, 20)
	put_player(c - R)
	tf.add(c, TF.CRACKED)
	check("cracked floor describes itself", tf.describe(c).contains("ひび割れた床"))
	await step(R)
	check("stepping on it starts the collapse", tf.is_crumbling(c) and grid_of(main.player) == c)
	tf.process_turn()
	check("it holds for the rest of this turn", main._map_data[c.x][c.y] == C.FLOOR)
	await step(R)
	tf.process_turn()
	check("after you step off it caves in behind you", main._map_data[c.x][c.y] == C.PIT and not tf.is_cracked(c) and main.current_floor == floor_before and grid_of(main.player) == c + R)

	# A monster caught on it goes down with it.
	var c2 = c + Vector2i(0, 3)
	tf.add(c2, TF.CRACKED)
	var e = spawn("goblin", c2)
	tf.on_enter(e, c2)
	tf.process_turn()
	tf.process_turn()
	check("an enemy standing on it falls through", gone(e) and main._map_data[c2.x][c2.y] == C.PIT)
	var bat_tile = c + Vector2i(0, 5)
	tf.add(bat_tile, TF.CRACKED)
	var bat = spawn("bat", bat_tile)
	tf.on_enter(bat, bat_tile)
	check("flyers do not crack it", not tf.is_crumbling(bat_tile), "flying=%s fuse=%s at %s" % [bat.is_flying, tf.features.get(bat_tile), grid_of(bat)])
	bat.free()
	tf.add(c + Vector2i(0, 7), TF.CRACKED)
	main._map_data[c.x][c.y + 7] = C.WALL
	check("a feature vanishes with its ground", not tf.is_cracked(c + Vector2i(0, 7)))

func check_oil():
	arena()
	var tf = main.terrain_features
	var o = Vector2i(20, 30)
	for i in 3: tf.add(o + R * i, TF.OIL)
	main._map_data[o.x + 3][o.y] = C.GRASS
	var e = spawn("orc", o + R * 2)
	e.weaknesses = []
	var hp = e.hp
	main._ignite_grass(o)
	var all_lit = true
	for i in 3: all_lit = all_lit and main._burning_grass.has(o + R * i) and main._burning_grass[o + R * i].get("oil", false)
	check("lighting one end sets the whole slick alight", all_lit)
	main.hazard_manager.process_burning_grass()
	check("burning oil hurts and sets alight", e.hp == hp - tf.OIL_FIRE_DAMAGE and e.status_effects.has("burn"), "hp %d -> %d" % [hp, e.hp])
	check("burning oil always lights the grass next to it", main._burning_grass.has(o + R * 3))
	main.hazard_manager.process_burning_grass()
	check("oil burns away and leaves floor", not tf.is_oil(o) and main._map_data[o.x][o.y] == C.FLOOR)
	e.free()
	# Fire-born monsters light oil they walk through.
	tf.add(Vector2i(30, 30), TF.OIL)
	var lizard = spawn("ember_lizard", Vector2i(30, 30))
	lizard.grass_ignition_chance = 1.0
	main._try_enemy_grass_ignition(lizard, Vector2i(30, 30))
	check("fire creatures ignite oil underfoot", main._burning_grass.has(Vector2i(30, 30)))
	lizard.free()
	main._burning_grass.clear()

func check_shallows():
	arena()
	var tf = main.terrain_features
	var s = Vector2i(15, 15)
	for i in 5: tf.add(s + R * i, TF.SHALLOW)
	var wet_a = spawn("goblin", s)
	var wet_b = spawn("goblin", s + R * 4)
	var dry = spawn("goblin", s + Vector2i(0, 2))
	var hp = [wet_a.hp, wet_b.hp, dry.hp]
	main._electrify_water(s + R * 2, 5)
	check("lightning runs through connected shallows", wet_a.hp == hp[0] - 5 and wet_b.hp == hp[1] - 5)
	check("and spares the dry ground", dry.hp == hp[2])
	for e in [wet_a, wet_b, dry]: e.free()
	put_player(s + R)
	check("shallows spoil your footing", is_equal_approx(TerrainTactics.footing_penalty(main, main.player), tf.SHALLOW_HIT_PENALTY))
	put_player(s + Vector2i(0, 3))
	check("dry ground does not", TerrainTactics.footing_penalty(main, main.player) == 0.0)
	var burning = spawn("goblin", s - R)
	burning.add_effect("burn", 5, {"damage": 1})
	await main._try_move_character(burning, Vector2(R))
	check("wading in puts out the fire", grid_of(burning) == s and not burning.status_effects.has("burn"))
	burning.free()
	check("fire does not take on shallows", not main._is_flammable_tile(s) and main._is_wet_tile(s))

func check_ambush():
	arena()
	var p = Vector2i(30, 20)
	put_player(p)
	var all_hit = true
	var tagged = 0
	for trial in 8:
		var e = spawn("orc", p + R)
		e.max_hp = 500
		e.hp = 500
		if trial == 0: check("a new enemy has not noticed you", TerrainTactics.is_unaware(e))
		await main._handle_attack(main.player, e)
		all_hit = all_hit and e.hp < 500
		if not TerrainTactics.is_unaware(e): tagged += 1
		e.free()
	check("ambushes never miss", all_hit)
	check("being hit makes it notice you", tagged == 8)
	var watcher = spawn("orc", p + R * 3)
	TerrainTactics.update_awareness(watcher, true)
	check("seeing you makes it aware", not TerrainTactics.is_unaware(watcher))
	for i in TerrainTactics.FORGET_TURNS: TerrainTactics.update_awareness(watcher, false)
	check("out of sight long enough, it forgets", TerrainTactics.is_unaware(watcher))
	check("ambush damage is half again", TerrainTactics.ambush_damage(10) == 15 and TerrainTactics.ambush_damage(1) >= 1)
	watcher.free()
	# Grass hides you beyond arm's reach, so a hunter loses you there.
	main._map_data[p.x][p.y] = C.GRASS
	var hunter = spawn("orc", p + R * 3)
	check("an enemy cannot see you hiding in grass", not main.turn_manager.can_actor_see(hunter, main.player))
	hunter.free()
	main._map_data[p.x][p.y] = C.FLOOR

func check_persistence():
	arena()
	var tf = main.terrain_features
	tf.add(Vector2i(12, 12), TF.CRACKED)
	tf.add(Vector2i(13, 12), TF.OIL)
	tf.add(Vector2i(14, 12), TF.SHALLOW)
	tf.on_enter(main.player, Vector2i(12, 12))
	var saved = tf.serialize()
	tf.clear_all()
	tf.restore(saved)
	check("features survive a save round trip", tf.is_cracked(Vector2i(12, 12)) and tf.is_crumbling(Vector2i(12, 12)) and tf.is_oil(Vector2i(13, 12)) and tf.is_shallow(Vector2i(14, 12)))
	check("tooltips name each kind", tf.describe(Vector2i(13, 12)).contains("油") and tf.describe(Vector2i(14, 12)).contains("浅瀬") and tf.describe(Vector2i(12, 12)).contains("崩れ"))
	tf.clear_all()

func check_player_falls():
	arena()
	var tf = main.terrain_features
	var c = Vector2i(33, 33)
	put_player(c)
	main.player.max_hp = maxi(main.player.max_hp, 40) # the fall itself hurts (10, like any pit)
	main.player.hp = main.player.max_hp
	tf.add(c, TF.CRACKED)
	tf.on_enter(main.player, c)
	var floor_before = main.current_floor
	tf.process_turn()
	tf.process_turn()
	for i in 8: await process_frame
	check("standing still on a crumbling floor drops you a level", main.current_floor == floor_before + 1, "%d -> %d cell=%d hp=%d at %s" % [floor_before, main.current_floor, main._map_data[c.x][c.y], main.player.hp, grid_of(main.player)])

func check_guardians():
	arena()
	var tf = main.terrain_features
	var p = Vector2i(20, 20)
	put_player(p)
	main._map_data[p.x + 2][p.y] = C.PIT
	var warden = spawn("seal_warden_0", p + R)
	var used = await TerrainTactics.shove(main, R)
	check("a seal warden cannot be shoved", not used and grid_of(warden) == p + R)
	await TerrainTactics.push(main, warden, R, 9, main.player, 3)
	check("knockback stops a warden at the pit's edge", is_instance_valid(warden) and not warden.is_queued_for_deletion() and grid_of(warden) == p + R)
	main._map_data[p.x + 2][p.y] = C.FLOOR
	var c = p + Vector2i(0, 3)
	tf.add(c, TF.CRACKED)
	warden.position = Vector2(c) * main.TILE_SIZE
	tf.on_enter(warden, c)
	for i in 4: tf.process_turn()
	check("cracked floor holds under a warden", main._map_data[c.x][c.y] == C.FLOOR and not gone(warden))
	warden.free()
	main.player.max_hp = 15
	main.player.hp = 5
	check("a fall never kills", main._fall_damage() == 4 and main.player.hp - main._fall_damage() >= 1, str(main._fall_damage()))
	main.player.hp = 15
	check("a fall at full health costs 15% + 2", main._fall_damage() == 4)

func check_balance_fixes():
	arena()
	var tf = main.terrain_features
	var p = Vector2i(20, 20)
	put_player(p)
	# Armour softens slams, so shoving a knight into a wall is no free win.
	var knight = spawn("armored_skeleton", p + R)
	check("armour takes half a slam", TerrainTactics.slam_damage_against(knight, 10) == maxi(1, 10 - knight.defense / 2), "def %d" % knight.defense)
	check("a slam always does at least 1", TerrainTactics.slam_damage_against(knight, 1) == 1)
	knight.free()
	# Lava: 40% for monsters, 25% for you, never the old half-health.
	main._map_data[p.x + 2][p.y] = C.LAVA
	var ogre = spawn("orc", p + R)
	ogre.weaknesses = []
	ogre.max_hp = 40 # light enough to shove
	ogre.hp = 40
	await TerrainTactics.shove(main, R)
	check("lava takes 40% from a monster", ogre.hp == 24, "hp %d" % ogre.hp)
	ogre.free()
	main.player.max_hp = 40
	main.player.hp = 40
	main.player.position = Vector2(p + R) * main.TILE_SIZE
	TerrainTactics.land(main, main.player, p + R * 2, R)
	check("lava takes 25% from you", main.player.hp == 30, "hp %d" % main.player.hp)
	main.player.status_effects.clear()
	main._map_data[p.x + 2][p.y] = C.FLOOR
	put_player(p)
	# Awareness is saved with the monster.
	var hunter = spawn("goblin", p + R * 4)
	TerrainTactics.notice(hunter, main)
	hunter.unseen_turns = 3
	var data = get_root().get_node("SaveManager")._serialize_enemy(hunter)
	hunter.free()
	main._deserialize_enemy(data)
	var restored = null
	for e in get_nodes_in_group("enemies"):
		if grid_of(e) == p + R * 4: restored = e
	check("a saved hunter still knows you", restored != null and not TerrainTactics.is_unaware(restored) and restored.unseen_turns == 3)
	if restored: restored.free()
	# No resting or butchering on a floor that is giving way.
	tf.add(p, TF.CRACKED)
	tf.on_enter(main.player, p)
	main.player.hp = main.player.max_hp - 5
	main._current_game_state = main.TurnPhase.PLAYER_TURN
	main._is_processing_action = false
	main._start_rest()
	check("you cannot rest on crumbling floor", not main._is_resting)
	main._is_resting = false
	tf.remove(p)
	# Things lying on a collapsing tile go down with it, and so do corpses.
	var c = p + Vector2i(4, 4)
	tf.add(c, TF.CRACKED)
	main.spawn_world_item(ItemDatabase.get_item_by_id("potion"), Vector2(c) * main.TILE_SIZE)
	var item = get_nodes_in_group("items").filter(func(i): return FallenItems.grid_of(i) == c)[0]
	var corpse = main.corpse_manager.add_corpse("goblin", "小鬼", Vector2(c) * main.TILE_SIZE)
	var bait = spawn("bat", c)
	tf.on_enter(spawn("goblin", c + R * 10), c) # starts the fuse as if stepped on
	tf.process_turn()
	tf.process_turn()
	var below = main._fallen_items.get(main._floor_key(main.current_floor + 1, main._current_branch), [])
	check("an item on a collapsing tile falls to the floor below", main._map_data[c.x][c.y] == C.PIT and gone(item) and below.size() == 1 and below[0].grid == c, str(below))
	var bodies = main.corpse_manager.fallen.get(main._floor_key(main.current_floor + 1, main._current_branch), [])
	check("a corpse goes down with the floor", not main.corpse_manager.corpses.has(corpse) and bodies.any(func(b): return b.enemy_name == "小鬼" and Vector2i(b.x, b.y) == c), str(bodies))
	bait.free()
