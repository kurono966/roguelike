class_name AppearancePresets
extends RefCounted

## Hand-authored chibi pixel characters (32x32) for the appearance editor.
## Each figure is described as text: the left half of every row is written
## out and mirrored, then a few asymmetric pixels (hair clips, ahoge) are
## laid on top. Letters map to colours per preset.

const SIZE := 32

# Shared chibi body, left half (x 0..15). Columns 0-5 hold twin tails or
# stay empty; columns 6-15 are head and body.
const HEAD := [
	"..........", # 0
	"....oooooo", # 1
	"..oohhhhhh", # 2
	".ohhhlhhhh", # 3
	"ohhhllhhhh", # 4
	"ohhhhhhhhh", # 5
	"ohhhhhhhhh", # 6
	"ohhhhhhhhh", # 7
	"ohhhhhhhhh", # 8
	"ohhhhhHhhh", # 9
	"ohhsssssss", # 10
	"ohhsssssss", # 11
	"ohsoooosss", # 12
	"ohsewEesss", # 13
	"ohseEEesss", # 14
	"ohseEwesss", # 15
	"ohsseessss", # 16
	"ohbbsssssm", # 17
	".oSsssssss", # 18
	"..ooSsssss", # 19
	"....oooSss", # 20
	"....oWWrrr", # 21
	"...oWccWrr", # 22
	"..osoccCWW", # 23
	"..osocccWW", # 24
	"..oSoccccW", # 25
	".oWccccccc", # 26
	"oWWccccccc", # 27
	"oWWWWWWWWW", # 28
	"oooosssso.", # 29
	"...okkkko.", # 30
	"...oooooo.", # 31
]

const TWIN_TAILS := {
	4: "..oo..", 5: ".ohro.", 6: "ohhhho",
	7: "ohhHho", 8: "ohhHho", 9: "ohhHho", 10: "ohhHho", 11: "ohhHho",
	12: "ohhHho", 13: "ohhHho", 14: "ohhHho", 15: "ohhHho", 16: "ohhHho",
	17: "ohhHho", 18: "ohhHho", 19: ".ohHo.", 20: "..oo..",
}

# Fuller side hair for short styles: overrides columns 0-6, so the head
# outline at column 6 opens up and the hair puffs out past the cheeks.
const SHORT_VOLUME := {
	4: ".....oo",
	5: "....ohh",
	6: "...ohhh",
	7: "...ohhh",
	8: "..ohhhh",
	9: "..ohHhh",
	10: "..ohHhh",
	11: "..ohHhh",
	12: "..ohHhh",
	13: "..ohHhh",
	14: "..ohHhh",
	15: "..ohHHh",
	16: "...ohHh",
	17: "...ohHh",
	18: "....ohh",
	19: "....oo.",
}

const CAT_EARS := {
	0: "..o.......",
	1: "..oo......",
	2: "..oio.oooo",
	3: ".ohiiohhhh",
}

static func _outline() -> Color: return Color(0.23, 0.13, 0.20)
static func _skin() -> Dictionary:
	return {"s": Color(1.0, 0.89, 0.80), "S": Color(0.96, 0.74, 0.68), "b": Color(1.0, 0.62, 0.66), "m": Color(0.80, 0.32, 0.38), "w": Color(1, 1, 1)}

static func list() -> Array:
	return [
		{"name": "まほうしょうじょ", "image": _magical_girl()},
		{"name": "ねこみみ", "image": _cat_girl()},
		{"name": "ゆうしゃくん", "image": _hero_boy()},
		{"name": "ミントのまじょ", "image": _mint_witch()},
	]

static func _magical_girl() -> Image:
	var c := _skin()
	c.merge({
		"h": Color(1.0, 0.58, 0.76), "H": Color(0.86, 0.40, 0.62), "l": Color(1.0, 0.82, 0.90),
		"e": Color(0.32, 0.18, 0.48), "E": Color(0.62, 0.40, 0.92),
		"c": Color(0.55, 0.78, 1.0), "C": Color(0.40, 0.60, 0.92), "W": Color(0.99, 0.97, 1.0),
		"r": Color(0.98, 0.32, 0.45), "k": Color(0.62, 0.28, 0.52), "i": Color(1, 0.7, 0.8),
	})
	var img := _build(TWIN_TAILS, {}, c)
	# A star clip on one side.
	_dots(img, Color(1.0, 0.86, 0.34), [Vector2i(21, 4), Vector2i(20, 5), Vector2i(21, 5), Vector2i(22, 5), Vector2i(21, 6)])
	return img

static func _cat_girl() -> Image:
	var c := _skin()
	c.merge({
		"h": Color(1.0, 0.66, 0.32), "H": Color(0.88, 0.48, 0.22), "l": Color(1.0, 0.85, 0.55),
		"e": Color(0.16, 0.36, 0.22), "E": Color(0.36, 0.78, 0.46), "i": Color(1.0, 0.72, 0.76),
		"c": Color(1.0, 0.86, 0.40), "C": Color(0.92, 0.70, 0.26), "W": Color(1.0, 0.98, 0.92),
		"r": Color(0.95, 0.42, 0.50), "k": Color(0.55, 0.35, 0.26),
	})
	var img := _build({}, CAT_EARS, c, SHORT_VOLUME)
	# A curled tail peeking out on the right.
	var o := _outline()
	_dots(img, o, [Vector2i(27, 22), Vector2i(28, 21), Vector2i(29, 21), Vector2i(30, 22), Vector2i(30, 23), Vector2i(29, 24), Vector2i(27, 25), Vector2i(26, 25)])
	_dots(img, c["h"], [Vector2i(28, 22), Vector2i(29, 22), Vector2i(29, 23), Vector2i(28, 23), Vector2i(28, 24), Vector2i(27, 24), Vector2i(27, 23)])
	return img

static func _hero_boy() -> Image:
	var c := _skin()
	c.merge({
		"h": Color(0.56, 0.36, 0.22), "H": Color(0.42, 0.26, 0.16), "l": Color(0.78, 0.56, 0.36),
		"e": Color(0.14, 0.24, 0.46), "E": Color(0.36, 0.62, 0.98),
		"c": Color(0.36, 0.70, 0.50), "C": Color(0.26, 0.54, 0.40), "W": Color(0.98, 0.82, 0.36),
		"r": Color(0.92, 0.30, 0.30), "k": Color(0.42, 0.28, 0.20), "i": Color(1, 0.7, 0.7),
	})
	var img := _build({}, {}, c, SHORT_VOLUME)
	# Ahoge.
	_dots(img, _outline(), [Vector2i(17, 0), Vector2i(18, 0), Vector2i(16, 1)])
	_dots(img, c["h"], [Vector2i(17, 1)])
	return img

static func _mint_witch() -> Image:
	var c := _skin()
	c.merge({
		"h": Color(0.50, 0.88, 0.80), "H": Color(0.32, 0.70, 0.66), "l": Color(0.78, 0.98, 0.92),
		"e": Color(0.38, 0.16, 0.36), "E": Color(0.92, 0.46, 0.66),
		"c": Color(0.58, 0.44, 0.82), "C": Color(0.44, 0.32, 0.68), "W": Color(0.96, 0.92, 1.0),
		"r": Color(1.0, 0.80, 0.36), "k": Color(0.36, 0.24, 0.46), "i": Color(1, 0.7, 0.8),
	})
	var img := _build(TWIN_TAILS, {}, c)
	# A little witch hat over the crown.
	var hat := c["c"] as Color
	var o := _outline()
	for y in range(0, 5):
		var half := 1 + y * 2
		for x in range(16 - half, 16 + half):
			if x < 0 or x >= SIZE: continue
			img.set_pixel(x, y, o if (x == 16 - half or x == 15 + half or y == 4) else hat)
	_dots(img, o, [Vector2i(17, 0), Vector2i(18, 0)])
	for x in range(7, 25):
		img.set_pixel(x, 5, o if (x == 7 or x == 24) else c["C"])
	return img

static func _build(tails: Dictionary, top: Dictionary, colors: Dictionary, sides: Dictionary = {}) -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var palette := colors.duplicate()
	palette["o"] = _outline()
	for y in range(SIZE):
		var head: String = top.get(y, HEAD[y])
		var left: String = tails.get(y, "......") + head
		if sides.has(y):
			left = sides[y] + left.substr(7)
		for x in range(16):
			var key := left.substr(x, 1)
			if palette.has(key):
				img.set_pixel(x, y, palette[key])
				img.set_pixel(SIZE - 1 - x, y, palette[key])
	if not tails.is_empty():
		# Hair ties bind the tails to the head.
		for cell in [Vector2i(4, 6), Vector2i(5, 6), Vector2i(6, 6), Vector2i(5, 5), Vector2i(5, 7), Vector2i(6, 7)]:
			img.set_pixelv(cell, palette["r"])
			img.set_pixelv(Vector2i(SIZE - 1 - cell.x, cell.y), palette["r"])
	return img

static func _dots(img: Image, color: Color, cells: Array) -> void:
	for cell in cells:
		img.set_pixelv(cell, color)
