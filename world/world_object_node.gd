extends Node2D

# One wilderness object on the current surface area. Its data lives in `entry`
# (kind, x, y, variant, plus state such as used / ready_turn / discovered), which
# is exactly what the manager serializes.

const Defs = preload("res://world/world_object_defs.gd")
const FLICKER_SECONDS = 0.28
const REMEMBERED_TINT = Color(0.36, 0.36, 0.42)

var entry: Dictionary = {}
var spent = false
var _frame = 0
var _flicker_left = 0.0
var _light: PointLight2D

static var _light_texture: Texture2D
static var _memory_material: CanvasItemMaterial

# Out of sight the scene darkness would swallow the object, so (like the
# remembered map and stairs) it is drawn unshaded with a dim tint instead.
func set_remembered(value: bool):
	if value:
		if _memory_material == null:
			_memory_material = CanvasItemMaterial.new()
			_memory_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = _memory_material
		modulate = REMEMBERED_TINT
	else:
		material = null
		modulate = Color.WHITE

func setup(data: Dictionary):
	entry = data
	position = Vector2(int(entry.x), int(entry.y)) * MapDefinitions.TILE_SIZE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_to_group("world_objects")
	if Defs.is_fixed(entry.kind): z_index = -1 # under whatever lies before it
	var def: Dictionary = Defs.DEFS.get(entry.kind, {})
	if def.has("light"):
		_light = PointLight2D.new()
		_light.position = Vector2(16, 16)
		_light.color = def.light
		_light.energy = float(def.get("light_energy", 0.5))
		_light.texture = _get_light_texture()
		_light.texture_scale = 1.6
		_light.shadow_enabled = false
		add_child(_light)
	set_process(Defs.ART.has(entry.kind + "_b"))

func get_kind() -> String:
	return entry.get("kind", "")

func get_grid() -> Vector2i:
	return Vector2i(int(entry.x), int(entry.y))

func get_display_name() -> String:
	return Defs.DEFS.get(get_kind(), {}).get("name", "何か")

func set_spent(value: bool):
	if spent == value: return
	spent = value
	if is_instance_valid(_light):
		_light.enabled = not spent
	queue_redraw()

func _process(delta):
	if not visible or spent: return
	_flicker_left -= delta
	if _flicker_left > 0: return
	_flicker_left = FLICKER_SECONDS
	_frame = 1 - _frame
	if is_instance_valid(_light):
		_light.energy = float(Defs.DEFS[get_kind()].get("light_energy", 0.5)) * (0.88 if _frame else 1.0)
	queue_redraw()

func _draw():
	# On the ground like everything else; what hovers or grows flat has no need of it.
	if not get_kind() in ["flowers", "reeds", "wisp", "ore"]:
		draw_rect(Rect2(8, 26, 20, 4), Color(0, 0, 0, 0.42))
		draw_rect(Rect2(12, 30, 12, 2), Color(0, 0, 0, 0.28))
	var tex = Defs.get_texture(get_kind(), int(entry.get("variant", 0)), spent, _frame)
	var size = Vector2(tex.get_size()) * 2
	draw_texture_rect(tex, Rect2(Vector2(0, 32 - size.y), size), false)

static func _get_light_texture() -> Texture2D:
	if _light_texture == null:
		var gradient = Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.25, 0.7, 1.0])
		gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(0.85, 0.85, 0.85, 0.8), Color(0.3, 0.3, 0.3, 0.25), Color(0, 0, 0, 0)])
		var texture = GradientTexture2D.new()
		texture.gradient = gradient
		texture.width = 96
		texture.height = 96
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(1.0, 0.5)
		_light_texture = texture
	return _light_texture
