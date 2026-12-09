class_name PlayerAppearance
extends RefCounted

## The player's hand-drawn look: a small pixel image kept in user://,
## shown on the map in place of the default "@" when present.
## Drawings can also be kept in a named library (user://sprites/).

const PATH := "user://player_sprite.png"
const LIBRARY_DIR := "user://sprites"
const SIZE := 16 # Default canvas size for a fresh drawing.
const SIZES := [16, 24, 32, 48, 64] # Selectable canvas resolutions.
const TILE := 32 # One map tile, in world pixels.

static func has_custom() -> bool:
	return FileAccess.file_exists(PATH)

static func load_image() -> Image:
	return _load(PATH) if has_custom() else null

static func save_image(img: Image) -> Error:
	return img.save_png(PATH)

static func clear() -> void:
	if has_custom():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))

static func is_blank(img: Image) -> bool:
	for x in range(img.get_width()):
		for y in range(img.get_height()):
			if img.get_pixel(x, y).a > 0.0:
				return false
	return true

## Crisp texture at the drawing's own resolution; callers scale it to a tile
## with `map_scale` so high-resolution drawings keep their detail when zoomed.
static func make_texture(img: Image) -> Texture2D:
	return ImageTexture.create_from_image(img)

static func map_scale(img_or_tex) -> float:
	return float(TILE) / float(maxi(1, img_or_tex.get_width()))

static func load_texture() -> Texture2D:
	var img := load_image()
	if img == null or is_blank(img):
		return null
	return make_texture(img)

## Nearest canvas size offered for an arbitrary width.
static func snap_size(width: int) -> int:
	var best: int = SIZES[0]
	for s in SIZES:
		if absi(s - width) < absi(best - width):
			best = s
	return best

static func _load(path: String) -> Image:
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		return null
	img.convert(Image.FORMAT_RGBA8)
	var side := snap_size(maxi(img.get_width(), img.get_height()))
	if img.get_size() != Vector2i(side, side):
		img.resize(side, side, Image.INTERPOLATE_NEAREST)
	return img

# ---------------------------------------------------------------- library

static func _library_path(name: String) -> String:
	return "%s/%s.png" % [LIBRARY_DIR, name.strip_edges().validate_filename()]

static func is_valid_name(name: String) -> bool:
	return not name.strip_edges().validate_filename().is_empty()

static func library_has(name: String) -> bool:
	return is_valid_name(name) and FileAccess.file_exists(_library_path(name))

static func save_to_library(name: String, img: Image) -> Error:
	if not is_valid_name(name):
		return ERR_INVALID_PARAMETER
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LIBRARY_DIR))
	return img.save_png(_library_path(name))

static func load_from_library(name: String) -> Image:
	return _load(_library_path(name)) if library_has(name) else null

static func delete_from_library(name: String) -> void:
	if library_has(name):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_library_path(name)))

## Saved drawing names, newest first.
static func list_library() -> Array[String]:
	var entries := []
	var dir := DirAccess.open(LIBRARY_DIR)
	if dir == null:
		return []
	for file in dir.get_files():
		if file.get_extension().to_lower() == "png":
			var path := "%s/%s" % [LIBRARY_DIR, file]
			entries.append([FileAccess.get_modified_time(path), file.get_basename()])
	entries.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	var names: Array[String] = []
	for e in entries:
		names.append(e[1])
	return names

# ---------------------------------------------------------------- template

## A plain adventurer to start from, so nobody faces an empty grid.
static func make_template() -> Image:
	var rows := [
		"................",
		"......hhhh......",
		".....hhhhhh.....",
		".....hssssh.....",
		".....sesses.....",
		".....ssssss.....",
		"......ssss......",
		"....cccccccc....",
		"...scccccccs....",
		"...sccbbbbcs....",
		"....cccccccc....",
		".....cc..cc.....",
		".....cc..cc.....",
		".....dd..dd.....",
		"....ddd..ddd....",
		"................",
	]
	var colors := {
		"h": Color(0.45, 0.30, 0.18),
		"s": Color(0.93, 0.78, 0.62),
		"e": Color(0.10, 0.10, 0.12),
		"c": Color(0.32, 0.44, 0.62),
		"b": Color(0.62, 0.48, 0.24),
		"d": Color(0.28, 0.22, 0.17),
	}
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(SIZE):
		var row: String = rows[y]
		for x in range(SIZE):
			var key := row.substr(x, 1)
			if colors.has(key):
				img.set_pixel(x, y, colors[key])
	return img
