extends CanvasLayer

const Dbg = preload("res://mods/ThermalVTK/VTKDebug.gd")

const READOUT_EVERY := 0.25

var _nvg: Node = null
var _owner: Node = null
var _readout: Label = null
var _open := false
var _readout_cd := 0.0
var _prior_mouse: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _was_paused := false
var _prior_modes := {}
var _sliders: Dictionary = {}

func setup(nvg: Node, owner: Node) -> void:
	_nvg = nvg
	_owner = owner
	name = "VTKLivePanel"
	layer = 20
	var pc := PanelContainer.new()
	pc.name = "Panel"
	pc.anchor_left = 0.0
	pc.anchor_right = 0.0
	pc.anchor_top = 0.0
	pc.anchor_bottom = 0.0
	pc.offset_left = 20.0
	pc.offset_right = 380.0
	pc.offset_top = 40.0
	pc.offset_bottom = 320.0
	add_child(pc)
	var box := VBoxContainer.new()
	box.name = "Column"
	pc.add_child(box)
	var title := Label.new()
	title.text = "ThermalVTK (F9)"
	box.add_child(title)
	_readout = Label.new()
	_readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_readout)
	_add_slider(box, "World brightness", 0.1, 4.0, 0.05, "set_world")
	_add_slider(box, "Palette brightness", 0.1, 1.5, 0.05, "set_palette_brightness")
	var b := Button.new()
	b.text = "Close"
	b.pressed.connect(close)
	box.add_child(b)
	visible = false

func _add_slider(box: VBoxContainer, label: String, min_v: float, max_v: float, step: float, field: String) -> void:
	var row := HBoxContainer.new()
	box.add_child(row)
	var l := Label.new()
	l.custom_minimum_size = Vector2(140, 0)
	l.text = label
	row.add_child(l)
	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.custom_minimum_size = Vector2(160, 0)
	row.add_child(sl)
	var v := Label.new()
	v.custom_minimum_size = Vector2(50, 0)
	row.add_child(v)
	_sliders[field] = {"slider": sl, "value": v}
	sl.value_changed.connect(func(val: float) -> void:
		_on_slider(field, val)
	)

func _on_slider(field: String, val: float) -> void:
	if _nvg == null or not is_instance_valid(_nvg):
		return
	_nvg.set(field, val)
	if field == "set_world":
		_nvg.refresh_daylight_now()
	else:
		_nvg._dirty = true
		_nvg._apply_uniforms()
	_sync_slider_labels()

func _sync_sliders_from_nvg() -> void:
	if _nvg == null or not is_instance_valid(_nvg):
		return
	for field in _sliders.keys():
		var s: HSlider = _sliders[field]["slider"]
		var val = _nvg.get(field)
		if val != null:
			s.set_value_no_signal(float(val))
	_sync_slider_labels()

func _sync_slider_labels() -> void:
	for field in _sliders.keys():
		var v: Label = _sliders[field]["value"]
		var s: HSlider = _sliders[field]["slider"]
		v.text = "%.2f" % float(s.value)

func is_open() -> bool:
	return _open

func open() -> void:
	if _open or _nvg == null or not is_instance_valid(_nvg):
		return
	_open = true
	_prior_mouse = Input.mouse_mode
	_was_paused = get_tree().paused
	Input.mouse_mode = Input.MOUSE_MODE_CONFINED
	get_tree().paused = true
	_force_always(self)
	_force_always(_nvg)
	if _owner != null and is_instance_valid(_owner):
		_force_always(_owner)
	_sync_sliders_from_nvg()
	visible = true
	_readout_cd = 0.0

func close() -> void:
	if not _open:
		return
	_open = false
	for n in _prior_modes.keys():
		if n != null and is_instance_valid(n):
			n.process_mode = _prior_modes[n]
	_prior_modes.clear()
	get_tree().paused = _was_paused
	Input.mouse_mode = _prior_mouse
	visible = false

func _force_always(n: Node) -> void:
	if n == null or not is_instance_valid(n):
		return
	if not _prior_modes.has(n):
		_prior_modes[n] = n.process_mode
	n.process_mode = Node.PROCESS_MODE_ALWAYS

func _process(delta: float) -> void:
	if not _open:
		return
	_readout_cd -= delta
	if _readout_cd > 0.0:
		return
	_readout_cd = READOUT_EVERY
	_refresh_readout()

func _refresh_readout() -> void:
	if _nvg == null or not is_instance_valid(_nvg):
		return
	var on: bool = bool(_nvg.get("set_thermal")) and bool(_nvg.nvg_active())
	_readout.text = "NVG %s | thermal %s\npalette %d | gain %.2f | pal %.2f" % [
		"on" if bool(_nvg.nvg_active()) else "off",
		"on" if on else "off",
		int(_nvg.get("set_palette")),
		float(_nvg.get("_input_gain")),
		float(_nvg.get("set_palette_brightness")),
	]
