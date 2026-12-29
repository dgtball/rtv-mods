extends SceneTree

const Travel = preload("res://mods/VTK/VTKTravel.gd")

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

# Заглушка ванильного Interface: те самые поля hover, которые мод зануляет,
# плюс Close(). VTKTravel трогает их через set()/call(), поэтому точные типы
# не важны - важно, что свойства существуют и их можно перезаписать в null.
class FakeIface extends Node:
	var closed := false
	var hoverItem = "item"
	var hoverGrid = "grid"
	var hoverSlot = "slot"
	var canUnequip := true

	func Close() -> void:
		closed = true

# Заглушка ванильного GameData: VTKTravel пишет карту через set(), а снимок
# читает свойствами. Наследуемся от Resource - поле game_data объявлено
# как Resource, и RefCounted сюда не подойдёт.
class FakeGameData extends Resource:
	var currentMap := "Village"
	var previousMap := "Cabin"
	var isCaching := false

# Наследник с пустым _ready(): VTKTravel._ready грузит res://Resources/GameData.tres,
# которого в стенде нет. Логика _close_interfaces от этой загрузки не зависит.
class TestTravel extends "res://mods/VTK/VTKTravel.gd":
	func _ready() -> void:
		pass

func _init() -> void:
	process_frame.connect(_run)

func _run() -> void:
	process_frame.disconnect(_run)
	t_close_interfaces_clears_hover()
	t_close_interfaces_tolerates_missing_iface()
	t_open_trader_window_closes_panel_first()
	t_hunter_uses_live_spot_and_refuses_when_inactive()
	t_has_virve_detects_phone_in_inventory_and_equipment()
	t_trader_day_gate_matches_game_events()
	t_day_gate_blocks_open_trader_window_even_with_live_node()
	t_remote_trader_prepares_supply_before_opening()
	await t_event_trader_starts_event_and_waits_for_node()
	t_event_trader_uses_live_node_without_event_call()
	t_event_trader_teleport_rejected_before_event_day()
	t_driver_teleport_uses_next_bus_stop()
	t_map_rollback_restores_snapshot()
	t_map_rollback_without_game_data()
	t_map_arrived_needs_matching_scene()
	await t_await_map_ready_confirmed_skips_enter()
	print("")
	if fails == 0:
		print("Travel tests passed")
		quit(0)
	else:
		print("Travel tests failed: ", fails)
		quit(1)

func t_close_interfaces_clears_hover() -> void:
	# Путь обязан совпасть с Paths.INTERFACE = /root/Map/Core/UI/Interface:
	# именно так VTKTravel ищет ванильный узел.
	var map := Node.new()
	map.name = "Map"
	root.add_child(map)
	var core := Node.new()
	core.name = "Core"
	map.add_child(core)
	var ui := Node.new()
	ui.name = "UI"
	core.add_child(ui)
	var iface := FakeIface.new()
	iface.name = "Interface"
	ui.add_child(iface)

	var tr := TestTravel.new()
	root.add_child(tr)
	tr._close_interfaces()

	ck(iface.closed, "Close() вызван на Interface")
	ck(iface.hoverItem == null, "hoverItem занулён (иначе Grab() снимает наведённый предмет)")
	ck(iface.hoverGrid == null, "hoverGrid занулён")
	ck(iface.hoverSlot == null, "hoverSlot занулён")
	ck(iface.canUnequip == false, "canUnequip снят (иначе Unequip наведённого слота)")

	map.free()
	tr.queue_free()

func t_close_interfaces_tolerates_missing_iface() -> void:
	# Без ванильного Interface/ToggleInterface закрытие не должно падать:
	# get_node_or_null вернёт null, а ветки с iface пропускаются.
	var tr := TestTravel.new()
	root.add_child(tr)
	tr._close_interfaces()
	ck(true, "без Interface _close_interfaces не падает")
	tr.queue_free()

# Ванильный UIOpen() ставит MOUSE_MODE_CONFINED, а закрытие F3 возвращает
# сохранённый MOUSE_MODE_CAPTURED. Если панель закрыть ПОСЛЕ OpenTrader, она
# затрёт курсор в окне торговли и оставит F3 поверх него. Порядок критичен:
# сначала set_panel_open(false), потом UIManager.OpenTrader(trader).
# В headless Input.mouse_mode не меняется, поэтому порядок проверяем по логу
# вызовов и флагу панели.
func t_open_trader_window_closes_panel_first() -> void:
	var map := Node.new()
	map.name = "Map"
	root.add_child(map)
	var core := Node.new()
	core.name = "Core"
	map.add_child(core)
	var events: Array[String] = []
	var stub := FakeUIManager.new()
	stub.name = "UI"
	stub.events = events
	core.add_child(stub)

	var mod_ui := FakePanel.new()
	mod_ui.name = "VTKUI"
	mod_ui.events = events
	mod_ui.open = true
	root.add_child(mod_ui)

	var trader := FakeTrader.new()
	trader.name = "FakeHunter"
	trader.add_to_group("Trader")
	var td := Node.new()
	td.name = "Hunter"
	trader.traderData = td
	map.add_child(trader)

	var tr := TestTravel.new()
	root.add_child(tr)
	var ok := tr.open_trader_window("Hunter")
	ck(ok, "open_trader_window находит Hunter по traderData.name")
	ck(events == ["panel_closed", "trader_opened"], "F3 закрывается до вызова OpenTrader: " + str(events))
	ck(not mod_ui.open, "панель F3 закрыта")
	ck(stub.trader == trader, "в OpenTrader передана живая нода Hunter")

	tr.queue_free()
	map.free()
	mod_ui.free()

# Hunter появляется случайно в одной из трёх точек Nomad Gatherings, поэтому
# статическая координата не годится: берём только живую активную ноду. Если
# события нет (Deactivate прячет ноду и ставит PROCESS_MODE_DISABLED), телепорт
# и окно торговли обязаны отказать, а не ставить игрока в пустую точку.
func t_hunter_uses_live_spot_and_refuses_when_inactive() -> void:
	var map := Node.new()
	map.name = "Map"
	root.add_child(map)
	var core := Node.new()
	core.name = "Core"
	map.add_child(core)
	var events: Array[String] = []
	var stub := FakeUIManager.new()
	stub.name = "UI"
	stub.events = events
	core.add_child(stub)
	var mod_ui := FakePanel.new()
	mod_ui.name = "VTKUI"
	mod_ui.events = events
	root.add_child(mod_ui)

	var trader := FakeTrader.new()
	trader.name = "Hunter"
	trader.add_to_group("Trader")
	trader.global_position = Vector3(67.0, 0.0, 20.0)
	var td := Node.new()
	td.name = "Hunter"
	trader.traderData = td
	map.add_child(trader)

	var tr := TestTravel.new()
	root.add_child(tr)
	var entry := {"name": "Hunter", "map": "Village"}
	var pt: Variant = tr._trader_point(entry)
	ck(pt is Vector3 and (pt as Vector3).distance_to(Vector3(67.0, 0.0, 20.0)) < 5.0, "точка берётся от живой ноды на второй точке сбора: " + str(pt))
	ck(tr._has_look_at and tr._look_at.distance_to(Vector3(67.0, 0.0, 20.0)) < 0.1, "взгляд наводится на живого Hunter")

	trader.visible = false
	trader.process_mode = Node.PROCESS_MODE_DISABLED
	ck(tr._trader_point(entry) == null, "без активного события телепорт к Hunter отказывает (не ставит в пустую точку)")
	ck(not tr.open_trader_window("Hunter"), "окно торговли не открывается на деактивированной ноде")
	ck(events.is_empty(), "при отказе не вызываются ни F3, ни OpenTrader")

	tr.queue_free()
	map.free()
	mod_ui.free()

class FakeTrader extends Node3D:
	var traderData: Node = null

class FakeUIManager extends Node:
	var events: Array[String] = []
	var trader: Node = null
	var supply_size := -1

	func OpenTrader(node: Node) -> void:
		events.append("trader_opened")
		trader = node
		var sup: Variant = node.get("supply")
		if sup is Array:
			supply_size = (sup as Array).size()

class FakePanel extends Node:
	var events: Array[String] = []
	var open := false

	func set_panel_open(value: bool) -> void:
		open = value
		if not value:
			events.append("panel_closed")


class FakeInterface extends Node:
	var inventoryGrid: Node = null
	var equipment: Node = null


class FakeItemNode extends Node:
	var slotData = null


class FakeSlotData extends RefCounted:
	var itemData = null


class FakeItemData extends RefCounted:
	var file := ""
	var name := ""

func t_has_virve_detects_phone_in_inventory_and_equipment() -> void:
	var map := Node.new()
	map.name = "Map"
	root.add_child(map)
	var core := Node.new()
	core.name = "Core"
	map.add_child(core)
	var ui := Node.new()
	ui.name = "UI"
	core.add_child(ui)
	var iface := FakeInterface.new()
	iface.name = "Interface"
	ui.add_child(iface)
	var inv := Node.new()
	inv.name = "InventoryGrid"
	iface.add_child(inv)
	iface.inventoryGrid = inv
	var eq := Node.new()
	eq.name = "Equipment"
	iface.add_child(eq)
	iface.equipment = eq

	var tr := TestTravel.new()
	root.add_child(tr)
	ck(not tr.has_virve(), "без VIRVE удалённая торговля недоступна")

	var item_node := FakeItemNode.new()
	var sd := FakeSlotData.new()
	var item := FakeItemData.new()
	item.file = "VIRVE"
	sd.itemData = item
	item_node.slotData = sd
	inv.add_child(item_node)
	ck(tr.has_virve(), "VIRVE в инвентаре включает удалённую торговлю")

	# Проверяем и экипировку: убираем из инвентаря, кладём в слот экипировки.
	inv.remove_child(item_node)
	ck(not tr.has_virve(), "после удаления VIRVE из инвентаря флаг снова false")
	var slot := Node.new()
	slot.name = "Player"
	eq.add_child(slot)
	slot.add_child(item_node)
	ck(tr.has_virve(), "VIRVE в экипировке тоже включает удалённую торговлю")

	tr.queue_free()
	map.free()

func _weekday_for_day(day: int) -> String:
	var names := ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
	return names[(day - 1) % 7]

# Игровой календарь (EventSystem.GetAvailableEvents + Events/List/*.tres):
# Generalist D1, Doctor D2, Gunsmith D10 (стационарные, уезжают D30..D39),
# Driver D15 по средам (17/24/31/38/45), Hunter D20 по субботам при reputation >= 50.
func t_trader_day_gate_matches_game_events() -> void:
	var tr := TestTravel.new()
	root.add_child(tr)
	ck(tr.trader_day_ok("Generalist", 5, _weekday_for_day(5), 0.0), "Generalist доступен с 1 дня")
	ck(tr.trader_day_ok("Doctor", 5, _weekday_for_day(5), 0.0), "Doctor доступен со 2 дня")
	ck(not tr.trader_day_ok("Gunsmith", 5, _weekday_for_day(5), 0.0), "Gunsmith недоступен на 5 день")
	ck(not tr.trader_day_ok("Gunsmith", 9, _weekday_for_day(9), 0.0), "Gunsmith недоступен на 9 день")
	ck(tr.trader_day_ok("Gunsmith", 10, _weekday_for_day(10), 0.0), "Gunsmith доступен с 10 дня")
	ck(not tr.trader_day_ok("Driver", 15, _weekday_for_day(15), 0.0), "Driver не доступен в 15 день (понедельник)")
	ck(not tr.trader_day_ok("Driver", 16, _weekday_for_day(16), 0.0), "Driver не доступен во вторник")
	ck(tr.trader_day_ok("Driver", 17, _weekday_for_day(17), 0.0), "Driver доступен в 17 день (среда)")
	ck(tr.trader_day_ok("Driver", 24, _weekday_for_day(24), 0.0), "Driver доступен в 24 день (среда)")
	ck(tr.trader_day_ok("Driver", 31, _weekday_for_day(31), 0.0), "Driver доступен в 31 день (среда)")
	ck(tr.trader_day_ok("Driver", 38, _weekday_for_day(38), 0.0), "Driver доступен в 38 день (среда)")
	ck(tr.trader_day_ok("Driver", 45, _weekday_for_day(45), 0.0), "Driver доступен в 45 день (среда)")
	ck(not tr.trader_day_ok("Driver", 18, _weekday_for_day(18), 0.0), "Driver не доступен в четверг")
	ck(not tr.trader_day_ok("Hunter", 19, _weekday_for_day(19), 50.0), "Hunter недоступен до 20 дня")
	ck(not tr.trader_day_ok("Hunter", 20, _weekday_for_day(20), 49.0), "Hunter требует репутацию >= 50")
	ck(tr.trader_day_ok("Hunter", 20, _weekday_for_day(20), 50.0), "Hunter доступен в 20 день (суббота)")
	ck(not tr.trader_day_ok("Hunter", 21, _weekday_for_day(21), 50.0), "Hunter не доступен в воскресенье")
	ck(tr.trader_day_ok("Hunter", 34, _weekday_for_day(34), 50.0), "Hunter доступен в 34 день (суббота)")
	for d in [30, 31, 35, 39]:
		ck(not tr.trader_day_ok("Generalist", d, _weekday_for_day(d), 50.0), "стационарные уехали в " + str(d) + " день")
		ck(not tr.trader_day_ok("Doctor", d, _weekday_for_day(d), 50.0), "Doctor отсутствует в " + str(d) + " день")
		ck(not tr.trader_day_ok("Gunsmith", d, _weekday_for_day(d), 50.0), "Gunsmith отсутствует в " + str(d) + " день")
	ck(tr.trader_day_ok("Generalist", 40, _weekday_for_day(40), 50.0), "стационарные вернулись в 40 день")
	ck(tr.trader_day_ok("Gunsmith", 40, _weekday_for_day(40), 50.0), "Gunsmith вернулся в 40 день")
	tr.queue_free()

func t_day_gate_blocks_open_trader_window_even_with_live_node() -> void:
	var map := Node.new()
	map.name = "Map"
	root.add_child(map)
	var core := Node.new()
	core.name = "Core"
	map.add_child(core)
	var events: Array[String] = []
	var stub := FakeUIManager.new()
	stub.name = "UI"
	stub.events = events
	core.add_child(stub)
	var iface := FakeInterface.new()
	iface.name = "Interface"
	stub.add_child(iface)
	var inv := Node.new()
	inv.name = "InventoryGrid"
	iface.add_child(inv)
	iface.inventoryGrid = inv
	var item_node := FakeItemNode.new()
	var sd := FakeSlotData.new()
	var item := FakeItemData.new()
	item.file = "VIRVE"
	sd.itemData = item
	item_node.slotData = sd
	inv.add_child(item_node)
	var mod_ui := FakePanel.new()
	mod_ui.name = "VTKUI"
	mod_ui.events = events
	root.add_child(mod_ui)
	var sim := FakeSimulation.new()
	sim.name = "Simulation"
	sim.day = 5
	root.add_child(sim)

	var trader := FakeTrader.new()
	trader.name = "Gunsmith"
	trader.add_to_group("Trader")
	var td := Node.new()
	td.name = "Gunsmith"
	trader.traderData = td
	map.add_child(trader)

	var tr := TestTravel.new()
	root.add_child(tr)
	tr.game_data = FakeGameData.new()
	ck(tr.has_virve(), "VIRVE есть, но события ещё не было")
	ck(not tr.open_trader_window("Gunsmith"), "звонок Gunsmith на 5 день отклонён даже при живой ноде")
	ck(events.is_empty(), "при отказе по календарю не вызываются F3 и OpenTrader")

	sim.day = 10
	ck(tr.open_trader_window("Gunsmith"), "на 10 день звонок Gunsmith разрешён")
	ck(events == ["panel_closed", "trader_opened"], "порядок закрытия F3 и OpenTrader сохранён: " + str(events))
	ck(stub.supply_size == -1, "в этом тесте нода без supply - проверяется только гейт")

	tr.queue_free()
	sim.free()
	map.free()
	mod_ui.free()

func t_remote_trader_prepares_supply_before_opening() -> void:
	var map := Node.new()
	map.name = "Map"
	root.add_child(map)
	var core := Node.new()
	core.name = "Core"
	map.add_child(core)
	var stub := FakeUIManager.new()
	stub.name = "UI"
	core.add_child(stub)

	var inst := FakeRemoteTrader.new()
	var timer := Timer.new()
	timer.wait_time = 30.0
	inst.timer = timer
	inst.add_child(timer)
	var td := Node.new()
	td.name = "Gunsmith"
	inst.traderData = td
	map.add_child(inst)

	var tr := TestTravel.new()
	root.add_child(tr)
	tr._prepare_remote_trader(inst)
	ck(inst.force, "удалённая нода помечена force, чтобы _ready не отключил её")
	ck(inst.supply.size() == 40, "supply заполнен до открытия окна (" + str(inst.supply.size()) + ")")
	ck(inst.visible and inst.process_mode != Node.PROCESS_MODE_DISABLED, "удалённая нода остаётся активной")
	ck(tr._open_trader_node(inst, "Gunsmith"), "OpenTrader вызван для подготовленной ноды")
	ck(stub.supply_size == 40, "в OpenTrader передана нода с непустой сеткой (" + str(stub.supply_size) + ")")

	tr.queue_free()
	inst.free()
	map.free()

class FakeSimulation extends Node:
	var day := 1

	func Weekday() -> String:
		var names := ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
		return names[(day - 1) % 7]

class FakeRemoteTrader extends Node3D:
	var traderData: Node = null
	var timer: Timer = null
	var force := false
	var supply: Array = []
	var traderBucket: Array = []

	func FillTraderBucket() -> void:
		for i in 4:
			traderBucket.append(i)

	func CreateSupply() -> void:
		supply.clear()
		for i in 40:
			supply.append(i)

	func Deactivate() -> void:
		if force:
			return
		visible = false
		process_mode = Node.PROCESS_MODE_DISABLED

func t_event_trader_starts_event_and_waits_for_node() -> void:
	var map := Node.new()
	map.name = "Map"
	root.add_child(map)
	var es := FakeEventSystem.new()
	es.name = "EventSystem"
	map.add_child(es)

	var tr := TestTravel.new()
	root.add_child(tr)
	var ok: bool = await tr._await_event_trader("Driver", 0.25, 0.6)
	ck(ok, "событийный трейдер появляется после запуска скрипта события")
	ck(es.calls == ["Driver"], "запущен скрипт события Driver: " + str(es.calls))
	ck(tr.is_trader_active("Driver"), "живая нода Driver активна для расчёта точки телепорта")

	es.free()
	tr.queue_free()
	map.free()

func t_event_trader_uses_live_node_without_event_call() -> void:
	var map := Node.new()
	map.name = "Map"
	root.add_child(map)
	var es := FakeEventSystem.new()
	es.name = "EventSystem"
	map.add_child(es)
	var trader := FakeTrader.new()
	trader.name = "Hunter"
	trader.add_to_group("Trader")
	var td := Node.new()
	td.name = "Hunter"
	trader.traderData = td
	map.add_child(trader)

	var tr := TestTravel.new()
	root.add_child(tr)
	var ok: bool = await tr._await_event_trader("Hunter", 0.25, 0.25)
	ck(ok, "активный Hunter не требует повторного запуска события")
	ck(es.calls.is_empty(), "скрипт события не запускается повторно")
	ck(tr.find_trader("Hunter") == trader, "используется живая нода Hunter")

	tr.queue_free()
	es.free()
	map.free()

func t_event_trader_teleport_rejected_before_event_day() -> void:
	# Телепорт к событийному трейдеру до его дня/расписания не должен грузить
	# карту и принудительно запускать событие.
	var sim := FakeSimulation.new()
	sim.name = "Simulation"
	sim.day = 5
	root.add_child(sim)
	var loader := FakeLoader.new()
	loader.name = "Loader"
	root.add_child(loader)
	var tr := TestTravel.new()
	root.add_child(tr)
	tr.travel_to_trader({"name": "Driver", "map": "Highway"})
	ck(loader.loaded == "", "до 17 дня телепорт к Driver не загружает Highway")
	ck(loader.messages.any(func(m: String): return m.contains("not available now")),
		"до события показывается отказ: " + str(loader.messages))
	sim.day = 17
	tr.travel_to_trader({"name": "Driver", "map": "Highway"})
	ck(loader.loaded == "Highway", "в 17 день телепорт к Driver загружает Highway")
	tr._busy = false
	loader.free()
	sim.free()
	tr.free()

class FakeBus extends Node3D:
	var waypoints: Array[Node3D] = []
	var waypointIndex := 0

	func Detection() -> void:
		pass

func t_driver_teleport_uses_next_bus_stop() -> void:
	# Bus spawns away from any stop; teleport must land at the first stop on
	# its route so the player can board when the bus pulls up and opens doors.
	var map := Node3D.new()
	map.name = "Map"
	root.add_child(map)
	var bus := FakeBus.new()
	bus.name = "Bus"
	bus.global_position = Vector3(0.0, 0.0, 0.0)
	map.add_child(bus)
	var driver := FakeTrader.new()
	driver.name = "Driver"
	driver.add_to_group("Trader")
	var td := Node.new()
	td.name = "Driver"
	driver.traderData = td
	driver.global_position = Vector3(0.86, 0.67, 5.2)
	bus.add_child(driver)
	var wps: Array[Node3D] = []
	for z in [0.0, 20.0, 40.0, 60.0, 85.0]:
		var wp := Node3D.new()
		wp.name = "AI_VP"
		wp.global_position = Vector3(0.0, 0.0, z)
		map.add_child(wp)
		wps.append(wp)
	bus.waypoints = wps
	bus.waypointIndex = 1
	for spec in [["Stop_Behind", -28.0, -25.0], ["Stop_Next", 42.0, 45.0], ["Stop_Far", 82.0, 85.0]]:
		var sign := Node3D.new()
		sign.name = str(spec[0])
		sign.position = Vector3(0.0, 0.0, float(spec[1]))
		map.add_child(sign)
		var stop := Node3D.new()
		stop.name = "Stop"
		sign.add_child(stop)
		stop.global_position = Vector3(0.0, 0.0, float(spec[2]))
		stop.add_to_group("Stop")

	var tr := TestTravel.new()
	root.add_child(tr)
	var pt: Variant = tr._trader_point({"name": "Driver", "map": "Highway"})
	ck(pt is Vector3, "Driver point resolved: " + str(pt))
	if pt is Vector3:
		ck(absf((pt as Vector3).z - 43.0) < 2.5 and absf((pt as Vector3).x) < 3.0,
			"teleport lands at the next bus stop (42..45), got " + str(pt))
		ck((pt as Vector3).distance_to(Vector3.ZERO) > 30.0, "teleport is not at bus spawn")
	ck(tr._look_at.distance_to(bus.global_position) < 3.0, "player faces the bus: " + str(tr._look_at))

	tr.free()
	map.free()

class FakeLoader extends Node:
	var loaded := ""
	var messages: Array[String] = []

	func Message(text: String, _color: Color) -> void:
		messages.append(text)

	func LoadScene(scene: String) -> void:
		loaded = scene

class FakeEventSystem extends Node:
	var calls: Array[String] = []
	var map_node: Node = null

	func Driver() -> void:
		calls.append("Driver")
		var trader := FakeTrader.new()
		trader.name = "Bus_Driver"
		trader.add_to_group("Trader")
		var td := Node.new()
		td.name = "Driver"
		trader.traderData = td
		get_parent().add_child(trader)

	func Gathering() -> void:
		calls.append("Gathering")

func t_map_rollback_restores_snapshot() -> void:
	var tr := TestTravel.new()
	root.add_child(tr)
	var gd := FakeGameData.new()
	tr.game_data = gd

	var snap := tr._map_state()
	ck(str(snap.get("currentMap")) == "Village", "_map_state снимает currentMap")
	ck(str(snap.get("previousMap")) == "Cabin", "_map_state снимает previousMap")

	# Так выглядит отказ: цель записана, карта не загрузилась.
	gd.currentMap = "Terminal"
	gd.previousMap = "Village"
	tr._restore_map(snap)
	ck(gd.currentMap == "Village", "откат возвращает currentMap")
	ck(gd.previousMap == "Cabin", "откат возвращает previousMap")

	tr.queue_free()

func t_map_rollback_without_game_data() -> void:
	var tr := TestTravel.new()
	root.add_child(tr)
	tr.game_data = null
	ck(tr._map_state().is_empty(), "без GameData снимок пуст")
	tr._restore_map({})
	ck(true, "откат на пустом снимке не падает")
	tr.queue_free()

# travel_arrived приходит из compiler-spawn-post, а Spawn() вызывается уже
# после сброса isCaching, поэтому ждать «начала кэша» в этой ветке нечего:
# флаг больше не поднимется, и цикл выстоит весь CACHE_ENTER_WAIT_FRAMES.
func t_await_map_ready_confirmed_skips_enter() -> void:
	var tr := TestTravel.new()
	root.add_child(tr)
	tr.game_data = FakeGameData.new()
	var t0 := Time.get_ticks_msec()
	await tr._await_map_ready(true)
	var ms := Time.get_ticks_msec() - t0
	ck(ms < 1000, "подтверждённый spawn не ждёт фазу кэша (" + str(ms) + " мс)")
	tr.queue_free()

func t_map_arrived_needs_matching_scene() -> void:
	var tr := TestTravel.new()
	root.add_child(tr)
	# Без current_scene _current_map_name() отдаёт "", и пустая цель не должна
	# считаться совпадением: иначе отказ загрузки выглядел бы как успех.
	ck(not tr._map_arrived("Village"), "без текущей сцены карта не подтверждена")
	ck(not tr._map_arrived(""), "пустая цель не подтверждается")
	tr.queue_free()
