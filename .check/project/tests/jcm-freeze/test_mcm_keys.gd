extends SceneTree

const FreezeMCM = preload("res://mods/jcm-freeze/FreezeMCM.gd")

class LibStub extends RefCounted:
	func has_mod(_id: String) -> bool:
		return true

var fails := 0
var signal_count := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _on_bindings_changed() -> void:
	signal_count += 1

func _init() -> void:
	t_defaults()
	t_config_read()
	t_signal()
	t_keycode_types()
	t_registration_metadata()
	print("")
	if fails == 0:
		print("Freeze MCM keys tests passed")
		quit(0)
	else:
		print("Freeze MCM keys tests failed: ", fails)
		quit(1)

func t_defaults() -> void:
	var m = FreezeMCM.new()
	ck(m.key_time_back == KEY_COMMA, "time back defaults to comma")
	ck(m.key_time_forward == KEY_PERIOD, "time forward defaults to period")
	ck(m.key_pause == KEY_Z, "pause defaults to Z")

func t_config_read() -> void:
	var m = FreezeMCM.new()
	var cfg := ConfigFile.new()
	cfg.set_value("Keycode", "timeBackKey", {"value": KEY_X})
	cfg.set_value("Keycode", "timeForwardKey", {"value": KEY_B})
	cfg.set_value("Keycode", "pauseTimeKey", {"value": KEY_S})
	m._on_mcm_saved(cfg)
	ck(m.key_time_back == KEY_X, "time back reads config")
	ck(m.key_time_forward == KEY_B, "time forward reads config")
	ck(m.key_pause == KEY_S, "pause reads config")

func t_signal() -> void:
	var m = FreezeMCM.new()
	m.bindings_changed.connect(_on_bindings_changed)
	var cfg := ConfigFile.new()
	cfg.set_value("Keycode", "pauseTimeKey", {"value": KEY_S})
	m._on_mcm_saved(cfg)
	ck(signal_count == 1, "bindings_changed emitted once")

func t_keycode_types() -> void:
	var generated := ConfigFile.new()
	for id in ["freezeNpcKey", "timeBackKey", "timeForwardKey", "pauseTimeKey"]:
		generated.set_value("Keycode", id, {"name": id, "tooltip": "x", "default": 0, "default_type": "Key"})
	var target := ConfigFile.new()
	target.set_value("Keycode", "freezeNpcKey", {"type": "Key", "value": KEY_X})
	ck(FreezeMCM.add_missing_keycode_types(generated, target), "missing keycodes added")
	for id in ["timeBackKey", "timeForwardKey", "pauseTimeKey"]:
		ck(target.get_value("Keycode", id).has("type"), id + " has type")
	ck(target.get_value("Keycode", "freezeNpcKey")["value"] == KEY_X, "existing binding kept")
	ck(not FreezeMCM.add_missing_keycode_types(generated, target), "patch is idempotent")

func t_registration_metadata() -> void:
	DirAccess.make_dir_recursive_absolute("user://MCM")
	Engine.set_meta("RTVModLib", LibStub.new())
	var m = FreezeMCM.new()
	m._register()
	var generated: ConfigFile = m._mcm_config.CreateConfigFile()
	for id in ["freezeNpcKey", "timeBackKey", "timeForwardKey", "pauseTimeKey"]:
		var entry: Dictionary = generated.get_value("Keycode", id)
		ck(entry.has("category") and entry["category"] == "Hotkeys", id + " registered in Hotkeys")
	var pause: Dictionary = generated.get_value("Keycode", "pauseTimeKey")
	var mods: Dictionary = pause["default_modifiers"]
	ck(mods["control"] and mods["shift"], "pause keeps Ctrl+Shift defaults")
	ck(not mods["alt"] and not mods["meta"], "pause has no extra default modifiers")
	Engine.remove_meta("RTVModLib")
	m.free()
