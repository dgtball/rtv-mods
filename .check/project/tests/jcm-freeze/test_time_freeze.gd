extends SceneTree

const Main = preload("res://mods/jcm-freeze/Main.gd")

class FakeLib:
	var skip_count := 0
	var hook_names: Array[String] = []
	var _caller = null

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
	t_time_speed_advances_time()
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

func t_time_speed_advances_time() -> void:
	var m = Main.new()
	var lib = FakeLib.new()
	m._lib = lib
	m._on_time_scale_toggled(true)
	m._time_speed = 2.0
	var sim := Node.new()
	sim.set_script(_sim_script())
	sim.set("time", 1200.0)
	sim.set("day", 1)
	root.add_child(sim)
	lib._caller = sim
	m._apply_time_speed(6.0)
	ck(is_equal_approx(float(sim.get("time")), 1201.0), "time speed advances sim time")
	ck(int(sim.get("day")) == 1, "day unchanged without rollover")
	lib._caller = null
	root.remove_child(sim)
	sim.free()
	m.free()

func _sim_script() -> GDScript:
	var sc := GDScript.new()
	sc.source_code = "extends Node\nvar time: float = 1200.0\nvar day: int = 1\n"
	sc.reload()
	return sc

