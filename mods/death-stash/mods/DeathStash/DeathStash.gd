extends Node

const ConfigScript = preload("res://mods/DeathStash/DeathStashConfig.gd")
const Store = preload("res://mods/DeathStash/DeathStashStore.gd")
const MarkerScript = preload("res://mods/DeathStash/DeathStashMarker.gd")
const UIScript = preload("res://mods/DeathStash/DeathStashUI.gd")

const SAVE_PATH := "user://death_stash_save.tres"
const CRATE_SCENE := "res://Assets/Crate_Wood/Crate_Wood.tscn"
const GRAVE_OBJ := "res://mods/DeathStash/Tombstone.obj"
const GRAVE_TEX := "res://mods/DeathStash/TombstoneStone.webp"
const GRAVE_SCALE := 1.2
const DIAG_RADIUS := 8.0
const DEBUG_NEAR_LOG := false
const META_ID := "death_stash_id"
const LOG := "[DeathStash] "

var _config = ConfigScript.new()
var _marker = null
var _ui = null
var _state: Resource = Store.empty_state()
var _spawned: Dictionary = {}
var _hooks_registered := false
var _last_capture_ms := -999999
var _tab_loaded := false
var _grid_seen_nonempty := false
var _active_stash_id := ""
var _active_container = null
var _active_tab_id := "inventory"
var _diag_done: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_config.on_changed = Callable(self, "_on_config_changed")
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
	if _ui.has_signal("take_all_pressed") and not _ui.is_connected("take_all_pressed", Callable(self, "_on_take_all_pressed")):
		_ui.connect("take_all_pressed", Callable(self, "_on_take_all_pressed"))
	get_tree().node_added.connect(_on_node_added)
	if get_tree().has_signal("scene_changed"):
		var _sc := Callable(self, "_on_scene_changed")
		if not get_tree().is_connected("scene_changed", _sc):
			get_tree().connect("scene_changed", _sc)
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

func _on_scene_changed(_scene: Node = null) -> void:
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
	lib.hook("lootcontainer-interact-post", Callable(self, "_on_interact_post"), 100)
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
		push_warning(LOG + "Missing map/position, skipping death capture (map=" + map_name + ", pos=" + str(pos) + ")")
		return
	var inventory := _capture_grid(_node_prop(iface, "inventoryGrid"))
	var equipment := _capture_equipment(_node_prop(iface, "equipment"))
	var furniture := _capture_grid(_node_prop(iface, "catalogGrid"))
	var stash = Store.make_stash(_new_stash_id(), map_name, Vector3(float(pos.x), float(pos.y), float(pos.z)), inventory, equipment, furniture, _current_day())
	if Store.is_empty_stash(stash):
		print(LOG + "Death capture skipped: empty stash")
		return
	_state = Store.add_stash(_state, stash, str(_config.keep_mode))
	_save_state()
	print(LOG + "Captured death stash " + str(stash.id) + " on " + map_name + " (" + str(inventory.size()) + "/" + str(equipment.size()) + "/" + str(furniture.size()) + ")")
	if inventory.size() > 0:
		var sd0 = inventory[0]
		var it0 = _obj_get(sd0, "itemData", null)
		var gp0 = _obj_get(sd0, "gridPosition", null)
		print(LOG + "Capture sample inv0 item=" + _resource_file(it0) + " amt=" + str(_obj_get(sd0, "amount", -1)) + " gp=" + str(gp0) + " rot=" + str(_obj_get(sd0, "gridRotated", null)))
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
	var stash = Store.find_stash(_state, stash_id)
	if stash == null or Store.is_empty_stash(stash):
		return
	var iface = _find_interface()
	if iface == null:
		return
	_active_stash_id = stash_id
	_active_container = container
	_active_tab_id = "inventory"
	_tab_loaded = false
	if _ui != null and is_instance_valid(_ui):
		if _ui.has_method("attach"):
			_ui.attach(iface)
		if _ui.has_signal("tab_changed") and not _ui.is_connected("tab_changed", Callable(self, "_on_tab_changed")):
			_ui.connect("tab_changed", Callable(self, "_on_tab_changed"))
		if _ui.has_signal("take_all_pressed") and not _ui.is_connected("take_all_pressed", Callable(self, "_on_take_all_pressed")):
			_ui.connect("take_all_pressed", Callable(self, "_on_take_all_pressed"))
	# Prevent vanilla random loot generation; actual UI fill happens post-interact.
	_prepare_container(container)
	_load_stash_into_container(container, stash, "inventory")

func _on_interact_post() -> void:
	if _active_stash_id == "" or _active_container == null or not is_instance_valid(_active_container):
		return
	var lib = _get_modlib()
	var container = _obj_get(lib, "_caller", null) if lib != null else null
	if container != _active_container:
		return
	call_deferred("_open_active_stash_ui")

func _open_active_stash_ui() -> void:
	if _active_stash_id == "" or _active_container == null or not is_instance_valid(_active_container):
		return
	var iface = _find_interface()
	if iface == null:
		return
	var stash = Store.find_stash(_state, _active_stash_id)
	if stash == null or Store.is_empty_stash(stash):
		print(LOG + "Open UI: stash missing/empty id=" + _active_stash_id)
		return
	var map_name := _current_map_name()
	if str(stash.map_name) == "Map" and map_name != "" and map_name != "Map":
		stash.map_name = map_name
		_state = Store.upsert_stash(_state, stash)
		_save_state()
		print(LOG + "Migrated legacy stash map to " + map_name)
	print(LOG + "Open UI stash=" + str(stash.id) + " tab=" + _active_tab_id + " inv=" + str((stash.inventory as Array).size()) + " eq=" + str((stash.equipment as Array).size()) + " furn=" + str((stash.furniture as Array).size()))
	if _ui != null and is_instance_valid(_ui):
		if _ui.has_method("attach"):
			_ui.attach(iface)
		if _ui.has_method("open"):
			_ui.open(_active_tab_id)
	_resize_container_grid_to_inventory(iface)
	# Do NOT reload/fill again here: pre-interact already set storage/loot and vanilla opened it.
	_tab_loaded = true
	_grid_seen_nonempty = false
	_position_tab_bar(iface)
	call_deferred("_position_tab_bar_deferred")

func _position_tab_bar_deferred() -> void:
	_position_tab_bar(_find_interface())

func _apply_grid_positions_deferred() -> void:
	var iface = _find_interface()
	if iface == null or not is_instance_valid(iface):
		return
	_apply_grid_positions_from_storage(_active_container, _node_prop(iface, "containerGrid"))

func _on_take_all_pressed() -> void:
	if _active_stash_id == "" or _active_container == null or not is_instance_valid(_active_container):
		return
	var iface = _find_interface()
	if iface == null or not is_instance_valid(iface):
		return
	if _obj_get(iface, "container", null) != _active_container:
		return
	var from_grid = _node_prop(iface, "containerGrid")
	if from_grid == null or not is_instance_valid(from_grid):
		return
	var to_grid = null
	if _active_tab_id == "furniture":
		to_grid = _node_prop(iface, "catalogGrid")
	else:
		to_grid = _node_prop(iface, "inventoryGrid")
	if to_grid == null or not is_instance_valid(to_grid):
		return
	var items: Array = []
	for child in from_grid.get_children():
		if child != null and is_instance_valid(child):
			items.append(child)
	var moved_any := false
	for item in items:
		if item == null or not is_instance_valid(item):
			continue
		if item.get_parent() != from_grid:
			continue
		var sd = _obj_get(item, "slotData", null)
		if sd == null:
			continue
		if _active_tab_id == "equipment" and _try_auto_equip(item, from_grid, iface):
			moved_any = true
			continue
		var stacked := false
		if iface.has_method("AutoStack"):
			stacked = bool(iface.call("AutoStack", sd, to_grid))
		if stacked:
			if from_grid.has_method("Pick"):
				from_grid.call("Pick", item)
			elif item.get_parent() == from_grid:
				from_grid.remove_child(item)
			if is_instance_valid(item):
				item.queue_free()
			moved_any = true
			continue
		if iface.has_method("AutoPlace"):
			var ok := bool(iface.call("AutoPlace", item, to_grid, from_grid, false))
			if ok:
				moved_any = true
	if moved_any:
		if iface.has_method("UpdateContainerGrid"):
			iface.UpdateContainerGrid()
		_sync_container_to_active_stash(iface)
		_finalize_active_if_empty()

func _try_auto_equip(item, from_grid, iface) -> bool:
	if item == null or not is_instance_valid(item):
		return false
	if iface == null or not is_instance_valid(iface):
		return false
	var equipment = _node_prop(iface, "equipment")
	if equipment == null or not is_instance_valid(equipment):
		return false
	var sd = _obj_get(item, "slotData", null)
	var item_data = _obj_get(sd, "itemData", null)
	var slots = _obj_get(item_data, "slots", null)
	if not (slots is Array):
		return false
	var target_slot = null
	for slot in equipment.get_children():
		if slot == null or not is_instance_valid(slot):
			continue
		if not (slots as Array).has(slot.name):
			continue
		if slot.get_child_count() == 0:
			target_slot = slot
			break
	if target_slot == null:
		return false
	if from_grid != null and is_instance_valid(from_grid) and from_grid.has_method("Pick"):
		from_grid.call("Pick", item)
	elif item.get_parent() != null:
		item.get_parent().remove_child(item)
	if iface.has_method("Equip"):
		iface.Equip(item, target_slot)
		return true
	return false

func _on_tab_changed(tab_id: String) -> void:
	if not (tab_id in ["inventory", "equipment", "furniture"]):
		return
	if tab_id == _active_tab_id:
		return
	var iface = _find_interface()
	if _tab_loaded:
		_sync_container_to_active_stash(iface)
	_tab_loaded = false
	_grid_seen_nonempty = false
	_active_tab_id = tab_id
	_apply_active_tab()

func _apply_active_tab() -> void:
	if _active_stash_id == "" or _active_container == null or not is_instance_valid(_active_container):
		return
	var stash = Store.find_stash(_state, _active_stash_id)
	if stash == null:
		return
	var iface = _find_interface()
	if iface == null:
		return
	var desired_tab := _active_tab_id
	if _ui != null and is_instance_valid(_ui) and _ui.has_method("active_tab"):
		var ui_tab := str(_ui.active_tab())
		if ui_tab in ["inventory", "equipment", "furniture"]:
			desired_tab = ui_tab
	if desired_tab != _active_tab_id:
		if _tab_loaded:
			_sync_container_to_active_stash(iface, false)
		_active_tab_id = desired_tab
		stash = Store.find_stash(_state, _active_stash_id)
		if stash == null:
			return
	_resize_container_grid_to_inventory(iface)
	_clear_container_grid_ui(iface)
	_load_stash_into_container(_active_container, stash, _active_tab_id)
	_refresh_container_ui(iface)
	_tab_loaded = true
	_grid_seen_nonempty = false
	_position_tab_bar(iface)

func _is_zero_grid_pos(gp) -> bool:
	if gp == null:
		return true
	if typeof(gp) == TYPE_VECTOR2:
		var v := gp as Vector2
		return int(v.x) == 0 and int(v.y) == 0
	if typeof(gp) == TYPE_VECTOR2I:
		var v := gp as Vector2i
		return int(v.x) == 0 and int(v.y) == 0
	return true

func _looks_like_grid_pos(gp) -> bool:
	if gp == null:
		return false
	var x := 0.0
	var y := 0.0
	if typeof(gp) == TYPE_VECTOR2:
		var v := gp as Vector2
		x = v.x
		y = v.y
	elif typeof(gp) == TYPE_VECTOR2I:
		var v := gp as Vector2i
		x = float(v.x)
		y = float(v.y)
	else:
		return false
	if x < 0.0 or y < 0.0:
		return false
	# Grid cell coords in RTV inventories are small integers (cols/rows). Pixel positions would be much larger.
	if x > 64.0 or y > 64.0:
		return false
	return absf(x - roundf(x)) < 0.01 and absf(y - roundf(y)) < 0.01

func _can_place(occ: Dictionary, x: int, y: int, w: int, h: int, cols: int, rows: int) -> bool:
	if x + w > cols or y + h > rows:
		return false
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			if occ.has(str(xx) + ":" + str(yy)):
				return false
	return true

func _mark_occ(occ: Dictionary, x: int, y: int, w: int, h: int) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			occ[str(xx) + ":" + str(yy)] = true

func _autoplace_slot_array(slot_array: Array, columns: int = 13, rows: int = 8) -> void:
	var occ := {}
	for sd in slot_array:
		if sd == null:
			continue
		var it = _obj_get(sd, "itemData", null)
		var sz = _obj_get(it, "size", Vector2i(1, 1)) if it != null else Vector2i(1, 1)
		var w := 1
		var h := 1
		if typeof(sz) == TYPE_VECTOR2I:
			w = maxi(1, int(sz.x))
			h = maxi(1, int(sz.y))
		elif typeof(sz) == TYPE_VECTOR2:
			w = maxi(1, int(sz.x))
			h = maxi(1, int(sz.y))
		var rot = bool(_obj_get(sd, "gridRotated", false))
		var rw := h if rot else w
		var rh := w if rot else h
		var placed := false
		for y in range(rows):
			for x in range(columns):
				if _can_place(occ, x, y, rw, rh, columns, rows):
					_mark_occ(occ, x, y, rw, rh)
					var gp := Vector2(x, y)
					_set_slot_field(sd, "gridPosition", gp)
					if sd.has_method("GridSave"):
						sd.GridSave(gp, rot)
					placed = true
					break
			if placed:
				break
		if not placed:
			for y in range(rows):
				for x in range(columns):
					var key := str(x) + ":" + str(y)
					if not occ.has(key):
						occ[key] = true
						var gp2 := Vector2(x, y)
						_set_slot_field(sd, "gridPosition", gp2)
						if sd.has_method("GridSave"):
							sd.GridSave(gp2, false)
						placed = true
						break
				if placed:
					break

func _needs_autoplace(slot_array: Array) -> bool:
	var seen := {}
	for sd in slot_array:
		if sd == null:
			continue
		var gp = _obj_get(sd, "gridPosition", null)
		var x := 0
		var y := 0
		if typeof(gp) == TYPE_VECTOR2:
			x = int((gp as Vector2).x)
			y = int((gp as Vector2).y)
		elif typeof(gp) == TYPE_VECTOR2I:
			x = int((gp as Vector2i).x)
			y = int((gp as Vector2i).y)
		var key := str(x) + ":" + str(y)
		if key != "0:0":
			return false
		if seen.has(key):
			return true
		seen[key] = true
	return slot_array.size() > 1

func _stash_tab(stash, tab_id: String) -> Array:
	if stash == null:
		return []
	var v = stash.get(tab_id)
	if typeof(v) == TYPE_ARRAY:
		return v
	return []

func _set_stash_tab(stash, tab_id: String, items: Array) -> void:
	if stash == null:
		return
	if tab_id in ["inventory", "equipment", "furniture"]:
		stash.set(tab_id, items)

func _resize_container_grid_to_inventory(iface) -> void:
	if iface == null or not is_instance_valid(iface):
		return
	var cg = _node_prop(iface, "containerGrid")
	var ig = _node_prop(iface, "inventoryGrid")
	if cg == null or ig == null:
		return
	# Match visible grid layout.
	if "columns" in cg and "columns" in ig:
		var cols = ig.get("columns")
		if cols != null:
			cg.set("columns", cols)
	# Keep container grid columns consistent with inventory grid; don't force a mismatched width.
	if cg is Control and ig is Control:
		var igc := ig as Control
		var cgc := cg as Control
		cgc.custom_minimum_size = igc.custom_minimum_size
		# Keep width, but allow height to grow for inventory-sized grid.
		cgc.size = Vector2(igc.size.x if igc.size.x > 0 else cgc.size.x, igc.size.y if igc.size.y > 0 else cgc.size.y)
	# Match container object grid dimensions if exposed.
	if _active_container != null and is_instance_valid(_active_container):
		for prop in ["gridWidth", "gridHeight", "grid_width", "grid_height", "width", "height", "columns", "rows", "capacity", "max_slots", "size"]:
			if _obj_has(_active_container, prop) and _obj_has(ig, prop):
				_active_container.set(prop, ig.get(prop))
		var inv_cols = ig.get("columns") if _obj_has(ig, "columns") else null
		if inv_cols != null:
			for prop in ["gridWidth", "grid_width", "width", "columns"]:
				if _obj_has(_active_container, prop):
					_active_container.set(prop, inv_cols)
		for prop in ["gridWidth", "grid_width", "width"]:
			if _obj_has(_active_container, prop):
				var cur = int(_active_container.get(prop))
				if cur > 0 and cur < 13:
					_active_container.set(prop, 13)
		for prop in ["gridHeight", "grid_height", "height", "rows"]:
			if _obj_has(_active_container, prop):
				var curh = int(_active_container.get(prop))
				if curh > 0 and curh < 8:
					_active_container.set(prop, 8)
	# Try to match slot count by cloning slot/background children (best-effort).
	_match_grid_slot_count(cg, ig)
	_log_grid_debug(cg, ig)

func _log_grid_debug(cg, ig) -> void:
	if cg == null or ig == null:
		return
	var parts: Array[String] = []
	parts.append("cg_cols=" + str(cg.get("columns") if _obj_has(cg, "columns") else "?"))
	parts.append("ig_cols=" + str(ig.get("columns") if _obj_has(ig, "columns") else "?"))
	parts.append("cg_children=" + str(cg.get_child_count()))
	parts.append("ig_children=" + str(ig.get_child_count()))
	if cg is Control:
		var cgc := cg as Control
		parts.append("cg_size=" + str(cgc.size))
		parts.append("cg_min=" + str(cgc.custom_minimum_size))
	if ig is Control:
		var igc := ig as Control
		parts.append("ig_size=" + str(igc.size))
		parts.append("ig_min=" + str(igc.custom_minimum_size))
	if _active_container != null and is_instance_valid(_active_container):
		for prop in ["gridWidth","gridHeight","grid_width","grid_height","width","height","columns","rows","capacity","max_slots","size"]:
			if _obj_has(_active_container, prop):
				parts.append("container." + prop + "=" + str(_active_container.get(prop)))
	print(LOG + "GridDebug " + " ".join(parts))

func _match_grid_slot_count(cg, ig) -> void:
	if cg == null or ig == null or not is_instance_valid(cg) or not is_instance_valid(ig):
		return
	var cg_children: Array = cg.get_children()
	var ig_children: Array = ig.get_children()
	if ig_children.size() <= cg_children.size():
		return
	# Heuristic: if children look like slots (no slotData) clone them; if they look like items, skip.
	var template: Node = null
	for c in cg_children:
		if c != null and is_instance_valid(c) and _obj_get(c, "slotData", null) == null:
			template = c
			break
	if template == null:
		return
	var need: int = ig_children.size() - cg_children.size()
	for i in range(need):
		var clone = template.duplicate()
		if clone != null:
			cg.add_child(clone)

func _clear_container_grid_items(cg) -> void:
	if cg == null or not is_instance_valid(cg):
		return
	for child in cg.get_children():
		if child == null or not is_instance_valid(child):
			continue
		if _obj_get(child, "slotData", null) != null:
			child.queue_free()

func _clear_container_grid_ui(iface) -> void:
	if iface == null or not is_instance_valid(iface):
		return
	var cg = _node_prop(iface, "containerGrid")
	if cg == null or not is_instance_valid(cg):
		return
	if cg.has_method("ClearGrid"):
		cg.ClearGrid()
	for child in cg.get_children():
		if child == null or not is_instance_valid(child):
			continue
		if _obj_get(child, "slotData", null) != null:
			var parent = child.get_parent()
			if parent != null:
				parent.remove_child(child)
			child.queue_free()

func _copy_array_slotdata(arr: Array, include_grid: bool) -> Array:
	var out: Array = []
	for sd in arr:
		if sd == null:
			continue
		var copy = _copy_slot_data(sd, include_grid)
		if copy != null:
			out.append(copy)
	return out

func _flush_container_to_stash(iface, save_to_disk: bool = true) -> void:
	if not _tab_loaded:
		return
	if _active_stash_id == "" or _active_container == null or not is_instance_valid(_active_container):
		return
	if iface == null or not is_instance_valid(iface):
		return
	if _obj_get(iface, "container", null) != _active_container:
		return
	var grid = _node_prop(iface, "containerGrid")
	if grid == null or not is_instance_valid(grid):
		return
	var stash = Store.find_stash(_state, _active_stash_id)
	if stash == null:
		return
	var tab_id := _active_tab_id
	if not (tab_id in ["inventory", "equipment", "furniture"]):
		tab_id = "inventory"
	# Vanilla-style flush: grid -> container.storage
	if _active_container.has_method("Storage"):
		_active_container.Storage(grid)
	var storage = _obj_get(_active_container, "storage", null)
	var copied: Array = []
	if typeof(storage) == TYPE_ARRAY:
		copied = _copy_array_slotdata(storage, tab_id != "equipment")
	else:
		copied = _capture_grid(grid)
	_set_stash_tab(stash, tab_id, copied)
	_state = Store.upsert_stash(_state, stash)
	if save_to_disk:
		_save_state()

func _apply_grid_positions_from_storage(container, grid) -> void:
	if container == null or not is_instance_valid(container):
		return
	if grid == null or not is_instance_valid(grid):
		return
	var storage = _obj_get(container, "storage", null)
	if typeof(storage) != TYPE_ARRAY:
		return
	var placed := 0
	# Build lookup by identity/name? Easier: match by slotData reference where possible.
	for child in grid.get_children():
		if child == null or not is_instance_valid(child):
			continue
		var sd = _obj_get(child, "slotData", null)
		if sd == null:
			continue
		var gp = _obj_get(sd, "gridPosition", null)
		if typeof(gp) == TYPE_VECTOR2:
			child.set("position", gp)
			placed += 1
		elif typeof(gp) == TYPE_VECTOR2I:
			child.set("position", Vector2(gp.x, gp.y))
			placed += 1
	if placed > 0:
		print(LOG + "Reapplied grid positions for " + str(placed) + " items")

func _refresh_container_ui(iface) -> void:
	if iface == null or not is_instance_valid(iface):
		return
	var has_update: bool = iface.has_method("UpdateContainerGrid")
	var has_fill: bool = iface.has_method("FillContainerGrid")
	print(LOG + "Refresh UI update=" + str(has_update) + " fill=" + str(has_fill))
	if has_update:
		iface.UpdateContainerGrid()
	if has_fill:
		iface.FillContainerGrid()

func _position_tab_bar(iface) -> void:
	if _ui == null or not is_instance_valid(_ui) or not _ui.has_method("set_bar_position"):
		# fallback: try to position the bar node directly
		pass
	if iface == null or not is_instance_valid(iface):
		return
	var bar = _ui.get("_tab_bar") if _ui != null else null
	var take_btn = _ui.get("_take_all_button") if _ui != null else null
	if bar == null or not is_instance_valid(bar) or not (bar is Control):
		return
	var cg = _node_prop(iface, "containerGrid")
	if cg is Control:
		var cgc := cg as Control
		var top_left := cgc.global_position
		var width := cgc.size.x
		if width <= 0:
			width = cgc.get_combined_minimum_size().x
		if width <= 0:
			width = 520.0
		var bar_width := minf(width * 0.55, 360.0)
		var bar_size := Vector2(bar_width, 24.0)
		(bar as Control).size = bar_size
		(bar as Control).global_position = Vector2(top_left.x + width - bar_width, top_left.y - 30.0)
		if take_btn != null and is_instance_valid(take_btn) and take_btn is Control:
			(take_btn as Control).size = Vector2(80, 24)
			(take_btn as Control).global_position = Vector2(top_left.x + width - 80.0, top_left.y - 58.0)
		return
	# Fallback: center-top-ish
	(bar as Control).size = Vector2(360, 24)
	(bar as Control).position = Vector2(860, 120)
	if take_btn != null and is_instance_valid(take_btn) and take_btn is Control:
		(take_btn as Control).size = Vector2(80, 24)
		(take_btn as Control).position = Vector2(1140, 92)

func _is_valid_saved_grid_pos(gp) -> bool:
	# Vanilla grid positions are pixel positions aligned to 64px cells (0,64,128,...).
	if typeof(gp) == TYPE_VECTOR2:
		var v := gp as Vector2
		if v.x < 0.0 or v.y < 0.0:
			return false
		return int(v.x) % 64 == 0 and int(v.y) % 64 == 0 and absf(v.x - roundf(v.x)) < 0.01 and absf(v.y - roundf(v.y)) < 0.01
	if typeof(gp) == TYPE_VECTOR2I:
		var v := gp as Vector2i
		return v.x >= 0 and v.y >= 0 and v.x % 64 == 0 and v.y % 64 == 0
	return false

func _has_valid_grid_positions(slot_array: Array) -> bool:
	if slot_array.is_empty():
		return false
	var seen := {}
	var all_zero := true
	for sd in slot_array:
		if sd == null:
			continue
		var gp = _obj_get(sd, "gridPosition", null)
		if not _is_valid_saved_grid_pos(gp):
			return false
		if not _is_zero_grid_pos(gp):
			all_zero = false
		var key := str(gp)
		if seen.has(key):
			return false
		seen[key] = true
	# Single item at (0,0) is ambiguous; let layout assign a safe position.
	if all_zero:
		return false
	return true

func _slot_item_size_cells(sd) -> Vector2i:
	var it = _obj_get(sd, "itemData", null)
	var sz = _obj_get(it, "size", Vector2i(1, 1)) if it != null else Vector2i(1, 1)
	var w := 1
	var h := 1
	if typeof(sz) == TYPE_VECTOR2I:
		w = maxi(1, int(sz.x))
		h = maxi(1, int(sz.y))
	elif typeof(sz) == TYPE_VECTOR2:
		w = maxi(1, int(sz.x))
		h = maxi(1, int(sz.y))
	var rot = bool(_obj_get(sd, "gridRotated", false))
	return Vector2i(h, w) if rot else Vector2i(w, h)

func _autoplace_pixel_positions(slot_array: Array, columns: int = 8, rows: int = 13) -> void:
	var occ := {}
	var extra_row := rows
	for sd in slot_array:
		if sd == null:
			continue
		var sz := _slot_item_size_cells(sd)
		var w: int = maxi(1, sz.x)
		var h: int = maxi(1, sz.y)
		var placed := false
		var max_rows := maxi(extra_row, rows)
		for y in range(max_rows):
			for x in range(columns):
				if _can_place(occ, x, y, w, h, columns, max_rows):
					_mark_occ(occ, x, y, w, h)
					var gp := Vector2(x * 64, y * 64)
					_set_slot_field(sd, "gridPosition", gp)
					if sd.has_method("GridSave"):
						sd.GridSave(gp, bool(_obj_get(sd, "gridRotated", false)))
					placed = true
					break
			if placed:
				break
		if not placed:
			# Expand virtual rows so we never drop items; visuals may clip but data is preserved.
			var y2 := extra_row
			extra_row += h
			_mark_occ(occ, 0, y2, w, h)
			var gp2 := Vector2(0, y2 * 64)
			_set_slot_field(sd, "gridPosition", gp2)
			if sd.has_method("GridSave"):
				sd.GridSave(gp2, bool(_obj_get(sd, "gridRotated", false)))

func _load_stash_into_container(container, stash, tab_id: String) -> void:
	if container == null or not is_instance_valid(container) or stash == null:
		return
	var records = _stash_tab(stash, tab_id)
	var slot_array: Array = []
	for sd in records:
		if sd == null:
			continue
		var copy = _copy_slot_data(sd, tab_id != "equipment")
		if copy != null:
			slot_array.append(copy)

	var storage = _obj_get(container, "storage", null)
	var loot = _obj_get(container, "loot", null)
	if typeof(storage) == TYPE_ARRAY:
		storage.clear()
	if typeof(loot) == TYPE_ARRAY:
		loot.clear()

	var cols := 8
	var rows := 13
	if container != null and is_instance_valid(container):
		var gs = _obj_get(container, "grid_size", null)
		if typeof(gs) == TYPE_VECTOR2I:
			cols = maxi(1, int((gs as Vector2i).x))
			rows = maxi(1, int((gs as Vector2i).y))
		elif typeof(gs) == TYPE_VECTOR2:
			cols = maxi(1, int((gs as Vector2).x))
			rows = maxi(1, int((gs as Vector2).y))
	var use_storage := _has_valid_grid_positions(slot_array)
	if not use_storage:
		# Assign safe 64px-aligned positions and use storage path (no vanilla Create() drops).
		_autoplace_pixel_positions(slot_array, cols, rows)
		use_storage = true

	if typeof(storage) == TYPE_ARRAY:
		for sd in slot_array:
			storage.append(sd)
	if _obj_has(container, "storaged"):
		container.set("storaged", true)

	var first_item := ""
	var first_gp := ""
	if slot_array.size() > 0:
		var sd0 = slot_array[0]
		var it0 = _obj_get(sd0, "itemData", null)
		first_item = _resource_file(it0)
		first_gp = str(_obj_get(sd0, "gridPosition", null))
	var storage_size := -1
	var loot_size := -1
	if typeof(_obj_get(container, "storage", null)) == TYPE_ARRAY:
		storage_size = (_obj_get(container, "storage", null) as Array).size()
	if typeof(_obj_get(container, "loot", null)) == TYPE_ARRAY:
		loot_size = (_obj_get(container, "loot", null) as Array).size()
	print(LOG + "Load tab=" + tab_id + " records=" + str(records.size()) + " copies=" + str(slot_array.size()) + " use_storage=" + str(use_storage) + " storage_size=" + str(storage_size) + " loot_size=" + str(loot_size) + " first=" + first_item + " gp0=" + first_gp)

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
	var slot_name := str(record.get("slot", ""))
	if slot_name != "":
		_set_slot_field(slot, "slot", slot_name)
		if slot.has_method("SlotSave"):
			slot.SlotSave(slot_name)
	var nested_paths = record.get("nested_paths", null)
	if nested_paths is Array:
		_set_slot_field(slot, "nested", _load_item_data_array(nested_paths))
	else:
		var nested = record.get("nested", null)
		if nested is Array:
			_set_slot_field(slot, "nested", _restore_nested(nested))
	var storage = record.get("storage", null)
	if storage is Array:
		_set_slot_field(slot, "storage", _restore_nested(storage))
	var gp = record.get("grid_position", null)
	if typeof(gp) == TYPE_DICTIONARY:
		var gp_vec := Vector2(float(gp.get("x", 0.0)), float(gp.get("y", 0.0)))
		_set_slot_field(slot, "gridPosition", gp_vec)
		_set_slot_field(slot, "gridRotated", bool(record.get("grid_rotated", false)))
		if slot.has_method("GridSave"):
			slot.GridSave(gp_vec, bool(record.get("grid_rotated", false)))
	elif typeof(gp) == TYPE_ARRAY and (gp as Array).size() >= 2:
		var gp_vec2 := Vector2(float(gp[0]), float(gp[1]))
		_set_slot_field(slot, "gridPosition", gp_vec2)
		_set_slot_field(slot, "gridRotated", bool(record.get("grid_rotated", false)))
		if slot.has_method("GridSave"):
			slot.GridSave(gp_vec2, bool(record.get("grid_rotated", false)))
	return slot

func _record_to_slotdata_for_display(record: Dictionary):
	# Build without preserved grid position so items auto-place into the container grid.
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
	var nested_paths = record.get("nested_paths", null)
	if nested_paths is Array:
		_set_slot_field(slot, "nested", _load_item_data_array(nested_paths))
	else:
		var nested = record.get("nested", null)
		if nested is Array:
			_set_slot_field(slot, "nested", _restore_nested(nested))
	var storage = record.get("storage", null)
	if storage is Array:
		_set_slot_field(slot, "storage", _restore_nested(storage))
	return slot

func _restore_nested(arr: Array) -> Array:
	var out: Array = []
	for entry in arr:
		if entry == null:
			continue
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
		if typeof(entry) == TYPE_STRING:
			var p := str(entry)
			if p != "" and ResourceLoader.exists(p):
				var r = load(p)
				if r != null:
					out.append(r)
			continue
		out.append(entry)
	return out

func _load_item_data_array(saved_paths) -> Array:
	var loaded_items: Array = []
	if not (saved_paths is Array):
		return loaded_items
	for item_path_value in saved_paths:
		var item_path := str(item_path_value)
		if item_path == "":
			continue
		if not ResourceLoader.exists(item_path):
			continue
		var item_resource = load(item_path)
		if item_resource != null:
			loaded_items.append(item_resource)
	return loaded_items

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

func _sync_container_to_active_stash(iface, save_to_disk: bool = true) -> void:
	_flush_container_to_stash(iface, save_to_disk)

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
	if not _tab_loaded:
		return
	if _active_stash_id == "":
		return
	var stash = Store.find_stash(_state, _active_stash_id)
	if stash == null:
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
	_active_tab_id = "inventory"
	_tab_loaded = false
	if _ui != null and is_instance_valid(_ui) and _ui.has_method("close"):
		_ui.close()

func _process(_delta: float) -> void:
	if DEBUG_NEAR_LOG:
		_diag_near_stash()
	if _active_stash_id == "" or _active_container == null:
		return
	if not is_instance_valid(_active_container):
		_clear_active_state()
		return
	var iface = _find_interface()
	var iface_container = _obj_get(iface, "container", null) if iface != null else null
	if iface == null or iface_container != _active_container:
		# UI closed: persist last known state.
		if iface != null and is_instance_valid(iface):
			_sync_container_to_active_stash(iface)
		_finalize_active_if_empty()
		_clear_active_state()
		return
	# Furniture tab is saved from the container grid on close/tab switch like others.

func _diag_near_stash() -> void:
	if _spawned.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cam_pos := cam.global_position
	for key in _spawned.keys():
		var id := str(key)
		if _diag_done.has(id):
			continue
		var node = _spawned.get(id, null)
		if node == null or not is_instance_valid(node) or not (node is Node3D):
			continue
		var dist: float = (node as Node3D).global_position.distance_to(cam_pos)
		if dist > DIAG_RADIUS:
			continue
		_diag_done[id] = true
		_log_stash_state(node, dist)

func _log_stash_state(node: Node, dist: float) -> void:
	var names: Array[String] = []
	for child in node.get_children():
		var tag := str(child.name) + "(" + child.get_class() + ")"
		if child is GeometryInstance3D:
			var gi := child as GeometryInstance3D
			tag += " vis=" + str(gi.visible) + " shadow=" + str(gi.cast_shadow)
		names.append(tag)
	print(LOG + "Near diag dist=" + str(snappedf(dist, 0.01)) + " children: " + ", ".join(names))
	for child in node.get_children():
		if child is MeshInstance3D and str(child.name) == "DeathStashGrave":
			var mi := child as MeshInstance3D
			var mat = mi.material_override
			if mat is StandardMaterial3D:
				var sm := mat as StandardMaterial3D
				print(LOG + "Near diag grave albedo=" + str(sm.albedo_color) + " tex=" + str(sm.albedo_texture) + " no_recv_shadow=" + str(sm.disable_receive_shadows) + " cull=" + str(sm.cull_mode))
			print(LOG + "Near diag grave aabb=" + str(mi.get_aabb()) + " children=" + str(mi.get_child_count()))

func _refresh_spawns() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var scene := tree.current_scene
	if scene == null or not is_instance_valid(scene):
		_sync_marker()
		return
	var map_name := _current_map_name()
	var root_name := _current_scene_root_name()
	var wanted_list := Store.stashes_for_map(_state, map_name)
	# Legacy migration: old builds stored root node name ("Map") for all Map-root scenes.
	if map_name != "Map" and root_name == "Map":
		var skip_legacy := map_name in ["Cabin", "Tent", "Bunker", "Attic", "Garage", "Menu", "Death", "Intro", "Tutorial", "Classroom"]
		if not skip_legacy:
			for s in Store.stashes_for_map(_state, "Map"):
				if s != null:
					wanted_list.append(s)
	var wanted: Dictionary = {}
	var changed := false
	for stash in wanted_list:
		if stash == null:
			continue
		var id := str(stash.id)
		if id == "":
			continue
		if Store.is_empty_stash(stash) and id != _active_stash_id:
			_state = Store.remove_stash(_state, id)
			changed = true
			continue
		wanted[id] = stash
		var existing = _spawned.get(id, null)
		if existing != null and is_instance_valid(existing):
			continue
		_spawned.erase(id)
		_spawn_stash(scene, stash)
	if changed:
		_save_state()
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

func _spawn_stash(scene: Node, stash) -> void:
	var id := str(stash.id)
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
	_prepare_container(node)
	scene.add_child(node)
	if node is Node3D:
		var pos = stash.position
		if typeof(pos) == TYPE_VECTOR3:
			(node as Node3D).global_position = pos
	_apply_headstone_visual(node)
	_spawned[id] = node

func _load_obj_mesh(path: String) -> ArrayMesh:
	if not FileAccess.file_exists(path):
		print(LOG + "OBJ not found: " + path)
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		print(LOG + "OBJ open failed: " + path)
		return null
	var verts: Array[Vector3] = []
	var norms: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_normals := false
	var has_uvs := false
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		var parts := line.split(" ", false)
		if parts.is_empty():
			continue
		var kind := str(parts[0])
		if kind == "v" and parts.size() >= 4:
			verts.append(Vector3(float(parts[1]), float(parts[2]), float(parts[3])))
		elif kind == "vn" and parts.size() >= 4:
			norms.append(Vector3(float(parts[1]), float(parts[2]), float(parts[3])))
		elif kind == "vt" and parts.size() >= 3:
			uvs.append(Vector2(float(parts[1]), 1.0 - float(parts[2])))
		elif kind == "f" and parts.size() >= 4:
			var face: Array = []
			for i in range(1, parts.size()):
				face.append(str(parts[i]))
			# triangulate fan
			for i in range(1, face.size() - 1):
				# Reverse winding: OBJ was exported with inward-facing slab normals,
				# which made the lit StandardMaterial3D render black at gameplay angles.
				var tri := [face[0], face[i + 1], face[i]]
				var v0 := _obj_face_vert(verts, tri[0])
				var v1 := _obj_face_vert(verts, tri[1])
				var v2 := _obj_face_vert(verts, tri[2])
				var fn := (v1 - v0).cross(v2 - v0)
				if fn.length() > 0.00001:
					fn = fn.normalized()
				for token in tri:
					var idxs: PackedStringArray = token.split("/")
					var vi := int(idxs[0]) - 1
					if vi >= 0 and vi < verts.size():
						var p: Vector3 = verts[vi]
						st.set_uv(_grave_project_uv(p, fn))
						st.add_vertex(p)
	f.close()
	# Always regenerate from winding so a mixed/invalid vn in the OBJ cannot
	# make the visible faces shade as black.
	st.generate_normals()
	var mesh := st.commit()
	return mesh

func _obj_face_vert(verts: Array[Vector3], token: String) -> Vector3:
	var idxs: PackedStringArray = token.split("/")
	var vi := int(idxs[0]) - 1
	if vi >= 0 and vi < verts.size():
		return verts[vi]
	return Vector3.ZERO

func _grave_project_uv(p: Vector3, n: Vector3) -> Vector2:
	# Triplanar-ish projection for a small stone prop: pick dominant axis so the
	# noise texture tiles naturally without the model's collapsed palette UVs.
	var an := Vector3(absf(n.x), absf(n.y), absf(n.z))
	var uv := Vector2(p.x, p.y)
	if an.x >= an.y and an.x >= an.z:
		uv = Vector2(p.z, p.y)
	elif an.y >= an.x and an.y >= an.z:
		uv = Vector2(p.x, p.z)
	else:
		uv = Vector2(p.x, p.y)
	return uv * 1.5

func _load_headstone_texture(path: String) -> Texture2D:
	if not FileAccess.file_exists(path):
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	var img := Image.new()
	var err := ERR_CANT_OPEN
	var ext := path.get_extension().to_lower()
	if ext == "webp":
		err = img.load_webp_from_buffer(bytes)
	elif ext == "png":
		err = img.load_png_from_buffer(bytes)
	else:
		err = img.load_jpg_from_buffer(bytes)
	if err != OK:
		print(LOG + "Headstone texture decode failed: " + path + " err=" + str(err))
		return null
	if img.get_width() > 1 and img.get_height() > 1 and not img.has_mipmaps():
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _grave_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	mat.roughness = 0.85
	mat.metallic = 0.0
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	# The grave must never render black from shadow acne; normals are regenerated
	# on load, but keep this as a safety net for small geometry.
	mat.disable_receive_shadows = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var tex := _load_headstone_texture(GRAVE_TEX)
	if tex != null:
		mat.albedo_texture = tex
	else:
		print(LOG + "Grave texture missing: " + GRAVE_TEX)
	return mat

func _apply_headstone_visual(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	# Hide existing visual meshes to make the grave stand out.
	for child in node.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).visible = false

	var mesh := _load_obj_mesh(GRAVE_OBJ)
	if mesh == null:
		print(LOG + "Grave model missing/unloadable: " + GRAVE_OBJ)
		# Restore crate meshes so container stays visible.
		for child in node.get_children():
			if child is MeshInstance3D and str(child.name) != "DeathStashGrave":
				(child as MeshInstance3D).visible = true
		return

	var visual := MeshInstance3D.new()
	visual.name = "DeathStashGrave"
	visual.mesh = mesh
	visual.material_override = _grave_material()
	visual.position = Vector3(0.0, 0.0, 0.0)
	visual.rotation_degrees = Vector3(0.0, 0.0, 0.0)
	visual.scale = Vector3(GRAVE_SCALE, GRAVE_SCALE, GRAVE_SCALE)
	# The crate meshes never cast shadows; the grave follows the same rule.
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.add_child(visual)
	print(LOG + "Grave visual applied")

func _prepare_container(node: Node) -> void:
	if node == null:
		return
	if _obj_has(node, "containerName"):
		node.set("containerName", "Death Stash")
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

func _on_config_changed() -> void:
	_sync_marker()

func _sync_marker() -> void:
	if _marker == null or not is_instance_valid(_marker):
		return
	if _marker.has_method("set_enabled"):
		_marker.set_enabled(bool(_config.marker_enabled))
	if _marker.has_method("set_max_distance"):
		_marker.set_max_distance(float(_config.marker_radius_m))
	if _marker.has_method("set_targets"):
		_marker.set_targets(_marker_targets())

func _marker_targets() -> Dictionary:
	var out: Dictionary = {}
	for key in _spawned.keys():
		var id := str(key)
		var node = _spawned.get(key, null)
		if node == null or not is_instance_valid(node):
			continue
		var stash = Store.find_stash(_state, id)
		var day := 0
		if stash != null:
			day = int(_obj_get(stash, "day", 0))
		out[id] = {"node": node, "day": day}
	return out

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
	var logged := 0
	for child in grid.get_children():
		if child == null or not is_instance_valid(child):
			continue
		var slot_data = _obj_get(child, "slotData", null)
		if slot_data == null:
			continue
		# Prefer live grid position from the item node; fallback to slotData.
		var gp = _obj_get(child, "gridPosition", null)
		var gr = _obj_get(child, "gridRotated", null)
		var node_pos = child.get("position") if (child is Control) else null
		if logged < 5:
			var sd_gp = _obj_get(slot_data, "gridPosition", null)
			print(LOG + "CapGrid node_gp=" + str(gp) + " node_pos=" + str(node_pos) + " sd_gp=" + str(sd_gp) + " node_rot=" + str(gr) + " sd_rot=" + str(_obj_get(slot_data, "gridRotated", null)))
			logged += 1
		var copy = _copy_slot_data(slot_data, true)
		if copy != null:
			if gp == null:
				gp = _obj_get(slot_data, "gridPosition", null)
			# Some RTV grid items expose only Control.position (cell coords) while slotData.gridPosition is (0,0).
			if _is_zero_grid_pos(gp) and _looks_like_grid_pos(node_pos):
				gp = node_pos
			if gr == null:
				gr = _obj_get(slot_data, "gridRotated", false)
			if typeof(gp) == TYPE_VECTOR2:
				_set_slot_field(copy, "gridPosition", gp)
				_set_slot_field(copy, "gridRotated", bool(gr))
				if copy.has_method("GridSave"):
					copy.GridSave(gp, bool(gr))
			elif typeof(gp) == TYPE_VECTOR2I:
				var gpv := Vector2(gp.x, gp.y)
				_set_slot_field(copy, "gridPosition", gpv)
				_set_slot_field(copy, "gridRotated", bool(gr))
				if copy.has_method("GridSave"):
					copy.GridSave(gpv, bool(gr))
			out.append(copy)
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
		var copy = _copy_slot_data(slot_data, false)
		if copy != null:
			out.append(copy)
	return out

func _copy_slot_data(source, include_grid: bool):
	if source == null:
		return null
	var copied = SlotData.new()
	if copied.has_method("Update"):
		copied.Update(source)
	# Fallback/manual fields (safe if Update already handled them).
	_set_slot_field(copied, "itemData", _obj_get(source, "itemData", null))
	_set_slot_field(copied, "amount", int(_obj_get(source, "amount", 1)))
	_set_slot_field(copied, "condition", float(_obj_get(source, "condition", 100.0)))
	_set_slot_field(copied, "state", int(_obj_get(source, "state", 0)))
	_set_slot_field(copied, "chamber", int(_obj_get(source, "chamber", 0)))
	_set_slot_field(copied, "mode", int(_obj_get(source, "mode", 0)))
	_set_slot_field(copied, "zoom", float(_obj_get(source, "zoom", 1.0)))
	_set_slot_field(copied, "casing", bool(_obj_get(source, "casing", false)))
	_set_slot_field(copied, "position", int(_obj_get(source, "position", 0)))
	var slot_name := str(_obj_get(source, "slot", ""))
	if slot_name != "":
		_set_slot_field(copied, "slot", slot_name)
		if copied.has_method("SlotSave"):
			copied.SlotSave(slot_name)
	# Copy nested/storage arrays defensively.
	var nested = _obj_get(source, "nested", null)
	if nested is Array:
		_set_slot_field(copied, "nested", (nested as Array).duplicate(true))
	var storage = _obj_get(source, "storage", null)
	if storage is Array:
		var copied_storage: Array = []
		for entry in storage:
			if entry != null and typeof(entry) == TYPE_OBJECT and _has_slot_like_shape(entry):
				var nested_copy = _copy_slot_data(entry, true)
				if nested_copy != null:
					copied_storage.append(nested_copy)
			else:
				copied_storage.append(entry)
		_set_slot_field(copied, "storage", copied_storage)
	if include_grid:
		var gp = _obj_get(source, "gridPosition", Vector2.ZERO)
		if typeof(gp) == TYPE_VECTOR2:
			_set_slot_field(copied, "gridPosition", gp)
			_set_slot_field(copied, "gridRotated", bool(_obj_get(source, "gridRotated", false)))
			if copied.has_method("GridSave"):
				copied.GridSave(gp, bool(_obj_get(source, "gridRotated", false)))
		elif typeof(gp) == TYPE_VECTOR2I:
			var gpv := Vector2(gp.x, gp.y)
			_set_slot_field(copied, "gridPosition", gpv)
			_set_slot_field(copied, "gridRotated", bool(_obj_get(source, "gridRotated", false)))
			if copied.has_method("GridSave"):
				copied.GridSave(gpv, bool(_obj_get(source, "gridRotated", false)))
	return copied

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
		"position": int(_obj_get(slot_data, "position", 0)),
		"slot": str(_obj_get(slot_data, "slot", ""))
	}
	var nested = _obj_get(slot_data, "nested", null)
	if nested is Array:
		var nested_paths := _item_data_array_to_paths(nested)
		if not nested_paths.is_empty():
			record["nested_paths"] = nested_paths
		# Backward/debug-friendly: keep full nested records too.
		record["nested"] = _serialize_nested(nested)
	var storage = _obj_get(slot_data, "storage", null)
	if storage is Array:
		record["storage"] = _storage_to_save_array(storage)
	if include_grid:
		var gp = _obj_get(slot_data, "gridPosition", Vector2.ZERO)
		if typeof(gp) == TYPE_VECTOR2:
			record["grid_position"] = {"x": float(gp.x), "y": float(gp.y)}
		elif typeof(gp) == TYPE_VECTOR2I:
			record["grid_position"] = {"x": float(gp.x), "y": float(gp.y)}
		record["grid_rotated"] = bool(_obj_get(slot_data, "gridRotated", false))
	return record

func _storage_to_save_array(source_storage: Array) -> Array:
	var saved_items: Array = []
	for slot_data in source_storage:
		if slot_data == null:
			continue
		if typeof(slot_data) == TYPE_OBJECT:
			var item_data = _obj_get(slot_data, "itemData", null)
			if item_data != null or _has_slot_like_shape(slot_data):
				var rec = _slot_to_record(slot_data, true)
				if rec.is_empty():
					rec = _slot_to_record(slot_data, false)
				if not rec.is_empty():
					saved_items.append(rec)
				continue
			var path := _resource_file(slot_data)
			if path != "":
				saved_items.append({"resource_path": path})
			continue
		saved_items.append(slot_data)
	return saved_items

func _serialize_nested(arr: Array) -> Array:
	# Legacy/generic serializer (kept for backward compat when reading old saves).
	return _storage_to_save_array(arr)

func _item_data_array_to_paths(source_items: Array) -> Array:
	var item_paths: Array = []
	for item_data in source_items:
		if item_data == null:
			continue
		if typeof(item_data) != TYPE_OBJECT:
			continue
		# Nested attachments are usually ItemData resources; sometimes SlotData-like.
		var path := ""
		if item_data is Resource:
			path = _resource_file(item_data)
		else:
			var inner = _obj_get(item_data, "itemData", null)
			if inner != null:
				path = _resource_file(inner)
			else:
				path = _resource_file(item_data)
		if path != "":
			item_paths.append(path)
	return item_paths

func _has_slot_like_shape(obj) -> bool:
	if obj == null or typeof(obj) != TYPE_OBJECT:
		return false
	return _obj_has(obj, "itemData") or _obj_has(obj, "nested") or _obj_has(obj, "storage") or _obj_has(obj, "amount")

func _load_state() -> void:
	if not ResourceLoader.exists(SAVE_PATH):
		_state = Store.empty_state()
		return
	var loaded = ResourceLoader.load(SAVE_PATH)
	if loaded != null and loaded is Resource and loaded.get("stashes") != null:
		_state = Store.normalize_state(loaded)
	else:
		_state = Store.empty_state()

func _save_state() -> void:
	if _state == null:
		_state = Store.empty_state()
	var err := ResourceSaver.save((_state as Resource), SAVE_PATH)
	if err != OK:
		push_warning(LOG + "Failed to save " + SAVE_PATH + " err=" + str(err))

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
		var scene_path := str(scene.scene_file_path)
		if scene_path != "":
			var base := scene_path.get_file().get_basename()
			if base != "":
				return base
		var scene_name := str(scene.name)
		if scene_name != "":
			return scene_name
	return ""

func _current_scene_root_name() -> String:
	var tree := get_tree()
	if tree == null:
		return ""
	var scene = tree.current_scene
	if scene != null:
		return str(scene.name)
	return ""

func _current_day() -> int:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return 0
	var sim = tree.root.get_node_or_null("Simulation")
	if sim != null and _obj_has(sim, "day"):
		return maxi(0, int(sim.get("day")))
	var gd = _resolve_gamedata()
	if gd != null and _obj_has(gd, "day"):
		return maxi(0, int(gd.get("day")))
	return 0

func _player_position():
	var tree := get_tree()
	if tree == null or tree.root == null:
		return null
	var paths := [
		"Map/Core/Controller",
		"Map/Core/Player/Controller",
		"Map/Core/Player",
	]
	for p in paths:
		var node = tree.root.get_node_or_null(p)
		if node is Node3D:
			return (node as Node3D).global_position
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
