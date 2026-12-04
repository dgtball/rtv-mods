extends SceneTree

const Render = preload("res://mods/ThermalVTK/VTKRender.gd")
const PaletteEffect = preload("res://mods/ThermalVTK/VTKPaletteEffect.gd")

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _init() -> void:
	process_frame.connect(_run)

func _run() -> void:
	t_esp_layer_bit_constant()
	t_apply_mask_excludes_esp()
	t_restore_mask_restores_prior()
	t_null_camera_noop()
	t_palette_effect_contract()
	t_render_attach_detach_idempotent()
	print("")
	if fails == 0:
		print("Render tests passed")
		quit(0)
	else:
		print("Render tests failed: ", fails)
		quit(1)

func t_esp_layer_bit_constant() -> void:
	ck(typeof(Render.ESP_LAYER_BIT) == TYPE_INT, "ESP layer bit is an int")
	ck(Render.ESP_LAYER_BIT >= 1 and Render.ESP_LAYER_BIT <= 20, "ESP layer bit is in visual layer range")
	var mask: int = int(Render.ESP_LAYER_MASK)
	ck(mask == (1 << (int(Render.ESP_LAYER_BIT) - 1)), "ESP layer mask matches bit")

func t_apply_mask_excludes_esp() -> void:
	var cam := Camera3D.new()
	cam.cull_mask = 0xFFFFF
	Render.apply_main_camera_mask(cam)
	ck((cam.cull_mask & int(Render.ESP_LAYER_MASK)) == 0, "main camera mask excludes ESP color layer")
	ck((cam.cull_mask & int(Render.ESP_DEPTH_LAYER_MASK)) == 0, "main camera mask excludes ESP depth layer")
	Render.set_esp_overlay_visible(true)
	ck((cam.cull_mask & int(Render.ESP_LAYER_MASK)) == 0, "ESP visible keeps ESP color layer excluded from main camera")
	ck((cam.cull_mask & int(Render.ESP_DEPTH_LAYER_MASK)) == 0, "ESP visible keeps ESP depth layer excluded from main camera")
	Render.set_esp_overlay_visible(false)
	ck((cam.cull_mask & int(Render.ESP_LAYER_MASK)) == 0, "ESP hidden keeps ESP color layer excluded")
	Render.restore_main_camera_mask(cam)
	ck(cam.cull_mask == 0xFFFFF, "restore returns prior cull mask")
	cam.free()

func t_restore_mask_restores_prior() -> void:
	var cam := Camera3D.new()
	var prior: int = 0x00FF0
	cam.cull_mask = prior
	Render.apply_main_camera_mask(cam)
	Render.restore_main_camera_mask(cam)
	ck(cam.cull_mask == prior, "restore returns prior cull mask")
	cam.free()

func t_null_camera_noop() -> void:
	Render.apply_main_camera_mask(null)
	Render.restore_main_camera_mask(null)
	var cam := Camera3D.new()
	cam.free()
	Render.apply_main_camera_mask(cam)
	Render.restore_main_camera_mask(cam)
	ck(true, "null/freed camera does not crash")

func t_palette_effect_contract() -> void:
	var fx = PaletteEffect.new()
	ck(fx is CompositorEffect, "palette effect extends CompositorEffect")
	ck(fx.effect_callback_type == CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT, "palette effect defaults to POST_TRANSPARENT")
	ck(fx.has_method("set_palette"), "palette effect exposes set_palette")
	fx.set_palette([Color.BLACK, Color.RED, Color.YELLOW, Color.WHITE, Color.WHITE], 0.7, 1.7, 0.55, true)
	ck(true, "set_palette accepts stops/out/gain/knee/enabled")

func t_render_attach_detach_idempotent() -> void:
	var cam := Camera3D.new()
	cam.compositor = Compositor.new()
	var fx = PaletteEffect.new()
	Render.attach_palette_effect(cam, fx)
	Render.attach_palette_effect(cam, fx)
	var count := 0
	for e in cam.compositor.compositor_effects:
		if e == fx:
			count += 1
	ck(count == 1, "attach_palette_effect is idempotent")
	Render.detach_palette_effect(cam, fx)
	Render.detach_palette_effect(cam, fx)
	var count2 := 0
	for e in cam.compositor.compositor_effects:
		if e == fx:
			count2 += 1
	ck(count2 == 0, "detach_palette_effect is idempotent")
	cam.free()
