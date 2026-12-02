extends RefCounted

const Log = preload("res://mods/RoadToLoot/RTLLog.gd")
const SidecarIO = preload("res://mods/RoadToLoot/RTLSidecarIO.gd")
const RTLRestore = preload("res://mods/RoadToLoot/RTLRestore.gd")
const Store = preload("res://mods/RoadToLoot/RTLStore.gd")
const Category = preload("res://mods/RoadToLoot/RTLCategory.gd")
const RTLSidecar = preload("res://mods/RoadToLoot/RTLSidecar.gd")

const SIDECAR_PATH := SidecarIO.SIDECAR_PATH
const SIDECAR_VERSION := SidecarIO.SIDECAR_VERSION
const CHARACTER_PATH := "user://Character.tres"

var boot = null
var _io = null
var _restore = null
var _sidecar_deferred := false
var _container_watch := 0
var _pending_container: Dictionary = {} # instance_id -> { "sd": slotData, "uid": String, "file": String, "t": int, "a": Array }


func setup(b) -> void:
	boot = b
	_io = SidecarIO.new()
	_restore = RTLRestore.new()
	_restore.setup(self)

func _debug():
	return boot._debug if boot != null else null

func _dbg(msg: String) -> void:
	var d = _debug()
	if d != null and d.should_log():
		Log.line(msg)

func _display():
	return boot._display if boot != null else null

func _iface():
	return boot._iface() if boot != null else null

func _iface_node():
	return boot._iface_node() if boot != null else null

func _pending_add_container(slotData) -> void:
	if slotData == null:
		return
	if not ("itemData" in slotData) or slotData.itemData == null:
		return
	var t: int = Store.tier(slotData)
	if t <= 0:
		return
	var id: int = slotData.get_instance_id()
	var file := str(slotData.itemData.file)
	if file.is_empty():
		return
	var uid := RTLSidecar.get_uid(slotData)
	var found_in_prev := false
	if uid == "":
		var prev: Dictionary = _io._sidecar_read()
		var pbu = prev.get("by_uid", {})
		if pbu is Dictionary:
			for puk in pbu.keys():
				var pe = pbu[puk]
				if pe is Dictionary and str(pe.get("file", "")) == file and int(pe.get("t", 0)) == t:
					RTLSidecar.set_uid(slotData, str(puk))
					uid = str(puk)
					found_in_prev = true
					break
	if uid == "":
		uid = RTLSidecar.ensure_uid(slotData)
	if found_in_prev:
		return
	_pending_container[id] = {
		"sd": slotData,
		"uid": uid,
		"file": file,
		"t": t,
		"a": Store.affixes(slotData).duplicate(true)
	}
	_queue_sidecar_save()

func _queue_sidecar_save() -> void:
	_container_watch = 60
	if _sidecar_deferred:
		return
	_sidecar_deferred = true
	call_deferred("_flush_sidecar_save")

func try_restore_container() -> void:
	var iface = _iface()
	if iface == null:
		return
	var container_node = iface.get_node_or_null("Container")
	if container_node != null:
		var data: Dictionary = _io._sidecar_read()
		if not data.is_empty():
			_apply_all_under("cont", container_node, data)
			return
	var cont = _get_container_grid(iface)
	if cont == null:
		return
	var data: Dictionary = _io._sidecar_read()
	if data.is_empty():
		return
	_apply_grid("cont", cont, data)

func _flush_sidecar_save() -> void:
	_sidecar_deferred = false
	if _pending_container.size() > 0:
		_sidecar_write()
		try_restore_container()
	else:
		# When opening/rebuilding container grid, avoid full _sidecar_write() scan
		try_restore_container()
	_container_watch = max(_container_watch, 15)
	call_deferred("_retry_sidecar_save")

func _retry_sidecar_save() -> void:
	if _pending_container.size() > 0:
		_sidecar_write()
	try_restore_container()

func _sidecar_write() -> void:
	var iface = _iface()
	_dbg("[RTL-DBG] _sidecar_write: iface=" + str(iface) + " (null=" + str(iface == null) + ")")
	if iface == null:
		return

	var inv = iface.get("inventoryGrid")
	var cat = iface.get("catalogGrid")
	var eqp = iface.get("equipment")
	var cont = _get_container_grid(iface)
	var items: Dictionary = {}
	_collect_grid("inv", iface.get("inventoryGrid"), items)
	_collect_grid("cat", iface.get("catalogGrid"), items)
	_collect_slots("eq", iface.get("equipment"), items)
	var container_node = iface.get_node_or_null("Container")
	var by_uid: Dictionary = {}
	var prev_raw: Dictionary = _io._sidecar_read()
	_dbg("[RTL-DBG] _sidecar_write: prev sidecar size=" + str(prev_raw.size()))
	var prev_by_uid: Dictionary = {}
	if prev_raw.has("by_uid") and prev_raw["by_uid"] is Dictionary:
		prev_by_uid = prev_raw["by_uid"]
	var prev_by_ft: Dictionary = {}
	if prev_raw.has("by_ft") and prev_raw["by_ft"] is Dictionary:
		prev_by_ft = prev_raw["by_ft"]
	# merge pending container loot
	var pending_added := 0
	if _pending_container.size() > 0:
		for pid in _pending_container.keys().duplicate():
			var e = _pending_container[pid]
			if not is_instance_valid(e.get("sd", null)):
				_pending_container.erase(pid)
				continue
			var sd_e = e["sd"]
			if sd_e == null or not ("itemData" in sd_e) or sd_e.itemData == null:
				_pending_container.erase(pid)
				continue
			var t2 := Store.tier(sd_e)
			if t2 <= 0:
				_pending_container.erase(pid)
				continue
			var file2 := str(sd_e.itemData.file)
			if file2.is_empty():
				file2 = str(e.get("file", ""))
			if file2.is_empty():
				continue
			var uid_e := str(e.get("uid", ""))
			if uid_e == "":
				uid_e = RTLSidecar.get_uid(sd_e)
			if uid_e == "":
				for puk in prev_by_uid.keys():
					var pe = prev_by_uid[puk]
					if pe is Dictionary and str(pe.get("file", "")) == file2 and int(pe.get("t", 0)) == t2:
						uid_e = str(puk)
						if uid_e != "":
							RTLSidecar.set_uid(sd_e, uid_e)
							e["uid"] = uid_e
							break
			if uid_e == "":
				_pending_container.erase(pid)
				continue
			if prev_by_uid.has(uid_e):
				RTLSidecar.set_uid(sd_e, uid_e)
				e["uid"] = uid_e
				_pending_container.erase(pid)
				continue
			if by_uid.has(uid_e):
				_pending_container.erase(pid)
				continue
			if container_node != null:
				_collect_all_under("cont", container_node, items, by_uid, true)
			else:
				_collect_grid("cont", cont, items)
			by_uid[uid_e] = {"t": t2, "a": Store.affixes(sd_e).duplicate(true), "file": file2}
			var ftk2 := file2 + "|" + str(t2)
			if not (prev_by_ft.has(ftk2) and prev_by_ft[ftk2] is Array):
				prev_by_ft[ftk2] = []
			if prev_by_ft[ftk2] is Array:
				prev_by_ft[ftk2].append({"uid": uid_e, "a": Store.affixes(sd_e).duplicate(true)})
			pending_added += 1
			_pending_container.erase(pid)
			continue
	else:
		by_uid = {}
	if container_node != null:
		_collect_all_under("cont", container_node, items, by_uid, true)
	elif cont != null:
		_collect_grid("cont", cont, items)
	_dbg("[RTL-DBG] _sidecar_write: collected rolls=" + str(items.size()))
	var prev_items: Dictionary = {}
	if prev_raw.has("items") and prev_raw["items"] is Dictionary:
		prev_items = prev_raw["items"]
	var merged: Dictionary = prev_items.duplicate(true)
	for k in items.keys():
		merged[k] = items[k]
	var merged_by_uid: Dictionary = prev_by_uid.duplicate(true)
	# Merge live by_uid from scans
	for uk in by_uid.keys():
		var new_e = by_uid[uk]
		if not (new_e is Dictionary):
			continue
		if merged_by_uid.has(uk):
			var old_e = merged_by_uid[uk]
			if old_e is Dictionary:
				var old_a = old_e.get("a", [])
				var new_a = new_e.get("a", [])
				if (old_a is Array and old_a.size() > 0) and (new_a is Array and new_a.size() == 0):
					continue
		merged_by_uid[uk] = new_e
	# Also scan all current slotData to rebuild mapping from live objects
	var all_slots: Array = []
	if iface != null:
		_scan_collect_slots(iface, all_slots)
	if container_node != null:
		_scan_collect_slots(container_node, all_slots)
	for sd in all_slots:
		if sd == null:
			continue
		var f_live := ""
		if "itemData" in sd and sd.itemData != null:
			f_live = str(sd.itemData.file)
		else:
			f_live = RTLSidecar._item_file(sd)
		if f_live == "":
			continue
		var t_live := Store.tier(sd)
		if t_live <= 0:
			continue
		var u_live := RTLSidecar.get_uid(sd)
		if u_live == "":
			continue
		var a_live := Store.affixes(sd)
		if not merged_by_uid.has(u_live):
			merged_by_uid[u_live] = {"t": t_live, "a": a_live, "file": f_live}
		else:
			var me = merged_by_uid[u_live]
			if me is Dictionary:
				var ma = me.get("a", [])
				if (ma is Array and ma.size() == 0) and (a_live is Array and a_live.size() > 0):
					me["a"] = a_live
					me["t"] = t_live
					me["file"] = f_live
					merged_by_uid[u_live] = me
	_dbg("[RTL-DBG] _sidecar_write: after merge size=" + str(merged.size()) + " by_uid=" + str(merged_by_uid.size()) + " (_container_watch=" + str(_container_watch) + ")")
	if merged.is_empty() and merged_by_uid.is_empty():
		_dbg("[RTL-DBG] _sidecar_write: SKIP WRITE (no rolls)")
		return
	if merged.size() == prev_items.size() and merged_by_uid.size() == prev_by_uid.size() and pending_added == 0:
		if _container_watch <= 0:
			_dbg("[RTL-DBG] _sidecar_write: SKIP WRITE (no new rolls and not watching)")
			return
		_dbg("[RTL-DBG] _sidecar_write: SKIP WRITE (watching but unchanged)")
		return
	var by_ft_out: Dictionary = prev_by_ft.duplicate(true)
	if not (by_ft_out is Dictionary):
		by_ft_out = {}
	var payload := {"v": SIDECAR_VERSION, "items": merged, "by_uid": merged_by_uid, "by_ft": by_ft_out}
	if not _io._write_sidecar_file(payload):
		return
	_dbg("[RTL-DBG] _sidecar_write: wrote items=" + str(merged.size()) + " by_uid=" + str(merged_by_uid.size()) + " (prev_items=" + str(prev_items.size()) + " prev_by_uid=" + str(prev_by_uid.size()) + " new=" + str(items.size()) + ")")
	_dbg("sidecar: wrote " + str(merged.size()) + " rolls (new=" + str(items.size()) + ")")

func _patch_character_save() -> void:
	var iface = _iface()
	if iface == null:
		return
	if not ResourceLoader.exists(CHARACTER_PATH):
		return
	var character = ResourceLoader.load(CHARACTER_PATH, "", ResourceLoader.CACHE_MODE_REPLACE)
	if character == null or not ("inventory" in character):
		return
	var inventory = character.get("inventory")
	var equipment = character.get("equipment")
	var catalog = character.get("catalog")
	var copied := 0
	if inventory is Array:
		copied += Store.mirror_list(_live_grid_slots(iface.get("inventoryGrid")), inventory)
	if equipment is Array:
		copied += Store.mirror_list(_live_equip_slots(iface.get("equipment")), equipment)
	if catalog is Array:
		copied += Store.mirror_list(_live_grid_slots(iface.get("catalogGrid")), catalog)
	if copied <= 0:
		return
	var err := ResourceSaver.save(character, CHARACTER_PATH)
	if err != OK:
		Log.warn("save: could not write the roll into Character.tres (code " + str(err) + ")")
		return
	Log.line("save: mirrored " + str(copied) + " roll(s) into Character.tres")

# Vanilla's loop: every child of the grid becomes one saved SlotData, in child
# order, with no filtering. null keeps the indexes aligned.

func tick() -> void:
	if _container_watch <= 0:
		return
	_container_watch -= 1
	if _pending_container.size() > 0:
		_sidecar_write()
		try_restore_container()
		return
	# Idle watching: don't run full sidecar scan/writes every frame
	if _container_watch == 12 or _container_watch == 6 or _container_watch == 1:
		try_restore_container()
	return

func on_save_character() -> void:
	_dbg("[RTL-DBG] HOOK on_save_character called")
	# Runs on every character save, not only while a container is open: the
	# metadata pass is what keeps the roll inside the save file itself.
	_patch_character_save()
	if _pending_container.is_empty() and _container_watch <= 0:
		_dbg("[RTL-DBG] HOOK on_save_character: SKIP sidecar write (no pending)")
		return
	_sidecar_write()

# SaveCharacter() builds a fresh SlotData per item with Update(), and Update()
# copies vanilla fields only -- the roll's metadata never makes it in. The save
# has already hit the disk by the time this runs, so reload it, put the rolls
# back on the saved copies in vanilla's own order, and write it again.

func on_load_character() -> void:
	boot._stats_dirty() if boot != null else null
	_dbg("[RTL-DBG] HOOK on_load_character called")
	var data: Dictionary = _io._sidecar_read()
	var data_count := 0
	if data is Dictionary:
		if data.has("items") and data["items"] is Dictionary:
			data_count += data["items"].size()
		if data.has("by_uid") and data["by_uid"] is Dictionary:
			data_count += data["by_uid"].size()
	_dbg("[RTL-DBG] on_load_character: data.size=" + str(data_count))
	if data.is_empty():
		return
	var iface = _iface()
	_dbg("[RTL-DBG] on_load_character: iface=" + str(iface))
	if iface == null:
		return
	_dbg("[RTL-DBG] on_load_character: about to apply grid/cat/slots/cont")
	_apply_grid("inv", iface.get("inventoryGrid"), data)
	_apply_grid("cat", iface.get("catalogGrid"), data)
	var container_node2 = iface.get_node_or_null("Container")
	if container_node2 != null:
		_apply_all_under("cont", container_node2, data)
	else:
		_apply_grid("cont", _get_container_grid(iface), data)
	_apply_slots("eq", iface.get("equipment"), data)
	_dbg("sidecar: restored " + str(data_count) + " rolls")

func on_new_game(_difficulty, _season) -> void:
	boot._stats_dirty() if boot != null else null
	if FileAccess.file_exists(SIDECAR_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SIDECAR_PATH))
	_io._sidecar_invalidate()
	Log.line("sidecar: cleared for a new run")


func _restore_nested_plates(slotData, by_uid: Dictionary, claimed_uids: Dictionary = {}) -> int:
	return _restore._restore_nested_plates(slotData, by_uid, claimed_uids) if _restore != null else 0

func _collect_grid(kind: String, grid, out: Dictionary) -> void:
	if _restore != null: _restore._collect_grid(kind, grid, out)

func _collect_all_under(kind: String, root: Node, out: Dictionary, by_uid_out: Dictionary = {}, for_write: bool = false) -> void:
	if _restore != null: _restore._collect_all_under(kind, root, out, by_uid_out, for_write)

func _is_equipment_slot(slot) -> bool:
	return _restore._is_equipment_slot(slot) if _restore != null else false

func _collect_slots(kind: String, equipment, out: Dictionary) -> void:
	if _restore != null: _restore._collect_slots(kind, equipment, out)

func _apply_grid(kind: String, grid, data: Dictionary) -> void:
	if _restore != null: _restore._apply_grid(kind, grid, data)

func _apply_all_under(kind: String, root: Node, data: Dictionary) -> void:
	if _restore != null: _restore._apply_all_under(kind, root, data)

func _apply_slots(kind: String, equipment, data: Dictionary) -> void:
	if _restore != null: _restore._apply_slots(kind, equipment, data)

func _get_container_grid(iface):
	return _restore._get_container_grid(iface) if _restore != null else null

func _scan_collect_slots(node: Node, out: Array) -> void:
	if _restore != null: _restore._scan_collect_slots(node, out)

func _scan_collect_nested(slotData, out: Array) -> void:
	if _restore != null: _restore._scan_collect_nested(slotData, out)

func _live_grid_slots(grid) -> Array:
	return _restore._live_grid_slots(grid) if _restore != null else []

func _live_equip_slots(equipment) -> Array:
	return _restore._live_equip_slots(equipment) if _restore != null else []

func _restore_equipped_nested_plates() -> void:
	if _restore != null: _restore._restore_equipped_nested_plates()

func _sync_all_slotdata(iface) -> void:
	if _restore != null: _restore._sync_all_slotdata(iface)

func _sidecar_read() -> Dictionary:
	return _io._sidecar_read() if _io != null else {}

func _sidecar_invalidate() -> void:
	if _io != null: _io._sidecar_invalidate()

func _sidecar_upsert_uid(uid: String, file: String, tier: int, affixes: Array) -> void:
	if _io != null: _io._sidecar_upsert_uid(uid, file, tier, affixes)

# Прочность на момент ролла: unbreakable замораживает именно её. -1.0 значит
