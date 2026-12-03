extends SceneTree

const Appl = preload("res://mods/RoadToLoot/RTLStatsApplicator.gd")
const Store = preload("res://mods/RoadToLoot/RTLStore.gd")

class FakeItem extends Node:
	var slotData = null

class FakeSlotData extends Resource:
	var itemData = null
	var loot_affixes: Array = []
	var nested: Array = []

class FakePlateData extends RefCounted:
	var type: String = "Armor"
	var name: String = "Plate"
	var file: String = "res://Items/Armor/Plate.tres"
	var loot_affixes: Array = []

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _make_slot(slot_data) -> Node:
	var slot := Node.new()
	var item := FakeItem.new()
	item.slotData = slot_data
	slot.add_child(item)
	return slot

func _plate(affixes: Array) -> FakePlateData:
	var p := FakePlateData.new()
	p.loot_affixes = affixes.duplicate(true)
	return p

func _init() -> void:
	# equipped rig with own max_hp + inserted plate with max_hp/regen/low_hp_regen => totals sum
	var equipment := Node.new()
	var rig_sd := FakeSlotData.new()
	rig_sd.itemData = {"type": "Rig", "slots": ["Rig"], "insulation": 0.0}
	rig_sd.loot_affixes = [{"stat": "max_hp", "value": 0.1, "unit": "pct"}]
	rig_sd.nested = [
		_plate([
			{"stat": "max_hp", "value": 0.05, "unit": "pct"},
			{"stat": "regen", "value": 0.02, "unit": "pct"},
			{"stat": "low_hp_regen", "value": 0.03, "unit": "pct"},
		]),
	]
	equipment.add_child(_make_slot(rig_sd))

	var totals: Dictionary = Appl.totals_from_equipment(equipment)
	ck(absf(float(totals.get("max_hp", 0.0)) - 0.15) < 0.001, "equipped rig sums own + plate max_hp: " + str(totals.get("max_hp", 0.0)))
	ck(absf(float(totals.get("regen", 0.0)) - 0.02) < 0.001, "equipped rig inherits plate regen: " + str(totals.get("regen", 0.0)))
	ck(absf(float(totals.get("low_hp_regen", 0.0)) - 0.03) < 0.001, "equipped rig inherits plate low_hp_regen: " + str(totals.get("low_hp_regen", 0.0)))

	# unequipped rig with plate does not contribute equipped stat effects
	var unequipped_rig_sd := FakeSlotData.new()
	unequipped_rig_sd.itemData = {"type": "Rig", "slots": ["Rig"], "insulation": 0.0}
	unequipped_rig_sd.loot_affixes = [{"stat": "max_hp", "value": 0.2, "unit": "pct"}]
	unequipped_rig_sd.nested = [_plate([{"stat": "regen", "value": 0.08, "unit": "pct"}])]
	var unequipped_rig_slot := _make_slot(unequipped_rig_sd)
	var unequipped_inventory := Node.new()
	unequipped_inventory.add_child(unequipped_rig_slot)
	var equipped_container := Node.new()
	var unequipped_totals: Dictionary = Appl.totals_from_equipment(equipped_container)
	ck(absf(float(unequipped_totals.get("max_hp", 0.0))) < 0.001, "unequipped rig with plate does not contribute max_hp: " + str(unequipped_totals.get("max_hp", 0.0)))
	ck(absf(float(unequipped_totals.get("regen", 0.0))) < 0.001, "unequipped rig with plate does not contribute regen: " + str(unequipped_totals.get("regen", 0.0)))

	# plate affix counted once
	var once_equipment := Node.new()
	var once_rig := FakeSlotData.new()
	once_rig.itemData = {"type": "Rig", "slots": ["Rig"], "insulation": 0.0}
	once_rig.loot_affixes = []
	once_rig.nested = [_plate([{"stat": "regen", "value": 0.04, "unit": "pct"}])]
	once_equipment.add_child(_make_slot(once_rig))
	var once_totals: Dictionary = Appl.totals_from_equipment(once_equipment)
	ck(absf(float(once_totals.get("regen", 0.0)) - 0.04) < 0.001, "plate affix counted once: " + str(once_totals.get("regen", 0.0)))

	# does not mutate stored plate affixes
	var src_plate := _plate([{"stat": "regen", "value": 0.07, "unit": "pct"}])
	var mutate_rig := FakeSlotData.new()
	mutate_rig.itemData = {"type": "Rig", "slots": ["Rig"], "insulation": 0.0}
	mutate_rig.loot_affixes = []
	mutate_rig.nested = [src_plate]
	var mutate_equipment := Node.new()
	mutate_equipment.add_child(_make_slot(mutate_rig))
	Appl.totals_from_equipment(mutate_equipment)
	var plate_affixes_after: Array = Store.affixes(src_plate)
	ck(plate_affixes_after.size() == 1, "plate affixes still present after totals")
	ck(absf(float(plate_affixes_after[0].get("value", 0.0)) - 0.07) < 0.001, "stored plate affix value unchanged")

	# helper returns inherited affixes from nested armor plates
	var helper_rig := FakeSlotData.new()
	helper_rig.nested = [
		_plate([{"stat": "max_hp", "value": 0.01, "unit": "pct"}]),
		_plate([{"stat": "regen", "value": 0.02, "unit": "pct"}]),
	]
	var inherited: Array = Appl.inherited_plate_affixes(helper_rig)
	ck(inherited.size() == 2, "inherited_plate_affixes returns nested plate affixes")
	var has_max_hp := false
	var has_regen := false
	for a in inherited:
		if a is Dictionary and str(a.get("stat", "")) == "max_hp":
			has_max_hp = true
		if a is Dictionary and str(a.get("stat", "")) == "regen":
			has_regen = true
	ck(has_max_hp and has_regen, "inherited_plate_affixes contains plate stats")

	equipment.free()
	unequipped_inventory.free()
	equipped_container.free()
	once_equipment.free()
	mutate_equipment.free()

	print("")
	if fails > 0:
		print("FAILED: %d" % fails)
		quit(1)
	else:
		print("tests passed")
		quit(0)
