shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, blend_sub;
// Alpha-only marker pass on the contour mesh. ALBEDO is zero, so the visible
// colour is untouched; subtracting ALPHA drops the framebuffer alpha exactly
// over the silhouette the body and ring passes draw. The NVG canvas reads that
// alpha from screen_texture instead of guessing contours by colour.
//
// LOS variant: repeats the ring's manual linear-depth compare and discards
// fragments behind opaque geometry, so a wall hides the marker too.

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;

void fragment() {
	float scene_d = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 scene_p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_d, 1.0);
	vec4 here_p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, FRAGCOORD.z, 1.0);
	if (abs(here_p.z / here_p.w) > abs(scene_p.z / scene_p.w) + 0.03) discard;
	ALBEDO = vec3(0.0);
	ALPHA = 1.0;
}
