extends SceneTree

const NVG = preload("res://mods/ThermalVTK/VTKNVG.gd")

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

class FakeWorld extends Node:
	var shelter: bool = false
	var intro: bool = false
	var sunLight: DirectionalLight3D = null
	var moonLight: DirectionalLight3D = null
	var skyMaterial: ShaderMaterial = null

class TestNVG extends "res://mods/ThermalVTK/VTKNVG.gd":
	func _ready() -> void:
		pass

func _init() -> void:
	process_frame.connect(_run)

func _run() -> void:
	t_fixed_gain_follows_world()
	t_reset_keeps_simple_profile()
	t_refresh_now_is_stable()
	print("")
	if fails == 0:
		print("Daylight runtime tests passed")
		quit(0)
	else:
		print("Daylight runtime tests failed: ", fails)
		quit(1)

func _world() -> Dictionary:
	var old_map := root.get_node_or_null("Map")
	if old_map != null:
		old_map.free()
	var map := Node.new()
	map.name = "Map"
	root.add_child(map)
	var world := FakeWorld.new()
	world.name = "World"
	map.add_child(world)
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	world.add_child(we)
	var env := Environment.new()
	env.tonemap_exposure = 3.0
	we.environment = env
	var nvg := TestNVG.new()
	root.add_child(nvg)
	nvg.set_process(false)
	nvg._installed = true
	return {"map": map, "world": world, "env": env, "nvg": nvg}

func t_fixed_gain_follows_world() -> void:
	var w := _world()
	var nvg = w["nvg"]
	nvg.set_world = 1.7
	nvg._refresh_input_gain()
	ck(is_equal_approx(nvg._input_gain, 1.7), "simple profile uses world brightness as fixed gain")
	nvg.set_world = 2.5
	nvg._refresh_input_gain()
	ck(is_equal_approx(nvg._input_gain, 2.5), "fixed gain updates with world brightness")
	w["map"].free()

func t_reset_keeps_simple_profile() -> void:
	var w := _world()
	var nvg = w["nvg"]
	nvg.set_world = 1.4
	nvg._refresh_input_gain()
	nvg._reset_daylight()
	ck(is_equal_approx(nvg._input_gain, 1.4), "reset keeps fixed gain")
	w["map"].free()

func t_refresh_now_is_stable() -> void:
	var w := _world()
	var nvg = w["nvg"]
	nvg.set_world = 1.3
	nvg.refresh_daylight_now()
	ck(is_equal_approx(nvg._input_gain, 1.3), "refresh keeps fixed gain")
	w["map"].free()
