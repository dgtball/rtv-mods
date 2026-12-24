extends Node
const NPC_ID = "jcm-freeze.npc"
const VEHICLES_ID = "jcm-freeze.vehicles"
const TIME_ID = "jcm-freeze.time"
const PAUSE_ID = "jcm-freeze.pause"
const TIME_TAB = "World"
const TIME_SPEED_MIN := 1.0
const TIME_SPEED_MAX := 10.0
const TIME_SPEED_STEP := 0.5
static func matches_key(physical: int, logical: int, configured: int) -> bool:
	return configured > 0 and (physical == configured or logical == configured)
static func step_hhmm(shift: bool, ctrl: bool, alt: bool, meta: bool) -> int:
	if alt or meta:
		return 0
	if shift and ctrl:
		return 0
	if ctrl:
		return 2400
	if shift:
		return 1000
	return 100
static func pause_combo(ctrl: bool, shift: bool, alt: bool, meta: bool) -> bool:
	return ctrl and shift and not alt and not meta
static func step_message(amount: int, back: bool) -> String:
	var count := 1
	var unit := "hour"
	if amount == 1000:
		count = 10
		unit = "hours"
	elif amount == 2400:
		unit = "day"
	var verb := "rewound" if back else "advanced"
	return "Time %s %d %s" % [verb, count, unit]
static func input_allowed(in_text_field: bool, in_menu: bool, in_settings: bool, echo: bool) -> bool:
	return not (in_text_field or in_menu or in_settings or echo)
static func clamp_time_speed(value: float) -> float:
	return clampf(value, TIME_SPEED_MIN, TIME_SPEED_MAX)
static func hhmm_to_minutes(t: float) -> float:
	return floorf(t / 100.0) * 60.0 + fmod(floorf(t), 100.0) + fmod(t, 1.0)
static func minutes_to_hhmm(total: float) -> Dictionary:
	var day_inc := 0
	while total >= 1440.0:
		total -= 1440.0
		day_inc += 1
	while total < 0.0:
		total += 1440.0
		day_inc -= 1
	var h := int(floorf(total / 60.0))
	var m := total - float(h * 60)
	return {"time": float(h * 100) + m, "day_inc": day_inc}
var _lib = null
var _jcm = null
var _mcm = null
var _npc_on := false
var _vehicles_on := false
var _time_on := false
var _paused := false
var _time_speed := 1.0
var _bt_audio: Array = []
var _bt_seen: Dictionary = {}
var _heli_audio: Array = []
var _heli_seen: Dictionary = {}
var _police_audio: Array = []
var _police_seen: Dictionary = {}
var _bus_audio: Array = []
var _bus_seen: Dictionary = {}
func _ready() -> void:
	if not Engine.has_meta("RTVModLib"):
		push_warning("[Freeze] RTVModLib is not available; addon disabled")
		return
	var lib = Engine.get_meta("RTVModLib")
	if lib.get("_is_ready"):
		_on_lib_ready()
	else:
		lib.frameworks_ready.connect(_on_lib_ready)
func _on_lib_ready() -> void:
	if _lib != null:
		return
	_lib = Engine.get_meta("RTVModLib")
	_jcm = get_node_or_null("/root/jcm")
	if not _lib.has_mod("juuzoz-jcm") or _jcm == null \
			or not _jcm.has_method("supports_addon_api") or not _jcm.supports_addon_api("1.0"):
		push_warning("[Freeze] Freeze needs JCM 3.5.0 or newer; addon disabled")
		return
	if not _lib.has_method("skip_super"):
		push_warning("[Freeze] mod loader has no skip_super(); freeze disabled")
		return
	_jcm.register_toggle(NPC_ID, "AI", "Freeze NPC", false, _on_npc_toggled)
	_npc_on = _jcm.is_enabled(NPC_ID)
	_jcm.register_toggle(VEHICLES_ID, "AI", "Freeze Vehicle", false, _on_vehicles_toggled)
	_vehicles_on = _jcm.is_enabled(VEHICLES_ID)
	_jcm.register_toggle(PAUSE_ID, TIME_TAB, "Pause Time", false, _on_pause_toggled)
	_jcm.set_enabled(PAUSE_ID, false)
	_paused = false
	_jcm.register_toggle(TIME_ID, TIME_TAB, "Time Scale", false, _on_time_scale_toggled)
	_time_on = _jcm.is_enabled(TIME_ID)
	_register_hooks()
	_mcm = get_node_or_null("/root/jcmFreezeMCM")
	if _mcm != null and _mcm.has_signal("bindings_changed"):
		_mcm.bindings_changed.connect(_refresh_time_hint)
func _register_hooks() -> void:
	_try_hook("ai-_physics_process", _on_ai_process)
	_try_hook("btr-_physics_process", _on_btr_process)
	_try_hook("helicopter-_physics_process", _on_heli_process)
	_try_hook("police-_physics_process", _on_police_process)
	_try_hook("bus-_physics_process", _on_bus_process)
	_try_hook("simulation-_process", _on_simulation_process)
func _try_hook(name: String, cb: Callable) -> void:
	var id = _lib.hook(name, cb)
	if id == -1:
		push_warning("[Freeze] %s is owned by another mod; its freeze will not work" % name)
func _on_npc_toggled(enabled: bool) -> void:
	_npc_on = enabled
	_toast("NPCs frozen" if enabled else "NPCs unfrozen")
func _on_vehicles_toggled(enabled: bool) -> void:
	_vehicles_on = enabled
	if not enabled:
		_restore_btr()
		_restore_heli()
		_restore_police()
		_restore_bus()
	_toast("Vehicles frozen" if enabled else "Vehicles unfrozen")
func _on_time_scale_toggled(enabled: bool) -> void:
	_time_on = enabled
	_refresh_time_hint()
	_refresh_speed_controls()
func _on_pause_toggled(enabled: bool) -> void:
	if _paused == enabled:
		return
	_paused = enabled
	_toast("Time paused" if enabled else "Time resumed")
func _toast(message: String, color: Color = Color.CYAN) -> void:
	var loader = get_node_or_null("/root/Loader")
	if loader != null and loader.has_method("Message"):
		loader.call("Message", message, color)
func _announce_time_step(amount: int, back: bool, rewind_changed_day: bool = false) -> void:
	_toast(step_message(amount, back), Color.CYAN)
	var loader = get_node_or_null("/root/Loader")
	if rewind_changed_day and loader != null and loader.has_method("UpdateProgression"):
		loader.call("UpdateProgression")
	var ui = null
	if _jcm != null:
		ui = _jcm.get("jcm_ui_instance")
	if ui != null and is_instance_valid(ui) and ui.has_method("refresh_time"):
		ui.call("refresh_time")
func _on_simulation_process(delta) -> void:
	if _paused:
		_lib.skip_super()
		return
	_apply_time_speed(delta)
func _apply_time_speed(delta: float) -> void:
	if not _time_on or delta <= 0.0 or _time_speed <= 1.0:
		return
	var sim = null
	if _lib != null:
		sim = _lib.get("_caller")
	if sim == null or not is_instance_valid(sim):
		sim = get_node_or_null("/root/Simulation")
	if sim == null or not is_instance_valid(sim):
		return
	var extra := (_time_speed - 1.0) * (1.0 / 6.0) * delta
	var total := hhmm_to_minutes(float(sim.get("time"))) + extra
	var conv: Dictionary = minutes_to_hhmm(total)
	sim.set("time", conv["time"])
	var day_inc: int = int(conv.get("day_inc", 0))
	if day_inc != 0:
		sim.set("day", int(sim.get("day")) + day_inc)
		var loader = get_node_or_null("/root/Loader")
		if loader != null and loader.has_method("UpdateProgression"):
			loader.call("UpdateProgression")
		var ui = null
		if _jcm != null:
			ui = _jcm.get("jcm_ui_instance")
		if ui != null and is_instance_valid(ui) and ui.has_method("refresh_time"):
			ui.call("refresh_time")
func _on_btr_process(_delta) -> void:
	if _vehicles_on:
		_silence_btr()
		_lib.skip_super()
func _on_heli_process(_delta) -> void:
	if _vehicles_on:
		_silence_heli()
		_lib.skip_super()
func _on_police_process(_delta) -> void:
	if _vehicles_on:
		_silence_police()
		_lib.skip_super()
func _silence_btr() -> void:
	var btr = _lib._caller
	if btr == null or not is_instance_valid(btr):
		return
	var key = btr.get_instance_id()
	if _bt_seen.has(key):
		return
	_bt_seen[key] = true
	_grab_players(btr, ["Audio/Idle", "Audio/Drive", "Audio/Road"], _bt_audio)
func _silence_heli() -> void:
	var heli = _lib._caller
	if heli == null or not is_instance_valid(heli):
		return
	var key = heli.get_instance_id()
	if _heli_seen.has(key):
		return
	_heli_seen[key] = true
	_grab_players(heli, ["Audio"], _heli_audio)
func _silence_police() -> void:
	var police = _lib._caller
	if police == null or not is_instance_valid(police):
		return
	var key = police.get_instance_id()
	if _police_seen.has(key):
		return
	_police_seen[key] = true
	_grab_players(police, ["Audio/Idle", "Audio/Drive", "Audio/Road", "Audio/Music_Exterior", "Audio/Music_Interior", "Audio/Siren"], _police_audio)
func _grab_players(owner: Node, paths: Array, bag: Array) -> void:
	for path in paths:
		var player = owner.get_node_or_null(path)
		if player == null:
			continue
		bag.append({"node": player, "volume_db": player.volume_db, "playing": player.playing})
		player.stop()
func _restore_btr() -> void:
	_restore_players(_bt_audio)
	_bt_audio.clear()
	_bt_seen.clear()
func _restore_heli() -> void:
	_restore_players(_heli_audio)
	_heli_audio.clear()
	_heli_seen.clear()
func _restore_police() -> void:
	_restore_players(_police_audio)
	_police_audio.clear()
	_police_seen.clear()
func _on_bus_process(_delta) -> void:
	if _vehicles_on:
		_silence_bus()
		_lib.skip_super()
func _silence_bus() -> void:
	var bus = _lib._caller
	if bus == null or not is_instance_valid(bus):
		return
	var key = bus.get_instance_id()
	if _bus_seen.has(key):
		return
	_bus_seen[key] = true
	_grab_players(bus, ["Audio/Idle", "Audio/Drive", "Audio/Road"], _bus_audio)
func _restore_bus() -> void:
	_restore_players(_bus_audio)
	_bus_audio.clear()
	_bus_seen.clear()
func _restore_players(bag: Array) -> void:
	for rec in bag:
		var player = rec["node"]
		if not is_instance_valid(player):
			continue
		player.volume_db = rec["volume_db"]
		if rec["playing"]:
			player.play()
func _on_ai_process(_delta) -> void:
	if _npc_on:
		_lib.skip_super()
func _input(event: InputEvent) -> void:
	if _jcm == null or _mcm == null:
		return
	if not (event is InputEventKey or event is InputEventMouseButton) or not event.pressed:
		return
	var gd = _jcm.get("gameData")
	if gd == null:
		return
	if not input_allowed(get_viewport().gui_get_focus_owner() is LineEdit, gd.menu, gd.settings, event.echo):
		return
	if _hotkey_pressed(event, "freezeNpcKey", _mcm.key_freeze_npc):
		_jcm.set_enabled(NPC_ID, not _jcm.is_enabled(NPC_ID))
		return
	if event is InputEventKey:
		var key_ev := event as InputEventKey
		var pause := matches_key(key_ev.physical_keycode, key_ev.keycode, _mcm.key_pause)
		if pause and pause_combo(key_ev.ctrl_pressed, key_ev.shift_pressed, key_ev.alt_pressed, key_ev.meta_pressed):
			_jcm.set_enabled(PAUSE_ID, not _jcm.is_enabled(PAUSE_ID))
			get_viewport().set_input_as_handled()
			return
		if not _time_on:
			return
		var back := matches_key(key_ev.physical_keycode, key_ev.keycode, _mcm.key_time_back)
		var forward := matches_key(key_ev.physical_keycode, key_ev.keycode, _mcm.key_time_forward)
		if back or forward:
			var amount := step_hhmm(key_ev.shift_pressed, key_ev.ctrl_pressed, key_ev.alt_pressed, key_ev.meta_pressed)
			if amount > 0:
				var sim = null
				var day_before := -1
				if back:
					sim = get_node_or_null("/root/Simulation")
					if sim != null:
						day_before = int(sim.get("day"))
				if back:
					_jcm.rewind_time(float(amount))
				else:
					_jcm.add_time(float(amount))
				var rewound_day := false
				if back and sim != null:
					rewound_day = int(sim.get("day")) != day_before
				_announce_time_step(amount, back, rewound_day)
				get_viewport().set_input_as_handled()
func _hotkey_pressed(event: InputEvent, action: String, fallback_keycode: int) -> bool:
	if InputMap.has_action(action):
		return event.is_action_pressed(action)
	return event is InputEventKey and not event.echo and event.physical_keycode == fallback_keycode
func _process(_delta) -> void:
	if get_node_or_null("/root/jcm") == null:
		return
	var scroll := _jcm_scroll_list()
	if scroll == null:
		return
	if not scroll.is_connected("child_entered_tree", Callable(self, "_on_jcm_child_entered")):
		scroll.child_entered_tree.connect(_on_jcm_child_entered)
func _on_jcm_child_entered(node: Node) -> void:
	if not (node is HBoxContainer):
		return
	var label := _find_time_scale_label(node)
	if label == null:
		return
	var scroll := _jcm_scroll_list()
	if scroll == null:
		return
	_ensure_speed_controls(scroll, node)
	_ensure_time_hint(scroll, node)
	_refresh_speed_controls()
	_refresh_time_hint()
func _refresh_time_hint() -> void:
	var scroll := _jcm_scroll_list()
	if scroll == null:
		return
	var text := _time_hint_text()
	var hint = scroll.get_node_or_null("JCMFreezeTimeHint")
	if hint != null:
		hint.text = text
		hint.visible = _time_on
	_refresh_speed_controls()
func _ensure_time_hint(scroll: Node, anchor: Node) -> void:
	if scroll.get_node_or_null("JCMFreezeTimeHint") != null:
		return
	var hint := Label.new()
	hint.name = "JCMFreezeTimeHint"
	hint.text = _time_hint_text()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.modulate = Color(0.8, 0.8, 0.8)
	hint.mouse_filter = Control.MOUSE_FILTER_PASS
	hint.visible = _time_on
	scroll.add_child(hint)
	var idx := anchor.get_index() + 1
	var speed = scroll.get_node_or_null("JCMFreezeTimeSpeed")
	if speed != null:
		idx = speed.get_index() + 1
	scroll.move_child(hint, idx)
func _ensure_speed_controls(scroll: Node, anchor: Node) -> void:
	if scroll.get_node_or_null("JCMFreezeTimeSpeed") != null:
		return
	var row := HBoxContainer.new()
	row.name = "JCMFreezeTimeSpeed"
	row.visible = _time_on
	var label := Label.new()
	label.name = "Label"
	label.text = "Time speed: %.1fx" % _time_speed
	label.custom_minimum_size = Vector2(140, 0)
	row.add_child(label)
	var slider := HSlider.new()
	slider.name = "Slider"
	slider.min_value = TIME_SPEED_MIN
	slider.max_value = TIME_SPEED_MAX
	slider.step = TIME_SPEED_STEP
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.set_value_no_signal(_time_speed)
	slider.value_changed.connect(_on_time_speed_changed)
	row.add_child(slider)
	scroll.add_child(row)
	scroll.move_child(row, anchor.get_index() + 1)
func _refresh_speed_controls() -> void:
	var scroll := _jcm_scroll_list()
	if scroll == null:
		return
	var row = scroll.get_node_or_null("JCMFreezeTimeSpeed")
	if row == null:
		return
	row.visible = _time_on
	var label = row.get_node_or_null("Label")
	if label is Label:
		label.text = "Time speed: %.1fx" % _time_speed
	var slider = row.get_node_or_null("Slider")
	if slider is HSlider:
		slider.set_value_no_signal(_time_speed)
func _on_time_speed_changed(value: float) -> void:
	_time_speed = clamp_time_speed(value)
	_refresh_speed_controls()
func _jcm_scroll_list() -> Node:
	var jcm = get_node_or_null("/root/jcm")
	if jcm == null:
		return null
	var ui = jcm.get("jcm_ui_instance")
	if ui == null or not is_instance_valid(ui):
		return null
	var scroll = ui.get("scroll_list")
	if scroll == null or not is_instance_valid(scroll):
		return null
	return scroll
func _find_time_scale_label(root: Node) -> Label:
	for child in root.get_children():
		if child is Label and child.text == "Time Scale":
			return child
	return null
func _time_hint_text() -> String:
	var text := "Time controls:\n"
	text += "Back or Forward  - 1 hour\n"
	text += "Shift + Back or Forward - 10 hours\n"
	text += "Ctrl + Back or Forward - 1 day\n"
	text += "Ctrl+Shift + Pause key  - freezes / unfreezes time\n"
	text += "Pause Time toggle  - same as the pause key\n"
	text += "Keys can be changed in MCM"
	return text
