extends SceneTree

const Appl = preload("res://mods/RoadToLoot/RTLStatsApplicator.gd")

class FakePlate extends RefCounted:
	var type: String = "Armor"
	var protection: int = 0

class FakeRigSD extends RefCounted:
	var condition: float = 100.0
	var nested: Array = []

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

	print("")
	if fails > 0:
		print("FAILED: %d" % fails)
		quit(1)
	else:
		print("tests passed")
		quit(0)
