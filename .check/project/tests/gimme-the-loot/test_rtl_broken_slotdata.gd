extends SceneTree

# Regression: shelter/container saves can contain a SlotData-shaped entry with
# RTL meta/uid but missing itemData. GTL must never treat it as a real item,
# never copy/stamp/adopt a roll onto it, and never fabricate an empty shell.

const Boot = preload("res://mods/RoadToLoot/RTLBoot.gd")
const Store = preload("res://mods/RoadToLoot/RTLStore.gd")
const Sidecar = preload("res://mods/RoadToLoot/RTLSidecar.gd")

class BrokenSlot extends RefCounted:
	var itemData = null
	var condition: float = 35.0
	var amount: int = 23
	var nested: Array = []
	var storage: Array = []
	var position: float = 0.0
	var mode: int = 1
	var zoom: float = 1.0
	var chamber: bool = true
	var casing: bool = false
	var state: String = ""
	var loot_tier: int = 0
	var loot_affixes: Array = []

class GoodItemData extends RefCounted:
	var file: String = "AKM"
	var type: String = "Rifle"
	var slots: Array = ["Primary"]

class GoodSlot extends RefCounted:
	var itemData = null
	var nested: Array = []
	var storage: Array = []
	var condition: float = 100.0
	var amount: int = 0
	var position: float = 0.0
	var mode: int = 1
	var zoom: float = 1.0
	var chamber: bool = false
	var casing: bool = false
	var state: String = ""
	var loot_tier: int = 0
	var loot_affixes: Array = []

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _init() -> void:
	# Broken saved slot: no itemData, but has rtl metadata like a real roll.
	var broken := BrokenSlot.new()
	broken.set_meta("rtl_uid", "MP5K|1384577|731416")
	broken.set_meta("rtl_loot_tier", 1)
	broken.set_meta("rtl_loot_affixes", [{"stat": "aim_wobble", "unit": "pct", "value": 0.01}])
	broken.loot_tier = 1
	broken.loot_affixes = [{"stat": "aim_wobble", "unit": "pct", "value": 0.01}]

	ck(Store._item_data(broken) == null, "broken slot: no usable itemData")
	ck(Store.tier(broken) == 1, "broken slot: stale tier meta remains visible")
	ck(Store.affixes(broken).size() == 1, "broken slot: stale affixes meta remains visible")
	ck(not Store.is_stamped(broken), "broken slot: broken item not treated as stamped roll source")

	# Must not be a roll source/target.
	var good := GoodSlot.new()
	good.itemData = GoodItemData.new()
	Store.stamp(good, 2, [{"stat": "damage", "unit": "pct", "value": 0.1}])
	Sidecar.set_uid(good, "AKM|1|2")
	ck(not Store.mirror(good, broken), "broken slot: mirror into broken refused")
	ck(not Store.mirror(broken, good), "broken slot: mirror from broken refused")
	ck(not Store.adopt(broken, good), "broken slot: adopt into broken refused")
	ck(Sidecar.get_uid(broken) != "AKM|1|2", "broken slot: source uid not copied onto broken")
	ck(not Store.is_stamped(broken), "broken slot: broken item not treated as stamped roll source")

	# Sanitize must not crash and must not invent itemData.
	Store.sanitize_slot(broken)
	ck(broken.itemData == null, "broken slot: sanitize keeps itemData empty")

	# Copying fields from broken slotData must not fabricate an empty shell.
	var dst := GoodSlot.new()
	dst.itemData = null
	Boot._copy_slot_fields(broken, dst)
	ck(dst.itemData == null, "copy: missing itemData is not copied")

	# Copying from a valid slotData still works.
	var dst2 := GoodSlot.new()
	dst2.itemData = null
	Boot._copy_slot_fields(good, dst2)
	ck(dst2.itemData != null, "copy: valid itemData copied")
	ck(str(dst2.itemData.file) == "AKM", "copy: valid itemData preserved")

	# A saved slot can hold another SlotData in itemData. Copy must recover the
	# innermost real ItemData, never propagate the broken shell further.
	var battery := GoodItemData.new()
	battery.file = "Batteries"
	var inner := BrokenSlot.new()
	inner.itemData = battery
	var outer := BrokenSlot.new()
	outer.itemData = inner
	outer.set_meta("rtl_uid", "Jacket_Winter_Blue|572006|663710")
	var dst3 := GoodSlot.new()
	Boot._copy_slot_fields(outer, dst3)
	ck(dst3.itemData != null, "copy: nested SlotData is not left empty")
	ck(dst3.itemData is GoodItemData, "copy: nested SlotData is not propagated")
	ck(str(dst3.itemData.file) == "Batteries", "copy: innermost ItemData restored")

	print("")
	if fails > 0:
		print("FAILED: %d" % fails)
		quit(1)
	else:
		print("tests passed")
		quit(0)
