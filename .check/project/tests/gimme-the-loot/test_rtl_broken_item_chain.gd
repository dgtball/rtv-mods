extends SceneTree

# Regression: a shelter container can be saved with SlotData.itemData pointing
# at another SlotData (or at nothing). Vanilla Item.Initialize dereferences
# `slotData.itemData.file` and dies in set_name() with an empty name. The repair
# must restore a real ItemData before any Item node is created.

const Store = preload("res://mods/RoadToLoot/RTLStore.gd")

class ProbeItemData extends RefCounted:
	var file: String = ""
	var name: String = ""
	var type: String = "Misc"
	var slots: Array = []

class ProbeSlot extends RefCounted:
	var itemData = null
	var nested: Array = []
	var storage: Array = []
	var condition: float = 100.0
	var amount: int = 0

class ProbeFurnitureSave extends RefCounted:
	var storage: Array = []

class ProbeItemSave extends RefCounted:
	var slotData = null

class ProbeShelter extends RefCounted:
	var furnitures: Array = []
	var items: Array = []

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _item(file: String) -> ProbeItemData:
	var d := ProbeItemData.new()
	d.file = file
	d.name = file
	return d

func _slot(d) -> ProbeSlot:
	var s := ProbeSlot.new()
	s.itemData = d
	return s

func _init() -> void:
	# Exact shape from the failing save: Cabinet (Office) held one slot whose
	# itemData was a *SlotData* of a partially extracted battery; the outer slot
	# carried a GTL uid of a winter jacket.
	var battery := _item("Batteries")
	var inner := _slot(battery)
	var outer := _slot(inner)
	outer.set_meta("rtl_uid", "Jacket_Winter_Blue|572006|663710")
	outer.set_meta("rtl_loot_tier", 2)
	outer.set_meta("rtl_loot_affixes", [{"stat": "capacity", "unit": "kg", "value": 2.0}])

	ck(not Store.has_usable_item_data(outer), "broken chain: no usable itemData")
	ck(Store.repair_item_data(outer), "broken chain: repair succeeds")
	ck(outer.itemData == battery, "broken chain: innermost real ItemData restored")
	ck(str(outer.itemData.file) == "Batteries", "broken chain: vanilla .file is no longer empty")
	ck(not Store.has_meta_rtl(outer), "broken chain: stale jacket roll removed from the slot")

	# A slot with no itemData at all cannot be repaired in place.
	var empty := ProbeSlot.new()
	ck(not Store.repair_item_data(empty), "empty slot: repair refuses")

	# A cycle must terminate instead of hanging the loader.
	var a := ProbeSlot.new()
	var b := ProbeSlot.new()
	a.itemData = b
	b.itemData = a
	ck(not Store.repair_item_data(a), "cycle: repair refuses")

	# Array repair drops entries that cannot be repaired and keeps the rest.
	var good := _slot(_item("Matches"))
	var arr: Array = [good, outer, empty, null]
	var repaired: int = Store.repair_slot_array(arr)
	ck(repaired == 2, "array repair: changed two entries")
	ck(arr.size() == 2, "array repair: unrecoverable entries removed")
	ck(arr.has(good) and arr.has(outer), "array repair: recoverable entries kept")
	ck(Store.has_usable_item_data(outer), "array repair: chain repaired in place")

	# Idempotence: a second pass must not change a clean slot.
	ck(not Store.repair_item_data(outer), "clean slot: second repair is a no-op")
	ck(Store.repair_slot_array(arr) == 0, "clean array: second pass is a no-op")

	# Shelter save: container storage and floor items both reach vanilla before
	# any UI exists. Repairing the saved resource before LoadShelter() reads it
	# keeps both paths from dereferencing a SlotData as an ItemData.
	var saved := ProbeShelter.new()
	var cabinet := ProbeFurnitureSave.new()
	var stored := _slot(_slot(_item("Batteries")))
	cabinet.storage = [stored]
	var floor := ProbeItemSave.new()
	floor.slotData = _slot(_slot(_item("Matches")))
	var dead := ProbeItemSave.new()
	dead.slotData = ProbeSlot.new()
	saved.furnitures = [cabinet]
	saved.items = [floor, dead]
	ck(Store.repair_shelter_save(saved) == 3, "shelter save: repairs storage, floor and drops dead entry")
	ck(str(stored.itemData.file) == "Batteries", "shelter save: container chain restored")
	ck(str(floor.slotData.itemData.file) == "Matches", "shelter save: floor chain restored")
	ck(saved.items.size() == 1 and saved.items[0] == floor, "shelter save: unrecoverable floor item removed")
	ck(Store.repair_shelter_save(saved) == 0, "shelter save: second pass is a no-op")

	print("")
	if fails > 0:
		print("FAILED: %d" % fails)
		quit(1)
	else:
		print("tests passed")
		quit(0)
