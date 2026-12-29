extends RefCounted
## Слоёные SVG-поверхности в золотой палитре (приём CheatMenu/FieldTheme).
## Всё кэшируется по ключу состояния; поверхности статичны и переживают
## перестройку UI (mod.tres не перегружается, кэш чистить не нужно).

const GOLD := Color("#d48a3a")
const GOLD_SOFT := Color("#e0b55a")
const INK := Color("#d8cdbe")
const MUTED := Color("#8a7a6a")
const BROWN := Color("#5f5347")
const BORDER := Color("#3a2e20")
const PANEL_BG := Color("#1a1510")
const GREY := Color("#888888")
const GREY_DIM := Color("#666666")

# Затемнение под окном: 0.35, а не 0.6 — иначе ванильный тост за подложкой
# не читается (Loader/Messages живёт под нашим слоем).
const SCRIM := Color(0, 0, 0, 0.35)

# Палитра UI. Держим здесь единственный дом цветов: литерал Color("#...") в
# любом другом модуле валит layout_check.
const BRAND_INK := Color("#0e0b08")
const SEPARATOR := Color("#2a2419")
const INK_ON_GOLD := Color("#1a1206")
const FIELD_INK := Color("#ffffff")
const DOT_OFF := Color("#4a4038")
const STEP_OFF_BG := Color("#1f1913")
const CELL_BG := Color("#1e1a15")
const CELL_ON_BG := Color("#241d13")
const CELL_HOVER_BG := Color("#2c2417")
const CELL_ON_BORDER := Color("#c9823a")
const CELL_HOVER_BORDER := Color("#8a6a30")
const CELL_BORDER := Color("#4a443a")
const DANGER := Color("#e05a4a")
const INVEN_BG := Color("#14110c")
const TRACK_ON := Color("#2a1a0a")
const TRACK_OFF := Color("#241b12")
const KNOB_OFF := Color("#6b5a46")
const SECTION_INK := Color("#6a5a4a")
# Четыре почти одинаковых серых (#aaa/#bbb/#ccc/#ddd) сведены к двум ролям:
# вторичный текст и приглушённый.
const TEXT_SOFT := Color("#cccccc")
const TEXT_DIM := Color("#aaaaaa")
const TEXT_OFF := Color("#444444")
const BTN_INK := Color("#c8bfae")
const RAIL_BG := Color("#141009")
const INK_OFF := Color("#4d443a")
const GOLD_OFF := Color("#3a3226")

# Внутренние: снаружи не нужны, но файл перестаёт быть наполовину именованным.
const INSET_BG := Color("#171208")
const INSET_BORDER := Color("#2a1f14")
const HOVER_INK := Color("#efe5d4")

static var _surfaces: Dictionary = {}
static var _textures: Dictionary = {}
static var _panels: Dictionary = {}
static var _tabs: Dictionary = {}
static var _focus: StyleBoxFlat = null

static func svg_texture(svg: String) -> Texture2D:
	if _textures.has(svg):
		return _textures[svg]
	var image := Image.new()
	if image.load_svg_from_string(svg) != OK:
		return null
	var tex := ImageTexture.create_from_image(image)
	_textures[svg] = tex
	return tex

# Растровая иконка из строки base64: файла нет, load() не нужен, картинка
# живёт в памяти скрипта. Так рисуется headshot — он линеарный, и SVG-контур
# его разваливал. Кэш общий с svg_texture: ключ — сама строка.
static func png_texture(b64: String) -> Texture2D:
	if _textures.has(b64):
		return _textures[b64]
	var bytes := Marshalls.base64_to_raw(b64)
	if bytes.is_empty():
		return null
	var image := Image.new()
	if image.load_png_from_buffer(bytes) != OK:
		return null
	var tex := ImageTexture.create_from_image(image)
	_textures[b64] = tex
	return tex

# Стиль вкладки без плашки: заполненная подложка читается кнопкой, а вкладку
# узнают по золотой нижней грани. Отсюда прозрачный фон, нулевые поля и
# border_width_bottom как единственный признак активности. Кэш по флагу:
# вкладок две, а стиль спрашивают на каждой перерисовке.
static func tab_style(active: bool) -> StyleBoxFlat:
	if _tabs.has(active):
		return _tabs[active]
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.TRANSPARENT
	sb.set_border_width_all(0)
	sb.border_width_bottom = 2 if active else 0
	sb.border_color = GOLD
	sb.content_margin_left = 0
	sb.content_margin_top = 0
	sb.content_margin_right = 0
	sb.content_margin_bottom = 0
	_tabs[active] = sb
	return sb

# Голая шестерёнка золотым: признак, что в слоте есть вложение. Своя SVG, а не
# символ шрифта игры: U+2699 в шрифте может отсутствовать, а мод и так рисует
# иконки из строк. Цвет подставляется в fill-rule evenodd-путь (отверстие).
static func gear_icon(size: int, color: Color) -> Texture2D:
	var hex := color.to_html(false)
	var svg := ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 24 24">' \
		+ '<path fill="#%s" fill-rule="evenodd" d="M19.14 12.94a7.5 7.5 0 0 0 0-1.88l2.03-1.58a.49.49 0 0 0 .12-.61l-1.92-3.32a.49.49 0 0 0-.59-.22l-2.39.96a7.4 7.4 0 0 0-1.62-.94l-.36-2.54a.48.48 0 0 0-.48-.41h-3.84a.48.48 0 0 0-.48.41l-.36 2.54c-.59.24-1.13.57-1.62.94l-2.39-.96a.48.48 0 0 0-.59.22L2.74 8.87a.49.49 0 0 0 .12.61l2.03 1.58a7.5 7.5 0 0 0 0 1.88l-2.03 1.58a.49.49 0 0 0-.12.61l1.92 3.32c.12.22.37.29.59.22l2.39-.96c.5.38 1.03.7 1.62.94l.36 2.54c.05.24.24.41.48.41h3.84c.24 0 .44-.17.48-.41l.36-2.54c.59-.24 1.13-.56 1.62-.94l2.39.96c.22.08.47 0 .59-.22l1.92-3.32a.49.49 0 0 0-.12-.61l-2.01-1.58zM12 15.6a3.6 3.6 0 1 1 0-7.2 3.6 3.6 0 0 1 0 7.2z"/></svg>') \
		% [size, size, hex]
	return svg_texture(svg)

# Замок для недоступного пункта: эмодзи U+1F512 в шрифте игры может
# отсутствовать, поэтому дужка и корпус рисуются сами. Цвет приходит
# аргументом, чтобы hex не уезжал из палитры.
static func lock_icon(size: int, color: Color) -> Texture2D:
	var hex := color.to_html(false)
	var svg := ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 24 24">' \
		+ '<path fill="none" stroke="#%s" stroke-width="2.2" stroke-linecap="round" d="M8 10V7a4 4 0 0 1 8 0v3"/>' \
		+ '<rect x="4" y="10" width="16" height="11" rx="2" fill="#%s"/></svg>') \
		% [size, size, hex, hex]
	return svg_texture(svg)

static func phone_icon(size: int, color: Color) -> Texture2D:
	var hex := color.to_html(false)
	var svg := ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 24 24">' \
		+ '<path fill="#%s" d="M6.6 10.8a15.5 15.5 0 0 0 6.6 6.6l2.2-2.2c.3-.3.8-.4 1.2-.2 1 .4 2.1.7 3.2.7.7 0 1.2.5 1.2 1.2V20c0 .7-.5 1.2-1.2 1.2C10.4 21.2 2.8 13.6 2.8 4.2 2.8 3.5 3.3 3 4 3h3.3c.7 0 1.2.5 1.2 1.2 0 1.1.2 2.2.7 3.2.1.4 0 .9-.3 1.2l-2.3 2.2Z"/></svg>') \
		% [size, size, hex]
	return svg_texture(svg)

static func surface(state: String = "normal", accent: bool = false,
		danger: bool = false, strong: bool = false,
		ml: int = 14, mr: int = 14, mt: int = 9, mb: int = 11) -> StyleBoxTexture:
	var key := "%s/%s/%s/%s/%d/%d/%d/%d" % [state, accent, danger, strong, ml, mr, mt, mb]
	if _surfaces.has(key):
		return _surfaces[key]

	var edge := "#5a3a1a" if accent else "#3a2e20"
	var top := "#33220e" if accent else "#261f18"
	var bottom := "#241708" if accent else "#191410"
	if danger:
		top = "#40261c"
		bottom = "#2c1a14"
		edge = "#6e3d2a"
	if state == "hover":
		top = "#3f2e12" if accent else "#2c2417"
		bottom = "#241708" if accent else "#1c1711"
		edge = "#d48a3a" if accent else "#c9823a"
	elif state == "pressed":
		top = "#18130c"
		bottom = "#291c09"
		edge = "#b87a30"
	elif state == "disabled":
		top = "#1c1713"
		bottom = "#151210"
		edge = "#2e251c"

	var svg := ('<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64">' \
		+ '<defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1">' \
		+ '<stop stop-color="%s"/><stop offset="1" stop-color="%s"/>' \
		+ '</linearGradient></defs>' \
		+ '<rect x="1" y="3" width="62" height="61" rx="5" fill="#0d0a07" fill-opacity=".7"/>' \
		+ '<rect x="1.5" y="1.5" width="61" height="58" rx="4" fill="url(#g)" stroke="%s"/>' \
		+ '<path d="M6 3H58" stroke="#d8cdbe" stroke-opacity=".10"/>' \
		+ '<path d="M5 57H59" stroke="#000" stroke-opacity=".5"/>' \
		+ '<rect x="4" y="5" width="56" height="50" rx="2" fill="none" stroke="#d8cdbe" stroke-opacity=".03"></rect>' \
		+ '</svg>') % [top, bottom, edge]

	var style := StyleBoxTexture.new()
	style.texture = svg_texture(svg)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_texture_margin(side, 8)
	style.content_margin_left = ml
	style.content_margin_right = mr
	style.content_margin_top = mt
	style.content_margin_bottom = mb
	_surfaces[key] = style
	return style

static func panel(inset: bool = false, margin: int = 16) -> StyleBoxFlat:
	var key := "%s/%d" % [str(inset), margin]
	if _panels.has(key):
		return _panels[key]
	var s := StyleBoxFlat.new()
	s.bg_color = INSET_BG if inset else PANEL_BG
	s.border_color = INSET_BORDER
	s.set_border_width_all(1)
	s.set_corner_radius_all(4)
	s.set_content_margin_all(margin)
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 5
	s.shadow_offset = Vector2(0, 3)
	_panels[key] = s
	return s

# Пунктирная рамка для карточек без заливки. StyleBoxFlat штрихов не умеет, а
# узел-рамка с таким поведением удалён и держится в GONE стенда - поэтому рисуем
# штрихами через CanvasItem. dash/gap в пикселях, width - толщина линии.
static func draw_dashes(ci: CanvasItem, rect: Rect2, color: Color,
		dash: float = 4.0, gap: float = 4.0, width: float = 1.0) -> void:
	var x0 := rect.position.x + width * 0.5
	var y0 := rect.position.y + width * 0.5
	var x1 := rect.position.x + rect.size.x - width * 0.5
	var y1 := rect.position.y + rect.size.y - width * 0.5
	var x := x0
	while x < x1:
		var seg := minf(dash, x1 - x)
		ci.draw_line(Vector2(x, y0), Vector2(x + seg, y0), color, width)
		ci.draw_line(Vector2(x, y1), Vector2(x + seg, y1), color, width)
		x += dash + gap
	var y := y0
	while y < y1:
		var seg := minf(dash, y1 - y)
		ci.draw_line(Vector2(x0, y), Vector2(x0, y + seg), color, width)
		ci.draw_line(Vector2(x1, y), Vector2(x1, y + seg), color, width)
		y += dash + gap

static func focus_style() -> StyleBoxFlat:
	if _focus != null:
		return _focus
	var s := StyleBoxFlat.new()
	s.bg_color = Color.TRANSPARENT
	s.border_color = GOLD
	s.set_border_width_all(2)
	s.set_corner_radius_all(4)
	_focus = s
	return s

static func style_button(button: Button, accent: bool = false, danger: bool = false,
		ml: int = 14, mr: int = 14, mt: int = 9, mb: int = 11) -> void:
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_hover_color", HOVER_INK)
	button.add_theme_color_override("font_pressed_color", GOLD)
	button.add_theme_color_override("font_disabled_color", BROWN)
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, surface(state, accent, danger, false, ml, mr, mt, mb))
	button.add_theme_stylebox_override("focus", focus_style())

static func _clear_children(container: Control) -> void:
	if container == null or not (container is Node):
		return
	for child in container.get_children():
		if child is Node:
			container.remove_child(child)
			child.queue_free()

static func _clear_box(node) -> void:
	if node != null and (node is Node):
		_clear_children(node as Control)
