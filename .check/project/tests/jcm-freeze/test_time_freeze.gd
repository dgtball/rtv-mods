extends SceneTree

const Main = preload("res://mods/jcm-freeze/Main.gd")

class FakeLib:
	var skip_count := 0
	var hook_names: Array[String] = []

	func hook(name: String, _cb: Callable) -> int:
		hook_names.append(name)
		return 0

	func skip_super() -> void:
		skip_count += 1

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _init() -> void:
	t_toggle_controls_skip()
	t_hook_registered()
	print("")
	if fails == 0:
		print("Freeze time freeze tests passed")
		quit(0)
	else:
		print("Freeze time freeze tests failed: ", fails)
		quit(1)

func t_toggle_controls_skip() -> void:
	var m = Main.new()
	var lib = FakeLib.new()
	m._lib = lib
	m._paused = false
	m._on_simulation_process(0.016)
	ck(lib.skip_count == 0, "unpaused process runs vanilla")
	m._on_time_scale_toggled(true)
	ck(m._time_on, "toggle callback turns gate on")
	m._on_simulation_process(0.016)
	ck(lib.skip_count == 0, "gate alone does not skip vanilla")
	m._paused = true
	m._on_simulation_process(0.016)
	ck(lib.skip_count == 1, "paused process skips vanilla")
	m._paused = false
	m._on_simulation_process(0.016)
	ck(lib.skip_count == 1, "unpaused again runs vanilla")
	m.free()

func t_hook_registered() -> void:
	var m = Main.new()
	var lib = FakeLib.new()
	m._lib = lib
	m._register_hooks()
	ck(lib.hook_names.has("simulation-_process"), "simulation process hook registered")
	m.free()
