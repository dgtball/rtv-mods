extends Node

const ICON_LIFT := 0.8

var _enabled := true
var _max_distance := 120.0
var _layer: CanvasLayer = null
var _targets: Dictionary = {}
var _markers: Dictionary = {}

func setup(_host: Node) -> void:
	_layer = CanvasLayer.new()
	_layer.name = "DeathStashMarkerLayer"
	_layer.layer = 63
	add_child(_layer)
	_layer.visible = _enabled

func set_enabled(v: bool) -> void:
	_enabled = v
	if _layer != null and is_instance_valid(_layer):
		_layer.visible = _enabled
	if not _enabled:
		_hide_all()

func set_max_distance(v: float) -> void:
	_max_distance = maxf(10.0, v)

func set_targets(targets: Dictionary) -> void:
	_targets = targets.duplicate()

func _process(_delta: float) -> void:
	if not _enabled:
		return
	if _layer == null or not is_instance_valid(_layer):
		return
	if _is_ui_blocking():
		_hide_all()
		return
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam == null:
		_hide_all()
		_prune_missing()
		return
	var seen: Dictionary = {}
	for key in _targets.keys():
		var id := str(key)
		var entry = _targets.get(key, null)
		var node = _entry_node(entry)
		var day := _entry_day(entry)
		if not (node is Node3D) or not is_instance_valid(node) or not (node as Node3D).is_inside_tree():
			_remove_marker(id)
			continue
		seen[id] = true
		var world_pos: Vector3 = (node as Node3D).global_position + Vector3.UP * ICON_LIFT
		var to_target: Vector3 = world_pos - cam.global_position
		var distance := to_target.length()
		var behind := cam.is_position_behind(world_pos)
		var marker := _ensure_marker(id)
		_set_marker_day(marker, day)
		if behind or distance > _max_distance:
			marker.visible = false
			continue
		var screen_pos := cam.unproject_position(world_pos)
		marker.visible = true
		marker.position = screen_pos - marker.size * 0.5
		var label := marker.get_node_or_null("Distance") as Label
		if label != null:
			label.text = "%dm" % int(round(distance))
	_prune_missing(seen)

func _entry_node(entry):
	if entry is Node3D:
		return entry
	if typeof(entry) == TYPE_DICTIONARY:
		return (entry as Dictionary).get("node", null)
	return null

func _entry_day(entry) -> int:
	if typeof(entry) == TYPE_DICTIONARY:
		return maxi(0, int((entry as Dictionary).get("day", 0)))
	return 0

func _is_ui_blocking() -> bool:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return false
	var ui = tree.root.get_node_or_null("Map/Core/UI")
	if ui == null:
		return false
	var iface = ui.get_node_or_null("Interface")
	if iface is CanvasItem and (iface as CanvasItem).visible:
		return true
	var settings = ui.get_node_or_null("Settings")
	if settings is CanvasItem and (settings as CanvasItem).visible:
		return true
	return false

func _prune_missing(seen: Dictionary = {}) -> void:
	var to_remove: Array = []
	for key in _markers.keys():
		var id := str(key)
		if not seen.has(id):
			to_remove.append(id)
	for id in to_remove:
		_remove_marker(str(id))

func _ensure_marker(id: String) -> Control:
	if _markers.has(id):
		var existing = _markers[id]
		if existing is Control and is_instance_valid(existing):
			return existing
		_markers.erase(id)
	var marker := Control.new()
	marker.name = "Marker_" + id
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker.custom_minimum_size = Vector2(56, 44)
	marker.size = Vector2(56, 44)
	var day_label := Label.new()
	day_label.name = "Day"
	day_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	day_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	day_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	day_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	day_label.offset_left = 0.0
	day_label.offset_top = 0.0
	day_label.offset_right = 0.0
	day_label.offset_bottom = 30.0
	day_label.add_theme_font_size_override("font_size", 16)
	day_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.82, 0.98))
	day_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	day_label.add_theme_constant_override("outline_size", 3)
	day_label.text = "?"
	marker.add_child(day_label)
	var label := Label.new()
	label.name = "Distance"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.offset_left = -16.0
	label.offset_top = 30.0
	label.offset_right = 16.0
	label.offset_bottom = 0.0
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.85, 0.95))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 2)
	marker.add_child(label)
	_layer.add_child(marker)
	_markers[id] = marker
	return marker

func _set_marker_day(marker: Control, day: int) -> void:
	if marker == null or not is_instance_valid(marker):
		return
	var label := marker.get_node_or_null("Day") as Label
	if label == null:
		return
	label.text = "Day " + str(day) if day > 0 else "?"

func _remove_marker(id: String) -> void:
	if not _markers.has(id):
		return
	var marker = _markers[id]
	_markers.erase(id)
	if marker is Node and is_instance_valid(marker):
		marker.queue_free()

func _hide_all() -> void:
	for key in _markers.keys():
		var marker = _markers[key]
		if marker is CanvasItem and is_instance_valid(marker):
			marker.visible = false