extends RefCounted

const Log = preload("res://mods/RoadToLoot/RTLLog.gd")

const SIDECAR_PATH := "user://roadtoloot_moddata.json"
const SIDECAR_TMP := "user://roadtoloot_moddata.json.tmp"
const SIDECAR_VERSION := 3

var _sidecar_cached: Dictionary = {}
var _sidecar_cache_valid := false


func _write_sidecar_file(payload: Dictionary) -> bool:
	var f = FileAccess.open(SIDECAR_TMP, FileAccess.WRITE)
	if f == null:
		Log.warn("sidecar: cannot open " + SIDECAR_TMP)
		return false
	f.store_string(JSON.stringify(payload))
	f.close()
	var err := _replace(SIDECAR_TMP, SIDECAR_PATH)
	if err != OK:
		Log.warn("sidecar: replace failed (code " + str(err) + ")")
		_sidecar_invalidate()
		return false
	_sidecar_invalidate()
	return true


static func _replace(from_path: String, to_path: String) -> int:
	var g_from := ProjectSettings.globalize_path(from_path)
	var g_to := ProjectSettings.globalize_path(to_path)
	var err := DirAccess.rename_absolute(g_from, g_to)
	if err == OK:
		return OK
	DirAccess.remove_absolute(g_to)
	return DirAccess.rename_absolute(g_from, g_to)


func _sidecar_read() -> Dictionary:
	if not _sidecar_cache_valid:
		_sidecar_cached = _sidecar_parse()
		_sidecar_cache_valid = true
	# Read-only contract: callers must not mutate the returned dict.
	# Use duplicate(true) at the call site when a mutable copy is needed.
	return _sidecar_cached


func _sidecar_invalidate() -> void:
	_sidecar_cached = {}
	_sidecar_cache_valid = false


func _sidecar_parse() -> Dictionary:
	if not FileAccess.file_exists(SIDECAR_PATH):
		return {}
	var txt := FileAccess.get_file_as_string(SIDECAR_PATH)
	var parsed = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		Log.warn("sidecar: unreadable, ignoring")
		return {}
	var v := int(parsed.get("v", 0))
	if v != SIDECAR_VERSION and v != 2:
		return {}
	# Positional keys ("Nth item with this file") are not an identity: after a
	# reload a plain item can occupy that slot and inherit somebody else's roll.
	# v3 carries the roll in Character.tres and by_uid, so those keys are ignored.
	# v2 is still read once so an old save migrates before its next write.
	if v == SIDECAR_VERSION:
		parsed["items"] = {}
	if parsed.has("items") and parsed["items"] is Dictionary:
		var out := {}
		out["items"] = parsed["items"]
		if parsed.has("by_uid") and parsed["by_uid"] is Dictionary:
			out["by_uid"] = parsed["by_uid"]
		else:
			out["by_uid"] = {}
		if parsed.has("by_ft") and parsed["by_ft"] is Dictionary:
			out["by_ft"] = parsed["by_ft"]
		else:
			out["by_ft"] = {}
		return out
	if parsed.has("by_uid") and parsed["by_uid"] is Dictionary and parsed.has("items") and parsed["items"] is Dictionary:
		var out2 := {}
		out2["items"] = parsed["items"]
		out2["by_uid"] = parsed["by_uid"]
		out2["by_ft"] = parsed.get("by_ft", {})
		return out2
	return {}


func _sidecar_upsert_uid(uid: String, file: String, tier: int, affixes: Array) -> void:
	if uid == "" or file == "":
		return
	var prev := _sidecar_read()
	var bu = prev.get("by_uid", {})
	if not (bu is Dictionary):
		bu = {}
	var items_prev = prev.get("items", {})
	if not (items_prev is Dictionary):
		items_prev = {}
	var by_ft_prev = prev.get("by_ft", {})
	if not (by_ft_prev is Dictionary):
		by_ft_prev = {}
	var new_bu: Dictionary = bu.duplicate(true)
	new_bu[uid] = {"t": tier, "a": affixes.duplicate(true), "file": file}
	_write_sidecar_file({"v": SIDECAR_VERSION, "items": items_prev, "by_uid": new_bu, "by_ft": by_ft_prev})
