extends RefCounted

# The gate that opens where a star warden falls. Whoever steps through comes out
# at the surface entrance of the same dungeon, or in the starting village. It is
# one of the world objects, so it stays on its floor and in the save.

const KIND = "star_gate"
const Placement = preload("res://world/placement.gd")
const StrikeEffect = preload("res://world/strike_effect.gd")
const GROUND = FallenItems.GROUND
const VILLAGE = 1

static func on_floor(main):
	for thing in main.world_objects.objects:
		if is_instance_valid(thing) and thing.get_kind() == KIND: return thing
	return null

# Opens it on that tile, or on the nearest one that will bear it.
static func open(main, at: Vector2i):
	if on_floor(main) != null: return
	var cell = _ground_near(main, at)
	var seen: bool = main._visible_tiles[cell.x][cell.y] == true
	main.world_objects._spawn({"kind": KIND, "x": cell.x, "y": cell.y, "discovered": seen})
	main.world_objects.refresh_visibility()
	StrikeEffect.strike(main, [cell], "recall")

# For journeys in which the warden fell before there were gates: where it lies
# still, or else about where it stood.
static func make_up_for(main):
	if on_floor(main) != null: return
	var stood: Vector2i = main.campaign._farthest_reachable_cell()
	for corpse in main.corpse_manager.corpses:
		if is_instance_valid(corpse) and corpse.enemy_id.begins_with("seal_warden_"): stood = corpse.death_grid
	open(main, stood)
	main.campaign._log("この階のどこかに、星の門が開いている。星守のいた場所だ。")

static func _bears(main, cell: Vector2i) -> bool:
	return main._map_data[cell.x][cell.y] in GROUND and not main._traps.has(cell) and main.world_objects.object_at(cell) == null and not main.terrain_features.is_cracked(cell)

static func _ground_near(main, at: Vector2i) -> Vector2i:
	if main._is_grid_in_bounds(at) and _bears(main, at): return at
	var best = at
	var least = INF
	for cell in Placement.on_foot(main):
		var distance = Vector2(cell).distance_squared_to(Vector2(at))
		if distance >= least or not _bears(main, cell): continue
		least = distance
		best = cell
	return best

# Asks where to, and goes there. It takes no turn, like the stairs.
static func enter(main):
	var dungeon = MapDefinitions.dungeon_name(main._current_branch)
	var epoch = main._floor_epoch
	main._cancel_active_auto_movement()
	main._is_processing_action = true
	var where = await main.ask_which("星の門の向こうに、ふたつの景色が見える。\n門はこちら側にしかない。", ["%sの入口へ（地上）" % dungeon, "見上げの里へ"])
	main._is_processing_action = false
	if where < 0 or epoch != main._floor_epoch or main.player.hp <= 0: return
	if where == VILLAGE: main.campaign.go_home("星の門をくぐり、見上げの里へ帰り着いた。")
	else: main.campaign.go_to_entrance("星の門をくぐり、%sの入口へ出た。" % dungeon)
