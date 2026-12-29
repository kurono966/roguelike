class_name AsciiArtGenerator

# Central utility to generate rich, procedural "ASCII + Pixel Art" textures for entities
# Uses high-detail glyph bitmaps, shading, drop shadows, highlights, and borders.

const TILE_SIZE = 32

# The candle eater is the plain "k" glyph; each fire it has swallowed lights the
# tip of one candle, one glyph cell each, so its charge can be read off the map.
const CANDLE_FLAME = Color("fff2a0")

static func create_candle_eater_sprite(fg_color: Color, charge: int = 0) -> Texture2D:
	var texture = create_ascii_sprite("k", fg_color, true)
	if charge <= 0: return texture
	var img = texture.get_image()
	for index in mini(charge, 3):
		# Glyph columns 1, 3 and 5 on the empty top row (4px cells, 2px margin).
		var cell = Rect2i(2 + (1 + index * 2) * 4, 2, 4, 4)
		for x in range(cell.position.x - 1, cell.end.x + 1):
			for y in range(cell.position.y - 1, cell.end.y):
				_blend_pixel(img, x, y, Color(0.04, 0.04, 0.06, 0.95))
		img.fill_rect(cell, CANDLE_FLAME)
	return ImageTexture.create_from_image(img)

# The statue is the plain "j" glyph with its eyes shut (two gaps in the face);
# they light up while nobody is watching it.
const STATUE_EYES = Color("ff6a3c")

static func create_open_eyed_statue(fg_color: Color) -> Texture2D:
	var img = create_ascii_sprite("j", fg_color).get_image()
	for column in [3, 5]: # row 2 of the 9x9 glyph, 3px cells from (2, 2)
		img.fill_rect(Rect2i(2 + column * 3, 2 + 2 * 3, 3, 3), STATUE_EYES)
	return ImageTexture.create_from_image(img)

# The nameless star. "dark": only its rim gives a faint light. "bare": its core
# lies open, all white. "calm": its light is out. "named": a quiet, warm white.
const STAR_EYES = [Vector2i(2, 3), Vector2i(4, 3)]
const STAR_LOOKS = {"dark": Color("1b2440"), "bare": Color("eef4ff"), "calm": Color("8d90a0"), "named": Color("ffeccb")}
const STAR_RIM = Color("9db8ea")

static func create_star_sprite(look: String) -> Texture2D:
	var texture = create_ascii_sprite("U", STAR_LOOKS[look], look in ["bare", "named"])
	if look != "dark": return texture
	var img = texture.get_image()
	for x in TILE_SIZE:
		for y in TILE_SIZE:
			var inside = _in_star(x, y)
			var edge = false
			for way in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]: edge = edge or _in_star(x + way.x, y + way.y) != inside
			if edge: img.set_pixel(x, y, STAR_RIM if inside else STAR_RIM.darkened(0.25))
	return ImageTexture.create_from_image(img)

# 4 px cells from a margin of 2; the eyes are part of the body.
static func _in_star(x: int, y: int) -> bool:
	var cell = Vector2i(Vector2(x - 2, y - 2) / 4.0) if x >= 2 and y >= 2 else Vector2i(-1, -1)
	if cell.x < 0 or cell.x > 6 or cell.y > 6: return false
	return cell in STAR_EYES or GLYPHS["U"][cell.y][cell.x] == "#"

# The five keepers share a body; on the breast of each is the sign of its star,
# in 2 px cells on a dark plate between the face and the health bar.
const WARDEN_SIGNS = {
	0: [ # the foundation: a square stone
		" ##### ",
		" #   # ",
		" #   # ",
		" #   # ",
		" ##### "
	],
	2: [ # the tide: two waves
		"##  ## ",
		"  ##  #",
		"       ",
		"##  ## ",
		"  ##  #"
	],
	3: [ # the sprout: two leaves
		"##   ##",
		"### ###",
		" ## ## ",
		"   #   ",
		"   #   "
	],
	4: [ # the ember: a small flame
		"   #   ",
		"  ##   ",
		" ### # ",
		" ## ## ",
		"  ###  "
	],
	5: [ # the crystal: a lozenge
		"   #   ",
		"  ###  ",
		" ## ## ",
		"  ###  ",
		"   #   "
	]
}
const SIGN_PLATE = Rect2i(7, 15, 14, 11) # the lowest row stays dark

static func create_warden_sprite(fg_color: Color, branch: int, with_glow: bool = false) -> Texture2D:
	var img = create_ascii_sprite("Y", fg_color, with_glow).get_image()
	img.fill_rect(SIGN_PLATE, Color(0.03, 0.03, 0.05))
	var emblem = create_warden_sign(fg_color, branch).get_image()
	img.blend_rect(emblem, Rect2i(Vector2i.ZERO, emblem.get_size()), SIGN_PLATE.position)
	return ImageTexture.create_from_image(img)

# The sign alone: 14x10.
static func create_warden_sign(fg_color: Color, branch: int) -> Texture2D:
	var img = Image.create(14, 10, false, Image.FORMAT_RGBA8)
	var rows: Array = WARDEN_SIGNS.get(branch, [])
	for row in rows.size():
		for column in rows[row].length():
			if rows[row][column] == "#": img.fill_rect(Rect2i(column * 2, row * 2, 2, 2), fg_color.lightened(0.55))
	return ImageTexture.create_from_image(img)

const GLYPHS: Dictionary = {
	"@": [ # Player / Hero (@ glyph with distinct knight/rogue helmet feel)
		"  ###  ",
		" #   # ",
		" # ### ",
		" # # # ",
		" # ### ",
		" #     ",
		"  #### "
	],
	"hostile_npc": [ # Preserve the NPC's @ silhouette with two raised horns.
		" #     # ",
		" ##   ## ",
		"   ###   ",
		"  #   #  ",
		"  # ###  ",
		"  # # #  ",
		"  # ###  ",
		"  #      ",
		"   ####  "
	],
	"risen": [ # One who fell in an earlier journey: the hero's @, worn through
		"  ## # ",
		" #   # ",
		" # #   ",
		" # # # ",
		"   ### ",
		" #     ",
		"  # ## "
	],
	# Lowercase enemies
	"y": [ # The forest keeper's seedling: two leaves on a stalk
		"       ",
		" ## ## ",
		" # # # ",
		"  ###  ",
		"   #   ",
		"   #   ",
		"  ###  "
	],
	# The monsters on trial (TrialMonsters)
	"o": [ # Splitting Mochi: a round cake with a crack down the middle
		"       ",
		"  ###  ",
		" ## ## ",
		"### ###",
		"## ####",
		"### ###",
		" ## ## "
	],
	"d": [ # Mirror Walker: a figure holding up a mirror
		"      # ",
		"  ##  # ",
		"  ##  # ",
		" ###### ",
		" # ## # ",
		"   ##   ",
		"  #  #  ",
		" ##  ## "
	],
	"a": [ # Ash Returner: a hunched shape, crumbling away below
		"  ####   ",
		" ##  ##  ",
		" # ## #  ",
		" ######  ",
		"  ## ### ",
		" ##  ##  ",
		"  # ## # ",
		" #  #  # ",
		"   #  #  "
	],
	"ashes": [ # What is left of it: a low heap with one glowing spot
		"       ",
		"       ",
		"       ",
		"   #   ",
		"  ###  ",
		" ## ## ",
		"#######"
	],
	"s": [ # Hook Puller: a long arm ending in a hook
		"   ####  ",
		"  ##  ## ",
		"  #    # ",
		"  ##     ",
		"   ###   ",
		"     ##  ",
		" ##   #  ",
		" # ####  ",
		" ##      "
	],
	"N": [ # Counting Oni: two horns and an abacus for a mouth
		"#       #",
		"##     ##",
		" ####### ",
		" # ### # ",
		" ####### ",
		" #     # ",
		" # # # # ",
		" #     # ",
		"  #####  "
	],
	"H": [ # Shield Hand: a broad palm held out in front
		"  # # #  ",
		"# # # #  ",
		"# # # #  ",
		"# #####  ",
		"#######  ",
		" ########",
		"  #### ##",
		"  ####   ",
		"  ####   "
	],
	"u": [ # Tide Caller: a bowl brimming over with a wave
		"   ##    ",
		"  ####   ",
		"  #  ## #",
		"      ###",
		"#       #",
		"##     ##",
		" ####### ",
		"  #####  ",
		"   ###   "
	],
	"f": [ # Path Weaver: a spindle with a growing branch
		"  # ##   ",
		" ## # #  ",
		"  ###    ",
		"   #  ## ",
		" ## ### #",
		"#  ##    ",
		"   #     ",
		"  ###    ",
		" #####   "
	],
	"chart": [ # Chart Eater: a silverfish out of an old book
		"#       #",
		" # ### # ",
		"  #####  ",
		" ## # ## ",
		"# ##### #",
		" ## # ## ",
		"# ##### #",
		"   ###   ",
		"  # # #  "
	],
	"meteor": [ # Shooting Star: a star and its tail
		"     #   ",
		"    ###  ",
		"  #######",
		"   ##### ",
		"  ## # ##",
		" #       ",
		"#  #     ",
		"  #      ",
		" #       "
	],
	"compass": [ # Mad Compass: a dial without letters
		"  #####  ",
		" ##   ## ",
		"##  #  ##",
		"#       #",
		"# #   # #",
		"#       #",
		"##  #  ##",
		" ##   ## ",
		"  #####  "
	],
	"twin": [ # Twin Star: four long points
		"    #    ",
		"    #    ",
		"   ###   ",
		" ####### ",
		"### # ###",
		" ####### ",
		"   ###   ",
		"    #    ",
		"    #    "
	],
	"fallen": [ # Falling Star: point first, in its own wake
		"#   #   #",
		" #  #  # ",
		"    #    ",
		"   ###   ",
		"#########",
		" #  #  # ",
		"  #####  ",
		" ### ### ",
		" #     # "
	],
	"namer": [ # Name Eater: a mouth and a paper slip
		" ####### ",
		"##  #  ##",
		"#########",
		"# # # # #",
		"   ###   ",
		"# ### # #",
		"#########",
		" ####### ",
		"  #   #  "
	],
	"surveyor": [ # Lost Surveyor: bent over a three-legged glass
		" ###     ",
		"#####    ",
		"#   # ## ",
		" ### ####",
		"#### ### ",
		"#### # # ",
		"###  # # ",
		"###  # # ",
		"# # #   #"
	],
	"heavy": [ # Heavy Star: all of it falls inwards
		"  #####  ",
		" ####### ",
		"###   ###",
		"##  #  ##",
		"## ### ##",
		"##  #  ##",
		"###   ###",
		" ####### ",
		"  #####  "
	],
	"z": [ # Zakomushi / Vermin
		" ##### ",
		"     # ",
		"    #  ",
		"   #   ",
		"  #    ",
		" #     ",
		" ##### "
	],
	"b": [ # Bat
		" #   # ",
		" #   # ",
		" ##### ",
		" # # # ",
		" ##### ",
		"  # #  ",
		"   #   "
	],
	"h": [ # Hitodama / Spirit
		"   #   ",
		"  ###  ",
		" ##### ",
		" ##### ",
		"  ###  ",
		"   #   ",
		"  # #  "
	],
	"g": [ # Goblin
		" #   # ",
		"  ###  ",
		" # # # ",
		"  ###  ",
		"   #   ",
		" ##### ",
		"  # #  "
	],
	"p": [ # Poison Mushroom
		"  ###  ",
		" ##### ",
		"#######",
		" # # # ",
		"  ###  ",
		"  ###  ",
		"  ###  "
	],
	"x": [ # Spider: a round body between eight legs
		"# # # #",
		"# ### #",
		" ##### ",
		"#######",
		" ##### ",
		"# ### #",
		"#     #"
	],
	"r": [ # Red Orc (lesser)
		" #   # ",
		"  ###  ",
		" ##### ",
		" ##### ",
		"  # #  ",
		" ##### ",
		" #   # "
	],
	"w": [ # Shadow
		"       ",
		"  ###  ",
		" #   # ",
		" # # # ",
		" ##### ",
		" # # # ",
		" # # # "
	],
	"m": [ # Merman
		"   #   ",
		"  ###  ",
		" # # # ",
		"  ###  ",
		" ##### ",
		"  ###  ",
		" #   # "
	],
	"n": [ # Water Snake
		"   ##  ",
		"  #  # ",
		"   ##  ",
		"  #  # ",
		"   ##  ",
		"  #    ",
		"  #    "
	],
	"q": [ # Kuragen / Jellyfish
		"  ###  ",
		" ##### ",
		"#######",
		" # # # ",
		" # # # ",
		" #   # ",
		" #   # "
	],
	"t": [ # Trent / Treant: bare branches, a face in the trunk, and roots
		"#  # #  #",
		"## # # ##",
		" ####### ",
		"   ###   ",
		"  #####  ",
		"  # # #  ",
		"  #####  ",
		" ### ### ",
		"## # # ##"
	],
	"l": [ # Leaf Slime: a sprout growing out of a drop
		"   # ##",
		"   ### ",
		"   #   ",
		"  ###  ",
		" ##### ",
		"# ### #",
		"#######"
	],
	"e": [ # Ember Lizard
		"   ##  ",
		"  #  # ",
		" ######",
		" # #   ",
		" ######",
		" #   # ",
		" #   # "
	],
	# Uppercase / Boss enemies
	"O": [ # Orc
		" #   # ",
		"  ###  ",
		"#######",
		"#######",
		" # # # ",
		"#######",
		" #   # "
	],
	"M": [ # Giant Mantis: folded scythes on both sides of a thin body
		"# # # #",
		"# ### #",
		"#  #  #",
		"## # ##",
		"  ###  ",
		"   #   ",
		"  # #  "
	],
	"Z": [ # Skeleton
		"  ###  ",
		" # # # ",
		"  ###  ",
		"   #   ",
		" ##### ",
		"   #   ",
		"  # #  "
	],
	"A": [ # Skeleton Archer
		"  ###  ",
		" # # # ",
		"  ### #",
		" ####| ",
		"  #  | ",
		"  #  | ",
		" # # # "
	],
	"S": [ # Slime Giant
		"  #####  ",
		" ####### ",
		"#########",
		"# # # # #",
		"#########",
		" ####### ",
		"  #####  "
	],
	"I": [ # Imp
		"#     #",
		" #   # ",
		"  ###  ",
		" # # # ",
		"  ###  ",
		" ##### ",
		"  # #  "
	],
	"T": [ # Minotaur
		"#     #",
		"##   ##",
		" ##### ",
		" # # # ",
		" ##### ",
		"#######",
		" #   # "
	],
	"R": [ # Animated Armor
		"  ###  ",
		" # # # ",
		"#######",
		"#######",
		" ##### ",
		" ##### ",
		" #   # "
	],
	"D": [ # Dragon: horned head, raised wing and a tail, seen from the side
		"  #   ## ",
		" ### ### ",
		"## ##### ",
		"#######  ",
		"  #####  ",
		"   #### #",
		"   ######",
		"  ## ##  ",
		"  #   #  "
	],
	"K": [ # Armored Skeleton
		" ##### ",
		"# # # #",
		" ##### ",
		"   #   ",
		"#######",
		" ##### ",
		" #   # "
	],
	"J": [ # Giant Jellyfish
		" ##### ",
		"#######",
		"#######",
		"# # # #",
		"# # # #",
		"# # # #",
		"# # # #"
	],
	"W": [ # Grim Reaper
		"  ###  ",
		" ##### ",
		"# # # #",
		" #####)",
		"  ### |",
		" #####|",
		"  ### |"
	],
	"G": [ # Crystal Golem: crystals growing from its shoulders
		"#  #   ",
		"## ## #",
		" ######",
		"### ###",
		"#######",
		"## # ##",
		" #   # "
	],
	"Q": [ # Deep Squid
		"  ###  ",
		" ##### ",
		"#######",
		"# # # #",
		" #   # ",
		" # # # ",
		"#  #  #"
	],
	"E": [ # Ice Spirit
		"   #   ",
		" # # # ",
		"  ###  ",
		"#######",
		"  ###  ",
		" # # # ",
		"   #   "
	],
	"P": [ # Spark Slime: a bolt standing in a puddle
		"   ### ",
		"  ##   ",
		" ####  ",
		"   ##  ",
		"  ##   ",
		" ##### ",
		"#######"
	],
	"F": [ # Forest Vermin
		" #   # ",
		"  ###  ",
		" # # # ",
		" ##### ",
		"#######",
		" # # # ",
		"  ###  "
	],
	"L": [ # Flame Scatterer: a walking brazier
		"   #   ",
		"  ##   ",
		"  ###  ",
		" ## ## ",
		"#######",
		" ##### ",
		" #   # "
	],
	"B": [ # Baby Jellyfish
		"  ###  ",
		" ##### ",
		" # # # ",
		" ##### ",
		" # # # ",
		"       ",
		"       "
	],
	"C": [ # Crystal Shard: a slanting splinter with a bright facet
		"    ## ",
		"   ### ",
		"  #### ",
		"  # ## ",
		" # ### ",
		" ## #  ",
		"  ##   "
	],
	"c": [ # Lava Crab: raised pincers over a wide shell
		"#     #",
		"##   ##",
		" #   # ",
		" ##### ",
		"#######",
		" ##### ",
		"# # # #"
	],
	"v": [ # Root Eater: a bulb with sprouting leaves and trailing roots
		" #   # ",
		"  # #  ",
		"  ###  ",
		" ##### ",
		" ##### ",
		"  # #  ",
		" #   # "
	],
	"U": [ # The nameless star: five points and two eyes (see create_star_sprite)
		"   #   ",
		"  ###  ",
		"#######",
		" # # # ",
		" ##### ",
		" ## ## ",
		"#     #"
	],
	"V": [ # Gravekeeper: a hooded figure shouldering a broad shovel
		"##  ## ",
		"## ####",
		"#  #  #",
		"#  ####",
		"#######",
		"#  ####",
		"#  #  #"
	],
	"k": [ # Candle Eater: a squat furnace with three candles on its back (top row: flames)
		"       ",
		" # # # ",
		"#######",
		"##   ##",
		"#######",
		"#######",
		" #   # "
	],
	"j": [ # Turnback Statue: a round-headed stone figure with a bib on a plinth
		"   ###   ",
		"  #####  ",
		"  # # #  ",
		"  #####  ",
		"   ###   ",
		"  #   #  ",
		" ## # ## ",
		"  #####  ",
		"#########"
	],
	"blood_bat": [ # Blood Bat: wide ragged wings and two fangs
		"#  # #  #",
		"## ### ##",
		"#########",
		"### # ###",
		"# ##### #",
		"   # #   ",
		"   # #   "
	],
	"widow_spider": [ # Widow Spider: long legs round a marked belly
		"#  # #  #",
		" # ### # ",
		"  #####  ",
		"#### ####",
		"  ## ##  ",
		"#### ####",
		" ####### ",
		"#  ###  #",
		"#       #"
	],
	"great_snake": [ # Great Water Snake: head raised over its coils
		"  ####   ",
		" # ####  ",
		"   ####  ",
		"    ###  ",
		"   ###   ",
		"  ###    ",
		" ####### ",
		"#########",
		" ####### "
	],
	"ember_drake": [ # Ember Drake: horned, with a crest and a tail
		" #  #    ",
		" ####    ",
		"## ###   ",
		"######  #",
		"   ### ##",
		"  ###### ",
		"  #####  ",
		"  ## ##  ",
		"  #   #  "
	],
	"i": [ # Mimic: a gaping mouth, teeth above and below
		" ##### ",
		"#######",
		"# # # #",
		"       ",
		" # # # ",
		"#######",
		" ## ## "
	],
	"Y": [ # Seal Warden: a hooded keeper holding a tall staff
		"  ##  #",
		" #### #",
		" #  # #",
		" #### #",
		"###### ",
		" #### #",
		" #  # #"
	]
}

static func create_ascii_sprite(ch: String, fg_color: Color, with_glow: bool = false, bg_pill_color: Color = Color(0, 0, 0, 0)) -> Texture2D:
	var img = Image.create(TILE_SIZE, TILE_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	
	# If a background pill / badge is requested (e.g. for world items or special bosses)
	if bg_pill_color.a > 0.0:
		var center = Vector2(TILE_SIZE / 2.0, TILE_SIZE / 2.0)
		var rad = 13.0
		for y in range(TILE_SIZE):
			for x in range(TILE_SIZE):
				var d = Vector2(x + 0.5, y + 0.5).distance_to(center)
				if d <= rad:
					var border_c = bg_pill_color.darkened(0.5)
					if d > rad - 1.5:
						img.set_pixel(x, y, border_c)
					else:
						# subtle radial lighting on pill
						var shade = 1.0 - (d / rad) * 0.3
						img.set_pixel(x, y, bg_pill_color.lightened(shade * 0.15))
						
	var raw_bitmap: Array = GLYPHS.get(ch, [])
	if raw_bitmap.is_empty():
		# Fallback 7x7 block for unknown glyphs
		raw_bitmap = [
			" ##### ",
			" #   # ",
			" # # # ",
			" ##### ",
			" #   # ",
			" #   # ",
			" ##### "
		]
		
	var rows = raw_bitmap.size()
	var cols = raw_bitmap[0].length()
	
	# Calculate scale & center offset
	var scale = 4 if cols <= 7 and rows <= 7 else 3
	var width = cols * scale
	var height = rows * scale
	var origin_x = (TILE_SIZE - width) / 2
	var origin_y = (TILE_SIZE - height) / 2
	
	# 1. Soft Drop Shadow (offset +2, +2)
	var shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	for r in range(rows):
		var line = raw_bitmap[r]
		for c in range(cols):
			if line.substr(c, 1) != " " and line.substr(c, 1) != ".":
				var px = origin_x + c * scale + 2
				var py = origin_y + r * scale + 2
				for dx in range(scale):
					for dy in range(scale):
						_blend_pixel(img, px + dx, py + dy, shadow_color)
						
	# 2. Dark Outline (1px border around the glyph)
	var outline_color = Color(0.04, 0.04, 0.06, 0.95)
	for r in range(rows):
		var line = raw_bitmap[r]
		for c in range(cols):
			if line.substr(c, 1) != " " and line.substr(c, 1) != ".":
				var px = origin_x + c * scale
				var py = origin_y + r * scale
				for ox in [-1, 0, 1]:
					for oy in [-1, 0, 1]:
						if ox == 0 and oy == 0: continue
						for dx in range(scale):
							for dy in range(scale):
								_blend_pixel(img, px + dx + ox, py + dy + oy, outline_color)
								
	# 3. Main Glyph Pixels with 3D Light Shading & Gradient
	for r in range(rows):
		var line = raw_bitmap[r]
		for c in range(cols):
			var ch_char = line.substr(c, 1)
			if ch_char != " " and ch_char != ".":
				var px = origin_x + c * scale
				var py = origin_y + r * scale
				
				# Gradient: brighter top, richer bottom
				var y_ratio = float(r) / float(rows)
				var vert_shade = (1.0 - y_ratio) * 0.25 - (y_ratio * 0.15)
				
				for dx in range(scale):
					for dy in range(scale):
						var is_highlight = (dy == 0 and r == 0) or (dx == 0 and dy == 0)
						var is_shadow = (dy == scale - 1 and r == rows - 1)
						
						var pixel_c = fg_color
						if is_highlight:
							pixel_c = pixel_c.lightened(0.35 + vert_shade)
						elif is_shadow:
							pixel_c = pixel_c.darkened(0.25)
						else:
							if vert_shade >= 0.0:
								pixel_c = pixel_c.lightened(vert_shade)
							else:
								pixel_c = pixel_c.darkened(-vert_shade)
								
						img.set_pixel(px + dx, py + dy, pixel_c)
						
	# 4. Optional Ambient Glow
	if with_glow:
		var glow_c = Color(fg_color.r, fg_color.g, fg_color.b, 0.12)
		for r in range(rows):
			var line = raw_bitmap[r]
			for c in range(cols):
				if line.substr(c, 1) != " " and line.substr(c, 1) != ".":
					var center_px = origin_x + c * scale + scale / 2
					var center_py = origin_y + r * scale + scale / 2
					for gx in range(-3, 4):
						for gy in range(-3, 4):
							var d = Vector2(gx, gy).length()
							if d > 0 and d <= 3.2:
								var a = (1.0 - d / 3.5) * 0.08
								_blend_pixel(img, center_px + gx, center_py + gy, Color(glow_c.r, glow_c.g, glow_c.b, a))
								
	return ImageTexture.create_from_image(img)

static func _blend_pixel(img: Image, x: int, y: int, color: Color):
	if x < 0 or x >= TILE_SIZE or y < 0 or y >= TILE_SIZE:
		return
	var bg = img.get_pixel(x, y)
	var out_a = color.a + bg.a * (1.0 - color.a)
	if out_a <= 0.0: return
	var out_r = (color.r * color.a + bg.r * bg.a * (1.0 - color.a)) / out_a
	var out_g = (color.g * color.a + bg.g * bg.a * (1.0 - color.a)) / out_a
	var out_b = (color.b * color.a + bg.b * bg.a * (1.0 - color.a)) / out_a
	img.set_pixel(x, y, Color(out_r, out_g, out_b, out_a))
