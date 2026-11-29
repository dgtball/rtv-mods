extends SceneTree

const FreezeMCM = preload("res://mods/jcm-freeze/FreezeMCM.gd")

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
