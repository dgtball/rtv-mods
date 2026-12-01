extends RefCounted

const META_UID := "rtl_uid"
const META_PLATE := "rtl_plate"

static func get_uid(slotData) -> String:
	if slotData == null:
		return ""
	if slotData.has_meta(META_UID):
		return str(slotData.get_meta(META_UID, ""))
	return ""

static func ensure_uid(slotData) -> String:
	if slotData == null:
		return ""
	if slotData.has_meta(META_UID):
		var u := str(slotData.get_meta(META_UID))
		if u != "":
			return u
	var itemData = _item_data(slotData)
	if itemData == null:
		return ""
	var file := _item_file(itemData)
	if file.is_empty():
		return ""
	var u := "%s|%d|%d" % [file, Time.get_ticks_msec(), randi_range(100000, 999999)]
	slotData.set_meta(META_UID, u)
	return u

static func _item_data(obj):
	if obj == null:
		return null
	if "itemData" in obj and obj.itemData != null:
		return obj.itemData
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

static func get_plate(slotData) -> int:
	if slotData == null:
		return 0
	if slotData.has_meta(META_PLATE):
		return int(slotData.get_meta(META_PLATE, 0))
	return 0

static func set_uid(slotData, uid: String) -> void:
	if slotData == null:
		return
	slotData.set_meta(META_UID, uid)

static func set_plate(slotData, plate: int) -> void:
	if slotData == null:
		return
	slotData.set_meta(META_PLATE, plate)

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
	if slotData == null:
		return
	slotData.set_meta(META_UID, "")
	slotData.set_meta(META_PLATE, 0)


