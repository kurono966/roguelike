extends Node2D

# A foe that was out of the player's sight and is so no longer lights up along
# its outline, once: at the rim of the view it would else be easy to miss. From
# then on it is drawn as ever; nothing about it goes on blinking.
#
# Out of sight is what could not be seen while the player was to move. One that
# drops from view and is back before that has not been gone.

const NAME = "AppearGlow"
const COLOR = Color("ffd44a")
const WIDTH = 3.0 # px of the world, on every side
const RISE = 0.10
const HOLD = 0.30
const FALL = 0.45

const OUTLINE = """shader_type canvas_item;
render_mode unshaded;
uniform vec2 reach;
varying vec4 tint; // further on COLOR has the glyph in it, and there is none outside
void vertex() { tint = COLOR; }
float ink(vec2 uv, sampler2D tex) {
	return uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0 ? 0.0 : textureLod(tex, uv, 0.0).a;
}
void fragment() {
	float near = 0.0;
	float far = 0.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 way = vec2(float(x), float(y)) * reach;
			near = max(near, ink(UV + way * 0.6, TEXTURE));
			far = max(far, ink(UV + way, TEXTURE));
		}
	}
	COLOR = vec4(tint.rgb, tint.a * max(step(0.5, near), step(0.5, far) * 0.55));
}"""
static var _shader: Shader

# The foe is in view now. Lights it up if it was not before.
static func in_view(enemy, main):
	if not "seen_on" in enemy or enemy.seen_on == main._floor_epoch: return
	enemy.seen_on = main._floor_epoch
	var sprite = enemy.get_node_or_null("Sprite2D")
	if sprite == null or sprite.texture == null or enemy.hp <= 0: return
	var old = sprite.get_node_or_null(NAME)
	if old: old.free()
	var glow = new()
	glow.name = NAME
	sprite.add_child(glow)

# The player is to move: whoever cannot be seen now is out of sight.
static func take_stock(main):
	for enemy in main.get_tree().get_nodes_in_group("enemies"):
		if "seen_on" in enemy and not enemy.visible: enemy.seen_on = -1

func _ready():
	if _shader == null:
		_shader = Shader.new()
		_shader.code = OUTLINE
	show_behind_parent = true
	modulate.a = 0.0
	material = ShaderMaterial.new()
	material.shader = _shader
	var tween = create_tween()
	tween.tween_property(self, "modulate:a", 1.0, RISE)
	tween.tween_interval(HOLD)
	tween.tween_property(self, "modulate:a", 0.0, FALL)
	tween.tween_callback(queue_free)

func _draw():
	var sprite = get_parent()
	var size: Vector2 = sprite.texture.get_size()
	var reach: Vector2 = Vector2.ONE * WIDTH / sprite.scale.abs()
	material.set_shader_parameter("reach", reach / size)
	var corner = -size / 2.0 - reach
	var points = PackedVector2Array()
	var uvs = PackedVector2Array()
	for way in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		var point = corner + way * (size + reach * 2.0)
		points.append(point)
		uvs.append((point + size / 2.0) / size)
	draw_polygon(points, PackedColorArray([COLOR]), uvs, sprite.texture)
