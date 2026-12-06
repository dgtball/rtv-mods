extends RefCounted

const Log = preload("res://mods/RoadToLoot/RTLLog.gd")

const SIDECAR_PATH := "user://roadtoloot_moddata.json"
const SIDECAR_TMP := "user://roadtoloot_moddata.json.tmp"
const SIDECAR_VERSION := 4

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
	if v != SIDECAR_VERSION and v != 2 and v != 3:
		return {}
	var out: Dictionary = {}
	# Positional keys ("Nth item with this file") are not an identity: after a
	# reload a plain item can occupy that slot and inherit somebody else's roll.
	# v3+ carries the roll in Character.tres and by_uid, so those keys are only
	# read once from a v2 save, before its first v4 write.
	out["items"] = {}
	if v == 2 and parsed.get("items") is Dictionary:
		out["items"] = parsed["items"]
	# by_ft ("file|tier" -> list) is a file-and-tier guess, never an identity.
	# It was the last way a roll could jump between same-named items, so v4
	# drops it on read even for a v3 file.
	out["by_uid"] = _clean_by_uid(parsed.get("by_uid", {}))
	return out


# A uid starts with the item file (see RTLSidecar.ensure_uid). An entry whose
# key and "file" disagree is copied poison from another instance; drop it so it
# cannot stamp anything on this load.
func _clean_by_uid(raw) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	for k in raw.keys():
		var entry = raw[k]
		if not (entry is Dictionary):
			continue
		var uid := str(k)
		if uid == "":
			continue
		var file := str(entry.get("file", ""))
		if file != "" and uid.get_slice("|", 0) != file:
			continue
		out[uid] = entry
	return out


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
	var new_bu: Dictionary = bu.duplicate(true)
	new_bu[uid] = {"t": tier, "a": affixes.duplicate(true), "file": file}
	_write_sidecar_file({"v": SIDECAR_VERSION, "items": items_prev, "by_uid": new_bu})
