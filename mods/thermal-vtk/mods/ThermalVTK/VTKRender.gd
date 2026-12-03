extends RefCounted

const ESP_LAYER_BIT: int = 20
const ESP_LAYER_MASK: int = 1 << (ESP_LAYER_BIT - 1)
const _MASK_META := &"vtk_prev_cull_mask"

static func _valid_camera(cam) -> Camera3D:
	if cam == null:
		return null
	if typeof(cam) != TYPE_OBJECT:
		return null
	var obj := cam as Object
	if obj == null or not is_instance_valid(obj):
		return null
	if not (obj is Camera3D):
		return null
	return obj as Camera3D

static func apply_main_camera_mask(cam) -> void:
	var c := _valid_camera(cam)
	if c == null:
		return
	if not c.has_meta(_MASK_META):
		c.set_meta(_MASK_META, int(c.cull_mask))
	c.cull_mask = int(c.cull_mask) & ~ESP_LAYER_MASK

static func restore_main_camera_mask(cam) -> void:
	var c := _valid_camera(cam)
	if c == null:
		return
	if c.has_meta(_MASK_META):
		c.cull_mask = int(c.get_meta(_MASK_META))
		c.remove_meta(_MASK_META)