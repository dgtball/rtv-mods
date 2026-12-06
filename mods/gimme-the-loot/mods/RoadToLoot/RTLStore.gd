extends RefCounted

const Log = preload("res://mods/RoadToLoot/RTLLog.gd")
const Sidecar = preload("res://mods/RoadToLoot/RTLSidecar.gd")
const Category = preload("res://mods/RoadToLoot/RTLCategory.gd")

static func _looks_like_slot_data(obj) -> bool:
	return obj != null and obj is Object and ("itemData" in obj) and ("condition" in obj or "nested" in obj or "storage" in obj)

static func _item_data(slotData):
	if slotData == null or not (slotData is Object):
		return null
	var d = slotData.get("itemData")
	if d == null or not (d is Object):
		return null
	# Corrupted save/runtime: a SlotData was stored as itemData. Recover inner
	# ItemData when possible; never treat a SlotData as ItemData.
	if _looks_like_slot_data(d):
		var inner = d.get("itemData") if ("itemData" in d) else null
		if inner != null and inner is Object and not _looks_like_slot_data(inner):
			if "itemData" in slotData:
				slotData.itemData = inner
			return inner
		return null
	return d

# ItemData for both a SlotData wrapper and a bare ItemData (nested plates).
static func _item_data_of(obj):
	var d = _item_data(obj)
	if d != null:
		return d
	return Sidecar._item_data(obj)

# A real game ItemData always carries file/type/slots. Bare test doubles and
# partially built objects have none; they are not classified as non-rollable,
# otherwise every generic stamp target would be refused.
static func _looks_like_item_data(d) -> bool:
	return d != null and d is Object and ("type" in d or "slots" in d or "file" in d)

static func is_non_rollable(obj) -> bool:
	var d = _item_data_of(obj)
	if d == null or not _looks_like_item_data(d):
		return false
	# A classified item always carries its type. Without one the object is only
	# partially built (or a test double), so it is "unknown" and left alone --
	# scrubbing it could wipe a real roll before the item is fully initialized.
	var t = d.get("type")
	if t == null or str(t).strip_edges() == "":
		return false
	return not Category.rollable(d)

static func rollable(obj) -> bool:
	return not is_non_rollable(obj)

static func _clear_identity(obj) -> void:
	if obj == null or not (obj is Object):
		return
	if obj.has_meta("rtl_uid"):
		obj.remove_meta("rtl_uid")
	if obj.has_meta("rtl_plate"):
		obj.remove_meta("rtl_plate")

# Removes every RTL trace from a non-rollable item. Returns true when something
# was actually there, so save paths can detect that the file needs a rewrite.
static func scrub_non_rollable(slotData) -> bool:
	if slotData == null or not (slotData is Object):
		return false
	if not is_non_rollable(slotData):
		return false
	var itemData = _item_data_of(slotData)
	_clear_rtl_meta(slotData)
	_clear_identity(slotData)
	if itemData != null and itemData != slotData:
		_clear_rtl_meta(itemData)
		_clear_identity(itemData)
	return true

static func _raw_tier(obj) -> int:
	if obj == null or not (obj is Object):
		return 0
	if "loot_tier" in obj and obj.loot_tier is int:
		return int(obj.loot_tier)
	if obj.has_meta("rtl_loot_tier"):
		return int(obj.get_meta("rtl_loot_tier"))
	return 0

static func is_shared_res(obj) -> bool:
	return Sidecar.is_shared_res(obj)

static func _clear_rtl_meta(obj) -> void:
	if obj == null or not (obj is Object):
		return
	if obj.has_meta("rtl_loot_tier"):
		obj.remove_meta("rtl_loot_tier")
	if obj.has_meta("rtl_loot_affixes"):
		obj.remove_meta("rtl_loot_affixes")
	if "loot_tier" in obj:
		obj.loot_tier = 0
	if "loot_affixes" in obj:
		obj.loot_affixes = []

static func _raw_stamped(obj) -> bool:
	if obj == null or not (obj is Object):
		return false
	if is_shared_res(obj):
		return false
	return obj.has_meta("rtl_loot_tier")

static func _raw_affixes(obj) -> Array:
	if obj == null or not (obj is Object):
		return []
	if is_shared_res(obj):
		return []
	if "loot_affixes" in obj and obj.loot_affixes is Array:
		return obj.loot_affixes.duplicate(true)
	if obj.has_meta("rtl_loot_affixes"):
		var m = obj.get_meta("rtl_loot_affixes")
		if m is Array:
			return m.duplicate(true)
	return []

static func _has_rtl_data(obj) -> bool:
	if obj == null or not (obj is Object):
		return false
	if obj.has_meta("rtl_loot_tier") or obj.has_meta("rtl_loot_affixes") or obj.has_meta("rtl_uid") or obj.has_meta("rtl_plate"):
		return true
	if "loot_tier" in obj and obj.loot_tier is int and int(obj.loot_tier) > 0:
		return true
	if "loot_affixes" in obj and obj.loot_affixes is Array and not obj.loot_affixes.is_empty():
		return true
	return false

static func sync(slotData) -> void:
	if slotData == null or not (slotData is Object):
		return
	if scrub_non_rollable(slotData):
		return
	var itemData = _item_data(slotData)
	if itemData == null or itemData == slotData:
		if is_shared_res(slotData):
			_clear_rtl_meta(slotData)
		return
	if is_shared_res(itemData):
		# Don't unshare clean vanilla shared resources on every updatestats sync:
		# replacing itemData breaks live weapon/item references (reload, etc.).
		if not _has_rtl_data(slotData) and not _has_rtl_data(itemData):
			return
		itemData = _unshare_item_data(slotData)
		if itemData == null or itemData == slotData or is_shared_res(itemData):
			_clear_rtl_meta(itemData)
			return
	var sd_stamped := _raw_stamped(slotData)
	var id_stamped := _raw_stamped(itemData)
	if sd_stamped and not id_stamped:
		_stamp_one(itemData, _raw_tier(slotData), _raw_affixes(slotData))
	elif id_stamped and not sd_stamped:
		_stamp_one(slotData, _raw_tier(itemData), _raw_affixes(itemData))

static func _affix_source(slotData):
	if slotData == null:
		return null
	if "loot_affixes" in slotData and slotData.loot_affixes is Array:
		return slotData
	if slotData.has_meta("rtl_loot_affixes"):
		var m = slotData.get_meta("rtl_loot_affixes")
		if m is Array:
			return slotData
	var itemData = _item_data(slotData)
	if itemData == null:
		return null
	if "loot_affixes" in itemData and itemData.loot_affixes is Array:
		return itemData
	if itemData.has_meta("rtl_loot_affixes"):
		var m2 = itemData.get_meta("rtl_loot_affixes")
		if m2 is Array:
			return itemData
	return null

static func tier(slotData) -> int:
	if slotData == null:
		return 0
	sync(slotData)
	if "loot_tier" in slotData and slotData.loot_tier is int:
		return int(slotData.loot_tier)
	if slotData.has_meta("rtl_loot_tier"):
		return int(slotData.get_meta("rtl_loot_tier"))
	var itemData = _item_data(slotData)
	if itemData == null:
		return 0
	if "loot_tier" in itemData and itemData.loot_tier is int:
		return int(itemData.loot_tier)
	if itemData.has_meta("rtl_loot_tier"):
		return int(itemData.get_meta("rtl_loot_tier"))
	return 0

static func affixes(slotData) -> Array:
	sync(slotData)
	var src = _affix_source(slotData)
	if src == null:
		return []
	if "loot_affixes" in src and src.loot_affixes is Array:
		return src.loot_affixes.duplicate(true)
	var m = src.get_meta("rtl_loot_affixes")
	if m is Array:
		return m.duplicate(true)
	return []

static func has_tier(slotData) -> bool:
	return tier(slotData) > 0

# Live reference for in-place affix mutation (unbreakable base tracking).
# Reads from SlotData first, then falls back to ItemData.
static func affix_ref(slotData) -> Array:
	sync(slotData)
	var src = _affix_source(slotData)
	if src == null:
		return []
	if "loot_affixes" in src and src.loot_affixes is Array:
		return src.loot_affixes
	var m = src.get_meta("rtl_loot_affixes")
	if m is Array:
		return m
	return []

# True once RTL has written a roll onto this slot -- including a Common roll,
# which is tier 0 and therefore invisible to has_tier(). The world-loot path
# needs this: a force-table calls SpawnItems() once per item and reaches the
# earlier pickups again.
static func is_stamped(slotData) -> bool:
	if slotData == null:
		return false
	sync(slotData)
	if slotData.has_meta("rtl_loot_tier"):
		return true
	var itemData = _item_data(slotData)
	return itemData != null and itemData.has_meta("rtl_loot_tier")

static func _stamp_one(target, tier: int, arr: Array) -> void:
	if target == null or not (target is Object):
		return
	if is_shared_res(target):
		_clear_rtl_meta(target)
		return
	if scrub_non_rollable(target):
		return
	if "loot_tier" in target:
		target.loot_tier = tier
	if "loot_affixes" in target:
		target.loot_affixes = arr.duplicate(true)
	target.set_meta("rtl_loot_tier", tier)
	target.set_meta("rtl_loot_affixes", arr.duplicate(true))

static func sanitize_slot(slotData) -> void:
	_sanitize_item_data_slot(slotData)
	scrub_non_rollable(slotData)

static func _sanitize_item_data_slot(slotData) -> Variant:
	if slotData == null or not (slotData is Object) or not ("itemData" in slotData):
		return null
	var raw = slotData.get("itemData")
	if not _looks_like_slot_data(raw):
		return raw if raw is Object else null
	# Corrupted state: a SlotData was stored as itemData. Recover inner ItemData.
	var inner = raw.get("itemData") if ("itemData" in raw) else null
	if inner != null and inner is Object and not _looks_like_slot_data(inner):
		slotData.itemData = inner
		return inner
	return null

static func _unshare_item_data(slotData) -> Variant:
	var raw = _sanitize_item_data_slot(slotData)
	var itemData = _item_data(slotData)
	# If sanitize recovered but _item_data still null (shouldn't happen), use raw.
	if itemData == null and raw != null and raw is Object and not _looks_like_slot_data(raw):
		itemData = raw
	if itemData == null or itemData == slotData or not is_shared_res(itemData):
		return itemData
	var dup = itemData.duplicate(true)
	if dup == null or dup == itemData:
		_clear_rtl_meta(itemData)
		return itemData
	# Preserve RTL identity if somehow present before unsharing.
	var uid := ""
	var plate := 0
	if itemData.has_meta("rtl_uid"):
		uid = str(itemData.get_meta("rtl_uid", ""))
	if itemData.has_meta("rtl_plate"):
		plate = int(itemData.get_meta("rtl_plate", 0))
	_clear_rtl_meta(itemData)
	_clear_rtl_meta(dup)
	if dup.has_meta("rtl_uid"):
		dup.remove_meta("rtl_uid")
	if dup.has_meta("rtl_plate"):
		dup.remove_meta("rtl_plate")
	if uid != "":
		dup.set_meta("rtl_uid", uid)
		slotData.set_meta("rtl_uid", uid)
	if plate > 0:
		dup.set_meta("rtl_plate", plate)
		slotData.set_meta("rtl_plate", plate)
	slotData.itemData = dup
	return dup

static func stamp(slotData, tier: int, affixes: Array) -> void:
	if slotData == null:
		Log.warn("stamp: slotData null")
		return
	var arr: Array = affixes if affixes is Array else []
	if is_shared_res(slotData):
		_clear_rtl_meta(slotData)
		Log.warn("stamp refused on shared resource: " + str(slotData.resource_path))
		return
	if scrub_non_rollable(slotData):
		return
	_stamp_one(slotData, tier, arr)
	var itemData = _unshare_item_data(slotData)
	if itemData != null and itemData != slotData:
		if is_shared_res(itemData):
			_clear_rtl_meta(itemData)
		else:
			_stamp_one(itemData, tier, arr)
	if not ("loot_tier" in slotData) and not (slotData.has_meta("rtl_loot_tier") and int(slotData.get_meta("rtl_loot_tier")) == tier):
		Log.warn("stamp FAILED (tier=" + str(tier) + ")")

static func clear(slotData) -> void:
	stamp(slotData, 0, [])
	Sidecar.clear_slot(slotData)

static func mirror(src, dst) -> bool:
	if src == null or dst == null:
		return false
	if scrub_non_rollable(dst) or scrub_non_rollable(src):
		return false
	var t: int = tier(src)
	var copied := false
	if t > 0:
		stamp(dst, t, affixes(src))
		var uid := Sidecar.get_uid(src)
		if uid != "":
			Sidecar.set_uid(dst, uid)
		var plate := Sidecar.get_plate(src)
		if plate > 0:
			Sidecar.set_plate(dst, plate)
		copied = true
	if mirror_nested(src, dst) > 0:
		copied = true
	return copied

static func mirror_nested(src, dst) -> int:
	if src == null or dst == null:
		return 0
	if not ("nested" in src) or not ("nested" in dst):
		return 0
	var sn = src.nested
	var dn = dst.nested
	if not (sn is Array) or not (dn is Array) or sn.is_empty() or dn.is_empty():
		return 0
	var done := 0
	var n := mini(sn.size(), dn.size())
	for i in n:
		var s = sn[i]
		var d = dn[i]
		if s == null or d == null:
			continue
		if mirror(s, d):
			done += 1
	# Fallback by uid for reordered nested arrays
	if done < sn.size():
		for s in sn:
			if s == null or not is_stamped(s):
				continue
			var uid := Sidecar.get_uid(s)
			if uid == "":
				continue
			for d in dn:
				if d == null:
					continue
				if Sidecar.get_uid(d) == uid:
					if mirror(s, d):
						done += 1
					break
	return done

# Fills a freshly initialized SlotData from the copy vanilla hands to
# Item.Initialize(). That copy has been through Update(), so the roll lives
# there only if the save itself carried it. Returns true when the item has a roll.
static func adopt(dst, src) -> bool:
	if dst == null:
		return false
	if scrub_non_rollable(dst):
		return false
	if tier(dst) <= 0:
		if src == null or tier(src) <= 0:
			return false
		stamp(dst, tier(src), affixes(src))
	if src != null:
		if Sidecar.get_uid(dst) == "":
			var uid := Sidecar.get_uid(src)
			if uid != "":
				Sidecar.set_uid(dst, uid)
		if Sidecar.get_plate(dst) <= 0:
			var plate := Sidecar.get_plate(src)
			if plate > 0:
				Sidecar.set_plate(dst, plate)
	return tier(dst) > 0

# Vanilla builds every saved SlotData with a fresh SlotData + Update(), which
# copies vanilla fields only, so metadata never reaches the save. mirror_list()
# puts the roll back on the saved copies index by index -- the order the caller
# iterated live nodes must match the order vanilla appended them. Returns how
# many rolls were copied.
static func mirror_list(live: Array, saved: Array) -> int:
	var n: int = mini(live.size(), saved.size())
	var done := 0
	for i in n:
		if mirror(live[i], saved[i]):
			done += 1
	return done
