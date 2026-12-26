class_name WorldMapTiles
extends RefCounted

# How the world map draws each kind of land. The same glyph-on-dark style as
# the dungeon tiles (one bevelled glyph per cell over a near-black ground),
# with the ground faintly tinted by the land, so the overview reads as the
# same world the player walks through. The minimap takes its colours from
# here too, so the two never disagree.

const W = MapDefinitions.WorldCell

# 5x7 glyphs added to the dungeon's glyph set (see TilesetManager._draw_ascii_char).
const GLYPHS = {
	"tree": [".###.", "#####", "#####", ".###.", "..#..", "..#..", "....."],
	"pine": ["..#..", ".###.", "..#..", ".###.", "#####", "..#..", "..#.."],
	"twin": [".#.#.", "#####", "#####", ".#.#.", ".#.#.", ".....", "....."],
	"tuft": [".....", ".....", ".....", ".....", "#.#.#", ".#.#.", "....."],
	"ripple": [".....", ".....", ".....", ".....", ".#.#.", "#.#.#", "....."],
	"dune": [".....", ".....", "..##.", ".#..#", "#....", ".....", "....."],
	"crack": [".....", ".....", "#...#", ".#.#.", "..#..", ".#...", "....."],
	"stones": [".....", ".....", ".....", ".###.", "#...#", ".###.", "....."],
	"hill": [".....", ".....", ".###.", "#...#", "#...#", ".....", "....."],
	"peak": [".....", "..#..", ".###.", ".###.", "#####", "#####", "....."],
	"reeds": ["#.#..", "#.#.#", "#.#.#", ".##.#", "..##.", ".....", "....."],
	"bubbles": [".....", ".....", ".....", "##.##", ".....", ".#.#.", "....."],
	"flake": [".....", ".#.#.", "..#..", ".#.#.", ".....", ".....", "....."],
	"ice": [".....", ".....", ".....", "#####", ".....", ".###.", "....."],
	"mystery": [".###.", "#...#", "...#.", "..#..", "..#..", ".....", "..#.."],
	"house": ["..#..", ".#.#.", "#...#", "#####", "#.#.#", "#.#.#", "#####"],
	"cave": [".###.", "#...#", "#...#", "#...#", ".#.#.", "##.##", "....."],
	"cobble": [".....", ".....", ".#...", "...#.", ".#...", ".....", "....."],
}

# One entry per look: the cells drawn with it, the ground, the glyph variants
# (chosen per cell by position, so a plain is not one repeated stamp) and
# whether the glyph gives off a faint glow (places people live or delve).
const LOOKS = [
	{"cells": [W.SEA], "bg": Color(0.02, 0.04, 0.08), "variants": [["~", Color(0.27, 0.45, 0.70)], ["~", Color(0.23, 0.39, 0.62)]]},
	{"cells": [W.COAST, W.LAKESHORE], "bg": Color(0.045, 0.05, 0.05), "variants": [["ripple", Color(0.40, 0.55, 0.62)], [".", Color(0.50, 0.47, 0.38)]]},
	{"cells": [W.RIVERBANK], "bg": Color(0.025, 0.045, 0.07), "variants": [["~", Color(0.32, 0.52, 0.74)]]},
	{"cells": [W.GRASS], "bg": Color(0.03, 0.05, 0.032), "variants": [[".", Color(0.32, 0.50, 0.32)], ["tuft", Color(0.30, 0.48, 0.30)], [".", Color(0.28, 0.44, 0.29)]]},
	{"cells": [W.GRASSLAND_EDGE], "bg": Color(0.035, 0.05, 0.03), "variants": [[".", Color(0.40, 0.50, 0.30)], [",", Color(0.42, 0.50, 0.30)]]},
	{"cells": [W.FOREST, W.FOREST_EDGE], "bg": Color(0.022, 0.042, 0.026), "variants": [["tree", Color(0.27, 0.52, 0.30)], ["tree", Color(0.24, 0.46, 0.27)]]},
	{"cells": [W.DEEP_FOREST], "bg": Color(0.015, 0.03, 0.02), "variants": [["twin", Color(0.20, 0.40, 0.24)], ["tree", Color(0.19, 0.37, 0.22)]]},
	{"cells": [W.CONIFER_FOREST], "bg": Color(0.02, 0.04, 0.035), "variants": [["pine", Color(0.27, 0.46, 0.40)], ["pine", Color(0.24, 0.41, 0.36)]]},
	{"cells": [W.DRYLAND], "bg": Color(0.05, 0.045, 0.03), "variants": [[",", Color(0.50, 0.44, 0.28)], [".", Color(0.46, 0.41, 0.28)], [".", Color(0.43, 0.39, 0.27)]]},
	{"cells": [W.DESERT, W.DESERT_EDGE], "bg": Color(0.07, 0.055, 0.03), "variants": [["dune", Color(0.62, 0.52, 0.32)], [".", Color(0.56, 0.47, 0.30)]]},
	{"cells": [W.WASTELAND], "bg": Color(0.05, 0.04, 0.035), "variants": [["crack", Color(0.48, 0.40, 0.34)], [".", Color(0.42, 0.36, 0.31)], [".", Color(0.40, 0.34, 0.30)]]},
	{"cells": [W.ROCKLAND], "bg": Color(0.04, 0.04, 0.042), "variants": [["stones", Color(0.52, 0.50, 0.47)], [".", Color(0.46, 0.45, 0.43)], [".", Color(0.43, 0.42, 0.40)]]},
	{"cells": [W.HIGHLAND], "bg": Color(0.04, 0.045, 0.035), "variants": [["hill", Color(0.50, 0.52, 0.40)], [".", Color(0.44, 0.46, 0.36)], [".", Color(0.41, 0.43, 0.34)]]},
	{"cells": [W.MOUNTAIN], "bg": Color(0.045, 0.042, 0.048), "variants": [["peak", Color(0.52, 0.50, 0.49)], ["peak", Color(0.45, 0.43, 0.43)]]},
	{"cells": [W.WETLAND], "bg": Color(0.022, 0.045, 0.042), "variants": [["reeds", Color(0.38, 0.52, 0.44)], ["ripple", Color(0.32, 0.48, 0.52)], [".", Color(0.34, 0.46, 0.42)]]},
	{"cells": [W.SWAMP, W.SWAMP_EDGE], "bg": Color(0.03, 0.04, 0.022), "variants": [["bubbles", Color(0.42, 0.46, 0.28)], ["reeds", Color(0.36, 0.42, 0.26)]]},
	{"cells": [W.SNOWLAND, W.SNOWLAND_EDGE], "bg": Color(0.07, 0.078, 0.095), "variants": [["flake", Color(0.80, 0.84, 0.90)], [".", Color(0.72, 0.76, 0.84)], [".", Color(0.68, 0.72, 0.80)]]},
	{"cells": [W.FROZEN_LAND], "bg": Color(0.04, 0.07, 0.09), "variants": [["ice", Color(0.62, 0.78, 0.88)], [".", Color(0.58, 0.72, 0.82)]]},
	{"cells": [W.ANOMALY_ZONE], "bg": Color(0.06, 0.03, 0.08), "variants": [["mystery", Color(0.66, 0.46, 0.80)]], "glow": true},
	{"cells": [W.ROAD], "bg": Color(0.075, 0.062, 0.045), "variants": [["cobble", Color(0.58, 0.52, 0.42)]]},
	{"cells": [W.VILLAGE], "bg": Color(0.07, 0.05, 0.025), "variants": [["house", Color(0.92, 0.72, 0.36)]], "glow": true},
	{"cells": [W.DUNGEON], "bg": Color(0.08, 0.025, 0.02), "variants": [["cave", Color(0.85, 0.36, 0.26)]], "glow": true},
]

static var _atlas_by_cell := {}
static var _look_by_cell := {}

static func _index():
	if not _atlas_by_cell.is_empty(): return
	var next = MapDefinitions.WORLD_ATLAS_START
	for look in LOOKS:
		var slots = []
		for variant in look.variants:
			slots.append(next)
			next += 1
		for cell in look.cells:
			_atlas_by_cell[cell] = slots
			_look_by_cell[cell] = look
	assert(next <= MapDefinitions.WORLD_ATLAS_START + MapDefinitions.WORLD_ATLAS_COUNT, "WorldMapTiles: too many world tiles for the atlas")

# Atlas cell for a world cell at pos (the variant is fixed per position).
static func atlas_for(cell: int, pos: Vector2i) -> Vector2i:
	_index()
	var slots: Array = _atlas_by_cell.get(cell, _atlas_by_cell[W.GRASS])
	if slots.size() == 1: return Vector2i(slots[0], 0)
	var h = absi((pos.x * 73856093) ^ (pos.y * 19349663))
	return Vector2i(slots[h % slots.size()], 0)

# Minimap colour: the land's ground lifted toward its glyph, so the minimap
# reads as a small copy of the world map.
static func minimap_color(cell: int) -> Color:
	_index()
	var look: Dictionary = _look_by_cell.get(cell, _look_by_cell[W.GRASS])
	var fg: Color = look.variants[0][1]
	if look.get("glow", false): return fg
	return look.bg.lerp(fg, 0.55)

# (atlas index, ground, glyph name, glyph colour, glow) for every tile to bake.
static func bake_list() -> Array:
	_index()
	var out = []
	var next = MapDefinitions.WORLD_ATLAS_START
	for look in LOOKS:
		for variant in look.variants:
			out.append([next, look.bg, variant[0], variant[1], look.get("glow", false)])
			next += 1
	return out
