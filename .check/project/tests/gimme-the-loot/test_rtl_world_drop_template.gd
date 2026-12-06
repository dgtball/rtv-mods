extends SceneTree

const Store = preload("res://mods/RoadToLoot/RTLStore.gd")
const WorldCarry = preload("res://mods/RoadToLoot/RTLWorldCarry.gd")

class FakeItemData extends Resource:
	var file := "res://Items/Clothing/Pants.tres"
	var type := "Clothing"
	var name := "Pants"
	var slots := ["Legs"]
	var capacity := 3.0
	var insulation := 0.0

class Pickup extends Node:
	var slotData = null

class FakeBoot:
	var _debug = null
	var _tree = null
	func _stats_dirty() -> void:
		pass
	func get_tree():
		return _tree

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func mk_slot(affixed: bool) -> SlotData:
	var id := FakeItemData.new()
	var sd := SlotData.new()
	sd.itemData = id
	if affixed:
		Store.stamp(sd, 2, [{"stat":"capacity","value":8.0,"unit":"kg"}])
	return sd

func mk_pickup(sd) -> Pickup:
	var p := Pickup.new()
	p.slotData = sd
	return p

func _init() -> void:
	await process_frame

	var boot := FakeBoot.new()
	boot._tree = self
	var carry := WorldCarry.new()
	carry.setup(boot)

	var scene := Node.new()
	scene.name = "RootScene"
	root.add_child(scene)
	current_scene = scene
	var map2 := Node.new()
	map2.name = "Map"
	root.add_child(map2)

	# Shared scene template: vanilla Drop() mutates pickup.slotData in place.
	var shared_scene_slot := SlotData.new()
	shared_scene_slot.itemData = FakeItemData.new()

	# 1) Drop boosted item.
	var boosted_inv := mk_slot(true)
	var target1 := Pickup.new()
	target1.slotData = boosted_inv
	carry.on_drop_pre(target1)
	var drop1 := Pickup.new()
	drop1.slotData = shared_scene_slot
	drop1.slotData.Update(boosted_inv)
	map2.add_child(drop1)
	carry.on_drop_post(target1)

	ck(Store.tier(drop1.slotData) == 2, "boosted drop keeps its roll")
	ck(Store.affixes(drop1.slotData).size() == 1, "boosted drop keeps affixes")
	ck(drop1.slotData != shared_scene_slot, "boosted drop detaches from shared template")
	ck(Store.tier(shared_scene_slot) == 0, "template scrubbed after boosted drop")
	ck(Store.affixes(shared_scene_slot).is_empty(), "template affixes scrubbed after boosted drop")

	# Simulate gameplay sync window: some systems read the template.
	Store.tier(shared_scene_slot)
	Store.affixes(shared_scene_slot)

	# 2) Drop plain item using the same polluted template object.
	var plain_inv := mk_slot(false)
	var target2 := Pickup.new()
	target2.slotData = plain_inv
	carry.on_drop_pre(target2)
	var drop2 := Pickup.new()
	drop2.slotData = shared_scene_slot
	drop2.slotData.Update(plain_inv)
	map2.add_child(drop2)
	carry.on_drop_post(target2)

	ck(Store.tier(drop2.slotData) == 0, "plain drop does not inherit boosted affixes")
	ck(Store.affixes(drop2.slotData).is_empty(), "plain drop affixes stay empty")
	ck(drop2.slotData != shared_scene_slot, "plain drop detaches from shared template")
	ck(Store.tier(shared_scene_slot) == 0, "template stays clean after plain drop")
	ck(Store.tier(plain_inv) == 0, "plain source item is not polluted")
	ck(Store.affixes(plain_inv).is_empty(), "plain source item affixes stay empty")
	ck(not plain_inv.itemData.has_meta("rtl_loot_tier"), "plain source itemData not stamped")

	# 3) A third drop of a boosted item still carries its real roll.
	var boosted_inv2 := mk_slot(true)
	var target3 := Pickup.new()
	target3.slotData = boosted_inv2
	carry.on_drop_pre(target3)
	var drop3 := Pickup.new()
	drop3.slotData = shared_scene_slot
	drop3.slotData.Update(boosted_inv2)
	map2.add_child(drop3)
	carry.on_drop_post(target3)

	ck(Store.tier(drop3.slotData) == 2, "later boosted drop still carries roll")
	ck(Store.affixes(drop3.slotData).size() == 1, "later boosted drop still carries affixes")
	ck(Store.tier(drop2.slotData) == 0, "previous plain ground item remains clean")

	print("")
	if fails > 0:
		print("FAILED: %d" % fails)
		quit(1)
	else:
		print("tests passed")
		quit(0)
