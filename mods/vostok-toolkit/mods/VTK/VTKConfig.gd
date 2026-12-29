extends RefCounted
# Типизированный срез MCM-конфига: 24 ключа. Дефолты живут в DEFAULTS, и его
# читают объявления полей, регистрация VTKMCMBridge и тест. Разбор - read(), он
# держит прежнюю семантику _mcm_key_val: приоритет d["value"] внутри словаря,
# иначе примитив, иначе дефолт.

const Loc = preload("res://mods/VTK/VTKLoc.gd")
const Hud = preload("res://mods/VTK/VTKHud.gd")

# Единственный источник дефолтов: объявления полей, регистрация MCM и тест
# читают этот словарь. "language" берётся из Loc.DEFAULT: константа чужого
# скрипта внутри const-словаря компилируется в 4.6.3 (проверено на стенде:
# опечатка в имени члена там падает Parse Error, то есть проверка настоящая),
# а литерал "en" второй раз не нужен.
const DEFAULTS := {
	"key_ui_toggle": KEY_F3,
	"language": Loc.DEFAULT,
	"auto_equip": true,
	"debug_log": false,
	"tp_unlocked_shelters_only": false,
	"kill_counter_enabled": true,
	"kill_feed_enabled": true,
	"kill_streak_enabled": true,
	"player_name": "Player",
	"show_kill_distance": true,
	"longshot_distance_meters": 100,
	"hud_anchor": "top_left",
	"hud_offset_x": int(Hud.HUD_X),
	"hud_offset_y": int(Hud.COUNTER_Y),
	"feed_font_size": 16,
	"feed_anchor": "top_left",
	"feed_offset_x": int(Hud.HUD_X),
	"feed_offset_y": 113,
	"skywatch_enabled": true,
	"key_hud_toggle": KEY_F2,
	"hud_visible": true,
	"feed_bg_color": "000000",
	"feed_bg_alpha": 0.5,
	"feed_corner_radius": 10,
	"npc_mines_enabled": true,
	"npc_mine_radius": 1.5,
	"mine_smoke_enabled": true,
	"npc_razorwire_enabled": true,
	"npc_razorwire_dps": 3,
	"season_enabled": true,
	"season_start": "summer",
	"season_cycle_days": 30,
	"season_visuals": true,
}

# Те же числа, что в minRange/maxRange регистрации MCM. Кламп здесь, а не только
# в UI: config.ini правится руками, а MCM можно обойти.
const SEASON_MIN_DAYS := 1
const SEASON_MAX_DAYS := 120
# Итого: 1–5 м, шаг 0.5. 1 м — только стоящий вплотную, 5 м — среагирует на
# проходящего в коридоре.
const MINE_MIN_RADIUS := 1.0
const MINE_MAX_RADIUS := 5.0
# Урон от колючей проволоки по NPC: 1–5 HP/с шагом 1. Те же границы стоят в
# minRange/maxRange MCM, а config.ini правится руками - кламп и здесь тоже.
const RAZOR_MIN_DPS := 1
const RAZOR_MAX_DPS := 5
# Имя игрока в ленте: 15 символов хватает на видимую строку HUD, а больше
# плашка не тянет. Печатный ASCII - по правилу репозитория мод не локализуется.
const PLAYER_NAME_MAX := 15

var key_ui_toggle: int = DEFAULTS["key_ui_toggle"]
var language: String = DEFAULTS["language"]
var auto_equip: bool = DEFAULTS["auto_equip"]
var debug_log: bool = DEFAULTS["debug_log"]
var tp_unlocked_shelters_only: bool = DEFAULTS["tp_unlocked_shelters_only"]
var kill_counter_enabled: bool = DEFAULTS["kill_counter_enabled"]
var kill_feed_enabled: bool = DEFAULTS["kill_feed_enabled"]
var kill_streak_enabled: bool = DEFAULTS["kill_streak_enabled"]
var player_name: String = DEFAULTS["player_name"]
var show_kill_distance: bool = DEFAULTS["show_kill_distance"]
var longshot_distance_meters: int = DEFAULTS["longshot_distance_meters"]
var hud_anchor: String = DEFAULTS["hud_anchor"]
var hud_offset_x: int = DEFAULTS["hud_offset_x"]
var hud_offset_y: int = DEFAULTS["hud_offset_y"]
var feed_font_size: int = DEFAULTS["feed_font_size"]
var feed_anchor: String = DEFAULTS["feed_anchor"]
var feed_offset_x: int = DEFAULTS["feed_offset_x"]
var feed_offset_y: int = DEFAULTS["feed_offset_y"]
var skywatch_enabled: bool = DEFAULTS["skywatch_enabled"]
var key_hud_toggle: int = DEFAULTS["key_hud_toggle"]
var hud_visible: bool = DEFAULTS["hud_visible"]
var feed_bg_color: String = DEFAULTS["feed_bg_color"]
var feed_bg_alpha: float = DEFAULTS["feed_bg_alpha"]
var feed_corner_radius: int = DEFAULTS["feed_corner_radius"]
var npc_mines_enabled: bool = DEFAULTS["npc_mines_enabled"]
var npc_mine_radius: float = DEFAULTS["npc_mine_radius"]
var mine_smoke_enabled: bool = DEFAULTS["mine_smoke_enabled"]
var npc_razorwire_enabled: bool = DEFAULTS["npc_razorwire_enabled"]
var npc_razorwire_dps: int = DEFAULTS["npc_razorwire_dps"]
var season_enabled: bool = DEFAULTS["season_enabled"]
var season_start: String = DEFAULTS["season_start"]
var season_cycle_days: int = DEFAULTS["season_cycle_days"]
var season_visuals: bool = DEFAULTS["season_visuals"]


func read(cfg: ConfigFile) -> void:
	# ZERO в Keycode - «клавиши нет» (MCM не даёт осознанно выбрать ноль), а
	# не пользовательский выбор: поднимаем до дефолта, иначе у игроков со
	# старой установкой в merge попадёт ноль и окно останется без клавиши.
	var raw := int(_val(cfg, "Keycode", "key_ui_toggle", key_ui_toggle))
	key_ui_toggle = raw if raw != 0 else DEFAULTS["key_ui_toggle"]
	language = str(_val(cfg, "Dropdown", "language", Loc.get_lang()))
	auto_equip = bool(_val(cfg, "Bool", "auto_equip", auto_equip))
	debug_log = bool(_val(cfg, "Bool", "debug_log", debug_log))
	tp_unlocked_shelters_only = bool(_val(cfg, "Bool", "tp_unlocked_shelters_only", tp_unlocked_shelters_only))
	kill_counter_enabled = bool(_val(cfg, "Bool", "kill_counter_enabled", kill_counter_enabled))
	kill_feed_enabled = bool(_val(cfg, "Bool", "kill_feed_enabled", kill_feed_enabled))
	kill_streak_enabled = bool(_val(cfg, "Bool", "kill_streak_enabled", kill_streak_enabled))
	# Отдельный читатель, а не _val: _val намеренно отбрасывает строки, иначе
	# голая строка language затирала бы текущий язык.
	player_name = clean_player_name(_text(cfg, "String", "player_name", player_name))
	show_kill_distance = bool(_val(cfg, "Bool", "show_kill_distance", show_kill_distance))
	longshot_distance_meters = clampi(int(_val(cfg, "Int", "longshot_distance_meters", longshot_distance_meters)), 75, 150)
	hud_anchor = str(_val(cfg, "Dropdown", "hud_anchor", hud_anchor))
	if not Hud.ANCHOR_KEYS.has(hud_anchor):
		hud_anchor = "top_left"
	hud_offset_x = clampi(int(_val(cfg, "Int", "hud_offset_x", hud_offset_x)), -1000, 1000)
	hud_offset_y = clampi(int(_val(cfg, "Int", "hud_offset_y", hud_offset_y)), -1000, 1000)
	feed_font_size = clampi(int(_val(cfg, "Int", "feed_font_size", feed_font_size)), 12, 32)
	feed_anchor = str(_val(cfg, "Dropdown", "feed_anchor", feed_anchor))
	if not Hud.ANCHOR_KEYS.has(feed_anchor):
		feed_anchor = "top_left"
	feed_offset_x = clampi(int(_val(cfg, "Int", "feed_offset_x", feed_offset_x)), -1000, 1000)
	feed_offset_y = clampi(int(_val(cfg, "Int", "feed_offset_y", feed_offset_y)), -1000, 1000)
	skywatch_enabled = bool(_val(cfg, "Bool", "skywatch_enabled", skywatch_enabled))
	var raw_ht := int(_val(cfg, "Keycode", "key_hud_toggle", key_hud_toggle))
	key_hud_toggle = raw_ht if raw_ht != 0 else int(DEFAULTS["key_hud_toggle"])
	hud_visible = bool(_val(cfg, "Bool", "hud_visible", hud_visible))
	feed_bg_color = str(_val(cfg, "String", "feed_bg_color", feed_bg_color))
	feed_bg_alpha = clampf(float(_val(cfg, "Float", "feed_bg_alpha", feed_bg_alpha)), 0.0, 1.0)
	feed_corner_radius = clampi(int(_val(cfg, "Int", "feed_corner_radius", feed_corner_radius)), 0, 24)
	npc_mines_enabled = bool(_val(cfg, "Bool", "npc_mines_enabled", npc_mines_enabled))
	var r = _val(cfg, "Float", "npc_mine_radius", null)
	if r == null:
		r = _val(cfg, "Int", "npc_mine_radius", npc_mine_radius)
	npc_mine_radius = clampf(float(r), MINE_MIN_RADIUS, MINE_MAX_RADIUS)
	mine_smoke_enabled = bool(_val(cfg, "Bool", "mine_smoke_enabled", mine_smoke_enabled))
	npc_razorwire_enabled = bool(_val(cfg, "Bool", "npc_razorwire_enabled", npc_razorwire_enabled))
	npc_razorwire_dps = clampi(int(_val(cfg, "Int", "npc_razorwire_dps", npc_razorwire_dps)), RAZOR_MIN_DPS, RAZOR_MAX_DPS)
	season_enabled = bool(_val(cfg, "Bool", "season_enabled", season_enabled))
	season_start = str(_val(cfg, "Dropdown", "season_start", season_start))
	season_cycle_days = clampi(int(_val(cfg, "Int", "season_cycle_days", season_cycle_days)), SEASON_MIN_DAYS, SEASON_MAX_DAYS)
	season_visuals = bool(_val(cfg, "Bool", "season_visuals", season_visuals))


static func _val(cfg: ConfigFile, section: String, key: String, fallback: Variant) -> Variant:
	if not cfg.has_section_key(section, key):
		return fallback
	var d = cfg.get_value(section, key, {})
	if typeof(d) == TYPE_DICTIONARY and d.has("value"):
		return d["value"]
	return d if typeof(d) in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT] else fallback

# Строковый читатель для полей, где строка - законное значение (ник). MCM пишет
# словарь с value, ручная правка config.ini - голую строку; всё остальное
# откатывается в fallback, чтобы Int/Bool в чужом ключе не стали текстом "42".
static func _text(cfg: ConfigFile, section: String, key: String, fallback: String) -> String:
	if not cfg.has_section_key(section, key):
		return fallback
	var d = cfg.get_value(section, key, "")
	if typeof(d) == TYPE_DICTIONARY:
		if not d.has("value"):
			return fallback
		return d["value"] if typeof(d["value"]) == TYPE_STRING else fallback
	return d if typeof(d) == TYPE_STRING else fallback

# Кламп живёт здесь, а не в UI: у LineEdit в MCM нет ограничения длины, а
# config.ini правится руками. Печатный ASCII (0x20..0x7E) - всё прочее (в том
# числе кириллица) выкидывается; обрезка после трима, чтобы пробел на 15-й
# позиции не остался хвостом.
static func clean_player_name(raw: String) -> String:
	var kept := ""
	for i in raw.length():
		var code := raw.unicode_at(i)
		if code >= 0x20 and code <= 0x7E:
			kept += String.chr(code)
	var name := kept.strip_edges()
	if name.length() > PLAYER_NAME_MAX:
		name = name.substr(0, PLAYER_NAME_MAX).strip_edges()
	return name if name != "" else str(DEFAULTS["player_name"])
