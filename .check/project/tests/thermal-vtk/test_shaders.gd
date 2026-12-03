extends SceneTree

const Sh = preload("res://mods/ThermalVTK/VTKShaders.gd")
const NVG = preload("res://mods/ThermalVTK/VTKNVG.gd")
const NVG_SHADER_RES := "res://mods/ThermalVTK/VTKNVG.gdshader"
const BODY_LOS_RES := "res://mods/ThermalVTK/VTKEspBody.gdshader"
const BODY_XRAY_RES := "res://mods/ThermalVTK/VTKEspBodyXray.gdshader"
const RING_LOS_RES := "res://mods/ThermalVTK/VTKEspRing.gdshader"
const RING_XRAY_RES := "res://mods/ThermalVTK/VTKEspRingXray.gdshader"
const BODY_SCOPED_RES := "res://mods/ThermalVTK/VTKEspBodyScoped.gdshader"
const RING_SCOPED_RES := "res://mods/ThermalVTK/VTKEspRingScoped.gdshader"
const MINE_SCOPED_RES := "res://mods/ThermalVTK/VTKMineScoped.gdshader"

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
	t_esp_shaders_compile()
	t_body_contracts()
	t_ring_contracts()
	t_scoped_depth_contract()
	t_mine_scoped_shader_contract()
	t_band_contract()
	t_nvg_canvas_contract()
	t_palette_ramp()
	t_compositor_palette_contract()
	t_nvg_shader_compiles()
	t_runtime_contract()
	t_daylight_contract()
	print("")
	if fails == 0:
		print("Shaders tests passed")
		quit(0)
	else:
		print("Shaders tests failed: ", fails)
		quit(1)

func _uniform_names(sh: Shader) -> Array:
	var names: Array = []
	if sh == null:
		return names
	for p in sh.get_shader_uniform_list():
		names.append(p.get("name", ""))
	return names

func t_esp_shaders_compile() -> void:
	var pairs := [
		["body_los", Sh.body_los(), BODY_LOS_RES],
		["body_xray", Sh.body_xray(), BODY_XRAY_RES],
		["ring_los", Sh.ring_los(), RING_LOS_RES],
		["ring_xray", Sh.ring_xray(), RING_XRAY_RES],
		["body_scoped", Sh.body_scoped(), BODY_SCOPED_RES],
		["ring_scoped", Sh.ring_scoped(), RING_SCOPED_RES],
	]
	for pair in pairs:
		var sh: Shader = pair[1]
		ck(sh != null and FileAccess.file_exists(pair[2]), "esp %s shader resolves" % pair[0])
		var names := _uniform_names(sh)
		ck(names.has("outline_color"), "esp %s shader exposes outline_color" % pair[0])
		ck(names.has("brightness"), "esp %s shader exposes brightness" % pair[0])
		ck(names.has("alpha"), "esp %s shader exposes alpha" % pair[0])
		ck(names.has("grow"), "esp %s shader exposes grow" % pair[0])
		ck(names.has("cool"), "esp %s shader exposes cool" % pair[0])
	for body in [Sh.body_los(), Sh.body_xray(), Sh.body_scoped()]:
		ck(_uniform_names(body).has("rim_power"), "body shader exposes rim falloff")
	for ring in [Sh.ring_los(), Sh.ring_xray(), Sh.ring_scoped()]:
		ck(_uniform_names(ring).has("rim_power"), "ring shader exposes rim_power")

func t_body_contracts() -> void:
	var los := FileAccess.get_file_as_string(BODY_LOS_RES)
	var xray := FileAccess.get_file_as_string(BODY_XRAY_RES)
	for src in [los, xray]:
		ck(not src.contains("stencil_mode"), "body shader leaves the stencil buffer untouched")
		ck(src.contains("depth_draw_never"), "body shader never writes depth")
		ck(src.contains("outline_color * brightness"), "body shader emits display color")
		ck(src.contains("pow(edge, rim_power)"), "body shader supports rim falloff")
		ck(src.contains("ALPHA = (0.3 + 0.7 * rim) * alpha * (1.0 - cool)"), "body shader applies a floored rim fill")
	ck(not los.contains("depth_test_disabled"), "los body keeps depth test")
	ck(xray.contains("depth_test_disabled"), "xray body disables depth test")

func t_ring_contracts() -> void:
	var los := FileAccess.get_file_as_string(RING_LOS_RES)
	var xray := FileAccess.get_file_as_string(RING_XRAY_RES)
	for src in [los, xray]:
		ck(not src.contains("stencil_mode"), "ring shader leaves the stencil buffer untouched")
		ck(src.contains("depth_draw_never"), "ring shader never writes depth")
		ck(src.contains("outline_color * brightness"), "ring shader emits display color")
		ck(src.contains("rim_power"), "ring shader supports rim falloff")
		ck(src.contains("ALPHA = rim * alpha * (1.0 - cool)"), "ring shader applies rim, alpha and cool")
	ck(not los.contains("depth_test_disabled"), "los ring keeps depth test")
	ck(xray.contains("depth_test_disabled"), "xray ring disables depth test")

func t_scoped_depth_contract() -> void:
	for path in [BODY_SCOPED_RES, RING_SCOPED_RES]:
		var src := FileAccess.get_file_as_string(path)
		ck(src.contains("hint_depth_texture"), "scoped shader samples opaque depth")
		ck(src.contains("INV_PROJECTION_MATRIX") and src.contains("FRAGCOORD.z"),
			"scoped shader compares linear depths")
		ck(src.contains("discard"), "scoped shader discards fragments behind walls")
		ck(src.contains("depth_test_disabled") and src.contains("depth_draw_never"),
			"scoped shader keeps the mask bypass and writes no depth")

func t_mine_scoped_shader_contract() -> void:
	if not FileAccess.file_exists(MINE_SCOPED_RES):
		ck(false, "scoped mine shader file exists")
		return
	var sh: Shader = Sh.mine_scoped()
	ck(sh != null, "scoped mine shader resolves")
	var names := _uniform_names(sh)
	ck(names.has("mine_color"), "scoped mine shader exposes mine_color")
	var src := FileAccess.get_file_as_string(MINE_SCOPED_RES)
	for token in ["hint_depth_texture", "INV_PROJECTION_MATRIX", "FRAGCOORD.z", "discard",
			"depth_test_disabled", "depth_draw_never", "ALBEDO = mine_color", "ALPHA = 1.0"]:
		ck(src.contains(token), "scoped mine shader contains %s" % token)
	for bad in ["rim_power", "grow"]:
		ck(not src.contains(bad), "scoped mine shader has no %s" % bad)

func t_band_contract() -> void:
	var outline := FileAccess.get_file_as_string("res://mods/ThermalVTK/VTKOutline.gd")
	ck(outline.contains("material_override"), "VTKOutline applies materials to ESP duplicates")
	ck(outline.contains("NO_CONTOUR_META"), "VTKOutline marks duplicates to avoid recollection")
	ck(outline.contains("outline_color"), "VTKOutline drives direct display color")
	ck(outline.contains("brightness"), "VTKOutline drives direct display brightness")
	ck(outline.contains("fill_alpha"), "VTKOutline drives direct display alpha")
	ck(not outline.contains("func set_buffer_mode"), "VTKOutline has no buffer mode control")
	ck(not outline.contains("SHELL_META"), "VTKOutline has no shell geometry markers")
	ck(not outline.contains("fill_mode"), "VTKOutline has no fill mode flag")
	ck(not outline.contains("\"fill\""), "VTKOutline has no fill opts key")

func t_nvg_canvas_contract() -> void:
	var code := FileAccess.get_file_as_string(NVG_SHADER_RES)
	ck(code.contains("uniform sampler2D screen_texture"), "overlay declares the screen sampler")
	ck(code.contains("texture(screen_texture, SCREEN_UV)"), "overlay samples the frame itself")
	ck(not code.contains("uniform sampler2D espTex"), "overlay has no ESP buffer sampler")
	ck(not code.contains("uniform bool espComposite"), "overlay has no ESP composite flag")
	ck(not code.contains("espComposite"), "overlay has no ESP compositing path")
	for bad in ["uniform bool espOn", "stNormalKey", "stCombatKey", "stDefendKey", "mineKey", "stNormalColor", "stCombatColor", "stDefendColor", "mineColor", "stateBright", "scopeRotate", "espFillAlpha", "espBodyFill", "orbitDist", "DET_TOL_CORE", "dCore", "dMine"]:
		ck(not code.contains(bad), "overlay has no substitution token %s" % bad)

func t_palette_ramp() -> void:
	var code := FileAccess.get_file_as_string(NVG_SHADER_RES)
	ck(not code.contains("worldPaletteMode"), "overlay has no palette mode branch")
	for bad in ["red_heat", "held_heat", "redHold", "dayMix", "thermalDarken"]:
		ck(not code.contains(bad), "overlay has no %s" % bad)
	for bad in ["paletteStop0", "paletteOut", "inputGain", "inputKnee", "paletteStrength", "minePassthroughOn"]:
		ck(not code.contains(bad), "canvas shader no longer declares %s" % bad)

func t_compositor_palette_contract() -> void:
	var fx := FileAccess.get_file_as_string("res://mods/ThermalVTK/VTKPaletteEffect.gd")
	ck(fx.contains("extends CompositorEffect"), "palette effect extends CompositorEffect")
	ck(fx.contains("EFFECT_CALLBACK_TYPE_POST_TRANSPARENT"), "palette effect uses POST_TRANSPARENT")
	ck(fx.contains("#version 450"), "palette compute shader declares version 450")
	ck(fx.contains("imageLoad(color_image"), "palette compute shader reads color buffer")
	ck(fx.contains("imageStore(color_image"), "palette compute shader writes color buffer")
	ck(fx.contains("paletteStop") or fx.contains("stop0"), "palette compute shader uses palette stops")
	var render := FileAccess.get_file_as_string("res://mods/ThermalVTK/VTKRender.gd")
	ck(render.contains("ESP_LAYER_BIT"), "render coordinator declares ESP layer")
	ck(render.contains("attach_palette_effect"), "render coordinator attaches palette effect")
	ck(render.contains("ensure_esp_overlay"), "render coordinator owns ESP overlay")

func t_nvg_shader_compiles() -> void:
	var sh = load(NVG_SHADER_RES)
	if sh == null:
		ck(false, "NVG shader loads for compile check")
		return
	var names := _uniform_names(sh)
	ck(names.size() > 0, "NVG shader compiled (uniform list not empty)")
	for u in ["thermalMode", "nvgWhite", "noise", "tint"]:
		ck(names.has(u), "compiled shader exposes %s" % u)
	for bad in ["espTex", "espComposite", "espOn", "stNormalKey", "stCombatKey", "stDefendKey", "mineKey", "stNormalColor", "stCombatColor", "stDefendColor", "mineColor", "stateBright", "scopeRotate", "espFillAlpha", "espBodyFill"]:
		ck(not names.has(bad), "compiled shader does not expose substitution uniform %s" % bad)

func t_runtime_contract() -> void:
	var owner := FileAccess.get_file_as_string("res://mods/ThermalVTK/VTKNVG.gd")
	ck(owner.contains("func set_mine_color"), "VTKNVG owns mine display colour")
	ck(owner.contains("func mine_color"), "VTKNVG exposes mine display colour")
	ck(owner.contains("VTKRender"), "VTKNVG routes palette through render coordinator")
	ck(owner.contains("VTKPaletteEffect"), "VTKNVG owns palette effect instance")
	for bad in ["VTKPaletteQuad", "set_esp_layer", "set_esp_demand", "func esp_buffer_layer", "func esp_composite_active", "func esp_buffer_viewport", "espTex", "espComposite", "MINE_KEY", "DET_ST_NORMAL", "DET_ST_COMBAT", "DET_ST_DEFEND", "DET_MINE", "set_esp_fill", "set_state_colors", "set_esp_brightness", "set_esp_on", "vtk_key_gain"]:
		ck(not owner.contains(bad), "VTKNVG has no compositor/substitution token %s" % bad)
	var store := FileAccess.get_file_as_string("res://mods/ThermalVTK/VTKShaders.gd")
	ck(store.contains("func body_los"), "shader store exposes body_los")
	ck(store.contains("func body_xray"), "shader store exposes body_xray")
	ck(store.contains("func ring_los"), "shader store exposes ring_los")
	ck(store.contains("func ring_xray"), "shader store exposes ring_xray")
	for bad in ["palette(", "VTKPaletteQuad", "body_los_key", "body_xray_key", "ring_los_key", "ring_xray_key", "Key.gdshader", "_key_cache"]:
		ck(not store.contains(bad), "shader store has no key-variant token %s" % bad)

func t_daylight_contract() -> void:
	var owner := FileAccess.get_file_as_string("res://mods/ThermalVTK/VTKNVG.gd")
	ck(owner.contains("_daylight_tick"), "VTKNVG applies the daylight model per frame")
	ck(FileAccess.file_exists("res://mods/ThermalVTK/VTKDaylight.gd"), "daylight model exists")
