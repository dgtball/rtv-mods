extends SceneTree

const Main = preload("res://mods/jcm-freeze/Main.gd")

class FakeGameData:
	var menu := false
	var settings := false

class FakeLib extends RefCounted:
	var _is_ready := true
	var skip_count := 0
	var hook_names: Array[String] = []

	func has_mod(_id: String) -> bool:
		return true

	func hook(name: String, _cb: Callable) -> int:
		hook_names.append(name)
		return 0

	func skip_super() -> void:
		skip_count += 1

class FakeJCM extends Node:
	var gameData = FakeGameData.new()
	var enabled: Dictionary = {}
	var callbacks: Dictionary = {}
	var registered: Array = []
	var jcm_ui_instance = null

	func supports_addon_api(_v: String) -> bool:
		return true

	func register_toggle(id: String, tab: String, label: String, default_value := false, cb := Callable()) -> void:
		registered.append([id, tab, label])
		if not enabled.has(id):
			enabled[id] = default_value
		callbacks[id] = cb

	func is_enabled(id: String) -> bool:
		return enabled.get(id, false)

	func set_enabled(id: String, value: bool) -> void:
		if enabled.get(id, false) == value:
			return
		enabled[id] = value
		var cb = callbacks.get(id)
		if cb is Callable and cb.is_valid():
			cb.call(value)

class FakeMCM:
	var key_freeze_npc: Key = KEY_KP_4
	var key_time_back: Key = KEY_COMMA
	var key_time_forward: Key = KEY_PERIOD
	var key_pause: Key = KEY_Z

class FakeLoader extends Node:
	var messages: Array[String] = []

	func Message(text: String, _color: Color) -> void:
		messages.append(text)

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _init() -> void:
	await process_frame
	t_pause_toggle_registered()
	t_saved_pause_resets_on_start()
	t_hotkey_drives_toggle()
	t_ui_click_path()
	t_menu_blocks_pause_key()
	print("")
	if fails == 0:
		print("Freeze pause toggle tests passed")
		quit(0)
	else:
		print("Freeze pause toggle tests failed: ", fails)
		quit(1)

func make_ready_stage(preset_pause := false) -> Array:
	var jcm = FakeJCM.new()
	jcm.name = "jcm"
	if preset_pause:
		jcm.enabled[Main.PAUSE_ID] = true
	root.add_child(jcm)
	var loader = FakeLoader.new()
	loader.name = "Loader"
	root.add_child(loader)
	var lib = FakeLib.new()
	Engine.set_meta("RTVModLib", lib)
	var m = Main.new()
	root.add_child(m)
	m._mcm = FakeMCM.new()
	return [m, jcm, loader, lib]

func drop_ready_stage(parts: Array) -> void:
	Engine.remove_meta("RTVModLib")
	for node in parts:
		if node is Node and is_instance_valid(node) and (node as Node).get_parent() == root:
			root.remove_child(node)
			(node as Node).free()

func key_event(code: int, ctrl := false, shift := false, alt := false, meta := false) -> InputEventKey:
	var event := InputEventKey.new()
	event.pressed = true
	event.physical_keycode = code
	event.keycode = code
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	event.alt_pressed = alt
	event.meta_pressed = meta
	return event

func t_pause_toggle_registered() -> void:
	var parts = make_ready_stage()
	var m: Node = parts[0]
	var jcm = parts[1]
	var found := false
	for rec in jcm.registered:
		if rec[0] == Main.PAUSE_ID and rec[1] == Main.TIME_TAB and rec[2] == "Pause Time":
			found = true
	ck(found, "pause toggle registered on the World tab")
	ck(not m._paused, "game starts unpaused")
	ck(not jcm.is_enabled(Main.PAUSE_ID), "pause toggle starts off")
	drop_ready_stage(parts)

func t_saved_pause_resets_on_start() -> void:
	var parts = make_ready_stage(true)
	var m: Node = parts[0]
	var jcm = parts[1]
	var loader = parts[2]
	ck(not jcm.is_enabled(Main.PAUSE_ID), "a saved pause is cleared on start")
	ck(not m._paused, "the game starts with time running")
	ck(loader.messages.is_empty(), "the startup reset shows no toast")
	drop_ready_stage(parts)

func t_hotkey_drives_toggle() -> void:
	var parts = make_ready_stage()
	var m: Node = parts[0]
	var jcm = parts[1]
	var loader = parts[2]
	ck(not m._time_on, "the test runs with Time Scale off")
	m._input(key_event(KEY_Z, true, true))
	ck(jcm.is_enabled(Main.PAUSE_ID), "ctrl+shift+Z turns the pause toggle on")
	ck(m._paused, "the pause callback stops time")
	ck(loader.messages == ["Time paused"], "pausing shows its toast")
	m._input(key_event(KEY_Z, true, true))
	ck(not jcm.is_enabled(Main.PAUSE_ID), "ctrl+shift+Z turns the pause toggle off")
	ck(not m._paused, "the pause callback runs time again")
	ck(loader.messages == ["Time paused", "Time resumed"], "resuming shows its toast")
	drop_ready_stage(parts)

func t_ui_click_path() -> void:
	var parts = make_ready_stage()
	var m: Node = parts[0]
	var loader = parts[2]
	m._on_pause_toggled(true)
	ck(m._paused, "clicking the toggle pauses time")
	ck(loader.messages == ["Time paused"], "the click toast matches the hotkey toast")
	m._on_pause_toggled(false)
	ck(not m._paused, "clicking again resumes time")
	ck(loader.messages == ["Time paused", "Time resumed"], "both paths share one callback")
	drop_ready_stage(parts)

func t_menu_blocks_pause_key() -> void:
	var parts = make_ready_stage()
	var m: Node = parts[0]
	var jcm = parts[1]
	jcm.gameData.menu = true
	m._input(key_event(KEY_Z, true, true))
	ck(not m._paused, "the pause key is ignored while a menu is open")
	drop_ready_stage(parts)
