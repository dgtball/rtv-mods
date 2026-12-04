extends RefCounted
# Owns ESP contour rendering per NPC on a dedicated ESP visual layer.
# Instead of material_overlay on source meshes (which gets palettized by the
# world palette pass), it creates duplicate MeshInstance3D nodes on the ESP
# layer with the ESP ShaderMaterial as material_override. Duplicates are marked
# NO_CONTOUR_META so collection skips them. Skinned meshes share the same
# skeleton NodePath (sibling duplicate) so animation follows.

const Shaders = preload("res://mods/ThermalVTK/VTKShaders.gd")
const Dbg = preload("res://mods/ThermalVTK/VTKDebug.gd")
const Render = preload("res://mods/ThermalVTK/VTKRender.gd")

const NO_CONTOUR_META := "vtk_no_contour"
const DEPTH_SHADER = preload("res://mods/ThermalVTK/VTKEspDepth.gdshader")

var _items: Dictionary = {}
var _clear_pool: Array = []
var _depth_mat: ShaderMaterial = null

func _depth_material() -> ShaderMaterial:
	if _depth_mat == null:
		_depth_mat = ShaderMaterial.new()
		_depth_mat.shader = DEPTH_SHADER
	return _depth_mat

func has(id: int) -> bool:
	return _items.has(id)

func mesh_count(id: int) -> int:
	var entry: Dictionary = _items.get(id, {})
	if entry.is_empty():
		return -1
	var meshes = entry.get("meshes", [])
	return meshes.size() if meshes is Array else -1

func recollect_info(id: int) -> String:
	var entry: Dictionary = _items.get(id, {})
	if entry.is_empty():
		return ""
	return str(entry.get("last_recollect", ""))

func material_info(id: int) -> Dictionary:
	var entry: Dictionary = _items.get(id, {})
	if entry.is_empty():
		return {}
	var body := entry.get("mat") as ShaderMaterial
	if body == null:
		return {}
	var info := {
		"has_ring": entry.get("ring") != null,
		"meshes": mesh_count(id),
		"mat_gen": int(entry.get("mat_gen", 0)),
		"body_grow": float(body.get_shader_parameter("grow")),
		"body_alpha": float(body.get_shader_parameter("alpha")),
		"brightness": float(body.get_shader_parameter("brightness")),
		"cool": float(body.get_shader_parameter("cool")),
		"body_shader": _shader_file(body),
	}
	var col: Variant = body.get_shader_parameter("outline_color")
	info["color"] = col if col is Color else Color.BLACK
	var ok := 0
	var lost := 0
	var other := 0
	var dups: Dictionary = entry.get("dups", {})
	var meshes = entry.get("meshes", [])
	if meshes is Array:
		for m in meshes:
			var gi := m as GeometryInstance3D
			if gi == null or not is_instance_valid(gi):
				continue
			var dup = dups.get(gi.get_instance_id(), null)
			if dup == null or not is_instance_valid(dup):
				lost += 1
			elif (dup as GeometryInstance3D).material_override == body:
				ok += 1
			else:
				other += 1
	info["overlay_ok"] = ok
	info["overlay_lost"] = lost
	info["overlay_other"] = other
	var ring := entry.get("ring") as ShaderMaterial
	if ring != null:
		info["ring_grow"] = float(ring.get_shader_parameter("grow"))
		info["ring_alpha"] = float(ring.get_shader_parameter("alpha"))
		info["rim"] = float(ring.get_shader_parameter("rim_power"))
		info["ring_shader"] = _shader_file(ring)
	return info

func _shader_file(m: ShaderMaterial) -> String:
	if m == null or m.shader == null:
		return ""
	return m.shader.resource_path.get_file()

func _collect(node: Node, out: Array) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.has_meta(NO_CONTOUR_META):
		return
	if node is GeometryInstance3D and is_instance_valid(node):
		out.append(node)
	for c in node.get_children():
		_collect(c, out)

func _child_count(node: Node) -> int:
	var n: int = 0
	if node == null or not is_instance_valid(node):
		return 0
	for c in node.get_children():
		if not c.has_meta(NO_CONTOUR_META):
			n += 1
	return n

func _same_meshes(old: Array, fresh: Array) -> bool:
	if old.size() != fresh.size():
		return false
	for i in old.size():
		if old[i] != fresh[i]:
			return false
	return true

func _valid_meshes(meshes: Array) -> Array:
	var out: Array = []
	for m in meshes:
		if m == null or not is_instance_valid(m):
			continue
		var gi := m as GeometryInstance3D
		if gi != null:
			out.append(gi)
	return out

func _material_for(xray: bool, depth_bypass: bool) -> Material:
	var body_mat := ShaderMaterial.new()
	if depth_bypass:
		body_mat.shader = Shaders.body_scoped()
	elif xray:
		body_mat.shader = Shaders.body_xray()
	else:
		body_mat.shader = Shaders.body_los()
	body_mat.render_priority = 20
	var ring_mat := ShaderMaterial.new()
	if depth_bypass:
		ring_mat.shader = Shaders.ring_scoped()
	elif xray:
		ring_mat.shader = Shaders.ring_xray()
	else:
		ring_mat.shader = Shaders.ring_los()
	ring_mat.render_priority = 21
	body_mat.next_pass = ring_mat
	return body_mat

func _ring_of(mat: Material) -> ShaderMaterial:
	var body := mat as ShaderMaterial
	if body == null:
		return null
	return body.next_pass as ShaderMaterial

func _set_material(entry: Dictionary, mat: Material) -> void:
	entry["mat"] = mat
	entry["ring"] = _ring_of(mat)
	entry["mat_gen"] = int(entry.get("mat_gen", 0)) + 1
	entry["p_color"] = null
	entry["p_brightness"] = null
	entry["p_alpha"] = null
	entry["p_ring_alpha"] = null
	entry["p_grow"] = null
	entry["p_band"] = null
	entry["p_cool"] = null
	entry["p_rim"] = null
	_sync_dups(entry)

func _dup_for_source(entry: Dictionary, src: GeometryInstance3D, dups_key: String, name_prefix: String, layer_mask: int):
	var dups: Dictionary = entry.get(dups_key, {})
	var key := src.get_instance_id()
	var dup = dups.get(key, null)
	if dup != null and is_instance_valid(dup):
		return dup
	if not (src is MeshInstance3D):
		return null
	var sm := src as MeshInstance3D
	var dm := MeshInstance3D.new()
	dm.name = name_prefix + str(key)
	dm.set_meta(NO_CONTOUR_META, true)
	dm.mesh = sm.mesh
	dm.skin = sm.skin
	dm.skeleton = sm.skeleton
	dm.transform = sm.transform
	dm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dm.layers = layer_mask
	dm.visible = sm.visible
	var parent := sm.get_parent()
	if parent != null and is_instance_valid(parent):
		parent.add_child(dm)
	else:
		return null
	dups[key] = dm
	entry[dups_key] = dups
	return dm

func _sync_dups(entry: Dictionary) -> void:
	var meshes: Array = _valid_meshes(entry.get("meshes", []))
	var dups: Dictionary = entry.get("dups", {})
	var depth_dups: Dictionary = entry.get("depth_dups", {})
	var keep: Dictionary = {}
	var mat: Material = entry.get("mat")
	var dmat: Material = _depth_material()
	for m in meshes:
		var gi := m as GeometryInstance3D
		if gi == null or not is_instance_valid(gi):
			continue
		# Source overlay must stay untouched in separated mode.
		if gi.material_overlay != null and gi.material_overlay == mat:
			gi.material_overlay = null
		var src_mesh := gi as MeshInstance3D
		var dup = _dup_for_source(entry, gi, "dups", "VTKESP_", Render.ESP_LAYER_MASK)
		if dup != null and is_instance_valid(dup):
			var dm := dup as MeshInstance3D
			dm.mesh = src_mesh.mesh
			dm.skin = src_mesh.skin
			dm.skeleton = src_mesh.skeleton
			dm.transform = src_mesh.transform
			dm.visible = src_mesh.visible
			dm.layers = Render.ESP_LAYER_MASK
			dm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			dm.material_override = mat
		var ddup = _dup_for_source(entry, gi, "depth_dups", "VTKESPD_", Render.ESP_DEPTH_LAYER_MASK)
		if ddup != null and is_instance_valid(ddup):
			var ddm := ddup as MeshInstance3D
			ddm.mesh = src_mesh.mesh
			ddm.skin = src_mesh.skin
			ddm.skeleton = src_mesh.skeleton
			ddm.transform = src_mesh.transform
			ddm.visible = src_mesh.visible
			ddm.layers = Render.ESP_DEPTH_LAYER_MASK
			ddm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ddm.material_override = dmat
		keep[gi.get_instance_id()] = true
	# remove stale duplicates
	for key in dups.keys():
		if keep.has(key):
			continue
		var d = dups[key]
		if d != null and is_instance_valid(d):
			var dn := d as Node
			dn.material_override = null
			if dn.get_parent() != null:
				dn.get_parent().remove_child(dn)
			dn.free()
		dups.erase(key)
	for key in depth_dups.keys():
		if keep.has(key):
			continue
		var d2 = depth_dups[key]
		if d2 != null and is_instance_valid(d2):
			var dn2 := d2 as Node
			dn2.material_override = null
			if dn2.get_parent() != null:
				dn2.get_parent().remove_child(dn2)
			dn2.free()
		depth_dups.erase(key)
	entry["dups"] = dups
	entry["depth_dups"] = depth_dups

func apply(id: int, node: Node, opts: Dictionary) -> void:
	var meshes: Array = []
	_collect(node, meshes)
	var xray: bool = bool(opts.get("xray", false))
	var bypass: bool = bool(opts.get("depth_bypass", false))
	var mat: Material = _material_for(xray, bypass)
	var prev: Dictionary = _items.get(id, {})
	_items[id] = {
		"node": node,
		"meshes": meshes,
		"dups": prev.get("dups", {}),
		"depth_dups": prev.get("depth_dups", {}),
		"mat": mat,
		"ring": _ring_of(mat),
		"mat_gen": int(prev.get("mat_gen", 0)) + 1,
		"xray": xray,
		"depth_bypass": bypass,
		"child_count": _child_count(node),
		"last_recollect": "",
		"p_color": null,
		"p_brightness": null,
		"p_alpha": null,
		"p_ring_alpha": null,
		"p_grow": null,
		"p_band": null,
		"p_cool": null,
		"p_rim": null,
	}
	if Dbg.enabled:
		Dbg.log("ESP_OUTLINE", "apply id=%d meshes=%d children=%d" % [id, meshes.size(), _child_count(node)])
	_sync_dups(_items[id])
	refresh(id, opts)

func refresh(id: int, opts: Dictionary) -> void:
	if not _items.has(id):
		return
	var entry: Dictionary = _items[id]
	if entry == null:
		return
	var node: Node = entry.get("node")
	var fresh: Array = []
	if node != null and is_instance_valid(node):
		_collect(node, fresh)
		var stored: Array = _valid_meshes(entry.get("meshes", []))
		var fresh_count := _child_count(node)
		var changed := int(entry.get("child_count", -1)) != fresh_count or not _same_meshes(stored, fresh)
		if changed:
			_recollect(id, entry, fresh, fresh_count)
	if not _items.has(id):
		return
	entry = _items.get(id)
	if entry == null:
		return
	var xray: bool = bool(opts.get("xray", false))
	var bypass: bool = bool(opts.get("depth_bypass", false))
	if bool(entry.get("xray", false)) != xray or bool(entry.get("depth_bypass", false)) != bypass:
		entry["xray"] = xray
		entry["depth_bypass"] = bypass
		_set_material(entry, _material_for(xray, bypass))
		entry = _items.get(id, entry)
	var display: Color = opts.get("color", Color(1.0, 0.0, 0.0, 1.0))
	var brightness: float = float(opts.get("brightness", 1.0))
	var fill_alpha: float = clampf(float(opts.get("fill_alpha", opts.get("alpha", 0.4))), 0.0, 1.0)
	var grow: float = float(opts.get("grow", 0.006))
	var band: float = maxf(float(opts.get("band", 0.0)), 0.0)
	var cool: float = float(opts.get("cool", 0.0))
	var rim: float = float(opts.get("rim", 2.0))
	var body_mat: ShaderMaterial = entry.get("mat") as ShaderMaterial
	var ring_mat: ShaderMaterial = entry.get("ring") as ShaderMaterial
	if body_mat == null:
		return
	var p_color = entry.get("p_color")
	if p_color == null or p_color != display:
		body_mat.set_shader_parameter("outline_color", display)
		if ring_mat != null:
			ring_mat.set_shader_parameter("outline_color", display)
		entry["p_color"] = display
	var p_brightness = entry.get("p_brightness")
	if p_brightness == null or not is_equal_approx(float(p_brightness), brightness):
		body_mat.set_shader_parameter("brightness", brightness)
		if ring_mat != null:
			ring_mat.set_shader_parameter("brightness", brightness)
		entry["p_brightness"] = brightness
	var p_grow = entry.get("p_grow")
	var p_band = entry.get("p_band")
	if p_grow == null or not is_equal_approx(float(p_grow), grow) or p_band == null or not is_equal_approx(float(p_band), band):
		body_mat.set_shader_parameter("grow", grow)
		if ring_mat != null:
			ring_mat.set_shader_parameter("grow", grow + band)
		entry["p_grow"] = grow
		entry["p_band"] = band
	var p_cool = entry.get("p_cool")
	if p_cool == null or not is_equal_approx(float(p_cool), cool):
		body_mat.set_shader_parameter("cool", cool)
		if ring_mat != null:
			ring_mat.set_shader_parameter("cool", cool)
		entry["p_cool"] = cool
	var p_rim = entry.get("p_rim")
	if p_rim == null or not is_equal_approx(float(p_rim), rim):
		body_mat.set_shader_parameter("rim_power", rim)
		if ring_mat != null:
			ring_mat.set_shader_parameter("rim_power", rim)
		entry["p_rim"] = rim
	var body_alpha: float = fill_alpha
	var ring_alpha: float = fill_alpha
	var p_alpha = entry.get("p_alpha")
	if p_alpha == null or not is_equal_approx(float(p_alpha), body_alpha):
		body_mat.set_shader_parameter("alpha", body_alpha)
		entry["p_alpha"] = body_alpha
	if ring_mat != null:
		var p_ring_alpha = entry.get("p_ring_alpha")
		if p_ring_alpha == null or not is_equal_approx(float(p_ring_alpha), ring_alpha):
			ring_mat.set_shader_parameter("alpha", ring_alpha)
			entry["p_ring_alpha"] = ring_alpha
	_sync_dups(entry)

func _recollect(id: int, entry: Dictionary, fresh: Array = [], fresh_count: int = -1) -> void:
	var node: Node = entry.get("node")
	if node == null or not is_instance_valid(node):
		return
	var old_meshes: Array = _valid_meshes(entry.get("meshes", []))
	if fresh.is_empty() and fresh_count < 0:
		_collect(node, fresh)
		fresh_count = _child_count(node)
	elif fresh_count < 0:
		fresh_count = _child_count(node)
	var old_children: int = int(entry.get("child_count", -1))
	entry["child_count"] = fresh_count
	if _same_meshes(old_meshes, fresh):
		entry["meshes"] = fresh
		_sync_dups(entry)
		return
	entry["last_recollect"] = "%d->%d" % [old_meshes.size(), fresh.size()]
	if Dbg.enabled:
		var nname := "?"
		if is_instance_valid(node):
			nname = str((node as Node).name)
		Dbg.log("ESP_OUTLINE", "recollect id=%d name=%s meshes=%d->%d children=%d->%d" % [
			id, nname, old_meshes.size(), fresh.size(), old_children, fresh_count
		])
	entry["meshes"] = fresh
	_sync_dups(entry)

func clear(id: int) -> void:
	var entry: Dictionary = _items.get(id)
	if entry == null:
		return
	for k in ["dups", "depth_dups"]:
		var dups: Dictionary = entry.get(k, {})
		for key in dups.keys():
			var d = dups[key]
			if d != null and is_instance_valid(d):
				var dn := d as Node
				if dn.get_parent() != null:
					dn.get_parent().remove_child(dn)
				dn.free()
	_items.erase(id)

func clear_all() -> void:
	clear_not_in({})

func clear_not_in(keep: Dictionary) -> void:
	_clear_pool.clear()
	for id in _items:
		if not keep.has(id):
			_clear_pool.append(id)
	for id in _clear_pool:
		clear(id)
