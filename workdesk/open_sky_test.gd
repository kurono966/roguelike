extends SceneTree

# The hour of the day and the weather (world/open_sky.gd): how far one sees and
# is seen, what rain, snow and storms do, who is about at night, and the inn.

const W = MapDefinitions.WorldCell
const C = MapDefinitions.CellType
const SAVE = "user://open_sky_test.cfg"
const EnemyScene = preload("res://actors/enemy/enemy.tscn")

var fails := 0
var main
var player
var sky
var campaign

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func wait(n := 3): for i in n: await process_frame
func rest():
	await process_frame
	for i in 600:
		if main.is_at_rest(): return
		await process_frame
func said(text: String, lines := 8) -> bool: return text in str(root.get_node("LogUI").log_history.slice(-lines))
func here() -> Vector2i: return main.tile_map.local_to_map(player.position)
func hold(hour: float, falls := "clear"):
	sky.held = {"hour": hour, "weather": falls}
	sky.tell()
	main._calculate_fov()
func alone():
	main._turn_count = 1
	for one in get_nodes_in_group("enemies") + get_nodes_in_group("npcs"): one.free()

# An open meadow, without anybody or anything on it.
func meadow(at := Vector2i(25, 25)):
	alone()
	main.world_objects.clear_all()
	main.terrain_features.features.clear()
	for state in [main._burning_grass, main._steam_tiles, main._poison_gas_tiles, main._frozen_tiles]: state.clear()
	for x in MapDefinitions.MAP_WIDTH: for y in MapDefinitions.MAP_HEIGHT: main._map_data[x][y] = C.FLOOR
	for column in main._height_data: column.fill(0)
	player.position = Vector2(at) * 32
	main._last_player_grid_pos = at
	sky._roofs_of = []
	main._setup_pathfinding()
	main._calculate_fov()

func foe(id: String, at: Vector2i):
	var one = EnemyScene.instantiate()
	one.position = Vector2(at) * 32
	one.apply_definition(EnemyDatabase.get_enemy_def(id))
	one.add_to_group("enemies")
	one.add_to_group("entities")
	main.add_child(one)
	return one

func farthest() -> int: # to the right, along the row
	var reach = 0
	for x in range(here().x, MapDefinitions.MAP_WIDTH): if main._visible_tiles[x][here().y]: reach = x - here().x
	return reach

func run():
	seed(21)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	await wait(12)
	player = main.player
	campaign = main.campaign
	sky = campaign.open_sky
	player.exp_to_next_level = 1 << 40

	# --- the clock
	check("one sets out before sunrise, under a clear sky", sky.phase() == "dawn" and sky.weather() == "clear" and sky.sight() == 8, "%s %s %d" % [sky.phase(), sky.weather(), sky.sight()])
	check("the screen tells the hour, the weather and how far one sees", campaign.sky_line.visible and campaign.sky_line.get_child(1).text == "明け方 4時" and campaign.sky_line.get_child(2).text == "晴れ · 視界 8", campaign.sky_line.get_child(1).text)
	campaign.elapsed_turns = 20 * 8
	check("twenty turns are an hour", is_equal_approx(sky.hour_of_day(), 12.0) and sky.phase() == "noon")
	campaign.elapsed_turns = 480
	check("and a day has 480", is_equal_approx(sky.hour_of_day(), 4.0))
	var seen = range(0, 480).map(func(turn): campaign.elapsed_turns = turn; return sky.phase())
	check("night follows evening, and morning dawn", seen[39] == "dawn" and seen[40] == "morning" and seen[299] == "evening" and seen[300] == "night" and seen[479] == "night")
	campaign.elapsed_turns = 0
	campaign.heat.turns = 10 * 1000
	check("a deeper night is a longer one", is_equal_approx(sky.night_from(), 16.0) and is_equal_approx(sky.night_until(), 7.0))
	campaign.heat.turns = 0
	campaign.elapsed_turns = 100
	check("until this very hour it is a whole day", sky.turns_to(9.0) == 480 and sky.turns_to(10.0) == 20, "%d" % sky.turns_to(9.0))
	check("it tells how long until the next part of the day", sky.turns_to_next_phase() == 20, str(sky.turns_to_next_phase()))

	check("nobody has to be woken on the first morning", not sky.is_bedtime(4.0) and sky.is_bedtime(3.5) and not sky.is_bedtime(21.0))

	# --- the weather by itself
	campaign.elapsed_turns = 119
	check("the first morning is fair", range(0, 50, 5).all(func(x): return sky.over(Vector2i(x, x)) == "clear"))
	var kinds := {}
	var changes = 0
	var hours_seen = 0
	for x in range(2, 48, 6):
		for y in range(2, 48, 6):
			var last = ""
			for hour in range(30, 30 + 24 * 6):
				var falls = sky.weather_at(Vector2i(x, y), hour)
				kinds[falls] = kinds.get(falls, 0) + 1
				hours_seen += 1
				if last != "" and falls != last: changes += 1
				last = falls
	check("later there is every sort of it, fair for the most part", kinds.has("rain") or kinds.has("snow") or kinds.has("sand"), str(kinds))
	check("mostly dry", (kinds.get("clear", 0) + kinds.get("cloud", 0) + kinds.get("stars", 0)) > hours_seen * 0.55, str(kinds))
	check("it does not change every hour", changes < hours_seen * 0.3, "%d in %d" % [changes, hours_seen])
	check("and comes out the same whenever it is asked", sky.weather_at(Vector2i(9, 9), 77) == sky.weather_at(Vector2i(9, 9), 77))
	campaign.elapsed_turns = 100

	# --- out in the country
	main._zoom_out_to_world_map()
	var land = Vector2i(20, 20)
	for x in range(18, 23): for y in range(18, 23): main._world_map_data[x][y] = W.GRASS
	main._world_player_pos = land
	main._zoom_in_to_local_map()
	await wait(6)
	await rest()
	meadow()

	# --- seeing
	hold(12.0)
	check("fifteen tiles by day", sky.sight() == 15 and farthest() == 15, "%d %d" % [sky.sight(), farthest()])
	hold(17.0)
	var at_dusk = sky.sight()
	check("fewer in the evening", at_dusk < 15 and at_dusk >= 8 and farthest() == at_dusk, str(at_dusk))
	var hours = range(16, 40).map(func(half):
		hold(half / 2.0)
		return sky.sight())
	check("less and less as it grows dark, never by a leap", range(1, hours.size()).all(func(i): return hours[i] <= hours[i - 1] and hours[i - 1] - hours[i] <= 5) and hours[0] == 15 and hours.back() == 6, str(hours))
	hold(23.0)
	check("six at night", sky.sight() == 6 and farthest() == 6)
	check("which is said", said("日が暮れた") and said("6マス"))
	# --- where the sight ends is drawn
	var edge = main.sight_edge
	var middle = Vector2(here()) * 32 + Vector2(16, 16)
	check("a line runs all round at night, where the sight ends", edge.strength() == 1.0 and edge.ends().size() >= 40 and edge.ends().all(func(line): return absf(((line[0] + line[1]) / 2.0).distance_to(middle) / 32.0 - 6.0) < 1.0), str(edge.ends().size()))
	check("and it stays as it is", not edge.is_processing())
	hold(12.0)
	check("there is none by day", edge.strength() == 0.0)
	hold(12.0, "fog")
	check("but in a fog", edge.strength() == 1.0)
	hold(12.0, "rain")
	check("and a fainter one in the rain", edge.strength() > 0.0 and edge.strength() < 1.0)
	hold(23.0)
	campaign.cores.assign([2, 3])
	check("two guiding stars give a tile back", sky.sight() == 7)
	campaign.cores.clear()
	for one in [[12.0, "rain", 11], [12.0, "storm", 9], [12.0, "fog", 5], [12.0, "sand", 5], [12.0, "snow", 11], [23.0, "stars", 8], [23.0, "storm", 4]]:
		hold(one[0], one[1])
		check("%s at %d leaves %d" % [one[1], one[0], one[2]], sky.sight() == one[2] and farthest() == one[2], "%d %d" % [sky.sight(), farthest()])
	# --- far off and unaware
	hold(12.0)
	var far_one = foe("goblin", here() + Vector2i(13, 0))
	main.visibility_manager.update_entity_visibility()
	check("a foe thirteen tiles off is seen by day", main._get_visible_enemies() == [far_one])
	check("but stops nobody", main._get_enemies_of_concern().is_empty())
	far_one.noticed_player = true
	check("unless it is coming", main._get_enemies_of_concern() == [far_one])
	far_one.noticed_player = false
	far_one.position = Vector2(here() + Vector2i(9, 0)) * 32
	check("or close", main._get_enemies_of_concern() == [far_one])
	check("newcomers keep out of view", sky.unseen_from() == 16)
	far_one.free()
	hold(23.0)
	check("at night no nearer than before", sky.unseen_from() == 10)
	main._burning_grass[Vector2i(34, 25)] = {"turns_remaining": 5, "spread_chance": 0}
	main._calculate_fov()
	check("a fire shows from afar at night, with what is around it", main._visible_tiles[34][25] and main._visible_tiles[33][24] and not main._visible_tiles[32][28] and not main._visible_tiles[25][33])
	var lit_foe = foe("goblin", Vector2i(33, 25))
	main._calculate_fov()
	check("and who stands by it", lit_foe.visible)
	hold(17.0)
	check("in daylight and at dusk it adds nothing", farthest() == sky.sight() and sky._lit.is_empty(), str(farthest()))
	hold(23.0)
	main._burning_grass.clear()
	main._calculate_fov()
	check("without the fire nobody is seen there", not lit_foe.visible)

	# --- being seen
	var turns = main.turn_manager
	lit_foe.position = Vector2(33, 25) * 32 # eight tiles off
	hold(12.0)
	check("by day a goblin sees eight tiles off", turns.can_actor_see(lit_foe, player))
	hold(23.0)
	check("at night it does not", not turns.can_actor_see(lit_foe, player))
	var bat = foe("bat", Vector2i(25, 33))
	check("but a bat does", turns.can_actor_see(bat, player))
	main._burning_grass[Vector2i(25, 26)] = {"turns_remaining": 5, "spread_chance": 0}
	main._calculate_fov()
	check("by a fire one is seen all the same", turns.can_actor_see(lit_foe, player))
	main._burning_grass.clear()
	hold(12.0, "fog")
	lit_foe.position = Vector2(30, 25) * 32
	bat.position = Vector2(25, 30) * 32
	check("in fog nobody sees farther than four tiles", not turns.can_actor_see(lit_foe, player) and not turns.can_actor_see(bat, player))
	lit_foe.position = Vector2(29, 25) * 32
	check("but so far they do", turns.can_actor_see(lit_foe, player))

	# --- wet
	var hurt = func(who, amount, element):
		who.hp = who.max_hp
		who.take_damage(amount, null, [element])
		var lost = who.max_hp - who.hp
		who.hp = who.max_hp
		return lost
	player.max_hp = 200
	player.hp = 200
	lit_foe.max_hp = 200
	hold(12.0)
	var dry = [hurt.call(player, 40, "electric"), hurt.call(player, 40, "fire"), hurt.call(lit_foe, 40, "electric"), hurt.call(player, 40, "normal")]
	hold(12.0, "rain")
	var wet = [hurt.call(player, 40, "electric"), hurt.call(player, 40, "fire"), hurt.call(lit_foe, 40, "electric"), hurt.call(player, 40, "normal")]
	check("in the rain lightning hurts more and fire less, the player and the foes", wet[0] == roundi(dry[0] * 1.25) and wet[1] == roundi(dry[1] * 0.75) and wet[2] == roundi(dry[2] * 1.25) and wet[3] == dry[3], "%s %s" % [dry, wet])
	player.apply_effect("burn", {"duration": 5, "damage": 1})
	lit_foe.apply_effect("burn", {"duration": 5, "damage": 1})
	sky.tick()
	check("and puts out who burns", not player.has_status_effect("burn") and not lit_foe.status_effects.has("burn"))
	alone()
	var burn_down = func(falls):
		meadow()
		for x in range(10, 40): for y in range(10, 40): main._map_data[x][y] = C.GRASS
		main._map_data[25][25] = C.FLOOR
		hold(12.0, falls)
		for x in range(12, 38, 5): for y in range(12, 38, 5): main.hazard_manager.ignite_grass(Vector2i(x, y))
		for turn in 14: main.hazard_manager.process_burning_grass()
		var bare = 0
		for x in range(10, 40): for y in range(10, 40): bare += int(main._map_data[x][y] == C.FLOOR)
		return bare + main._burning_grass.size()
	var in_sun = burn_down.call("clear")
	var in_rain = burn_down.call("rain")
	var in_sand = burn_down.call("sand")
	check("a fire that eats the meadow in the sun hardly spreads in the rain", in_rain < in_sun / 4, "%d and %d" % [in_sun, in_rain])
	check("and flies in a sandstorm", in_sand >= in_sun, "%d and %d" % [in_sun, in_sand])
	meadow()
	var gas = func(falls):
		hold(12.0, falls)
		main._poison_gas_tiles.clear()
		main._poison_gas_tiles[Vector2i(40, 40)] = {"turns_remaining": 9, "density": 1}
		var lasts = 0
		while not main._poison_gas_tiles.is_empty() and lasts < 30:
			main.hazard_manager.process_poison_gas()
			lasts += 1
		return lasts
	check("gas thins out sooner in the rain", gas.call("rain") < gas.call("clear"))

	# --- under a roof
	meadow()
	for x in range(30, 35): for y in range(23, 28): if x in [30, 34] or y in [23, 27]: main._map_data[x][y] = C.WOOD_WALL
	main._map_data[30][25] = C.DOOR_CLOSED
	sky._roofs_of = []
	check("the inside of a house is not under the sky", not sky.under_sky(Vector2i(32, 25)) and sky.under_sky(Vector2i(28, 25)))
	hold(12.0, "rain")
	check("where it does not rain", not sky.soaks(Vector2i(32, 25)) and sky.soaks(Vector2i(28, 25)))

	# --- a storm
	meadow()
	hold(12.0, "storm")
	var victim = foe("goblin", Vector2i(28, 25))
	victim.max_hp = 100
	victim.hp = 100
	sky.aim_at(Vector2i(28, 25))
	check("lightning is announced", sky.marks.size() == 5 and victim.hp == 100)
	var before = player.hp
	sky.held.weather = "rain" # no second one
	sky.tick()
	check("and strikes whoever stayed", sky.marks.is_empty() and victim.hp < 100 and player.hp == before, str(victim.hp))
	sky.aim_at(here())
	check("with a word to the player", said("空が光った"))
	player.position += Vector2(96, 0)
	before = player.hp
	sky.tick()
	check("who can step aside", player.hp == before)
	sky.aim_at(here())
	sky.tick()
	check("or be hurt, but not beyond reason", player.hp < before and before - player.hp <= 25, str(before - player.hp))
	player.hp = player.max_hp
	var near = 0
	hold(12.0, "storm")
	main.travel.walking = true
	for i in 400:
		sky.marks.clear()
		sky._aim()
		if here() in sky.marks: near += 1
	main.travel.walking = false
	sky.marks.clear()
	check("nobody is aimed at who walks by himself", near == 0)

	# --- snow and star dust
	meadow()
	for x in range(20, 24): for y in range(20, 24): main._map_data[x][y] = C.WATER
	main._setup_pathfinding()
	hold(12.0, "snow")
	for i in 3: sky.tick()
	var ice = main._frozen_tiles.keys()
	check("ponds freeze from the rim", ice.size() >= 4 and ice.all(func(cell): return main._map_data[cell.x][cell.y] == C.ICE) and not Vector2i(21, 21) in ice.slice(0, 2), str(ice))
	check("and can be walked on", main._is_walkable(ice[0], false))
	hold(23.0, "stars")
	player.max_mp = 50
	player.mp = 10
	for turn in 80:
		campaign.elapsed_turns += 1
		sky.tick()
	check("star dust gives MP back", player.mp == 20, str(player.mp))

	# --- the night's company
	hold(12.0)
	var by_day = sky.company([]).size()
	hold(23.0)
	var at_night = sky.company([]).map(func(kind): return kind.id)
	check("others are about at night", by_day == 0 and "gravekeeper" in at_night and not "shadow" in at_night, str(at_night))
	check("and turn up more often", sky.arrivals(50) == 30)
	hold(12.0)
	check("by day as ever", sky.arrivals(50) == 50)

	# --- light
	hold(12.0)
	var noon = main._area_lighting()
	hold(23.0)
	var night = main._area_lighting()
	check("noon is bright and the night dark", noon[0].get_luminance() > night[0].get_luminance() * 3.0 and night[2] > noon[2])
	check("the lamp reaches as far as one sees", is_equal_approx(player.get_node("PointLight2D").texture_scale, 3.2 * 6 / 8))
	hold(12.0, "rain")
	check("rain falls where it can be seen", main.sky_veil.visible and main.sky_veil.falls == "rain")
	hold(12.0)
	check("and not when it is dry", not main.sky_veil.visible)
	check("each hour has its sounds", Ambience.air_for(main) == "wild_day")
	hold(12.0, "storm")
	check("and the storm its own", Ambience.air_for(main) == "storm")

	# --- waiting for the evening
	hold(12.0)
	meadow()
	sky.held = {"weather": "clear"}
	campaign.elapsed_turns = 480 + 238 # a little before four
	player.hp = player.max_hp
	player.mp = player.max_mp
	player.hunger = 100
	sky.tell()
	check("it is noon still", sky.phase() == "noon")
	main._start_rest()
	check("with nothing to recover one waits for the hour", main._is_resting and said("時が移るのを待つ"))
	for i in 900:
		if not main._is_resting: break
		await process_frame
	check("until it has come", not main._is_resting and sky.phase() == "evening" and said("待つのをやめた"), sky.hour_text())

	# --- the map
	campaign.elapsed_turns = 900
	sky.held = {}
	await rest()
	main._zoom_out_to_world_map()
	main.travel.open()
	var other = land + Vector2i(1, 0)
	var words = main._world_cell_tooltip(other)
	check("the map tells the weather there and when one arrives", "天気：" + sky.WEATHER[sky.over(other)].name in words and "着くころ：" in words, words)
	main.travel.close()
	await wait(4)

	# --- the village at night
	main._zoom_out_to_world_map()
	main._world_player_pos = main._starting_village_pos
	main._zoom_in_to_local_map()
	await wait(6)
	await rest()
	var folk = get_nodes_in_group("npcs").filter(func(npc): return npc.home_rect.size != Vector2i.ZERO)
	hold(12.0)
	check("by day everybody is up", folk.size() > 1 and not folk.any(func(npc): return sky.is_abed(npc)), str(folk.size()))
	hold(23.5)
	var sleepers = folk.filter(func(npc): return sky.is_abed(npc))
	check("late at night the people sleep", sleepers.size() > 0 and sleepers.all(func(npc): return npc.dozing), str(sleepers.size()))
	check("which the list says as well", campaign.requests.mark_for(sleepers[0])[0] == "眠っている", str(campaign.requests.mark_for(sleepers[0])))
	check("one sees by the lamps", sky.sight() == 8)
	var sleeper = sleepers[0]
	var grid = main.tile_map.local_to_map(sleeper.position)
	player.position = sleeper.position + Vector2(32, 0)
	check("who sleeps sees nothing", not turns.can_actor_see(sleeper, player))
	var regard = sleeper.affection
	check("to be woken is no pleasure", sky.rouse(sleeper) != "" and sleeper.affection == regard - 5 and not sky.is_abed(sleeper) and not sleeper.dozing)
	check("once a night", sky.rouse(sleeper) == "")
	hold(12.0, "storm")
	for i in 200: sky._aim()
	check("lightning spares the village", sky.marks.is_empty())
	hold(23.5)
	check("a village has no more monsters for being dark", sky.company([]).is_empty())

	# --- the inn
	var keeper = folk[0]
	keeper.enemy_name = "宿の主人"
	check("the innkeeper is up at all hours", not sky.is_abed(keeper))
	check("and has a bed for the night", sky.inn_offers(keeper).size() == 1)
	hold(12.0)
	check("or for the afternoon", sky.inn_offers(keeper).size() == 2)
	sky.held = {"weather": "clear"}
	campaign.elapsed_turns = 480 + 340 # nine at night
	player.gold = 5
	check("not for nothing", not sky.takes_bed(sky.inn_offers(keeper)[0]) and player.gold == 5 and said("所持金が足りない"))
	player.gold = 100
	player.hp = 20
	player.deep_wound = 60
	player.mp = 0
	player.hunger = 60
	var deepened = campaign.heat.turns
	var clock = campaign.elapsed_turns
	check("a bed is taken", sky.takes_bed(sky.inn_offers(keeper)[0]) and player.gold < 100 and sky.has_bed())
	campaign.slumber.stay(keeper)
	Engine.time_scale = 20.0
	while player.asleep != "": await process_frame
	Engine.time_scale = 1.0
	check("until morning", sky.phase() == "morning" and campaign.elapsed_turns > clock + 150, sky.hour_text())
	check("everything heals", player.hp == player.max_hp and player.deep_wound == 0 and player.mp == player.max_mp)
	check("one is hungrier, and the night deeper by as many turns", player.hunger < 60 and player.hunger > 40 and campaign.heat.turns - deepened == campaign.elapsed_turns - clock, "%d %d" % [player.hunger, campaign.heat.turns - deepened])

	# --- below ground
	hold(23.0, "storm")
	main._change_floor(1, 0)
	await wait(6)
	await rest()
	check("no weather in a dungeon, and the same light by night", sky.weather() == "" and sky.sight() == 8 and main.visibility_manager.current_fov_radius == 8 and not main.sky_veil.visible and main.sight_edge.strength() == 0.0)
	check("nor longer sight for the foes", sky.foe_sight(player, here()) == 10.0 and sky.arrivals(50) == 50)
	check("the hour is still told", campaign.sky_line.get_child(1).text == "夜 23時" and not campaign.sky_line.get_child(2).visible, campaign.sky_line.get_child(1).text)
	check("dungeon damage is as ever", hurt.call(player, 40, "electric") == dry[0])

	# --- saved and loaded
	sky.held = {}
	var kept = campaign.serialize()
	campaign.elapsed_turns = 5
	sky.unpack({})
	campaign.restore(kept)
	check("the hour is kept", campaign.elapsed_turns == kept.elapsed_turns and sky.pack() == kept.open_sky)
	print("failures=", fails)
	quit(1 if fails else 0)
