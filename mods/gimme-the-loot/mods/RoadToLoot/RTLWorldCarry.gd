extends RefCounted

const Store = preload("res://mods/RoadToLoot/RTLStore.gd")
const Sidecar = preload("res://mods/RoadToLoot/RTLSidecar.gd")
const World = preload("res://mods/RoadToLoot/RTLWorld.gd")
const Log = preload("res://mods/RoadToLoot/RTLLog.gd")

var boot = null
var _drop_src = null
var _drop_file := ""
var _drop_ids: Dictionary = {}
var _shelter_ids: Dictionary = {}

func setup(b) -> void:
	boot = b

func _debug():
	return boot._debug if boot != null else null

func _dbg(msg: String) -> void:
	var d = _debug()
	if d != null and d.should_log():
		Log.line(msg)

func _stats_dirty() -> void:
	if boot != null:
		boot._stats_dirty()

func _get_tree():
	return boot.get_tree() if boot != null else null

func on_drop_pre(target) -> void:
	_drop_src = null
	_drop_file = ""
	_drop_ids = {}
	if target == null or not ("slotData" in target) or target.slotData == null:
		return
	var sd = target.slotData
	if not ("itemData" in sd) or sd.itemData == null:
		return
	# Always snapshot: vanilla Drop() mutates the spawned pickup's slotData in
	# place, and that object may be a shared scene template. Post must detach
	# every new drop node from it, even when there is no roll to carry.
	_drop_file = str(sd.itemData.file)
	_drop_ids = _id_set(_map())
	if Store.tier(sd) > 0:
		_drop_src = sd

func on_drop_post(_target) -> void:
	_stats_dirty()
	var file := _drop_file
	var src = _drop_src
	var ids := _drop_ids
	_drop_src = null
	_drop_file = ""
	_drop_ids = {}
	if file == "":
		return
	var map := _map()
	if map == null:
		return
	var carried := 0
	for node in _new_children(map, ids, file):
		if src != null:
			if _carry_roll(src, node):
				carried += 1
		else:
			if _detach_drop(node):
				carried += 1
	if carried > 0:
		_dbg("drop: carried " + str(carried) + " roll(s) onto the ground")

# LoadShelter() is a coroutine: the post hook runs after vanilla finished, so the
# pickups exist. It only receives the shelter's name, so the saved records are
# read back from the same file. SaveShelter() stores the live SlotData and
# ResourceSaver writes metadata, so the roll is in the .tres already -- only the
# new pickup's Update() copy is missing it.
func on_shelter_pre(shelter_name) -> void:
	_shelter_ids = _id_set(_map())
	# Repair the cached save before vanilla LoadShelter() reads it. It walks both
	# container storage (crashes when the container is opened) and loose floor
	# items (crashes in Loader itself). ResourceLoader keeps the object, so the
	# later vanilla load() sees the repaired slots.
	if shelter_name == null:
		Log.warn("shelter-pre: shelter_name is null")
		return
	var key := str(shelter_name)
	if key == "":
		Log.warn("shelter-pre: shelter_name is empty")
		return
	var path := "user://" + key + ".tres"
	Log.line("shelter-pre: name=" + key + " path=" + path)
	if not ResourceLoader.exists(path):
		Log.warn("shelter-pre: missing " + path)
		return
	var shelter = ResourceLoader.load(path)
	if shelter == null:
		Log.warn("shelter-pre: load returned null " + path)
		return
	var changed := Store.repair_shelter_save(shelter)
	if changed > 0:
		Log.warn("shelter-pre: repaired " + str(changed) + " broken slot(s) before load path=" + path)
	else:
		Log.line("shelter-pre: no broken slots path=" + path)

func on_shelter_loaded(shelter_name) -> void:
	_stats_dirty()
	var ids := _shelter_ids
	_shelter_ids = {}
	var map := _map()
	if map == null:
		return
	var saved: Array = _shelter_saved_items(shelter_name)
	if saved.is_empty():
		return
	var carried: int = _carry_pairs(saved, _new_children(map, ids))
	if carried > 0:
		_dbg("shelter: carried " + str(carried) + " roll(s) back onto the ground")


func _map() -> Node:
	var tree = _get_tree()
	if tree == null:
		return null
	var scene = tree.current_scene
	if scene == null:
		return null
	return scene.get_node_or_null("/root/Map")

func _id_set(node) -> Dictionary:
	var out: Dictionary = {}
	if node == null or not node.has_method("get_children"):
		return out
	for c in node.get_children():
		if is_instance_valid(c):
			out[c.get_instance_id()] = true
	return out

# Children that appeared since the snapshot. The file filter narrows a drop: one
# Drop() call can add several pickups (a stackable item is split into boxes) but
# only those of the dropped model may take its roll.
func _new_children(map, before: Dictionary, file_filter: String = "") -> Array:
	var out: Array = []
	if map == null or not map.has_method("get_children"):
		return out
	for c in map.get_children():
		if not is_instance_valid(c):
			continue
		if before.has(c.get_instance_id()):
			continue
		if not ("slotData" in c) or c.slotData == null:
			continue
		if not ("itemData" in c.slotData) or c.slotData.itemData == null:
			continue
		if file_filter != "" and str(c.slotData.itemData.file) != file_filter:
			continue
		out.append(c)
	return out

# Copy the roll onto a SlotData of our own rather than stamping in place: the
# pickup's slotData comes from its scene and is shared by every instance of that
# scene, so stamping it would hand the roll to unrelated pickups. Vanilla does
# the same in LootSimulation.SpawnItems(). Update() keeps the vanilla fields
# vanilla just wrote -- the amount of a split stack, attachments in nested.
func _carry_roll(src, node) -> bool:
	if src == null or node == null:
		return false
	if not ("slotData" in node) or node.slotData == null:
		return false
	if not ("itemData" in node.slotData) or node.slotData.itemData == null:
		return false
	if Store.tier(src) <= 0:
		return false
	var old = node.slotData
	var fresh := SlotData.new()
	fresh.Update(old)
	if not Store.mirror(src, fresh):
		return false
	node.slotData = fresh
	_scrub_template_rtl(old)
	return true

# No roll to carry: vanilla still mutated the scene's slotData in place, so
# detach the pickup onto a private copy and scrub RTL meta from the template.
func _detach_drop(node) -> bool:
	if node == null or not ("slotData" in node) or node.slotData == null:
		return false
	var old = node.slotData
	if not ("itemData" in old) or old.itemData == null:
		return false
	var fresh := SlotData.new()
	fresh.Update(old)
	node.slotData = fresh
	_scrub_template_rtl(old)
	return true

# Clear RTL metadata from the slotData object itself. The itemData may be a
# live reference shared with the dropped/ground item (vanilla Update() copies it
# by reference), so never touch the original itemData. If the template points at
# a rolled itemData, detach it to a clean private copy so sync() cannot re-stamp
# the template from that live itemData on the next read.
static func _looks_like_slot_data(obj) -> bool:
	return obj != null and obj is Object and ("itemData" in obj) and ("condition" in obj or "nested" in obj or "storage" in obj)

static func _scrub_template_rtl(slotData) -> void:
	if slotData == null or not (slotData is Object):
		return
	var itemData = slotData.get("itemData") if "itemData" in slotData else null
	# Corrupted state: itemData points at a SlotData. Recover the inner itemData
	# when possible; never duplicate a SlotData into itemData.
	if _looks_like_slot_data(itemData):
		var uid: String = Sidecar.get_uid(slotData)
		var inner = itemData.get("itemData") if (itemData is Object and ("itemData" in itemData)) else null
		if inner != null and inner is Resource and not _looks_like_slot_data(inner):
			var inner_file = inner.get("file") if ("file" in inner) else "?"
			Log.warn("scrub: recovered SlotData-as-itemData uid=" + uid + " file=" + str(inner_file))
			slotData.itemData = inner
			itemData = inner
		else:
			Log.warn("scrub: dropped unrecoverable SlotData-as-itemData uid=" + uid)
			itemData = null
	if itemData != null and itemData is Resource and itemData.has_method("duplicate") and (itemData.has_meta("rtl_loot_tier") or itemData.has_meta("rtl_loot_affixes")):
		var clean = itemData.duplicate()
		if clean != null and clean is Object:
			if clean.has_meta("rtl_loot_tier"):
				clean.remove_meta("rtl_loot_tier")
			if clean.has_meta("rtl_loot_affixes"):
				clean.remove_meta("rtl_loot_affixes")
			if clean.has_meta("rtl_uid"):
				clean.remove_meta("rtl_uid")
			if clean.has_meta("rtl_plate"):
				clean.remove_meta("rtl_plate")
			if "loot_tier" in clean:
				clean.loot_tier = 0
			if "loot_affixes" in clean:
				clean.loot_affixes = []
			slotData.itemData = clean
	if slotData.has_meta("rtl_loot_tier"):
		slotData.remove_meta("rtl_loot_tier")
	if slotData.has_meta("rtl_loot_affixes"):
		slotData.remove_meta("rtl_loot_affixes")
	if slotData.has_meta("rtl_uid"):
		slotData.remove_meta("rtl_uid")
	if slotData.has_meta("rtl_plate"):
		slotData.remove_meta("rtl_plate")
	if "loot_tier" in slotData:
		slotData.loot_tier = 0
	if "loot_affixes" in slotData:
		slotData.loot_affixes = []

# A node with no usable slotData still takes a slot in the live list, so the
# indexes pair_positions() returns keep pointing at the right node.
func _carry_pairs(saved: Array, nodes: Array) -> int:
	if not (nodes is Array) or nodes.is_empty():
		return 0
	var live: Array = []
	for node in nodes:
		if node == null or not ("slotData" in node) or node.slotData == null:
			live.append({})
			continue
		var sd = node.slotData
		if not ("itemData" in sd) or sd.itemData == null or not ("global_position" in node):
			live.append({})
			continue
		live.append({"file": str(sd.itemData.file), "pos": node.global_position})
	var carried := 0
	for pair in World.pair_positions(saved, live):
		if _carry_roll(saved[int(pair[0])]["slotData"], nodes[int(pair[1])]):
			carried += 1
	return carried

func _shelter_saved_items(shelter_name) -> Array:
	var out: Array = []
	if shelter_name == null:
		return out
	var key := str(shelter_name)
	if key == "":
		return out
	var path := "user://" + key + ".tres"
	if not ResourceLoader.exists(path):
		return out
	var shelter = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if shelter == null or not ("items" in shelter):
		return out
	var items = shelter.items
	if not (items is Array):
		return out
	for entry in items:
		if entry == null or not ("slotData" in entry) or entry.slotData == null:
			continue
		var sd = entry.slotData
		if not ("itemData" in sd) or sd.itemData == null:
			continue
		if Store.tier(sd) <= 0:
			continue
		if not ("position" in entry):
			continue
		var pos = entry.position
		if not (pos is Vector3) or not pos.is_finite():
			continue
		out.append({"file": str(sd.itemData.file), "pos": pos, "slotData": sd})
	return out