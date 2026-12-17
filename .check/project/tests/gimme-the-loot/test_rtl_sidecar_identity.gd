extends SceneTree

# Regression for "a plain item gains somebody else's affix / a non-rollable
# item shows a tier". Positional sidecar keys ("Nth item with this file") and
# by_ft ("file|tier") are not identities: after a reload a freshly loaded item
# can occupy that slot and inherit an old roll. v3+ sidecars ignore them, and
# v2 sidecars are no longer migrated at all. A uid is only valid for the file
# it names.

const Boot = preload("res://mods/RoadToLoot/RTLBoot.gd")
const Store = preload("res://mods/RoadToLoot/RTLStore.gd")
const Sidecar = preload("res://mods/RoadToLoot/RTLSidecar.gd")

class ProbeItemData extends RefCounted:
	var file: String = "AKM"
	var name: String = "AKM"
	var type: String = "Rifle"
	var slots: Array = ["Primary"]

class ProbeSlot extends RefCounted:
	var itemData = null
	var loot_tier: int = 0
	var loot_affixes: Array = []

class ProbeItem extends Panel:
	var slotData = null

var fails := 0
var path := "user://roadtoloot_moddata.json"

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _item(file: String, type: String, slots: Array) -> ProbeItemData:
	var d := ProbeItemData.new()
	d.file = file
	d.name = file
	d.type = type
	d.slots = slots
	return d

func _case(v: int, stale: Dictionary, want_tier: int, want_affix: bool, label: String, by_uid: Dictionary = {}, by_ft: Dictionary = {}, item_data = null) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		ck(false, label + ": sidecar fixture written")
		return
	f.store_string(JSON.stringify({"v": v, "items": stale, "by_uid": by_uid, "by_ft": by_ft}))
	f.close()

	var boot := Boot.new()
	boot._persist._sidecar_invalidate()
	var data: Dictionary = boot._persist._sidecar_read()

	var root := Node.new()
	var item := ProbeItem.new()
	var sd := ProbeSlot.new()
	sd.itemData = item_data if item_data != null else _item("AKM", "Rifle", ["Primary"])
	item.slotData = sd
	root.add_child(item)

	boot._persist._apply_all_under("cont", root, data)
	ck(Store.tier(sd) == want_tier, label + ": tier")
	if want_affix:
		ck(not Store.affixes(sd).is_empty(), label + ": affix restored")
	else:
		ck(Store.affixes(sd).is_empty(), label + ": no stale affix")

	item.free()
	root.free()

func _init() -> void:
	var stale := {"cont|AKM|0": {"t": 2, "a": [{"stat": "stale-affix"}]}}
	_case(3, stale, 0, false, "v3 plain container item")
	_case(2, stale, 0, false, "v2 legacy sidecar ignored")

	# A non-rollable item is never a roll target, even with poisoned metadata.
	var ifak := _item("IFAK", "Medical", [])
	var ifak_case := func() -> void:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify({"v": 4, "items": {}, "by_uid": {
			"IFAK|1|2": {"t": 3, "a": [{"stat": "foreign"}], "file": "IFAK"}
		}}))
		f.close()
		var boot := Boot.new()
		boot._persist._sidecar_invalidate()
		var data: Dictionary = boot._persist._sidecar_read()
		var root := Node.new()
		var item := ProbeItem.new()
		var sd := ProbeSlot.new()
		sd.itemData = ifak
		sd.loot_tier = 3
		sd.loot_affixes = [{"stat": "poison"}]
		sd.set_meta("rtl_loot_tier", 3)
		sd.set_meta("rtl_loot_affixes", [{"stat": "poison"}])
		sd.set_meta("rtl_uid", "IFAK|1|2")
		item.slotData = sd
		root.add_child(item)
		boot._persist._apply_all_under("cont", root, data)
		ck(Store.tier(sd) == 0, "non-rollable: poisoned tier scrubbed")
		ck(Store.affixes(sd).is_empty(), "non-rollable: poisoned affixes scrubbed")
		ck(Sidecar.get_uid(sd) == "", "non-rollable: poisoned uid scrubbed")
		item.free()
		root.free()
	ifak_case.call()

	# by_ft is a file+tier guess, not identity: a rolled item keeps its own
	# affixes even when a same-file/same-tier entry exists in an old sidecar.
	var own_case := func() -> void:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify({"v": 3, "items": {}, "by_uid": {}, "by_ft": {
			"AKM|2": [{"uid": "AKM|9|9", "a": [{"stat": "foreign"}]}]
		}}))
		f.close()
		var boot := Boot.new()
		boot._persist._sidecar_invalidate()
		var data: Dictionary = boot._persist._sidecar_read()
		var root := Node.new()
		var item := ProbeItem.new()
		var sd := ProbeSlot.new()
		sd.itemData = _item("AKM", "Rifle", ["Primary"])
		sd.loot_tier = 2
		sd.loot_affixes = [{"stat": "own"}]
		sd.set_meta("rtl_loot_tier", 2)
		sd.set_meta("rtl_loot_affixes", [{"stat": "own"}])
		item.slotData = sd
		root.add_child(item)
		boot._persist._apply_all_under("cont", root, data)
		ck(Store.tier(sd) == 2, "by_ft: own tier kept")
		ck(str(Store.affixes(sd)[0].get("stat", "")) == "own", "by_ft: own affix kept")
		item.free()
		root.free()
	own_case.call()

	# A by_uid entry whose key prefix disagrees with its own file is internally
	# inconsistent; it is dropped before it can reach any item.
	var bad_entry_case := func() -> void:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify({"v": 4, "items": {}, "by_uid": {
			"Gloves_Work|1|2": {"t": 3, "a": [{"stat": "foreign"}], "file": "AKM"}
		}}))
		f.close()
		var boot := Boot.new()
		boot._persist._sidecar_invalidate()
		var data: Dictionary = boot._persist._sidecar_read()
		ck(not data.get("by_uid", {}).has("Gloves_Work|1|2"),
			"inconsistent by_uid entry dropped on read")
	bad_entry_case.call()

	# A Jacket uid on a broken/uninitialized slot (empty file) is not identity.
	# Without this guard GTL treats stale jacket metadata as valid and can stamp
	# its roll onto whatever the slot later becomes, e.g. a partial battery.
	var empty_file_case := func() -> void:
		var restore := preload("res://mods/RoadToLoot/RTLRestore.gd").new()
		var sd := ProbeSlot.new()
		var data := ProbeItemData.new()
		data.file = ""
		data.type = ""
		data.slots = []
		sd.itemData = data
		Sidecar.set_uid(sd, "Jacket_Winter_Blue|572006|663710")
		ck(not restore._uid_matches_item("Jacket_Winter_Blue|572006|663710", data),
			"jacket uid does not match an item with no file")
		var by_uid := {"Jacket_Winter_Blue|572006|663710": {
			"t": 2, "a": [{"stat": "capacity"}], "file": "Jacket_Winter_Blue"}}
		var applied: bool = restore._try_by_uid(sd, null, by_uid)
		ck(not applied, "jacket roll not applied to a fileless item")
		ck(Store.tier(sd) == 0, "fileless item keeps no tier")
		ck(Sidecar.get_uid(sd) == "", "jacket uid cleared from a fileless item")
	empty_file_case.call()

	# A uid whose prefix names a different file is copied poison, not identity:
	# an item carrying it must not receive that entry's roll, and the uid goes.
	var foreign_case := func() -> void:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify({"v": 4, "items": {}, "by_uid": {
			"Gloves_Work|1|2": {"t": 3, "a": [{"stat": "foreign"}], "file": "Gloves_Work"}
		}}))
		f.close()
		var boot := Boot.new()
		boot._persist._sidecar_invalidate()
		var data: Dictionary = boot._persist._sidecar_read()
		var root := Node.new()
		var item := ProbeItem.new()
		var sd := ProbeSlot.new()
		sd.itemData = _item("AKM", "Rifle", ["Primary"])
		sd.set_meta("rtl_uid", "Gloves_Work|1|2")
		item.slotData = sd
		root.add_child(item)
		boot._persist._apply_all_under("cont", root, data)
		ck(Store.tier(sd) == 0, "foreign uid did not stamp a roll")
		ck(Sidecar.get_uid(sd) == "", "foreign uid cleared")
		item.free()
		root.free()
	foreign_case.call()

	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_finish()

func _finish() -> void:
	print("")
	if fails > 0:
		print("FAILED: %d" % fails)
		quit(1)
	else:
		print("tests passed")
		quit(0)
