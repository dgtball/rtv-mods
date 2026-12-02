extends RefCounted

const META_UID := "rtl_uid"
const META_PLATE := "rtl_plate"

static func _item_data(obj):
	if obj == null or not (obj is Object):
		return null
	var d = obj.get("itemData")
	if d != null and d is Object:
		return d
	if "file" in obj or "resource_path" in obj or "type" in obj:
		return obj
	return null

static func _item_file(itemData) -> String:
	if itemData == null:
		return ""
	if "file" in itemData:
		var f := str(itemData.file)
		if f != "":
			return f
	if "resource_path" in itemData:
		return str(itemData.resource_path)
	return ""

static func _shared_resource(obj) -> bool:
	if obj == null or not (obj is Resource):
		return false
	var rp := str(obj.resource_path)
	return rp.begins_with("res://") and not "::" in rp

static func _paired(obj):
	var itemData = _item_data(obj)
	if itemData == null or itemData == obj:
		return null
	if obj.get("itemData") == itemData:
		if _shared_resource(itemData):
			return null
		return itemData
	return null

static func get_uid(slotData) -> String:
	if slotData == null or not (slotData is Object):
		return ""
	if _shared_resource(slotData):
		return ""
	if slotData.has_meta(META_UID):
		var u := str(slotData.get_meta(META_UID, ""))
		if u != "":
			return u
	var pair = _paired(slotData)
	if pair != null and pair.has_meta(META_UID):
		return str(pair.get_meta(META_UID, ""))
	return ""

static func ensure_uid(slotData) -> String:
	if slotData == null or not (slotData is Object):
		return ""
	var existing := get_uid(slotData)
	if existing != "":
		set_uid(slotData, existing)
		return existing
	var itemData = _item_data(slotData)
	var file := _item_file(itemData)
	if file.is_empty():
		return ""
	var u := "%s|%d|%d" % [file, Time.get_ticks_msec(), randi_range(100000, 999999)]
	set_uid(slotData, u)
	return u

static func set_uid(slotData, uid: String) -> void:
	if slotData == null or not (slotData is Object):
		return
	if _shared_resource(slotData):
		return
	slotData.set_meta(META_UID, uid)
	var pair = _paired(slotData)
	if pair != null:
		pair.set_meta(META_UID, uid)

static func get_plate(slotData) -> int:
	if slotData == null or not (slotData is Object):
		return 0
	if _shared_resource(slotData):
		return 0
	if slotData.has_meta(META_PLATE):
		return int(slotData.get_meta(META_PLATE, 0))
	var pair = _paired(slotData)
	if pair != null and pair.has_meta(META_PLATE):
		return int(pair.get_meta(META_PLATE, 0))
	return 0

static func set_plate(slotData, plate: int) -> void:
	if slotData == null or not (slotData is Object):
		return
	if _shared_resource(slotData):
		return
	slotData.set_meta(META_PLATE, plate)
	var pair = _paired(slotData)
	if pair != null:
		pair.set_meta(META_PLATE, plate)

# Returns all sidecar data as a Dictionary {uid, plate}
static func read(slotData) -> Dictionary:
	return {
		"uid": get_uid(slotData),
		"plate": get_plate(slotData)
	}

# Populate slotData from a sidecar dict (used by RTLStore population)
static func populate(slotData, data: Dictionary) -> void:
	if slotData == null:
		return
	if data.has("uid"):
		set_uid(slotData, str(data.get("uid", "")))
	if data.has("plate"):
		set_plate(slotData, int(data.get("plate", 0)))

# Clear slot metadata (called when item is removed/unequipped)
static func clear_slot(slotData) -> void:
	if slotData == null or not (slotData is Object):
		return
	if _shared_resource(slotData):
		return
	slotData.set_meta(META_UID, "")
	slotData.set_meta(META_PLATE, 0)
	var pair = _paired(slotData)
	if pair != null:
		pair.set_meta(META_UID, "")
		pair.set_meta(META_PLATE, 0)
