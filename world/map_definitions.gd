class_name MapDefinitions
extends RefCounted

const TILE_SIZE = 32
const TOWER = 20 # the tower by the wayside: its floors count upwards, and none of it is needed to win
const TOWER_TOP = 5
const MAP_WIDTH = 50
const MAP_HEIGHT = 50

# Pit variations must not overlap crystal animation (46..61) or stairs (77).
const PIT_ATLAS_START = 91
# Plain wooden floorboards inside village houses (no glow, no magic).
const PLANK_ATLAS = PIT_ATLAS_START + 16
# World map lands (see WorldMapTiles), after everything the local maps use.
const WORLD_ATLAS_START = PIT_ATLAS_START + 17
const WORLD_ATLAS_COUNT = 48
# Iron doors: shut, open, locked. The wooden ones are 36 to 38.
const IRON_DOOR_ATLAS = WORLD_ATLAS_START + WORLD_ATLAS_COUNT
const TILE_ATLAS_COUNT = IRON_DOOR_ATLAS + 3

# 50x50のマップ密度を従来の50x30に近づける。
const ROOM_MAX_COUNT = 30
const ROOM_MIN_SIZE = 3
const ROOM_MAX_SIZE = 8

enum CellType { WALL, FLOOR, WATER, STAIRS, GRASS, STAIRS_BLUE, STAIRS_GREEN, DOOR_CLOSED, DOOR_OPEN, DOOR_LOCKED, ICE, LAVA, ASH, VOLCANIC_ASH, CRYSTAL_FLOOR, STAIRS_RED, STAIRS_PURPLE, PIT, STAIRS_UP, STAIRS_GOLD, TREE, TREE_FRUIT, ROCK, WOOD_WALL, PLANK_FLOOR, FURNITURE }
# FURNITURE is floorboards with something on them that nobody walks over (WorldObjectDefs, "solid").
# It hides nothing and stops no shot. When the thing is gone the tile is PLANK_FLOOR again.
const COLORED_STAIRS = [CellType.STAIRS_BLUE, CellType.STAIRS_GREEN, CellType.STAIRS_RED, CellType.STAIRS_PURPLE] # drawn over a floor tile

enum WorldCell {
	SEA,
	GRASS,
	FOREST,
	MOUNTAIN,
	VILLAGE,
	DUNGEON,
	ROAD,
	# New biomes
	DEEP_FOREST,
	CONIFER_FOREST,
	DRYLAND,
	DESERT,
	ROCKLAND,
	WETLAND,
	SWAMP,
	HIGHLAND,
	SNOWLAND,
	FROZEN_LAND,
	COAST,
	RIVERBANK,
	LAKESHORE,
	WASTELAND,
	ANOMALY_ZONE,
	# Transition zones
	GRASSLAND_EDGE,
	FOREST_EDGE,
	DESERT_EDGE,
	SNOWLAND_EDGE,
	SWAMP_EDGE
}

# One name per dungeon, shared by the minimap, the log and the journal.
const DUNGEON_NAMES = {
	0: "石の迷宮",
	2: "水の迷宮",
	3: "森の迷宮",
	4: "火山の迷宮",
	5: "結晶の迷宮",
	10: "始まりの迷宮",
	20: "星図にない塔",
	90: "天底",
}

# How far one tile is from another, for whatever the player aims: counted in steps
# from tile to tile, a slanting one being a step like any other. A range of 5 is
# five of them, in every direction.
static func steps(from: Vector2i, to: Vector2i) -> int:
	var gap = (to - from).abs()
	return maxi(gap.x, gap.y)

static func dungeon_name(branch: int) -> String:
	return DUNGEON_NAMES.get(branch, "未知の迷宮")

# "水の迷宮 地下3階" / "地上"
static func floor_label(floor_number: int, branch: int) -> String:
	if floor_number <= 0:
		return "地上"
	return ("%s %s" % [dungeon_name(branch), floor_text(floor_number, branch)]).strip_edges()

# "地下3階", or "3階" in the tower; the bottom of the sky has no floors to count
static func floor_text(floor_number: int, branch: int) -> String:
	if branch == 90: return ""
	return ("%d階" if branch == TOWER else "地下%d階") % floor_number
