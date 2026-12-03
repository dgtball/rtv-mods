extends RefCounted

const ESP_LAYER_BIT: int = 20
const ESP_LAYER_MASK: int = 1 << (ESP_LAYER_BIT - 1)
const _MASK_META := &"vtk_prev_cull_mask"

static var _overlay_layer: CanvasLayer = null
static var _overlay_vp: SubViewport = null
static var _overlay_cam: Camera3D = null
static var _overlay_rect: TextureRect = null
static var _overlay_host: Node = null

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

static func ensure_esp_overlay(host: Node, main_cam: Camera3D) -> void:
	if host == null or not is_instance_valid(host):
		return
	if main_cam == null or not is_instance_valid(main_cam):
		return
	_overlay_host = host
	if _overlay_layer == null or not is_instance_valid(_overlay_layer):
		_overlay_layer = CanvasLayer.new()
		_overlay_layer.name = "VTKESP_Overlay3D"
		_overlay_layer.layer = -1
		host.add_child(_overlay_layer)
	if _overlay_vp == null or not is_instance_valid(_overlay_vp):
		_overlay_vp = SubViewport.new()
		_overlay_vp.name = "VTKESP_VP"
		_overlay_vp.transparent_bg = true
		_overlay_vp.handle_input_locally = false
		_overlay_vp.own_world_3d = false
		_overlay_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_overlay_vp.msaa_3d = Viewport.MSAA_DISABLED
		_overlay_layer.add_child(_overlay_vp)
	if _overlay_cam == null or not is_instance_valid(_overlay_cam):
		_overlay_cam = Camera3D.new()
		_overlay_cam.name = "VTKESP_Cam"
		_overlay_cam.cull_mask = ESP_LAYER_MASK
		_overlay_cam.current = true
		_overlay_vp.add_child(_overlay_cam)
	if _overlay_rect == null or not is_instance_valid(_overlay_rect):
		_overlay_rect = TextureRect.new()
		_overlay_rect.name = "VTKESP_Rect"
		_overlay_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_overlay_rect.texture = _overlay_vp.get_texture()
		_overlay_layer.add_child(_overlay_rect)
	sync_esp_overlay(main_cam)

static func sync_esp_overlay(main_cam: Camera3D) -> void:
	if main_cam == null or not is_instance_valid(main_cam):
		return
	if _overlay_vp == null or not is_instance_valid(_overlay_vp):
		return
	var size := main_cam.get_viewport().get_visible_rect().size
	var isize := Vector2i(maxi(int(size.x), 1), maxi(int(size.y), 1))
	if _overlay_vp.size != isize:
		_overlay_vp.size = isize
	if _overlay_cam == null or not is_instance_valid(_overlay_cam):
		return
	_overlay_cam.global_transform = main_cam.global_transform
	_overlay_cam.fov = main_cam.fov
	_overlay_cam.near = main_cam.near
	_overlay_cam.far = main_cam.far
	_overlay_cam.projection = main_cam.projection
	_overlay_cam.keep_aspect = main_cam.keep_aspect
	_overlay_cam.cull_mask = ESP_LAYER_MASK
	_overlay_cam.environment = null
	_overlay_cam.attributes = main_cam.attributes
	_overlay_cam.current = true

static func set_esp_overlay_visible(on: bool) -> void:
	if _overlay_layer != null and is_instance_valid(_overlay_layer):
		_overlay_layer.visible = on
	if _overlay_vp != null and is_instance_valid(_overlay_vp):
		_overlay_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED

static func disable_esp_overlay() -> void:
	set_esp_overlay_visible(false)

static func free_esp_overlay() -> void:
	if _overlay_layer != null and is_instance_valid(_overlay_layer):
		_overlay_layer.queue_free()
	_overlay_layer = null
	_overlay_vp = null
	_overlay_cam = null
	_overlay_rect = null
	_overlay_host = null
