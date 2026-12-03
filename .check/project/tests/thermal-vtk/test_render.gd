extends SceneTree

const Render = preload("res://mods/ThermalVTK/VTKRender.gd")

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
	ck((cam.cull_mask & int(Render.ESP_LAYER_MASK)) == 0, "main camera mask excludes ESP layer")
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