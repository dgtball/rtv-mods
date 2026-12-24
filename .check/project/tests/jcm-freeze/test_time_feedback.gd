extends SceneTree

const Main = preload("res://mods/jcm-freeze/Main.gd")

class FakeGameData:
	var menu := false
	var settings := false

class FakeSimulation extends Node:
	var day := 5
	var time := 1200.0
	var weatherTime := 600.0

class FakeJCM:
	var gameData = FakeGameData.new()
	var enabled: Dictionary = {}
	var add_calls: Array[float] = []
	var rewind_calls: Array[float] = []
	var jcm_ui_instance = null
	var sim = null
	var loader = null

	func is_enabled(id: String) -> bool:
		return enabled.get(id, false)

	func set_enabled(id: String, value: bool) -> void:
		enabled[id] = value

	func add_time(amount: float) -> void:
		add_calls.append(amount)
		if sim == null:
			return
		var combined: float = sim.time + amount
		if combined >= 2400.0:
			sim.time = combined - 2400.0
			sim.day += 1
			sim.weatherTime -= amount
			if loader != null:
				loader.UpdateProgression()
		else:
			sim.time = combined
			sim.weatherTime -= amount

	func rewind_time(amount: float) -> void:
		rewind_calls.append(amount)
		if sim == null:
			return
		var combined: float = sim.time - amount
		if combined < 0.0:
			if sim.day > 1:
				sim.time = combined + 2400.0
				sim.day -= 1
				sim.weatherTime += amount
			else:
				sim.time = 0.0
		else:
			sim.time = combined
			sim.weatherTime += amount

class FakeMCM:
	var key_freeze_npc: Key = KEY_KP_4
	var key_time_back: Key = KEY_COMMA
	var key_time_forward: Key = KEY_PERIOD
	var key_pause: Key = KEY_Z

class FakeLoader extends Node:
	var messages: Array[String] = []
	var colors: Array[Color] = []
	var progression_count := 0
	var sim = null
	var day_label = null

	func Message(text: String, color: Color) -> void:
		messages.append(text)
		colors.append(color)

	func UpdateProgression() -> void:
		progression_count += 1
		if sim != null and day_label != null:
			day_label.text = "%02d" % sim.day

class FakeUI:
	var refresh_count := 0

	func refresh_time() -> void:
		refresh_count += 1

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _init() -> void:
	await process_frame
	t_message_text()
	t_step_feedback()
	t_rewind_day_refreshes_character_day()
	t_forward_day_refreshes_once()
	t_hour_steps_leave_progression_alone()
	t_rewind_at_day_one_is_safe()
	t_off_state_is_silent()
	t_ctrl_shift_time_key_is_silent()
	t_no_ui_is_safe()
	t_no_loader_is_safe()
	t_vehicle_toggle_toast()
	print("")
	if fails == 0:
		print("Freeze time feedback tests passed")
		quit(0)
	else:
		print("Freeze time feedback tests failed: ", fails)
		quit(1)

func make_stage() -> Array:
	var m = Main.new()
	root.add_child(m)
	var jcm = FakeJCM.new()
	var mcm = FakeMCM.new()
	var ui = FakeUI.new()
	var loader = FakeLoader.new()
	loader.name = "Loader"
	root.add_child(loader)
	jcm.jcm_ui_instance = ui
	m._jcm = jcm
	m._mcm = mcm
	m._on_time_scale_toggled(true)
	return [m, jcm, mcm, ui, loader]

func drop_stage(parts: Array) -> void:
	var m = parts[0]
	var loader = parts[4]
	if is_instance_valid(m):
		root.remove_child(m)
		m.free()
	if is_instance_valid(loader) and loader.get_parent() == root:
		root.remove_child(loader)
		loader.free()

func make_progression_stage(day: int, time: float) -> Array:
	var m = Main.new()
	root.add_child(m)
	var sim = FakeSimulation.new()
	sim.name = "Simulation"
	sim.day = day
	sim.time = time
	root.add_child(sim)
	var loader = FakeLoader.new()
	loader.name = "Loader"
	loader.sim = sim
	var label := Label.new()
	label.text = "%02d" % sim.day
	loader.day_label = label
	root.add_child(loader)
	var jcm = FakeJCM.new()
	jcm.sim = sim
	jcm.loader = loader
	jcm.jcm_ui_instance = FakeUI.new()
	var mcm = FakeMCM.new()
	m._jcm = jcm
	m._mcm = mcm
	m._on_time_scale_toggled(true)
	return [m, jcm, mcm, jcm.jcm_ui_instance, loader, sim, label]

func drop_progression_stage(parts: Array) -> void:
	var m = parts[0]
	var loader = parts[4]
	var sim = parts[5]
	if is_instance_valid(m):
		root.remove_child(m)
		m.free()
	if is_instance_valid(loader) and loader.get_parent() == root:
		root.remove_child(loader)
		loader.free()
	if is_instance_valid(sim) and sim.get_parent() == root:
		root.remove_child(sim)
		sim.free()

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

func t_message_text() -> void:
	ck(Main.step_message(100, false) == "Time advanced 1 hour", "forward hour message")
	ck(Main.step_message(1000, false) == "Time advanced 10 hours", "forward ten-hour message")
	ck(Main.step_message(2400, false) == "Time advanced 1 day", "forward day message")
	ck(Main.step_message(100, true) == "Time rewound 1 hour", "back hour message")
	ck(Main.step_message(1000, true) == "Time rewound 10 hours", "back ten-hour message")
	ck(Main.step_message(2400, true) == "Time rewound 1 day", "back day message")

func t_step_feedback() -> void:
	var parts = make_stage()
	var m: Node = parts[0]
	var jcm = parts[1]
	var ui = parts[3]
	var loader = parts[4]
	m._input(key_event(KEY_COMMA))
	m._input(key_event(KEY_PERIOD, false, true))
	m._input(key_event(KEY_COMMA, true))
	ck(jcm.rewind_calls == [100.0, 2400.0], "rewind calls are unchanged by feedback")
	ck(jcm.add_calls == [1000.0], "add calls are unchanged by feedback")
	ck(loader.messages == ["Time rewound 1 hour", "Time advanced 10 hours", "Time rewound 1 day"], "each step shows its own toast")
	var cyan := true
	for c in loader.colors:
		if c != Color.CYAN:
			cyan = false
	ck(cyan, "toasts use cyan")
	ck(ui.refresh_count == 3, "JCM time labels refresh after each step")
	drop_stage(parts)

func t_rewind_day_refreshes_character_day() -> void:
	var parts = make_progression_stage(5, 100.0)
	var m: Node = parts[0]
	var jcm = parts[1]
	var ui = parts[3]
	var loader = parts[4]
	var label = parts[6]
	m._input(key_event(KEY_COMMA, true))
	ck(jcm.rewind_calls == [2400.0], "day-back call reaches JCM")
	ck(jcm.sim.day == 4, "rewind crosses the day boundary")
	ck(loader.progression_count == 1, "rewind refreshes vanilla progression once")
	ck(label.text == "04", "Character/Events day label follows a rewound day")
	ck(ui.refresh_count == 1, "JCM day label still refreshes")
	drop_progression_stage(parts)

func t_forward_day_refreshes_once() -> void:
	var parts = make_progression_stage(1, 2300.0)
	var m: Node = parts[0]
	var jcm = parts[1]
	var loader = parts[4]
	var label = parts[6]
	m._input(key_event(KEY_PERIOD, true))
	ck(jcm.add_calls == [2400.0], "day-forward call reaches JCM")
	ck(jcm.sim.day == 2, "forward crosses the day boundary")
	ck(loader.progression_count == 1, "forward day refresh stays single")
	ck(label.text == "02", "Character/Events day label follows a forward day")
	drop_progression_stage(parts)

func t_hour_steps_leave_progression_alone() -> void:
	var parts = make_progression_stage(5, 1200.0)
	var m: Node = parts[0]
	var jcm = parts[1]
	var loader = parts[4]
	var label = parts[6]
	m._input(key_event(KEY_COMMA))
	m._input(key_event(KEY_PERIOD))
	ck(jcm.rewind_calls == [100.0] and jcm.add_calls == [100.0], "hour steps reach JCM")
	ck(loader.progression_count == 0, "hour steps do not refresh progression")
	ck(label.text == "05", "hour steps keep the day label")
	drop_progression_stage(parts)

func t_rewind_at_day_one_is_safe() -> void:
	var parts = make_progression_stage(1, 100.0)
	var m: Node = parts[0]
	var jcm = parts[1]
	var loader = parts[4]
	var label = parts[6]
	m._input(key_event(KEY_COMMA, true))
	ck(jcm.sim.day == 1, "rewind clamps at day one")
	ck(loader.progression_count == 0, "clamped rewind skips progression refresh")
	ck(label.text == "01", "day-one label stays put")
	drop_progression_stage(parts)

func t_off_state_is_silent() -> void:
	var parts = make_stage()
	var m: Node = parts[0]
	var jcm = parts[1]
	var ui = parts[3]
	var loader = parts[4]
	m._on_time_scale_toggled(false)
	m._input(key_event(KEY_COMMA))
	m._input(key_event(KEY_PERIOD, false, true))
	ck(jcm.rewind_calls.is_empty() and jcm.add_calls.is_empty(), "off state makes no time calls")
	ck(loader.messages.is_empty(), "off state shows no toast")
	ck(ui.refresh_count == 0, "off state does not refresh labels")
	drop_stage(parts)

func t_ctrl_shift_time_key_is_silent() -> void:
	var parts = make_stage()
	var m: Node = parts[0]
	var jcm = parts[1]
	var ui = parts[3]
	var loader = parts[4]
	m._input(key_event(KEY_COMMA, true, true))
	ck(jcm.rewind_calls.is_empty(), "ctrl+shift time key makes no rewind call")
	ck(loader.messages.is_empty(), "ctrl+shift time key shows no toast")
	ck(ui.refresh_count == 0, "ctrl+shift time key does not refresh labels")
	drop_stage(parts)

func t_no_ui_is_safe() -> void:
	var parts = make_stage()
	var m: Node = parts[0]
	var jcm = parts[1]
	var ui = parts[3]
	var loader = parts[4]
	jcm.jcm_ui_instance = null
	m._input(key_event(KEY_COMMA))
	ck(loader.messages == ["Time rewound 1 hour"], "toast survives a missing JCM UI")
	ck(ui.refresh_count == 0, "missing JCM UI skips the refresh")
	drop_stage(parts)

func t_no_loader_is_safe() -> void:
	var parts = make_stage()
	var m: Node = parts[0]
	var jcm = parts[1]
	var ui = parts[3]
	var loader = parts[4]
	root.remove_child(loader)
	loader.free()
	m._input(key_event(KEY_PERIOD))
	ck(jcm.add_calls == [100.0], "time step survives a missing Loader")
	ck(ui.refresh_count == 1, "JCM labels refresh without Loader")
	drop_stage(parts)

func t_vehicle_toggle_toast() -> void:
	var parts = make_stage()
	var m: Node = parts[0]
	var loader = parts[4]
	m._on_vehicles_toggled(true)
	ck(loader.messages == ["Vehicles frozen"], "freezing vehicles shows a toast")
	m._on_vehicles_toggled(false)
	ck(loader.messages == ["Vehicles frozen", "Vehicles unfrozen"], "unfreezing vehicles shows a toast")
	var cyan := true
	for c in loader.colors:
		if c != Color.CYAN:
			cyan = false
	ck(cyan, "vehicle toasts use cyan")
	drop_stage(parts)
