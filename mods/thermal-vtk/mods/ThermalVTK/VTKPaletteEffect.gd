@tool
extends CompositorEffect
class_name VTKPaletteEffect

const TEMPLATE_SHADER := """#version 450

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(rgba16f, set = 0, binding = 0) uniform image2D color_image;
layout(set = 0, binding = 1) uniform sampler2D mask_tex;
layout(set = 0, binding = 2) uniform sampler2D mask_depth;
layout(set = 0, binding = 3) uniform sampler2D scene_depth;

layout(push_constant, std430) uniform Params {
	vec2 raster_size;
	float input_gain;
	float input_knee;
	vec4 stop0;
	vec4 stop1;
	vec4 stop2;
	vec4 stop3;
	vec4 stop4;
	float palette_out;
	float enabled;
	float has_mask;
	float has_depth;
	float debug_depth;
} params;

float shoulder(float x, float knee) {
	float k = knee;
	if (k >= 0.999 || x <= k) {
		return x;
	}
	float slope = 0.75;
	float top = k + slope * (1.0 - k);
	float cap = min(0.98, top + 0.18);
	if (x <= 1.0) {
		return k + (x - k) * slope;
	}
	return top + (cap - top) * (1.0 - exp(-(x - 1.0) * slope / (cap - top)));
}

vec3 ramp(float t) {
	vec3 c = mix(params.stop0.rgb, params.stop1.rgb, smoothstep(0.0, 0.25, t));
	c = mix(c, params.stop2.rgb, smoothstep(0.25, 0.5, t));
	c = mix(c, params.stop3.rgb, smoothstep(0.5, 0.75, t));
	c = mix(c, params.stop4.rgb, smoothstep(0.75, 1.0, t));
	return c;
}

void main() {
	ivec2 uv = ivec2(gl_GlobalInvocationID.xy);
	ivec2 size = ivec2(params.raster_size);
	if (uv.x >= size.x || uv.y >= size.y) {
		return;
	}
	vec4 color = imageLoad(color_image, uv);
	bool do_palette = params.enabled > 0.5;
	if (!do_palette && params.debug_depth < 0.5) {
		return;
	}

	vec4 out_color = color;
	if (do_palette) {
		float v = dot(color.rgb, vec3(0.299, 0.587, 0.114));
		v = clamp(shoulder(v * params.input_gain, params.input_knee), 0.0, 1.0);
		v = pow(v, 1.0 / 2.2);
		vec3 pal = ramp(v) * params.palette_out;
		out_color = vec4(pal, color.a);
	}

	// Variant 1b: ESP color from mask viewport, depth-as-color from depth viewport.
	if (params.has_mask > 0.5) {
		vec2 tex_uv = (vec2(uv) + 0.5) / vec2(size);
		vec4 m = texture(mask_tex, tex_uv);
		if (m.a > 0.01) {
			bool visible = true;
			bool has_d = params.has_depth > 0.5;
			float ed = 0.0;
			float sd = 0.0;
			if (has_d) {
				ed = texture(mask_depth, tex_uv).r;
				sd = texture(scene_depth, tex_uv).r;
				// Godot 4 Forward+ uses reverse-Z: closer = larger depth.
				visible = ed >= sd - 0.0008;
			}
			if (params.debug_depth > 0.5) {
				if (!has_d) {
					out_color = vec4(0.0, 0.0, 1.0, 1.0); // blue = no depth
				} else if (visible) {
					out_color = vec4(1.0, 0.0, 1.0, 1.0); // magenta = visible (debug)
				} else {
					out_color = vec4(1.0, 0.0, 0.0, 1.0); // red = occluded by depth
				}
			} else if (visible) {
				float a = clamp(m.a, 0.0, 1.0);
				out_color = vec4(mix(out_color.rgb, m.rgb, a), color.a);
			}
		}
	}

	imageStore(color_image, uv, out_color);
}
"""

var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _sampler: RID
var _dummy_tex: RID
var _mutex := Mutex.new()
static var debug_depth_enabled := false
static var _debug_printed := false

var _shader_dirty := true
var _enabled := true
var _input_gain := 1.7
var _input_knee := 1.0
var _palette_out := 0.7
var _debug_depth := false
var _mask_texture_rid: RID = RID()
var _mask_depth_rid: RID = RID()
var _stops: Array[Color] = [
	Color(0.00, 0.00, 0.03),
	Color(0.24, 0.10, 0.38),
	Color(0.65, 0.00, 0.10),
	Color(0.90, 0.65, 0.00),
	Color(1.00, 1.00, 0.80),
]

func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	_rd = RenderingServer.get_rendering_device()
	if _rd != null:
		var ss := RDSamplerState.new()
		ss.mag_filter = RenderingDevice.SAMPLER_FILTER_NEAREST
		ss.min_filter = RenderingDevice.SAMPLER_FILTER_NEAREST
		_sampler = _rd.sampler_create(ss)
		var fmt := RDTextureFormat.new()
		fmt.width = 1
		fmt.height = 1
		fmt.format = RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM
		fmt.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
		var view := RDTextureView.new()
		var data := PackedByteArray([0, 0, 0, 0])
		_dummy_tex = _rd.texture_create(fmt, view, [data])

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if _rd != null:
			if _shader.is_valid():
				_rd.free_rid(_shader)
			if _sampler.is_valid():
				_rd.free_rid(_sampler)
			if _dummy_tex.is_valid():
				_rd.free_rid(_dummy_tex)
			_shader = RID()
			_pipeline = RID()
			_sampler = RID()
			_dummy_tex = RID()

func set_palette(stops: Array, out: float, gain: float, knee: float, enabled: bool) -> void:
	_mutex.lock()
	_stops.clear()
	for i in 5:
		var c: Color = stops[i] if i < stops.size() and stops[i] is Color else Color.BLACK
		_stops.append(c)
	_palette_out = out
	_input_gain = gain
	_input_knee = knee
	_enabled = enabled
	_mutex.unlock()

func set_debug_depth(on: bool) -> void:
	_mutex.lock()
	_debug_depth = on
	_mutex.unlock()
	print("[VTKPaletteEffect] set_debug_depth=", on)

func set_mask_textures(color_rid: RID, depth_rid: RID) -> void:
	_mutex.lock()
	_mask_texture_rid = color_rid
	_mask_depth_rid = depth_rid
	_mutex.unlock()

func set_mask_texture(texture_rid: RID) -> void:
	_mutex.lock()
	_mask_texture_rid = texture_rid
	_mask_depth_rid = RID()
	_mutex.unlock()

func clear_mask_texture() -> void:
	_mutex.lock()
	_mask_texture_rid = RID()
	_mask_depth_rid = RID()
	_mutex.unlock()

func _ensure_shader() -> bool:
	if _rd == null:
		return false
	_mutex.lock()
	var dirty := _shader_dirty
	_shader_dirty = false
	_mutex.unlock()
	if not dirty and _pipeline.is_valid():
		return true
	if dirty and _shader.is_valid():
		_rd.free_rid(_shader)
		_shader = RID()
		_pipeline = RID()
	var src := RDShaderSource.new()
	src.language = RenderingDevice.SHADER_LANGUAGE_GLSL
	src.source_compute = TEMPLATE_SHADER
	var spirv := _rd.shader_compile_spirv_from_source(src)
	if spirv.compile_error_compute != "":
		push_error("VTKPaletteEffect: " + spirv.compile_error_compute)
		return false
	_shader = _rd.shader_create_from_spirv(spirv)
	if not _shader.is_valid():
		return false
	_pipeline = _rd.compute_pipeline_create(_shader)
	return _pipeline.is_valid()

func _render_callback(p_effect_callback_type: int, p_render_data: RenderData) -> void:
	if _rd == null:
		return
	if p_effect_callback_type != EFFECT_CALLBACK_TYPE_POST_TRANSPARENT:
		return
	if not _ensure_shader():
		return
	var render_scene_buffers := p_render_data.get_render_scene_buffers()
	if render_scene_buffers == null:
		return
	var rb := render_scene_buffers as RenderSceneBuffersRD
	if rb == null:
		return
	var size: Vector2i = rb.get_internal_size()
	if size.x <= 0 or size.y <= 0:
		return
	_mutex.lock()
	var stops := _stops.duplicate()
	var gain := _input_gain
	var knee := _input_knee
	var pout := _palette_out
	var enabled := _enabled
	var mask_rid := _mask_texture_rid
	var mask_depth_rid := _mask_depth_rid
	var debug_depth := _debug_depth or debug_depth_enabled
	_mutex.unlock()
	if debug_depth and not _debug_printed:
		_debug_printed = true
		print("[VTKPaletteEffect] debug active has_mask=%s mask_rid_valid=%s mask_depth_rid_valid=%s" % [str(has_mask), str(mask_rid.is_valid()), str(mask_depth_rid.is_valid())])
	elif not debug_depth:
		_debug_printed = false
	var has_mask := mask_rid.is_valid() and _sampler.is_valid()
	var x_groups := (size.x - 1) / 8 + 1
	var y_groups := (size.y - 1) / 8 + 1
	var pc := PackedFloat32Array()
	pc.push_back(float(size.x))
	pc.push_back(float(size.y))
	pc.push_back(gain)
	pc.push_back(knee)
	for i in 5:
		var c: Color = stops[i] if i < stops.size() else Color.BLACK
		pc.push_back(c.r); pc.push_back(c.g); pc.push_back(c.b); pc.push_back(1.0)
	pc.push_back(pout)
	pc.push_back(1.0 if enabled else 0.0)
	pc.push_back(1.0 if has_mask else 0.0)
	pc.push_back(0.0) # has_depth set per-view
	pc.push_back(1.0 if debug_depth else 0.0)
	var view_count := rb.get_view_count()
	for view in view_count:
		var input_image := rb.get_color_layer(view)
		if not input_image.is_valid():
			continue
		var scene_depth := rb.get_depth_layer(view)
		var has_depth := has_mask and mask_depth_rid.is_valid() and scene_depth.is_valid()
		var pc_view := pc.duplicate()
		pc_view.set(pc_view.size() - 2, 1.0 if has_depth else 0.0)
		pc_view.set(pc_view.size() - 1, 1.0 if debug_depth else 0.0)
		var uniform := RDUniform.new()
		uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		uniform.binding = 0
		uniform.add_id(input_image)
		var uniforms := [uniform]

		var mask_uniform := RDUniform.new()
		mask_uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		mask_uniform.binding = 1
		mask_uniform.add_id(_sampler)
		mask_uniform.add_id(mask_rid if has_mask else _dummy_tex)
		uniforms.append(mask_uniform)

		var mask_depth_uniform := RDUniform.new()
		mask_depth_uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		mask_depth_uniform.binding = 2
		mask_depth_uniform.add_id(_sampler)
		mask_depth_uniform.add_id(mask_depth_rid if has_depth else _dummy_tex)
		uniforms.append(mask_depth_uniform)

		var scene_depth_uniform := RDUniform.new()
		scene_depth_uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		scene_depth_uniform.binding = 3
		scene_depth_uniform.add_id(_sampler)
		scene_depth_uniform.add_id(scene_depth if has_depth else _dummy_tex)
		uniforms.append(scene_depth_uniform)

		var uniform_set := UniformSetCacheRD.get_cache(_shader, 0, uniforms)
		var compute_list := _rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(compute_list, _pipeline)
		_rd.compute_list_bind_uniform_set(compute_list, uniform_set, 0)
		_rd.compute_list_set_push_constant(compute_list, pc_view.to_byte_array(), pc_view.size() * 4)
		_rd.compute_list_dispatch(compute_list, x_groups, y_groups, 1)
		_rd.compute_list_end()
