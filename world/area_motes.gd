class_name AreaMotes
extends Node2D

# Air you can see: a few slow specks around the player, different in each
# place (dust in the caves, spores among the roots, embers by the furnace,
# glints in the crystal halls, pollen out in the open, star dust at the bottom
# of the sky). Most show only where the torchlight catches them (light-only),
# never over unseen dark; embers and star dust carry their own glow.
# Nothing blinks: specks fade in and out over their whole life.

# `density` is specks per 100k world px² over the visible view. Sizes are one
# glyph cell (4px), the map's own pixel, so a speck sits in the art.
const KINDS := {
	"cave": {"density": 9.0, "color": Color(0.86, 0.80, 0.70, 0.85), "drift": Vector2(4, -2), "spread": 7.0, "life": 9.0, "size": 4.0},
	"water": {"density": 8.0, "color": Color(0.76, 0.88, 0.98, 0.75), "drift": Vector2(0, -5), "spread": 5.0, "life": 9.0, "size": 4.0},
	"forest_cave": {"density": 10.0, "color": Color(0.76, 0.92, 0.60, 0.85), "drift": Vector2(2, -7), "spread": 6.0, "life": 10.0, "size": 4.0},
	"fire": {"density": 5.0, "color": Color(1.0, 0.62, 0.28, 0.80), "drift": Vector2(3, -22), "spread": 10.0, "life": 6.0, "size": 4.0, "glow": true},
	"crystal": {"density": 9.0, "color": Color(0.90, 0.86, 1.0, 0.95), "drift": Vector2(0, -3), "spread": 3.0, "life": 11.0, "size": 4.0},
	"nadir": {"density": 2.2, "color": Color(1.0, 1.0, 1.0, 0.70), "to": Color(0.66, 0.80, 1.0, 0.70), "drift": Vector2(0, -7), "spread": 3.0, "life": 13.0, "size": 4.0, "glow": true},
	"wild": {"density": 4.0, "color": Color(0.94, 0.92, 0.78, 0.65), "drift": Vector2(9, -1), "spread": 5.0, "life": 9.0, "size": 4.0},
	"village": {"density": 3.0, "color": Color(0.94, 0.92, 0.78, 0.60), "drift": Vector2(7, -1), "spread": 4.0, "life": 9.0, "size": 4.0},
}

# The air of a place goes with its sounds, but for the bottom of the sky.
static func kind_for(main_node) -> String:
	return "nadir" if main_node._current_branch == 90 and main_node.current_floor > 0 and not main_node._is_on_world_map else Ambience.kind_for(main_node)

var main
var kind := ""
var _particles: CPUParticles2D

func setup(owner_main):
	main = owner_main
	z_index = 12 # above actors (10): the specks hang in the air in front of them
	_particles = CPUParticles2D.new()
	_particles.local_coords = false # specks stay put in the world as the player walks
	_particles.emitting = false
	_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_particles.gravity = Vector2.ZERO
	_particles.direction = Vector2(0, -1)
	_particles.spread = 180.0
	var fade = Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	_particles.color_ramp = fade
	add_child(_particles)

func set_kind(new_kind: String):
	if new_kind == kind: return
	kind = new_kind
	var spec = KINDS.get(kind, {})
	if spec.is_empty():
		_particles.emitting = false
		_particles.visible = false
		return
	_particles.visible = true
	var view = _view_size()
	_particles.emission_rect_extents = view * 0.5
	_particles.amount = clampi(int(round(spec.density * view.x * view.y / 100000.0)), 8, 400)
	_particles.lifetime = spec.life
	_particles.preprocess = spec.life
	_particles.color = spec.color
	_particles.color_initial_ramp = null
	if spec.has("to"): # every speck somewhere between the two
		_particles.color = Color.WHITE
		_particles.color_initial_ramp = Gradient.new()
		_particles.color_initial_ramp.colors = PackedColorArray([spec.color, spec.to])
	_particles.scale_amount_min = spec.size
	_particles.scale_amount_max = spec.size
	var drift: Vector2 = spec.drift
	_particles.direction = drift.normalized() if drift.length() > 0.0 else Vector2.UP
	_particles.spread = 40.0
	_particles.initial_velocity_min = maxf(0.0, drift.length() - spec.spread)
	_particles.initial_velocity_max = drift.length() + spec.spread
	# A little sideways wander so the specks do not travel in straight lines.
	_particles.tangential_accel_min = -2.0
	_particles.tangential_accel_max = 2.0
	var lighting = CanvasItemMaterial.new()
	lighting.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED if spec.get("glow", false) else CanvasItemMaterial.LIGHT_MODE_LIGHT_ONLY
	_particles.material = lighting
	_follow()
	_particles.restart()
	_particles.emitting = true

# The world-space size of what the camera shows, with a margin for drift.
func _view_size() -> Vector2:
	var screen = get_viewport_rect().size if is_inside_tree() else Vector2(1280, 800)
	var zoom = Vector2.ONE
	if main and is_instance_valid(main.get("camera")): zoom = main.camera.zoom
	return screen / Vector2(maxf(zoom.x, 0.1), maxf(zoom.y, 0.1)) * 1.1

func _process(_delta):
	_follow()

func _follow():
	if main and is_instance_valid(main.player):
		_particles.global_position = main.player.global_position + Vector2(16, 16)
