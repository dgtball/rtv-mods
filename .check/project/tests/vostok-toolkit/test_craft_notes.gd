extends SceneTree

const C = preload("res://mods/VTK/VTKCraftNotes.gd")

class FakeItem:
	var name := "Water Bottle"
	var file := "Water_Bottle"
	var resource_path := "res://Items/Consumables/Water_Bottle/Water_Bottle.tres"
	var icon = null
	var defaultAmount := 0

class FakeIcon:
	var resource_path := "res://Items/Consumables/Water_Bottle/Files/Icon_Water_Bottle.png"

class FakeRecipe:
	var name := "Energy Drink"
	var resource_path := "res://Crafting/Consumables/Energy_Drink.tres"
	var input := []
	var output := []

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _init() -> void:
	t_recipe_key()
	t_build_pin()
	t_toggle_slot()
	t_progress()
	t_normalize_pin()
	print("")
	if fails == 0:
		print("Craft notes tests passed")
		quit(0)
	else:
		print("Craft notes tests failed: ", fails)
		quit(1)

func _make_recipe() -> FakeRecipe:
	var r := FakeRecipe.new()
	var a := FakeItem.new()
	var b := FakeItem.new()
	b.name = "Energy Powder"
	b.file = "Energy_Powder"
	b.resource_path = "res://Items/Consumables/Energy_Powder/Energy_Powder.tres"
	var icon := FakeIcon.new()
	b.icon = icon
	r.input = [a, b]
	var out := FakeItem.new()
	out.name = "Energy Drink"
	out.resource_path = "res://Items/Consumables/Energy_Drink/Energy_Drink.tres"
	out.icon = FakeIcon.new()
	out.icon.resource_path = "res://Items/Consumables/Energy_Drink/Files/Icon_Energy_Drink.png"
	r.output = [out]
	return r

func t_recipe_key() -> void:
	var r := _make_recipe()
	ck(C.recipe_key(r) == "res://Crafting/Consumables/Energy_Drink.tres", "recipe_key uses resource_path")
	r.resource_path = ""
	ck(C.recipe_key(r) == "Energy Drink", "recipe_key falls back to name")
	r.name = ""
	ck(C.recipe_key(r) != "", "recipe_key final fallback non-empty")

func t_build_pin() -> void:
	var pin: Dictionary = C.build_pin(_make_recipe())
	ck(str(pin.get("key", "")) == "res://Crafting/Consumables/Energy_Drink.tres", "build_pin key")
	ck(str(pin.get("name", "")) == "Energy Drink", "build_pin name")
	ck(str(pin.get("output_name", "")) == "Energy Drink", "build_pin output_name")
	ck(str(pin.get("output_icon_path", "")) == "res://Items/Consumables/Energy_Drink/Files/Icon_Energy_Drink.png", "build_pin output_icon_path")
	var inputs = pin.get("inputs", [])
	ck(typeof(inputs) == TYPE_ARRAY and inputs.size() == 2, "build_pin has 2 inputs")
	if typeof(inputs) == TYPE_ARRAY and inputs.size() == 2:
		var i0: Dictionary = inputs[0]
		var i1: Dictionary = inputs[1]
		ck(str(i0.get("name", "")) == "Water Bottle", "input 0 name")
		ck(str(i0.get("item_path", "")) == "res://Items/Consumables/Water_Bottle/Water_Bottle.tres", "input 0 item_path")
		ck(int(i0.get("need", 0)) == 1, "input 0 need is 1")
		ck(int(i0.get("set_aside", -1)) == 0, "input 0 starts unset")
		ck(str(i1.get("icon_path", "")) == "res://Items/Consumables/Water_Bottle/Files/Icon_Water_Bottle.png", "input 1 icon_path")
		ck(int(i1.get("set_aside", -1)) == 0, "input 1 starts unset")

func t_toggle_slot() -> void:
	var pin: Dictionary = C.build_pin(_make_recipe())
	var p1: Dictionary = C.toggle_slot(pin, 0)
	var inputs = p1.get("inputs", [])
	ck(int(inputs[0].get("set_aside", 0)) == 1, "toggle_slot sets first slot")
	ck(int(inputs[1].get("set_aside", 0)) == 0, "toggle_slot keeps other slot")
	var p2: Dictionary = C.toggle_slot(p1, 0)
	ck(int(p2["inputs"][0].get("set_aside", 0)) == 0, "toggle_slot flips back")
	var p3: Dictionary = C.toggle_slot(p1, 99)
	ck(int(p3["inputs"][0].get("set_aside", 0)) == 1, "toggle_slot out of range no-op")

func t_progress() -> void:
	var pin: Dictionary = C.build_pin(_make_recipe())
	var p0: Vector2i = C.progress(pin)
	ck(p0 == Vector2i(0, 2), "progress starts 0/2")
	ck(not C.is_complete(pin), "not complete at start")
	pin = C.toggle_slot(pin, 0)
	var p1: Vector2i = C.progress(pin)
	ck(p1 == Vector2i(1, 2), "progress after one toggle")
	pin = C.toggle_slot(pin, 1)
	ck(C.progress(pin) == Vector2i(2, 2), "progress complete")
	ck(C.is_complete(pin), "is_complete true")

func t_normalize_pin() -> void:
	var bad = C.normalize_pin({})
	ck(typeof(bad) == TYPE_DICTIONARY, "normalize_pin returns dict")
	ck(str(bad.get("key", "x")) == "", "normalize_pin empty key")
	ck(typeof(bad.get("inputs", null)) == TYPE_ARRAY, "normalize_pin inputs array")
	var raw := {"key": "k", "name": "N", "output_name": "", "output_icon_path": "", "inputs": [{"name": "A", "need": 3, "set_aside": 9, "icon_path": "", "item_path": ""}]}
	var n = C.normalize_pin(raw)
	ck(int(n["inputs"][0]["need"]) == 3, "normalize_pin keeps need")
	ck(int(n["inputs"][0]["set_aside"]) == 1, "normalize_pin clamps set_aside")
	var bad2 = C.normalize_pin("oops")
	ck(typeof(bad2) == TYPE_DICTIONARY, "normalize_pin handles non-dict")

