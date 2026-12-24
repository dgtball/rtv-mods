extends SceneTree

const Main = preload("res://mods/jcm-freeze/Main.gd")

class FakeGameData:
	var menu := false
	var settings := false

class FakeLib:
	var skip_count := 0

	func skip_super() -> void:
		skip_count += 1

class FakeJCM:
	var gameData = FakeGameData.new()
	var enabled: Dictionary = {}
	var callbacks: Dictionary = {}
	var add_calls: Array[float] = []
	var rewind_calls: Array[float] = []

	func register_toggle(id: String, _tab: String, _label: String, default_value := false, cb := Callable()) -> void:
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
	t_time_scale_does_not_freeze()
	t_pause_does_not_change_toggle()
	t_pause_outlives_gate()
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
	var lib = FakeLib.new()
	m._jcm = jcm
	m._mcm = mcm
	m._lib = lib
	jcm.register_toggle(Main.PAUSE_ID, Main.TIME_TAB, "Pause Time", false, m._on_pause_toggled)
	return [m, jcm, mcm, lib]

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
	ck(m._paused, "ctrl+shift+Z pauses time")
	ck(jcm.is_enabled(Main.PAUSE_ID), "the pause hotkey flips the pause toggle")
	ck(jcm.is_enabled(Main.TIME_ID), "pause does not change the Time Scale toggle")
	m._input(key_event(KEY_Z, true, true))
	ck(not m._paused, "ctrl+shift+Z unpauses time")
	m._on_time_scale_toggled(false)
	m._input(key_event(KEY_Z, true, true))
	ck(m._paused, "the pause key works while Time Scale is off")
	m._input(key_event(KEY_Z, true, true))
	ck(not m._paused, "and unpauses again while off")
	m._on_time_scale_toggled(true)
	m._input(key_event(KEY_Z))
	ck(not m._paused, "bare pause key does nothing")
	mcm.key_pause = KEY_S
	m._input(key_event(KEY_Z, true, true))
	ck(not m._paused, "old pause key is ignored")
	m._input(key_event(KEY_S, true, true))
	ck(m._paused, "ctrl+shift+S pauses after rebind")
	m._input(key_event(KEY_S, true, true))
	ck(not m._paused, "ctrl+shift+S unpauses after rebind")
	drop_main(m)

func t_time_scale_does_not_freeze() -> void:
	var parts = make_main()
	var m: Node = parts[0]
	var lib = parts[3]
	m._on_time_scale_toggled(true)
	m._on_simulation_process(0.016)
	ck(lib.skip_count == 0, "Time Scale alone never skips simulation")
	drop_main(m)

func t_pause_does_not_change_toggle() -> void:
	var parts = make_main()
	var m: Node = parts[0]
	var jcm = parts[1]
	m._on_time_scale_toggled(true)
	jcm.enabled[Main.TIME_ID] = true
	m._input(key_event(KEY_Z, true, true))
	ck(m._paused and jcm.is_enabled(Main.PAUSE_ID), "pause flips only its own toggle")
	ck(jcm.is_enabled(Main.TIME_ID), "Time Scale stays on")
	drop_main(m)

func t_pause_outlives_gate() -> void:
	var parts = make_main()
	var m: Node = parts[0]
	var lib = parts[3]
	m._on_time_scale_toggled(true)
	m._input(key_event(KEY_Z, true, true))
	m._on_simulation_process(0.016)
	ck(lib.skip_count == 1, "paused time skips simulation")
	m._on_time_scale_toggled(false)
	m._on_simulation_process(0.016)
	ck(lib.skip_count == 2, "pause keeps skipping after the gate is turned off")
	m._input(key_event(KEY_Z, true, true))
	ck(not m._paused, "the pause hotkey still works with the gate off")
	m._on_simulation_process(0.016)
	ck(lib.skip_count == 2, "unpausing with the gate off stops the skip")
	drop_main(m)

func t_shared_guard() -> void:
	var parts = make_main()
	var m: Node = parts[0]
	var jcm = parts[1]
	m._on_time_scale_toggled(true)
	jcm.gameData.menu = true
	m._input(key_event(KEY_COMMA))
	ck(jcm.rewind_calls.is_empty(), "menu blocks time keys")
	m._input(key_event(KEY_Z, true, true))
	ck(not m._paused, "menu blocks the pause key")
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
	ck(m._paused, "the pause key works while time scale is off")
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
