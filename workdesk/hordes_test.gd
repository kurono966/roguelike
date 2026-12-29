extends SceneTree

# Packs that roam the country (world/hordes.gd): where they are, how they come
# upon the player and follow, and what becomes of them when their leader falls.

const W = MapDefinitions.WorldCell
const C = MapDefinitions.CellType
const SAVE = "user://hordes_test.cfg"

var fails := 0
var main
var player
var campaign
var hordes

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
func members() -> Array: return hordes._members()
func leader(): return members().filter(func(foe): return foe.horde[1])[0]
func cell_of(who) -> Vector2i: return main.tile_map.local_to_map(who.position)
func go(area: Vector2i):
	main._zoom_out_to_world_map()
	main._world_player_pos = area
	main._zoom_in_to_local_map()
	await rest()
func alone():
	main._turn_count = 1
	for one in get_nodes_in_group("enemies") + get_nodes_in_group("npcs"): one.free()
func pass_turns(n: int):
	for i in n:
		campaign.elapsed_turns += 1
		hordes.tick()

func run():
	seed(31)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	await wait(12)
	player = main.player
	campaign = main.campaign
	hordes = campaign.hordes
	player.exp_to_next_level = 1 << 40
	campaign.open_sky.held = {"hour": 12.0, "weather": "clear"}
	var home: Vector2i = main._world_player_pos

	# --- where they are
	hordes.tick()
	check("a few packs are about when the journey begins", hordes.packs.size() == 3, str(hordes.packs.size()))
	check("small ones, for a beginner", hordes.packs.all(func(one): return one.tier == 0 and one.pack.size() <= 4))
	check("none of them close to the first village", hordes.packs.all(func(one): return MapDefinitions.steps(one.at, home) >= 4 and MapDefinitions.steps(one.at, home) <= 9))
	check("each in a land of its own that lets one in", hordes.packs.all(func(one): return hordes.lets_in(one.at) and hordes.at(one.at) == one))
	check("nobody is made of flesh before the player is there", members().is_empty())
	for one in hordes.packs: one.kind = "swarm" # some lie still by day
	var places = {}
	for i in 40:
		for one in hordes.packs: places[one.at] = true
		pass_turns(10)
	check("they roam", places.size() > 3, str(places.keys()))
	check("but not far, nor into villages and dungeons", hordes.packs.all(func(one): return hordes.lets_in(one.at) and MapDefinitions.steps(one.at, one.home) <= 4))
	check("and are not more than there should be", hordes.packs.size() <= 3)
	check("a beginner is not pursued", hordes.packs.all(func(one): return one.chase == 0))

	# --- a meadow with one pack in it
	hordes.packs.clear()
	hordes._next_birth = 1 << 40
	var land = Vector2i(20, 20)
	for x in range(15, 26): for y in range(15, 26): main._world_map_data[x][y] = W.GRASS
	player.level = 5
	player.max_hp = 500
	player.hp = 500
	var one = hordes.raise("goblins", land, campaign.elapsed_turns)
	check("further on they are larger", one.tier == 1 and one.pack.size() >= 4 and one.pack.size() <= 6, str(one.pack.size()))
	await go(land + Vector2i(5, 0))
	alone()
	hordes.tick()
	check("the lands around stay quiet", members().is_empty() and get_nodes_in_group("enemies").is_empty())

	# --- on the world map
	main._zoom_out_to_world_map()
	var words = main._world_cell_tooltip(land)
	check("the map tells who is there, how many, and who leads", "小鬼の一団（%d体・主は大鬼）" % (one.pack.size() + 1) in words and "うろついている" in words, words)
	await wait()
	check("and shows them", hordes._looks.has("goblins"))
	main._world_player_pos = land + Vector2i(3, 0)
	var beyond = land + Vector2i(-3, 0)
	var way = main.travel.way_to(beyond)
	check("a traveller goes round them", not way.is_empty() and not land in way.areas, str(way.get("areas")))
	check("but goes to them if told to", main.travel.way_to(land).areas.back() == land)
	hordes.packs.clear()
	var straight = main.travel.way_to(beyond)
	check("at the price of a small detour", way.steps >= straight.steps and way.steps <= straight.steps + 160, "%d %d" % [way.steps, straight.steps])
	for step in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]: hordes.raise("goblins", beyond + step, campaign.elapsed_turns)
	words = main._world_cell_tooltip(beyond)
	check("where there is no way round, the map says so", "途中に小鬼の一団がいる" in words, "%s %s %s %s" % [words, main._is_on_world_map, main.target_manager.targeting_travel, main._current_game_state])
	var broken = 0
	var tried = 0
	for i in 400:
		hordes.packs.clear()
		var to = main._world_player_pos + Vector2i(randi_range(-9, 9), randi_range(-9, 9))
		for n in 6: hordes.raise("goblins", main._world_player_pos + Vector2i(randi_range(-9, 9), randi_range(-9, 9)), 0)
		var goes = main.travel.way_to(to)
		if goes.is_empty(): continue
		tried += 1
		var last = main._world_player_pos
		for area in goes.areas:
			if hordes._off(area) == 0 or absi(area.x - last.x) + absi(area.y - last.y) != 1 or not main.countryside().is_passable(area): broken += 1
			last = area
		if last != to: broken += 1
	check("whatever they stand in, a way leads from land to land and there", tried > 100 and broken == 0, "%d of %d" % [broken, tried])
	hordes.packs = [one]
	check("and only there", not "途中に" in main._world_cell_tooltip(beyond))
	main._zoom_in_to_local_map()
	await rest()

	# --- the land they are in
	one.due = 1 << 40
	await go(land)
	alone()
	main.travel.goal = beyond
	main.travel.walking = true
	hordes.tick()
	check("they are all there", one.out and members().size() >= 5 and members().size() == hordes.size_of(one), str(members().size()))
	check("which is said, and stops whoever walks by himself", said("この土地には小鬼の一団がいる") and not main.travel.walking)
	main.travel.goal = null
	check("out of sight, and not next to the player", members().all(func(foe): return not main._visible_tiles[cell_of(foe).x][cell_of(foe).y] and MapDefinitions.steps(cell_of(foe), here()) >= 12))
	check("close together", members().all(func(foe): return MapDefinitions.steps(cell_of(foe), cell_of(leader())) <= 6))
	check("one of them leads, and has a title to its name", members().filter(func(foe): return foe.horde[1]).size() == 1 and leader().enemy_id == "orc" and not leader().titles.is_empty(), leader().enemy_name)
	check("they do not come twice", (func(): var n = members().size(); hordes.tick(); return members().size() == n).call())
	var crowd = get_nodes_in_group("enemies").size()
	for i in 30: main._try_spawn_periodic_enemy()
	check("and nobody else turns up there", get_nodes_in_group("enemies").size() == crowd)

	# --- the map opened over them, and folded again
	var heads = members().size()
	var title = leader().enemy_name
	main._zoom_out_to_world_map()
	check("they are counted on the map while it lies open", hordes.size_of(one) == heads and "この土地にいる" in main._world_cell_tooltip(land))
	main._zoom_in_to_local_map()
	await rest()
	check("and stand where they stood", members().size() == heads and leader().enemy_name == title)

	# --- left behind
	var wounded = leader()
	wounded.hp = wounded.max_hp / 2
	members().filter(func(foe): return not foe.horde[1])[0].free()
	await go(land + Vector2i(2, 0))
	alone()
	hordes.tick()
	check("left alone they stay with their land", one.out and hordes.size_of(one) == heads - 1)
	one.due = campaign.elapsed_turns
	one.calm_until = 1 << 40
	pass_turns(1)
	check("until they move on, as many as are left", not one.out and one.pack.size() == heads - 2 and one.at != land, "%s %d" % [one.at, one.pack.size()])
	check("with their wounds", one.lead.share > 0.4 and one.lead.share < 0.6, str(one.lead.share))
	check("and nobody stays behind", main._floor_caches["local_overworld_20_20"].enemies.filter(func(data): return not data.heat.horde.is_empty()).is_empty())

	# --- they come after the player
	await go(land)
	alone()
	one.at = land + Vector2i(2, 0)
	one.home = one.at
	one.calm_until = 0
	one.due = campaign.elapsed_turns + 1
	hordes._was_in = land
	pass_turns(1)
	check("a pack two lands off sets out for the player", one.at == land + Vector2i(1, 0) and one.chase == 1, "%s %d" % [one.at, one.chase])
	check("which can be noticed", said("東の土地から、小鬼の一団がこちらへ向かってくる"))
	check("on the map as well", "こちらを追っている" in hordes.tooltip(one.at))
	pass_turns(46)
	check("and comes in over the border", one.out and one.at == land and said("東から、小鬼の一団がこの土地に入ってきた"), str(one.at))
	check("on that side", members().all(func(foe): return cell_of(foe).x >= 40), str(members().map(cell_of)))
	check("under the same leader, hurt as it was", leader().enemy_name == title and leader().hp < leader().max_hp)
	check("knowing where to go", members().all(func(foe): return foe.hunting))
	var far = MapDefinitions.steps(cell_of(leader()), here())
	for i in 6: await main._end_player_turn(main._floor_epoch); await rest()
	check("which they do", members().size() > 0 and members().any(func(foe): return MapDefinitions.steps(cell_of(foe), here()) < far - 2))

	# --- slipping away
	for foe in members(): foe.noticed_player = true
	await go(land + Vector2i(-1, 0))
	alone()
	var now = campaign.elapsed_turns
	hordes.tick()
	check("whoever slips over the border is followed", one.due <= now + 10)
	pass_turns(11)
	check("before long", one.out and one.at == main._world_player_pos)
	one.chase = 4
	await go(land + Vector2i(-2, 0))
	alone()
	hordes.tick()
	one.due = campaign.elapsed_turns
	pass_turns(1)
	check("but not for ever", said("追うのをあきらめた") and one.calm_until > campaign.elapsed_turns and one.chase == 0)

	# --- fog, villages and the light of day
	hordes.packs.clear()
	one = hordes.raise("goblins", land + Vector2i(2, 0), campaign.elapsed_turns)
	await go(land)
	alone()
	check("by day it would see the player", hordes.is_after(one, campaign.elapsed_turns, true))
	campaign.open_sky.held.weather = "fog"
	check("in fog it does not", not hordes.is_after(one, campaign.elapsed_turns, true))
	campaign.open_sky.held.weather = "clear"
	main._world_map_data[land.x][land.y] = W.VILLAGE
	check("nobody is followed into a village", not hordes.is_after(one, campaign.elapsed_turns, true) and not hordes.lets_in(land))
	main._world_map_data[land.x][land.y] = W.GRASS
	hordes.packs.clear()
	player.level = 8
	one = hordes.raise("bones", land + Vector2i(2, 2), campaign.elapsed_turns)
	pass_turns(300)
	check("the dead lie still by day", one.at == land + Vector2i(2, 2) and "夜になると" in hordes.tooltip(one.at))
	campaign.open_sky.held.hour = 23.0
	pass_turns(100)
	check("and walk at night", one.at != land + Vector2i(2, 2))
	campaign.open_sky.held.hour = 12.0

	# --- who is met when
	var met = func() -> Array:
		var kinds = []
		for i in 300:
			var kind = hordes._kind_for(land)
			if not kind in kinds: kinds.append(kind)
		return kinds
	var late = met.call()
	check("at home in the green, by night or by day", "goblins" in late and "bones" in late and not "lizards" in late and not "swarm" in late, str(late))
	check("the red ogre waits for two of the stars", not "ogres" in late)
	campaign.cores.assign([0, 2])
	check("and is there then", "ogres" in met.call())
	campaign.cores.clear()
	player.level = 1
	var early = met.call()
	check("a beginner meets vermin", early.all(func(kind): return kind in ["swarm", "slimes", "bats"]), str(early))
	player.level = 5

	# --- the leader falls
	hordes.packs.clear()
	alone()
	one = hordes.raise("goblins", land, campaign.elapsed_turns)
	hordes.tick()
	var followers = members().filter(func(foe): return not foe.horde[1])
	var stood = followers[0].position
	for x in 6: main._map_data[here().x + x][here().y] = C.GRASS
	followers[0].position = player.position + Vector2(4 * 32, 0)
	main._calculate_fov()
	check("a pack lies hidden in the grass like anyone else", not main._can_player_recognize_entity(followers[0]))
	var led_from = leader().position
	leader().position = player.position + Vector2(3 * 32, 0)
	main.visibility_manager.update_entity_visibility()
	check("and so does its leader, name and all", not main._can_player_recognize_entity(leader()) and not leader().visible)
	leader().position = led_from
	followers[0].position = player.position + Vector2(32, 0)
	check("but not from someone right beside it", main._can_player_recognize_entity(followers[0]))
	followers[0].position = player.position + Vector2(4 * 32, 0)
	var ear = ItemDatabase.get_item_by_id("bat_ear")
	player.equipment_component.equipment_data.items.append(ear)
	check("nor from a bat's ear", main._can_player_recognize_entity(followers[0]))
	player.equipment_component.equipment_data.items.erase(ear)
	main._map_data[here().x + 4][here().y] = C.FLOOR
	check("out of the grass all can see it", main._can_player_recognize_entity(followers[0]))
	main._map_data[here().x + 4][here().y] = C.GRASS
	followers[0].position = stood
	check("another pack", followers.size() >= 4 and hordes.is_here())
	followers[0].take_damage(9999, player, ["normal"])
	check("a follower's fall changes nothing", hordes.packs == [one] and hordes.size_of(one) == followers.size())
	var purse = player.gold
	leader().take_damage(9999, player, ["normal"])
	await wait()
	check("the leader's does: the pack is no more", hordes.packs.is_empty() and members().is_empty() and said("群れの主が倒れた"))
	var left = get_nodes_in_group("enemies").filter(func(foe): return not foe.is_queued_for_deletion())
	check("the rest scatter", left.size() == followers.size() - 1 and left.any(func(foe): return foe.fear >= 50), str(left.map(func(foe): return foe.fear)))
	check("and their hoard is the player's", player.gold >= purse + 35 and said("貯めこんでいた"), "%d %d" % [purse, player.gold])
	var coward = left.filter(func(foe): return foe.fear >= 50)[0]
	coward.position = player.position + Vector2(64, 0)
	main._calculate_fov()
	var hp = player.hp
	var gap = MapDefinitions.steps(cell_of(coward), here())
	for other in left: if other != coward: other.free()
	var trail = [cell_of(coward)]
	for i in 4:
		await main._end_player_turn(main._floor_epoch)
		await rest()
		if is_instance_valid(coward): trail.append([cell_of(coward), coward.fear])
	check("those who flee do not strike", player.hp == hp and (not is_instance_valid(coward) or MapDefinitions.steps(cell_of(coward), here()) > gap), "%d %d at %s %s" % [hp, player.hp, here(), trail])

	# --- without the player's doing
	alone()
	one = hordes.raise("goblins", land, campaign.elapsed_turns)
	hordes.tick()
	purse = player.gold
	leader().take_damage(9999, members().filter(func(foe): return not foe.horde[1])[0], ["normal"])
	check("no hoard for whom others killed", hordes.packs.is_empty() and player.gold == purse)

	# --- saved and loaded
	alone()
	one = hordes.raise("goblins", land, campaign.elapsed_turns)
	hordes.raise("ogres", land + Vector2i(4, 0), campaign.elapsed_turns)
	hordes.tick()
	heads = members().size()
	title = leader().enemy_name
	var kept = hordes.pack()
	var saver = root.get_node("SaveManager")
	check("a journey with packs can be saved", saver.save_game(player, main, SAVE))
	alone()
	hordes.packs.clear()
	await main._load_game(SAVE)
	await wait(6)
	await rest()
	player = main.player
	check("and goes on with them", hordes.packs.size() == 2 and members().size() == heads and leader().enemy_name == title, "%d %d of %d" % [hordes.packs.size(), members().size(), heads])
	check("in the same places", hordes.packs.map(func(it): return it.at) == kept.packs.map(func(it): return it.at))
	hordes.tick()
	check("without coming twice", members().size() == heads)
	hordes.unpack({})
	check("older journeys have none, until new ones come", hordes.packs.is_empty() and hordes._next_birth == -1)
	for foe in members(): foe.free()

	# --- below ground, and at the end
	hordes.packs.clear()
	hordes._next_birth = 1 << 40
	main._change_floor(1, 0)
	await wait(6)
	await rest()
	var above: Vector2i = main._world_player_pos
	one = hordes.raise("goblins", above, campaign.elapsed_turns)
	one.due = 1 << 40
	hordes.tick()
	check("nobody comes down the stairs", members().is_empty() and not hordes.is_here() and hordes.at(above) != null, "floor %d, here %s, members %s, packs %s, in %s" % [main.current_floor, hordes.is_here(), members().map(func(foe): return foe.horde), hordes.packs, main._world_player_pos])
	campaign.guardian_defeated = true
	campaign.furnace_quiet = true
	hordes.tick()
	check("when the star has calmed the country is calm as well", hordes.packs.is_empty())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("FAILURES: ", fails)
	quit(1 if fails else 0)
