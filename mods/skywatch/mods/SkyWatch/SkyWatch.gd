extends Node
# SkyWatch: строка дня/погоды/времени под FPS в HUD.
# Без хуков: слушаем node_added и добавляем Label в /root/Map/Core/UI/HUD.

const LF = preload("res://mods/SkyWatch/LineFormat.gd")

const HUD_PATH := "/root/Map/Core/UI/HUD"
const SIMULATION := "/root/Simulation"
const INTERFACE := "/root/Map/Core/UI/Interface"

const POS_X := 33.0
const POS_Y := 80.0
const FONT_SIZE := 15

var _hud: Control = null
var _label: Label = null
var _last_sig := ""


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	_scan(get_tree().root)


func _physics_process(_delta: float) -> void:
	if Engine.get_physics_frames() % 100 == 0:
		_tick()


func _scan(node: Node) -> void:
	_on_node_added(node)
	for child in node.get_children():
		_scan(child)


func _on_node_added(node: Node) -> void:
	if String(node.get_path()) == HUD_PATH:
		_attach(node as Control)


func _attach(hud: Control) -> void:
	if hud == null or is_instance_valid(_label):
		return
	_hud = hud
	var src := _style_source(hud)
	_label = _make_text_label(src)
	_label.text = "Weather: Neutral  •  Day 1"
	_label.position = Vector2(POS_X, POS_Y)
	hud.add_child(_label)
	_apply_style(hud)


func _style_source(hud: Control) -> Label:
	if hud == null:
		return null
	var map_label := hud.get_node_or_null("Info/Map")
	if map_label is Label:
		return map_label as Label
	var fps := hud.get_node_or_null("Info/FPS")
	if fps != null:
		var frames = fps.get_node_or_null("Frames")
		for child in fps.get_children():
			if child is Label and child != frames:
				return child as Label
		if frames is Label:
			return frames as Label
	return null


func _make_text_label(src: Label) -> Label:
	var l: Label = null
	if src != null:
		l = src.duplicate() as Label
		for c in l.get_children():
			c.free()
	else:
		l = Label.new()
	l.text = ""
	l.visible = true
	l.position = Vector2.ZERO
	l.custom_minimum_size = Vector2.ZERO
	l.set_anchors_preset(Control.PRESET_TOP_LEFT)
	l.size_flags_horizontal = Control.SIZE_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.add_theme_constant_override("outline_size", 0)
	return l


# Стиль — от ванильной метки HUD/Info/Map (duplicate Map, как WeatherDurationHUD).
func _apply_style(hud: Control) -> void:
	var src := _style_source(hud)
	if src == null and hud != null and hud.theme != null and hud.theme.default_font != null:
		_label.add_theme_font_override("font", hud.theme.default_font)
		_label.add_theme_color_override("font_color", Color.WHITE)
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.add_theme_constant_override("outline_size", 0)


func _tick() -> void:
	if _label == null or not _label.is_visible_in_tree():
		return
	var sim := get_node_or_null(SIMULATION)
	var st: Dictionary = LF.sim_state(sim)
	if st.is_empty():
		return
	var iface := get_node_or_null(INTERFACE)
	var eq: Node = iface.get_node_or_null("Equipment") if iface != null else null
	var level := LF.watch_level_of(eq)
	var text := LF.format_line(str(st.get("weather", "Neutral")), bool(st.get("winter", false)), int(st.get("day", 1)), level, float(st.get("time", 0.0)), str(st.get("weekday", "")))
	if text == _last_sig:
		return
	_last_sig = text
	_label.text = text