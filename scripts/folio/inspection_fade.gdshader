shader_type canvas_item;
// Fade in local pixels so the binding stays the same width at every height.
uniform float page_width = 346.0;
varying float page_x;
void vertex() {
	page_x = VERTEX.x;
}
void fragment() {
	COLOR.a *= smoothstep(0.0, 12.0, min(page_x, page_width - page_x));
}
