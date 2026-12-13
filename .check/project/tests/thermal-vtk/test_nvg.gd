extends SceneTree

const NVG = preload("res://mods/ThermalVTK/VTKNVG.gd")
const S = preload("res://mods/ThermalVTK/VTKStates.gd")
const P = preload("res://mods/ThermalVTK/VTKPalettes.gd")
const Sh = preload("res://mods/ThermalVTK/VTKShaders.gd")
const NVG_SHADER_RES := "res://mods/ThermalVTK/VTKNVG.gdshader"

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
	t_dirty_batches_setters()
	t_overlay_palette_uniforms()
	t_esp_guard_setter()
	t_canvas_runtime_contract()
	t_mine_retry_is_bounded()
	t_off_upkeep_clears_dead_mines()
	t_mine_color_stored_and_applied()
	t_mine_material_stays_exact_after_palette()
	t_mine_highlight_uses_main_view_shells()
	t_mine_scope_material_switch()
	t_script_kind_cache()
	print("")
	if fails == 0:
		print("NVG tests passed")
		quit(0)
	else:
		print("NVG tests failed: ", fails)
		quit(1)

# The uniforms used to be pushed every 0.1 s whether anything changed or not.
# A setter only marks the material dirty; the next tick pushes once.
func t_dirty_batches_setters() -> void:
	var nvg = NVG.new()
	root.add_child(nvg)
	nvg.set_palette_mode(2)
	ck(nvg._dirty, "a setter marks the uniforms dirty")
	nvg._apply_uniforms()
	ck(not nvg._dirty, "a push clears the flag")
	nvg.set_thermal_enabled(true)
	ck(nvg._dirty, "thermal toggle marks dirty")
	nvg.free()

# Install the canvas material the way the runtime does: a ShaderMaterial on the
# ColorRect under the NVG "Overlay" child, then point VTKNVG at it. The real
# _ready wires the tree from the game; here the palette tests need only the
# uniform path.
func _install_overlay(nvg) -> ShaderMaterial:
	var host := Node.new()
	host.name = "FakeNvgRoot"
	var overlay := Node.new()
	overlay.name = "Overlay"
	var rect := ColorRect.new()
	rect.name = "OverlayRect"
	var mat := ShaderMaterial.new()
	mat.shader = load(NVG_SHADER_RES)
	rect.material = mat
	overlay.add_child(rect)
	host.add_child(overlay)
	nvg.add_child(host)
	nvg._nvg_root = host
	nvg._nvg_mat_node = rect
	nvg._installed = true
	return mat

func t_overlay_palette_uniforms() -> void:
	var nvg = NVG.new()
	root.add_child(nvg)
	var mat := _install_overlay(nvg)
	nvg.set_palette_mode(3)
	nvg._apply_uniforms()
	ck(mat.get_shader_parameter("paletteTint") == P.tint(3), "the selected palette tint reaches the canvas")
	ck(is_equal_approx(float(mat.get_shader_parameter("paletteOut")), 0.7), "the output factor reaches the canvas")
	ck(is_equal_approx(float(mat.get_shader_parameter("inputGain")), nvg._input_gain), "the input gain reaches the canvas")
	ck(is_equal_approx(float(mat.get_shader_parameter("inputKnee")), 1.0), "the night knee is a pass-through")
	ck(bool(mat.get_shader_parameter("espGuard")) == false, "the guard is off by default")
	nvg.free()

func t_esp_guard_setter() -> void:
	var nvg = NVG.new()
	root.add_child(nvg)
	var mat := _install_overlay(nvg)
	nvg._apply_uniforms()
	ck(not bool(mat.get_shader_parameter("espGuard")), "a fresh canvas keeps the guard off")
	nvg.set_esp_guard(true)
	ck(nvg._dirty, "the guard change marks the uniforms dirty")
	nvg._apply_uniforms()
	ck(bool(mat.get_shader_parameter("espGuard")), "the guard reaches the canvas")
	nvg.set_esp_guard(false)
	nvg._apply_uniforms()
	ck(not bool(mat.get_shader_parameter("espGuard")), "the guard clears again")
	nvg.free()

func t_canvas_runtime_contract() -> void:
	var src := FileAccess.get_file_as_string("res://mods/ThermalVTK/VTKNVG.gd")
	ck(not src.contains("VTKPaletteQuad"), "NVG owns no palette quad")
	ck(src.contains("paletteTint"), "NVG pushes the canvas palette tint")
	ck(not src.contains("apply_palette_strength"), "F8 palette mix is gone, so no live setter remains")
	ck(not src.contains("quad_gain"), "canvas input uses the target factor, not the quad gain")
	# Definition plus the one call in the scene-change branch. Unequipping the
	# helmet and toggling daylight in MCM must not re-seed the model: both used
	# to produce one bright frame before the next tick cut the heat again.
	ck(src.split("_reset_daylight()").size() == 3, "daylight resets only on map change, not on NVG unequip")
	ck(not src.contains("minePassthrough"), "no colour passthrough in the runtime owner")
	ck(not src.contains("hide()"), "mod never hides the vanilla ColorRect")

# A mine whose visual never appears used to be swept on every tick forever.
func t_mine_retry_is_bounded() -> void:
	var nvg = NVG.new()
	root.add_child(nvg)
	var mine := Node3D.new()
	root.add_child(mine)
	nvg._register_mine(mine)
	var id := mine.get_instance_id()
	ck(nvg._mine_watch.has(id), "a visual-less mine is parked")
	for i in NVG.MINE_RETRY_LIMIT:
		nvg._retry_mines()
	ck(not nvg._mine_watch.has(id), "the park is dropped after the retry limit")
	ck(not nvg._mines.has(id), "it never becomes a painted mine")
	nvg.free()
	mine.free()

func t_off_upkeep_clears_dead_mines() -> void:
	var nvg = NVG.new()
	root.add_child(nvg)
	var mine := Node3D.new()
	root.add_child(mine)
	nvg._mines[mine.get_instance_id()] = {"node": mine, "meshes": [], "painted": false}
	mine.free()
	nvg._off_frame_upkeep()
	ck(nvg._mines.is_empty(), "a freed mine is dropped while thermal is off")
	nvg._off_frame_upkeep()
	ck(nvg._mines.is_empty(), "the early return keeps the next pass cheap")
	nvg.free()

# Mine display colour is stored and applied to the shared mine display material.
func t_mine_color_stored_and_applied() -> void:
	var nvg = NVG.new()
	root.add_child(nvg)
	ck(nvg.mine_color() == S.DEFAULT_MINE, "a fresh NVG starts with the declared mine default")
	nvg.set_mine_color(Color(0.2, 0.4, 0.9))
	ck(nvg.mine_color() == Color(0.2, 0.4, 0.9), "mine colour is stored")
	var sm := nvg._mat_mine as StandardMaterial3D
	ck(sm != null and sm.albedo_color == Color(0.2, 0.4, 0.9), "mine display material uses mine colour")
	nvg.set_mine_color(Color(0.1, 0.8, 0.3))
	sm = nvg._mat_mine as StandardMaterial3D
	ck(nvg.mine_color() == Color(0.1, 0.8, 0.3), "mine colour updates")
	ck(sm != null and sm.albedo_color == Color(0.1, 0.8, 0.3), "mine display material follows colour updates")
	nvg.free()

# The canvas palettizes the whole finished frame, so a mine survives with its
# exact colour only through the alpha marker: both mine materials carry the same
# mark next_pass, whatever colour the player picked.
func t_mine_material_stays_exact_after_palette() -> void:
	var nvg = NVG.new()
	root.add_child(nvg)
	var sm := nvg._mat_mine as StandardMaterial3D
	ck(sm != null, "mine display material exists")
	ck(sm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA,
		"mine display material is drawn after the palette pass")
	ck(sm.albedo_color.a > 0.999, "transparent queue keeps the shell visually opaque")
	ck(not sm.get_flag(BaseMaterial3D.FLAG_DISABLE_DEPTH_TEST),
		"mine shell still obeys the depth test")
	ck(sm.render_priority == 20, "mine shell keeps its transparent pass priority")
	ck(sm.next_pass != null and (sm.next_pass as ShaderMaterial).shader == Sh.mark_los(),
		"plain mine marks its silhouette for the canvas")
	var scoped := nvg._mat_mine_scoped as ShaderMaterial
	ck(scoped != null and scoped.next_pass == sm.next_pass,
		"scoped mine shares the same marker")
	nvg.set_mine_color(Color(0.2, 0.4, 0.9))
	ck(sm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA,
		"a colour update keeps the shell in the transparent queue")
	ck(sm.albedo_color.a > 0.999, "a colour update keeps the shell opaque")
	ck(sm.render_priority == 20, "a colour update keeps the transparent pass priority")
	ck(sm.next_pass != null, "a colour update keeps the exact-colour marker")
	nvg.free()

# Mines are highlighted in the main view while thermal is on and NVG is worn;
# source meshes get a material overlay (no extra shell nodes).
func t_mine_highlight_uses_main_view_shells() -> void:
	var nvg = NVG.new()
	root.add_child(nvg)
	nvg.set_mine_color(Color(0.2, 0.4, 0.9))
	nvg.set_mines = true
	nvg.set_thermal = true
	var mine := Node3D.new()
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mine.add_child(mesh)
	root.add_child(mine)
	mine.global_position = Vector3(2.0, 0.0, 0.0)
	nvg._register_mine(mine)
	var id := mine.get_instance_id()
	ck(nvg._mines.has(id), "mine registered")
	var entry: Dictionary = nvg._mines.get(id, {})
	ck(not entry.has("shells"), "mine entry has no shell nodes")
	var child_count := mine.get_child_count()
	nvg._update_mine(id, true, Vector3.ZERO)
	ck(mesh.material_override == null, "in-range mine leaves source mesh without override")
	ck(mesh.material_overlay == nvg._mat_mine, "in-range mine paints source mesh with overlay material")
	ck(mine.get_child_count() == child_count, "in-range mine does not add extra nodes")
	nvg._update_mine(id, true, Vector3(1000.0, 0.0, 0.0))
	ck(mesh.material_overlay == null, "out-of-range mine clears overlay")
	nvg._update_mine(id, true, Vector3.ZERO)
	ck(mesh.material_overlay == nvg._mat_mine, "mine repaints overlay on re-entry")
	nvg.free()
	mine.free()

# Scoped non-PIP view swaps the already painted mine to a dedicated flat shader
# without losing priority or colour; PIP and normal view keep the plain shell.
func t_mine_scope_material_switch() -> void:
	var nvg = NVG.new()
	root.add_child(nvg)
	if not nvg.has_method("set_scope_view"):
		ck(false, "NVG exposes set_scope_view()")
		nvg.free()
		return
	nvg.set_mine_color(Color(0.2, 0.4, 0.9))
	nvg.set_mines = true
	nvg.set_thermal = true
	var mine := Node3D.new()
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mine.add_child(mesh)
	root.add_child(mine)
	mine.global_position = Vector3(2.0, 0.0, 0.0)
	nvg._register_mine(mine)
	var id := mine.get_instance_id()
	nvg._update_mine(id, true, Vector3.ZERO)
	var plain: Material = nvg.get("_current_mine_material")
	ck(plain == nvg._mat_mine, "fresh paint uses the plain mine material")
	ck(mesh.material_overlay == plain, "unscoped mine paints the plain material")
	nvg.call("set_scope_view", true, false)
	var scoped: Material = nvg.get("_current_mine_material")
	ck(scoped is ShaderMaterial, "scoped non-PIP mine uses a ShaderMaterial")
	ck(mesh.material_overlay == scoped, "scoped switch repaints the painted mine")
	var scoped_sm := scoped as ShaderMaterial
	if scoped_sm == null:
		ck(false, "scoped mine material carries exact-colour uniforms")
		nvg.call("set_scope_view", false, false)
		nvg.free()
		mine.free()
		return
	ck(scoped_sm.render_priority == 20, "scoped mine keeps the transparent pass priority")
	ck(scoped_sm.get_shader_parameter("mine_color") == Color(0.2, 0.4, 0.9, 1.0),
		"scoped mine carries the configured colour")
	nvg.set_mine_color(Color(0.1, 0.8, 0.3))
	ck(scoped_sm.get_shader_parameter("mine_color") == Color(0.1, 0.8, 0.3, 1.0),
		"a colour update reaches the scoped mine uniform")
	nvg.call("set_scope_view", true, true)
	ck(mesh.material_overlay == plain, "PIP on restores the plain mine overlay")
	nvg.call("set_scope_view", false, false)
	ck(mesh.material_overlay == plain, "leaving scope restores the plain mine overlay")
	nvg.free()
	mine.free()

# The script verdict is cached per script, not per node: the map load queues
# thousands of nodes from the same few scripts.
func t_script_kind_cache() -> void:
	var nvg = NVG.new()
	root.add_child(nvg)
	var script := GDScript.new()
	script.resource_path = "res://Scripts/NVG.gd"
	script.source_code = "extends Node\nfunc _ready(): pass"
	script.reload()
	var a := Node.new()
	var b := Node.new()
	a.set_script(script)
	b.set_script(script)
	ck(nvg._script_kind_for(a) == 1, "an NVG script reads as NVG")
	ck(nvg._script_kind_for(b) == 1, "the second node reuses the verdict")
	ck(nvg._script_kind_for(Node.new()) == 0, "a scriptless node reads as foreign")
	ck(nvg._script_kind.size() == 1, "only the resolved script is cached; a null script short-circuits")
	nvg.free()
	a.free()
	b.free()
