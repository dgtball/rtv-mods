extends SceneTree

const Look = preload("res://mods/VTK/VTKLook.gd")
const VTKSurface = preload("res://mods/VTK/VTKSurface.gd")
const TeleportTab = preload("res://mods/VTK/VTKTeleportTab.gd")

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _init() -> void:
	process_frame.connect(_run)

func _run() -> void:
	await t_teleport_row_height()
	t_trader_row_call_label_and_no_tooltip()
	t_window_size()
	t_window_toast_gap()
	t_header_fits_min_window()
	t_window_degenerate()
	t_flow_columns()
	t_card_head()
	t_card()
	t_palette()
	t_tab_style()
	t_lock_icon()
	t_locked_row_icon()
	print("")
	if fails == 0:
		print("Look tests passed")
		quit(0)
	else:
		print("Look tests failed: ", fails)
		quit(1)

func t_window_size() -> void:
	ck(Look.window_size(Vector2(1280, 720)) == Vector2(960, 500), "1280x720 -> 960x500")
	ck(Look.window_size(Vector2(1600, 900)) == Vector2(1200, 680), "1600x900 -> 1200x680")
	ck(Look.window_size(Vector2(1920, 1080)) == Vector2(1200, 840), "1920x1080 -> 1200x840")
	ck(Look.window_size(Vector2(1440, 1080)) == Vector2(1120, 840), "1440x1080 -> 1120x840")
	# Инвариант высоты: внутри окна остаётся h - 73 (врезки 20 + рейл 40 +
	# разделитель 1 + два зазора 6), а странице «Готово» нужно 740.
	ck(Look.window_size(Vector2(1920, 1080)).y - 73.0 >= 740.0,
		"на 1080p «Готово» влезает без прокрутки")
	ck(Look.window_size(Vector2(800, 600)) == Vector2(720, 400), "800x600 -> 720x400")
	ck(Look.window_size(Vector2(640, 480)) == Vector2(624, 400), "640x480 -> 624x400 (зажим view-16)")

func t_window_toast_gap() -> void:
	# Полоса тостов растёт вверх от нижней кромки (~102px на две плашки). Окно
	# центрировано, поэтому нижний зазор = (view.y - h) / 2: он обязан быть
	# >= 110, кроме случая, когда h уже зажат полом H_MIN.
	var views := [Vector2(1280, 720), Vector2(1600, 900), Vector2(1920, 1080),
		Vector2(800, 600), Vector2(640, 480)]
	for v in views:
		var h: float = Look.window_size(v).y
		var gap: float = (v.y - h) * 0.5
		ck(gap >= 110.0 or h <= Look.H_MIN,
			"зазор под тосты %.0f при %.0fx%.0f" % [gap, v.x, v.y])

func t_header_fits_min_window() -> void:
	# Внутри окна остаётся W_MIN - 20 (врезки фрейма по 10): знак с заголовком
	# слева, вкладки по центру, версия с крестиком справа обязаны влезть.
	# Меряем содержимое боковых зон, а не только константы: шапку ломает и
	# длинный заголовок с версией, не только рост HEADER_SIDE.
	var font := ThemeDB.fallback_font
	var title_w := font.get_string_size("VOSTOK TOOLKIT", HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	# Версия берётся с запасом на будущие цифры, а не из mod.txt: тест про вёрстку.
	var ver_w := font.get_string_size("v99.99.99", HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	var left_need := 30.0 + 8.0 + title_w
	var right_need := ver_w + 8.0 + 40.0
	ck(left_need <= float(Look.HEADER_SIDE),
		"левая зона шапки: %.0f <= %d" % [left_need, Look.HEADER_SIDE])
	ck(right_need <= float(Look.HEADER_SIDE),
		"правая зона шапки: %.0f <= %d" % [right_need, Look.HEADER_SIDE])
	var need := 2.0 * Look.HEADER_SIDE + 2.0 * Look.TAB_W + 4.0 + 16.0
	ck(need <= Look.W_MIN - 20.0, "шапка влезает в минимальное окно 720")
	ck(Look.TAB_H == Look.RAIL_H, "вкладка и рейл одной высоты")

func t_window_degenerate() -> void:
	# Вырожденный вьюпорт не должен дать отрицательный размер окна.
	var w := Look.window_size(Vector2(10, 10))
	ck(w.x > 0.0 and w.y > 0.0, "10x10 -> положительные размеры")

func t_flow_columns() -> void:
	ck(Look.flow_columns(1174.0, 340.0) == 3, "1174 -> 3 колонки")
	ck(Look.flow_columns(932.0, 340.0) == 2, "932 -> 2 колонки")
	ck(Look.flow_columns(692.0, 340.0) == 2, "692 -> 2 колонки")
	ck(Look.flow_columns(600.0, 340.0) == 1, "600 -> 1 колонка")
	ck(Look.flow_columns(100.0, 340.0) == 1, "100 -> пол на единице")

func t_card_head() -> void:
	var h := Look.card_head("Equipment", "", true)
	ck(h.get_child_count() == 2, "пустая подпись -> тик и заголовок")
	var tick := h.get_child(0) as ColorRect
	ck(tick != null and tick.custom_minimum_size == Look.TICK, "тик 3x14")
	ck(tick != null and tick.color == VTKSurface.GOLD, "accent -> золотой тик")
	var ttl := h.get_child(1) as Label
	ck(ttl != null and ttl.text == "EQUIPMENT", "заголовок капсом")
	var h2 := Look.card_head("Maps", "3", false)
	ck(h2.get_child_count() == 3, "подпись -> третий ребёнок")
	var tick2 := h2.get_child(0) as ColorRect
	ck(tick2 != null and tick2.color == VTKSurface.MUTED, "accent=false красит тик в MUTED")
	var ttl2 := h2.get_child(1) as Label
	ck(ttl2 != null and ttl2.get_theme_color("font_color") == VTKSurface.SECTION_INK,
		"accent=false красит заголовок в SECTION_INK")

func t_card() -> void:
	var body := VBoxContainer.new()
	var c := Look.card("Inventory", "12", body)
	ck(c is PanelContainer, "карточка - PanelContainer")
	ck(c.get_child_count() == 1, "один ребёнок - VBox")
	var vb := c.get_child(0) as VBoxContainer
	ck(vb != null and vb.get_child_count() == 2, "VBox: заголовок и тело")
	ck(vb != null and vb.get_child(0) is HBoxContainer, "первый ребёнок - заголовок")
	ck(vb != null and vb.get_child(1) == body, "второй ребёнок - переданное тело")

func t_palette() -> void:
	ck(is_equal_approx(VTKSurface.SCRIM.a, 0.35), "затемнение 0.35")
	ck(VTKSurface.TEXT_SOFT != VTKSurface.TEXT_DIM, "вторичный текст отличается от приглушённого")
	ck(VTKSurface.TEXT_DIM != VTKSurface.TEXT_OFF, "приглушённый отличается от выключенного")
	var all := [VTKSurface.SCRIM, VTKSurface.BRAND_INK, VTKSurface.SEPARATOR,
		VTKSurface.INK_ON_GOLD, VTKSurface.FIELD_INK, VTKSurface.DOT_OFF,
		VTKSurface.STEP_OFF_BG, VTKSurface.CELL_BG, VTKSurface.CELL_ON_BG,
		VTKSurface.CELL_HOVER_BG, VTKSurface.CELL_ON_BORDER,
		VTKSurface.CELL_HOVER_BORDER, VTKSurface.CELL_BORDER, VTKSurface.DANGER,
		VTKSurface.INVEN_BG, VTKSurface.TRACK_ON, VTKSurface.TRACK_OFF,
		VTKSurface.KNOB_OFF, VTKSurface.SECTION_INK, VTKSurface.TEXT_SOFT,
		VTKSurface.TEXT_DIM, VTKSurface.TEXT_OFF, VTKSurface.BTN_INK,
		VTKSurface.RAIL_BG, VTKSurface.INK_OFF, VTKSurface.GOLD_OFF]
	var not_color := 0
	for v in all:
		if not (v is Color):
			not_color += 1
	ck(not_color == 0, "все новые константы - Color")

func t_tab_style() -> void:
	var off := VTKSurface.tab_style(false)
	ck(off is StyleBoxFlat, "вкладка - плоский стиль")
	ck(off.bg_color.a == 0.0, "неактивная вкладка без плашки")
	ck(off.border_width_bottom == 0, "у неактивной нет подчёркивания")
	var on := VTKSurface.tab_style(true)
	ck(on.border_width_bottom == 2, "активная вкладка подчёркнута на 2 px")
	ck(on.border_color == VTKSurface.GOLD, "подчёркивание золотое")
	ck(VTKSurface.tab_style(true) == on, "стиль вкладки кэшируется")

func t_lock_icon() -> void:
	var t := VTKSurface.lock_icon(16, VTKSurface.GOLD_OFF)
	ck(t != null, "замок рисуется из SVG-строки")
	ck(t.get_width() == 16 and t.get_height() == 16, "замок 16x16")
	ck(VTKSurface.lock_icon(16, VTKSurface.GOLD_OFF) == t, "иконка замка кэшируется")

func t_locked_row_icon() -> void:
	# Замок живёт в боксе 16x22 ради общей высоты строки: без KEEP_CENTERED
	# TextureRect растянул бы квадратную иконку по высоте и она бы поплыла.
	var tab = TeleportTab.new()
	var row: Control = tab._tp_row("Shelter", "Not unlocked yet", false, Callable())
	var lock: TextureRect = null
	for c in row.find_children("*", "TextureRect", true, false):
		lock = c as TextureRect
	ck(lock != null, "запертая строка показывает замок")
	if lock != null:
		ck(lock.texture != null and lock.texture.get_width() == 16,
			"замок - иконка 16 px")
		ck(lock.stretch_mode == TextureRect.STRETCH_KEEP_CENTERED,
			"замок не растягивается по высоте строки")

func _noop_hover(_n: Control, _make: Callable) -> void:
	pass

func _noop_motion(_n: Control) -> void:
	pass

func t_teleport_row_height() -> void:
	# Маркер строки задаёт её высоту, поэтому стрелка и замок обязаны получить
	# один бокс: с разными блоками список скачет на пиксель между открытыми и
	# запертыми строками, и замер зависит от шрифта игры, а не от кода.
	var tab = TeleportTab.new()
	tab.hover = Callable(self, "_noop_hover")
	tab.motion = Callable(self, "_noop_motion")
	var holder := VBoxContainer.new()
	holder.add_theme_constant_override("separation", 0)
	get_root().add_child(holder)
	var open: Control = tab._tp_row("Open", "", true, Callable())
	var locked: Control = tab._tp_row("Locked", "Not unlocked yet", false, Callable())
	holder.add_child(open)
	holder.add_child(locked)
	await process_frame
	var arrow_h := _marker_height(open)
	var lock_h := _marker_height(locked)
	ck(arrow_h > 0.0 and arrow_h == lock_h,
		"маркеры одной высоты: %.0f и %.0f" % [arrow_h, lock_h])
	ck(open.size.y == locked.size.y,
		"запертая строка той же высоты, что открытая")
	holder.queue_free()

class FakeTravelRow extends Node:
	var active := false
	var scheduled := true
	var virve := true
	var called := ""

	func is_trader_active(_name: String) -> bool:
		return active

	func trader_available_by_schedule(_name: String) -> bool:
		return scheduled

	func has_virve() -> bool:
		return virve

	func open_trader_window(name: String) -> void:
		called = name

	func travel_to_trader(_entry: Dictionary) -> void:
		pass

func t_trader_row_call_label_and_no_tooltip() -> void:
	# В строке трейдера: без VIRVE - "need VIRVE", вне расписания - "not here",
	# на другой карте - "Call". Тултип над/под панелью F3 мешает и убран.
	var travel := FakeTravelRow.new()
	var tab = TeleportTab.new()
	tab.hover = Callable(self, "_noop_hover")
	tab.motion = Callable(self, "_noop_motion")
	var entry := {"name": "Hunter", "map": "Village"}
	var row: Control = tab._tp_trader_row(entry, travel, false, true)
	var labels: Array[String] = []
	for c in row.find_children("*", "Label", true, false):
		labels.append((c as Label).text)
	ck(labels.has("Call"), "удалённый трейдер помечен Call: " + str(labels))
	ck(not labels.has("remote"), "старая подпись remote убрана")
	for c in row.find_children("*", "Control", true, false):
		ck((c as Control).tooltip_text == "", "у контрола нет тултипа: " + c.name)
	row.free()

	travel.scheduled = false
	var row2: Control = tab._tp_trader_row(entry, travel, false, true)
	var labels2: Array[String] = []
	for c in row2.find_children("*", "Label", true, false):
		labels2.append((c as Label).text)
	ck(labels2.has("not here"), "вне расписания показывается not here: " + str(labels2))
	ck(not labels2.has("Call"), "вне расписания нет Call")
	row2.free()
	travel.free()

func _marker_height(row: Control) -> float:
	for c in row.find_children("*", "Label", true, false):
		var l := c as Label
		if l != null and l.text == "▸":
			return l.custom_minimum_size.y
	for c in row.find_children("*", "TextureRect", true, false):
		return (c as Control).custom_minimum_size.y
	return 0.0
