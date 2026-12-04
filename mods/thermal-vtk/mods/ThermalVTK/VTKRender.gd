extends RefCounted

const ESP_LAYER_BIT: int = 20
const ESP_LAYER_MASK: int = 1 << (ESP_LAYER_BIT - 1)
const _MASK_META := &"vtk_prev_cull_mask"

const DepthCapture = preload("res://mods/ThermalVTK/VTKDepthCapture.gd")

static var _overlay_vp: SubViewport = null
static var _overlay_cam: Camera3D = null
static var _overlay_host: Node = null
static var _mask_fx = null
static var _main_cam: Camera3D = null
static var _depth_capture = null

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
	_main_cam = c
	# Variant 2: ESP renders in main scene (depth-tested). Compositor restores original on mask.
	if not c.has_meta(_MASK_META):
		c.set_meta(_MASK_META, int(c.cull_mask))
	c.cull_mask = int(c.get_meta(_MASK_META)) & ~ESP_LAYER_MASK

static func restore_main_camera_mask(cam) -> void:
	var c := _valid_camera(cam)
	if c == null:
		return
	if c.has_meta(_MASK_META):
		c.cull_mask = int(c.get_meta(_MASK_META))
		c.remove_meta(_MASK_META)
	if _main_cam == c:
		_main_cam = null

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

static func _mask_texture_rid() -> RID:
	if _overlay_vp == null or not is_instance_valid(_overlay_vp):
		return RID()
	var tex := _overlay_vp.get_texture()
	if tex == null:
		return RID()
	return RenderingServer.texture_get_rd_texture(tex.get_rid())

static func _mask_depth_rid() -> RID:
	if _depth_capture != null and is_instance_valid(_depth_capture) and _depth_capture.has_method("get_depth_rid"):
		var rid = _depth_capture.call("get_depth_rid")
		if rid is RID and rid.is_valid():
			return rid
	if _overlay_vp == null or not is_instance_valid(_overlay_vp):
		return RID()
	var vp = _overlay_vp
	if vp.has_method("get_depth_texture"):
		var t = vp.call("get_depth_texture")
		if t != null and t is Texture2D:
			return RenderingServer.texture_get_rd_texture((t as Texture2D).get_rid())
	return RID()

static func _apply_mask_to_fx(fx) -> void:
	if fx == null or not is_instance_valid(fx):
		return
	if fx.has_method("set_mask_textures"):
		fx.call("set_mask_textures", _mask_texture_rid(), _mask_depth_rid())
	elif fx.has_method("set_mask_texture"):
		fx.call("set_mask_texture", _mask_texture_rid())

static func _clear_mask_on_fx(fx) -> void:
	if fx == null or not is_instance_valid(fx):
		return
	if fx.has_method("clear_mask_texture"):
		fx.call("clear_mask_texture")

static func ensure_esp_overlay(host: Node, main_cam: Camera3D, fx = null) -> void:
	if host == null or not is_instance_valid(host):
		return
	if main_cam == null or not is_instance_valid(main_cam):
		return
	_overlay_host = host
	if fx != null:
		_mask_fx = fx
	if _overlay_vp == null or not is_instance_valid(_overlay_vp):
		_overlay_vp = SubViewport.new()
		_overlay_vp.name = "VTKESP_MaskVP"
		_overlay_vp.transparent_bg = true
		_overlay_vp.handle_input_locally = false
		_overlay_vp.own_world_3d = false
		_overlay_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_overlay_vp.msaa_3d = Viewport.MSAA_DISABLED
		host.add_child(_overlay_vp)
	if _overlay_cam == null or not is_instance_valid(_overlay_cam):
		_overlay_cam = Camera3D.new()
		_overlay_cam.name = "VTKESP_MaskCam"
		_overlay_cam.cull_mask = ESP_LAYER_MASK
		_overlay_cam.current = true
		_overlay_vp.add_child(_overlay_cam)
	if _depth_capture == null or not is_instance_valid(_depth_capture):
		_depth_capture = DepthCapture.new()
	if _overlay_cam != null and is_instance_valid(_overlay_cam):
		attach_palette_effect(_overlay_cam, _depth_capture)
	sync_esp_overlay(main_cam, _mask_fx)

static func sync_esp_overlay(main_cam: Camera3D, fx = null) -> void:
	if fx != null:
		_mask_fx = fx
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
	var env := main_cam.environment
	if env == null and main_cam.get_world_3d() != null:
		env = main_cam.get_world_3d().environment
	_overlay_cam.environment = env
	_overlay_cam.attributes = main_cam.attributes
	_overlay_cam.current = true
	_apply_mask_to_fx(_mask_fx)

static func set_esp_overlay_visible(on: bool) -> void:
	var c := _valid_camera(_main_cam)
	if c != null:
		if not c.has_meta(_MASK_META):
			c.set_meta(_MASK_META, int(c.cull_mask))
		var base_mask := int(c.get_meta(_MASK_META))
		c.cull_mask = base_mask if on else (base_mask & ~ESP_LAYER_MASK)
	if _overlay_vp != null and is_instance_valid(_overlay_vp):
		_overlay_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if on:
		_apply_mask_to_fx(_mask_fx)
	else:
		_clear_mask_on_fx(_mask_fx)

static func disable_esp_overlay() -> void:
	set_esp_overlay_visible(false)

static func free_esp_overlay() -> void:
	_clear_mask_on_fx(_mask_fx)
	if _overlay_cam != null and is_instance_valid(_overlay_cam) and _depth_capture != null and is_instance_valid(_depth_capture):
		detach_palette_effect(_overlay_cam, _depth_capture)
	if _overlay_vp != null and is_instance_valid(_overlay_vp):
		_overlay_vp.queue_free()
	_overlay_vp = null
	_overlay_cam = null
	_overlay_host = null
	_mask_fx = null
	_depth_capture = null
	_main_cam = null
