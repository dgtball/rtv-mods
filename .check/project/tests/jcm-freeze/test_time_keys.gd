extends SceneTree

const Main = preload("res://mods/jcm-freeze/Main.gd")

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _init() -> void:
	t_key_matching()
	t_step_amounts()
	t_pause_combo()
	t_input_guard()
	print("")
	if fails == 0:
		print("Freeze time keys tests passed")
		quit(0)
	else:
		print("Freeze time keys tests failed: ", fails)
		quit(1)

func t_key_matching() -> void:
	ck(Main.matches_key(KEY_COMMA, 0, KEY_COMMA), "physical comma matches")
	ck(Main.matches_key(0, KEY_PERIOD, KEY_PERIOD), "logical period matches")
	ck(not Main.matches_key(KEY_COMMA, KEY_COMMA, KEY_PERIOD), "different key rejected")
	ck(not Main.matches_key(KEY_COMMA, KEY_COMMA, 0), "unbound key rejected")

func t_step_amounts() -> void:
	ck(Main.step_hhmm(false, false, false, false) == 100, "bare key steps one hour")
	ck(Main.step_hhmm(true, false, false, false) == 1000, "shift steps ten hours")
	ck(Main.step_hhmm(false, true, false, false) == 2400, "ctrl steps one day")
	ck(Main.step_hhmm(true, true, false, false) == 0, "shift+ctrl rejected")
	ck(Main.step_hhmm(false, false, true, false) == 0, "alt rejected")
	ck(Main.step_hhmm(false, false, false, true) == 0, "meta rejected")

func t_pause_combo() -> void:
	ck(Main.pause_combo(true, true, false, false), "ctrl+shift pauses")
	ck(not Main.pause_combo(true, false, false, false), "ctrl alone rejected")
	ck(not Main.pause_combo(false, true, false, false), "shift alone rejected")
	ck(not Main.pause_combo(true, true, true, false), "alt rejected")
	ck(not Main.pause_combo(true, true, false, true), "meta rejected")

func t_input_guard() -> void:
	ck(Main.input_allowed(false, false, false, false), "plain key allowed")
	ck(not Main.input_allowed(true, false, false, false), "text field rejected")
	ck(not Main.input_allowed(false, true, false, false), "menu rejected")
	ck(not Main.input_allowed(false, false, true, false), "settings rejected")
	ck(not Main.input_allowed(false, false, false, true), "echo rejected")
