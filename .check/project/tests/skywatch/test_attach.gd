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
	t_position_and_style()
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
	# Узел по точному пути получает строку (идемпотентно).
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
	sw._on_node_added(hud)
	ck(hud.get_child_count() == 1, "correct path gets the line once")
	ck(hud.get_child(0) is Label, "line is a Label")
	hud.free()
	sw.free()


func t_hud_hide() -> void:
	# Строка гаснет вместе с HUD: скрытие родителя скрывает и её.
	var hud := Control.new()
	root.add_child(hud)
	var sw = SW.new()
	sw._attach(hud)
	ck(sw._label != null, "line attached")
	hud.hide()
	ck(not sw._label.is_visible_in_tree(), "line hidden with HUD")
	hud.show()
	ck(sw._label.is_visible_in_tree(), "line visible again with HUD")
	hud.free()
	sw.free()


func t_position_and_style() -> void:
	var hud := Control.new()
	root.add_child(hud)
	var sw = SW.new()
	sw._attach(hud)
	ck(sw._label.position.x == 33.0, "default x 33")
	ck(sw._label.position.y == 80.0, "default y 80")
	ck(sw._label.get_theme_font_size("font_size") == 15, "font size 15")
	ck(sw._label.text.begins_with("Weather:"), "default text present")
	hud.free()
	sw.free()