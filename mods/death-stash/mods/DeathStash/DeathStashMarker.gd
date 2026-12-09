extends Node

const ICON_LIFT := 0.8
const MAX_DISTANCE := 300.0

var _enabled := true
var _layer: CanvasLayer = null
var _icon: Texture2D = null
var _targets: Dictionary = {}
var _markers: Dictionary = {}

func setup(_host: Node) -> void:
	_layer = CanvasLayer.new()
	_layer.name = "DeathStashMarkerLayer"
	_layer.layer = 63
	add_child(_layer)
	_icon = _make_icon()
	_layer.visible = _enabled

func set_enabled(v: bool) -> void:
	_enabled = v
	if _layer != null and is_instance_valid(_layer):
		_layer.visible = _enabled
	if not _enabled:
		_hide_all()

func set_targets(targets: Dictionary) -> void:
	_targets = targets.duplicate()

func _process(_delta: float) -> void:
	if not _enabled:
		return
	if _layer == null or not is_instance_valid(_layer):
		return
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam == null:
		_hide_all()
		_prune_missing()
		return
	var seen: Dictionary = {}
	for key in _targets.keys():
		var id := str(key)
		var node = _targets.get(key, null)
		if not (node is Node3D) or not is_instance_valid(node):
			_remove_marker(id)
			continue
		seen[id] = true
		var world_pos: Vector3 = (node as Node3D).global_position + Vector3.UP * ICON_LIFT
		var to_target: Vector3 = world_pos - cam.global_position
		var distance := to_target.length()
		var behind := cam.is_position_behind(world_pos)
		var marker := _ensure_marker(id)
		if behind or distance > MAX_DISTANCE:
			marker.visible = false
			continue
		var screen_pos := cam.unproject_position(world_pos)
		marker.visible = true
		marker.position = screen_pos - marker.size * 0.5
		var label := marker.get_node_or_null("Distance") as Label
		if label != null:
			label.text = "%dm" % int(round(distance))
	_prune_missing(seen)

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
	marker.custom_minimum_size = Vector2(32, 44)
	marker.size = Vector2(32, 44)
	var icon_rect := TextureRect.new()
	icon_rect.name = "Icon"
	icon_rect.texture = _icon
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_rect.set_anchors_preset(Control.PRESET_TOP_WIDE)
	icon_rect.offset_left = 0.0
	icon_rect.offset_top = 0.0
	icon_rect.offset_right = 0.0
	icon_rect.offset_bottom = 32.0
	marker.add_child(icon_rect)
	var label := Label.new()
	label.name = "Distance"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.offset_left = -16.0
	label.offset_top = 32.0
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

func _make_icon() -> Texture2D:
	var w := 32
	var h := 32
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var fill := Color(0.95, 0.25, 0.2, 0.95)
	var dark := Color(0.1, 0.02, 0.02, 0.0)
	# Skull dome
	for y in range(4, 20):
		for x in range(6, 26):
			var dx := float(x - 15.5)
			var dy := float(y - 12)
			if (dx * dx) / 90.0 + (dy * dy) / 70.0 <= 1.0:
				_set_px(img, x, y, fill)
	# Jaw
	for y in range(18, 27):
		for x in range(10, 22):
			var dx := absf(float(x) - 15.5)
			var limit := 5.5 - float(y - 18) * 0.25
			if dx <= limit:
				_set_px(img, x, y, fill)
	# Eye holes
	for y in range(10, 16):
		for x in range(10, 15):
			var dx := float(x - 12)
			var dy := float(y - 13)
			if dx * dx / 5.5 + dy * dy / 5.0 <= 1.0:
				_set_px(img, x, y, dark)
	for y in range(10, 16):
		for x in range(17, 22):
			var dx := float(x - 19)
			var dy := float(y - 13)
			if dx * dx / 5.5 + dy * dy / 5.0 <= 1.0:
				_set_px(img, x, y, dark)
	# Nose hole
	for y in range(16, 20):
		for x in range(14, 18):
			var dx := float(x - 15.5)
			var dy := float(y - 18)
			if dx * dx + dy * dy * 0.8 <= 2.2:
				_set_px(img, x, y, dark)
	# Teeth cuts
	for i in range(4):
		var tx := 12 + i * 2
		for y in range(22, 26):
			_set_px(img, tx, y, dark)
	return ImageTexture.create_from_image(img)

func _set_px(img: Image, x: int, y: int, color: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	img.set_pixel(x, y, color)
