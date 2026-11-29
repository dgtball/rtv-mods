extends SceneTree

const Main = preload("res://mods/jcm-freeze/Main.gd")

class FakeMCM:
	var key_time_back: Key = KEY_COMMA
	var key_time_forward: Key = KEY_PERIOD
	var key_pause: Key = KEY_Z

class FakeUI extends Node:
	var scroll_list: Node

class FakeJCM extends Node:
	var jcm_ui_instance: Node

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _init() -> void:
	await process_frame
	t_hint_text()
	t_injection_and_refresh()
	print("")
	if fails == 0:
		print("Freeze time hint tests passed")
		quit(0)
	else:
		print("Freeze time hint tests failed: ", fails)
		quit(1)

func make_stage() -> Array:
	var jcm = FakeJCM.new()
	jcm.name = "jcm"
	root.add_child(jcm)
	var ui = FakeUI.new()
	jcm.jcm_ui_instance = ui
	jcm.add_child(ui)
	var scroll = VBoxContainer.new()
	scroll.name = "ScrollList"
	ui.scroll_list = scroll
	ui.add_child(scroll)
	var m = Main.new()
	root.add_child(m)
	m._mcm = FakeMCM.new()
	return [m, jcm, scroll]

func drop_stage(parts: Array) -> void:
	for node in parts:
		if is_instance_valid(node):
			root.remove_child(node)
			node.free()

func add_time_scale_row(scroll: Node) -> Array:
	var row = HBoxContainer.new()
	var label = Label.new()
	label.text = "Time Scale"
	row.add_child(label)
	scroll.add_child(row)
	return [row, label]

func t_hint_text() -> void:
	var parts = make_stage()
	var m = parts[0]
	var back: String = OS.get_keycode_string(m._mcm.key_time_back)
	var forward: String = OS.get_keycode_string(m._mcm.key_time_forward)
	var pause: String = OS.get_keycode_string(m._mcm.key_pause)
	var expected := "Time controls: " + back + " / " + forward + " = 1 hour; Shift = 10 hours; Ctrl = 1 day.\n"
	expected += "Ctrl+Shift+" + pause + " or the Time Scale toggle freezes time. Keys can be changed in MCM."
	ck(m._time_hint_text() == expected, "hint lists all three configured keys")
	drop_stage(parts)

func t_injection_and_refresh() -> void:
	var parts = make_stage()
	var m: Node = parts[0]
	var scroll: Node = parts[2]
	m._process(0.016)
	var row_parts = add_time_scale_row(scroll)
	var row: Node = row_parts[0]
	var label: Label = row_parts[1]
	var hint = scroll.get_node_or_null("JCMFreezeTimeHint")
	ck(hint != null, "hint label inserted")
	ck(hint != null and hint.get_index() == row.get_index() + 1, "hint follows Time Scale row")
	ck(hint != null and hint.text == m._time_hint_text(), "hint shows current bindings")
	ck(label.tooltip_text == m._time_hint_text(), "toggle row gets the same hint as tooltip")
	m._on_jcm_child_entered(row)
	ck(scroll.get_child_count() == 2, "rebuild does not duplicate the hint")
	m._mcm.key_pause = KEY_S
	m._refresh_time_hint()
	ck(hint != null and hint.text == m._time_hint_text(), "rebind refreshes hint text")
	ck(label.tooltip_text == m._time_hint_text(), "rebind refreshes tooltip")
	drop_stage(parts)
