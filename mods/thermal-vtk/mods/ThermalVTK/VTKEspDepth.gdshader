shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, depth_test_disabled;

void fragment() {
	ALBEDO = vec3(FRAGCOORD.z);
	ALPHA = 1.0;
}
