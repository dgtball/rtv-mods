extends SceneTree

const Category = preload("res://mods/RoadToLoot/RTLCategory.gd")
const Store = preload("res://mods/RoadToLoot/RTLStore.gd")
const Sidecar = preload("res://mods/RoadToLoot/RTLSidecar.gd")

class ProbeItemData extends RefCounted:
	var name: String = ""
	var type: String = ""
	var file: String = ""
	var slots: Array = []

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    " + msg)
	else:
		fails += 1
		print("FAIL  " + msg)

func _item(n: String, t: String, slots: Array) -> ProbeItemData:
	var i := ProbeItemData.new()
	i.name = n
	i.type = t
	i.file = "res://Items/%s/%s.tres" % [t, n]
	i.slots = slots
	return i

func _init() -> void:
	var plate = _item("Plate", "Armor", [])
	var helmet = _item("Helmet", "Helmet", ["Helmet"])
	var rig = _item("Rig", "Rig", ["Rig"])

	ck(Category.is_armor_plate(plate), "armor plate recognized")
	ck(not Category.is_armor_plate(helmet), "helmet is not nested plate")
	ck(not Category.is_armor_plate(rig), "rig is not nested plate")
	ck(not Category.is_armor_plate(null), "null is not armor plate")

	Store.stamp(plate, 3, [{"stat": "wear", "value": 0.2, "unit": "pct"}])
	ck(Store.tier(plate) == 3, "stamp tier on ItemData")
	ck(Store.affixes(plate).size() == 1, "stamp affixes on ItemData")
	ck(Store.is_stamped(plate), "ItemData stamped")

	var uid := Sidecar.ensure_uid(plate)
	ck(uid != "", "plate uid assigned")
	ck(Sidecar.get_uid(plate) == uid, "plate uid readable")

	print("")
	if fails > 0:
		print("FAILED: %d" % fails)
		quit(1)
	else:
		print("tests passed")
		quit(0)
