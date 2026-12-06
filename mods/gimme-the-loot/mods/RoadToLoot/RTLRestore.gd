extends RefCounted

const Log = preload("res://mods/RoadToLoot/RTLLog.gd")
const Store = preload("res://mods/RoadToLoot/RTLStore.gd")
const Category = preload("res://mods/RoadToLoot/RTLCategory.gd")
const RTLSidecar = preload("res://mods/RoadToLoot/RTLSidecar.gd")

var boot = null

func setup(b) -> void:
	boot = b

func _debug():
	return boot._debug() if boot != null else null

func _dbg(msg: String) -> void:
	var d = _debug()
	if d != null and d.should_log():
		Log.line(msg)

func _display():
	return boot._display() if boot != null else null

func _iface():
	return boot._iface() if boot != null else null

func _iface_node():
	return boot._iface_node() if boot != null else null


func _uid_matches_item(uid: String, itemData) -> bool:
	if uid == "":
		return false
	var file := RTLSidecar._item_file(itemData)
	if file == "":
		return true
	return uid.get_slice("|", 0) == file


func _entry_matches_file(entry: Dictionary, itemData) -> bool:
	var file := RTLSidecar._item_file(itemData)
	var entry_file := str(entry.get("file", ""))
	if file == "" or entry_file == "":
		return true
	return entry_file == file


func _ensure_uid_if_missing(slotData) -> void:
	var itemData = RTLSidecar._item_data(slotData)
	if itemData == null:
		return
	var uid := RTLSidecar.get_uid(slotData)
	if uid != "" and _uid_matches_item(uid, itemData):
		return
	# A uid is bound to the item file in its prefix. A mismatched uid is copied
	# poison from another instance; drop it and mint a fresh one for this item.
	if uid != "":
		RTLSidecar.set_uid(slotData, "")
	RTLSidecar.ensure_uid(slotData)


func _restore_nested_plates(slotData, by_uid: Dictionary, claimed_uids: Dictionary = {}) -> int:
	if slotData == null or not ("nested" in slotData):
		return 0
	var nested = slotData.nested
	if not (nested is Array):
		return 0
	if by_uid == null or not (by_uid is Dictionary):
		by_uid = {}
	var restored := 0
	for i in range(nested.size()):
		var itemData = nested[i]
		if itemData == null or not Category.is_armor_plate(itemData):
			continue
		if Store.is_non_rollable(itemData):
			Store.scrub_non_rollable(itemData)
			continue
		var shared_res := Store.is_shared_res(itemData)
		var pre_uid := ""
		var pre_tier := 0
		var pre_aff: Array = []
		if shared_res:
			if itemData.has_meta("rtl_uid"):
				pre_uid = str(itemData.get_meta("rtl_uid", ""))
			if itemData.has_meta("rtl_loot_tier"):
				pre_tier = int(itemData.get_meta("rtl_loot_tier", 0))
			if itemData.has_meta("rtl_loot_affixes"):
				var m = itemData.get_meta("rtl_loot_affixes")
				if m is Array:
					pre_aff = m.duplicate(true)
			if itemData.has_meta("rtl_loot_tier"): itemData.remove_meta("rtl_loot_tier")
			if itemData.has_meta("rtl_loot_affixes"): itemData.remove_meta("rtl_loot_affixes")
			if itemData.has_meta("rtl_uid"): itemData.remove_meta("rtl_uid")
			if itemData.has_meta("rtl_plate"): itemData.remove_meta("rtl_plate")
			if "loot_tier" in itemData: itemData.loot_tier = 0
			if "loot_affixes" in itemData: itemData.loot_affixes = []
		else:
			pre_uid = RTLSidecar.get_uid(itemData)
			pre_tier = Store.tier(itemData)
			pre_aff = Store.affixes(itemData)
		if shared_res:
			var dup = itemData.duplicate(true)
			if dup != itemData:
				nested[i] = dup
				itemData = dup
				if pre_uid != "":
					RTLSidecar.set_uid(itemData, pre_uid)
				if pre_tier > 0 or not pre_aff.is_empty():
					Store.stamp(itemData, pre_tier, pre_aff)
		if Store.has_tier(itemData):
			_ensure_uid_if_missing(itemData)
			continue
		var uid := RTLSidecar.get_uid(itemData)
		if uid != "" and not _uid_matches_item(uid, itemData):
			RTLSidecar.set_uid(itemData, "")
			uid = ""
		if uid != "" and by_uid.has(uid):
			var entry = by_uid[uid]
			if entry is Dictionary and _entry_matches_file(entry, itemData):
				Store.stamp(itemData, int(entry.get("t", 0)), entry.get("a", []))
				RTLSidecar.set_uid(itemData, uid)
				if claimed_uids != null:
					claimed_uids[uid] = true
				restored += 1
				continue
		var file := RTLSidecar._item_file(itemData)
		if file == "":
			continue
		# File fallback: only when exactly one unclaimed by_uid entry matches this file.
		var match_uid := ""
		var match_count := 0
		for puk in by_uid.keys():
			var pe = by_uid[puk]
			if not (pe is Dictionary):
				continue
			if str(pe.get("file", "")) != file:
				continue
			var puk_s := str(puk)
			if claimed_uids != null and claimed_uids.has(puk_s):
				continue
			match_uid = puk_s
			match_count += 1
			if match_count > 1:
				break
		if match_count == 1 and match_uid != "" and by_uid.has(match_uid):
			var entry2 = by_uid[match_uid]
			if entry2 is Dictionary and _entry_matches_file(entry2, itemData) and _uid_matches_item(match_uid, itemData):
				Store.stamp(itemData, int(entry2.get("t", 0)), entry2.get("a", []))
				RTLSidecar.set_uid(itemData, match_uid)
				if claimed_uids != null:
					claimed_uids[match_uid] = true
				restored += 1
	return restored


func _collect_grid(kind: String, grid, out: Dictionary) -> void:
	if grid == null:
		return
	var seen: Dictionary = {}
	for item in grid.get_children():
		if item == null or not ("slotData" in item) or item.slotData == null:
			continue
		var itemData = item.slotData.itemData
		if itemData == null:
			continue
		var file: String = str(itemData.file)
		var n: int = int(seen.get(file, 0))
		seen[file] = n + 1
		var t: int = Store.tier(item.slotData)
		if t <= 0:
			continue
		out[kind + "|" + file + "|" + str(n)] = {"t": t, "a": Store.affixes(item.slotData)}


func _collect_all_under(kind: String, root: Node, out: Dictionary, by_uid_out: Dictionary = {}, for_write: bool = false) -> void:
	if root == null:
		return
	var seen: Dictionary = {}
	var stack: Array = [root]
	while stack.size() > 0:
		var cur = stack.pop_back()
		if cur == null:
			continue
		for c in cur.get_children():
			if c == null:
				continue
			stack.push_back(c)
			if "slotData" in c and c.slotData != null and c.slotData.itemData != null:
				var slotData_c = c.slotData
				var itemData = slotData_c.itemData
				if kind == "cont":
					var pid_c: int = slotData_c.get_instance_id()
					var pc = boot._persist._pending_container if boot != null and boot._persist != null else null
					if pc != null and pc.has(pid_c):
						pc.erase(pid_c)
					var t_c := Store.tier(slotData_c)
					if t_c > 0 and by_uid_out != null:
						var uid_c := ""
						if for_write:
							uid_c = RTLSidecar.get_uid(slotData_c)
						else:
							uid_c = RTLSidecar.ensure_uid(slotData_c)
						if uid_c != "":
							var file_c := str(itemData.file)
							if file_c != "":
								by_uid_out[uid_c] = {"t": t_c, "a": Store.affixes(slotData_c).duplicate(true), "file": file_c}
					continue
				var file: String = str(itemData.file)
				var n: int = int(seen.get(file, 0))
				seen[file] = n + 1
				var t: int = Store.tier(slotData_c)
				if t <= 0:
					continue
				out[kind + "|" + file + "|" + str(n)] = {"t": t, "a": Store.affixes(slotData_c)}


func _is_equipment_slot(slot) -> bool:
	if slot == null or not (slot is Node):
		return false
	var script = slot.get_script()
	return script != null and str(script.get_global_name()) == "Slot"


func _collect_slots(kind: String, equipment, out: Dictionary) -> void:
	if equipment == null:
		return
	for slot in equipment.get_children():
		if not _is_equipment_slot(slot) or slot.get_child_count() == 0:
			continue
		var item = slot.get_child(0)
		if item == null or not ("slotData" in item) or item.slotData == null:
			continue
		var itemData = item.slotData.itemData
		if itemData == null:
			continue
		var t: int = Store.tier(item.slotData)
		if t <= 0:
			continue
		out[kind + "|" + str(itemData.file) + "|" + str(slot.name)] = {"t": t, "a": Store.affixes(item.slotData)}


func _try_by_uid(slotData, item_node, by_uid: Dictionary) -> bool:
	if Store.is_non_rollable(slotData):
		Store.scrub_non_rollable(slotData)
		return false
	var itemData = RTLSidecar._item_data(slotData)
	var uid = RTLSidecar.get_uid(slotData)
	if uid == "" or not by_uid.has(uid):
		return false
	if not _uid_matches_item(uid, itemData):
		# A uid belongs to one item file. Anything else is copied poison from
		# another instance, not identity.
		RTLSidecar.set_uid(slotData, "")
		return false
	var entry_uid = by_uid[uid]
	if not (entry_uid is Dictionary) or not _entry_matches_file(entry_uid, itemData):
		return false
	RTLSidecar.set_uid(slotData, uid)
	Store.stamp(slotData, int(entry_uid.get("t", 0)), entry_uid.get("a", []))
	(_display().paint(item_node) if _display() != null else null)
	return true


func _apply_grid(kind: String, grid, data: Dictionary) -> void:
	if grid == null or data.is_empty():
		return
	var by_uid: Dictionary = {}
	if data.has("by_uid") and data["by_uid"] is Dictionary:
		by_uid = data["by_uid"]
	var seen: Dictionary = {}
	for item in grid.get_children():
		if item == null or not ("slotData" in item) or item.slotData == null:
			continue
		var slotData = item.slotData
		var itemData = slotData.itemData
		if itemData == null:
			continue
		# Positional legacy keys count every item, non-rollables included: that
		# is how collectors of the v2 era numbered them.
		var file: String = str(itemData.file)
		var n: int = int(seen.get(file, 0))
		seen[file] = n + 1
		if Store.is_non_rollable(slotData):
			Store.scrub_non_rollable(slotData)
			continue
		_restore_nested_plates(slotData, by_uid)
		# Metadata travels inside the save now. It always wins over any sidecar
		# lookup; the sidecar only fills what an older build failed to write.
		if Store.has_tier(slotData):
			_ensure_uid_if_missing(slotData)
			continue
		if _try_by_uid(slotData, item, by_uid):
			continue
		var entry = data.get(kind + "|" + file + "|" + str(n))
		if not (entry is Dictionary):
			var items_dict = data.get("items", null)
			if items_dict is Dictionary:
				entry = items_dict.get(kind + "|" + file + "|" + str(n))
		if not (entry is Dictionary):
			continue
		Store.stamp(slotData, int(entry.get("t", 0)), entry.get("a", []))
		_ensure_uid_if_missing(slotData)
		(_display().paint(item) if _display() != null else null)


func _apply_all_under(kind: String, root: Node, data: Dictionary) -> void:
	if root == null or data.is_empty():
		return
	var by_uid: Dictionary = {}
	if data.has("by_uid") and data["by_uid"] is Dictionary:
		by_uid = data["by_uid"]
	var items_dict_fallback: Dictionary = {}
	if data.has("items") and data["items"] is Dictionary:
		items_dict_fallback = data["items"]
	var seen: Dictionary = {}
	var stack: Array = [root]
	while stack.size() > 0:
		var cur = stack.pop_back()
		if cur == null:
			continue
		for c in cur.get_children():
			if c == null:
				continue
			stack.push_back(c)
			if "slotData" in c and c.slotData != null and c.slotData.itemData != null:
				var slotData_c = c.slotData
				var itemData = slotData_c.itemData
				var file: String = str(itemData.file)
				var n: int = int(seen.get(file, 0))
				seen[file] = n + 1
				if Store.is_non_rollable(slotData_c):
					Store.scrub_non_rollable(slotData_c)
					continue
				_restore_nested_plates(slotData_c, by_uid)
				if Store.has_tier(slotData_c):
					_ensure_uid_if_missing(slotData_c)
					continue
				if _try_by_uid(slotData_c, c, by_uid):
					continue
				var entry = data.get(kind + "|" + file + "|" + str(n))
				if not (entry is Dictionary):
					entry = items_dict_fallback.get(kind + "|" + file + "|" + str(n))
				if not (entry is Dictionary):
					continue
				Store.stamp(slotData_c, int(entry.get("t", 0)), entry.get("a", []))
				_ensure_uid_if_missing(slotData_c)
				(_display().paint(c) if _display() != null else null)


func _apply_slots(kind: String, equipment, data: Dictionary) -> void:
	if equipment == null:
		return
	var by_uid: Dictionary = {}
	if data.has("by_uid") and data["by_uid"] is Dictionary:
		by_uid = data["by_uid"]
	for slot in equipment.get_children():
		if not _is_equipment_slot(slot) or slot.get_child_count() == 0:
			continue
		var item = slot.get_child(0)
		if item == null or not ("slotData" in item) or item.slotData == null:
			continue
		var itemData = item.slotData.itemData
		if itemData == null:
			continue
		if Store.is_non_rollable(item.slotData):
			Store.scrub_non_rollable(item.slotData)
			continue
		_restore_nested_plates(item.slotData, by_uid)
		# Same rule as _apply_grid: metadata wins, the sidecar only fills gaps
		# left by saves written by older builds.
		if Store.has_tier(item.slotData):
			_ensure_uid_if_missing(item.slotData)
			continue
		if _try_by_uid(item.slotData, item, by_uid):
			continue
		var key := kind + "|" + str(itemData.file) + "|" + str(slot.name)
		var entry = data.get(key)
		if not (entry is Dictionary):
			# _sidecar_read() nests the positional keys under "items", so the
			# top-level lookup above always misses. Without this fallback the
			# equipment half of every legacy save stayed unrolled.
			var items_dict = data.get("items", null)
			if items_dict is Dictionary:
				entry = items_dict.get(key)
		if not (entry is Dictionary):
			continue
		Store.stamp(item.slotData, int(entry.get("t", 0)), entry.get("a", []))
		_ensure_uid_if_missing(item.slotData)
		(_display().paint(item) if _display() != null else null)


func _get_container_grid(iface) -> Node:
	if iface == null:
		return null
	var c = iface.get("Container")
	if c == null:
		c = iface.get_node_or_null("Container")
	if c != null and c.get_child_count() > 0:
		# try direct grid children
		for child in c.get_children():
			if child == null:
				continue
			var cn = str(child.name).to_lower()
			if "grid" in cn or child.has_method("get_children"):
				# prefer nodes that look like grids (have item children)
				if child.get_child_count() > 0:
					var first = child.get_child(0)
					if first != null and ("slotData" in first):
						return child
		# fallback: first child
		var first_child = c.get_child(0)
		if first_child != null:
			if first_child.get_child_count() > 0:
				var fc = first_child.get_child(0)
				if fc != null and ("slotData" in fc):
					return first_child
			return first_child
	return c


func _scan_collect_slots(node: Node, out: Array) -> void:
	if node == null:
		return
	if "slotData" in node and node.slotData != null:
		out.append(node.slotData)
		_scan_collect_nested(node.slotData, out)
	for c in node.get_children():
		if c != null:
			_scan_collect_slots(c, out)


func _scan_collect_nested(slotData, out: Array) -> void:
	if slotData == null or not ("nested" in slotData):
		return
	var nested = slotData.nested
	if not (nested is Array):
		return
	for itemData in nested:
		if itemData != null and Category.is_armor_plate(itemData):
			out.append(itemData)


func _live_grid_slots(grid) -> Array:
	var out: Array = []
	if grid == null:
		return out
	for item in grid.get_children():
		if item != null and ("slotData" in item):
			out.append(item.slotData)
		else:
			out.append(null)
	return out

# Vanilla's loop: only real Slot nodes that hold an item contribute an entry.


func _live_equip_slots(equipment) -> Array:
	var out: Array = []
	if equipment == null:
		return out
	for slot in equipment.get_children():
		if not _is_equipment_slot(slot) or slot.get_child_count() == 0:
			continue
		var item = slot.get_child(0)
		if item != null and ("slotData" in item):
			out.append(item.slotData)
		else:
			out.append(null)
	return out


func _restore_equipped_nested_plates() -> void:
	var iface = _iface_node()
	if iface == null:
		return
	var equipment = iface.get("equipmentUI")
	if equipment == null or not (equipment is Object) or not equipment.has_method("get_child_count"):
		return
	var sc: Dictionary = boot._persist._sidecar_read() if boot != null and boot._persist != null else {}
	var by_uid = sc.get("by_uid", {})
	if not (by_uid is Dictionary):
		by_uid = {}
	var claimed_uids: Dictionary = {}
	var all: Array = []
	_scan_collect_slots(iface, all)
	for sd in all:
		if sd == null:
			continue
		var u := RTLSidecar.get_uid(sd)
		if u != "":
			claimed_uids[u] = true
	for i in equipment.get_child_count():
		var slot = equipment.get_child(i)
		if slot == null or not (slot is Node) or slot.get_child_count() == 0:
			continue
		var item = slot.get_child(0)
		if item == null or not ("slotData" in item) or item.slotData == null:
			continue
		_restore_nested_plates(item.slotData, by_uid, claimed_uids)


func _sync_all_slotdata(iface) -> void:
	var all: Array = []
	_scan_collect_slots(iface, all)
	for sd in all:
		if sd != null:
			Store.sync(sd)


