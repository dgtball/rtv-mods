extends RefCounted
## Pure craft-pin data model: normalize recipe pins, toggle "set aside" slots,
## and compute progress. No node/game-singleton access.

const SAVE_PATH := "user://MCM/vostok-toolkit/VTKCraftPins.json"

static func recipe_key(recipe) -> String:
	if recipe == null:
		return ""
	var key := str(recipe.get("resource_path"))
	if key == "":
		key = str(recipe.get("name"))
	if key == "":
		key = str(recipe)
	return key

static func _icon_path(value) -> String:
	if value == null:
		return ""
	if value is Object:
		var p := str(value.get("resource_path"))
		return p
	return ""

static func _item_name(item) -> String:
	if item == null:
		return ""
	var n := str(item.get("name"))
	if n == "":
		n = str(item.get("file"))
	return n

static func build_pin(recipe) -> Dictionary:
	var inputs: Array = []
	var raw_inputs = recipe.get("input") if recipe != null else null
	if typeof(raw_inputs) == TYPE_ARRAY:
		for item in raw_inputs:
			inputs.append({
				"name": _item_name(item),
				"item_path": str(item.get("resource_path")) if item != null else "",
				"icon_path": _icon_path(item.get("icon") if item != null else null),
				"need": 1,
				"set_aside": 0,
			})
	var output_name := ""
	var output_icon_path := ""
	var raw_outputs = recipe.get("output") if recipe != null else null
	if typeof(raw_outputs) == TYPE_ARRAY and not raw_outputs.is_empty():
		var out = raw_outputs[0]
		if out != null:
			output_name = _item_name(out)
			output_icon_path = _icon_path(out.get("icon"))
	return {
		"key": recipe_key(recipe),
		"name": str(recipe.get("name")) if recipe != null else "",
		"output_name": output_name,
		"output_icon_path": output_icon_path,
		"inputs": inputs,
	}

static func normalize_pin(raw) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		raw = {}
	var inputs: Array = []
	var raw_inputs = raw.get("inputs", [])
	if typeof(raw_inputs) == TYPE_ARRAY:
		for it in raw_inputs:
			if typeof(it) != TYPE_DICTIONARY:
				continue
			var need := int(it.get("need", 1))
			if need < 1:
				need = 1
			var set_aside := int(it.get("set_aside", 0))
			if set_aside < 0:
				set_aside = 0
			if set_aside > 1:
				set_aside = 1
			inputs.append({
				"name": str(it.get("name", "")),
				"item_path": str(it.get("item_path", "")),
				"icon_path": str(it.get("icon_path", "")),
				"need": need,
				"set_aside": set_aside,
			})
	return {
		"key": str(raw.get("key", "")),
		"name": str(raw.get("name", "")),
		"output_name": str(raw.get("output_name", "")),
		"output_icon_path": str(raw.get("output_icon_path", "")),
		"inputs": inputs,
	}

static func toggle_slot(pin: Dictionary, slot_index: int) -> Dictionary:
	var out: Dictionary = normalize_pin(pin)
	var inputs: Array = out.get("inputs", [])
	if slot_index < 0 or slot_index >= inputs.size():
		return out
	var entry: Dictionary = inputs[slot_index]
	entry["set_aside"] = 0 if int(entry.get("set_aside", 0)) > 0 else 1
	inputs[slot_index] = entry
	out["inputs"] = inputs
	return out

static func progress(pin: Dictionary) -> Vector2i:
	var p: Dictionary = normalize_pin(pin)
	var got := 0
	var need := 0
	for it in p.get("inputs", []):
		if typeof(it) != TYPE_DICTIONARY:
			continue
		var n := int(it.get("need", 1))
		var s := int(it.get("set_aside", 0))
		if s > 0:
			got += 1
		need += n
	return Vector2i(got, need)

static func is_complete(pin: Dictionary) -> bool:
	var p := progress(pin)
	return p.y > 0 and p.x >= p.y

static func pin_input_entries(pin: Dictionary) -> Array:
	var out: Array = []
	var p: Dictionary = normalize_pin(pin)
	for it in p.get("inputs", []):
		if typeof(it) == TYPE_DICTIONARY:
			out.append(it)
	return out


static func empty_state() -> Dictionary:
	return {"version": 1, "recipes": {}}

static func normalize_state(raw) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return empty_state()
	var recipes_raw = raw.get("recipes", {})
	var recipes: Dictionary = {}
	if typeof(recipes_raw) == TYPE_DICTIONARY:
		for k in recipes_raw.keys():
			var pin = normalize_pin(recipes_raw[k])
			var key := str(pin.get("key", ""))
			if key == "":
				key = str(k)
				pin["key"] = key
			if key == "":
				continue
			recipes[key] = pin
	return {"version": 1, "recipes": recipes}

static func upsert_pin(state: Dictionary, pin: Dictionary) -> Dictionary:
	var out: Dictionary = normalize_state(state)
	var p: Dictionary = normalize_pin(pin)
	var key := str(p.get("key", ""))
	if key == "":
		return out
	var recipes: Dictionary = out.get("recipes", {})
	recipes[key] = p
	out["recipes"] = recipes
	return out

static func remove_pin(state: Dictionary, recipe_key: String) -> Dictionary:
	var out: Dictionary = normalize_state(state)
	var recipes: Dictionary = out.get("recipes", {})
	recipes.erase(recipe_key)
	out["recipes"] = recipes
	return out

static func toggle_state_slot(state: Dictionary, recipe_key: String, slot_index: int) -> Dictionary:
	var out: Dictionary = normalize_state(state)
	var recipes: Dictionary = out.get("recipes", {})
	if not recipes.has(recipe_key):
		return out
	var pin: Dictionary = recipes[recipe_key]
	recipes[recipe_key] = toggle_slot(pin, slot_index)
	out["recipes"] = recipes
	return out

static func load_state(path: String = SAVE_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return empty_state()
	var text := FileAccess.get_file_as_string(path)
	if text == "":
		return empty_state()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return empty_state()
	return normalize_state(parsed)

static func _replace_file(tmp: String, path: String) -> bool:
	var abs_tmp := ProjectSettings.globalize_path(tmp)
	var abs_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		var err := DirAccess.remove_absolute(abs_path)
		if err != OK and FileAccess.file_exists(path):
			return false
	var ren := DirAccess.rename_absolute(abs_tmp, abs_path)
	return ren == OK

static func save_state(state: Dictionary, path: String = SAVE_PATH) -> bool:
	var out: Dictionary = normalize_state(state)
	var dir := path.get_base_dir()
	var abs_dir := ProjectSettings.globalize_path(dir)
	if not DirAccess.dir_exists_absolute(abs_dir):
		DirAccess.make_dir_recursive_absolute(abs_dir)
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(out))
	f.close()
	return _replace_file(tmp, path)
