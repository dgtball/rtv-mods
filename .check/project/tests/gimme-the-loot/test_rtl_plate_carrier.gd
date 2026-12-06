extends SceneTree

const Boot = preload("res://mods/RoadToLoot/RTLBoot.gd")
const Category = preload("res://mods/RoadToLoot/RTLCategory.gd")
const Display = preload("res://mods/RoadToLoot/RTLDisplay.gd")
const Pool = preload("res://mods/RoadToLoot/RTLPool.gd")
const RTLRoll = preload("res://mods/RoadToLoot/RTLRoll.gd")
const Store = preload("res://mods/RoadToLoot/RTLStore.gd")
const Sidecar = preload("res://mods/RoadToLoot/RTLSidecar.gd")

class ProbeItemData extends RefCounted:
	var name: String = ""
	var type: String = ""
	var file: String = ""
	var slots: Array = []

class ProbeItem extends Panel:
	var slotData = null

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

func _clothing_has_wear() -> bool:
	for e in Pool.entries("clothing"):
		if str(e.get("stat", "")) == "wear":
			return true
	return false

func _has_stat(affixes: Array, stat: String) -> bool:
	for a in affixes:
		if a is Dictionary and str(a.get("stat", "")) == stat:
			return true
	return false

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

	var wear_profiles: Array = Pool.entry("clothing", "wear").get("profiles", [])
	ck(wear_profiles.size() > 0 or _clothing_has_wear(), "clothing pool has wear")
	ck(wear_profiles.has("helmet"), "helmet in wear profiles")
	ck(wear_profiles.has("armor_plate"), "armor plate in wear profiles")
	ck(not wear_profiles.has("rig"), "rig excluded from wear profiles")

	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var helmet_wear_seen := false
	var rig_wear_seen := false
	var plate_wear_seen := false
	for _i in range(120):
		var hw := RTLRoll.build_affixes("clothing", 3, helmet, [], rng, 80.0)
		for a in hw:
			if str(a.get("stat", "")) == "wear":
				helmet_wear_seen = true
			ck(str(a.get("stat", "")) != "unbreakable" or not _has_stat(hw, "wear"), "helmet: wear/unbreakable conflict")
		var rw := RTLRoll.build_affixes("clothing", 3, rig, [], rng, 80.0)
		for a in rw:
			if str(a.get("stat", "")) == "wear":
				rig_wear_seen = true
		var pw := RTLRoll.build_affixes("clothing", 3, plate, [], rng, 80.0)
		for a in pw:
			if str(a.get("stat", "")) == "wear":
				plate_wear_seen = true
	ck(helmet_wear_seen, "helmet can roll wear")
	ck(not rig_wear_seen, "rig never rolls wear")
	ck(plate_wear_seen, "armor plate can roll wear")

	var rig_sd := SlotData.new()
	rig_sd.itemData = rig
	var nested_plate := _item("SteelPlate", "Armor", [])
	var nested_other := _item("Battery", "Electronics", ["Light"])
	rig_sd.nested = [nested_other, nested_plate]
	var rolled := Boot.roll_nested_plates(rig_sd, {"rarity_roll": 1, "corpse": false, "joker": false}, 1.0, 3, [])
	ck(rolled == 1, "rolled one nested plate")
	ck(Store.has_tier(nested_plate), "nested plate stamped")
	ck(Sidecar.get_uid(nested_plate) != "", "nested plate has uid")
	ck(not Store.has_tier(nested_other), "non-plate nested untouched")
	ck(not Store.is_stamped(nested_other), "non-plate nested not stamped")

	var boot := Boot.new()
	var p_plate := _item("AP", "Armor", [])
	var p_uid := p_plate.file + "|1|1"
	Sidecar.set_uid(p_plate, p_uid)
	Store.stamp(p_plate, 2, [{"stat": "wear", "value": 0.15, "unit": "pct"}])
	var p_rig_sd := SlotData.new()
	p_rig_sd.itemData = _item("Rig2", "Rig", ["Rig"])
	p_rig_sd.nested = [p_plate]
	var sidecar_data := {
		"v": 3,
		"items": {},
		"by_uid": {p_uid: {"t": 2, "a": [{"stat": "wear", "value": 0.15, "unit": "pct"}], "file": p_plate.file}},
		"by_ft": {}
	}
	var live_plate := _item("AP", "Armor", [])
	Sidecar.set_uid(live_plate, p_uid)
	var live_rig := SlotData.new()
	live_rig.itemData = _item("Rig2b", "Rig", ["Rig"])
	live_rig.nested = [live_plate]
	var panel := ProbeItem.new()
	panel.slotData = live_rig
	var grid := Node.new()
	grid.add_child(panel)
	boot._persist._apply_grid("inv", grid, sidecar_data)
	ck(Store.tier(live_plate) == 2, "nested plate restored from by_uid")
	ck(Store.affixes(live_plate).size() == 1, "nested plate affix restored")

	panel.free()
	grid.free()
	boot.free()

	var allowed_plate := ["protection", "wear", "unbreakable", "max_hp", "regen", "low_hp_regen"]
	var boot2 := Boot.new()
	boot2._debug._enabled = true
	boot2._debug._force_tier = 3
	var plate_only_ok := true
	for s in range(120):
		var rpp := RandomNumberGenerator.new()
		rpp.seed = 7000 + s
		var pr: Dictionary = boot2.roll_for_plate(_item("Plate%d" % s, "Armor", []), {"rarity_roll": 1})
		var pa: Array = pr.get("affixes", [])
		for a in pa:
			if not allowed_plate.has(str(a.get("stat", ""))):
				plate_only_ok = false
	ck(plate_only_ok, "plate rolled by helper has only allowed 6 stats")

	var rig_no_ub := true
	for s in range(200):
		var rgr := RandomNumberGenerator.new()
		rgr.seed = 8000 + s
		var rr: Dictionary = boot2.roll_for(_item("Rig%d" % s, "Rig", ["Rig"]), {"rarity_roll": 1}, rgr, -1.0)
		for a in rr.get("affixes", []):
			if str(a.get("stat", "")) == "unbreakable":
				rig_no_ub = false
	ck(rig_no_ub, "rig rolled at legendary does not contain unbreakable")

	var helmet_ub := false
	for s in range(800):
		var rgh := RandomNumberGenerator.new()
		rgh.seed = 9000 + s
		var hr: Dictionary = boot2.roll_for(_item("Helm%d" % s, "Helmet", ["Helmet"]), {"rarity_roll": 1}, rgh, -1.0)
		for a in hr.get("affixes", []):
			if str(a.get("stat", "")) == "unbreakable":
				helmet_ub = true
	ck(helmet_ub, "helmet may contain unbreakable when forced/eligible by profile")
	boot2.free()

	var disp := Display.new()
	var d_color := Color(1, 1, 1, 1)

	# standalone plate tooltip shows plate's own affixes
	var standalone_plate := _item("Solo Plate", "Armor", [])
	var standalone_sd := SlotData.new()
	standalone_sd.itemData = standalone_plate
	Store.stamp(standalone_sd, 2, [{"stat": "wear", "value": 0.15, "unit": "pct"}])
	var solo_specs: Array = disp.tooltip_affix_specs(standalone_sd, d_color)
	ck(solo_specs.size() == 1, "standalone plate tooltip shows its own affix row")
	if solo_specs.size() > 0:
		ck(str(solo_specs[0].get("label", "")).find("Wear Resistance") != -1, "standalone plate affix label")
		ck(str(solo_specs[0].get("label", "")).find("Solo Plate") == -1, "standalone plate has no source prefix")

	# rig with own affix + plate with 6 affixes => normal rows, no prefix, no duplicates
	var d_rig_sd := SlotData.new()
	d_rig_sd.itemData = _item("RigD", "Rig", ["Rig"])
	Store.stamp(d_rig_sd, 3, [{"stat": "max_hp", "value": 0.1, "unit": "pct"}])
	var d_plate := _item("Steel Plate", "Armor", [])
	Store.stamp(d_plate, 2, [
		{"stat": "wear", "value": 0.15, "unit": "pct"},
		{"stat": "protection", "value": 1.0, "unit": "flat"},
		{"stat": "max_hp", "value": 0.05, "unit": "pct"},
		{"stat": "regen", "value": 0.02, "unit": "rate"},
		{"stat": "low_hp_regen", "value": 0.03, "unit": "rate"},
		{"stat": "unbreakable", "value": 1.0, "unit": "flag"},
	])
	d_rig_sd.nested = [d_plate]
	var specs: Array = disp.tooltip_affix_specs(d_rig_sd, d_color)
	var labels: Array = []
	var stats: Array = []
	for s in specs:
		if s is Dictionary:
			labels.append(str(s.get("label", "")))
			stats.append(str(s.get("stat", "")))
	ck(specs.size() == 6, "rig+plate 6 affixes produce 6 rows (max_hp sums): " + str(stats))
	for lbl in labels:
		ck(str(lbl).find("Steel Plate") == -1, "no plate name prefix in tooltip: " + str(lbl))
		ck(str(lbl).find("Armor Plate") == -1, "no Armor Plate prefix in tooltip: " + str(lbl))
	var max_hp_rows := 0
	for st in stats:
		if st == "max_hp":
			max_hp_rows += 1
	ck(max_hp_rows == 1, "same stat from rig and plate sums into one row")
	ck(stats.has("wear"), "inherited plate wear shown")
	ck(stats.has("unbreakable"), "inherited plate unbreakable shown")
	ck(stats.has("protection"), "inherited plate protection shown")
	ck(stats.has("regen"), "inherited plate regen shown")
	ck(stats.has("low_hp_regen"), "inherited plate low_hp_regen shown")

	# tooltip reflects inherited plate affixes even when rig is viewed unequipped
	var uneq_rig_sd := SlotData.new()
	uneq_rig_sd.itemData = _item("RigU", "Rig", ["Rig"])
	var uneq_plate := _item("Uneq Plate", "Armor", [])
	Store.stamp(uneq_plate, 1, [{"stat": "regen", "value": 0.04, "unit": "rate"}])
	uneq_rig_sd.nested = [uneq_plate]
	var uneq_specs: Array = disp.tooltip_affix_specs(uneq_rig_sd, d_color)
	var uneq_stats: Array = []
	for s in uneq_specs:
		if s is Dictionary:
			uneq_stats.append(str(s.get("stat", "")))
	ck(uneq_stats.has("regen"), "unequipped rig tooltip includes inherited plate affix")

	print("")
	if fails > 0:
		print("FAILED: %d" % fails)
		quit(1)
	else:
		print("tests passed")
		quit(0)
