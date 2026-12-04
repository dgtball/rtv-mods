@tool
extends CompositorEffect
class_name VTKDepthCapture

var depth_rid: RID = RID()
var _mutex := Mutex.new()

func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT

func get_depth_rid() -> RID:
	_mutex.lock()
	var rid := depth_rid
	_mutex.unlock()
	return rid

func _render_callback(p_effect_callback_type: int, p_render_data: RenderData) -> void:
	if p_effect_callback_type != EFFECT_CALLBACK_TYPE_POST_TRANSPARENT:
		return
	var render_scene_buffers := p_render_data.get_render_scene_buffers()
	if render_scene_buffers == null:
		return
	var rb := render_scene_buffers as RenderSceneBuffersRD
	if rb == null:
		return
	var rid := rb.get_depth_layer(0)
	_mutex.lock()
	depth_rid = rid
	_mutex.unlock()
