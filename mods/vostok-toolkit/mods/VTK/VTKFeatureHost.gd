extends RefCounted
## Хост фич: владеет ленивыми узлами (хуки, телепорт, HUD) и их тумблерами.
## HUD теперь один блок VTKFeed, включающий счётчик, серию и ленту.

const Hooks := preload("res://mods/VTK/VTKHooks.gd")
const Travel := preload("res://mods/VTK/VTKTravel.gd")
const Feed := preload("res://mods/VTK/VTKFeed.gd")
const Hud := preload("res://mods/VTK/VTKHud.gd")
const Mines := preload("res://mods/VTK/VTKMines.gd")
const Razor := preload("res://mods/VTK/VTKRazor.gd")
const ConfigRec := preload("res://mods/VTK/VTKConfig.gd")

var _root: Node = null

var _hooks: Node = null
var _travel: Node = null
var _hud_node = null
var _hud_canvas = null
var _mines: Node = null
var _razor: Node = null

var _counter_enabled: bool = true
var _feed_enabled: bool = true
var _streak_enabled: bool = true
var _hud_anchor: String = "top_left"
var _hud_offset_x: int = ConfigRec.DEFAULTS["hud_offset_x"]
var _hud_offset_y: int = ConfigRec.DEFAULTS["hud_offset_y"]
var _feed_font_size: int = ConfigRec.DEFAULTS["feed_font_size"]
var _feed_anchor: String = ConfigRec.DEFAULTS["feed_anchor"]
var _feed_offset_x: int = ConfigRec.DEFAULTS["feed_offset_x"]
var _feed_offset_y: int = ConfigRec.DEFAULTS["feed_offset_y"]
var _show_kill_distance: bool = ConfigRec.DEFAULTS["show_kill_distance"]
var _longshot_distance_meters: int = ConfigRec.DEFAULTS["longshot_distance_meters"]
var _player_name: String = "Player"
var _npc_mines_enabled: bool = ConfigRec.DEFAULTS["npc_mines_enabled"]
var _npc_mine_radius: float = ConfigRec.DEFAULTS["npc_mine_radius"]
var _mine_smoke_enabled: bool = ConfigRec.DEFAULTS["mine_smoke_enabled"]
var _npc_razorwire_enabled: bool = ConfigRec.DEFAULTS["npc_razorwire_enabled"]
var _npc_razorwire_dps: int = ConfigRec.DEFAULTS["npc_razorwire_dps"]
var _skywatch_enabled: bool = ConfigRec.DEFAULTS["skywatch_enabled"]
var _hud_visible: bool = ConfigRec.DEFAULTS["hud_visible"]
var _feed_bg_color: String = str(ConfigRec.DEFAULTS["feed_bg_color"])
var _feed_bg_alpha: float = float(ConfigRec.DEFAULTS["feed_bg_alpha"])
var _feed_corner_radius: int = int(ConfigRec.DEFAULTS["feed_corner_radius"])

func _init(root: Node) -> void:
	_root = root

func _ensure_hooks() -> void:
	if _hooks != null and is_instance_valid(_hooks):
		return
	_hooks = Hooks.new()
	_root.add_child(_hooks)
	_hooks.set_player_name(_player_name)
	_wire_mines()

func travel() -> Node:
	_ensure_travel()
	if _travel == null or not is_instance_valid(_travel):
		return null
	return _travel

func set_equip(enabled: bool) -> void:
	if _hooks == null or not is_instance_valid(_hooks):
		return
	_hooks.set_equip_enabled(enabled)

func set_hud(counter: bool, feed: bool, streak: bool) -> void:
	_counter_enabled = counter
	_feed_enabled = feed
	_streak_enabled = streak
	_apply_hud()

func toggle_hud_visible() -> void:
	_hud_visible = not _hud_visible
	_apply_hud()

func set_hud_layout(anchor: String, offset_x: int, offset_y: int, font_size: int) -> void:
	_hud_anchor = anchor
	_hud_offset_x = offset_x
	_hud_offset_y = offset_y
	_feed_font_size = font_size
	_apply_hud()

func set_travel_unlocked(only: bool) -> void:
	var t := travel()
	if t != null:
		t.set_unlocked_only(only)
	if _root != null and _root.has_method("refresh_teleport_rows"):
		_root.call("refresh_teleport_rows")

func apply_config(c: ConfigRec) -> void:
	_counter_enabled = c.kill_counter_enabled
	_feed_enabled = c.kill_feed_enabled
	_streak_enabled = c.kill_streak_enabled
	_skywatch_enabled = c.skywatch_enabled
	_hud_visible = c.hud_visible
	_hud_anchor = c.hud_anchor
	_hud_offset_x = c.hud_offset_x
	_hud_offset_y = c.hud_offset_y
	_feed_font_size = c.feed_font_size
	_feed_anchor = c.feed_anchor
	_feed_offset_x = c.feed_offset_x
	_feed_offset_y = c.feed_offset_y
	_show_kill_distance = c.show_kill_distance
	_longshot_distance_meters = c.longshot_distance_meters
	_player_name = c.player_name
	_feed_bg_color = c.feed_bg_color
	_feed_bg_alpha = c.feed_bg_alpha
	_feed_corner_radius = c.feed_corner_radius
	if _hooks != null and is_instance_valid(_hooks):
		_hooks.set_player_name(_player_name)
		if _hooks.has_method("apply_season_config"):
			_hooks.call("apply_season_config")
	set_equip(c.auto_equip)
	set_travel_unlocked(c.tp_unlocked_shelters_only)
	_apply_hud()
	set_mines(c.npc_mines_enabled, c.npc_mine_radius, c.mine_smoke_enabled)
	set_razor(c.npc_razorwire_enabled, c.npc_razorwire_dps)

func set_mines(enabled: bool, radius: float, smoke: bool) -> void:
	_npc_mines_enabled = enabled
	_npc_mine_radius = radius
	_mine_smoke_enabled = smoke
	_ensure_mines()
	if _mines == null or not is_instance_valid(_mines):
		return
	_wire_mines()
	_mines.set_radius(radius)
	_mines.set_enabled(enabled)
	_mines.set_smoke(smoke)

func set_razor(enabled: bool, dps: int) -> void:
	_npc_razorwire_enabled = enabled
	_npc_razorwire_dps = dps
	_ensure_razor()
	if _razor == null or not is_instance_valid(_razor):
		return
	_razor.set_damage_rate(float(dps))
	_razor.set_enabled(enabled)

func _ensure_mines() -> void:
	if _mines != null and is_instance_valid(_mines):
		return
	_mines = Mines.new()
	_mines.name = "VTKMines"
	_root.add_child(_mines)
	_wire_mines()

func _ensure_razor() -> void:
	if _razor != null and is_instance_valid(_razor):
		return
	_razor = Razor.new()
	_razor.name = "VTKRazor"
	_root.add_child(_razor)

# Подписка через строки: _hooks типизирован Node, типизированного свойства
# сигнала у него нет, а connect/is_connected по имени работают и идемпотентны.
# bind_hooks нужен VTKMines, чтобы записать взвод в кольцо _blasts: хука на
# Mine.gd нет (skip-list модлоадера), поэтому срабатывание от NPC сообщает сам
# детектор.
func _wire_mines() -> void:
	if _hooks == null or not is_instance_valid(_hooks):
		return
	if _mines == null or not is_instance_valid(_mines):
		return
	if _mines.has_method("bind_hooks"):
		_mines.call("bind_hooks", _hooks)
	if not _hooks.has_signal("mine_detonated"):
		return
	var cb := Callable(_mines, "on_detonated")
	if not _hooks.is_connected("mine_detonated", cb):
		_hooks.connect("mine_detonated", cb)

func _ensure_travel() -> void:
	if _travel != null and is_instance_valid(_travel):
		return
	_travel = Travel.new()
	_root.add_child(_travel)

func _apply_hud() -> void:
	var any := _counter_enabled or _feed_enabled or _streak_enabled or _skywatch_enabled
	if any:
		_ensure_hud()
		if _hud_node != null and is_instance_valid(_hud_node):
			if _hud_node.has_method("set_hud_visible"):
				_hud_node.set_hud_visible(_hud_visible)
			if _hud_node.has_method("configure"):
				_hud_node.configure(_counter_enabled, _feed_enabled, _streak_enabled)
			if _hud_node.has_method("set_skywatch_enabled"):
				_hud_node.set_skywatch_enabled(_skywatch_enabled)
			if _hud_node.has_method("apply_layout"):
				_hud_node.apply_layout(_hud_anchor, _hud_offset_x, _hud_offset_y, _feed_font_size, _feed_anchor, _feed_offset_x, _feed_offset_y)
			if _hud_node.has_method("apply_distance_settings"):
				_hud_node.apply_distance_settings(_show_kill_distance, _longshot_distance_meters)
			if _hud_node.has_method("apply_feed_style"):
				_hud_node.apply_feed_style(_feed_bg_color, _feed_bg_alpha, _feed_corner_radius)
	else:
		if _hud_node != null and is_instance_valid(_hud_node):
			if _hud_node.has_method("configure"):
				_hud_node.configure(false, false, false)
			if _hud_node.has_method("set_skywatch_enabled"):
				_hud_node.set_skywatch_enabled(false)

func _ensure_hud() -> void:
	if _hud_node != null and is_instance_valid(_hud_node):
		return
	var tree := _root.get_tree()
	if tree == null:
		return
	if _hud_canvas == null or not is_instance_valid(_hud_canvas):
		_hud_canvas = CanvasLayer.new()
		_hud_canvas.name = "VTKKC_Canvas"
		_hud_canvas.layer = Hud.HUD_LAYER
		_hud_canvas.process_mode = Node.PROCESS_MODE_ALWAYS
		tree.root.add_child(_hud_canvas)
	if _hud_node == null or not is_instance_valid(_hud_node):
		_hud_node = Feed.new()
		# Имя — контрактный якорь для внешних наблюдателей (RTV Mini HUD ищет
		# ленту по пути /root/VTKKC_Canvas/VTKFeed). Без него Godot даёт
		# сгенерированное @Control@N, которое меняется от запуска к запуску.
		_hud_node.name = "VTKFeed"
		_hud_canvas.add_child(_hud_node)