extends SceneTree

const SW = preload("res://mods/SkyWatch/SkyWatch.gd")

var fails := 0


func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)


# Тело ждёт первый кадр: узлы строятся под /root, и их абсолютные пути
# (включая /root/Map/Core/UI/HUD) существуют только в активном дереве.
func _init() -> void:
	process_frame.connect(_run)


func _run() -> void:
	t_attach_path()
	t_hud_hide()
	t_render_and_position()
	print("")
	if fails == 0:
		print("SkyWatch attach tests passed")
		quit(0)
	else:
		print("SkyWatch attach tests failed: ", fails)
		quit(1)


func t_attach_path() -> void:
	# Узел с именем HUD по чужому пути НЕ получает строку (Review Focus 1).
	var wrong := Node.new()
	wrong.name = "HUD"
	root.add_child(wrong)
	var sw = SW.new()
	root.add_child(sw)          # _ready подключает node_added и сканирует
	sw._on_node_added(wrong)
	ck(wrong.get_child_count() == 0, "wrong path gets no line")
	wrong.free()
	# Узел по точному пути получает строку (node_added успевает сам,
	# ручной повтор не должен удваивать строку — _attach идемпотентен).
	var map := Node.new()
	map.name = "Map"
	var core := Node.new()
	core.name = "Core"
	var ui := Node.new()
	ui.name = "UI"
	root.add_child(map)
	map.add_child(core)
	core.add_child(ui)
	var hud := Control.new()
	hud.name = "HUD"
	ui.add_child(hud)
	sw._on_node_added(hud)
	ck(hud.get_child_count() == 1, "correct path gets the line")
	ck(hud.get_child(0) is HBoxContainer, "line is an HBox")
	ck(hud.get_child(0).get_child_count() == 5, "prefix, weather, middle, clock, time")
	hud.free()
	sw.free()


func t_hud_hide() -> void:
	# Строка гаснет вместе с HUD: скрытие родителя скрывает и её (спека, п.3).
	var hud := Control.new()
	root.add_child(hud)
	var sw = SW.new()
	sw._attach(hud)
	ck(sw._hbox != null, "line attached")
	hud.hide()
	ck(not sw._hbox.is_visible_in_tree(), "line hidden with HUD")
	hud.show()
	ck(sw._hbox.is_visible_in_tree(), "line visible again with HUD")
	hud.free()
	sw.free()


func t_render_and_position() -> void:
	# Без Info/FPS: дефолтная позиция (x=33, y=80), размер по умолчанию 15.
	var hud := Control.new()
	root.add_child(hud)
	var sw = SW.new()
	sw._attach(hud)
	ck(sw._hbox.position.x == 33.0, "default x 33")
	ck(sw._hbox.position.y == 80.0, "default y 80")
	ck(sw._prefix_label.get_theme_font_size("font_size") == 15, "default font size 15")
	sw._render("rain", " MO, Day: 5", "clock", " 18:35")
	ck(sw._middle_label.text == " MO, Day: 5", "middle label rendered")
	ck(sw._time_label.text == " 18:35", "time label rendered")
	ck(sw._prefix_label.text == "Weather: ", "prefix rendered")
	# В стенде .png не копируются: иконка молча null, без ошибок загрузки.
	ck(sw._icon("rain") == null, "missing icon file -> null")
	ck(sw._weather_icon.texture == null, "no texture in stand")
	sw._render("Neutral", " Day: 2", "", "")
	ck(sw._clock_icon.visible == false, "clock hidden when no watch")
	ck(sw._time_label.text == "", "no time when no watch")
	hud.free()
	sw.free()
