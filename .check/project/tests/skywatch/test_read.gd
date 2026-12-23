extends SceneTree

const LF = preload("res://mods/SkyWatch/LineFormat.gd")

var fails := 0


func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)


func _init() -> void:
	t_read_sim()
	t_read_watch()
	print("")
	if fails == 0:
		print("SkyWatch read tests passed")
		quit(0)
	else:
		print("SkyWatch read tests failed: ", fails)
		quit(1)


class FakeSim extends Node:
	var day := 7
	var time := 1835.0
	var weather := "Rain"
	var season := 2

	func Weekday() -> String:
		return "Wednesday"


class FakeItemData extends RefCounted:
	var file: String = ""

	func _init(f: String = "") -> void:
		file = f


class FakeSlotData extends RefCounted:
	var itemData: FakeItemData = null

	func _init(f: String = "") -> void:
		itemData = FakeItemData.new(f)


class FakeItem extends Node:
	var slotData: FakeSlotData = null

	func _init(f: String = "") -> void:
		slotData = FakeSlotData.new(f)


func t_read_sim() -> void:
	var s = FakeSim.new()
	var st: Dictionary = LF.sim_state(s)
	ck(st["day"] == 7, "day read")
	ck(st["time"] == 1835.0, "time read")
	ck(st["winter"] == true, "season 2 is winter (Review Focus 3)")
	ck(st["weekday"] == "Wednesday", "weekday from Weekday()")
	s.season = 1
	ck(LF.sim_state(s)["winter"] == false, "season 1 is summer")
	ck(LF.sim_state(null).is_empty(), "null sim -> empty state")


func t_read_watch() -> void:
	ck(LF.watch_level_of(null) == 0, "no equipment -> no watch (Review Focus 2)")
	var eq := Node.new()             # Equipment panel with slots
	ck(LF.watch_level_of(eq) == 0, "short equipment -> no watch")
	for _i in range(18):
		eq.add_child(Node.new())     # 18 slots, no Time slot
	ck(LF.watch_level_of(eq) == 0, "18 empty slots -> no watch")
	var slot := Node.new()
	eq.add_child(slot)               # 19th child = Time slot, empty
	ck(LF.watch_level_of(eq) == 0, "empty time slot -> no watch")
	# Item in slot: FakeItem with slotData.itemData.file
	var item := FakeItem.new("Watch_Tactical")
	slot.add_child(item)
	ck(LF.watch_level_of(eq) == 2, "tactical watch in slot")
	item.slotData.itemData.file = "Alarm_Clock"
	ck(LF.watch_level_of(eq) == 1, "alarm clock in slot")
	# malformed item with no slotData -> 0
	var bad := Node.new()
	slot.remove_child(item)
	slot.add_child(bad)
	ck(LF.watch_level_of(eq) == 0, "item without slotData -> no watch")
