extends Control
const Paths = preload("res://mods/VTK/VTKPaths.gd")
const Log = preload("res://mods/VTK/VTKLog.gd")
const Hud = preload("res://mods/VTK/VTKHud.gd")
const KC = preload("res://mods/VTK/VTKKillCounter.gd")
const Surface = preload("res://mods/VTK/VTKSurface.gd")
const Items := preload("res://mods/VTK/VTKItemStore.gd")
const Picker = preload("res://mods/VTK/VTKPicker.gd")
const LineFormat = preload("res://mods/VTK/VTKLineFormat.gd")
const SIM_PATH := "/root/Simulation"
const MAX_ROWS := 5
const FEED_DURATION := 5.0
const FADE_TIME := 0.6
const GREEN := Color(0.55, 0.85, 0.55)
const RED := Color(1, 0.45, 0.45)
const GREY := Color(0.75, 0.75, 0.75)
const HS_GOLD := Color(1, 0.84, 0.41)
static func kind_color(kind: String) -> Color:
	if kind == "player" or kind == "nomad":
		return GREEN
	return RED
static func segments(ev: Dictionary, show_distance: bool = true) -> Array:
	var victim := {"text": str(ev.get("victim_name", "")), "color": kind_color(str(ev.get("victim_kind", "")))}
	if bool(ev.get("self_death", false)):
		return [victim, {"icon": "skull"}]
	var out: Array = []
	# Мина сработала сама: имени убийцы нет, поэтому строка — жертва и иконка.
	if str(ev.get("killer_kind", "")) == "mine":
		out.append(victim)
		out.append({"icon": "mine"})
	else:
		out.append({"text": str(ev.get("killer_name", "")), "color": kind_color(str(ev.get("killer_kind", "")))})
		if bool(ev.get("mine", false)):
			out.append({"icon": "mine"})
		elif bool(ev.get("grenade", false)):
			out.append({"icon": "grenade"})
		else:
			if str(ev.get("weapon", "")) != "":
				out.append({"icon": "weapon"})
			if bool(ev.get("headshot", false)):
				out.append({"icon": "hs"})
		out.append(victim)
	if show_distance:
		var d := float(ev.get("distance", -1.0))
		if d >= 0.0:
			out.append({"text": "  •  " + str(int(round(d))) + "m", "color": HS_GOLD})
	return out
static func longest_kill_event(current_best: float, distance: float, threshold: float, enabled: bool) -> Dictionary:
	var best := current_best
	var is_new := distance >= 0.0 and distance > best
	if is_new:
		best = distance
	var msg := ""
	if enabled and distance >= 0.0:
		if is_new and distance >= threshold:
			msg = "New longest kill: " + str(int(round(distance))) + "m"
		elif distance >= threshold:
			msg = "Long shot: " + str(int(round(distance))) + "m"
	return {"new_best": is_new, "best": best, "message": msg}
static func alpha_at(age: float) -> float:
	if age <= FEED_DURATION:
		return 1.0
	var f := (age - FEED_DURATION) / FADE_TIME
	if f >= 1.0:
		return 0.0
	return 1.0 - f
static func push_entry(entries: Array, entry: Dictionary, max_rows: int) -> Array:
	entries.insert(0, entry)
	var dropped: Array = []
	while entries.size() > max_rows:
		dropped.append(entries.pop_back())
	return dropped
static func norm_weapon(s: String) -> String:
	return Items.norm_name(s)
static func streak_after_event(current: int, best: int, ev: Dictionary) -> Dictionary:
	var c := current
	var b := best
	if str(ev.get("killer_kind", "")) == "player":
		c += 1
		if c > b:
			b = c
	return {"current": c, "best": b}
static func streak_reset(best: int) -> Dictionary:
	return {"current": 0, "best": best}
const GRENADE_SVG := "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"32\" height=\"32\"><ellipse cx=\"16\" cy=\"20\" rx=\"9\" ry=\"10\" fill=\"#6f7a5a\" stroke=\"#3d4433\" stroke-width=\"2\"/><rect x=\"13\" y=\"6\" width=\"6\" height=\"5\" rx=\"1\" fill=\"#8a8f7a\" stroke=\"#3d4433\" stroke-width=\"1.5\"/><path d=\"M19 8 q7 1 7 7\" fill=\"none\" stroke=\"#c9c2b2\" stroke-width=\"2\"/><path d=\"M26 15 l0 4\" fill=\"none\" stroke=\"#c9c2b2\" stroke-width=\"2\"/></svg>"
# Headshot — картинка, а не вектор: рисунок линеарный, контуром в SVG он
# разваливается. 32 px по ширине с альфой, золото вписано в пиксели. PNG
# лежит строкой base64 и декодируется в память: ни файла, ни load(), ни
# import, поэтому иконка переживает любой апдейт игры.
const HS_PNG := "iVBORw0KGgoAAAANSUhEUgAAACAAAAAcCAYAAAAAwr0iAAADXklEQVR42qXXS4hcVRAG4K8fM4kojOAQUFR0E42iKGQUo4igEQQVFZEYMJKNOITgIotsshNBFN0ouhE0EV+48I0oiM8EjcYHykRQfBHd6ETiI2jSt68L/wuHdqanezxw6L7nnlP1V9VfVee26rlZaKH277gQt+IqnIQO/sD3eBfP5FfeVcYbpS7tYuFYPIg3MZu1X6JkCudiC97CCzgryrvZ08zuwJzI+irsjN4NOK0EMIU3omASV+MybMbleDEH/8qZa7EX16MXIM3sDcyjWb8AJ+JuPIXjMdFFH4/G9TuwH69E4Q/5rRKSlfFMFY89i+ejpHFrf2DO4228HLn7MINPoVXPzd6UuPawMUIn89x4qYcz8FiA1vFca4zYf41NAXRnZBxu4448PIAPsCIWlVa0cVxcWCqvC7cPG7/i1Xi04dYRVF2szabbE/e1Ed6J4HZAVAlBa4DRQradeHKBzDiKr3Agz68Ve3XjbjgG52Mb7o3SBsTJ2BXvVIXScpyC14d4YQq744kncAIebhfuq+KeW8LYG7L2SNCeE+Z2B5S3s+/ipFanSL0yNQ+FsC/hEvyOXquem/0Z00Vsj8T6ldiDdVH0Rch6EFckBeuBkJyHz4qwLTm6+G4AwGTxfl2s+zbsP5z1h5LLG/L+PnyJH/O+XkRfJ8AaEldtfLzAoTqzIeGK5H1Jvon8fwfbA2B+CQBNmBtS66ZI3DaE3XUItjdWH8Q1uDTvzsT6ohi1hgD4b2Oo52ZPxVwsrBcpLgutD649jZvHbVDtFIfPizK6WAfrF/W9KpQ3bl29hIxFAcBHS8Su2dukYGug4Uj2jD2afD4wxpk6YNoDMt4rmN4bF0A1hvJWSutu/Jm0vTFNbOwQNACmR9hbxbpduTGVY18K0LI40EoZtUR7bdJrBlcWdWAaP+HvIixjAViFNQOkHEbYNelon+C5XOHmRzBgUaFT6Uz9MS6UNc7GdQnLnqIpjQ3gG9xT3HxGAVESd9tyrS9b6Xbcn7j2RiildUrvpvT3ZVlfxrUTS+4aITWrnHsfjxcdzv8BUEfQDmwtbkP9BbzRlOWZfLhUy3V/A6Bsj518nFyUm0t7AeFNFdyfL6ZlK2+ErcbpRRHp4MN8fGxMn+8X3jiUa9p6/DZCDxk6/gEjygZpONHjZgAAAABJRU5ErkJggg=="
# Мина: та же иконка, что прислал пользователь (dist/mine.png), перекрашена
# в золото #FFD669, как headshot. PNG base64, декодируется в память.
const MINE_PNG := "iVBORw0KGgoAAAANSUhEUgAAACAAAAAaCAYAAADWm14/AAADk0lEQVR4nK2XSYxNURCGv/vefU3Mc3QbYx5CEFZEiCAS00LCho2V2BM740IsSCwltmKKsGOBiMQCMUUTEjMxTzE83a/7SnX+4jh9X78mKjm5956h6j91/qpTN8kaNxSBFn6LfY8HpgJTgLHACGAw0BfoDhTIlwz4AnwEXgGPgXvALbW7QCW0lWSNG+ylB7AaWCbDZqgZ+AC8Ad4C76TYDHwDmgLgBroO6Ab0BHoDA4CBan2AEvAJuAmcAg6ZLgOwHNgl5eeAS0L6AvjB/5GuQD0wCZgNzBfILQbAdrcKOJ+zMJW7E6A1aObqPEk031um+aHbXRYCR8zAdmC9zvgi8DJYUKmyG2tdBBAdhXnrO1COOBVvqAGYCywFdjgHRgPzRLD7wCOd2QRgFjAZGKVz7anzzpOKztn48gC4DVyWzkxkNlJ/Bs5af5ITBeaNzSKP8eKtlN2Xdz5rp01yL3J3SRvoBQxRJA2Tnn4CZVw7ENgqpjJekrKNwDo9bwCvg8lLgHFqvcR4PwJz/1cBtjVHgavB2kHANGCPQO4X6GZX4OR6CDxTWDnRZgLHgeH8nZwXud+LnMaZ5/Kmew7nQNu7jJrbFsgrT4F9cmc5SkA2P5QwMlpF1MPAQa233HFGOt0WIQA/y1/ogBlyZSUynkUgWqPxVo0ZZ8YIfK6NQrQLX1jSmBEtlkxjxeA7rZIfygJf1BzPJ3+giSVTGja5o8yYSlGLlP1Qpkz0/VhzPKIyvR+Lckq7BFagYzFlaxXLdfKMhdMaRUqikLTUulPAS2qW67flHOsfkkQcaDceuHyOQuiaznYo8ESXi4UYCtGxYvt1OiFpjfEs2MGFoL+gBPVV124iXffUHLzr+GcAITH9uPyCaRZJy0GfX1z+XVPSzkySwpZoZx4JxQjsX0laYzzceRxmPZSOewcgXTrtibSG8XDn3uf3R73Y3qA+D73YaIdRUKhh3BQuAhYHRpql0O50FA2TBKpFYwZuhaLDOdRpDyR6Wh13MjBkCWmlakcrJqZLeUkJpxHYq74TQH+ts1ywtZonkpw84FlvE7BbLE/VrFAZGcwN6wGUIb+pqC0rednYRNWZ7UAUqrlGScXPv+3ulnEPv5AbFfXVyXhF756Gh0Xe7RBApqcVFcYBu1a94rExe5pyG/Pi07xjfc4dv3isz+qLK3kXkbs7FtuZKT2tfG/lmYVaVSJV2YQ1K3BMh/1f5HLgJ6ayECbydrPSAAAAAElFTkSuQmCC"
var _counter_enabled: bool = false
var _feed_enabled: bool = false
var _streak_enabled: bool = false
var _skywatch_enabled: bool = false
var _hud_visible: bool = true
var _font_size: int = 16
var _anchor: String = "top_left"
var _offset: Vector2 = Vector2(10, 90)
var _feed_root: VBoxContainer = null
var _cfg_mtime: int = 0
var _cfg_check_cd: float = 0.0
var _kills: int = 0
var _alive_cnt: int = 0
var _nomad_cnt: int = 0
var _current_streak: int = 0
var _best_streak: int = 0
var _best_kill_distance: float = 0.0
var _show_kill_distance: bool = true
var _longshot_distance_meters: int = 100
var _agents: Dictionary = {}
var _pending: Array[int] = []
var _rows: Array = []
var _ticker := Hud.Ticker.new()
var _was_shelter: bool = false
var _scene_ref: Node = null
var _iface: Node = null
var _hooks: Node = null
var _hud_stack: VBoxContainer = null
var _info_spacer: Control = null
var _counter_label: Label = null
var _skywatch_label: Label = null
var _hud: Control = null
var _last_skywatch_sig := ""
# Текст SkyWatch валиден: единственный источник правды для видимости —
# _apply_visibility читает этот флаг, сама запись текста видимость не трогает.
var _skywatch_ready: bool = false
# Стиль HUD применён из ванильного источника: пока его нет, не залипаем на фолбэке.
var _styled_from_source: bool = false
var _feed_bg_color: Color = Color(0, 0, 0, 0.5)
var _feed_corner_radius: int = 10
var _feed_anchor: String = "top_left"
var _feed_offset: Vector2 = Vector2(Hud.HUD_X, 113.0)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# Счётчик, SkyWatch и лента — один стек: общий X и авто-раскладка по Y,
	# поэтому фид не может наехать на SkyWatch при любом размере/якоре.
	_hud_stack = VBoxContainer.new()
	_hud_stack.name = "VTKHUDStack"
	_hud_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_stack.add_theme_constant_override("separation", 0)
	_hud_stack.size_flags_horizontal = Control.SIZE_FILL
	_hud_stack.custom_minimum_size = Vector2(Hud.STACK_WIDTH, 0.0)
	add_child(_hud_stack)
	_counter_label = Label.new()
	_counter_label.name = "VTKKillCounter"
	_counter_label.text = ""
	_counter_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_counter_label.size_flags_horizontal = Control.SIZE_FILL
	_hud_stack.add_child(_counter_label)
	_info_spacer = Control.new()
	_info_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_stack.add_child(_info_spacer)
	_skywatch_label = Label.new()
	_skywatch_label.name = "VTKSkyWatch"
	_skywatch_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skywatch_label.size_flags_horizontal = Control.SIZE_FILL
	_hud_stack.add_child(_skywatch_label)
	_feed_root = VBoxContainer.new()
	_feed_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed_root.add_theme_constant_override("separation", 2)
	_feed_root.size_flags_horizontal = Control.SIZE_FILL
	_feed_root.custom_minimum_size = Vector2(Hud.STACK_WIDTH, 0.0)
	add_child(_feed_root)
	_bind_hud()
	_apply_fonts()
	_place_hud()
	call_deferred("_bind_hud")
	call_deferred("_place_hud")
	set_process(false)
	visible = false
	get_tree().node_added.connect(_on_node_added)
	_connect_hooks()

# Ванильный HUD нужен только как источник стиля и признак видимости (инвентарь,
# переходы, ElegantHUD): сами лейблы живут в нашем стеке, а не в HUD.
func _bind_hud() -> void:
	if _hud != null and is_instance_valid(_hud):
		_apply_fonts()
		return
	var hud := get_node_or_null(Paths.HUD) as Control
	if hud == null:
		return
	_hud = hud
	_apply_fonts()

func _hud_shown() -> bool:
	return _hud != null and is_instance_valid(_hud) and _hud.is_visible_in_tree()

func _style_source() -> Label:
	if _hud == null or not is_instance_valid(_hud):
		return null
	var map_label := _hud.get_node_or_null("Info/Map")
	if map_label is Label:
		return map_label as Label
	var fps := _hud.get_node_or_null("Info/FPS")
	if fps != null:
		var frames = fps.get_node_or_null("Frames")
		for child in fps.get_children():
			if child is Label and child != frames:
				return child as Label
		if frames is Label:
			return frames as Label
	return null

# Шрифт и размер счётчика/SkyWatch берём только из ванильного HUD (Info/Map,
# Info/FPS). Пока источника нет, не навязываем Лору и не фиксируем оверрайд:
# дождёмся HUD и переприменим стиль. Размер килфида на эти строки не влияет.
func _hud_font() -> Font:
	var src := _style_source()
	if src != null:
		return src.get_theme_font("font")
	return null

func _hud_font_size() -> int:
	var src := _style_source()
	if src != null:
		var sz := src.get_theme_font_size("font_size")
		if sz > 0:
			return sz
	return 16

func _apply_font_to(label: Label) -> void:
	if label == null:
		return
	var font := _hud_font()
	if font != null:
		label.add_theme_font_override("font", font)

func _apply_hud_label_style(label: Label) -> void:
	if label == null:
		return
	var src := _style_source()
	_apply_font_to(label)
	if src != null:
		_styled_from_source = true
		label.add_theme_color_override("font_color", src.get_theme_color("font_color"))
		label.add_theme_color_override("font_outline_color", src.get_theme_color("font_outline_color"))
		label.add_theme_color_override("font_shadow_color", src.get_theme_color("font_shadow_color"))
		label.add_theme_constant_override("outline_size", src.get_theme_constant("outline_size"))
		label.add_theme_constant_override("shadow_offset_x", src.get_theme_constant("shadow_offset_x"))
		label.add_theme_constant_override("shadow_offset_y", src.get_theme_constant("shadow_offset_y"))
		label.add_theme_constant_override("shadow_outline_size", src.get_theme_constant("shadow_outline_size"))
	else:
		# Пока HUD нет: безопасный ванильный белый, без привязки к теме/Лоре.
		label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
		label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 1.0))
		label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 1.0))
		label.add_theme_constant_override("outline_size", 0)
		label.add_theme_constant_override("shadow_offset_x", 1)
		label.add_theme_constant_override("shadow_offset_y", 1)
		label.add_theme_constant_override("shadow_outline_size", 1)
		Log.log("HUD style: source missing, using vanilla-safe fallback")
	var fs := _hud_font_size()
	label.add_theme_font_size_override("font_size", fs)
	label.custom_minimum_size.y = Hud.row_height(float(fs))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _place_skywatch_label() -> void:
	if _info_spacer == null or not is_instance_valid(_info_spacer):
		return
	var counter_h: float = Hud.row_height(float(_hud_font_size()))
	var stack_top: float = _stack_top()
	var y := _skywatch_y()
	var spacer_h := Hud.ROW_GAP
	if stack_top >= 0.0:
		spacer_h = Hud.spacer_height(y, stack_top, counter_h)
	if not is_equal_approx(_info_spacer.custom_minimum_size.y, spacer_h):
		_info_spacer.custom_minimum_size.y = spacer_h

func _stack_top() -> float:
	if _hud_stack == null or not is_instance_valid(_hud_stack):
		return Hud.COUNTER_Y
	# Для якорей top_* offset_top — это верх стека; для bottom_* он отрицателен,
	# а точный верх зависит от высоты. В этом случае привязываем SkyWatch к низу
	# счётчика, а не к позиции ванильного Info (Info живёт у верхнего края экрана).
	var l := Hud.anchor_layout(_anchor)
	if int(l["sy"]) < 0:
		return -1.0
	return float(_hud_stack.offset_top)

# Info — GridContainer в (32, 32) с одной колонкой: Map в первой строке,
# FPS во второй (если Map скрыт, FPS поднимается на первую). Координаты детей
# локальные для Info, поэтому считаем в координатах HUD по высоте строк.
func _skywatch_y() -> float:
	var counter_h: float = Hud.row_height(float(_hud_font_size()))
	var stack_top: float = _stack_top()
	var counter_bottom: float = (stack_top if stack_top >= 0.0 else Hud.COUNTER_Y) + counter_h
	if stack_top < 0.0 or _hud == null or not is_instance_valid(_hud):
		return counter_bottom + Hud.ROW_GAP
	var info := _hud.get_node_or_null("Info")
	if info == null:
		return counter_bottom + Hud.ROW_GAP
	var hud_y: float = (_hud as Control).get_global_position().y
	var info_y: float = (info as Control).get_global_position().y - hud_y
	var map := info.get_node_or_null("Map") as Control
	var fps := info.get_node_or_null("FPS") as Control
	var map_vis := map != null and map.visible
	var fps_vis := fps != null and fps.visible
	var label_h: float = Hud.row_height(float(_hud_font_size()))
	if map != null:
		label_h = maxf(label_h, map.get_combined_minimum_size().y)
	var pitch: float = label_h + maxf(4.0, float(info.get_theme_constant("v_separation")))
	var map_bottom: float = info_y + label_h
	var fps_bottom: float = info_y + (pitch if map_vis else 0.0) + label_h
	return Hud.skywatch_y(map_vis, fps_vis, map_bottom, fps_bottom, counter_bottom, Hud.ROW_GAP)

func _connect_hooks() -> void:
	if _hooks != null and is_instance_valid(_hooks):
		return
	var p = get_node_or_null(Paths.UI_ROOT)
	if p == null:
		Log.warn_once(Paths.UI_ROOT, "kill feed: VTKUI autoload missing")
		return
	var h = Paths.hooks_node(p)
	if h == null or not h.has_signal("kill_event"):
		Log.warn_once(Paths.UI_ROOT + "/" + Paths.HOOKS, "kill feed: VTKHooks.kill_event missing")
		return
	_hooks = h
	h.connect("kill_event", Callable(self, "_on_kill_event"))
	if h.has_signal("player_died"):
		h.connect("player_died", Callable(self, "_on_player_died"))
	if h.has_signal("new_game_started"):
		h.connect("new_game_started", Callable(self, "_on_new_game"))
func _place_hud() -> void:
	if _hud_stack == null or not is_instance_valid(_hud_stack):
		return
	Hud.place_block(_hud_stack, _anchor, float(_offset.x), float(_offset.y))
	_hud_stack.custom_minimum_size = Vector2(Hud.STACK_WIDTH, 0.0)
	_place_skywatch_label()
	_place_feed()

func _place_feed() -> void:
	if _feed_root == null or not is_instance_valid(_feed_root):
		return
	_feed_root.custom_minimum_size = Vector2(Hud.STACK_WIDTH, 0.0)
	var fx := float(_feed_offset.x)
	var fy := float(_feed_offset.y)
	if _feed_anchor == "top_left" and _anchor == "top_left":
		var min_y := _hud_stack_top() + Hud.row_height(float(_hud_font_size())) + _info_spacer.custom_minimum_size.y
		if _skywatch_enabled and _skywatch_ready:
			min_y += Hud.row_height(float(_hud_font_size())) + Hud.FEED_GAP
		else:
			min_y += Hud.FEED_GAP
		fy = maxf(fy, min_y)
	Hud.place_block(_feed_root, _feed_anchor, fx, fy)

func _hud_stack_top() -> float:
	if _hud_stack == null or not is_instance_valid(_hud_stack):
		return float(_offset.y)
	return float(_hud_stack.offset_top)

func _any_enabled() -> bool:
	return _counter_enabled or _feed_enabled or _streak_enabled or _skywatch_enabled

func set_enabled(v: bool) -> void:
	configure(v, v, v)

func configure(counter: bool, feed: bool, streak: bool) -> void:
	_counter_enabled = counter
	_feed_enabled = feed
	_streak_enabled = streak
	var any := _any_enabled()
	visible = any
	set_process(any)
	if not any:
		clear()
		_current_streak = 0
		_best_kill_distance = 0.0
	else:
		_connect_hooks()
		_bind_hud()
		var current := get_tree().current_scene
		_scene_ref = current
		_reseed()
	_apply_visibility()
	_place_hud()
	_apply_texts()

func set_skywatch_enabled(v: bool) -> void:
	_skywatch_enabled = v
	var any := _any_enabled()
	visible = any
	set_process(any)
	if any:
		_bind_hud()
	_apply_visibility()
	_apply_texts()

func set_hud_visible(v: bool) -> void:
	_hud_visible = v
	_apply_visibility()
	_apply_texts()

func apply_feed_style(color_hex: String, alpha: float, corner_radius: int) -> void:
	var c := Color.from_string("#" + color_hex.strip_edges().trim_prefix("#"), Color(0, 0, 0, 1))
	c.a = clampf(alpha, 0.0, 1.0)
	_feed_bg_color = c
	_feed_corner_radius = clampi(corner_radius, 0, 24)
	_refresh_feed_styles()

func _refresh_feed_styles() -> void:
	for e in _rows:
		var n = e.get("node")
		if n is PanelContainer:
			(n as PanelContainer).add_theme_stylebox_override("panel", _feed_style())

func _feed_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = _feed_bg_color
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 0.0
	sb.content_margin_bottom = 0.0
	sb.corner_radius_top_left = _feed_corner_radius
	sb.corner_radius_top_right = _feed_corner_radius
	sb.corner_radius_bottom_left = _feed_corner_radius
	sb.corner_radius_bottom_right = _feed_corner_radius
	return sb

func _apply_visibility() -> void:
	var show := _hud_visible and not _is_loading() and _hud_shown()
	# Если источник ванильного стиля появился позже, переприменяем стиль:
	# раньше HUD залипал на фолбэке до нажатия F2.
	if show and not _styled_from_source and _style_source() != null:
		_apply_fonts()
	var counter_vis := show and _counter_enabled and not _was_shelter
	# SkyWatch в убежище остаётся (там строка без погоды), поэтому от
	# _was_shelter не зависит; видимость пишется только здесь.
	var skywatch_vis := show and _skywatch_enabled and _skywatch_ready
	var feed_vis := show and (_feed_enabled or _streak_enabled)
	if _counter_label != null and is_instance_valid(_counter_label):
		# Держим слот счётчика в раскладке: SkyWatch позиционируется от его низа,
		# а в убежище счётчик скрывается, но не должен сдвигать SkyWatch вверх.
		_counter_label.visible = show and _counter_enabled
		_counter_label.modulate.a = 1.0 if counter_vis else 0.0
	if _info_spacer != null and is_instance_valid(_info_spacer):
		# Распорка очищает место под ванильный Info (Map/FPS) даже когда SkyWatch выключен.
		_info_spacer.visible = show
	if _skywatch_label != null and is_instance_valid(_skywatch_label):
		_skywatch_label.visible = skywatch_vis
	if _feed_root != null and is_instance_valid(_feed_root):
		_feed_root.visible = feed_vis
func apply_layout(anchor: String, offset_x: int, offset_y: int, font_size: int, feed_anchor: String = "top_left", feed_offset_x: int = 33, feed_offset_y: int = 113) -> void:
	_anchor = anchor
	_offset = Vector2(offset_x, offset_y)
	_feed_anchor = feed_anchor
	_feed_offset = Vector2(feed_offset_x, feed_offset_y)
	var fs := clampi(font_size, 12, 32)
	if fs != _font_size and not _rows.is_empty():
		clear()
	_font_size = fs
	_bind_hud()
	_place_hud()
	_apply_fonts()
	_place_skywatch_label()
	_apply_visibility()
	_apply_texts()
func _apply_fonts() -> void:
	_apply_hud_label_style(_counter_label)
	_apply_hud_label_style(_skywatch_label)

func _apply_stats_visibility() -> void:
	_apply_visibility()
func apply_distance_settings(show_kill_distance: bool, longshot_distance_meters: int) -> void:
	_show_kill_distance = show_kill_distance
	_longshot_distance_meters = clampi(longshot_distance_meters, 75, 150)
func _apply_texts() -> void:
	if _counter_label != null and is_instance_valid(_counter_label):
		_counter_label.text = KC.counter_text(_kills, _alive_cnt, _nomad_cnt)
		_apply_hud_label_style(_counter_label)
	_update_skywatch_text()
	_apply_visibility()
func _update_skywatch_text() -> void:
	if _skywatch_label == null or not is_instance_valid(_skywatch_label):
		_bind_hud()
		if _skywatch_label == null or not is_instance_valid(_skywatch_label):
			return
	# Здесь только текст и флаг готовности: видимостью управляет исключительно
	# _apply_visibility, иначе два писателя чередуются и SkyWatch мигает.
	if not _skywatch_enabled or not _hud_visible:
		_skywatch_ready = false
		return
	var sim := get_node_or_null(SIM_PATH)
	var st: Dictionary = LineFormat.sim_state(sim)
	if st.is_empty():
		_skywatch_ready = false
		return
	var iface := _get_iface()
	var eq: Node = iface.get_node_or_null("Equipment") if iface != null else null
	var level := LineFormat.watch_level_of(eq)
	# В убежище та же строка, но без сегмента погоды.
	var text := LineFormat.format_line(str(st.get("weather", "Neutral")), bool(st.get("winter", false)), int(st.get("day", 1)), level, float(st.get("time", 0.0)), str(st.get("weekday", "")), not _in_shelter())
	if text != _last_skywatch_sig:
		_last_skywatch_sig = text
		_skywatch_label.text = text
	_apply_hud_label_style(_skywatch_label)
	_place_skywatch_label()
	_skywatch_ready = true

func _on_node_added(node: Node) -> void:
	if node != null and str(node.get_path()) == Paths.HUD:
		_hud = node as Control
		_bind_hud()
		call_deferred("_apply_fonts")
	if not _any_enabled():
		return
	_pending.append(node.get_instance_id())
func _drain_pending() -> void:
	if _pending.is_empty():
		return
	for id in _pending:
		_deferred_check(id)
	_pending.clear()
func _deferred_check(node_id: int) -> void:
	if not _any_enabled():
		return
	var n := instance_from_id(node_id)
	if n == null or not is_instance_valid(n) or not n.is_inside_tree():
		return
	var kind := KC.agent_kind(n)
	if kind != "":
		_agents[node_id] = kind
func _reseed() -> void:
	_agents.clear()
	if _scene_ref == null:
		return
	_scan(_scene_ref)
func _scan(n: Node) -> void:
	var kind := KC.agent_kind(n)
	if kind != "":
		_agents[n.get_instance_id()] = kind
	for c in n.get_children():
		_scan(c)
func _get_iface() -> Node:
	if _iface != null and is_instance_valid(_iface):
		return _iface
	var root = get_tree().root
	_iface = root.get_node_or_null(Paths.INTERFACE)
	return _iface
func _get_hooks() -> Node:
	return _hooks
func _in_shelter() -> bool:
	return Hud.in_shelter(_get_iface())

# Признаки загрузки: экран Loader/Screen виден (он показывается анимацией ещё
# до смены сцены, поэтому проверка имени current_scene одна его не ловит) или
# флаг перехода gameData.isTransitioning. Проверка имени сцены — запасной
# вариант для переходных сцен без экрана.
func _is_loading() -> bool:
	var loader := get_node_or_null(Paths.LOADER)
	if loader != null:
		var screen := loader.get_node_or_null("Screen")
		if screen != null and screen.visible:
			return true
	var iface := _get_iface()
	if iface != null:
		var gd = iface.get("gameData")
		if gd != null and bool(gd.get("isTransitioning")):
			return true
	var scene := get_tree().current_scene
	if scene == null:
		return false
	var scene_name := String(scene.name).to_lower()
	if scene_name == "transition" or scene_name == "loading":
		return true
	var scene_path := String(scene.scene_file_path).to_lower()
	return scene_path.ends_with("/transition.tscn") or scene_path.find("/loading") != -1
func _reset_counters() -> void:
	_kills = 0
	_alive_cnt = 0
	_nomad_cnt = 0
	var hooks = _get_hooks()
	if hooks != null and is_instance_valid(hooks) and hooks.has_method("reset_kills"):
		hooks.reset_kills()
func _tick() -> void:
	var hooks = _get_hooks()
	if hooks != null and is_instance_valid(hooks) and hooks.has_method("get_kill_count"):
		_kills = hooks.get_kill_count()
	_alive_cnt = 0
	_nomad_cnt = 0
	var stale: Array = []
	for iid in _agents.keys():
		var a = instance_from_id(iid)
		if a == null or not is_instance_valid(a):
			stale.append(iid)
			continue
		if bool(a.get("dead")):
			continue
		if not ("active" in a) or not bool(a.get("active")):
			continue
		if _agents[iid] == "nomad":
			_nomad_cnt += 1
		else:
			_alive_cnt += 1
	for iid in stale:
		_agents.erase(iid)
	_apply_texts()
func _on_kill_event(ev: Dictionary) -> void:
	if not _any_enabled() or _was_shelter:
		return
	if _feed_enabled:
		_add_row(ev)
	if _streak_enabled:
		var was_player := str(ev.get("killer_kind", "")) == "player"
		var prev := _current_streak
		var res := streak_after_event(_current_streak, _best_streak, ev)
		_current_streak = int(res["current"])
		_best_streak = int(res["best"])
		if was_player and _current_streak > prev and (_current_streak % 5) == 0:
			_add_note(str(_current_streak) + " kill streak")
	if _streak_enabled and str(ev.get("killer_kind", "")) == "player":
		var lr := longest_kill_event(_best_kill_distance, float(ev.get("distance", -1.0)), float(_longshot_distance_meters), true)
		_best_kill_distance = float(lr["best"])
		var msg := str(lr["message"])
		if msg != "":
			_add_note(msg)
func _on_player_died() -> void:
	if _streak_enabled:
		_current_streak = 0
	_best_kill_distance = 0.0
	_apply_texts()
func _on_new_game() -> void:
	_current_streak = 0
	_best_kill_distance = 0.0
func _add_row(ev: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	row.custom_minimum_size.y = Hud.row_height(_font_size)
	for seg in segments(ev, _show_kill_distance):
		if seg.has("text"):
			var lbl := Label.new()
			lbl.text = str(seg["text"])
			lbl.add_theme_font_size_override("font_size", _font_size)
			lbl.add_theme_color_override("font_color", seg["color"])
			var hud := _hud_font()
			if hud != null:
				lbl.add_theme_font_override("font", hud)
			row.add_child(lbl)
		else:
			_add_icon(row, str(seg["icon"]), ev)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.add_theme_stylebox_override("panel", _feed_style())
	panel.add_child(row)
	_feed_root.add_child(panel)
	var dropped: Array = push_entry(_rows, {"node": panel, "age": 0.0}, MAX_ROWS)
	for old in dropped:
		var n = old.get("node")
		if n != null and is_instance_valid(n):
			n.queue_free()
	_place_hud()
func _add_note(text: String) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	row.custom_minimum_size.y = Hud.row_height(_font_size)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", _font_size)
	lbl.add_theme_color_override("font_color", HS_GOLD)
	var hud_font = _hud_font()
	if hud_font != null:
		lbl.add_theme_font_override("font", hud_font)
	row.add_child(lbl)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.add_theme_stylebox_override("panel", _feed_style())
	panel.add_child(row)
	_feed_root.add_child(panel)
	var dropped: Array = push_entry(_rows, {"node": panel, "age": 0.0}, MAX_ROWS)
	for old in dropped:
		var n = old.get("node")
		if n != null and is_instance_valid(n):
			n.queue_free()
	_place_hud()
func _add_icon(row: HBoxContainer, icon: String, ev: Dictionary) -> void:
	if icon == "weapon":
		var w := str(ev.get("weapon", ""))
		var tex := _weapon_texture(w)
		if tex != null:
			_add_tex(row, tex, 4.0)
			return
		if w != "":
			var wl := Label.new()
			wl.text = w
			wl.add_theme_font_size_override("font_size", _font_size)
			wl.add_theme_color_override("font_color", GREY)
			var hud2 := _hud_font()
			if hud2 != null:
				wl.add_theme_font_override("font", hud2)
			row.add_child(wl)
		return
	if icon == "skull":
		var skull_lbl := Label.new()
		skull_lbl.text = "💀"
		skull_lbl.add_theme_font_size_override("font_size", _font_size)
		skull_lbl.add_theme_color_override("font_color", Color(0.9, 0.85, 0.7))
		var skull_font := _hud_font()
		if skull_font != null:
			skull_lbl.add_theme_font_override("font", skull_font)
		row.add_child(skull_lbl)
		return
	if icon == "mine":
		_add_tex(row, Surface.png_texture(MINE_PNG))
		return
	if icon == "grenade":
		_add_tex(row, Surface.svg_texture(GRENADE_SVG))
		return
	if icon == "hs":
		var tex := _hs_texture()
		if tex != null:
			_add_tex(row, tex)
			return
		var lbl := Label.new()
		lbl.text = "HS"
		lbl.add_theme_font_size_override("font_size", Hud.hs_fallback_size(_font_size))
		lbl.add_theme_color_override("font_color", HS_GOLD)
		var hud_hs := _hud_font()
		if hud_hs != null:
			lbl.add_theme_font_override("font", hud_hs)
		row.add_child(lbl)
func _add_tex(row: HBoxContainer, tex: Texture2D, width_mul: float = 1.0) -> void:
	if tex == null:
		return
	var iv := TextureRect.new()
	iv.texture = tex
	iv.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	iv.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	iv.custom_minimum_size = Vector2(Hud.icon_size(_font_size) * width_mul, Hud.icon_size(_font_size))
	iv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(iv)
func _hs_texture() -> Texture2D:
	return Surface.png_texture(HS_PNG)
func _weapon_texture(weapon: String) -> Texture2D:
	if weapon == "":
		return null
	var item = Items.item_by_name(weapon)
	if item == null:
		return null
	var ui = get_node_or_null(Paths.UI_ROOT)
	var icon = null
	if ui != null and ui.has_method("_item_icon"):
		icon = ui.call("_item_icon", item)
	if icon is Texture2D:
		return Picker.item_art(icon)
	if "icon" in item and item["icon"] is Texture2D:
		return Picker.item_art(item["icon"])
	return null
func clear() -> void:
	for e in _rows:
		var n = e.get("node")
		if n != null and is_instance_valid(n):
			n.queue_free()
	_rows.clear()
func _process(delta: float) -> void:
	var current := get_tree().current_scene
	var map_changed := current != _scene_ref
	_scene_ref = current

	_cfg_check_cd -= delta
	if _cfg_check_cd <= 0.0:
		_cfg_check_cd = 1.0
		_poll_config_file()
		_write_feed_log()
	_drain_pending()
	if not _any_enabled():
		return
	_apply_visibility()
	_place_skywatch_label()
	if map_changed:
		_reset_counters()
		_current_streak = 0
		clear()
		_apply_visibility()
	if not _ticker.step(delta):
		if _was_shelter:
			return
		if _rows.is_empty():
			return
		for e in _rows:
			e["age"] = float(e["age"]) + delta
		var i := 0
		while i < _rows.size():
			var e = _rows[i]
			var a := alpha_at(float(e["age"]))
			var n = e.get("node")
			if n != null and is_instance_valid(n):
				n.modulate.a = a
			if a <= 0.0:
				if n != null and is_instance_valid(n):
					n.queue_free()
				_rows.remove_at(i)
				continue
			i += 1
		return
	var in_shelter := _in_shelter()
	if in_shelter and not _was_shelter:
		_reset_counters()
		_current_streak = 0
		clear()
	_was_shelter = in_shelter
	var hdr_map_changed := map_changed
	if _was_shelter:
		_apply_texts()
		_update_skywatch_text()
		return
	if hdr_map_changed and _scene_ref != null:
		_reseed()
		_place_hud()
	_tick()
	_update_skywatch_text()
	if _rows.is_empty():
		return
	for e in _rows:
		e["age"] = float(e["age"]) + delta
	var i := 0
	while i < _rows.size():
		var e = _rows[i]
		var a := alpha_at(float(e["age"]))
		var n = e.get("node")
		if n != null and is_instance_valid(n):
			n.modulate.a = a
		if a <= 0.0:
			if n != null and is_instance_valid(n):
				n.queue_free()
			_rows.remove_at(i)
			continue
		i += 1


func _poll_config_file() -> void:
	var path := "user://MCM/vostok-toolkit/config.ini"
	var mt := FileAccess.get_modified_time(path)
	if mt == 0:
		return
	if mt == _cfg_mtime:
		return
	_cfg_mtime = mt
	var cf := ConfigFile.new()
	if not cf.load(path) == OK:
		return
	var a := "top_left"
	var dx := int(_offset.x)
	var dy := int(_offset.y)
	var fs := _font_size
	var fa := _feed_anchor
	var fdx := int(_feed_offset.x)
	var fdy := int(_feed_offset.y)
	var data = cf.get_value("Dropdown", "hud_anchor", {})
	if typeof(data) == TYPE_DICTIONARY and data.has("value"):
		a = str(data["value"])
	data = cf.get_value("Int", "hud_offset_x", {})
	if typeof(data) == TYPE_DICTIONARY and data.has("value"):
		dx = int(data["value"])
	data = cf.get_value("Int", "hud_offset_y", {})
	if typeof(data) == TYPE_DICTIONARY and data.has("value"):
		dy = int(data["value"])
	data = cf.get_value("Int", "feed_font_size", {})
	if typeof(data) == TYPE_DICTIONARY and data.has("value"):
		fs = int(data["value"])
	data = cf.get_value("Dropdown", "feed_anchor", {})
	if typeof(data) == TYPE_DICTIONARY and data.has("value"):
		fa = str(data["value"])
	data = cf.get_value("Int", "feed_offset_x", {})
	if typeof(data) == TYPE_DICTIONARY and data.has("value"):
		fdx = int(data["value"])
	data = cf.get_value("Int", "feed_offset_y", {})
	if typeof(data) == TYPE_DICTIONARY and data.has("value"):
		fdy = int(data["value"])
	if not Hud.ANCHOR_KEYS.has(a):
		a = "top_left"
	if not Hud.ANCHOR_KEYS.has(fa):
		fa = "top_left"
	_anchor = a
	_offset = Vector2(clampi(dx, -1000, 1000), clampi(dy, -1000, 1000))
	_font_size = clampi(fs, 12, 32)
	_feed_anchor = fa
	_feed_offset = Vector2(clampi(fdx, -1000, 1000), clampi(fdy, -1000, 1000))
	data = cf.get_value("Bool", "show_kill_distance", {})
	if typeof(data) == TYPE_DICTIONARY and data.has("value"):
		_show_kill_distance = bool(data["value"])
	data = cf.get_value("Int", "longshot_distance_meters", {})
	if typeof(data) == TYPE_DICTIONARY and data.has("value"):
		_longshot_distance_meters = clampi(int(data["value"]), 75, 150)
	_apply_fonts()
	_place_hud()

func _write_feed_log() -> void:
	var f := FileAccess.open("user://VTK_feed.log", FileAccess.WRITE)
	if f == null:
		return
	var stack_pos := Vector2.ZERO
	var stack_size := Vector2.ZERO
	if _hud_stack != null and is_instance_valid(_hud_stack):
		stack_pos = _hud_stack.position
		stack_size = _hud_stack.size
	f.store_string("anchor=%s offset=%s fs=%d stack.pos=%s stack.size=%s feed_rows=%d\n" % [_anchor, str(_offset), _font_size, str(stack_pos), str(stack_size), _rows.size()])
	f.close()

