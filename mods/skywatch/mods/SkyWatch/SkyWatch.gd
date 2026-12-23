extends Node
# SkyWatch: строка дня/погоды под ванильной FPS-строкой HUD.
# Подход без хуков: слушаем добавление узлов и прикрепляем свой HBox
# в корень HUD — гашение при HUD.hide() наследуется автоматически.

const LF = preload("res://mods/SkyWatch/LineFormat.gd")

const HUD_PATH := "/root/Map/Core/UI/HUD"
const SIMULATION := "/root/Simulation"
const INTERFACE := "/root/Map/Core/UI/Interface"
const ICON_DIR := "res://mods/SkyWatch/icons/"

# Дефолты (переопределяются MCM в Task 5): положение и размер шрифта.
var _enabled := true
var _pos_x := 25.0
var _pos_y := -1.0            # -1 = авто: под ванильным FPS
var _font_size := -1          # -1 = размер шрифта ванильного FPS

var _hud: Control = null
var _hbox: HBoxContainer = null
var _day_label: Label = null
var _icon_rect: TextureRect = null
var _tail_label: Label = null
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
	_day_label = Label.new()
	_day_label.text = "Day 1 - "
	_icon_rect = TextureRect.new()
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_tail_label = Label.new()
	_tail_label.text = ""
	_hbox = HBoxContainer.new()
	_hbox.add_theme_constant_override("separation", 0)
	_hbox.add_child(_day_label)
	_hbox.add_child(_icon_rect)
	_hbox.add_child(_tail_label)
	_hbox.position = Vector2(_pos_x, _default_y(hud))
	hud.add_child(_hbox)
	_fps_style(hud)
	_apply_position()
	_apply_font_size()


func _default_y(hud: Control) -> float:
	var fps := hud.get_node_or_null("Info/FPS")
	if fps is Control:
		return fps.position.y + fps.size.y + 2.0
	return 45.0


func _apply_position() -> void:
	if not is_instance_valid(_hbox):
		return
	var y := _pos_y
	if y < 0.0:
		y = _default_y(_hud)
	_hbox.position = Vector2(_pos_x, y)


# Шрифт, размер и цвет — от ванильного Label FPS (Lora): строка должна
# выглядеть как продолжение HUD, а не как отдельный элемент.
func _fps_style(hud: Control) -> void:
	var font: Font = null
	var size := 17
	var color := Color.WHITE
	var frames := hud.get_node_or_null("Info/FPS/Frames")
	if frames is Label:
		var l := frames as Label
		if l.get_theme_font("font") != null:
			font = l.get_theme_font("font")
		size = l.get_theme_font_size("font_size")
		color = l.get_theme_color("font_color")
	elif hud.theme != null and hud.theme.default_font != null:
		font = hud.theme.default_font
	for label: Label in [_day_label, _tail_label]:
		if font != null:
			label.add_theme_font_override("font", font)
		label.add_theme_color_override("font_color", color)
	_fps_size = size
	if _font_size < 0:
		for label: Label in [_day_label, _tail_label]:
			label.add_theme_font_size_override("font_size", size)
	_icon_rect.custom_minimum_size = Vector2(size, size)


func _apply_font_size() -> void:
	if not is_instance_valid(_day_label):
		return
	var size := _font_size if _font_size >= 0 else _fps_size
	for label: Label in [_day_label, _tail_label]:
		label.add_theme_font_size_override("font_size", size)
	_icon_rect.custom_minimum_size = Vector2(size, size)


func _tick() -> void:
	if _hbox == null or not _hbox.is_visible_in_tree() or not _enabled:
		return
	var sim := get_node_or_null(SIMULATION)
	var st: Dictionary = LF.sim_state(sim)
	if st.is_empty():
		return
	var iface := get_node_or_null(INTERFACE)
	var eq: Node = iface.get_node_or_null("Equipment") if iface != null else null
	var level := LF.watch_level_of(eq)
	var tail_text := LF.tail(level, float(st.get("time", 0.0)), str(st.get("weekday", "")))
	var sig := "%s|%s|%s|%s" % [str(st.get("day", 1)), str(st.get("weather", "Neutral")), str(level), tail_text]
	if sig == _last_sig:
		return
	_last_sig = sig
	_render(LF.day_text(int(st.get("day", 1))), LF.icon_key(str(st.get("weather", "Neutral")), bool(st.get("winter", false))), tail_text)


func _render(day_text: String, icon_key: String, tail_text: String) -> void:
	if not is_instance_valid(_day_label):
		return
	_day_label.text = day_text
	_tail_label.text = tail_text
	_set_icon(icon_key)


func _set_icon(key: String) -> void:
	var tex := _icon(key)
	if tex == null and key != "Neutral":
		tex = _icon("Neutral")
	if tex != null:
		_icon_rect.texture = tex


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
