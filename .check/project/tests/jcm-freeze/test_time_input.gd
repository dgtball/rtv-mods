extends SceneTree

const Main = preload("res://mods/jcm-freeze/Main.gd")

class FakeGameData:
	var menu := false
	var settings := false

class FakeJCM:
	var gameData = FakeGameData.new()
	var enabled: Dictionary = {}
	var add_calls: Array[float] = []
	var rewind_calls: Array[float] = []

	func is_enabled(id: String) -> bool:
		return enabled.get(id, false)

	func set_enabled(id: String, value: bool) -> void:
		enabled[id] = value

	func add_time(amount: float) -> void:
		add_calls.append(amount)

	func rewind_time(amount: float) -> void:
		rewind_calls.append(amount)

class FakeMCM:
	var key_freeze_npc: Key = KEY_KP_4
	var key_time_back: Key = KEY_COMMA
	var key_time_forward: Key = KEY_PERIOD
	var key_pause: Key = KEY_Z

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _init() -> void:
	await process_frame
	t_time_steps()
	t_pause_rebind()
	t_shared_guard()
	t_time_scale_gate()
	t_npc_hotkey()
	print("")
	if fails == 0:
		print("Freeze time input tests passed")
		quit(0)
	else:
		print("Freeze time input tests failed: ", fails)
		quit(1)

func make_main() -> Array:
	var m = Main.new()
	root.add_child(m)
	var jcm = FakeJCM.new()
	var mcm = FakeMCM.new()
	m._jcm = jcm
	m._mcm = mcm
	return [m, jcm, mcm]

func drop_main(m: Node) -> void:
	root.remove_child(m)
	m.free()

func key_event(code: int, ctrl := false, shift := false, alt := false, meta := false, echo := false) -> InputEventKey:
	var event := InputEventKey.new()
	event.pressed = true
	event.physical_keycode = code
	event.keycode = code
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	event.alt_pressed = alt
	event.meta_pressed = meta
	event.echo = echo
	return event

func t_time_steps() -> void:
	var parts = make_main()
	var m: Node = parts[0]
	var jcm = parts[1]
	m._on_time_scale_toggled(true)
	m._input(key_event(KEY_COMMA))
	ck(jcm.rewind_calls == [100.0], "comma rewinds one hour")
	m._input(key_event(KEY_PERIOD, false, true))
	ck(jcm.add_calls == [1000.0], "shift + period adds ten hours")
	m._input(key_event(KEY_PERIOD, true))
	ck(jcm.add_calls == [1000.0, 2400.0], "ctrl + period adds one day")
	m._input(key_event(KEY_COMMA, true, true))
	ck(jcm.rewind_calls == [100.0], "ctrl+shift + time key does nothing")
	drop_main(m)

func t_pause_rebind() -> void:
	var parts = make_main()
	var m: Node = parts[0]
	var jcm = parts[1]
	var mcm = parts[2]
	m._on_time_scale_toggled(true)
	jcm.enabled[Main.TIME_ID] = true
	m._input(key_event(KEY_Z, true, true))
	ck(not jcm.is_enabled(Main.TIME_ID), "ctrl+shift+Z turns Time Scale off")
	m._on_time_scale_toggled(false)
	m._input(key_event(KEY_Z, true, true))
	ck(not jcm.is_enabled(Main.TIME_ID), "pause bind is ignored while off")
	jcm.enabled[Main.TIME_ID] = true
	m._on_time_scale_toggled(true)
	m._input(key_event(KEY_Z))
	ck(jcm.is_enabled(Main.TIME_ID), "bare pause key does nothing")
	mcm.key_pause = KEY_S
	m._input(key_event(KEY_Z, true, true))
	ck(jcm.is_enabled(Main.TIME_ID), "old pause key is ignored")
	m._input(key_event(KEY_S, true, true))
	ck(not jcm.is_enabled(Main.TIME_ID), "ctrl+shift+S unfreezes after rebind")
	drop_main(m)

func t_shared_guard() -> void:
	var parts = make_main()
	var m: Node = parts[0]
	var jcm = parts[1]
	m._on_time_scale_toggled(true)
	jcm.gameData.menu = true
	m._input(key_event(KEY_COMMA))
	ck(jcm.rewind_calls.is_empty(), "menu blocks time keys")
	jcm.gameData.menu = false
	jcm.gameData.settings = true
	m._input(key_event(KEY_PERIOD))
	ck(jcm.add_calls.is_empty(), "settings block time keys")
	jcm.gameData.settings = false
	m._input(key_event(KEY_COMMA, false, false, false, false, true))
	ck(jcm.rewind_calls.is_empty(), "echo blocks time keys")
	drop_main(m)

func t_time_scale_gate() -> void:
	var parts = make_main()
	var m: Node = parts[0]
	var jcm = parts[1]
	m._on_time_scale_toggled(false)
	m._input(key_event(KEY_COMMA))
	m._input(key_event(KEY_PERIOD, true))
	m._input(key_event(KEY_Z, true, true))
	ck(jcm.rewind_calls.is_empty(), "off state blocks time back")
	ck(jcm.add_calls.is_empty(), "off state blocks time forward")
	ck(not jcm.is_enabled(Main.TIME_ID), "off state blocks pause bind")
	m._input(key_event(KEY_KP_4))
	ck(jcm.is_enabled(Main.NPC_ID), "NPC hotkey still works while time binds are off")
	m._on_time_scale_toggled(true)
	m._input(key_event(KEY_COMMA))
	ck(jcm.rewind_calls == [100.0], "on state allows time back")
	drop_main(m)

func t_npc_hotkey() -> void:
	var parts = make_main()
	var m: Node = parts[0]
	var jcm = parts[1]
	m._input(key_event(KEY_KP_4))
	ck(jcm.is_enabled(Main.NPC_ID), "Numpad 4 still toggles NPC freeze")
	drop_main(m)
