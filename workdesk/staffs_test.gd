extends SceneTree

# Ice that really holds a foe, and the staffs of fire, ice and thunder: what
# each makes of the spells of its element, and where one comes by them.

const Frost = preload("res://actors/frost.gd")
const SpellFocus = preload("res://world/spell_focus.gd")
const GearSwap = preload("res://items/gear_swap.gd")
const STAFFS = {"fire_staff": ["fire_focus", "fireball"], "ice_staff": ["ice_focus", "iceball"], "thunder_staff": ["thunder_focus", "lightning"]}
const HERE = Vector2i(20, 20)

var fails := 0
var main
var player

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func cell(node) -> Vector2i: return main.tile_map.local_to_map(node.position)

func hall():
	for group in ["enemies", "items", "npcs", "allies"]: for node in get_nodes_in_group(group): node.free()
	main._is_on_world_map = false
	main._current_branch = 0
	main.current_floor = 2
	main._traps.clear(); main._burning_grass.clear(); main.terrain_features.clear_all(); main._frozen_tiles.clear()
	main.world_objects.clear_all() # the beds of the village would burn on
	main.campaign.warning_cells.clear()
	for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT: main._map_data[x][y] = 1 if x > 5 and x < 44 and y > 5 and y < 44 else 0
	player.position = Vector2(HERE) * 32
	player.max_hp = 500; player.hp = 500; player.mp = 500; player.status_effects.clear(); player.skill_cooldowns.clear()
	main._turn_count = 1
	main._setup_pathfinding(); main._calculate_fov()

func foe(at: Vector2i, id := "goblin", hp := 400):
	var e = main.campaign._spawn(id, at)
	e.max_hp = hp; e.hp = hp; e.noticed_player = true; e.weaknesses = []; e.resistances = []; e.hit_rate = 0.0; e.skill_id = ""
	main._calculate_fov()
	return e

func wear(ids: Array):
	player.equipment_component.equipment_data.clear()
	for id in ids: player.equipment_component.equipment_data.add_item(ItemDatabase.get_item_by_id(id))
	player.mp = 500

func cast(id: String, at: Vector2i):
	main._current_game_state = 0; main._is_processing_action = false; player.mp = 500
	var skill = SkillDatabase.get_skill_by_id(id).duplicate(true)
	main._targeting_skill = skill
	if skill.type == "point": await main._execute_point_skill(Vector2(at) * 32, skill)
	else: await main._execute_directional_skill(Vector2(at) * 32, skill)

# How far each burning tile is from where the fire began, counted in tiles walked.
func reach(from: Vector2i) -> int:
	return main._burning_grass.keys().map(func(at): return absi(at.x - from.x) + absi(at.y - from.y)).max() if not main._burning_grass.is_empty() else -1

func wait_turn():
	main._current_game_state = 0
	main._is_processing_action = false
	await main._end_player_turn(main._floor_epoch, "wait")

# A fireball lights the tile it comes down on if that can burn, and the fire goes
# on from there turn by turn.
func fire_on_the_ground():
	var C = MapDefinitions.CellType
	var there = HERE + Vector2i(5, 0)
	hall(); wear([])
	for x in range(1, 5): main._map_data[HERE.x + x][HERE.y] = C.GRASS
	main._map_data[there.x][there.y + 1] = C.GRASS
	await cast("fireball", there)
	check("a fireball on bare floor lights neither the grass beside it nor the grass it flew over", main._burning_grass.is_empty(), str(main._burning_grass))

	hall()
	for x in range(-3, 4): for y in range(-3, 4): main._map_data[there.x + x][there.y + y] = C.GRASS
	await cast("fireball", there)
	check("on grass only the tile it hits burns at first", main._burning_grass.keys() == [there], str(main._burning_grass.keys()))
	var steady = true
	var most = 1
	for turn in range(1, 5):
		await wait_turn()
		steady = steady and reach(there) <= turn
		most = maxi(most, main._burning_grass.size())
	check("then it spreads, never more than a tile a turn", steady and most > 1, "reach %d, %d tiles" % [reach(there), most])
	check("the grass it began on burns out", main._burning_grass.has(there))
	await wait_turn()
	check("after five turns", not main._burning_grass.has(there) and main._map_data[there.x][there.y] == C.FLOOR)

	hall()
	for x in range(0, 6): main.terrain_features.add(there + Vector2i(x, 0), "oil")
	await cast("fireball", there)
	check("a slick starts to burn where it was hit", main._burning_grass.keys() == [there], str(main._burning_grass.keys()))
	var reached = []
	for turn in 5:
		await wait_turn()
		reached.append(reach(there))
	check("and burns along a tile a turn", reached == [1, 2, 3, 4, 5], str(reached))
	for turn in 3: await wait_turn()
	check("until all of it is gone", main._burning_grass.is_empty() and not main.terrain_features.is_oil(there + Vector2i(5, 0)))

	hall()
	for x in range(0, 6): main.terrain_features.add(there + Vector2i(x, 0), "oil")
	var e = foe(HERE + Vector2i(3, 0))
	await cast("fireball", cell(e))
	check("a foe hit on bare floor burns, the oil behind it does not", e.status_effects.has("burn") and main._burning_grass.is_empty())
	main.terrain_features.on_enter(e, there)
	check("treading on the oil it lights only that tile", main._burning_grass.keys() == [there], str(main._burning_grass.keys()))

	hall()
	main._map_data[there.x][there.y] = C.WOOD_WALL
	main._map_data[there.x][there.y + 1] = C.WOOD_WALL
	await cast("fireball", there)
	check("a wooden wall catches fire", main._burning_grass.keys() == [there], str(main._burning_grass.keys()))

	hall()
	for x in range(-2, 3): main.terrain_features.add(HERE + Vector2i(x, 0), "oil")
	e = foe(HERE + Vector2i(6, 0))
	await main._handle_ranged_attack(e, HERE, 1, "fire")
	check("the fireballs of others burn the same way", main._burning_grass.keys() == [HERE], str(main._burning_grass.keys()))

	hall()
	for x in range(0, 6): main.terrain_features.add(there + Vector2i(x, 0), "oil")
	main._ignite_grass(there)
	check("any other fire still takes the whole slick at once", main._burning_grass.size() == 6)
	hall()

func hurt(e) -> int: return e.max_hp - e.hp

func run():
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 8: await process_frame
	main.set_process(false)
	player = main.player
	Engine.time_scale = 30.0
	preload("res://actors/enemy/epithets.gd").chance = 0.0
	preload("res://actors/holding.gd").chance = 1.0 # how often it takes hold: see holding_test
	player.exp_to_next_level = 1 << 40
	player.intelligence = 10; player.dexterity = -100

	# --- the ice
	hall(); wear([])
	var e = foe(HERE + Vector2i(4, 0))
	await cast("iceball", cell(e))
	check("an iceball freezes whoever it hits", e.status_effects.has(Frost.ID) and e.is_paralyzed(), str(e.status_effects))
	check("and costs it that very turn", cell(e) == HERE + Vector2i(4, 0), str(cell(e)))
	var conditions = preload("res://actors/conditions.gd").of_creature(e, main).map(func(c): return [c.name, c.turns])
	check("the list tells how long", ["凍結", 1] in conditions, str(conditions))
	await main._end_player_turn(-1, "wait")
	check("two turns in all", cell(e) == HERE + Vector2i(4, 0))
	await main._end_player_turn(-1, "wait")
	check("then it comes on", cell(e) != HERE + Vector2i(4, 0) and not e.is_paralyzed())
	check("and cannot be frozen again at once", not Frost.freeze(e) and e.status_effects.has(Frost.WARD))
	for i in Frost.WARD_TURNS: await main._end_player_turn(-1, "wait")
	check("but later on", Frost.freeze(e))
	var before = e.hp
	e.take_damage(20, player, ["normal"])
	check("a blow shatters the ice and lands harder", before - e.hp == 30 and not e.is_paralyzed(), str(before - e.hp))
	before = e.hp
	e.take_damage(20, player, ["normal"])
	check("only the one that shatters it", before - e.hp == 20)
	e.status_effects.clear(); Frost.freeze(e); before = e.hp
	e.take_damage(20, player, ["ice"])
	check("more ice does not shatter it", before - e.hp == 20 and e.is_paralyzed())
	e.take_damage(5, null, ["poison"])
	check("nor does poison", e.is_paralyzed())
	e.status_effects.clear(); e.apply_effect("burn", {"duration": 5, "damage": 2}); Frost.freeze(e)
	check("the ice puts out a fire", not e.status_effects.has("burn") and e.is_paralyzed())
	hall()
	var keeper = main.campaign._spawn("furnace_guardian", HERE + Vector2i(3, 0))
	check("the guardian does not freeze", not Frost.freeze(keeper))
	var spirit = main.campaign._spawn("ice_spirit", HERE + Vector2i(0, 3))
	check("nor does a spirit of ice", not Frost.freeze(spirit))
	check("nor the player", not Frost.freeze(player))
	hall()
	var near = foe(HERE + Vector2i(3, 0)); var beside = foe(HERE + Vector2i(4, 1))
	await cast("freeze", HERE + Vector2i(4, 0))
	check("the spell of freezing holds all it covers", near.is_paralyzed() and beside.is_paralyzed())
	hall(); e = foe(HERE + Vector2i(3, 0)); Frost.freeze(e)
	var saver = root.get_node("SaveManager")
	check("a frozen foe is kept as it is", saver._serialize_enemy(e).status_effects.get(Frost.ID, {}).get("duration", 0) == 3)

	# --- the staffs themselves
	for id in STAFFS:
		var staff = ItemDatabase.get_item_by_id(id)
		check("%s can be had" % id, staff != null and staff.id == id and staff.intelligence == 4 and staff.effects.get(STAFFS[id][0], false) == true)
		check("%s says what it does" % id, "1.5倍" in staff.description and SkillDatabase.get_skill_by_id(STAFFS[id][1]).name in staff.description)
		check("%s compares as a weapon" % id, GearSwap.kind(staff) == "weapon" and GearSwap.EFFECT_NAMES.has(STAFFS[id][0]))
		check("%s has a nature of magic" % id, LinkReactions.natures(staff).has("arcane") and LinkReactions.natures(staff).size() == 2)
		var fallback = ItemDatabase._get_fallback_items().filter(func(item): return item.id == id)
		check("%s is the same without its file" % id, fallback.size() == 1 and fallback[0].intelligence == staff.intelligence and fallback[0].shape == staff.shape and fallback[0].description == staff.description and fallback[0].effects == staff.effects and fallback[0].granted_skills == staff.granted_skills)
		staff.connectors.clear(); staff.connectors_initialized = false; staff.ensure_connectors()
		check("%s has purple ports" % id, not staff.connectors.is_empty() and staff.connectors.all(func(c): return c.color == "purple"), str(staff.connectors))
		wear([id])
		check("%s lends its spell" % id, STAFFS[id][1] in player.known_skills and player.get_total_intelligence() == 14)
	var grown = range(60).map(func(_i): return EquipmentGenerator.enhance_item(ItemDatabase.get_item_by_id("fire_staff"), 5, 2, "冴えた"))
	check("fine staffs are wiser", grown.all(func(s): return s.intelligence >= 10), str(grown.map(func(s): return s.intelligence).min()))
	check("a blade gains no wits from its make", range(30).all(func(_i): return EquipmentGenerator.enhance_item(ItemDatabase.get_item_by_id("long_sword"), 1, 0).intelligence in [0, 2, 4, 6]))

	# --- fire
	player.base_known_skills.assign(["fireball", "iceball", "lightning"])
	hall(); wear([]); e = foe(HERE + Vector2i(4, 0)); var other = foe(HERE + Vector2i(5, 0)); var far = foe(HERE + Vector2i(7, 0))
	await cast("fireball", cell(e))
	check("without a staff the fire stays on its target", e.status_effects.has("burn") and not other.status_effects.has("burn"))
	check("and burns as it always did", e.status_effects.burn.damage == 2)
	hall(); wear(["fire_staff"]); e = foe(HERE + Vector2i(4, 0)); other = foe(HERE + Vector2i(5, 0)); far = foe(HERE + Vector2i(7, 0))
	await cast("fireball", cell(e))
	check("nor does it leap to those beside with the staff of fire", e.status_effects.has("burn") and not other.status_effects.has("burn") and not far.status_effects.has("burn"))
	check("and bare floor does not burn", main._burning_grass.is_empty())
	check("and burns hotter", e.status_effects.burn.damage == 2 + 14 / 5, str(e.status_effects.burn))
	check("power counts half the wits again", SpellFocus.power(player, SkillDatabase.get_skill_by_id("fireball")) == 21 and SpellFocus.power(player, SkillDatabase.get_skill_by_id("iceball")) == 14)

	await fire_on_the_ground()

	# --- ice
	hall(); wear(["ice_staff"]); e = foe(HERE + Vector2i(4, 0))
	await cast("iceball", cell(e))
	check("the staff of ice holds a turn longer", e.status_effects.get(Frost.ID, {}).get("duration", 0) == 3, str(e.status_effects))
	before = e.hp
	e.take_damage(20, player, ["normal"])
	check("and the ice shatters worse", before - e.hp == 40, str(before - e.hp))

	# --- thunder
	hall(); wear([]); e = foe(HERE + Vector2i(1, 0)); other = foe(HERE + Vector2i(3, 0)); player.hp = 400
	await cast("lightning", cell(e))
	check("bare lightning stops at a gap", hurt(e) > 0 and hurt(other) == 0)
	check("and comes back to its caster", player.hp < 400, str(player.hp))
	hall(); wear(["thunder_staff"]); e = foe(HERE + Vector2i(1, 0)); other = foe(HERE + Vector2i(3, 0)); far = foe(HERE + Vector2i(6, 0)); player.hp = 400
	await cast("lightning", cell(e))
	check("the staff of thunder leaps a gap", hurt(e) == hurt(other) and hurt(other) == 8 + 21, "%d %d" % [hurt(e), hurt(other)])
	check("of one tile, no more", hurt(far) == 0)
	check("and spares its bearer", player.hp >= 400, str(player.hp))
	hall(); e = foe(HERE + Vector2i(1, 0)); other = foe(HERE + Vector2i(3, 0))
	main._map_data[HERE.x + 2][HERE.y] = 0
	main._setup_pathfinding()
	await cast("lightning", cell(e))
	check("but not through a wall", hurt(e) > 0 and hurt(other) == 0)
	hall(); e = foe(HERE + Vector2i(1, 0))
	var friend = foe(HERE + Vector2i(3, 0)); friend.add_to_group("allies")
	await cast("lightning", cell(e))
	check("nor across a gap to a friend", hurt(friend) == 0)

	# --- where they come from
	var found = {}
	for i in 1500:
		var item = ItemDatabase.get_random_item(3)
		found[item.id.split("_generated_")[0]] = true
	check("the dungeons hold them", STAFFS.keys().all(func(id): return found.has(id)))
	check("a mage deals in them", STAFFS.keys().all(func(id): return id in VillageTrade.ROLES.mage.stock[0]))
	var drops = ["ice_spirit", "spark_slime", "flame_scatterer"].map(func(id): return EnemyDatabase.get_enemy_def(id).loot)
	check("some casters drop one", drops[0].has("ice_staff") and drops[1].has("thunder_staff") and drops[2].has("fire_staff"), str(drops))
	print("failures=%d" % fails)
	quit(1 if fails else 0)
