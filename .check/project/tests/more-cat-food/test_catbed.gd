extends SceneTree

const CatBed = preload("res://mods/MoreCatFood/MoreCatFoodCatBed.gd")
const Rules = preload("res://mods/MoreCatFood/MoreCatFoodRules.gd")

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _init() -> void:
	t_food_path_for_slot()
	t_beer_and_codes()
	t_looked_station_guards()
	print("")
	if fails == 0:
		print("MoreCatFood catbed tests passed")
		quit(0)
	else:
		print("MoreCatFood catbed tests failed: ", fails)
		quit(1)

func t_food_path_for_slot() -> void:
	ck(CatBed.food_path_for_slot(null) == "", "null slot rejected")
	ck(CatBed.food_path_for_slot(Node.new()) == "", "slot without slotData rejected")
	var slot := Node.new()
	var data := RefCounted.new()
	var item := Resource.new()
	item.resource_path = Rules.BEER_PATH
	data.set_script(_pair_script())
	data.itemData = item
	slot.set_script(_slot_script())
	slot.slotData = data
	ck(CatBed.food_path_for_slot(slot) == Rules.BEER_PATH, "beer path accepted")
	item.resource_path = "res://Items/Consumables/Water.tres"
	ck(CatBed.food_path_for_slot(slot) == "", "non-special food rejected")

func t_beer_and_codes() -> void:
	ck(CatBed.is_beer_path(Rules.BEER_PATH), "beer path detected")
	ck(not CatBed.is_beer_path(Rules.FOOD_PATHS[0]), "meatballs not beer")
	ck(CatBed.tray_codes_after_add("") == CatBed.CAN_CODE, "can code added to empty")
	ck(CatBed.tray_codes_after_add("AB") == "ABF", "can code appended")

func t_looked_station_guards() -> void:
	ck(CatBed.looked_tray(null) == null, "null interactor tray")
	ck(CatBed.looked_bed(null) == null, "null interactor bed")

func _slot_script() -> GDScript:
	var s := GDScript.new()
	s.source_code = "extends Node\nvar slotData = null\n"
	s.reload()
	return s

func _pair_script() -> GDScript:
	var s := GDScript.new()
	s.source_code = "extends RefCounted\nvar itemData = null\n"
	s.reload()
	return s
