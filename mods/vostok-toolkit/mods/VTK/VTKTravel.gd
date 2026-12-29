extends Node
const Paths = preload("res://mods/VTK/VTKPaths.gd")
const Log = preload("res://mods/VTK/VTKLog.gd")
const GAME_DATA_RES := Paths.GAME_DATA
const CONTROLLER_PATH := Paths.CONTROLLER
const LOADER_PATH := Paths.LOADER
const SCENE_WAIT_FRAMES := 600
# Верхние границы ожиданий телепорта: кадры на вход/выход из кэширования карты
# и паузы после смены сцены. Ждём по флагу game_data.isCaching, а не по событию
# загрузчика; лимиты не дают зависнуть, если флаг не придёт.
const CACHE_ENTER_WAIT_FRAMES := 180
const CACHE_DRAIN_WAIT_FRAMES := 1800
const SCENE_SETTLE_SEC := 0.1
const MAP_SETTLE_SEC := 0.35
const TRADER_STAND_DISTANCE := 2.0
const FLOOR_PROBE_UP := 1.5
const FLOOR_PROBE_DOWN := 3.0
# Отложенный _ready() ванильного Trader ждёт randi_range(0, 4) секунд; через
# 5 секунд его CreateSupply() уже гарантированно выполнился.
const REMOTE_SUPPLY_SYNC_SEC := 5.0

const MAPS := [
	"Village", "Highway", "School", "Outpost",
	"Minefield", "Bridge", "Apartments", "Terminal", "Airfield"
]

const SHELTERS := [
	"Cabin", "Attic", "Classroom", "Tent", "Bunker", "Garage"
]

const TRADERS := [
	{"name": "Generalist", "map": "Village", "pos": Vector3(44.9, 0.4, 65.4)},
	{"name": "Doctor", "map": "School", "pos": Vector3(46.0, 9.0, 49.0)},
	{"name": "Gunsmith", "map": "Outpost", "pos": Vector3(106.1, 0.21, -140.0)},
	# Nomad Gatherings ставит Hunter случайно в одну из трёх точек Village:
	# (12, 0, -50), (67, 0, 20), (-3, 0, -140). Статической точки нет -
	# координаты берём только с живой активной ноды.
	{"name": "Hunter", "map": "Village"},
	# Driver появляется на Highway по событию (с 15 дня). Точная точка не
	# зафиксирована, поэтому используем живую активную ноду как у Hunter.
	{"name": "Driver", "map": "Highway"}
]

# Календарь из res://Events/List/*.tres и EventSystem.GetAvailableEvents():
# D1 Generalist, D2 Doctor, D10 Gunsmith (стационарные, уезжают на D30_Escape
# и возвращаются на D40_Return), D15 Driver по средам (17/24/31/38/45),
# D20 Gatherings по субботам при репутации >= 50 (Hunter - лидер сбора).
# В игре поля читаются из ресурсов событий, константы - фолбэк для стенда.
const TRADER_SCHEDULE := {
	"Generalist": {"event": "D1_Generalist", "day": 1, "weekday": "", "reputation": false, "stationary": true},
	"Doctor": {"event": "D2_Doctor", "day": 2, "weekday": "", "reputation": false, "stationary": true},
	"Gunsmith": {"event": "D10_Gunsmith", "day": 10, "weekday": "", "reputation": false, "stationary": true},
	"Driver": {"event": "D15_Driver", "day": 15, "weekday": "Wednesday", "reputation": false, "stationary": false},
	"Hunter": {"event": "D20_Gatherings", "day": 20, "weekday": "Saturday", "reputation": true, "stationary": false},
}

# Событийные трейдеры появляются только после работы EventSystem (5 с + 5 с у
# Gathering), поэтому телепорт к ним ждёт живую ноду, а если событие не
# стартовало - запускает его скрипт и ждёт повторно.
const EVENT_TRADERS := {"Hunter": "Gathering", "Driver": "Driver"}
const EVENT_TRADER_WAIT_SEC := 11.0
const EVENT_TRADER_POLL_SEC := 0.2
# Порог срабатывания Bus.Detection(): автобус тормозит и открывает дверь,
# оказавшись в 10 м от ноды из группы Stop.
const BUS_STOP_PROXIMITY := 10.0

var game_data: Resource = null
var unlocked_only: bool = false
var _busy: bool = false
var _look_at: Vector3 = Vector3.ZERO
var _has_look_at: bool = false
var _remote_trader: Node = null


func _ready() -> void:
	game_data = load(GAME_DATA_RES)
	process_mode = Node.PROCESS_MODE_ALWAYS


func travel_to_map(map_name: String) -> void:
	if not MAPS.has(map_name):
		_message("Unknown map: " + map_name, Color.RED)
		return
	_teleport_internal(map_name, null)


func travel_to_shelter(shelter_name: String) -> void:
	if not SHELTERS.has(shelter_name):
		_message("Unknown shelter: " + shelter_name, Color.RED)
		return
	if unlocked_only and not is_shelter_unlocked(shelter_name):
		_message("Shelter not unlocked yet: " + shelter_name, Color.RED)
		return
	_teleport_internal(shelter_name, null)


func is_shelter_unlocked(shelter_name: String) -> bool:
	var loader := _loader()
	if loader != null and loader.has_method("CheckShelterState"):
		return bool(loader.CheckShelterState(shelter_name))
	return false


func travel_to_trader(entry: Dictionary) -> void:
	if entry == null or not entry.has("map"):
		return
	var tname := String(entry.get("name", ""))
	if EVENT_TRADERS.has(tname) and not trader_available_by_schedule(tname):
		_message(tname + " is not available now", Color.RED)
		return
	# Передаётся Callable, а не Vector3: живой трейдер появляется в дереве
	# только после смены сцены, поэтому точку обязательно считать после
	# загрузки и запуска события. Callable вызывается после _await_event_trader.
	_teleport_internal(String(entry["map"]), func(): return _trader_point(entry), tname)


func find_trader(trader_name: String) -> Node3D:
	# Так ищет сама игра: EventSystem.ActivateTrader() берёт get_nodes_in_group("Trader"),
	# а различает трейдеров по traderData.name (Interface.UpdateTraderInfo). Поиск по имени
	# ноды и суффиксу скрипта не работает — ноды так не называются.
	for n in get_tree().get_nodes_in_group("Trader"):
		if not (n is Node3D):
			continue
		var td = n.get("traderData")
		if td != null and String(td.get("name")) == trader_name:
			return n
	var scene := get_tree().current_scene
	if scene == null:
		return null
	return _find_trader_in(scene, trader_name)


# Активный трейдер: Deactivate() не удаляет ноду из дерева, а прячет её и
# ставит PROCESS_MODE_DISABLED, поэтому одного find_trader() мало.
func is_trader_active(trader_name: String) -> bool:
	var node := find_trader(trader_name)
	if node == null:
		return false
	return node.visible and node.process_mode != Node.PROCESS_MODE_DISABLED


func _event_info(event_file: String) -> Resource:
	if event_file == "":
		return null
	var path := "res://Events/List/%s.tres" % event_file
	if not ResourceLoader.exists(path):
		return null
	return load(path)


func trader_day_ok(trader_name: String, day: int, weekday: String, reputation: float) -> bool:
	var sch: Dictionary = TRADER_SCHEDULE.get(trader_name, {})
	if sch.is_empty():
		return true
	var ev := _event_info(String(sch.get("event", "")))
	var min_day := int(sch.get("day", 0))
	var req_weekday := String(sch.get("weekday", ""))
	var req_rep := bool(sch.get("reputation", false))
	if ev != null:
		min_day = int(ev.get("day"))
		req_weekday = String(ev.get("weekday"))
		req_rep = bool(ev.get("reputation"))
	if day > 0:
		if day < min_day:
			return false
		if bool(sch.get("stationary", false)) and day >= 30 and day < 40:
			return false
	if req_weekday != "" and weekday != "" and weekday != req_weekday:
		return false
	if req_rep and reputation >= 0.0 and reputation < 50.0:
		return false
	return true


func _day_context() -> Dictionary:
	var day := 0
	var weekday := ""
	var sim := get_node_or_null(Paths.SIMULATION)
	if sim != null:
		day = int(sim.get("day"))
		if sim.has_method("Weekday"):
			weekday = str(sim.call("Weekday"))
	var rep := -1.0
	if game_data != null:
		var raw: Variant = game_data.get("reputation")
		if raw != null:
			rep = float(raw)
	return {"day": day, "weekday": weekday, "reputation": rep}


func trader_available_by_schedule(trader_name: String) -> bool:
	var ctx := _day_context()
	return trader_day_ok(trader_name, int(ctx["day"]), str(ctx["weekday"]), float(ctx["reputation"]))


func has_virve() -> bool:
	var iface := get_node_or_null(Paths.INTERFACE)
	if iface == null:
		return false
	var ig = iface.get("inventoryGrid")
	if ig != null and is_instance_valid(ig):
		for c in ig.get_children():
			if _node_is_virve(c):
				return true
	var eq = iface.get("equipment")
	return _tree_has_virve(eq, 0)


func _node_is_virve(node: Node) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	var sd = node.get("slotData")
	if sd == null:
		return false
	var res = sd.get("itemData")
	if res == null:
		return false
	var f := str(res.get("file")).strip_edges()
	if f == "":
		f = str(res.get("name")).strip_edges()
	f = f.get_file().get_basename()
	return f == "VIRVE"


func _tree_has_virve(node, depth: int) -> bool:
	if node == null or not is_instance_valid(node) or depth > 4:
		return false
	for c in node.get_children():
		if _node_is_virve(c):
			return true
		if _tree_has_virve(c, depth + 1):
			return true
	return false


func _find_trader_in(root: Node, trader_name: String) -> Node3D:
	for child in root.get_children():
		if child is Node3D:
			if child.name == trader_name and _is_trader(child):
				return child
			var found := _find_trader_in(child, trader_name)
			if found != null:
				return found
	return null


func _is_trader(n: Node) -> bool:
	var s = n.get("script")
	if s is Script:
		return String((s as Script).resource_path).ends_with("Trader.gd")
	return false


func set_unlocked_only(on: bool) -> void:
	unlocked_only = on


func _teleport_internal(target_map: String, final_offset: Variant, dest_label: String = "") -> bool:
	if _busy:
		_message("Teleport already in progress", Color.YELLOW)
		return false
	if game_data != null and bool(game_data.get("tutorial")):
		_message("Teleport unavailable in the tutorial", Color.RED)
		return false
	var loader := _loader()
	if loader == null or not loader.has_method("LoadScene"):
		_message("Scene loader not found", Color.RED)
		return false
	_has_look_at = false
	_busy = true
	var actual_current := _current_map_name()
	var prev_map := _map_state()
	_close_interfaces()
	_save_before_transition(target_map, loader)
	if game_data != null:
		if bool(game_data.get("shelter")) and loader.has_method("SaveShelter"):
			loader.SaveShelter(actual_current)
		game_data.set("previousMap", actual_current)
	# currentMap обновляется только после подтверждённой смены сцены (см. ниже)
	var prev_id := 0
	var scene := get_tree().current_scene
	if scene != null:
		prev_id = scene.get_instance_id()
	var hooks := _hooks()
	var wait_hook := hooks != null and hooks.has_signal("travel_arrived")
	var arrived_flag := [false]
	var cb := func(): arrived_flag[0] = true
	if wait_hook:
		hooks.connect("travel_arrived", cb)
	loader.LoadScene(target_map)
	if not await _wait_scene_change(prev_id):
		if wait_hook:
			hooks.disconnect("travel_arrived", cb)
		_restore_map(prev_map)
		_busy = false
		_message("Scene failed to load: " + target_map, Color.RED)
		return false
	if wait_hook:
		var guard := 0
		while not arrived_flag[0] and guard < SCENE_WAIT_FRAMES:
			await get_tree().process_frame
			guard += 1
		hooks.disconnect("travel_arrived", cb)
	var label0 := "" if dest_label == "" else " (" + dest_label + ")"
	# Успех - совпадение загруженной сцены с целью, а не факт смены сцены:
	# смена бывает и от смерти, и от загрузки сейва, и от выхода в меню.
	# Проверка идёт ДО ожидания готовности, потому что _await_map_ready()
	# сначала ждёт начала isCaching: на чужой сцене она провисела бы весь
	# CACHE_ENTER_WAIT_FRAMES, прежде чем сообщить об отказе.
	if not _map_arrived(target_map):
		_restore_map(prev_map)
		_busy = false
		_message("Map " + target_map + " failed to load" + label0, Color.RED)
		return false
	# Сцена подтверждена: только теперь фиксируем currentMap. Это не
	# раньше LoadScene, и не на смерти/выходе в меню (_map_arrived уже
	# вернул false и откатил previousMap).
	if game_data != null:
		game_data.set("currentMap", target_map)
	# Готовность ждём в обеих ветках, но по-разному: travel_arrived приходит из
	# compiler-spawn-post, то есть уже после того, как Compiler сбросил
	# isCaching и вызвал Spawn. Ждать в этой ветке «начала кэша» нечего - флаг
	# больше не поднимется, и цикл выстоит весь CACHE_ENTER_WAIT_FRAMES впустую
	# (~3 с). Дренаж и settle нужны обеим веткам.
	var spawn_confirmed: bool = wait_hook and bool(arrived_flag[0])
	var ready := await _await_map_ready(spawn_confirmed, target_map)
	if not ready:
		# Карта та же, но загрузчик не дошёл до settle: точку не ставим, иначе
		# ранняя расстановка проваливает игрока под пол. Карту не откатываем -
		# игрок физически на ней, и откат соврал бы в обратную сторону.
		_busy = false
		_message("Map " + target_map + " is not ready" + label0, Color.YELLOW)
		return false
	if loader.has_method("SaveWorld"):
		loader.SaveWorld()
	if dest_label != "" and EVENT_TRADERS.has(dest_label):
		if not await _await_event_trader(dest_label):
			_busy = false
			_message("Trader event did not start: " + dest_label, Color.RED)
			return false
	var point: Variant = _resolve_final_offset(final_offset)
	if point is Vector3:
		_place_player(point)
	elif final_offset is Callable:
		_busy = false
		_message("Trader not found: " + dest_label + " (you are on " + target_map + ")", Color.RED)
		return false
	_busy = false
	var dest := target_map if dest_label == "" else target_map + " (" + dest_label + ")"
	_message("Teleport: " + dest, Color.GREEN)
	return true


# Событийный трейдер (Hunter на Gathering, Driver на Bus) появляется не сразу
# после смены сцены: EventSystem._ready ждёт 5 с, Gathering() - ещё 5 с. Ждём
# живую активную ноду, а если штатное событие не сработало - запускаем скрипт
# события сами и ждём повторно. Только после этого _trader_point считает точку.
func _await_event_trader(trader_name: String, wait_sec: float = EVENT_TRADER_WAIT_SEC, poll_sec: float = EVENT_TRADER_POLL_SEC) -> bool:
	if not EVENT_TRADERS.has(trader_name) or is_trader_active(trader_name):
		return is_trader_active(trader_name)
	var elapsed := 0.0
	while elapsed < wait_sec:
		if is_trader_active(trader_name):
			return true
		await get_tree().create_timer(poll_sec, false).timeout
		elapsed += poll_sec
	if is_trader_active(trader_name):
		return true
	_start_event_script(trader_name)
	elapsed = 0.0
	while elapsed < wait_sec:
		if is_trader_active(trader_name):
			return true
		await get_tree().create_timer(poll_sec, false).timeout
		elapsed += poll_sec
	return is_trader_active(trader_name)


func _event_system() -> Node:
	for n in get_tree().root.find_children("EventSystem", "", true, false):
		return n
	return null


func _start_event_script(trader_name: String) -> void:
	var fn := String(EVENT_TRADERS.get(trader_name, ""))
	if fn == "":
		return
	var es := _event_system()
	if es == null or not es.has_method(fn):
		return
	# Не запускаем событие второй раз, если EventSystem уже держит его в
	# weeklyEvents (штатная активация идёт, просто нода ещё не появилась).
	var weekly: Variant = es.get("weeklyEvents")
	if weekly is Array:
		for ev in (weekly as Array):
			if ev != null and str(ev.get("function")) == fn:
				return
	es.call(fn)


func _hooks() -> Node:
	var ui := get_node_or_null(Paths.UI_ROOT)
	if ui == null:
		# Телепорт без хуков работает, но теряет авто-экип и синхронизацию
		# сейвов. Раньше промах гасил обе функции без следа.
		Log.warn_once(Paths.UI_ROOT, "travel: VTKUI autoload missing")
		return null
	var h := Paths.hooks_node(ui)
	if h == null:
		Log.warn_once(Paths.UI_ROOT + "/" + Paths.HOOKS, "travel: VTKHooks missing")
	return h


func _save_before_transition(target_map: String, loader: Node) -> void:
	if loader == null or not loader.has_method("SaveCharacter"):
		return
	var iface := get_node_or_null(Paths.INTERFACE)
	if iface == null:
		return
	loader.call("SaveCharacter")
	# Мир (Simulation.*) сохраняем ДО смены сцены: Compiler.Spawn при загрузке
	# карты зовёт Loader.LoadWorld(), а тот восстанавливает user://World.tres.
	# Без этой записи телепорт откатывал время к последнему сохранению мира
	# (обычный переход так делает сам — SAVE: World перед LoadScene).
	if loader.has_method("SaveWorld"):
		loader.call("SaveWorld")


func _resolve_final_offset(final_offset: Variant) -> Variant:
	if final_offset is Callable:
		var c: Callable = final_offset
		if c.is_valid():
			return c.call()
		return null
	return final_offset


func _wait_scene_change(prev_id: int) -> bool:
	for _i in range(SCENE_WAIT_FRAMES):
		await get_tree().process_frame
		var scene := get_tree().current_scene
		if scene != null and scene.get_instance_id() != prev_id:
			await get_tree().create_timer(SCENE_SETTLE_SEC, false).timeout
			return true
	return false


func _loader() -> Node:
	return get_node_or_null(LOADER_PATH)


func _controller() -> Node3D:
	var c := get_node_or_null(CONTROLLER_PATH)
	if c is Node3D:
		return c
	return null


func _current_map_name() -> String:
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path == "":
		return ""
	return scene.scene_file_path.get_file().get_basename()


# Снимок карты для отката. Compiler.Spawn читает gameData.previousMap во
# время загрузки сцены, поэтому запись идёт ДО LoadScene, а на любом отказе
# поля возвращаются к снимку - иначе телепорт оставит игрока «на Terminal»,
# куда он не попал.
func _map_state() -> Dictionary:
	if game_data == null:
		return {}
	var cur = game_data.get("currentMap")
	var prev = game_data.get("previousMap")
	return {
		"currentMap": "" if cur == null else str(cur),
		"previousMap": "" if prev == null else str(prev),
	}


func _restore_map(snapshot: Dictionary) -> void:
	if game_data == null or snapshot.is_empty():
		return
	game_data.set("currentMap", str(snapshot.get("currentMap", "")))
	game_data.set("previousMap", str(snapshot.get("previousMap", "")))


# Подтверждение карты: смена current_scene бывает и от смерти, загрузки сейва
# и выхода в меню, поэтому успех - только совпадение имени загруженной сцены
# с целью. Пустое имя (сцены нет) совпадением не считается. Проверка
# is_inside_tree() нужна из-за _current_map_name(): get_tree() у узла вне
# дерева - null, и вызов упал бы на ровном месте.
func _map_arrived(target_map: String) -> bool:
	if target_map == "" or not is_inside_tree():
		return false
	return _current_map_name() == target_map


func _close_interfaces() -> void:
	# Свою панель ищем по реестру, а не через get_parent(): контракт - публичный
	# set_panel_open на автолоаде, а не приватный метод, до которого едут через
	# того, кого сейчас случайно повесили на ноду.
	var mod_ui := get_node_or_null(Paths.UI_ROOT)
	if mod_ui != null and is_instance_valid(mod_ui) and mod_ui.has_method("set_panel_open"):
		mod_ui.call("set_panel_open", false)
	var ui := get_node_or_null(Paths.UI)
	var iface := get_node_or_null(Paths.INTERFACE)
	if iface != null and iface.has_method("Close"):
		iface.call("Close")
	elif ui != null and ui.has_method("ToggleInterface"):
		ui.call("ToggleInterface")
	# Клик по кнопке телепорта обрабатывается в том же кадре, что и ванильный
	# Interface._physics_process, где ввод читается ДО обновления hover
	# (блок ввода Interface.gd:290-322 стоит раньше вызова Hover() :346).
	# С ещё живыми hoverItem/hoverGrid ваниль зовёт Grab() (:317) -> Pick/
	# Unequip наведённого предмета ровно при смене сцены; HideAllUI() (:587)
	# чистит только панели и hover не трогает. Зануляем hover здесь, пока
	# клик ещё "свежий" и Hover() его не перетёр.
	if iface != null:
		iface.set("hoverItem", null)
		iface.set("hoverGrid", null)
		iface.set("hoverSlot", null)
		iface.set("canUnequip", false)
	if game_data != null:
		game_data.set("interface", false)


func _message(text: String, color: Color) -> void:
	var loader := _loader()
	if loader != null and loader.has_method("Message"):
		loader.call("Message", text, color)
		return
	Log.log("[VTK] " + text)


# Вызов ванильного окна торговца без телепорта к нему. Сначала закрываем F3:
# её set_panel_open(false) снимает свою паузу и возвращает сохранённый режим
# мыши, а следующий UIOpen() ставит MOUSE_MODE_CONFINED - курсор остаётся в
# окне торговли. В обратном порядке закрытие F3 затрёт CONFINED и панель
# останется поверх торговли.
func open_trader_window(trader_name: String) -> bool:
	if not trader_available_by_schedule(trader_name):
		_message(trader_name + " is not available now", Color.RED)
		return false
	var node := find_trader(trader_name)
	if node != null and is_trader_active(trader_name):
		return _open_trader_node(node, trader_name)
	if not has_virve():
		_message(trader_name + " is not available now", Color.RED)
		return false
	return _open_remote_trader(trader_name)


func _open_trader_node(node: Node, trader_name: String) -> bool:
	var mod_ui := get_node_or_null(Paths.UI_ROOT)
	if mod_ui != null and is_instance_valid(mod_ui) and mod_ui.has_method("set_panel_open"):
		mod_ui.call("set_panel_open", false)
	var ui := get_node_or_null(Paths.UI)
	if ui == null or not ui.has_method("OpenTrader"):
		_message("Trader UI not found", Color.RED)
		return false
	ui.call("OpenTrader", node)
	return true


func _remote_trader_path(trader_name: String) -> String:
	return "res://Traders/%s/%s.tscn" % [trader_name, trader_name]


func _open_remote_trader(trader_name: String) -> bool:
	var scene_path := _remote_trader_path(trader_name)
	if not ResourceLoader.exists(scene_path):
		_message(trader_name + " is not available now", Color.RED)
		return false
	_cleanup_remote_trader()
	var packed = load(scene_path)
	if packed == null or not (packed is PackedScene):
		_message(trader_name + " is not available now", Color.RED)
		return false
	var inst = (packed as PackedScene).instantiate()
	if inst == null:
		_message(trader_name + " is not available now", Color.RED)
		return false
	inst.name = "VTKRemote_" + trader_name
	_remote_trader = inst
	add_child(inst)
	_prepare_remote_trader(inst)
	# Открываем окно сразу (ставит interface.trader и FillSupplyGrid()), затем
	# подгружаем сессию трейдера из Traders.tres. LoadTrader() асинхронный и
	# сам вызовет UpdateTraderInfo() после загрузки.
	var ok := _open_trader_node(inst, trader_name)
	if not ok:
		_cleanup_remote_trader()
		return false
	_sync_remote_supply_later(inst)
	var loader := _loader()
	if loader != null and loader.has_method("LoadTrader"):
		loader.call("LoadTrader", trader_name)
	return true


func _prepare_remote_trader(inst: Node) -> void:
	# Ванильный Trader._ready() ждёт randi_range(0, 4) сек ДО FillTraderBucket()
	# и CreateSupply(), а в конце зовёт Deactivate() (прячет ноду и ставит
	# PROCESS_MODE_DISABLED). Без prepare Interface.FillSupplyGrid() видит пустой
	# supply, а отложенная деактивация останавливает SupplyTimer.
	inst.set("force", true)
	if inst.has_method("FillTraderBucket"):
		inst.call("FillTraderBucket")
	if inst.has_method("CreateSupply"):
		inst.call("CreateSupply")


func _sync_remote_supply_later(inst: Node) -> void:
	# Отложенный _ready() ванильного трейдера ещё раз вызовет CreateSupply() и
	# заменит наш набор. Через 5 секунд перерисовываем сетку окна, чтобы она
	# совпадала с фактическим supply этой ноды.
	var timer := get_tree().create_timer(REMOTE_SUPPLY_SYNC_SEC, false)
	timer.timeout.connect(func():
		if not is_instance_valid(inst) or _remote_trader != inst:
			return
		if game_data == null or not bool(game_data.get("isTrading")):
			return
		var iface := get_node_or_null(Paths.INTERFACE)
		if iface != null and iface.has_method("Resupply"):
			iface.call("Resupply"))


func _cleanup_remote_trader() -> void:
	if _remote_trader != null and is_instance_valid(_remote_trader):
		_remote_trader.queue_free()
	_remote_trader = null


func _process(_delta: float) -> void:
	if _remote_trader == null:
		return
	if game_data == null:
		return
	if bool(game_data.get("isTrading")):
		return
	_cleanup_remote_trader()

func _trader_point(entry: Dictionary) -> Variant:
	var fallback: Variant = null
	if entry.has("pos"):
		var raw = entry["pos"]
		if raw is Vector3:
			fallback = raw
	var trader_name := String(entry.get("name", ""))
	var node := find_trader(trader_name)
	var active := node != null and node.visible and node.process_mode != Node.PROCESS_MODE_DISABLED
	# У Hunter нет фиксированной точки (3 случайные точки Nomad Gatherings),
	# поэтому без живой активной ноды телепортировать некуда.
	if not active and fallback == null:
		return null
	var anchor: Vector3 = fallback if fallback is Vector3 else Vector3.ZERO
	if active and node != null:
		anchor = node.global_position
	var facing := _node_forward(node)
	# Driver едет в автобусе: телепорт к точке спавна не даёт зайти в кабину.
	# Берём ближайшую по маршруту остановку (группа Stop), где автобус
	# затормозит и откроет дверь, и ставим игрока у знака, а не на проезжую часть.
	if active and trader_name == "Driver":
		var bus := _bus_of(node)
		var stop := _next_bus_stop(bus, node)
		if stop != null:
			var inward := _stop_inward_dir(stop)
			_look_at = bus.global_position if bus != null else stop.global_position
			_has_look_at = true
			return _floor_point(stop.global_position, inward, [2.0, 1.0, 0.0, 3.0], [node, bus, stop.get_parent(), stop])
	var stand_dir := -facing
	_look_at = anchor
	_has_look_at = true
	return _floor_point(anchor, stand_dir, [TRADER_STAND_DISTANCE, 2.5, 3.0, 1.5], [node])


func _floor_point(anchor: Vector3, stand_dir: Vector3, distances: Array, exclude_nodes: Array) -> Vector3:
	var ctrl := _controller()
	if ctrl == null:
		return anchor + stand_dir * float(distances[0])
	var space := ctrl.get_world_3d().direct_space_state
	var exclude: Array = [ctrl.get_rid()]
	for n in exclude_nodes:
		if n is Node:
			_collect_rids(n, exclude)
	for dist in distances:
		var cand: Vector3 = anchor + stand_dir * float(dist)
		var hit := _ray_floor_hit(space, exclude, cand)
		if not hit.is_empty():
			return hit["position"]
	for step in range(12):
		var ang := TAU * float(step) / 12.0
		var cand2: Vector3 = anchor + Vector3(cos(ang), 0.0, sin(ang)) * TRADER_STAND_DISTANCE
		var hit2 := _ray_floor_hit(space, exclude, cand2)
		if not hit2.is_empty():
			return hit2["position"]
	return anchor + stand_dir * float(distances[0])


func _bus_of(node: Node) -> Node:
	var cur: Node = node
	while cur != null:
		if cur.has_method("Detection") and cur.get("waypoints") is Array:
			return cur
		cur = cur.get_parent()
	return null


# Первая по маршруту остановка в радиусе Bus.Detection() от оставшихся
# waypoint'ов: именно на ней автобус первым затормозит и откроет дверь.
func _next_bus_stop(bus: Node, driver_node: Node3D) -> Node3D:
	var stops: Array[Node3D] = []
	for s in get_tree().get_nodes_in_group("Stop"):
		if s is Node3D and is_instance_valid(s):
			stops.append(s as Node3D)
	if stops.is_empty():
		return null
	var origin: Vector3 = bus.global_position if bus is Node3D else driver_node.global_position
	var wps: Variant = bus.get("waypoints") if bus != null else null
	var idx := 0
	# Bus._ready() заполняет waypoints через 0.1 с; если точка считается раньше,
	# маршрут всё равно известен через selectedPath из EventSystem.Driver().
	if (not (wps is Array) or (wps as Array).is_empty()) and bus != null:
		var path: Variant = bus.get("selectedPath")
		if path is Node:
			var collected: Array = []
			for wp in (path as Node).get_children():
				if wp is Node3D:
					collected.append(wp)
			if not collected.is_empty():
				wps = collected
				if bool(bus.get("inversePath")):
					collected.reverse()
				idx = 0
	if wps is Array and not (wps as Array).is_empty():
		var arr: Array = wps as Array
		if bus != null and arr.size() > 1:
			idx = clampi(int(bus.get("waypointIndex")), 0, arr.size() - 1)
		var from := origin
		var dist := 0.0
		var best_stop: Node3D = null
		var best_eta := INF
		for i in range(idx, arr.size()):
			if not (arr[i] is Node3D):
				continue
			var to: Vector3 = (arr[i] as Node3D).global_position
			var seg_len := from.distance_to(to)
			for st in stops:
				var t := _segment_t(st.global_position, from, to)
				var d := _segment_dist(st.global_position, from, to)
				if d <= BUS_STOP_PROXIMITY:
					var eta := dist + seg_len * t
					if eta < best_eta:
						best_eta = eta
						best_stop = st
			dist += seg_len
			from = to
		if best_stop != null:
			return best_stop
	var nearest: Node3D = null
	var best_d := INF
	for st in stops:
		var d2 := origin.distance_to(st.global_position)
		if d2 < best_d:
			best_d = d2
			nearest = st
	return nearest


func _segment_t(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq < 0.0001:
		return 0.0
	return clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)


func _segment_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := _segment_t(p, a, b)
	return (p - (a + ab * t)).length()


func _stop_inward_dir(stop: Node3D) -> Vector3:
	# Stop лежит на 3 м смещён от знака в сторону дороги: возвращаем игрока
	# к знаку (противоположно дороге), чтобы он не стоял на полосе автобуса.
	var parent := stop.get_parent()
	if parent is Node3D:
		var d := (parent as Node3D).global_position - stop.global_position
		d.y = 0.0
		if d.length() > 0.2:
			return d.normalized()
	return Vector3.ZERO


func _ray_floor_hit(space: PhysicsDirectSpaceState3D, exclude: Array, point: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(point + Vector3(0.0, FLOOR_PROBE_UP, 0.0), point + Vector3(0.0, -FLOOR_PROBE_DOWN, 0.0))
	q.exclude = exclude
	return space.intersect_ray(q)


func _collect_rids(node: Node, out: Array) -> void:
	if node is CollisionObject3D:
		out.append((node as CollisionObject3D).get_rid())
	for ch in node.get_children():
		if ch is CollisionObject3D:
			out.append((ch as CollisionObject3D).get_rid())
		else:
			_collect_rids(ch, out)


func _node_forward(node: Node) -> Vector3:
	var fwd := Vector3(0.0, 0.0, -1.0)
	if node is Node3D:
		var b: Basis = (node as Node3D).global_transform.basis
		fwd = -b.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		fwd = Vector3(0.0, 0.0, -1.0)
	return fwd.normalized()


# spawn_confirmed: travel_arrived уже пришёл, значит Compiler сбросил
# isCaching и вызвал Spawn - фазы «входа в кэш» в этой сцене больше не будет.
func _await_map_ready(spawn_confirmed: bool = false, target_map: String = "") -> bool:
	if not is_inside_tree():
		return false
	var enter_guard := 0 if spawn_confirmed else CACHE_ENTER_WAIT_FRAMES
	var guard := 0
	while guard < enter_guard and game_data != null and not bool(game_data.get("isCaching")):
		await get_tree().process_frame
		guard += 1
	guard = 0
	while guard < CACHE_DRAIN_WAIT_FRAMES and game_data != null and bool(game_data.get("isCaching")):
		await get_tree().process_frame
		guard += 1
	var caching := game_data != null and bool(game_data.get("isCaching"))
	if caching:
		return false
	await get_tree().create_timer(MAP_SETTLE_SEC, true, false, true).timeout
	# Не тавтологический is_inside_tree(): явная ошибка сцены/смена карты
	# во время ожидания (смерть, выход в меню) должна считаться отказом.
	if not is_inside_tree():
		return false
	if target_map != "" and not _map_arrived(target_map):
		return false
	return true


func _place_player(target: Vector3) -> void:
	var ctrl := _controller()
	if ctrl == null:
		return
	ctrl.global_position = target
	ctrl.set("velocity", Vector3.ZERO)
	if _has_look_at:
		_face_trader(ctrl, _look_at)


# Spawn() leaves controller.global_rotation.y at randf_range(0, 360) and the
# view camera is a descendant of the controller, so the player ends up staring
# in a random direction. The camera inherits controller yaw plus the head's
# own mouse-look yaw, so both have to be dealt with.
func _face_trader(ctrl: Node3D, trader_pos: Vector3) -> void:
	var d := trader_pos - ctrl.global_position
	d.y = 0.0
	if d.length() < 0.01:
		return
	var yaw := atan2(-d.x, -d.z)
	var r := ctrl.global_rotation
	ctrl.global_rotation = Vector3(r.x, yaw, r.z)
	var head = ctrl.get("head")
	if head is Node3D:
		(head as Node3D).rotation.y = 0.0

