extends SceneTree

# Regression for "IFAK/Juice/Splint show a tier and affixes after loading".
# Those items are Category.OTHER: they never roll. A roll can only reach them
# through a restore/mirror/adopt path that forgot to check rollability, so the
# store itself must refuse to stamp them and scrub any stale poison on read.

const Store = preload("res://mods/RoadToLoot/RTLStore.gd")
const Sidecar = preload("res://mods/RoadToLoot/RTLSidecar.gd")

class FakeItemData extends RefCounted:
	var file: String = "IFAK"
	var type: String = "Medical"
	var slots: Array = []

class FakeSlot extends RefCounted:
	var itemData = null
	var loot_tier: int = 0
	var loot_affixes: Array = []

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _rollable(file: String, type: String, slots: Array) -> FakeItemData:
	var d := FakeItemData.new()
	d.file = file
	d.type = type
	d.slots = slots
	return d

func _slot(itemData) -> FakeSlot:
	var s := FakeSlot.new()
	s.itemData = itemData
	return s

func _init() -> void:
	# --- a non-rollable slot refuses a stamp even when called directly ---
	var ifak := _slot(_rollable("IFAK", "Medical", []))
	Store.stamp(ifak, 3, [{"stat": "damage", "value": 0.2}])
	ck(Store.tier(ifak) == 0, "non-rollable: stamp refused")
	ck(Store.affixes(ifak).is_empty(), "non-rollable: no affixes after stamp")
	ck(not ifak.has_meta("rtl_loot_tier"), "non-rollable: slot meta not written")
	ck(not ifak.itemData.has_meta("rtl_loot_tier"), "non-rollable: itemData meta not written")

	# --- a poisoned save gets scrubbed the first time anything reads it ---
	var poisoned := _slot(_rollable("Juice_Orange", "Food", []))
	poisoned.loot_tier = 2
	poisoned.loot_affixes = [{"stat": "stale"}]
	poisoned.set_meta("rtl_loot_tier", 2)
	poisoned.set_meta("rtl_loot_affixes", [{"stat": "stale"}])
	poisoned.set_meta("rtl_uid", "Gloves_Work|1|2")
	poisoned.itemData.set_meta("rtl_loot_tier", 2)
	poisoned.itemData.set_meta("rtl_loot_affixes", [{"stat": "stale"}])
	poisoned.itemData.set_meta("rtl_uid", "Gloves_Work|1|2")
	ck(Store.tier(poisoned) == 0, "non-rollable: poisoned tier reads as 0")
	ck(Store.affixes(poisoned).is_empty(), "non-rollable: poisoned affixes scrubbed")
	ck(not poisoned.has_meta("rtl_loot_tier"), "non-rollable: slot tier meta removed")
	ck(not poisoned.itemData.has_meta("rtl_loot_tier"), "non-rollable: itemData tier meta removed")
	ck(not poisoned.has_meta("rtl_uid"), "non-rollable: slot uid removed")
	ck(not poisoned.itemData.has_meta("rtl_uid"), "non-rollable: itemData uid removed")

	# --- a rollable source cannot mirror onto a non-rollable destination ---
	var akm := _slot(_rollable("AKM", "Rifle", ["Primary"]))
	Store.stamp(akm, 3, [{"stat": "damage", "value": 0.2}])
	Sidecar.set_uid(akm, "AKM|1|2")
	var splint := _slot(_rollable("Splint", "Medical", []))
	splint.set_meta("rtl_loot_tier", 1)
	splint.set_meta("rtl_uid", "Jeans_Black|9|8")
	ck(not Store.mirror(akm, splint), "non-rollable: mirror refused")
	ck(Store.tier(splint) == 0, "non-rollable: mirror left no tier")
	ck(Sidecar.get_uid(splint) == "", "non-rollable: mirror left no uid")

	# --- adopt cannot leak a uid or a roll onto a non-rollable target ---
	var adopted := _slot(_rollable("Splint", "Medical", []))
	ck(not Store.adopt(adopted, akm), "non-rollable: adopt refused")
	ck(Store.tier(adopted) == 0, "non-rollable: adopt left no tier")
	ck(Sidecar.get_uid(adopted) == "", "non-rollable: adopt left no uid")

	# --- ordinary rollable items are untouched ---
	var rifle := _slot(_rollable("AKM", "Rifle", ["Primary"]))
	Store.stamp(rifle, 2, [{"stat": "damage", "value": 0.1}])
	ck(Store.tier(rifle) == 2, "rollable: stamp still works")
	ck(Store.affixes(rifle).size() == 1, "rollable: affixes still stored")

	print("")
	if fails > 0:
		print("FAILED: %d" % fails)
		quit(1)
	else:
		print("tests passed")
		quit(0)
