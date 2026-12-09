extends Node

const ConfigScript = preload("res://mods/DeathStash/DeathStashConfig.gd")
const Store = preload("res://mods/DeathStash/DeathStashStore.gd")
const MarkerScript = preload("res://mods/DeathStash/DeathStashMarker.gd")
const UIScript = preload("res://mods/DeathStash/DeathStashUI.gd")

const SAVE_PATH := "user://death_stash.json"
const CRATE_SCENE := "res://Assets/Crate_Military/Crate_Military.tscn"
const META_ID := "death_stash_id"
const LOG := "[DeathStash] "

var _config = ConfigScript.new()
var _marker = null
var _ui = null
var _state: Dictionary = Store.empty_state()
var _spawned: Dictionary = {}
var _hooks_registered := false
var _last_capture_ms := -999999
var _active_stash_id := ""
var _active_container = null
var _active_tab_id := "inventory"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_config.register()
	_load_state()
	_marker = MarkerScript.new()
	_marker.name = "DeathStashMarker"
	if _marker.has_method("setup"):
		_marker.setup(self)
	add_child(_marker)
	_ui = UIScript.new()
	_ui.name = "DeathStashUI"
	add_child(_ui)
	if _ui.has_signal("tab_changed") and not _ui.is_connected("tab_changed", Callable(self, "_on_tab_changed")):
		_ui.connect("tab_changed", Callable(self, "_on_tab_changed"))
	get_tree().node_added.connect(_on_node_added)
	call_deferred("_try_register")
	call_deferred("_refresh_spawns")

func _on_node_added(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var tree := get_tree()
	if tree == null:
		return
	if node == tree.current_scene:
		call_deferred("_refresh_spawns")

func _try_register() -> void:
	if _hooks_registered:
		return
	var lib = _get_modlib()
	if lib == null:
		if Engine.has_signal("frameworks_ready"):
			if not Engine.is_connected("frameworks_ready", Callable(self, "_on_frameworks_ready")):
				Engine.connect("frameworks_ready", Callable(self, "_on_frameworks_ready"))
		return
	_register_hooks(lib)

func _on_frameworks_ready() -> void:
	_try_register()

func _get_modlib():
	if Engine.has_meta("RTVModLib"):
		return Engine.get_meta("RTVModLib")
	return null

func _register_hooks(lib) -> void:
	if _hooks_registered or lib == null:
		return
	if not lib.has_method("hook"):
		push_warning(LOG + "RTVModLib.hook() not found")
		return
	lib.hook("loader-resetcharacter-pre", Callable(self, "_on_reset_pre"), 100)
	lib.hook("lootcontainer-interact-pre", Callable(self, "_on_interact_pre"), 100)
	lib.hook("lootcontainer-storage-post", Callable(self, "_on_storage_post"), 100)
	_hooks_registered = true

func _on_reset_pre() -> void:
	var gd = _resolve_gamedata()
	if gd == null:
		return
	if not _is_real_death(gd):
		return
	var now := Time.get_ticks_msec()
	if now - _last_capture_ms < 1000:
		return
	_last_capture_ms = now
	var iface = _find_interface()
	if iface == null:
		push_warning(LOG + "Interface not found, skipping death capture")
		return
	var map_name := _current_map_name()
	var pos = _player_position()
	if map_name == "" or pos == null:
		push_warning(LOG + "Missing map/position, skipping death capture")
		return
	var inventory := _capture_grid(_node_prop(iface, "inventoryGrid"))
	var equipment := _capture_equipment(_node_prop(iface, "equipment"))
	var furniture := _capture_grid(_node_prop(iface, "catalogGrid"))
	var stash := Store.make_stash(_new_stash_id(), map_name, {
		"x": float(pos.x),
		"y": float(pos.y),
		"z": float(pos.z)
	}, inventory, equipment, furniture)
	if Store.is_empty_stash(stash):
		print(LOG + "Death capture skipped: empty stash")
		return
	_state = Store.add_stash(_state, stash, str(_config.keep_mode))
	_save_state()
	print(LOG + "Captured death stash " + str(stash.get("id", "")) + " on " + map_name + " (" + str(inventory.size()) + "/" + str(equipment.size()) + "/" + str(furniture.size()) + ")")
	call_deferred("_refresh_spawns")

func _on_interact_pre() -> void:
	var lib = _get_modlib()
	if lib == null:
		return
	var container = _obj_get(lib, "_caller", null)
	if container == null or not is_instance_valid(container):
		return
	if not (container is Object) or not container.has_meta(META_ID):
		return
	var stash_id := str(container.get_meta(META_ID))
	if stash_id == "":
		return
	var stash := Store.find_stash(_state, stash_id)
	if stash.is_empty():
		return
	var iface = _find_interface()
	if iface == null:
		return
	_active_stash_id = stash_id
	_active_container = container
	_active_tab_id = "inventory"
	if _ui != null and is_instance_valid(_ui):
		if _ui.has_method("attach"):
			_ui.attach(iface)
		if _ui.has_signal("tab_changed") and not _ui.is_connected("tab_changed", Callable(self, "_on_tab_changed")):
			_ui.connect("tab_changed", Callable(self, "_on_tab_changed"))
	_load_stash_into_container(container, stash, "inventory")
	if _ui != null and is_instance_valid(_ui) and _ui.has_method("open"):
		_ui.open("inventory")
	call_deferred("_apply_active_tab")

func _on_tab_changed(tab_id: String) -> void:
	if not (tab_id in ["inventory", "equipment", "furniture"]):
		return
	if tab_id == _active_tab_id:
		return
	var iface = _find_interface()
	_sync_container_to_active_stash(iface)
	_active_tab_id = tab_id
	_apply_active_tab()

func _apply_active_tab() -> void:
	if _active_stash_id == "" or _active_container == null or not is_instance_valid(_active_container):
		return
	var stash := Store.find_stash(_state, _active_stash_id)
	if stash.is_empty():
		return
	var iface = _find_interface()
	if iface == null:
		return
	# Ensure UI-attached tab is reflected on first deferred apply/open.
	var desired_tab := _active_tab_id
	if _ui != null and is_instance_valid(_ui) and _ui.has_method("active_tab"):
		var ui_tab := str(_ui.active_tab())
		if ui_tab in ["inventory", "equipment", "furniture"]:
			desired_tab = ui_tab
	if desired_tab != _active_tab_id:
		_sync_container_to_active_stash(iface)
		_active_tab_id = desired_tab
		stash = Store.find_stash(_state, _active_stash_id)
		if stash.is_empty():
			return
	_load_stash_into_container(_active_container, stash, _active_tab_id)
	var iface_container = _obj_get(iface, "container", null)
	if iface_container == _active_container:
		if iface.has_method("UpdateContainerGrid"):
			iface.UpdateContainerGrid()
		if iface.has_method("FillContainerGrid"):
			iface.FillContainerGrid()

func _load_stash_into_container(container, stash: Dictionary, tab_id: String) -> void:
	if container == null or not is_instance_valid(container):
		return
	var records = Store._arr(stash, tab_id)
	if not (records is Array):
		records = []
	if _obj_has(container, "loot"):
		var loot = _obj_get(container, "loot", null)
		if typeof(loot) == TYPE_ARRAY:
			container.set("loot", [])
		elif typeof(loot) == TYPE_DICTIONARY:
			container.set("loot", {})
	if _obj_has(container, "storage"):
		container.set("storage", _records_to_slotdata_array(records))
	if _obj_has(container, "storaged"):
		container.set("storaged", true)

func _records_to_slotdata_array(records: Array) -> Array:
	var out: Array = []
	for rec in records:
		if typeof(rec) != TYPE_DICTIONARY:
			continue
		var slot = _record_to_slotdata(rec)
		if slot != null:
			out.append(slot)
	return out

func _record_to_slotdata(record: Dictionary):
	if typeof(record) != TYPE_DICTIONARY:
		return null
	var file := str(record.get("file", ""))
	if file == "":
		return null
	if not ResourceLoader.exists(file):
		return null
	var item_res = load(file)
	if item_res == null:
		return null
	var slot = SlotData.new()
	_set_slot_field(slot, "itemData", item_res)
	_set_slot_field(slot, "amount", int(record.get("amount", 1)))
	_set_slot_field(slot, "condition", float(record.get("condition", 100.0)))
	_set_slot_field(slot, "state", int(record.get("state", 0)))
	_set_slot_field(slot, "chamber", int(record.get("chamber", 0)))
	_set_slot_field(slot, "mode", int(record.get("mode", 0)))
	_set_slot_field(slot, "zoom", float(record.get("zoom", 1.0)))
	_set_slot_field(slot, "casing", bool(record.get("casing", false)))
	_set_slot_field(slot, "position", int(record.get("position", 0)))
	var gp = record.get("grid_position", null)
	if typeof(gp) == TYPE_DICTIONARY:
		_set_slot_field(slot, "gridPosition", Vector2(float(gp.get("x", 0.0)), float(gp.get("y", 0.0))))
	_set_slot_field(slot, "gridRotated", bool(record.get("grid_rotated", false)))
	var nested = record.get("nested", null)
	if typeof(nested) == TYPE_ARRAY:
		_set_slot_field(slot, "nested", _restore_nested(nested))
	var storage = record.get("storage", null)
	if typeof(storage) == TYPE_ARRAY:
		_set_slot_field(slot, "storage", _restore_nested(storage))
	return slot

func _restore_nested(arr: Array) -> Array:
	var out: Array = []
	for entry in arr:
		if typeof(entry) == TYPE_DICTIONARY:
			if entry.has("file"):
				var slot = _record_to_slotdata(entry)
				if slot != null:
					out.append(slot)
				continue
			if entry.has("resource_path"):
				var path := str(entry.get("resource_path", ""))
				if path != "" and ResourceLoader.exists(path):
					var res = load(path)
					if res != null:
						out.append(res)
				continue
			out.append(entry.duplicate(true))
			continue
		out.append(entry)
	return out

func _set_slot_field(slot, field: String, value) -> void:
	if slot == null:
		return
	if _obj_has(slot, field):
		slot.set(field, value)
		return
	for prop in slot.get_property_list():
		if typeof(prop) == TYPE_DICTIONARY and str(prop.get("name", "")) == field:
			slot.set(field, value)
			return

func _sync_container_to_active_stash(iface) -> void:
	if _active_stash_id == "" or _active_container == null or not is_instance_valid(_active_container):
		return
	if iface == null or not is_instance_valid(iface):
		return
	var iface_container = _obj_get(iface, "container", null)
	if iface_container != _active_container:
		return
	var grid = _node_prop(iface, "containerGrid")
	if grid == null or not is_instance_valid(grid):
		return
	var stash := Store.find_stash(_state, _active_stash_id)
	if stash.is_empty():
		return
	var tab_id := _active_tab_id
	if not ["inventory", "equipment", "furniture"].has(tab_id):
		tab_id = "inventory"
	stash[tab_id] = _capture_grid(grid)
	_state = Store.upsert_stash(_state, stash)
	_save_state()

func _on_storage_post(_grid) -> void:
	var lib = _get_modlib()
	var container = _obj_get(lib, "_caller", null) if lib != null else null
	if container == null or not is_instance_valid(container):
		return
	if _active_container == null or container != _active_container:
		return
	var stash_id := ""
	if container is Object and container.has_meta(META_ID):
		stash_id = str(container.get_meta(META_ID))
	if stash_id == "" or stash_id != _active_stash_id:
		return
	var iface = _find_interface()
	_sync_container_to_active_stash(iface)
	_finalize_active_if_empty()

func _finalize_active_if_empty() -> void:
	if _active_stash_id == "":
		return
	var stash := Store.find_stash(_state, _active_stash_id)
	if stash.is_empty():
		_clear_active_state()
		return
	if not Store.is_empty_stash(stash):
		return
	var stash_id := _active_stash_id
	_state = Store.remove_stash(_state, stash_id)
	_save_state()
	var node = _spawned.get(stash_id, null)
	if node != null and is_instance_valid(node):
		node.queue_free()
	_spawned.erase(stash_id)
	_clear_active_state()
	_sync_marker()

func _clear_active_state() -> void:
	_active_stash_id = ""
	_active_container = null
	if _ui != null and is_instance_valid(_ui) and _ui.has_method("close"):
		_ui.close()

func _process(_delta: float) -> void:
	if _active_stash_id == "" or _active_container == null:
		return
	if not is_instance_valid(_active_container):
		_clear_active_state()
		return
	var iface = _find_interface()
	var iface_container = _obj_get(iface, "container", null) if iface != null else null
	if iface == null or iface_container != _active_container:
		_sync_container_to_active_stash(iface)
		_finalize_active_if_empty()
		_clear_active_state()

func _refresh_spawns() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var scene := tree.current_scene
	if scene == null or not is_instance_valid(scene):
		_sync_marker()
		return
	var map_name := _current_map_name()
	var wanted_list := Store.stashes_for_map(_state, map_name)
	var wanted: Dictionary = {}
	for stash in wanted_list:
		if typeof(stash) != TYPE_DICTIONARY:
			continue
		var id := str(stash.get("id", ""))
		if id == "":
			continue
		wanted[id] = stash
		var existing = _spawned.get(id, null)
		if existing != null and is_instance_valid(existing):
			continue
		_spawned.erase(id)
		_spawn_stash(scene, stash)
	var to_remove: Array = []
	for key in _spawned.keys():
		var id := str(key)
		var node = _spawned.get(id, null)
		var stale := not wanted.has(id) or node == null or not is_instance_valid(node)
		if stale:
			to_remove.append(id)
			if node != null and is_instance_valid(node):
				node.queue_free()
	for id in to_remove:
		_spawned.erase(str(id))
	_sync_marker()

func _spawn_stash(scene: Node, stash: Dictionary) -> void:
	var id := str(stash.get("id", ""))
	if id == "" or scene == null or not is_instance_valid(scene):
		return
	if not ResourceLoader.exists(CRATE_SCENE):
		push_warning(LOG + "Crate scene missing: " + CRATE_SCENE)
		return
	var packed = load(CRATE_SCENE)
	if packed == null or not (packed is PackedScene):
		push_warning(LOG + "Failed to load crate scene: " + CRATE_SCENE)
		return
	var node = (packed as PackedScene).instantiate()
	if node == null:
		return
	node.name = "DeathStash_" + id
	node.set_meta(META_ID, id)
	if node is Node3D:
		var pos = stash.get("position", null)
		if typeof(pos) == TYPE_DICTIONARY:
			(node as Node3D).global_position = Vector3(
				float(pos.get("x", 0.0)),
				float(pos.get("y", 0.0)),
				float(pos.get("z", 0.0))
			)
	_prepare_container(node)
	scene.add_child(node)
	_spawned[id] = node

func _prepare_container(node: Node) -> void:
	if node == null:
		return
	if _obj_has(node, "loot"):
		var loot = _obj_get(node, "loot", null)
		if typeof(loot) == TYPE_ARRAY:
			node.set("loot", [])
		elif typeof(loot) == TYPE_DICTIONARY:
			node.set("loot", {})
	if _obj_has(node, "storage"):
		var storage = _obj_get(node, "storage", null)
		if typeof(storage) == TYPE_ARRAY:
			node.set("storage", [])
		elif typeof(storage) == TYPE_DICTIONARY:
			node.set("storage", {})
	if _obj_has(node, "storaged"):
		node.set("storaged", true)
	if _obj_has(node, "locked"):
		node.set("locked", false)

func _sync_marker() -> void:
	if _marker == null or not is_instance_valid(_marker):
		return
	if _marker.has_method("set_enabled"):
		_marker.set_enabled(bool(_config.marker_enabled))
	if _marker.has_method("set_targets"):
		_marker.set_targets(_spawned.duplicate())

func _is_real_death(gd) -> bool:
	if not bool(_obj_get(gd, "isDead", false)):
		return false
	if bool(_obj_get(gd, "permadeath", false)):
		return false
	if bool(_obj_get(gd, "tutorial", false)):
		return false
	return true

func _capture_grid(grid) -> Array:
	var out: Array = []
	if grid == null or not is_instance_valid(grid):
		return out
	for child in grid.get_children():
		if child == null or not is_instance_valid(child):
			continue
		var slot_data = _obj_get(child, "slotData", null)
		if slot_data == null:
			continue
		var record = _slot_to_record(slot_data, true)
		if not record.is_empty():
			out.append(record)
	return out

func _capture_equipment(equipment) -> Array:
	var out: Array = []
	if equipment == null or not is_instance_valid(equipment):
		return out
	for slot in equipment.get_children():
		if slot == null or not is_instance_valid(slot):
			continue
		if slot.get_child_count() < 1:
			continue
		var child = slot.get_child(0)
		if child == null or not is_instance_valid(child):
			continue
		var slot_data = _obj_get(child, "slotData", null)
		if slot_data == null:
			continue
		var record = _slot_to_record(slot_data, false)
		if not record.is_empty():
			out.append(record)
	return out

func _slot_to_record(slot_data, include_grid: bool) -> Dictionary:
	if slot_data == null:
		return {}
	var item_data = _obj_get(slot_data, "itemData", null)
	var file := _resource_file(item_data)
	if file == "":
		file = _resource_file(slot_data)
	if file == "":
		return {}
	var record := {
		"file": file,
		"amount": int(_obj_get(slot_data, "amount", 1)),
		"condition": float(_obj_get(slot_data, "condition", 100.0)),
		"state": int(_obj_get(slot_data, "state", 0)),
		"chamber": int(_obj_get(slot_data, "chamber", 0)),
		"mode": int(_obj_get(slot_data, "mode", 0)),
		"zoom": float(_obj_get(slot_data, "zoom", 1.0)),
		"casing": bool(_obj_get(slot_data, "casing", false)),
		"position": int(_obj_get(slot_data, "position", 0))
	}
	var nested = _obj_get(slot_data, "nested", null)
	if nested is Array:
		record["nested"] = _serialize_nested(nested)
	var storage = _obj_get(slot_data, "storage", null)
	if storage is Array:
		record["storage"] = _serialize_nested(storage)
	if include_grid:
		var gp = _obj_get(slot_data, "gridPosition", Vector2.ZERO)
		if typeof(gp) == TYPE_VECTOR2:
			record["grid_position"] = {"x": float(gp.x), "y": float(gp.y)}
		elif typeof(gp) == TYPE_VECTOR2I:
			record["grid_position"] = {"x": float(gp.x), "y": float(gp.y)}
		record["grid_rotated"] = bool(_obj_get(slot_data, "gridRotated", false))
	return record

func _serialize_nested(arr: Array) -> Array:
	var out: Array = []
	for entry in arr:
		if entry == null:
			continue
		if typeof(entry) == TYPE_OBJECT:
			var item_data = _obj_get(entry, "itemData", null)
			if item_data != null or _has_slot_like_shape(entry):
				var rec = _slot_to_record(entry, true)
				if rec.is_empty():
					rec = _slot_to_record(entry, false)
				if not rec.is_empty():
					out.append(rec)
				continue
			var path := _resource_file(entry)
			if path != "":
				out.append({"resource_path": path})
			continue
		# Keep primitive/structured values defensively.
		out.append(entry)
	return out

func _has_slot_like_shape(obj) -> bool:
	if obj == null or typeof(obj) != TYPE_OBJECT:
		return false
	return _obj_has(obj, "itemData") or _obj_has(obj, "nested") or _obj_has(obj, "storage") or _obj_has(obj, "amount")

func _load_state() -> void:
	_state = Store.empty_state()
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		push_warning(LOG + "Failed to open stash file for reading")
		return
	var text := f.get_as_text()
	f.close()
	_state = Store.parse_state(text)

func _save_state() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		push_warning(LOG + "Failed to open stash file for writing")
		return
	f.store_string(Store.serialize_state(_state))
	f.close()

func _resolve_gamedata():
	var tree := get_tree()
	if tree != null and tree.root != null:
		var cached = tree.root.get_node_or_null("GameData")
		if cached != null:
			return cached
	if ResourceLoader.exists("res://Resources/GameData.tres"):
		var res = load("res://Resources/GameData.tres")
		if res != null:
			return res
	return null

func _find_interface():
	var tree := get_tree()
	if tree == null or tree.root == null:
		return null
	var iface = tree.root.get_node_or_null("Map/Core/UI/Interface")
	if iface != null:
		return iface
	var ui = tree.root.get_node_or_null("Map/Core/UI")
	if ui == null:
		return null
	for child in ui.get_children():
		if child == null:
			continue
		if _obj_get(child, "containerGrid", null) != null and _obj_get(child, "inventoryGrid", null) != null:
			return child
	return null

func _current_map_name() -> String:
	var tree := get_tree()
	if tree == null:
		return ""
	var scene = tree.current_scene
	if scene != null:
		var scene_name := str(scene.name)
		if scene_name != "":
			return scene_name
		var scene_path := str(scene.scene_file_path)
		if scene_path != "":
			return scene_path.get_file().get_basename()
	return ""

func _player_position():
	var tree := get_tree()
	if tree == null or tree.root == null:
		return null
	var controller = tree.root.get_node_or_null("Map/Core/Player/Controller")
	if controller is Node3D:
		return (controller as Node3D).global_position
	var player = tree.root.get_node_or_null("Map/Core/Player")
	if player is Node3D:
		return (player as Node3D).global_position
	return null

func _node_prop(obj, prop_name: String):
	if obj == null:
		return null
	var value = _obj_get(obj, prop_name, null)
	if value != null:
		return value
	if obj is Node and obj.has_node(str(prop_name)):
		return obj.get_node(str(prop_name))
	var cap := prop_name.capitalize().replace(" ", "")
	if obj is Node and obj.has_node(cap):
		return obj.get_node(cap)
	return null

func _resource_file(value) -> String:
	if value == null or typeof(value) != TYPE_OBJECT:
		return ""
	if value is Resource:
		var path := str(value.resource_path)
		if path != "":
			return path
	if _obj_has(value, "file"):
		return str(value.get("file"))
	return ""

func _new_stash_id() -> String:
	return str(Time.get_ticks_msec()) + "_" + str(randi())

func _obj_get(obj, field: String, fallback = null):
	if obj == null:
		return fallback
	if typeof(obj) == TYPE_DICTIONARY:
		return obj.get(field, fallback)
	if typeof(obj) != TYPE_OBJECT:
		return fallback
	if _obj_has(obj, field):
		var value = obj.get(field)
		return fallback if value == null else value
	return fallback

func _obj_has(obj, field: String) -> bool:
	if obj == null or typeof(obj) != TYPE_OBJECT:
		return false
	for prop in obj.get_property_list():
		if typeof(prop) == TYPE_DICTIONARY and str(prop.get("name", "")) == field:
			return true
	return false
