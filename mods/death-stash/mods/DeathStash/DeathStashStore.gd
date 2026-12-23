extends RefCounted

const RecordScript = preload("res://mods/DeathStash/DeathStashRecord.gd")
const StateScript = preload("res://mods/DeathStash/DeathStashState.gd")

const KEEP_LAST := "keep_last"
const KEEP_ALL := "keep_all"

static func empty_state() -> Resource:
	var s = StateScript.new()
	s.stashes = []
	return s

static func make_stash(id: String, map_name: String, position: Vector3, inventory: Array, equipment: Array, furniture: Array, day: int = 0) -> Resource:
	var r = RecordScript.new()
	r.id = id
	r.map_name = map_name
	r.position = position
	r.day = day
	r.inventory = inventory
	r.equipment = equipment
	r.furniture = furniture
	return r

static func is_empty_stash(stash) -> bool:
	if stash == null:
		return true
	return _arr(stash, "inventory").is_empty() and _arr(stash, "equipment").is_empty() and _arr(stash, "furniture").is_empty()

static func add_stash(state, stash, keep_mode: String) -> Resource:
	var out = normalize_state(state)
	var stashes: Array = out.stashes
	var next: Array = []
	if keep_mode == KEEP_ALL:
		for s in stashes:
			if s != null:
				next.append(s)
	next.append(stash)
	out.stashes = next
	return out

static func remove_stash(state, stash_id: String) -> Resource:
	var out = normalize_state(state)
	var next: Array = []
	for stash in out.stashes:
		if stash == null:
			continue
		if str(stash.id) == stash_id:
			continue
		next.append(stash)
	out.stashes = next
	return out

static func stashes_for_map(state, map_name: String) -> Array:
	var out: Array = []
	for stash in normalize_state(state).stashes:
		if stash == null:
			continue
		if str(stash.map_name) == map_name:
			out.append(stash)
	return out

static func find_stash(state, stash_id: String):
	for stash in normalize_state(state).stashes:
		if stash != null and str(stash.id) == stash_id:
			return stash
	return null

static func upsert_stash(state, stash) -> Resource:
	var out = normalize_state(state)
	var id := str(stash.id) if stash != null else ""
	var replaced := false
	var next: Array = []
	for existing in out.stashes:
		if existing == null:
			continue
		if id != "" and str(existing.id) == id:
			next.append(stash)
			replaced = true
		else:
			next.append(existing)
	if not replaced and stash != null:
		next.append(stash)
	out.stashes = next
	return out

static func normalize_state(state) -> Resource:
	if state == null:
		return empty_state()
	if state is Object and state.has_method("get"):
		# Resource
		var stashes = state.get("stashes")
		if typeof(stashes) != TYPE_ARRAY:
			state.set("stashes", [])
		return state
	return empty_state()

static func _arr(obj, key: String) -> Array:
	if obj == null:
		return []
	var v = obj.get(key)
	return v if typeof(v) == TYPE_ARRAY else []
