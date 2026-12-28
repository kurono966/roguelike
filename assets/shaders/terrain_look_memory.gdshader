shader_type canvas_item;
render_mode unshaded; // the lamp does not reach what is only remembered

#include "res://assets/shaders/terrain_look.gdshaderinc"

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	tint = COLOR;
}

void fragment() {
	COLOR = terrain(TEXTURE, UV, 0.0, cell_sharpness(fwidth(world))) * tint;
}
