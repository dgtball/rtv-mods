extends Node
# SkyWatch: строка дня/погоды под ванильной FPS-строкой HUD.
# Подход без хуков: слушаем добавление узлов и прикрепляем свой HBox
# в корень HUD — гашение при HUD.hide() наследуется автоматически.

const LF = preload("res://mods/SkyWatch/LineFormat.gd")

const HUD_PATH := "/root/Map/Core/UI/HUD"
const SIMULATION := "/root/Simulation"
const INTERFACE := "/root/Map/Core/UI/Interface"
const ICON_DIR := "res://mods/SkyWatch/icons/"
const MCM_HELPERS := "res://ModConfigurationMenu/Scripts/Doink Oink/MCM_Helpers.tres"
const MCM_DIR := "user://MCM/skywatch"

# Дефолты (переопределяются MCM в Task 5): положение и размер шрифта.
var _enabled := true
var _pos_x := 33.0
var _pos_y := 80.0
var _font_size := 15          # -1 = размер шрифта ванильного FPS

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
var _live_cfg: ConfigFile = null


static func mcm_val(cfg: ConfigFile, section: String, key: String, fallback: Variant) -> Variant:
	if not cfg.has_section_key(section, key):
		return fallback
	var raw = cfg.get_value(section, key, fallback)
	if raw is Dictionary and raw.has("value"):
		return raw["value"]
	return raw


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	_scan(get_tree().root)
	mcm_register()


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
	_prefix_label = Label.new()
	_prefix_label.text = "Weather: "
	_weather_icon = TextureRect.new()
	_weather_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_weather_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_middle_label = Label.new()
	_middle_label.text = " Day: 1"
	_clock_icon = TextureRect.new()
	_clock_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_clock_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_clock_icon.visible = false
	_time_label = Label.new()
	_time_label.text = ""
	_hbox = HBoxContainer.new()
	_hbox.add_theme_constant_override("separation", 0)
	_hbox.add_child(_prefix_label)
	_hbox.add_child(_weather_icon)
	_hbox.add_child(_middle_label)
	_hbox.add_child(_clock_icon)
	_hbox.add_child(_time_label)
	_hbox.position = Vector2(_pos_x, _default_y(hud))
	_hbox.visible = _enabled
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


# Стиль — от ванильной метки HUD/Info/Map (как WeatherDurationHUD: duplicate Map).
# Копируем font/цвет/обводку/тень целиком, чтобы совпасть с HUD визуально.
func _fps_style(hud: Control) -> void:
	var src: Label = null
	var map_label := hud.get_node_or_null("Info/Map")
	if map_label is Label:
		src = map_label as Label
	if src == null:
		var fps := hud.get_node_or_null("Info/FPS")
		if fps != null:
			var frames = fps.get_node_or_null("Frames")
			for child in fps.get_children():
				if child is Label and child != frames:
					src = child as Label
					break
			if src == null and frames is Label:
				src = frames as Label
	if src != null:
		_fps_size = src.get_theme_font_size("font_size")
		for label in _labels():
			_copy_label_style(label, src)
			# Как в WeatherDurationHUD: чёрная обводка для читаемости на HUD.
			label.add_theme_color_override("font_outline_color", Color.BLACK)
			label.add_theme_constant_override("outline_size", 4)
	elif hud != null and hud.theme != null and hud.theme.default_font != null:
		for label in _labels():
			label.add_theme_font_override("font", hud.theme.default_font)
			label.add_theme_color_override("font_color", Color.WHITE)
			label.add_theme_color_override("font_outline_color", Color.BLACK)
			label.add_theme_constant_override("outline_size", 4)
	var eff := _effective_font_size()
	for label in _labels():
		label.add_theme_font_size_override("font_size", eff)
	_weather_icon.custom_minimum_size = Vector2(eff, eff)
	_clock_icon.custom_minimum_size = Vector2(eff, eff)


func _copy_label_style(dst: Label, src: Label) -> void:
	var font = src.get_theme_font("font")
	if font != null:
		dst.add_theme_font_override("font", font)
	dst.add_theme_color_override("font_color", src.get_theme_color("font_color"))
	dst.add_theme_color_override("font_outline_color", src.get_theme_color("font_outline_color"))
	dst.add_theme_constant_override("outline_size", src.get_theme_constant("outline_size"))
	dst.add_theme_color_override("font_shadow_color", src.get_theme_color("font_shadow_color"))
	dst.add_theme_constant_override("shadow_offset_x", src.get_theme_constant("shadow_offset_x"))
	dst.add_theme_constant_override("shadow_offset_y", src.get_theme_constant("shadow_offset_y"))
	dst.add_theme_constant_override("shadow_outline_size", src.get_theme_constant("shadow_outline_size"))


func _apply_font_size() -> void:
	if not is_instance_valid(_prefix_label):
		return
	var size := _font_size if _font_size >= 0 else _fps_size
	for label in _labels():
		label.add_theme_font_size_override("font_size", size)
	_weather_icon.custom_minimum_size = Vector2(size, size)
	_clock_icon.custom_minimum_size = Vector2(size, size)


func _labels() -> Array:
	return [_prefix_label, _middle_label, _time_label]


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


func _effective_font_size() -> int:
	if _font_size >= 0:
		return _font_size
	return _fps_size


func mcm_register() -> void:
	if not ResourceLoader.exists(MCM_HELPERS):
		mcm_apply(ConfigFile.new())
		return
	var mcm = load(MCM_HELPERS)
	if mcm == null or not mcm.has_method("RegisterConfiguration"):
		mcm_apply(ConfigFile.new())
		return
	var cfg := ConfigFile.new()
	var cat := "01. General"
	cfg.set_value("Bool", "enabled", {"name": "Show SkyWatch line", "default": true, "value": true, "on_value_changed": "on_setting_changed", "category": cat, "menu_pos": 0, "tooltip": "Show the day/weather/time line under the FPS counter."})
	cfg.set_value("Int", "pos_x", {"name": "Position X", "default": 33, "value": 33, "on_value_changed": "on_setting_changed", "minRange": -1000, "maxRange": 1000, "step": 1, "category": cat, "menu_pos": 1, "tooltip": "Horizontal position of the line."})
	cfg.set_value("Int", "pos_y", {"name": "Position Y", "default": 80, "value": 80, "on_value_changed": "on_setting_changed", "minRange": -1, "maxRange": 2000, "step": 1, "category": cat, "menu_pos": 2, "tooltip": "Vertical position of the line. -1 places it just below the FPS counter."})
	cfg.set_value("Int", "font_size", {"name": "Font size", "default": 15, "value": 15, "on_value_changed": "on_setting_changed", "minRange": -1, "maxRange": 32, "step": 1, "category": cat, "menu_pos": 3, "tooltip": "Font size of the line. -1 uses the same size as the FPS counter."})
	cfg.set_value("Info", "version", "0.1.5")
	cfg.set_value("Info", "author", "opencode")
	DirAccess.make_dir_recursive_absolute(MCM_DIR)
	var cfg_path := MCM_DIR + "/config.ini"
	if FileAccess.file_exists(cfg_path):
		var existing := ConfigFile.new()
		if existing.load(cfg_path) == OK:
			for s in existing.get_sections():
				for k in existing.get_section_keys(s):
					if cfg.has_section_key(s, k):
						var d = cfg.get_value(s, k, {})
						var u = existing.get_value(s, k, {})
						if typeof(d) == TYPE_DICTIONARY and typeof(u) == TYPE_DICTIONARY and u.has("value"):
							d["value"] = u["value"]
							cfg.set_value(s, k, d)
			for s in existing.get_sections():
				var stale: Array = []
				for k in existing.get_section_keys(s):
					if not cfg.has_section_key(s, k):
						stale.append(k)
				for k in stale:
					existing.erase_section_key(s, k)
	cfg.save(cfg_path)
	mcm.RegisterConfiguration("skywatch", "SkyWatch", MCM_DIR, "Day, weather and time line", Callable(self, "mcm_apply"), self)
	mcm_apply(cfg)


func mcm_apply(cfg: ConfigFile) -> void:
	if cfg == null:
		cfg = ConfigFile.new()
	_enabled = bool(mcm_val(cfg, "Bool", "enabled", true))
	_pos_x = float(clamp(int(mcm_val(cfg, "Int", "pos_x", 33)), -1000, 1000))
	_pos_y = float(clamp(int(mcm_val(cfg, "Int", "pos_y", 80)), -1, 2000))
	_font_size = int(clamp(int(mcm_val(cfg, "Int", "font_size", 15)), -1, 32))
	if is_instance_valid(_hbox):
		_hbox.visible = _enabled
	_apply_position()
	_apply_font_size()
	_last_sig = ""


func on_setting_changed(valueId: String, newValue, _menu) -> void:
	var cfg_path := MCM_DIR + "/config.ini"
	if _live_cfg == null:
		_live_cfg = ConfigFile.new()
		_live_cfg.load(cfg_path)
	var found := false
	for s in _live_cfg.get_sections():
		if _live_cfg.has_section_key(s, valueId):
			var d = _live_cfg.get_value(s, valueId, {})
			if typeof(d) == TYPE_DICTIONARY:
				d["value"] = newValue
				_live_cfg.set_value(s, valueId, d)
			else:
				_live_cfg.set_value(s, valueId, newValue)
			found = true
			break
	if not found:
		return
	mcm_apply(_live_cfg)
