extends SceneTree

const Appl = preload("res://mods/RoadToLoot/RTLStatsApplicator.gd")

class FakePlate extends RefCounted:
	var type: String = "Armor"
	var protection: int = 0

class FakeRigSD extends RefCounted:
	var condition: float = 100.0
	var nested: Array = []

class FakeUnbreakableItem extends Node:
	var slotData = null

class FakeUnbreakableRigSD extends RefCounted:
	var condition: float = 100.0
	var loot_affixes: Array = []
	var nested: Array = []

class FakeIface extends RefCounted:
	var equipmentUI = null

class FakeAppl extends Appl:
	var fake_iface = null
	func _iface() -> Variant:
		return fake_iface

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    " + msg)
	else:
		fails += 1
		print("FAIL  " + msg)

func _plate(prot: int) -> FakePlate:
	var p := FakePlate.new()
	p.protection = prot
	return p

func _init() -> void:
	ck(Appl.wear_should_restore(100.0, 80.0, 1.0, 0.0), "wear 100% restores on drop")
	ck(not Appl.wear_should_restore(100.0, 80.0, 0.0, 0.0), "wear 0% does not restore")
	ck(not Appl.wear_should_restore(100.0, 100.0, 1.0, 0.0), "no drop means no restore")
	ck(not Appl.wear_should_restore(100.0, 80.0, 0.5, 0.5), "roll at threshold does not restore")
	ck(Appl.wear_should_restore(100.0, 80.0, 0.5, 0.49), "roll below threshold restores")

	var rig := FakeRigSD.new()
	rig.condition = 100.0
	var p1 := _plate(20)
	var p2 := _plate(30)
	rig.nested = [p1, p2]
	var d1 = Appl.decisive_plate(rig.nested, rig, 25)
	ck(d1 == p2, "decisive plate is first with protection >= penetration")

	var d2 = Appl.decisive_plate(rig.nested, rig, 10)
	ck(d2 == p1, "decisive plate picks first decisive in order")

	var d3 = Appl.decisive_plate(rig.nested, rig, 40)
	ck(d3 == null, "no decisive plate when penetration too high")

	var rig0 := FakeRigSD.new()
	rig0.condition = 0.0
	rig0.nested = [p1]
	ck(Appl.decisive_plate(rig0.nested, rig0, 10) == null, "no decisive plate when rig condition is 0")

	var worn := FakePlate.new()
	worn.protection = 20
	# Simulate per-source: only decisive plate's wear matters; model by deciding source then applying restore.
	var decisive = Appl.decisive_plate([worn, p2], rig, 10)
	ck(decisive == worn, "first plate decisive")
	ck(Appl.wear_should_restore(100.0, 80.0, 1.0, 0.0), "decisive plate wear 100% can restore")
	ck(not Appl.wear_should_restore(100.0, 80.0, 0.0, 0.0), "non-decisive/zero wear does not restore")

	# --- carrier unbreakable: plate protects rig condition ---
	var appl := Appl.new()
	var eq := Node.new()
	var rig_slot_node := Node.new()
	var rig_item := FakeUnbreakableItem.new()
	var rig_sd := FakeUnbreakableRigSD.new()
	rig_sd.condition = 60.0
	rig_sd.loot_affixes = []
	var ub_plate := FakePlate.new()
	ub_plate.protection = 20
	ub_plate.set_meta("rtl_loot_affixes", [{"stat": "unbreakable", "value": 1.0, "unit": "flag"}])
	rig_sd.nested = [ub_plate]
	rig_item.slotData = rig_sd
	rig_slot_node.add_child(rig_item)
	eq.add_child(rig_slot_node)
	ck(Appl.has_unbreakable(eq), "carrier plate unbreakable detected in equipment")
	appl.freeze_equipment(eq)
	ck(absf(float(rig_sd.condition) - 60.0) < 0.001, "carrier unbreakable captures rig condition")
	rig_sd.condition = 20.0
	appl.freeze_equipment(eq)
	ck(absf(float(rig_sd.condition) - 60.0) < 0.001, "carrier unbreakable restores rig condition after loss")
	rig_sd.condition = 90.0
	appl.freeze_equipment(eq)
	ck(absf(float(rig_sd.condition) - 90.0) < 0.001, "carrier unbreakable accepts repair upward")
	rig_sd.condition = 50.0
	appl.freeze_equipment(eq)
	ck(absf(float(rig_sd.condition) - 90.0) < 0.001, "carrier unbreakable restores to repaired base")
	ck(not ub_plate.has_meta("rtl_unbreakable_carrier_base"), "carrier base not written to plate affix")
	ck(rig_sd.has_meta("rtl_unbreakable_carrier_base"), "carrier base stored on rig slotData")

	# --- direct rig unbreakable wins ownership, no double-freeze ---
	var eq2 := Node.new()
	var rig_slot_node2 := Node.new()
	var rig_item2 := FakeUnbreakableItem.new()
	var rig_sd2 := FakeUnbreakableRigSD.new()
	rig_sd2.condition = 70.0
	rig_sd2.loot_affixes = [{"stat": "unbreakable", "value": 1.0, "unit": "flag", "base": -1.0}]
	var ub_plate2 := FakePlate.new()
	ub_plate2.protection = 20
	ub_plate2.set_meta("rtl_loot_affixes", [{"stat": "unbreakable", "value": 1.0, "unit": "flag"}])
	rig_sd2.nested = [ub_plate2]
	rig_item2.slotData = rig_sd2
	rig_slot_node2.add_child(rig_item2)
	eq2.add_child(rig_slot_node2)
	appl.freeze_equipment(eq2)
	ck(absf(float(rig_sd2.condition) - 70.0) < 0.001, "direct+plate unbreakable captures once")
	ck(absf(float(rig_sd2.loot_affixes[0].get("base", -1.0)) - 70.0) < 0.001, "direct rig affix owns base")
	ck(not rig_sd2.has_meta("rtl_unbreakable_carrier_base"), "carrier meta cleared when direct owns")
	rig_sd2.condition = 30.0
	appl.freeze_equipment(eq2)
	ck(absf(float(rig_sd2.condition) - 70.0) < 0.001, "direct+plate unbreakable restores stably")
	ck(absf(float(rig_sd2.loot_affixes[0].get("base", -1.0)) - 70.0) < 0.001, "direct base stable with plate present")
	ck(not rig_sd2.has_meta("rtl_unbreakable_carrier_base"), "no carrier meta after direct-owned freeze")

	# --- helmet unbreakable still works on helmet slotData ---
	var eq3 := Node.new()
	var helm_slot_node := Node.new()
	var helm_item := FakeUnbreakableItem.new()
	var helm_sd := FakeUnbreakableRigSD.new()
	helm_sd.condition = 55.0
	helm_sd.loot_affixes = [{"stat": "unbreakable", "value": 1.0, "unit": "flag", "base": -1.0}]
	helm_item.slotData = helm_sd
	helm_slot_node.add_child(helm_item)
	eq3.add_child(helm_slot_node)
	ck(Appl.has_unbreakable(eq3), "helmet direct unbreakable detected")
	appl.freeze_equipment(eq3)
	ck(absf(float(helm_sd.condition) - 55.0) < 0.001, "helmet unbreakable captures condition")
	helm_sd.condition = 10.0
	appl.freeze_equipment(eq3)
	ck(absf(float(helm_sd.condition) - 55.0) < 0.001, "helmet unbreakable restores condition")

	# --- carrier meta cleared when plate unbreakable no longer applies ---
	var appl4 := FakeAppl.new()
	var iface4 := FakeIface.new()
	var eq4 := Node.new()
	iface4.equipmentUI = eq4
	appl4.fake_iface = iface4
	var rig_slot_node4 := Node.new()
	var rig_item4 := FakeUnbreakableItem.new()
	var rig_sd4 := FakeUnbreakableRigSD.new()
	rig_sd4.condition = 64.0
	rig_sd4.loot_affixes = []
	var ub_plate4 := FakePlate.new()
	ub_plate4.protection = 20
	ub_plate4.set_meta("rtl_loot_affixes", [{"stat": "unbreakable", "value": 1.0, "unit": "flag"}])
	rig_sd4.nested = [ub_plate4]
	rig_item4.slotData = rig_sd4
	rig_slot_node4.add_child(rig_item4)
	eq4.add_child(rig_slot_node4)
	appl4.mark_dirty()
	appl4._process(0.0)
	rig_sd4.condition = 30.0
	appl4._process(0.0)
	ck(absf(float(rig_sd4.condition) - 64.0) < 0.001, "carrier protects rig before plate removal")
	ck(rig_sd4.has_meta("rtl_unbreakable_carrier_base"), "carrier base present while plate unbreakable applies")
	ub_plate4.set_meta("rtl_loot_affixes", [])
	appl4.mark_dirty()
	appl4._process(0.0)
	ck(not rig_sd4.has_meta("rtl_unbreakable_carrier_base"), "carrier base cleared when plate unbreakable removed")
	rig_sd4.condition = 30.0
	appl4._process(0.0)
	ck(absf(float(rig_sd4.condition) - 30.0) < 0.001, "rig condition no longer snaps back after carrier removal")

	eq.free()
	eq2.free()
	eq3.free()
	eq4.free()
	appl.free()
	appl4.free()

	print("")
	if fails > 0:
		print("FAILED: %d" % fails)
		quit(1)
	else:
		print("tests passed")
		quit(0)
