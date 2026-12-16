extends SceneTree

const C = preload("res://mods/VTK/VTKCraftNotes.gd")
const N = preload("res://mods/VTK/VTKNotes.gd")

class ToggleRecorder:
	var calls: Array = []
	func on_toggle(recipe_key: String, slot_index: int) -> void:
		calls.append({"key": recipe_key, "slot": slot_index})
	func on_unpin(recipe_key: String) -> void:
		calls.append({"unpin": recipe_key})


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
	t_state_helpers()
	t_save_load_roundtrip()
	t_craft_ui()
	t_note_card_style()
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



func t_state_helpers() -> void:
	var st: Dictionary = C.empty_state()
	ck(int(st.get("version", 0)) == 1, "empty_state version")
	ck(typeof(st.get("recipes", null)) == TYPE_DICTIONARY, "empty_state recipes dict")
	ck((st.get("recipes", {}) as Dictionary).is_empty(), "empty_state recipes empty")

	var pin: Dictionary = C.build_pin(_make_recipe())
	st = C.upsert_pin(st, pin)
	ck((st.get("recipes", {}) as Dictionary).has(pin["key"]), "upsert_pin adds recipe")
	st = C.toggle_state_slot(st, str(pin["key"]), 1)
	var p2: Dictionary = (st.get("recipes", {}) as Dictionary).get(str(pin["key"]), {})
	ck(int(p2["inputs"][1]["set_aside"]) == 1, "toggle_state_slot flips slot")
	st = C.toggle_state_slot(st, "missing", 0)
	ck((st.get("recipes", {}) as Dictionary).has(pin["key"]), "toggle_state_slot unknown key no-op")
	st = C.remove_pin(st, str(pin["key"]))
	ck(not (st.get("recipes", {}) as Dictionary).has(pin["key"]), "remove_pin removes recipe")

	var bad = C.normalize_state("oops")
	ck(typeof(bad) == TYPE_DICTIONARY and typeof(bad.get("recipes", null)) == TYPE_DICTIONARY, "normalize_state handles bad input")

func t_save_load_roundtrip() -> void:
	var path := "user://vtk_test_craft_pins.json"
	var st: Dictionary = C.empty_state()
	var pin: Dictionary = C.build_pin(_make_recipe())
	pin = C.toggle_slot(pin, 0)
	st = C.upsert_pin(st, pin)
	var ok: bool = C.save_state(st, path)
	ck(ok, "save_state returns true")
	var loaded: Dictionary = C.load_state(path)
	ck((loaded.get("recipes", {}) as Dictionary).has(str(pin["key"])), "load_state roundtrip keeps pin")
	var lp: Dictionary = (loaded.get("recipes", {}) as Dictionary).get(str(pin["key"]), {})
	ck(int(lp["inputs"][0]["set_aside"]) == 1, "load_state keeps set_aside")
	var missing: Dictionary = C.load_state("user://vtk_test_missing_craft_pins.json")
	ck(typeof(missing.get("recipes", null)) == TYPE_DICTIONARY and (missing.get("recipes", {}) as Dictionary).is_empty(), "load_state missing returns empty")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))



func t_craft_ui() -> void:
	var pin: Dictionary = C.build_pin(_make_recipe())
	pin = C.toggle_slot(pin, 0)
	var rec := ToggleRecorder.new()
	var progress_node: Control = N.build_craft_progress(pin)
	ck(progress_node is Control, "build_craft_progress returns Control")
	var labels: Array = []
	_collect_labels(progress_node, labels)
	var has_count := false
	var has_pct := false
	for l in labels:
		var t := str((l as Label).text)
		if t.find("1 / 2") != -1:
			has_count = true
		if t == "50%":
			has_pct = true
	ck(has_count, "build_craft_progress shows set aside count")
	ck(has_pct, "build_craft_progress shows percent")

	var row: Control = N.build_craft_row(pin, Callable(rec, "on_toggle"))
	ck(row is HFlowContainer, "build_craft_row returns HFlowContainer")
	ck(row.get_child_count() == 2, "build_craft_row has 2 cells")

	var card: Control = N.build_craft_card(pin, Callable(rec, "on_toggle"), Callable(rec, "on_unpin"))
	ck(card.name == "VTKCraftNote", "build_craft_card named VTKCraftNote")
	ck(str(card.get_meta("vtk_craft_key", "")) == str(pin.get("key")), "build_craft_card stores key meta")
	var unpin = card.find_child("VTKCraftUnpin", true, false)
	ck(unpin != null and unpin is Button, "build_craft_card has unpin button")

	# invoke callbacks directly (headless-safe)
	N._craft_cell_fire(Callable(rec, "on_toggle"), str(pin.get("key")), 1)
	ck(rec.calls.size() == 1 and str(rec.calls[0].get("key", "")) == str(pin.get("key")) and int(rec.calls[0].get("slot", -1)) == 1, "craft cell callback fires")

	progress_node.free()
	row.free()
	card.free()

func t_note_card_style() -> void:
	var pin: Dictionary = C.build_pin(_make_recipe())
	var card: Control = N.build_craft_card(pin, Callable(), Callable())
	ck(card is PanelContainer, "craft note card is a PanelContainer")
	var panel := card as PanelContainer
	ck(panel.has_theme_stylebox_override("panel"), "craft note card has explicit style override")
	var sb = panel.get_theme_stylebox("panel")
	ck(sb is StyleBoxFlat, "craft note card uses flat stylebox")
	if sb is StyleBoxFlat:
		var flat := sb as StyleBoxFlat
		ck(flat.bg_color.a == 0.0, "craft note card has transparent background")
		ck(flat.border_width_left == 1 and flat.border_width_right == 1 and flat.border_width_top == 1 and flat.border_width_bottom == 1, "craft note card has thin border")
		ck(flat.corner_radius_top_left == 0 and flat.corner_radius_top_right == 0 and flat.corner_radius_bottom_left == 0 and flat.corner_radius_bottom_right == 0, "craft note card has square corners")
		ck(int(flat.content_margin_left) == 16 and int(flat.content_margin_right) == 16, "craft note card has 16px side padding")
	panel.free()

	var block_panel := PanelContainer.new()
	var wrap: MarginContainer = N.wrap_note_block(block_panel)
	ck(wrap is MarginContainer, "note block wrapped in MarginContainer")
	ck(int(wrap.get_theme_constant("margin_left")) == 8, "note block left margin is 8")
	ck(int(wrap.get_theme_constant("margin_right")) == 8, "note block right margin is 8")
	ck(wrap.get_child(0) == block_panel, "note block panel stays inside wrapper")
	wrap.free()

func _collect_labels(node: Node, out: Array) -> void:
	if node is Label:
		out.append(node)
	for c in node.get_children():
		_collect_labels(c, out)
