extends SceneTree

const Cat = preload("res://mods/RoadToLoot/RTLCategory.gd")

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _init() -> void:
	# оружие
	ck(Cat.of_item({"type": "Weapon", "slots": ["Primary"]}) == Cat.WEAPON, "rifle -> weapon")
	ck(Cat.of_item({"type": "Weapon", "slots": ["Primary", "Secondary"]}) == Cat.WEAPON, "pistol -> weapon")
	ck(Cat.of_item({"type": "Knife", "slots": ["Knife"]}) == Cat.WEAPON, "knife -> weapon")
	# путь ресурса больше ничего не решает: ствол KAR-21 лежит в /Weapons/, но это вложение
	ck(Cat.of_item({"type": "Attachment", "slots": [],
		"resource_path": "res://Items/Weapons/KAR-21/KAR-21_Barrel.tres"}) == Cat.OTHER,
		"weapon path does not make a weapon")
	# одежда
	ck(Cat.of_item({"type": "Clothing", "slots": ["Torso"]}) == Cat.CLOTHING, "clothing torso -> clothing")
	ck(Cat.of_item({"type": "Clothing", "slots": ["Head"]}) == Cat.CLOTHING, "clothing head -> clothing")
	ck(Cat.of_item({"type": "Backpack", "slots": ["Backpack"]}) == Cat.CLOTHING, "backpack -> clothing")
	ck(Cat.of_item({"type": "Rig", "slots": ["Rig"]}) == Cat.CLOTHING, "rig -> clothing")
	ck(Cat.of_item({"type": "Helmet", "slots": ["Helmet"]}) == Cat.CLOTHING, "helmet -> clothing")
	ck(Cat.of_item({"type": "Belt Pouch", "slots": ["Belt"]}) == Cat.CLOTHING, "belt pouch -> clothing")
	# прочее
	ck(Cat.of_item({"type": "Armor", "slots": []}) == Cat.CLOTHING, "armor plate -> clothing")
	ck(Cat.of_item({"type": "Attachment", "slots": []}) == Cat.OTHER, "attachment -> other")
	ck(Cat.of_item({"type": "Grenade", "slots": ["Grenade_1", "Grenade_2"]}) == Cat.OTHER, "grenade -> other")
	# гаджеты: часы/карта — комфорт, фонарь/ПНВ/плеер — батарейка
	ck(Cat.of_item({"type": "Electronics", "slots": ["Time"]}) == Cat.GADGET, "watch -> gadget")
	ck(Cat.of_item({"type": "Misc", "slots": ["Map"]}) == Cat.GADGET, "map -> gadget")
	ck(Cat.of_item({"type": "Electronics", "slots": ["Light"]}) == Cat.GADGET, "flashlight -> gadget")
	ck(Cat.gadget_kind({"slots": ["Light"]}) == "battery", "flashlight kind battery")
	ck(Cat.gadget_kind({"slots": ["NVG"]}) == "battery", "nvg kind battery")
	ck(Cat.gadget_kind({"slots": ["Player"]}) == "battery", "cassette kind battery")
	ck(Cat.gadget_kind({"slots": ["Time"]}) == "comfort", "watch kind comfort")
	ck(Cat.gadget_kind({"slots": ["Map"]}) == "comfort", "map kind comfort")
	ck(Cat.gadget_kind({"slots": ["Primary"]}) == "", "weapon is not a gadget kind")
	ck(Cat.gadget_kind(null) == "", "null is not a gadget kind")
	ck(Cat.of_item({"type": "Fishing", "slots": ["Primary", "Secondary"]}) == Cat.OTHER, "fishing rod -> other")
	ck(Cat.of_item({"type": "Instrument", "slots": ["Primary", "Secondary"]}) == Cat.OTHER, "guitar -> other")
	# грязный вход
	ck(Cat.of_item(null) == Cat.OTHER, "null -> other")
	ck(Cat.of_item({}) == Cat.OTHER, "empty dict -> other")
	ck(Cat.of_item({"type": " Misc", "slots": []}) == Cat.OTHER, "leading space type -> other")
	ck(Cat.of_item({"slots": ["Primary"]}) == Cat.WEAPON, "missing type, weapon slot -> weapon")
	# rollable
	ck(Cat.rollable({"type": "Weapon", "slots": ["Primary"]}), "rifle rollable")
	ck(Cat.rollable({"type": "Knife", "slots": ["Knife"]}), "knife rollable")
	ck(Cat.rollable({"type": "Belt Pouch", "slots": ["Belt"]}), "belt pouch rollable")
	ck(Cat.rollable({"type": "Armor", "slots": []}), "armor plate rollable")
	ck(not Cat.rollable({"type": "Attachment", "slots": []}), "attachment not rollable")
	ck(not Cat.rollable(null), "null not rollable")

	# маска ножа
	ck(not Cat.stat_allowed({"type": "Knife", "slots": ["Knife"]}, "recoil"), "knife: recoil masked")
	ck(not Cat.stat_allowed({"type": "Knife", "slots": ["Knife"]}, "fire_rate"), "knife: fire_rate masked")
	ck(Cat.stat_allowed({"type": "Knife", "slots": ["Knife"]}, "damage"), "knife: damage allowed")
	ck(Cat.stat_allowed({"type": "Knife", "slots": ["Knife"]}, "low_hp_damage"), "knife: low_hp_damage allowed")
	ck(Cat.stat_allowed({"type": "Weapon", "slots": ["Primary"]}, "recoil"), "rifle: recoil allowed")
	ck(Cat.stat_allowed(null, "recoil"), "null item: no mask")

	# огнестрел: категория weapon, но не нож
	ck(Cat.is_firearm({"type": "Weapon", "slots": ["Primary"]}), "rifle is firearm")
	ck(Cat.is_firearm({"type": "Weapon", "slots": ["Secondary"]}), "pistol is firearm")
	ck(not Cat.is_firearm({"type": "Knife", "slots": ["Knife"]}), "knife is not firearm")
	ck(not Cat.is_firearm({"type": "Fishing", "slots": ["Primary", "Secondary"]}), "fishing rod is not firearm")
	ck(not Cat.is_firearm({"type": "Instrument", "slots": ["Primary", "Secondary"]}), "guitar is not firearm")
	ck(not Cat.is_firearm({"type": "Clothing", "slots": ["Torso"]}), "clothing is not firearm")
	ck(not Cat.is_firearm({"type": "Armor", "slots": []}), "armor plate is not firearm")
	ck(not Cat.is_firearm(null), "null is not firearm")
	ck(not Cat.is_firearm({}), "empty dict is not firearm")

	# unbreakable: оружие без ножа, шлем и разгрузка
	ck(Cat.is_durable({"type": "Weapon", "slots": ["Primary"]}), "rifle durable")
	ck(Cat.is_durable({"type": "Helmet", "slots": ["Helmet"]}), "helmet durable")
	ck(Cat.is_durable({"type": "Rig", "slots": ["Rig"]}), "rig durable")
	ck(not Cat.is_durable({"type": "Knife", "slots": ["Knife"]}), "knife not durable")
	ck(not Cat.is_durable({"type": "Armor", "slots": []}), "loose plate not durable")
	ck(not Cat.is_durable({"type": "Clothing", "slots": ["Torso"]}), "jacket not durable")
	ck(not Cat.is_durable({"type": "Electronics", "slots": ["Light"]}), "flashlight not durable")
	ck(not Cat.stat_allowed({"type": "Knife", "slots": ["Knife"]}, "unbreakable"),
		"knife blocks unbreakable")

	ck(Cat.profile_of({"type": "Weapon", "slots": ["Primary"]}) == "weapon_firearm", "rifle profile")
	ck(Cat.profile_of({"type": "Knife", "slots": ["Knife"]}) == "weapon_melee", "knife profile")
	ck(Cat.profile_of({"type": "Rig", "slots": ["Rig"]}) == "rig", "rig profile")
	ck(Cat.profile_of({"type": "Helmet", "slots": ["Head"]}) == "helmet", "helmet profile")
	ck(Cat.profile_of({"type": "Armor", "slots": []}) == "armor_plate", "armor plate profile")
	ck(Cat.profile_of({"type": "Clothing", "slots": ["Torso"]}) == "clothing_body", "torso profile")
	ck(Cat.profile_of({"type": "Backpack", "slots": ["Backpack"]}) == "clothing_body", "backpack profile")
	ck(Cat.profile_of({"type": "Belt Pouch", "slots": ["Belt"]}) == "clothing_body", "belt profile")
	ck(Cat.profile_of({"type": "Headlamp", "slots": ["Light"]}) == "gadget_battery", "light gadget profile")
	ck(Cat.profile_of({"type": "NVG", "slots": ["NVG"]}) == "gadget_battery", "nvg gadget profile")
	ck(Cat.profile_of({"type": "Watch", "slots": ["Time"]}) == "gadget_comfort", "watch gadget profile")
	ck(Cat.profile_of({"type": "Map", "slots": ["Map"]}) == "gadget_comfort", "map gadget profile")
	ck(Cat.profile_of({"type": "Player", "slots": ["Player"]}) == "gadget_player", "player gadget profile")
	ck(Cat.profile_of(null) == "other", "null profile")
	ck(Cat.profile_of({"type": "Fishing", "slots": ["Primary", "Secondary"]}) == "other", "fishing profile")
	ck(Cat.profile_of({"type": "Instrument", "slots": ["Primary", "Secondary"]}) == "other", "instrument profile")
	ck(Cat.category_of_profile("weapon_firearm") == Cat.WEAPON, "weapon_firearm bucket")
	ck(Cat.category_of_profile("weapon_melee") == Cat.WEAPON, "weapon_melee bucket")
	ck(Cat.category_of_profile("rig") == Cat.CLOTHING, "rig bucket")
	ck(Cat.category_of_profile("helmet") == Cat.CLOTHING, "helmet bucket")
	ck(Cat.category_of_profile("armor_plate") == Cat.CLOTHING, "armor plate bucket clothing")
	ck(Cat.category_of_profile("clothing_body") == Cat.CLOTHING, "clothing_body bucket")
	ck(Cat.category_of_profile("gadget_battery") == Cat.GADGET, "gadget_battery bucket")
	ck(Cat.category_of_profile("gadget_comfort") == Cat.GADGET, "gadget_comfort bucket")
	ck(Cat.category_of_profile("gadget_player") == Cat.GADGET, "player gadget bucket")
	ck(Cat.category_of_profile("other") == Cat.OTHER, "other bucket")
	ck(Cat.of_item({"type": "Armor", "slots": []}) == Cat.CLOTHING, "armor plate bucket compat")

	print("")
	if fails > 0:
		print("FAILED: %d" % fails)
		quit(1)
	else:
		print("tests passed")
		quit(0)
