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

static func attach_palette_effect(cam, fx) -> void:
	if cam == null or not is_instance_valid(cam) or fx == null or not is_instance_valid(fx):
		return
	if not (cam is Camera3D):
		return
	var c := cam as Camera3D
	if c.compositor == null:
		c.compositor = Compositor.new()
	var effects: Array = c.compositor.compositor_effects
	if effects.has(fx):
		return
	effects.append(fx)
	c.compositor.compositor_effects = effects

static func detach_palette_effect(cam, fx) -> void:
	if cam == null or not is_instance_valid(cam) or fx == null or not is_instance_valid(fx):
		return
	if not (cam is Camera3D):
		return
	var c := cam as Camera3D
	if c.compositor == null:
		return
	var effects: Array = c.compositor.compositor_effects
	if not effects.has(fx):
		return
	effects.erase(fx)
	c.compositor.compositor_effects = effects