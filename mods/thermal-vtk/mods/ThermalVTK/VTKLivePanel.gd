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
	pc.offset_right = 360.0
	pc.offset_top = 40.0
	pc.offset_bottom = 220.0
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
	var b := Button.new()
	b.text = "Close"
	b.pressed.connect(close)
	box.add_child(b)
	visible = false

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
	_readout.text = "NVG %s | thermal %s\ngain %.2f | world %.2f\npalette %d" % [
		"on" if _nvg.nvg_active() else "off",
		"on" if on else "off",
		float(_nvg.get("_input_gain")),
		float(_nvg.get("set_world")),
		int(_nvg.get("set_palette_mode")),
	]
