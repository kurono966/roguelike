shader_type canvas_item;

#include "res://assets/shaders/terrain_look.gdshaderinc"

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	tint = COLOR;
}

void fragment() {
	COLOR = terrain(TEXTURE, UV, TIME, cell_sharpness(fwidth(world))) * tint;
}
