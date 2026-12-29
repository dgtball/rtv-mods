extends SceneTree

const Rules = preload("res://mods/AnyWeaponSlots/SlotRules.gd")

var fails := 0

class FakeChild:
	extends Node
	var slotData = null

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func gun(cls: String, x: float, y: float) -> Dictionary:
	return {"type": "Weapon", "weaponType": cls, "size": Vector2(x, y)}

func _init() -> void:
	t_is_gun()
	t_is_harmonica()
	t_harmonica_slots()
	t_weapon_class()
	t_allowed_slots()
	t_apply_slots()
	t_patch_items()
	t_should_alias()
	t_should_stamina_alias()
	t_slot_item_data()
	t_fit_scale()
	print("")
	if fails == 0:
		print("AnyWeaponSlots tests passed")
		quit(0)
	else:
		print("AnyWeaponSlots tests failed: ", fails)
		quit(1)

func t_is_gun() -> void:
	ck(Rules.is_gun({"type": "Weapon"}), "weapon type")
	ck(Rules.is_gun({"type": " Weapon "}), "weapon type spaces")
	ck(Rules.is_gun({"type": "weapon"}), "weapon type case")
	ck(not Rules.is_gun({"type": "Knife"}), "knife is not a gun")
	ck(not Rules.is_gun({"type": "Grenade"}), "grenade is not a gun")
	ck(not Rules.is_gun({}), "empty is not a gun")
	ck(not Rules.is_gun(null), "null is not a gun")

func t_weapon_class() -> void:
	ck(Rules.weapon_class({"weaponType": "Pistol", "subtype": "Pistol"}) == "pistol", "pistol from weaponType")
	ck(Rules.weapon_class({"weaponType": " SMG ", "subtype": ""}) == "smg", "smg trims spaces")
	ck(Rules.weapon_class({"weaponType": "", "subtype": "Rifle"}) == "rifle", "empty weaponType falls back to subtype")
	ck(Rules.weapon_class({"weaponType": " Bolt "}) == "bolt", "bolt lowercased")
	ck(Rules.weapon_class({}) == "", "empty class")

func t_allowed_slots() -> void:
	ck(Rules.allowed_slots(gun("Pistol", 2, 2)) == ["Primary", "Secondary", "Knife"], "2x2 pistol: all three")
	ck(Rules.allowed_slots(gun("Pistol", 3, 2)) == ["Primary", "Secondary", "Knife"], "3x2 pistol: all three")
	ck(Rules.allowed_slots(gun("SMG", 3, 2)) == ["Primary", "Secondary", "Knife"], "3x2 smg: all three")
	ck(Rules.allowed_slots(gun("SMG", 4, 2)) == ["Primary", "Secondary", "Knife"], "4x2 smg: all three")
	ck(Rules.allowed_slots({"type": "Weapon", "subtype": "", "weaponType": "SMG", "size": Vector2(4, 2)}) == ["Primary", "Secondary", "Knife"], "MP7 empty subtype still smg")
	ck(Rules.allowed_slots(gun("SMG", 5, 2)) == ["Primary", "Secondary"], "5x2 smg: no knife")
	ck(Rules.allowed_slots(gun("Rifle", 4, 2)) == ["Primary", "Secondary"], "4x2 rifle: no knife")
	ck(Rules.allowed_slots(gun("Rifle", 5, 2)) == ["Primary", "Secondary"], "5x2 rifle")
	ck(Rules.allowed_slots(gun("Rifle", 6, 2)) == ["Primary", "Secondary"], "6x2 rifle")
	ck(Rules.allowed_slots(gun("Shotgun", 6, 2)) == ["Primary", "Secondary"], "6x2 shotgun")
	ck(Rules.allowed_slots(gun("Rifle", 7, 2)) == ["Primary"], "7x2 rifle: primary only")
	ck(Rules.allowed_slots(gun("Bolt", 7, 2)) == ["Primary"], "7x2 bolt: primary only")
	ck(Rules.allowed_slots(gun("Rifle", 8, 2)) == ["Primary"], "8x2 rifle: primary only")
	ck(Rules.allowed_slots(gun("Rifle", 3, 3)) == ["Primary"], "3 rows: primary only")
	ck(Rules.allowed_slots(gun("Unknown", 4, 2)) == ["Primary", "Secondary"], "unknown class: hands only")
	ck(Rules.allowed_slots(gun("Unknown", 7, 2)) == ["Primary"], "unknown class long: primary only")
	ck(Rules.allowed_slots(gun("Pistol", 3, 2), false) == ["Primary", "Secondary", "Knife"], "knife_smgs false keeps pistols")
	ck(Rules.allowed_slots(gun("SMG", 4, 2), false) == ["Primary", "Secondary"], "knife_smgs false drops smgs")
	ck(Rules.allowed_slots({"type": "Knife"}) == null, "knife item untouched")
	ck(Rules.allowed_slots({"type": "Weapon"}) == null, "gun without size untouched")
	ck(Rules.allowed_slots({"type": "Weapon", "size": Vector2(0, 2)}) == null, "zero width untouched")
	ck(Rules.allowed_slots(null) == null, "null untouched")

func t_apply_slots() -> void:
	var rifle := ["Primary"]
	ck(Rules.apply_slots(rifle, ["Primary", "Secondary"]), "adds secondary")
	ck(rifle == ["Primary", "Secondary"], "keeps order")
	ck(not Rules.apply_slots(rifle, ["Primary", "Secondary"]), "second call no-op")
	var pistol := ["Primary", "Secondary"]
	ck(Rules.apply_slots(pistol, ["Primary", "Secondary", "Knife"]), "adds knife")
	ck(pistol == ["Primary", "Secondary", "Knife"], "knife appended last")
	ck(not Rules.apply_slots(null, ["Primary"]), "null slots no-op")
	ck(not Rules.apply_slots("Primary", ["Primary"]), "string slots no-op")
	ck(not Rules.apply_slots(["Primary"], null), "null wanted no-op")
	ck(not Rules.apply_slots(["Primary"], []), "empty wanted no-op")
	var full := ["Primary", "Secondary", "Knife"]
	ck(not Rules.apply_slots(full, ["Primary", "Secondary"]), "never removes")
	ck(full == ["Primary", "Secondary", "Knife"], "full array unchanged")

func t_patch_items() -> void:
	var items: Array = [
		{"type": "Weapon", "weaponType": "Pistol", "size": Vector2(2, 2), "slots": ["Primary", "Secondary"]},
		{"type": "Weapon", "weaponType": "Rifle", "size": Vector2(5, 2), "slots": ["Primary"]},
		{"type": "Weapon", "weaponType": "Rifle", "size": Vector2(7, 2), "slots": ["Primary"]},
		{"type": "Knife", "slots": ["Knife"]},
	]
	ck(Rules.patch_items(items) == 2, "two guns changed")
	ck(items[0]["slots"] == ["Primary", "Secondary", "Knife"], "pistol got knife")
	ck(items[1]["slots"] == ["Primary", "Secondary"], "rifle got secondary")
	ck(items[2]["slots"] == ["Primary"], "long rifle unchanged")
	ck(items[3]["slots"] == ["Knife"], "knife unchanged")
	ck(Rules.patch_items(items) == 0, "repatch is a no-op")
	ck(Rules.patch_items(null) == 0, "null list no-op")

func t_should_alias() -> void:
	var pistol := gun("Pistol", 2, 2)
	ck(Rules.should_alias(true, 1, pistol), "drawn knife slot with pistol aliases")
	ck(Rules.should_alias(true, 1, gun("Rifle", 5, 2)), "drawn knife slot with rifle aliases")
	ck(not Rules.should_alias(false, 1, pistol), "not drawn: no alias")
	ck(not Rules.should_alias(true, 0, pistol), "empty slot: no alias")
	ck(not Rules.should_alias(true, 1, {"type": "Knife"}), "knife item: no alias")
	ck(not Rules.should_alias(true, 1, null), "null item: no alias")

func harmo() -> Dictionary:
	return {"type": "Instrument", "file": "Harmonica", "size": Vector2(2, 1), "slots": ["Primary", "Secondary"]}

func t_is_harmonica() -> void:
	ck(Rules.is_harmonica(harmo()), "harmonica matched")
	ck(Rules.is_harmonica({"type": " instrument ", "file": " Harmonica "}), "harmonica trims case and spaces")
	ck(not Rules.is_harmonica({"type": "Instrument", "file": "Guitar"}), "guitar is not harmonica")
	ck(not Rules.is_harmonica({"type": "Weapon", "file": "Harmonica"}), "weapon named harmonica is not harmonica")
	ck(not Rules.is_harmonica({"type": "Knife", "file": "Harmonica"}), "knife is not harmonica")
	ck(not Rules.is_harmonica({"type": "Instrument"}), "missing file is not harmonica")
	ck(not Rules.is_harmonica({}), "empty dict is not harmonica")
	ck(not Rules.is_harmonica(null), "null is not harmonica")

func t_harmonica_slots() -> void:
	var h := harmo()
	ck(Rules.allowed_slots(h) == ["Knife"], "harmonica allowed slots is knife addition")
	ck(Rules.allowed_slots(h, false) == ["Knife"], "harmonica ignores knife_smgs flag")
	ck(Rules.allowed_slots({"type": "Instrument", "file": "Harmonica"}) == ["Knife"], "harmonica rule does not need size")
	ck(Rules.allowed_slots({"type": "Instrument", "file": "Guitar", "size": Vector2(5, 2)}) == null, "guitar slots untouched")
	var items: Array = [
		harmo(),
		{"type": "Instrument", "file": "Guitar", "size": Vector2(5, 2), "slots": ["Primary", "Secondary"]},
		{"type": "Weapon", "weaponType": "Pistol", "size": Vector2(2, 2), "slots": ["Primary", "Secondary"]},
		{"type": "Knife", "slots": ["Knife"]},
	]
	ck(Rules.patch_items(items) == 2, "patch_items changes harmonica and pistol only")
	ck(items[0]["slots"] == ["Primary", "Secondary", "Knife"], "harmonica keeps primary and secondary and gains knife")
	ck(items[1]["slots"] == ["Primary", "Secondary"], "guitar slots stay the same")
	ck(items[2]["slots"] == ["Primary", "Secondary", "Knife"], "pistol still gains knife")
	ck(items[3]["slots"] == ["Knife"], "knife item unchanged")
	ck(Rules.patch_items(items) == 0, "second patch_items is no-op with harmonica")
	ck(items[0]["slots"] == ["Primary", "Secondary", "Knife"], "no duplicate knife on harmonica")
	var already := {"type": "Instrument", "file": "Harmonica", "slots": ["Knife"]}
	ck(Rules.allowed_slots(already) != null and Rules.apply_slots(already["slots"], Rules.allowed_slots(already)) == false, "harmonica with knife already needs no change")

func t_should_stamina_alias() -> void:
	var p := gun("Pistol", 2, 2)
	ck(Rules.should_stamina_alias(false, false, true, p), "knife drawn pistol aliases primary")
	ck(Rules.should_stamina_alias(false, false, true, {"type": "Weapon"}), "gun without size still aliases for stamina")
	ck(not Rules.should_stamina_alias(false, false, true, harmo()), "harmonica does not alias for stamina")
	ck(not Rules.should_stamina_alias(false, false, true, {"type": "Knife"}), "knife item does not alias for stamina")
	ck(not Rules.should_stamina_alias(false, false, true, {"type": "Grenade"}), "grenade does not alias for stamina")
	ck(not Rules.should_stamina_alias(false, false, false, p), "undrawn knife slot gun does not alias")
	ck(not Rules.should_stamina_alias(true, false, true, p), "existing primary true not aliased")
	ck(not Rules.should_stamina_alias(false, true, true, p), "existing secondary true not aliased")
	ck(not Rules.should_stamina_alias(false, false, true, null), "null item does not alias")

func t_slot_item_data() -> void:
	ck(Rules.slot_item_data(null) == null, "null slot has no item")
	var slot := Node.new()
	ck(Rules.slot_item_data(slot) == null, "empty slot has no item")
	var child := FakeChild.new()
	slot.add_child(child)
	ck(Rules.slot_item_data(slot) == null, "child without slotData")
	child.slotData = {"itemData": {"type": "Weapon"}}
	var item = Rules.slot_item_data(slot)
	ck(item != null and item.get("type") == "Weapon", "reads nested itemData")
	child.slotData = {}
	ck(Rules.slot_item_data(slot) == null, "slotData without itemData")
	slot.free()

func t_fit_scale() -> void:
	var knife := Vector2(128, 64)
	var secondary := Vector2(256, 128)
	var primary := Vector2(384, 128)
	ck(absf(Rules.fit_scale(Vector2(2, 2), knife, 0.5) - 0.25) < 0.0001, "2x2 pistol fits knife height")
	ck(absf(Rules.fit_scale(Vector2(3, 2), knife, 1.0 / 3.0) - 0.25) < 0.0001, "3x2 pistol fits knife height")
	ck(absf(Rules.fit_scale(Vector2(3, 2), knife, (1.0 / 3.0) * 0.7) - 0.175) < 0.0001, "attachment factor preserved")
	ck(Rules.fit_scale(Vector2(6, 2), secondary, 1.0 / 3.0) < 0.0, "6x2 already fits secondary")
	ck(Rules.fit_scale(Vector2(8, 2), primary, 0.375) < 0.0, "8x2 already fits primary")
	ck(Rules.fit_scale(Vector2(4, 2), knife, 0.25) < 0.0, "4x2 already fits knife")
	ck(Rules.fit_scale(Vector2(2, 2), Vector2(128, 128), 0.5) < 0.0, "square slot needs no fit")
	ck(Rules.fit_scale(null, knife, 0.5) < 0.0, "missing size")
	ck(Rules.fit_scale(Vector2(2, 2), null, 0.5) < 0.0, "missing slot")
