extends Node
# SkyWatch: строка дня/погоды под ванильной FPS-строкой HUD.
# Подход без хуков: слушаем добавление узлов и прикрепляем свой HBox
# в корень HUD — гашение при HUD.hide() наследуется автоматически.

const LF = preload("res://mods/SkyWatch/LineFormat.gd")

const HUD_PATH := "/root/Map/Core/UI/HUD"
const SIMULATION := "/root/Simulation"
const INTERFACE := "/root/Map/Core/UI/Interface"
const ICON_DIR := "res://mods/SkyWatch/icons/"

const POS_X := 33.0
const POS_Y := 80.0
const FONT_SIZE := 15

var _hud: Control = null
var _hbox: HBoxContainer = null
var _prefix_label: Label = null
var _weather_icon: TextureRect = null
var _middle_label: Label = null
var _clock_icon: TextureRect = null
var _time_label: Label = null
var _fps_size := 17           # фактический размер шрифта ванильного FPS
var _icons: Dictionary = {}   # key -> Texture2D (или null, если файла нет)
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
	if hud == null or is_instance_valid(_hbox):
		return
	_hud = hud
	var src := _style_source(hud)
	_prefix_label = _make_text_label(src)
	_prefix_label.text = "Weather: "
	_weather_icon = TextureRect.new()
	_weather_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_weather_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_middle_label = _make_text_label(src)
	_middle_label.text = " Day: 1"
	_clock_icon = TextureRect.new()
	_clock_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_clock_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_clock_icon.visible = false
	_time_label = _make_text_label(src)
	_time_label.text = ""
	_hbox = HBoxContainer.new()
	_hbox.add_theme_constant_override("separation", 0)
	_hbox.add_child(_prefix_label)
	_hbox.add_child(_weather_icon)
	_hbox.add_child(_middle_label)
	_hbox.add_child(_clock_icon)
	_hbox.add_child(_time_label)
	_hbox.position = Vector2(POS_X, POS_Y)
	hud.add_child(_hbox)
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
	# Обводку убираем: дублируем стиль MAP как есть, без лишнего контура.
	l.add_theme_constant_override("outline_size", 0)
	return l


# Стиль — от ванильной метки HUD/Info/Map (как WeatherDurationHUD: duplicate Map).
func _apply_style(hud: Control) -> void:
	if hud != null and hud.theme != null and hud.theme.default_font != null and _style_source(hud) == null:
		for label in _labels():
			label.add_theme_font_override("font", hud.theme.default_font)
			label.add_theme_color_override("font_color", Color.WHITE)
	for label in _labels():
		label.add_theme_font_size_override("font_size", FONT_SIZE)
	_weather_icon.custom_minimum_size = Vector2(FONT_SIZE, FONT_SIZE)
	_clock_icon.custom_minimum_size = Vector2(FONT_SIZE, FONT_SIZE)


func _labels() -> Array:
	return [_prefix_label, _middle_label, _time_label]


func _tick() -> void:
	if _hbox == null or not _hbox.is_visible_in_tree():
		return
	var sim := get_node_or_null(SIMULATION)
	var st: Dictionary = LF.sim_state(sim)
	if st.is_empty():
		return
	var iface := get_node_or_null(INTERFACE)
	var eq: Node = iface.get_node_or_null("Equipment") if iface != null else null
	var level := LF.watch_level_of(eq)
	var weekday := str(st.get("weekday", ""))
	var day := int(st.get("day", 1))
	var time := float(st.get("time", 0.0))
	var weather := str(st.get("weather", "Neutral"))
	var winter := bool(st.get("winter", false))
	var middle := LF.middle_text(weekday, day, level >= 2)
	var clock_key := LF.clock_icon_key(level)
	var ttext := LF.time_tail(level, time)
	var sig := "%s|%s|%s|%s|%s" % [str(day), weather, middle, clock_key, ttext]
	if sig == _last_sig:
		return
	_last_sig = sig
	_render(LF.icon_key(weather, winter), middle, clock_key, ttext)


func _render(weather_key: String, middle: String, clock_key: String, time_text: String) -> void:
	if not is_instance_valid(_middle_label):
		return
	_middle_label.text = middle
	_time_label.text = time_text
	_set_weather_icon(weather_key)
	_set_clock_icon(clock_key)


func _set_weather_icon(key: String) -> void:
	var tex := _icon(key)
	if tex == null and key != "Neutral":
		tex = _icon("Neutral")
	if tex != null:
		_weather_icon.texture = tex


func _set_clock_icon(key: String) -> void:
	if key == "":
		_clock_icon.visible = false
		_clock_icon.texture = null
		return
	var tex := _icon(key)
	_clock_icon.texture = tex
	_clock_icon.visible = tex != null


# Иконка лениво и один раз. Godot 4 не имеет ресурс-лоадера для сырого PNG
# (load() вернёт "No loader found"), а мод монтируется в res:// как пак без
# импорта — поэтому читаем байты через Image.load и собираем ImageTexture
# сами (тот же приём, что у VTKSurface.png_texture). В стенде .png нет:
# FileAccess.file_exists ложен, и мы возвращаем молча null.
func _icon(key: String) -> Texture2D:
	if _icons.has(key):
		return _icons[key]
	var path := ICON_DIR + key + ".png"
	var tex: Texture2D = null
	if FileAccess.file_exists(path):
		var img := Image.new()
		if img.load(path) == OK:
			tex = ImageTexture.create_from_image(img)
	_icons[key] = tex
	return tex
