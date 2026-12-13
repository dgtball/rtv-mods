shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, blend_sub;
// Alpha-only marker pass on the contour mesh. ALBEDO is zero, so the visible
// colour is untouched; subtracting ALPHA drops the framebuffer alpha exactly
// over the silhouette the body and ring passes draw. The NVG canvas reads that
// alpha from screen_texture instead of guessing contours by colour.
//
// X-ray variant: the marker follows the contour through walls, matching the
// depth_test_disabled body/ring passes, so it has no depth compare.

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 1.0;
}
