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
	t_bus_process_freeze()
	t_vehicle_unfreeze_clears_bus_audio()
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
	ck(lib.hook_names.has("bus-_physics_process"), "bus process hook registered")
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

func t_bus_process_freeze() -> void:
	var m = Main.new()
	var lib = FakeLib.new()
	m._lib = lib
	m._vehicles_on = false
	m._on_bus_process(0.016)
	ck(lib.skip_count == 0, "the bus tick runs vanilla while vehicle freeze is off")
	m._vehicles_on = true
	m._on_bus_process(0.016)
	ck(lib.skip_count == 1, "vehicle freeze skips the bus tick even without a caller")
	m.free()

func t_vehicle_unfreeze_clears_bus_audio() -> void:
	var m = Main.new()
	m._lib = FakeLib.new()
	m._bus_audio.append({"node": null, "volume_db": 0.0, "playing": false})
	m._bus_seen[1] = true
	m._on_vehicles_toggled(false)
	ck(m._bus_audio.is_empty(), "unfreezing clears the saved bus audio")
	ck(m._bus_seen.is_empty(), "unfreezing forgets seen buses")
	m.free()

func _sim_script() -> GDScript:
	var sc := GDScript.new()
	sc.source_code = "extends Node\nvar time: float = 1200.0\nvar day: int = 1\n"
	sc.reload()
	return sc

