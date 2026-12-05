shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, depth_test_disabled;

void fragment() {
	// Debug: constant value to prove depth viewport renders this shader.
	ALBEDO = vec3(0.2, 0.2, 0.2);
	ALPHA = 1.0;
}
