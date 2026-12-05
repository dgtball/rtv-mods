extends Node
const Paths = preload("res://mods/ThermalVTK/TVKPaths.gd")
const Settings = preload("res://mods/ThermalVTK/VTKSettings.gd")
const Palettes = preload("res://mods/ThermalVTK/VTKPalettes.gd")
const States = preload("res://mods/ThermalVTK/VTKStates.gd")
const Dbg = preload("res://mods/ThermalVTK/VTKDebug.gd")
const SceneProbe = preload("res://mods/ThermalVTK/VTKSceneProbe.gd")
const Render = preload("res://mods/ThermalVTK/VTKRender.gd")
const PaletteEffect = preload("res://mods/ThermalVTK/VTKPaletteEffect.gd")
const Shaders = preload("res://mods/ThermalVTK/VTKShaders.gd")

# Owns the NVG overlay shader, the world palette quad and mine highlighting.
#
# The palette is a spatial fullscreen quad in the main 3D view, drawn before
# optics, contours and mine shells so they keep their own colours. The NVG
# canvas shader only carries the vanilla tint, noise and goggle mask. Mines are
# highlighted with main-view shell meshes carrying the configured display colour;
# contours are handled by VTKOutline/VTKESP in the same view.

const GAME_DATA_RES := Paths.GAME_DATA
const NVG_SCRIPT_SUFFIX := "NVG.gd"
const SHADER_RES := "res://mods/ThermalVTK/VTKNVG.gdshader"

const TICK := 0.1

# settings
var set_nvg_noise: float = 0.0
var set_nvg_white: float = 1.0
var set_thermal: bool = false
var set_mines: bool = true
# Mirrors the MCM outline distance; gates mine glow.
var set_glow_distance: float = Settings.OUTLINE_DISTANCE
var set_palette: int = 0
var set_world: float = 0.10
var set_palette_brightness: float = 0.6
# Direct display colour of mine shells (MCM "Mine" colour).
var _mine_color: Color = States.DEFAULT_MINE
var _game_data: Resource = null
var _shader: Shader = null
var _nvg_root: Node = null
var _nvg_mat_node: Node = null
var _installed: bool = false
var _render_fx = null
var _render_cam: Camera3D = null

var _mat_mine: StandardMaterial3D = null
var _mat_mine_scoped: ShaderMaterial = null
var _current_mine_material: Material = null
var _mine_scoped: bool = false

var _mines: Dictionary = {}
var _mine_watch: Dictionary = {}
var _mine_painted: int = 0
var _dirty: bool = true
var _script_kind: Dictionary = {}
const MINE_RETRY_LIMIT := 50
var _pending: Array[int] = []
var _tick_cd: float = 0.0
var _scene_ref: Node = null
# прошлое значение on, нужно ровно для перехода on->off (снять покраску один раз).
var _was_on: bool = false

# Daylight compensation is read-only: the vanilla exposure tier is folded into
# _input_gain, never written back to Environment. The game owns that value.
var _day_factor: float = 1.0
var _day_seeded: bool = false
var _input_gain: float = 1.7
var _was_worn: bool = false
var _sim: Node = null
var _world: Node = null
var _env: Environment = null


func _ready() -> void:
	name = "VTKNVG"
	if ResourceLoader.exists(GAME_DATA_RES):
		_game_data = load(GAME_DATA_RES)

	# Shader lives in its own .gdshader file (packed by pack.ps1). load() is
	# runtime, so a missing file leaves _shader null and _try_install_shader
	# simply refuses to patch anything instead of silently breaking vanilla NVG.
	if ResourceLoader.exists(SHADER_RES):
		_shader = load(SHADER_RES) as Shader

	# Direct mine display material for main-view shells. Scoped non-PIP optics
	# swap to a flat shader that crosses the vanilla Mask but still respects
	# opaque depth; both materials are built once and only swapped per state.
	_mat_mine = _mine_display_material(_mine_color)
	_mat_mine_scoped = _scoped_mine_material(_mine_color)
	_current_mine_material = _mat_mine

	# Palette runs as a CompositorEffect on the active camera.
	_render_fx = PaletteEffect.new()
	_attach_palette()

	get_tree().node_added.connect(_on_node_added)
	_scene_ref = get_tree().current_scene
	_reseed(get_tree().current_scene)


func _reseed(scene: Node) -> void:
	if scene == null:
		return
	_attach_palette()
	_scan_node(scene)


# The camera is recreated on every map load. Reattach lazily.
func _attach_palette() -> void:
	if _render_fx == null:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam == null or not is_instance_valid(cam):
		return
	if _render_cam != cam:
		if _render_cam != null and is_instance_valid(_render_cam):
			Render.detach_palette_effect(_render_cam, _render_fx)
			Render.restore_main_camera_mask(_render_cam)
		_render_cam = cam
	Render.attach_palette_effect(cam, _render_fx)
	Render.apply_main_camera_mask(cam)
	Render.ensure_esp_overlay(self, cam)


func _scan_node(n: Node) -> void:
	if n == null:
		return
	var kind := _script_kind_for(n)
	if kind == 1 and (_nvg_root == null or not is_instance_valid(_nvg_root)):
		_nvg_root = n
		_try_install_shader()
	elif kind == 2:
		_register_mine(n)
	for c in n.get_children():
		_scan_node(c)


func _mine_display_material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c.r, c.g, c.b, 1.0)
	m.emission_enabled = false
	# Transparent queue (priority 20) draws after the full-screen palette quad
	# (-128); the depth test stays on so walls still occlude mine shells.
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.render_priority = 20
	return m


func _scoped_mine_material(c: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shaders.mine_scoped()
	m.set_shader_parameter("mine_color", Color(c.r, c.g, c.b, 1.0))
	m.render_priority = 20
	return m


func _refresh_mine_material() -> void:
	if _mat_mine == null:
		_mat_mine = _mine_display_material(_mine_color)
	_mat_mine.albedo_color = Color(_mine_color.r, _mine_color.g, _mine_color.b, 1.0)
	if _mat_mine_scoped != null:
		_mat_mine_scoped.set_shader_parameter("mine_color", Color(_mine_color.r, _mine_color.g, _mine_color.b, 1.0))


func _on_node_added(node: Node) -> void:
	# Батчим: загрузчик за кадр добавляет целые поддеревья, и call_deferred на
	# каждый узел — это отдельный instance_from_id + script lookup. Копим id,
	# разбираем одним проходом в начале своего _process.
	_pending.append(node.get_instance_id())


func _drain_pending() -> void:
	if _pending.is_empty():
		return
	for id in _pending:
		_deferred_check(id)
	_pending.clear()


func _deferred_check(node_id: int) -> void:
	var n := instance_from_id(node_id)
	if n == null or not is_instance_valid(n) or not n.is_inside_tree():
		return
	var kind := _script_kind_for(n)

	if kind == 1:
		_nvg_root = n
		_try_install_shader()
		return
	if kind == 2:
		_register_mine(n)
		return
	# Ванильный NVG._ready асинхронный: Overlay и его ColorRect добавляются
	# после самого узла NVG и приходят тем же node_added. Любой новый узел под
	# найденным NVG-корнем — это и есть момент добрать установку; кадрового
	# бюджета больше нет.
	if not _installed and _nvg_root != null and is_instance_valid(_nvg_root) and _nvg_root.is_ancestor_of(n):
		_try_install_shader()


# The shader lives on a ColorRect under the NVG node's "Overlay" child. Vanilla
# captures exactly that ShaderMaterial in its own _ready() and only ever calls
# set_shader_parameter("tint", ...) on it -- so swapping .shader here keeps
# plain NVG working while giving us drivable uniforms.
func _try_install_shader() -> void:
	# /root/Map пересобирается на каждой смене карты: пропатченный NVG-узел
	# освобождается, а на его месте появляется новый с ванильным шейдером.
	# Ловим это событием (node_added / _reseed), а не проверкой каждого кадра;
	# если Overlay ещё не готов (await-based _ready), добор придёт следующим
	# node_added под NVG-корнем (см. _deferred_check).
	if _shader == null:
		_installed = false
		return
	if _nvg_root == null or not is_instance_valid(_nvg_root):
		_nvg_root = get_node_or_null(Paths.NVG)
	if _nvg_root == null or not is_instance_valid(_nvg_root):
		_installed = false
		return
	var overlay = _nvg_root.get_node_or_null("Overlay")
	if overlay == null or overlay.get_child_count() == 0:
		_installed = false
		return
	var target = overlay.get_child(0)
	if not ("material" in target):
		_installed = false
		return
	# Remember the rect even when the material is not ours: the debug probe
	# hides it to read the raw scene under the overlay.
	_nvg_mat_node = target
	var mat = target.get("material")
	if mat is ShaderMaterial and (mat as ShaderMaterial).shader == _shader:
		_installed = true
		_dirty = true
		return
	if mat == null or not (mat is ShaderMaterial):
		_installed = false
		return
	mat.shader = _shader
	_installed = true
	_apply_uniforms()


func _apply_uniforms() -> void:
	_refresh_input_gain()
	_dirty = false
	_refresh_mine_material()
	# Palette effect is independent of the NVG overlay material.
	if _render_fx != null and _render_fx.has_method("set_palette"):
		_render_fx.set_palette(Palettes.stops(set_palette), Palettes.output() * clampf(set_palette_brightness, 0.1, 2.0), _input_gain, 1.0, set_thermal and _nvg_active())
		if _render_fx.has_method("set_debug_depth"):
			_render_fx.call("set_debug_depth", Dbg.enabled and Dbg.depth_debug)
	if not _installed or _nvg_mat_node == null or not is_instance_valid(_nvg_mat_node):
		if _nvg_mat_node != null and not is_instance_valid(_nvg_mat_node):
			_nvg_mat_node = null
			_installed = false
		return
	var nvg_mat = _nvg_mat_node.get("material")
	if nvg_mat == null or not (nvg_mat is ShaderMaterial):
		_installed = false
		return
	var thermal_on := set_thermal and _nvg_active()
	nvg_mat.set_shader_parameter("noise", set_nvg_noise)
	nvg_mat.set_shader_parameter("thermalMode", thermal_on)
	nvg_mat.set_shader_parameter("nvgWhite", set_nvg_white)
	# All palette math moved to the spatial quad; the canvas pass keeps only
	# the vanilla tint, noise, goggle mask and final NVG brightness.


func _sim_time() -> float:
	if _sim == null or not is_instance_valid(_sim):
		_sim = get_node_or_null(Paths.SIMULATION)
	if _sim == null:
		return -1.0
	var t = _sim.get("time")
	return float(t) if t != null else -1.0

# Simple NVG profile: fixed input gain with a small night brightness floor.
func _refresh_input_gain() -> void:
	var w := set_world
	var t := _sim_time()
	if t >= 1140.0 or (t >= 0.0 and t < 360.0):
		w = maxf(w, 0.40)
	var gain := clampf(w, 0.1, 8.0)
	if absf(gain - _input_gain) > 0.0005:
		_input_gain = gain
		_dirty = true


# Direct display colour of mine shells. Stored even before the overlay material
# is installed.
func set_mine_color(c: Color) -> void:
	_mine_color = c
	_refresh_mine_material()

func mine_color() -> Color:
	return _mine_color


# Scoped optics without PIP swap already painted mines to the flat, depth-aware
# shader. PIP and normal view keep the plain transparent shell. Only a state
# change touches the overlays; no counters or materials are recreated.
func set_scope_view(scoped: bool, pip: bool) -> void:
	var want: bool = scoped and not pip
	if want == _mine_scoped:
		return
	_mine_scoped = want
	_current_mine_material = _mat_mine_scoped if want else _mat_mine
	if _current_mine_material == null:
		_current_mine_material = _mat_mine
	for id in _mines.keys():
		var e = _mines.get(id)
		if e != null and bool(e.get("painted", false)):
			_apply_mine_paint(e, true)


func _nvg_active() -> bool:
	if _game_data == null or not _game_data.has_method("get"):
		return false
	return bool(_game_data.get("NVG"))

# Public read for the coordinator (ThermalVTK), which gates the contour ESP on
# the vanilla NVG being worn. See ThermalVTK._process.
func nvg_active() -> bool:
	return _nvg_active()


func _process(delta: float) -> void:
	_drain_pending()
	if get_tree().current_scene != _scene_ref:
		_scene_ref = get_tree().current_scene
		_clear_mine_state()
		_script_kind.clear()
		_nvg_root = null
		_installed = false
		_reseed(_scene_ref)
		_tick_cd = 0.0
		_reset_daylight()
	_attach_palette()
	var worn := _nvg_active()
	var on := set_thermal and worn
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam != null and is_instance_valid(cam):
		Render.ensure_esp_overlay(self, cam, _render_fx)
		Render.sync_esp_overlay(cam, _render_fx)
	Render.set_esp_overlay_visible(on)
	if worn != _was_worn:
		_was_worn = worn
		_dirty = true
		if not worn:
			# NVG overlay can be torn down by the game on unequip; avoid touching
			# it. The daylight state stays warm: re-seeding here made the first
			# frame after putting the helmet back on flash, then cut the heat.
			if _nvg_mat_node != null and not is_instance_valid(_nvg_mat_node):
				_nvg_mat_node = null
				_installed = false
	if worn:
		_daylight_tick(delta)
	# Two plain flag reads decide which shared mine material painted shells use.
	set_scope_view(_game_flag("isScoped"), _game_flag("PIP"))
	# Player position, fetched once per frame.
	var ppos := _player_pos()

	if on:
		for id in _mines.keys():
			_update_mine(id, true, ppos)
	elif _was_on:
		_clear_paint()
	_was_on = on

	if not on:
		_off_frame_upkeep()

	if _tick_cd > 0.0:
		_tick_cd -= delta
		return
	_tick_cd = TICK

	if _dirty:
		_apply_uniforms()

	_retry_mines()


func _snapshot() -> Dictionary:
	var env := _environment()
	if env == null or _world == null:
		return {}
	var snap := {
		"ambient_color": env.ambient_light_color,
		"ambient_energy": env.ambient_light_energy,
		"background_energy": env.background_energy_multiplier,
		"fog_density": env.volumetric_fog_density,
		"fog_emission": env.volumetric_fog_emission,
		"shelter": bool(_world.get("shelter")),
		"intro": bool(_world.get("intro")),
		"sun_present": _world.get("sunLight") != null,
	}
	var sky_col: Variant = null
	var mat = _world.get("skyMaterial")
	if mat is ShaderMaterial:
		sky_col = (mat as ShaderMaterial).get_shader_parameter("skyColor")
	elif env.sky != null and env.sky.sky_material is ShaderMaterial:
		sky_col = (env.sky.sky_material as ShaderMaterial).get_shader_parameter("skyColor")
	if sky_col is Color:
		snap["sky_color"] = sky_col
	var sun = _world.get("sunLight")
	if sun != null:
		snap["sun_color"] = sun.get("light_color")
		snap["sun_energy"] = sun.get("light_energy")
		snap["sun_mask"] = sun.get("light_cull_mask")
	var moon = _world.get("moonLight")
	if moon != null:
		snap["moon_color"] = moon.get("light_color")
		snap["moon_energy"] = moon.get("light_energy")
		snap["moon_mask"] = moon.get("light_cull_mask")
	return snap


func _daylight_tick(_delta: float) -> void:
	_refresh_input_gain()


func refresh_daylight_now() -> void:
	_refresh_input_gain()
	_dirty = true
	_apply_uniforms()


func _reset_daylight() -> void:
	_sim = null
	_world = null
	_env = null
	_refresh_input_gain()
	_dirty = true


func _environment() -> Environment:
	if _world == null or not is_instance_valid(_world):
		_world = get_node_or_null(Paths.WORLD)
	if _world == null:
		_env = null
		return null
	var we = _world.get("environment")
	if we == null:
		we = _world.get_node_or_null("WorldEnvironment")
	if we == null:
		_env = null
		return null
	var env = we.get("environment")
	if env == null and we is Environment:
		env = we
	_env = env as Environment
	return _env


func _sim_value(key: String, fallback) -> Variant:
	if _sim == null or not is_instance_valid(_sim):
		_sim = get_node_or_null(Paths.SIMULATION)
	if _sim == null:
		return fallback
	var v = _sim.get(key)
	return fallback if v == null else v


func debug_sim_state() -> Dictionary:
	if _sim == null or not is_instance_valid(_sim):
		_sim = get_node_or_null(Paths.SIMULATION)
	var sim := _sim
	var season := 1
	if sim != null and is_instance_valid(sim):
		var sv = sim.get("season")
		if sv != null:
			season = int(sv)
	var out := {
		"time": -1.0,
		"day": -1,
		"season": season,
	}
	if sim != null and is_instance_valid(sim):
		var t = sim.get("time")
		if t != null:
			out["time"] = float(t)
		var d = sim.get("day")
		if d != null:
			out["day"] = int(d)
		var s = sim.get("season")
		if s != null:
			out["season"] = int(s)
	var weather := {}
	var probes := ["weather", "currentWeather", "weatherState", "overcast", "fog", "rain", "snow", "precipitation", "storm", "wind", "clouds"]
	for src in [sim, _world]:
		if src == null or not is_instance_valid(src):
			continue
		for key in probes:
			if weather.has(key):
				continue
			var v = src.get(key)
			if v == null:
				continue
			if typeof(v) in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL, TYPE_STRING, TYPE_STRING_NAME]:
				weather[key] = v
	out["weather"] = weather
	return out


func _game_flag(name: String) -> bool:
	if _game_data == null or not _game_data.has_method("get"):
		return false
	return bool(_game_data.get(name))


func _off_frame_upkeep() -> void:
	if _mines.is_empty():
		return
	var drop: Array = []
	for id in _mines:
		var e = _mines[id]
		if e == null or not is_instance_valid(e.get("node")):
			drop.append(id)
	for id in drop:
		_remove_mine(id)


func _clear_paint() -> void:
	for id in _mines.keys():
		var e = _mines.get(id)
		if e == null:
			continue
		_set_mine_painted(e, false)
	_mine_painted = 0


func _player_pos() -> Vector3:
	if _game_data != null:
		var p = _game_data.get("playerPosition")
		if p != null:
			return p
	return Vector3.ZERO


func _register_mine(node: Node) -> void:
	var id := node.get_instance_id()
	if _mines.has(id):
		return
	# Do not overwrite an existing parked entry: its retry counter has to
	# survive a re-register while the visual is still building.
	if _mine_watch.has(id):
		return
	# Always sweep the whole mine node: that covers the shell LODs and the
	# interior, and the Area3D is skipped automatically because it isn't
	# geometry.
	var meshes: Array = []
	_collect_meshes(node, meshes)
	if meshes.is_empty():
		_mine_watch[id] = {"node": node, "tries": 0}
		return
	_mine_watch.erase(id)
	_mines[id] = _build_mine_entry(node, meshes)


func _retry_mines() -> void:
	if _mine_watch.is_empty():
		return
	var drop: Array = []
	for id in _mine_watch:
		var w: Dictionary = _mine_watch[id]
		var n = w.get("node")
		if n == null or not is_instance_valid(n):
			drop.append(id)
			continue
		var meshes: Array = []
		_collect_meshes(n, meshes)
		if not meshes.is_empty():
			_mines[id] = _build_mine_entry(n, meshes)
			drop.append(id)
			continue
		var tries := int(w.get("tries", 0)) + 1
		w["tries"] = tries
		if tries >= MINE_RETRY_LIMIT:
			drop.append(id)
	for id in drop:
		_mine_watch.erase(id)


func _build_mine_entry(node: Node, meshes: Array) -> Dictionary:
	var entry := {"node": node, "meshes": meshes, "painted": false, "dups": {}}
	_clear_source_overrides(entry)
	return entry


func _clear_source_overrides(e: Dictionary) -> void:
	var dups: Dictionary = e.get("dups", {})
	for key in dups.keys():
		var d = dups[key]
		if d != null and is_instance_valid(d):
			var dn := d as Node
			if dn.get_parent() != null:
				dn.get_parent().remove_child(dn)
			dn.free()
	e["dups"] = {}
	for m in e.get("meshes", []):
		if m == null or not is_instance_valid(m):
			continue
		var gi := m as GeometryInstance3D
		if gi == null:
			continue
		gi.material_overlay = null
		gi.material_override = null


func _set_mine_painted(entry: Dictionary, show: bool) -> void:
	if bool(entry.get("painted", false)) == show:
		# keep dups in sync (material/color/scope changes)
		if show:
			_apply_mine_paint(entry, true)
		return
	entry["painted"] = show
	if show:
		_mine_painted += 1
	else:
		_mine_painted = maxi(_mine_painted - 1, 0)
	_apply_mine_paint(entry, show)


func _apply_mine_paint(entry: Dictionary, show: bool) -> void:
	var dups: Dictionary = entry.get("dups", {})
	var mat = _current_mine_material if _current_mine_material != null else _mat_mine
	if not show:
		for key in dups.keys():
			var d = dups[key]
			if d != null and is_instance_valid(d):
				var dn := d as Node
				if dn.get_parent() != null:
					dn.get_parent().remove_child(dn)
				dn.free()
		entry["dups"] = {}
		for m in entry.get("meshes", []):
			if m == null or not is_instance_valid(m):
				continue
			var gi := m as GeometryInstance3D
			if gi == null:
				continue
			gi.material_overlay = null
		return
	var keep: Dictionary = {}
	for m in entry.get("meshes", []):
		if m == null or not is_instance_valid(m):
			continue
		var gi := m as GeometryInstance3D
		if gi == null:
			continue
		gi.material_overlay = null
		if not (gi is MeshInstance3D):
			continue
		var sm := gi as MeshInstance3D
		var key := sm.get_instance_id()
		var dup = dups.get(key, null)
		if dup == null or not is_instance_valid(dup):
			var dm := MeshInstance3D.new()
			dm.name = "VTKMine_" + str(key)
			dm.set_meta("vtk_no_contour", true)
			dm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			dm.layers = Render.ESP_LAYER_MASK
			var parent := sm.get_parent()
			if parent == null or not is_instance_valid(parent):
				continue
			parent.add_child(dm)
			dup = dm
			dups[key] = dup
		var dm2 := dup as MeshInstance3D
		dm2.mesh = sm.mesh
		dm2.skin = sm.skin
		dm2.skeleton = sm.skeleton
		dm2.transform = sm.transform
		dm2.visible = sm.visible
		dm2.layers = Render.ESP_LAYER_MASK
		dm2.material_override = mat
		keep[key] = true
	for key in dups.keys():
		if keep.has(key):
			continue
		var d = dups[key]
		if d != null and is_instance_valid(d):
			var dn := d as Node
			if dn.get_parent() != null:
				dn.get_parent().remove_child(dn)
			dn.free()
		dups.erase(key)
	entry["dups"] = dups


func _remove_mine(id: int) -> void:
	var e = _mines.get(id)
	if e != null:
		if bool(e.get("painted", false)):
			_mine_painted = maxi(_mine_painted - 1, 0)
		_clear_source_overrides(e)
	_mines.erase(id)


func _clear_mine_state() -> void:
	for id in _mines.keys():
		var e = _mines.get(id)
		if e == null:
			continue
		_clear_source_overrides(e)
	_mines.clear()
	_mine_watch.clear()
	_mine_painted = 0


func _script_kind_for(n: Node) -> int:
	var s = n.get_script()
	if s == null:
		return 0
	var sid: int = s.get_instance_id()
	var cached = _script_kind.get(sid)
	if cached != null:
		return int(cached)
	var path := String(s.resource_path)
	var kind := 0
	if path.ends_with(NVG_SCRIPT_SUFFIX):
		kind = 1
	elif path.ends_with("Mine.gd"):
		kind = 2
	_script_kind[sid] = kind
	return kind

func _collect_meshes(node: Node, out: Array) -> void:
	# GeometryInstance3D rather than MeshInstance3D: some visuals are MultiMesh
	# or CSG. Shell rendering uses MeshInstance3D copies; sources stay clean.
	if node is GeometryInstance3D:
		out.append(node)
	for child in node.get_children():
		_collect_meshes(child, out)


func _update_mine(id: int, thermal_on: bool, ppos: Vector3) -> void:
	var e = _mines.get(id)
	if e == null:
		return
	if not is_instance_valid(e["node"]):
		_remove_mine(id)
		return
	# Mines read as scenery past the shared outline distance.
	var node = e["node"]
	var dist := ppos.distance_to(node.global_position)
	var show := thermal_on and set_mines and dist <= maxf(set_glow_distance, 1.0)
	_set_mine_painted(e, show)


func set_thermal_enabled(on: bool) -> void:
	var was_on := set_thermal
	set_thermal = on
	if was_on and not on:
		_clear_paint()
		_was_on = false
	_dirty = true
	_tick_cd = 0.0


# MCM snapshot in, settings out. Headless-safe: every setter here is a var
# write, and _apply_uniforms guards against the missing tree.
func apply_config(rec) -> void:
	set_nvg_noise = rec.nvg_noise
	set_nvg_white = rec.nvg_white
	set_world = rec.world
	set_glow_distance = rec.outline_distance
	set_mines = rec.thermal_mines
	set_mine_color(rec.color_mine)
	_dirty = true
	_tick_cd = 0.0


func set_palette_mode(mode: int) -> void:
	set_palette = posmod(mode, 4)
	_dirty = true
	_tick_cd = 0.0


func _exit_tree() -> void:
	_clear_mine_state()


func attach_palette_to_camera(cam: Camera3D) -> void:
	if cam == null or not is_instance_valid(cam):
		return
	if _render_fx == null:
		return
	Render.attach_palette_effect(cam, _render_fx)
	Render.apply_main_camera_mask(cam)

func get_render_fx():
	return _render_fx
