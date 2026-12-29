extends RefCounted

# 位置替え: the player and someone in sight trade places. Whatever lies under
# the two of them then has its say: a rune the player was standing on now has
# the other one on it, and who cannot swim flounders where the player swam.

const TerrainTactics = preload("res://world/terrain_tactics.gd")
const GridVisualMotion = preload("res://actors/grid_visual_motion.gd")
const StrikeEffect = preload("res://world/strike_effect.gd")
const C = MapDefinitions.CellType
const TILE = MapDefinitions.TILE_SIZE

const ID = "place_swap"
const TINT = Color("e3a8ff")

# Only who the player knows to be there; a creature lying in the grass unseen,
# or passing for an item, does not give itself away by this.
static func other_at(main, cell: Vector2i):
	var other = TerrainTactics.creature_at(main, cell, main.player)
	return other if other != null and main._can_player_recognize_entity(other) else null

# Why the two cannot change places; "" when they can.
static func refusal(main, skill: Dictionary, cell: Vector2i) -> String:
	var player = main.player
	if player.has_status_effect("rooted"): return "根付いていて使えない！"
	var here: Vector2i = main.tile_map.local_to_map(player.position)
	if not main._is_grid_in_bounds(cell): return "そこには使えない。"
	if MapDefinitions.steps(here, cell) > skill.range: return "射程が足りない！"
	if not main._visible_tiles[cell.x][cell.y] or not main._has_line_of_sight(here, cell): return "そこは見えない！"
	var other = other_at(main, cell)
	if other == null: return "入れ替わる相手がいない。"
	var its_name = TerrainTactics._name_of(main, other)
	if other.is_in_group("npcs") and not other.is_in_group("allies"): return "%s とは入れ替われない。" % its_name
	if "status_effects" in other and other.status_effects.has("rooted"): return "%s は根を張っていて動かない。" % its_name
	if TerrainTactics.is_key_enemy(other) or ("ai_type" in other and int(other.ai_type) == TerrainTactics.IMMOBILE_AI): return "%s はびくともしない。" % its_name
	var ground = main._map_data[cell.x][cell.y]
	if ground in TerrainTactics.SOLID or not main._is_walkable(cell, player.can_swim): return "%s のいる所には立てない。" % its_name
	return ""

# What the cursor says over a spot where it works.
static func promise(main, _skill: Dictionary, cell: Vector2i) -> String:
	return "%s と入れ替わる" % TerrainTactics._name_of(main, other_at(main, cell))

static func perform(main, _skill: Dictionary, cell: Vector2i):
	var epoch = main._floor_epoch
	var player = main.player
	var other = other_at(main, cell)
	var here: Vector2i = main.tile_map.local_to_map(player.position)
	main._cancel_active_auto_movement()
	for one in [player, other]: GridVisualMotion.reset(one)
	player.position = Vector2(cell) * TILE
	other.position = Vector2(here) * TILE
	if other.is_in_group("enemies"): TerrainTactics.notice(other, main)
	main._calculate_fov()
	main._draw_map()
	StrikeEffect.strike(main, [here, cell], "swap")
	TerrainTactics._log(main, "%s と場所を入れ替わった！" % TerrainTactics._name_of(main, other), TINT)
	TerrainTactics.land(main, other, here)
	if epoch == main._floor_epoch: TerrainTactics.land(main, player, cell)
