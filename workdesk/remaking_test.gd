extends SceneTree

# The scroll of observation turns the ground in view into other lands, of any
# kind anywhere: never at the cost of a way, a thing or a life.

const C = MapDefinitions.CellType
const Remaking = preload("res://world/remaking.gd")
const FallenItems = preload("res://world/fallen_items.gd")
const SECONDS = 16.0 # spent on real floors

var fails := 0
var main
var player

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")
func at(who) -> Vector2i: return main.tile_map.local_to_map(who.position)
var shaky := {} # new ice and new cracked floor: no way to rely on
func walked(cell: Vector2i) -> bool:
	if shaky.has(cell): return false
	var kind = main._map_data[cell.x][cell.y]
	return not (kind in Remaking.SOLID or kind in Remaking.DEEP) or main._frozen_tiles.has(cell)

# Which tiles hang together for someone on foot.
func lands(straight: bool) -> Dictionary:
	var labels = {}
	var ways = Remaking.STRAIGHT if straight else Remaking.AROUND
	for x in main.MAP_WIDTH:
		for y in main.MAP_HEIGHT:
			var from = Vector2i(x, y)
			if labels.has(from) or not walked(from): continue
			var queue = [from]
			var label = labels.size()
			labels[from] = label
			while not queue.is_empty():
				var cell = queue.pop_back()
				for way in ways:
					var next = cell + way
					if labels.has(next) or not main._is_grid_in_bounds(next) or not walked(next): continue
					labels[next] = label
					queue.append(next)
	return labels

func is_shaky(cell: Vector2i) -> bool: return main._map_data[cell.x][cell.y] == C.ICE or main.terrain_features.is_cracked(cell)

func things() -> Dictionary:
	var out = {}
	for group in ["entities", "items", "torches", "corpses", "world_objects"]:
		for node in main.get_tree().get_nodes_in_group(group): if node is Node2D and not node.is_queued_for_deletion(): out[node] = at(node)
	return out

var tally := {"tries": 0, "cut": 0, "sealed": 0, "moved": 0, "ground": 0, "far": 0, "small": 0, "deep": 0, "stairs": 0, "changed": 0, "area": 0, "ms": 0, "worst": 0, "alien": 0, "abyss": 0, "open": 0, "hidden": 0, "surface": 0, "swims": 0, "lonely": 0, "pinched": 0}
var worst := ""
var kinds := {} # what came of all the ground that was changed
var laid := {}
var natives := {} # what the floor had of itself

# One reading, with everything that has to be so afterwards.
func reading(what: String):
	shaky = {}
	main._calculate_fov()
	var before = main._map_data.duplicate(true)
	var old_shaky = {}
	for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT: if is_shaky(Vector2i(x, y)): old_shaky[Vector2i(x, y)] = true
	var old = lands(false)
	var old_straight = lands(true)
	var placed = things()
	var creatures = []
	for who in placed: if who.is_in_group("entities") and not who.is_in_group("items") and "hp" in who: creatures.append([who, who.hp])
	var seen = main._visible_tiles.duplicate(true)
	var began = Time.get_ticks_msec()
	var changed = Remaking.remake(main)
	var took = Time.get_ticks_msec() - began
	tally.ms += took
	tally.worst = maxi(tally.worst, took)
	tally.tries += 1
	tally.changed += changed.size()
	var kept = placed.values()
	var here = at(player)
	var may_fall = FallenItems.floor_below(main) != ""
	var remade = {}
	for cell in changed: remade[cell] = true
	for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT:
		var cell = Vector2i(x, y)
		if is_shaky(cell) and (not old_shaky.has(cell) or remade.has(cell)): shaky[cell] = true
	var foreign = false
	for cell in changed:
		var kind = main._map_data[cell.x][cell.y]
		kinds[kind] = kinds.get(kind, 0) + 1
		foreign = foreign or not natives.has(kind)
		if kind in Remaking.GROUND: tally.open += 1
		var over = main.terrain_features.kind_at(cell)
		if over != "": laid[over] = laid.get(over, 0) + 1
		if not may_fall and (kind == C.PIT or over == "cracked"): tally.abyss += 1
	if foreign: tally.alien += 1
	var now = lands(false)
	# Whatever hung together still does: the land that stays, that is. New ground
	# may well be laid on the other bank of a river.
	var meets = {}
	var home = here
	for cell in old:
		if seen[cell.x][cell.y] and before[cell.x][cell.y] in Remaking.GROUND and not cell in kept: continue
		if not now.has(cell):
			tally.cut += 1
			worst = "%s at %s: %s is no ground any more" % [what, home, cell]
			break
		if not meets.has(old[cell]): meets[old[cell]] = now[cell]
		elif meets[old[cell]] != now[cell]:
			tally.cut += 1
			worst = "%s at %s: %s" % [what, home, cell]
			break
	# Foes and the ways the game finds by itself do not squeeze past corners.
	var now_straight = lands(true)
	meets = {}
	for cell in old_straight:
		if seen[cell.x][cell.y] and before[cell.x][cell.y] in Remaking.GROUND and not cell in kept: continue
		if not meets.has(old_straight[cell]): meets[old_straight[cell]] = now_straight.get(cell, -1)
		elif meets[old_straight[cell]] != now_straight.get(cell, -1):
			tally.pinched += 1
			worst = "%s at %s: %s by corners only" % [what, home, cell]
			break
	for pair in creatures:
		var who = pair[0]
		if not is_instance_valid(who) or who.hp != pair[1] or at(who) != placed[who]: tally.moved += 1; continue
		var cell = at(who)
		if main._map_data[cell.x][cell.y] != before[cell.x][cell.y]: tally.ground += 1
		if seen[cell.x][cell.y] and Vector2(cell).distance_to(home) <= 8 and walked(cell) and walked(home) and now[cell] != now[home]: tally.sealed += 1; worst = "%s: %s from %s" % [what, cell, home]
	for thing in placed:
		if not is_instance_valid(thing) or at(thing) != placed[thing]: tally.moved += 1; continue
		var cell = placed[thing]
		if main._map_data[cell.x][cell.y] != before[cell.x][cell.y]: tally.ground += 1
	for x in main.MAP_WIDTH:
		for y in main.MAP_HEIGHT:
			var was = before[x][y]
			var is_now = main._map_data[x][y]
			if was == is_now: continue
			if not was in Remaking.SOLID + Remaking.DEEP + Remaking.GROUND: tally.stairs += 1
			if Vector2(x, y).distance_to(home) > Remaking.REACH + Remaking.DEPTH * 1.5: tally.far += 1
			if not seen[x][y] and was != C.WALL: tally.hidden += 1
			if is_now in Remaking.DEEP and maxi(absi(x - home.x), absi(y - home.y)) <= 1: tally.deep += 1
	# Someone who was swimming comes to shore.
	if not walked(home) and not Remaking.AROUND.any(func(way): return walked(home + way)): tally.lonely += 1
	if changed.size() < 12: tally.small += 1

func run():
	seed(int(OS.get_environment("SEED")) if OS.has_environment("SEED") else 4)
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 10: await process_frame
	main.set_process(false)
	player = main.player
	player.max_hp = 500; player.hp = 500
	await by_hand()
	await real_floors()
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)

# --- read out of the bag
func read_it():
	var item = ItemDatabase.get_item_by_id("scroll_observation")
	player.equipment_component.bag_data.add_item(item)
	player.use_item(item)
	await create_timer(0.3).timeout
	while main._current_game_state != main.TurnPhase.PLAYER_TURN: await process_frame
	var left = player.equipment_component.bag_data.items.any(func(i): return i.id == "scroll_observation")
	if left: player.equipment_component.bag_data.remove_item(item)
	return not left

func by_hand():
	var item = ItemDatabase.get_item_by_id("scroll_observation")
	check("it says what it does", "でたらめな地形" in item.description and "\n" in item.description and item.description == ItemDatabase._get_fallback_items().filter(func(i): return i.id == item.id)[0].description, item.description)
	main._change_floor(2, 1)
	for i in 5: await process_frame
	for enemy in get_nodes_in_group("enemies"): enemy.free() # one of them might stun the player, and more turns go by
	var before = main._map_data.duplicate(true)
	var turn = main._turn_count
	var used = await read_it()
	check("reading it remakes the ground, uses it up and takes the turn", used and main._map_data != before and main._turn_count == turn + 1)
	# In a hall of my own.
	for group in ["enemies", "npcs", "items", "torches", "world_objects"]: for node in get_nodes_in_group(group): node.free()
	main.world_objects.objects.clear()
	main._traps.clear(); main._burning_grass.clear(); main._hazards.clear(); main.terrain_features.clear_all()
	for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT: main._map_data[x][y] = C.FLOOR if x > 20 and x < 30 and y > 20 and y < 28 else C.WALL
	for x in range(22, 25): for y in range(22, 25): main._map_data[x][y] = C.LAVA
	main._map_data[29][27] = C.STAIRS
	main._map_data[20][24] = C.DOOR_CLOSED
	for x in range(8, 20): main._map_data[x][24] = C.FLOOR
	player.position = Vector2(26, 24) * 32
	main._traps[Vector2i(28, 22)] = {"type": "poison_gas", "is_revealed": false}
	main._hazards[Vector2i(27, 22)] = {"type": "acid_puddle", "duration": 9, "damage": 1}
	main.terrain_features.add(Vector2i(28, 25), "oil")
	main.terrain_features.add(Vector2i(28, 26), "oil")
	main._burning_grass[Vector2i(28, 26)] = {"turns_remaining": 3}
	main._setup_pathfinding()
	main._calculate_fov()
	var changed = Remaking.remake(main)
	check("a hall gets another shape", changed.size() > 40, str(changed.size()))
	check("nothing deep is beside the player", Remaking.AROUND.all(func(way): return not main._map_data[26 + way.x][24 + way.y] in Remaking.DEEP))
	check("stairs, door and its frame stand", main._map_data[29][27] == C.STAIRS and main._map_data[20][24] == C.DOOR_CLOSED and main._map_data[20][23] == C.WALL and main._map_data[20][25] == C.WALL)
	check("traps, acid and fire are gone with it", main._traps.is_empty() and main._hazards.is_empty() and main._burning_grass.is_empty())
	var now = lands(false)
	check("stairs and passage can be reached", now[Vector2i(29, 27)] == now[Vector2i(26, 24)] and now[Vector2i(8, 24)] == now[Vector2i(26, 24)])
	check("the paths know of it", main._astar_grid.is_point_solid(changed.filter(func(c): return main._map_data[c.x][c.y] in Remaking.SOLID)[0]) and not main._astar_grid.get_id_path(Vector2i(26, 24), Vector2i(29, 27)).is_empty())
	check("what is not seen from here is kept from view", changed.all(func(c): return main._visible_tiles[c.x][c.y] == main._has_line_of_sight(at(player), c) or at(player).distance_to(c) > 8))
	# Where it does not work.
	main._change_floor(1, main.campaign.FINAL_BRANCH) if false else null
	var floor_was = main.current_floor
	main.current_floor = main.campaign.VILLAGE_FLOOR
	before = main._map_data.duplicate(true)
	turn = main._turn_count
	used = await read_it()
	check("in a village nothing moves and it is not used up", not used and main._map_data == before and main._turn_count == turn)
	main.current_floor = floor_was
	var branch = main._current_branch
	main._current_branch = main.campaign.FINAL_BRANCH
	check("nor before the furnace", Remaking.refusal(main) != "")
	main._current_branch = branch
	check("elsewhere it does", Remaking.refusal(main) == "")

# --- many real floors, from many places on them
func real_floors():
	var began = Time.get_ticks_msec()
	var spots = []
	for branch in [0, 2, 3, 4, 5]: for level in [1, 3, 4, 5, 8, 11]: spots.append([level, branch])
	for level in 3: spots.append([level + 1, 10])
	for level in MapDefinitions.TOWER_TOP: spots.append([level + 1, MapDefinitions.TOWER])
	# And under the open sky, up to where the next area begins.
	for i in 14:
		var area = Vector2i(randi_range(4, 45), randi_range(4, 45))
		if main.countryside().is_passable(area) and main._world_map_data[area.x][area.y] != MapDefinitions.WorldCell.VILLAGE: spots.append([0, 0, area])
	spots.shuffle()
	var astray = 0
	var places = {}
	for spot in spots:
		if Time.get_ticks_msec() - began > SECONDS * 1000: break
		if spot.size() > 2:
			main._current_branch = 0
			main._change_floor(0, 0, false, false, spot[2])
			tally.surface += 1
		else:
			# From inside the beginner dungeon one gets nowhere else: not from there, then.
			main._current_branch = 0
			main.current_floor = 99
			main._change_floor(spot[0], spot[1])
		for i in 2: await process_frame
		if main.current_floor != spot[0] or main._current_branch != spot[1]: astray += 1
		var place = "surface" if spot.size() > 2 else str(spot[1])
		places[place] = places.get(place, 0) + 1
		natives = {}
		for x in main.MAP_WIDTH: for y in main.MAP_HEIGHT: natives[main._map_data[x][y]] = true
		var land = []
		for x in range(4, 46): for y in range(4, 46): if walked(Vector2i(x, y)): land.append(Vector2i(x, y))
		var lakes = []
		for x in range(4, 46): for y in range(4, 46): if main._map_data[x][y] == C.WATER: lakes.append(Vector2i(x, y))
		for i in 5:
			var swims = i == 4 and not lakes.is_empty()
			var where = lakes[randi() % lakes.size()] if swims else land[randi() % land.size()]
			if (not swims and not walked(where)) or things().values().has(where): continue
			if swims: tally.swims += 1
			player.position = Vector2(where) * 32
			reading("floor %d of %d%s" % [spot[0], spot[1], " " + str(spot[2]) if spot.size() > 2 else ""])
	print("floors ", tally, " worst ", worst)
	print("places ", places)
	check("every floor was the one meant", astray == 0, str(astray))
	print("kinds ", kinds, " laid ", laid, " open %.2f" % (float(tally.open) / maxi(1, tally.changed)))
	check("there were enough of them", tally.tries > 40, str(tally.tries))
	var all = {}
	for land in Remaking.LANDS: for kind in land.solid + land.ground + land.deep: all[kind] = true
	check("anything may come of it", all.keys().all(func(kind): return kinds.get(kind, 0) > 0) and laid.size() == 3 and all.size() == Remaking.SOLID.size() - 1 + Remaking.DEEP.size() + Remaking.GROUND.size(), "%s %s" % [kinds, laid])
	check("nearly always something the place never had", tally.alien * 10 >= tally.tries * 9, "%d of %d" % [tally.alien, tally.tries])
	check("no hole where there is nothing below", tally.abyss == 0, str(tally.abyss))
	check("no way is ever cut", tally.cut == 0, worst)
	check("nor made one that only squeezes past corners", tally.pinched == 0, worst)
	check("nobody in view is walled off", tally.sealed == 0, worst)
	check("not even from the water", tally.lonely == 0, "%d of %d" % [tally.lonely, tally.swims])
	check("nobody and nothing is moved or hurt, and all keep their ground", tally.moved == 0 and tally.ground == 0, str(tally))
	check("stairs and doors are left alone", tally.stairs == 0)
	check("nothing deep opens beside the player", tally.deep == 0)
	check("it reaches as far as one sees, and into rock only beyond", tally.far == 0 and tally.hidden == 0, str(tally))
	check("nearly always it makes a difference", tally.small * 10 <= tally.tries, "%d of %d" % [tally.small, tally.tries])
	check("quickly", tally.worst < 700, str(tally.worst))
