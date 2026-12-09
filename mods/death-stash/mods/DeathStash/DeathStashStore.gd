extends RefCounted

const VERSION := 1
const KEEP_LAST := "keep_last"
const KEEP_ALL := "keep_all"

static func empty_state() -> Dictionary:
	return {"version": VERSION, "stashes": []}

static func make_stash(id: String, map_name: String, position: Dictionary, inventory: Array, equipment: Array, furniture: Array) -> Dictionary:
	return {"id": id, "map": map_name, "position": position, "inventory": inventory, "equipment": equipment, "furniture": furniture}

static func is_empty_stash(stash: Dictionary) -> bool:
	return _arr(stash, "inventory").is_empty() and _arr(stash, "equipment").is_empty() and _arr(stash, "furniture").is_empty()

static func add_stash(state: Dictionary, stash: Dictionary, keep_mode: String) -> Dictionary:
	var out := normalize_state(state)
	var stashes: Array = out["stashes"]
	if keep_mode != KEEP_ALL:
		stashes.clear()
	stashes.append(stash)
	out["stashes"] = stashes
	return out

static func remove_stash(state: Dictionary, stash_id: String) -> Dictionary:
	var out := normalize_state(state)
	var kept: Array = []
	for stash in out["stashes"]:
		if typeof(stash) == TYPE_DICTIONARY and str(stash.get("id", "")) == stash_id:
			continue
		if typeof(stash) == TYPE_DICTIONARY:
			kept.append(stash)
	out["stashes"] = kept
	return out

static func stashes_for_map(state: Dictionary, map_name: String) -> Array:
	var out: Array = []
	for stash in normalize_state(state)["stashes"]:
		if typeof(stash) == TYPE_DICTIONARY and str(stash.get("map", "")) == map_name:
			out.append(stash)
	return out

static func find_stash(state: Dictionary, stash_id: String) -> Dictionary:
	for stash in normalize_state(state)["stashes"]:
		if typeof(stash) == TYPE_DICTIONARY and str(stash.get("id", "")) == stash_id:
			return stash
	return {}

static func upsert_stash(state: Dictionary, stash: Dictionary) -> Dictionary:
	var out := normalize_state(state)
	var id := str(stash.get("id", ""))
	var replaced := false
	var next: Array = []
	for existing in out["stashes"]:
		if typeof(existing) == TYPE_DICTIONARY and str(existing.get("id", "")) == id and id != "":
			next.append(stash)
			replaced = true
		elif typeof(existing) == TYPE_DICTIONARY:
			next.append(existing)
	if not replaced:
		next.append(stash)
	out["stashes"] = next
	return out

static func serialize_state(state: Dictionary) -> String:
	return JSON.stringify(normalize_state(state))

static func parse_state(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK:
		return empty_state()
	var parsed = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		return empty_state()
	return normalize_state(parsed)

static func normalize_state(state) -> Dictionary:
	var out := empty_state()
	if typeof(state) != TYPE_DICTIONARY:
		return out
	out["version"] = int(state.get("version", VERSION))
	var raw = state.get("stashes", [])
	if typeof(raw) == TYPE_ARRAY:
		var cleaned: Array = []
		for stash in raw:
			if typeof(stash) == TYPE_DICTIONARY:
				cleaned.append(stash)
		out["stashes"] = cleaned
	return out

static func _arr(d: Dictionary, key: String) -> Array:
	var v = d.get(key, [])
	return v if typeof(v) == TYPE_ARRAY else []
