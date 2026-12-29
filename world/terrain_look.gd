extends Node

# What the map is made of, under its glyphs. The tiles keep their one glyph per
# cell; the shader paints stone, soil, water or a wall's body into their dark
# backing, and for that it has to know what lies in each cell and next to it.
# This hands it that map (read back from the tiles actually drawn, so it can
# never tell more than the player has seen) and the colours of the place.

const TILES = MapDefinitions.TILE_ATLAS_COUNT
const Countryside = preload("res://world/countryside.gd")

# Must match assets/shaders/terrain_look.gdshaderinc
const WALL = 1
const FLOOR = 2
const STAIRS = 3
const WATER = 4
const GRASS = 5
const DOOR_SHUT = 6
const DOOR_OPEN = 7
const ICE = 8
const LAVA = 9
const ROAD = 10
const ASH = 11
const CRYSTAL = 12
const PIT = 13
const PLANK = 14
const TREE = 15
const ROCK = 16
const WOOD_WALL = 17
const SHALLOW = 18
const LAND = 24
const KINDS = 48

enum Floor { SLABS, DAMP, EARTH, ROOTS, BASALT, FACETS, IRON, MIRROR }

# Every place is laid with its own stuff: [how the floor is laid, floor, wall].
# Only the hue differs: brightness is evened out below, so no dungeon is easier
# to see in than another.
const FLOOR_LUMA = 0.230
const WALL_LUMA = 0.210
const PLACES = {
	"surface": [Floor.EARTH, Color(0.170, 0.150, 0.118), Color(0.120, 0.120, 0.128)],
	0: [Floor.SLABS, Color(0.158, 0.150, 0.142), Color(0.122, 0.117, 0.118)],
	2: [Floor.DAMP, Color(0.118, 0.155, 0.172), Color(0.088, 0.122, 0.145)],
	3: [Floor.ROOTS, Color(0.158, 0.150, 0.098), Color(0.112, 0.124, 0.078)],
	4: [Floor.BASALT, Color(0.178, 0.142, 0.130), Color(0.146, 0.110, 0.102)],
	5: [Floor.FACETS, Color(0.142, 0.142, 0.200), Color(0.110, 0.112, 0.168)],
	90: [Floor.MIRROR, Color(0.098, 0.134, 0.222), Color(0.096, 0.112, 0.156)],
}
const COMMON = {
	WATER: Color(0.050, 0.105, 0.205),
	GRASS: Color(0.090, 0.145, 0.078),
	ICE: Color(0.09, 0.16, 0.21),
	LAVA: Color(0.130, 0.040, 0.025),
	ROAD: Color(0.272, 0.250, 0.222),
	ASH: Color(0.120, 0.110, 0.106),
	CRYSTAL: Color(0.075, 0.130, 0.215),
	PIT: Color(0.120, 0.165, 0.360),
	PLANK: Color(0.150, 0.098, 0.060),
	TREE: Color(0.105, 0.215, 0.085),
	ROCK: Color(0.275, 0.265, 0.255),
	WOOD_WALL: Color(0.180, 0.105, 0.052),
	SHALLOW: Color(0.075, 0.130, 0.175),
}
const LAND_LIFT = 2.3 # the world map lies in plain daylight; its grounds were drawn near black

const HOT = 255
const LAMPLIT = 120

var main
var seen_material: ShaderMaterial
var memory_material: ShaderMaterial
var _kinds := PackedByteArray() # tile picture -> what it shows
var map_image: Image # r: what lies in each cell, g: its heat
var _texture: ImageTexture
var _size := Vector2i.ZERO
var _place := ""
var _queued := false
var _climate_of = null # [the country, the area] the soil was last coloured for

func setup(owner_main):
	main = owner_main
	name = "TerrainLook"
	_kinds = _kinds_by_tile()
	seen_material = _material(preload("res://assets/shaders/terrain_look.gdshader"), 0.0)
	memory_material = _material(preload("res://assets/shaders/terrain_look_memory.gdshader"), 1.0)
	main.tile_map.material = seen_material
	main.memory_tile_map.material = memory_material
	refresh()

func _material(shader: Shader, remembered: float) -> ShaderMaterial:
	var look = ShaderMaterial.new()
	look.shader = shader
	look.set_shader_parameter("atlas_tiles", float(TILES))
	look.set_shader_parameter("remembered", remembered)
	return look

static func _kinds_by_tile() -> PackedByteArray:
	var kinds = PackedByteArray()
	kinds.resize(TILES)
	kinds.fill(FLOOR)
	for i in 16:
		kinds[i] = WALL
		kinds[18 + i] = WATER
		kinds[46 + i] = CRYSTAL
		kinds[MapDefinitions.PIT_ATLAS_START + i] = PIT
	for i in [17, 35, 44, 45, 77, 79]: kinds[i] = STAIRS
	for one in [[34, GRASS], [36, DOOR_SHUT], [37, DOOR_OPEN], [38, DOOR_SHUT], [39, ICE], [40, LAVA], [41, ROAD], [42, ASH],
			[43, CRYSTAL], [78, DOOR_SHUT], [80, TREE], [81, TREE], [82, ROCK], [90, WOOD_WALL], [MapDefinitions.PLANK_ATLAS, PLANK]]:
		kinds[one[0]] = one[1]
	for i in 3: kinds[MapDefinitions.IRON_DOOR_ATLAS + i] = [DOOR_SHUT, DOOR_OPEN, DOOR_SHUT][i]
	var next = MapDefinitions.WORLD_ATLAS_START
	for look in WorldMapTiles.LOOKS.size():
		for variant in WorldMapTiles.LOOKS[look].variants:
			kinds[next] = LAND + look
			next += 1
	return kinds

# The map was drawn again. Several draws in one turn are read back once.
func refresh():
	if _queued: return
	_queued = true
	_read_map.call_deferred()

func _read_map():
	_queued = false
	if not is_instance_valid(main) or not is_instance_valid(main.tile_map): return
	_dress_place()
	_colour_soil()
	# On the surface the land beyond the border is drawn too.
	var beyond = main.current_floor == 0 and not main._is_on_world_map
	var from = Vector2i(-MapDefinitions.MAP_WIDTH, -MapDefinitions.MAP_HEIGHT) if beyond else Vector2i.ZERO
	var size = Vector2i(MapDefinitions.MAP_WIDTH, MapDefinitions.MAP_HEIGHT) * (3 if beyond else 1)
	var data = PackedByteArray()
	data.resize(size.x * size.y * 2)
	for map in [main.memory_tile_map, main.tile_map]:
		if not is_instance_valid(map): continue
		for cell in map.get_used_cells(0):
			var at = cell - from
			if at.x < 0 or at.y < 0 or at.x >= size.x or at.y >= size.y: continue
			var tile = map.get_cell_atlas_coords(0, cell).x
			if tile < 0 or tile >= TILES: continue
			var kind = _kinds[tile]
			var i = (at.y * size.x + at.x) * 2
			data[i] = kind
			if kind == LAVA: data[i + 1] = HOT
	if not main._is_on_world_map: _lay_features(data, from, size)
	else: _light_villages(data, from, size)
	map_image = Image.create_from_data(size.x, size.y, false, Image.FORMAT_RG8, data)
	if _texture == null or _size != size:
		_texture = ImageTexture.create_from_image(map_image)
		_size = size
		for look in [seen_material, memory_material]:
			look.set_shader_parameter("cells", _texture)
			look.set_shader_parameter("cells_size", Vector2(size))
	else:
		_texture.update(map_image)
	for look in [seen_material, memory_material]: look.set_shader_parameter("cells_from", Vector2(from))

func _lay_features(data: PackedByteArray, from: Vector2i, size: Vector2i):
	if main.terrain_features:
		for cell in main.terrain_features.features:
			var i = ((cell.y - from.y) * size.x + cell.x - from.x) * 2
			if i < 0 or i >= data.size() or data[i] == 0: continue
			if main.terrain_features.features[cell].kind == main.terrain_features.SHALLOW and main.terrain_features.is_shallow(cell): data[i] = SHALLOW
		if from != Vector2i.ZERO:
			for cell in main.next_door.features:
				var i = ((cell.y - from.y) * size.x + cell.x - from.x) * 2
				if data[i] != 0 and main.next_door.features[cell].kind == main.terrain_features.SHALLOW: data[i] = SHALLOW
	for cell in main._burning_grass:
		var i = ((cell.y - from.y) * size.x + cell.x - from.x) * 2
		if i >= 0 and i < data.size() and data[i] != 0: data[i + 1] = HOT

# Out on the surface the soil takes its colour from the lands around.
func _colour_soil():
	var out_there = main.current_floor <= 0 and not main._is_on_world_map and not main._world_map_data.is_empty()
	var wanted = [main.countryside(), main._world_player_pos] if out_there else []
	if wanted == _climate_of: return
	_climate_of = wanted
	for look in [seen_material, memory_material]: look.set_shader_parameter("climate_step", float(Countryside.CLIMATE_NODE) if out_there else 0.0)
	if not out_there: return
	var texture = ImageTexture.create_from_image(wanted[0].climate(wanted[1]))
	for look in [seen_material, memory_material]:
		look.set_shader_parameter("climate", texture)
		look.set_shader_parameter("climate_from", -Vector2(MapDefinitions.MAP_WIDTH, MapDefinitions.MAP_HEIGHT))

func _light_villages(data: PackedByteArray, from: Vector2i, size: Vector2i):
	for x in main._world_map_data.size():
		for y in main._world_map_data[x].size():
			if main._world_map_data[x][y] == MapDefinitions.WorldCell.VILLAGE:
				data[((y - from.y) * size.x + x - from.x) * 2 + 1] = LAMPLIT

func _dress_place():
	var place = "surface" if main.current_floor <= 0 or main._is_on_world_map else main._current_branch
	if not PLACES.has(place): place = 0
	if str(place) == _place: return
	_place = str(place)
	var colors = colors_of(place)
	for look in [seen_material, memory_material]:
		look.set_shader_parameter("ground", colors)
		look.set_shader_parameter("floor_kind", PLACES[place][0])

static func colors_of(place) -> PackedVector3Array:
	var colors = PackedVector3Array()
	colors.resize(KINDS)
	for kind in COMMON: colors[kind] = _rgb(COMMON[kind])
	var stuff = PLACES[place]
	colors[FLOOR] = _rgb(_at_luma(stuff[1], FLOOR_LUMA))
	colors[STAIRS] = colors[FLOOR]
	colors[DOOR_SHUT] = colors[FLOOR]
	colors[DOOR_OPEN] = colors[FLOOR]
	colors[WALL] = _rgb(_at_luma(stuff[2], WALL_LUMA))
	for look in WorldMapTiles.LOOKS.size():
		colors[LAND + look] = _rgb(WorldMapTiles.LOOKS[look].bg) * LAND_LIFT
	return colors

static func _at_luma(color: Color, luma: float) -> Color:
	var k = luma / maxf(color.get_luminance(), 0.001)
	return Color(color.r * k, color.g * k, color.b * k)

static func _rgb(color: Color) -> Vector3:
	return Vector3(color.r, color.g, color.b)
