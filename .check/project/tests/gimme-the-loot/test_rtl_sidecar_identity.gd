extends SceneTree

# Regression for "a plain container item gains somebody else's affix".
# Positional sidecar keys ("Nth item with this file") are not an identity: a
# freshly loaded plain item can occupy that slot and inherit an old roll. v3
# sidecars must ignore them; v2 must still migrate once.

const Boot = preload("res://mods/RoadToLoot/RTLBoot.gd")
const Store = preload("res://mods/RoadToLoot/RTLStore.gd")

class ProbeItemData extends RefCounted:
	var file: String = "AKM"
	var name: String = "AKM"

class ProbeSlot extends RefCounted:
	var itemData = null
	var loot_tier: int = 0
	var loot_affixes: Array = []

class ProbeItem extends Panel:
	var slotData = null

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _case(v: int, stale: Dictionary, want_tier: int, want_affix: bool, label: String) -> void:
	var path := "user://roadtoloot_moddata.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		ck(false, label + ": sidecar fixture written")
		return
	f.store_string(JSON.stringify({"v": v, "items": stale, "by_uid": {}, "by_ft": {}}))
	f.close()

	var boot := Boot.new()
	boot._persist._sidecar_invalidate()
	var data: Dictionary = boot._persist._sidecar_read()

	var root := Node.new()
	var item := ProbeItem.new()
	var sd := ProbeSlot.new()
	sd.itemData = ProbeItemData.new()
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
	_case(2, stale, 2, true, "v2 legacy item")

	var path := "user://roadtoloot_moddata.json"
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
