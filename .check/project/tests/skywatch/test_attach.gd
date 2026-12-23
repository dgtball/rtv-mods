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
	ck(hud.get_child(0).get_child_count() == 3, "day, icon, tail")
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
	# Без Info/FPS: позиция падает на дефолт (x=25, y=45), стиль — фолбэки.
	var hud := Control.new()
	root.add_child(hud)
	var sw = SW.new()
	sw._attach(hud)
	ck(sw._hbox.position.x == 25.0, "default x 25")
	ck(sw._hbox.position.y == 45.0, "default y 45 without FPS node")
	ck(sw._day_label.get_theme_font_size("font_size") == 17, "fallback font size 17")
	sw._render("Day 5 - ", "rain", " - 18:35")
	ck(sw._day_label.text == "Day 5 - ", "day label rendered")
	ck(sw._tail_label.text == " - 18:35", "tail label rendered")
	# В стенде .png не копируются: иконка молча null, без ошибок загрузки.
	ck(sw._icon("rain") == null, "missing icon file -> null")
	ck(sw._icon_rect.texture == null, "no texture in stand")
	hud.free()
	sw.free()
