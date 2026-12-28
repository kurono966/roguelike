shader_type canvas_item;

// The title's backdrop: flagstones around a lantern, the same as in the dungeon.
#include "res://assets/shaders/terrain_look.gdshaderinc"

uniform vec2 lantern; // px
uniform float radius = 300.0; // px
uniform float flicker = 1.0;

void vertex() { world = VERTEX - lantern + 16.0; }

void fragment() {
	vec2 cell = floor(world / TILE);
	vec2 dot4 = floor((world + 2.0) / 4.0);
	float away = length(dot4 * 4.0 - 16.0) / radius;
	float light = pow(max(0.0, 1.0 - away), 1.7) * flicker;
	vec3 stone = vec3(0.30, 0.285, 0.27) * grain_of(SLABS, dot4, cell);
	vec2 at = mod(dot4, 8.0);
	if (at.x > 3.5 && at.x < 4.5 && at.y > 4.5 && at.y < 5.5) stone = vec3(0.62, 0.60, 0.55);
	COLOR = vec4(stone * light * vec3(1.0, 0.74, 0.50), 1.0);
}
