extends RefCounted
const Surface = preload("res://mods/VTK/VTKSurface.gd")
## Логика вкладки Notes: группировка предметов задачи, признак сдачи,
## построение строк иконок и прогресса вкладов (вариант A). Чистая часть
## (без узлов сцены и без путей внутрь игры) тестируется headless, как
## VTKPicker/VTKDraft: ни load(), ни res:// внутрь игры.

const ICON_CELL := 52.0
const ART_INSET := 6.0

const COL_GOLD_HI := Color(0.878, 0.710, 0.353)   # e0b55a
const COL_GOLD_DIM := Color(0.541, 0.478, 0.416)  # 8a7a6a
const COL_TRACK := Color(0.141, 0.110, 0.071)     # 241c12
const COL_CHIP_BG := Color(0.055, 0.043, 0.031)   # 0e0b08
const COL_CELL_DONE := Color(0.094, 0.141, 0.059) # 18240f
const COL_GREEN := Color(0.549, 0.851, 0.549)     # 8cd98c
const COL_GREEN_DIM := Color(0.306, 0.478, 0.306) # 4e7a4e
const COL_PARTIAL := Color(0.420, 0.306, 0.141)   # 6b4e24
const COL_BORDER := Surface.BORDER
const COL_INK := Color(0.847, 0.804, 0.745)       # d8cdbe

# Шесть полей TraderSave, которые пишет ванильный Loader.SaveTrader. Фолбэк на
# случай пустого/нечитаемого ресурса; ключи строчными, как их ждёт is_completed.
const TRADER_KEYS := ["generalist", "doctor", "gunsmith", "driver", "hunter", "grandma"]

# Служебный массив того же ресурса: taskNotes хранит TaskData для вкладки Notes
# (Loader.SaveTaskNotes/LoadTaskNotes), а не сданные задачи торговца.
const TRADER_SKIP := ["tasknotes"]

## Ключ группировки: у предмета из БД стабильно есть resource_path; фолбэк —
## имя, затем str(). Notes и покрытие вкладов считают группы одинаково.
static func item_key(item) -> String:
	if item == null:
		return ""
	var key := str(item.get("resource_path"))
	if key == "":
		key = str(item.get("name"))
	if key == "":
		key = str(item)
	return key

static func group_items(items) -> Array:
	var order: Array = []
	if typeof(items) != TYPE_ARRAY:
		return order
	var index := {}
	for it in items:
		if it == null:
			continue
		var key := item_key(it)
		if index.has(key):
			var entry: Dictionary = order[index[key]]
			entry["count"] = int(entry["count"]) + 1
		else:
			index[key] = order.size()
			order.append({"item": it, "count": 1})
	return order

static func completed_lists(traders) -> Dictionary:
	var out := {}
	if traders == null:
		return out
	for k in _trader_keys(traders):
		var names = traders.get(k)
		if typeof(names) != TYPE_ARRAY:
			continue
		var set := {}
		for n in names:
			set[str(n)] = true
		out[k] = set
	return out

# Ключи берём из самого ресурса: седьмой торговец в апдейте получит поле в
# TraderSave, и его задачи станут считаться сданными без правки мода. Только
# свойства-массивы, объявленные скриптом: script/name и строковые поля ключами
# быть не должны, а служебный taskNotes отсекается по имени. Dictionary -
# прежний вход (тесты), литерал остаётся для него.
static func _trader_keys(traders) -> Array:
	var out: Array = []
	if typeof(traders) == TYPE_DICTIONARY:
		return TRADER_KEYS.duplicate()
	if traders is Object and traders.has_method("get_property_list"):
		for p in traders.get_property_list():
			if int(p.get("type")) != TYPE_ARRAY:
				continue
			if not (int(p.get("usage", 0)) & PROPERTY_USAGE_SCRIPT_VARIABLE):
				continue
			var key := str(p.get("name")).to_lower()
			if TRADER_SKIP.has(key):
				continue
			out.append(key)
	if out.is_empty():
		return TRADER_KEYS.duplicate()
	return out

static func is_completed(task_data, completed) -> bool:
	if task_data == null or typeof(completed) != TYPE_DICTIONARY:
		return false
	var trader := str(task_data.get("trader")).to_lower()
	var sets = completed.get(trader)
	if typeof(sets) != TYPE_DICTIONARY:
		return false
	return sets.has(str(task_data.get("name")))

static func find_note(notes, task_data) -> Variant:
	if typeof(notes) != TYPE_ARRAY or task_data == null:
		return null
	var want_name := str(task_data.get("name"))
	var want_trader := str(task_data.get("trader"))
	for n in notes:
		if n == null:
			continue
		if str(n.get("name")) == want_name and str(n.get("trader")) == want_trader:
			return n
	return null

static func badge_text(count: int) -> String:
	if count > 1:
		return "×" + str(count)
	return ""

# --- вариант A: прогресс вкладов -------------------------------------------
# cov_map: { item_key: {"got": int, "need": int} }. Отсутствие ключа = 0/N.

static func progress_totals(entries: Array, cov_map) -> Vector2i:
	var got := 0
	var need := 0
	for e in entries:
		var k := item_key(e.get("item"))
		var g := 0
		var n := int(e.get("count", 1))
		if typeof(cov_map) == TYPE_DICTIONARY:
			var c = cov_map.get(k)
			if typeof(c) == TYPE_DICTIONARY:
				n = int(c.get("need", n))
				g = int(c.get("got", 0))
				if g > n:
					g = n
		got += g
		need += n
	return Vector2i(got, need)

static func build_progress(entries: Array, cov_map) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var totals := progress_totals(entries, cov_map)
	var got := int(totals.x)
	var need := int(totals.y)
	var pct := 0
	if need > 0:
		pct = int(round(float(got) / float(need) * 100.0))
	var line := HBoxContainer.new()
	var left := Label.new()
	left.text = "Deposited " + str(got) + " / " + str(need)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_font_size_override("font_size", 11)
	left.add_theme_color_override("font_color", COL_GOLD_DIM)
	var right := Label.new()
	right.text = str(pct) + "%"
	right.add_theme_font_size_override("font_size", 11)
	right.add_theme_color_override("font_color", COL_GOLD_DIM)
	line.add_child(left)
	line.add_child(right)
	box.add_child(line)
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = float(pct)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 4)
	var fill := COL_GREEN if (need > 0 and got >= need) else COL_GOLD_HI
	bar.add_theme_stylebox_override("background", _flat(COL_TRACK, 3))
	bar.add_theme_stylebox_override("fill", _flat(fill, 3))
	box.add_child(bar)
	return box

static func build_progress_row(entries: Array, cov_map) -> Control:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 4)
	for e in entries:
		var k := item_key(e.get("item"))
		var need := int(e.get("count", 1))
		var got := 0
		if typeof(cov_map) == TYPE_DICTIONARY:
			var c = cov_map.get(k)
			if typeof(c) == TYPE_DICTIONARY:
				need = int(c.get("need", need))
				got = int(c.get("got", 0))
				if got > need:
					got = need
		row.add_child(_make_progress_cell(e.get("item"), got, need))
	return row

static func _make_progress_cell(item, got: int, need: int) -> Control:
	var cell := Panel.new()
	cell.custom_minimum_size = Vector2(ICON_CELL, ICON_CELL)
	cell.tooltip_text = str(item.get("name")) if item != null else ""
	var done := need > 0 and got >= need
	var partial := got > 0 and not done
	var sb := _cell_frame()
	sb.bg_color = COL_CELL_DONE if done else COL_CHIP_BG
	sb.border_color = COL_GREEN_DIM if done else (COL_PARTIAL if partial else COL_BORDER)
	cell.add_theme_stylebox_override("panel", sb)
	_add_art(cell, item, 0.55 if partial else 1.0)
	if done:
		var tick := Label.new()
		tick.text = "✓"
		tick.add_theme_font_size_override("font_size", 12)
		tick.add_theme_color_override("font_color", COL_GREEN)
		tick.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		tick.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		tick.anchor_right = 0.5
		tick.anchor_bottom = 0.5
		cell.add_child(tick)
	var chip := Label.new()
	chip.text = str(got) + " / " + str(need)
	chip.add_theme_font_size_override("font_size", 11)
	chip.add_theme_color_override("font_color", COL_GREEN if done else COL_INK)
	chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	chip.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	chip.anchor_left = 0.15
	chip.anchor_top = 0.55
	chip.anchor_right = 1.0
	chip.anchor_bottom = 1.0
	cell.add_child(chip)
	return cell

# Общая рамка клетки предмета: одна и та же у сдачи и у награды, иначе два
# ряда одной карточки выглядят как разные компоненты. Прогресс сдачи лишь
# перекрашивает рамку сверху, фон и толщина остаются этими.
static func _cell_frame() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(5)
	sb.set_border_width_all(1)
	sb.bg_color = COL_CHIP_BG
	sb.border_color = COL_BORDER
	return sb

static func _flat(col: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	return sb

# --- строка иконок без прогресса (награда) ----------------------------------

static func build_icon_row(entries: Array) -> Control:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 4)
	for e in entries:
		row.add_child(_make_cell(e.get("item"), int(e.get("count", 1))))
	return row

static func _make_cell(item, count: int) -> Control:
	# Награда - та же клетка с рамкой, что и предмет к сдаче, но без чипа
	# прогресса и галочки: получить предмет нечего «сдавать».
	var cell := Panel.new()
	cell.custom_minimum_size = Vector2(ICON_CELL, ICON_CELL)
	cell.tooltip_text = str(item.get("name"))
	cell.add_theme_stylebox_override("panel", _cell_frame())
	_add_art(cell, item, 1.0)
	var badge := badge_text(count)
	if badge != "":
		var lbl := Label.new()
		lbl.text = badge
		lbl.anchor_left = 0.55
		lbl.anchor_top = 0.55
		lbl.anchor_right = 1.0
		lbl.anchor_bottom = 1.0
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		lbl.add_theme_font_size_override("font_size", 11)
		cell.add_child(lbl)
	return cell

static func _add_art(parent: Control, item, alpha: float) -> void:
	var icon = item.get("icon") if item != null else null
	if icon is Texture2D:
		var tr := TextureRect.new()
		tr.texture = icon
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.offset_left = ART_INSET
		tr.offset_top = ART_INSET
		tr.offset_right = -ART_INSET
		tr.offset_bottom = -ART_INSET
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.modulate.a = alpha
		parent.add_child(tr)
	else:
		var fallback := Label.new()
		fallback.text = str(item.get("name")) if item != null else ""
		fallback.set_anchors_preset(Control.PRESET_FULL_RECT)
		fallback.offset_left = 4
		fallback.offset_top = 4
		fallback.offset_right = -4
		fallback.offset_bottom = -4
		fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		fallback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fallback.add_theme_font_size_override("font_size", 9)
		fallback.modulate.a = alpha
		parent.add_child(fallback)

# --- сборка карточки заметки ------------------------------------------------

static func augment_note(card, cov_map := {}) -> void:
	if card == null or not (card is Node):
		return
	var sig := str(cov_map)
	# Тот же прогресс на той же карточке (live-refresh после вклада, повторный
	# проход страховки) - блоки уже верные, сносить и собирать нечего.
	if card.has_meta("vtk_note_sig") and str(card.get_meta("vtk_note_sig")) == sig \
			and card.find_child("VTKNoteDeliver", true, false) != null:
		return
	card.set_meta("vtk_note_sig", sig)
	_remove_blocks(card)
	var task_data = card.get("taskData")
	if task_data == null:
		return
	_apply_deliver(card, task_data, cov_map)
	_apply_section(card.get("outputItems"), card.get("outputGrid"), task_data.get("receive"))

## Снимает ранее вставленные блоки, чтобы повторный augment_note (live-refresh
## после вклада) заменял прогресс, а не наслаивал его.
static func _remove_blocks(card) -> void:
	if card == null or not (card is Node):
		return
	for nm in ["VTKNoteDeliver", "VTKNoteReward"]:
		var n = card.find_child(nm, true, false)
		while n != null:
			var p = n.get_parent()
			if p != null:
				p.remove_child(n)
			n.queue_free()
			n = card.find_child(nm, true, false)

static func _apply_deliver(card, task_data, cov_map) -> void:
	var items_label = card.get("inputItems")
	var section = items_label.get_parent() if (items_label != null and items_label is Node) else null
	if section == null:
		return
	var container = section.get_parent()
	if container == null:
		return
	if items_label != null and items_label is Node:
		items_label.visible = false
	var grid = card.get("inputGrid")
	if grid != null and grid is Node:
		grid.visible = false
	var entries := group_items(task_data.get("deliver"))
	if entries.is_empty():
		return
	var block := VBoxContainer.new()
	block.name = "VTKNoteDeliver"
	block.add_theme_constant_override("separation", 4)
	block.add_child(build_progress_row(entries, cov_map))
	block.add_child(build_progress(entries, cov_map))
	container.add_child(block)
	container.move_child(block, section.get_index() + 1)

static func _apply_section(items_label, grid, items) -> void:
	var section = items_label.get_parent() if (items_label != null and items_label is Node) else null
	if section == null:
		return
	var container = section.get_parent()
	if container == null:
		return
	if items_label != null and items_label is Node:
		items_label.visible = false
	if grid != null and grid is Node:
		grid.visible = false
	var entries := group_items(items)
	if entries.is_empty():
		return
	var row := build_icon_row(entries)
	row.name = "VTKNoteReward"
	container.add_child(row)
	container.move_child(row, section.get_index() + 1)


# --- Craft notes (pinned recipes, manual set-aside) ---------------------------

static func apply_note_block_style(panel: PanelContainer) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.0, 0.0, 0.10)
	sb.border_color = Color(0.45, 0.38, 0.28, 0.9)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", sb)

static func apply_craft_card_style(card: PanelContainer) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	sb.border_color = Color(0.5, 0.5, 0.5, 0.35)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	card.add_theme_stylebox_override("panel", sb)

static func wrap_note_block(panel: PanelContainer) -> MarginContainer:
	var wrap := MarginContainer.new()
	wrap.add_theme_constant_override("margin_left", 8)
	wrap.add_theme_constant_override("margin_right", 8)
	wrap.add_theme_constant_override("margin_top", 4)
	wrap.add_theme_constant_override("margin_bottom", 4)
	wrap.add_child(panel)
	return wrap

static func build_craft_progress(pin: Dictionary) -> Control:
	var inputs = pin.get("inputs", [])
	var got := 0
	var need := 0
	if typeof(inputs) == TYPE_ARRAY:
		for it in inputs:
			if typeof(it) != TYPE_DICTIONARY:
				continue
			var n := int(it.get("need", 1))
			if n < 1:
				n = 1
			need += n
			if int(it.get("set_aside", 0)) > 0:
				got += 1
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var pct := 0
	if need > 0:
		pct = int(round(float(got) / float(need) * 100.0))
	var line := HBoxContainer.new()
	var left := Label.new()
	left.text = "Set aside " + str(got) + " / " + str(need)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_font_size_override("font_size", 11)
	left.add_theme_color_override("font_color", COL_GOLD_DIM)
	var right := Label.new()
	right.text = str(pct) + "%"
	right.add_theme_font_size_override("font_size", 11)
	right.add_theme_color_override("font_color", COL_GOLD_DIM)
	line.add_child(left)
	line.add_child(right)
	box.add_child(line)
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = float(pct)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 4)
	var fill := COL_GREEN if (need > 0 and got >= need) else COL_GOLD_HI
	bar.add_theme_stylebox_override("background", _flat(COL_TRACK, 3))
	bar.add_theme_stylebox_override("fill", _flat(fill, 3))
	box.add_child(bar)
	return box

static func _craft_cell_fire(on_toggle: Callable, recipe_key: String, slot_index: int) -> void:
	if on_toggle.is_valid():
		on_toggle.call(recipe_key, slot_index)

static func _make_craft_cell(entry: Dictionary, recipe_key: String, slot_index: int, on_toggle: Callable) -> Control:
	var cell := Panel.new()
	cell.custom_minimum_size = Vector2(ICON_CELL, ICON_CELL)
	cell.tooltip_text = str(entry.get("name", ""))
	var need := int(entry.get("need", 1))
	if need < 1:
		need = 1
	var got := 1 if int(entry.get("set_aside", 0)) > 0 else 0
	var done := got >= need
	var sb := _cell_frame()
	sb.bg_color = COL_CELL_DONE if done else COL_CHIP_BG
	sb.border_color = COL_GREEN_DIM if done else COL_BORDER
	cell.add_theme_stylebox_override("panel", sb)
	var icon_path := str(entry.get("icon_path", ""))
	if icon_path != "" and ResourceLoader.exists(icon_path):
		var icon = load(icon_path)
		if icon is Texture2D:
			var tr := TextureRect.new()
			tr.texture = icon
			tr.set_anchors_preset(Control.PRESET_FULL_RECT)
			tr.offset_left = ART_INSET
			tr.offset_top = ART_INSET
			tr.offset_right = -ART_INSET
			tr.offset_bottom = -ART_INSET
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.modulate.a = 1.0
			cell.add_child(tr)
		else:
			_add_craft_fallback(cell, entry)
	else:
		_add_craft_fallback(cell, entry)
	if done:
		var tick := Label.new()
		tick.text = "OK"
		tick.add_theme_font_size_override("font_size", 10)
		tick.add_theme_color_override("font_color", COL_GREEN)
		tick.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		tick.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		tick.anchor_right = 0.5
		tick.anchor_bottom = 0.5
		cell.add_child(tick)
	var chip := Label.new()
	chip.text = str(got) + " / " + str(need)
	chip.add_theme_font_size_override("font_size", 11)
	chip.add_theme_color_override("font_color", COL_GREEN if done else COL_INK)
	chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	chip.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	chip.anchor_left = 0.15
	chip.anchor_top = 0.55
	chip.anchor_right = 1.0
	chip.anchor_bottom = 1.0
	cell.add_child(chip)
	cell.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				_craft_cell_fire(on_toggle, recipe_key, slot_index)
	)
	return cell

static func _add_craft_fallback(parent: Control, entry: Dictionary) -> void:
	var fallback := Label.new()
	fallback.text = str(entry.get("name", ""))
	fallback.set_anchors_preset(Control.PRESET_FULL_RECT)
	fallback.offset_left = 4
	fallback.offset_top = 4
	fallback.offset_right = -4
	fallback.offset_bottom = -4
	fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fallback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fallback.add_theme_font_size_override("font_size", 9)
	parent.add_child(fallback)

static func build_craft_row(pin: Dictionary, on_toggle: Callable) -> Control:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 4)
	var recipe_key := str(pin.get("key", ""))
	var inputs = pin.get("inputs", [])
	if typeof(inputs) != TYPE_ARRAY:
		return row
	for i in range(inputs.size()):
		var it = inputs[i]
		if typeof(it) != TYPE_DICTIONARY:
			continue
		row.add_child(_make_craft_cell(it, recipe_key, i, on_toggle))
	return row

static func build_craft_card(pin: Dictionary, on_toggle: Callable, on_unpin: Callable) -> Control:
	var card := PanelContainer.new()
	card.name = "VTKCraftNote"
	card.set_meta("vtk_craft_key", str(pin.get("key", "")))
	apply_craft_card_style(card)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	card.add_child(root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	root.add_child(header)

	var title := Label.new()
	var out_name := str(pin.get("output_name", ""))
	var nm := str(pin.get("name", ""))
	title.text = out_name if out_name != "" else nm
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", COL_INK)
	header.add_child(title)

	var unpin := Button.new()
	unpin.name = "VTKCraftUnpin"
	unpin.text = "Remove"
	unpin.tooltip_text = "Remove this recipe from Notes"
	unpin.focus_mode = Control.FOCUS_NONE
	unpin.add_theme_font_size_override("font_size", 12)
	unpin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	unpin.custom_minimum_size = Vector2(64, 24)
	header.add_child(unpin)
	var recipe_key := str(pin.get("key", ""))
	unpin.pressed.connect(func() -> void:
		if on_unpin.is_valid():
			on_unpin.call(recipe_key)
	)

	var deliver_label := Label.new()
	deliver_label.text = "Deliver:"
	deliver_label.add_theme_font_size_override("font_size", 11)
	deliver_label.add_theme_color_override("font_color", COL_GOLD_DIM)
	root.add_child(deliver_label)
	root.add_child(build_craft_row(pin, on_toggle))
	root.add_child(build_craft_progress(pin))

	var receive_label := Label.new()
	receive_label.text = "Receive:"
	receive_label.add_theme_font_size_override("font_size", 11)
	receive_label.add_theme_color_override("font_color", COL_GOLD_DIM)
	root.add_child(receive_label)
	var out_row := HFlowContainer.new()
	out_row.add_theme_constant_override("h_separation", 4)
	var out_icon = null
	var out_icon_path := str(pin.get("output_icon_path", ""))
	if out_icon_path != "" and ResourceLoader.exists(out_icon_path):
		out_icon = load(out_icon_path)
	var out_item := {"name": out_name, "icon": out_icon}
	out_row.add_child(_make_cell(out_item, 1))
	root.add_child(out_row)
	return card
