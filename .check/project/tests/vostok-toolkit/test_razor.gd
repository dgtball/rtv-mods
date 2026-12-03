extends SceneTree

const Razor = preload("res://mods/VTK/VTKRazor.gd")

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _init() -> void:
	process_frame.connect(_run)

func _run() -> void:
	t_is_razor_area()
	t_fit_radius()
	t_damage_ticks()
	t_damage_rate_setting()
	print("")
	if fails == 0:
		print("Razor tests passed")
		quit(0)
	else:
		print("Razor tests failed: ", fails)
		quit(1)

func t_is_razor_area() -> void:
	var a := Area3D.new()
	a.set("type", "Razor")
	var gs := GDScript.new()
	gs.source_code = "extends Area3D\nvar type := \"Razor\"\n"
	gs.resource_path = "res://Scripts/Area.gd"
	var err := gs.reload()
	if err == OK:
		a.set_script(gs)
		ck(Razor._is_razor_area(a), "Area.gd + Razor type -> razor")
		var b := Area3D.new()
		b.set("type", "HP")
		var gs2 := GDScript.new()
		gs2.source_code = "extends Area3D\nvar type := \"HP\"\n"
		gs2.resource_path = "res://Scripts/Area.gd"
		if gs2.reload() == OK:
			b.set_script(gs2)
			ck(not Razor._is_razor_area(b), "Area.gd + HP type -> not razor")
		else:
			ck(true, "skip HP typed script reload")
		b.free()
	else:
		ck(true, "skip script reload in this runtime")
	var c := Node3D.new()
	ck(not Razor._is_razor_area(c), "non-Area3D -> not razor")
	a.free()
	c.free()

func t_fit_radius() -> void:
	var area := Area3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 1.0, 1.0)
	cs.shape = box
	area.add_child(cs)
	var r := Razor._fit_radius(area)
	ck(is_equal_approx(r, 2.0), "box radius uses max XZ half-size")
	area.free()

class FakeAgent extends Node3D:
	var variant = null
	var dead := false
	var health := 10.0
	var death_calls := 0
	func Death(_dir = Vector3.ZERO, _force = 0.0) -> void:
		dead = true
		death_calls += 1

func t_damage_ticks() -> void:
	var razor := Razor.new()
	root.add_child(razor)
	var agent := FakeAgent.new()
	root.add_child(agent)
	var iid := agent.get_instance_id()
	razor._inside[iid] = {"agent": agent, "refs": 1}
	razor._enabled = true
	razor._apply_damage(2.5)
	ck(is_equal_approx(float(agent.health), 7.5), "damage reduces health")
	razor._apply_damage(20.0)
	ck(agent.dead, "lethal damage kills agent")
	ck(agent.death_calls == 1, "Death called once")
	razor.queue_free()
	agent.free()

# Ползунок MCM меняет скорость урона на уже работающем узле: тик обязан
# использовать текущее значение, а не константу из старой сборки.
func t_damage_rate_setting() -> void:
	var razor := Razor.new()
	root.add_child(razor)
	var agent := FakeAgent.new()
	root.add_child(agent)
	var iid := agent.get_instance_id()
	razor._inside[iid] = {"agent": agent, "refs": 1}
	razor._enabled = true
	razor.set_damage_rate(3.0)
	ck(is_equal_approx(float(razor._damage_rate), 3.0), "set_damage_rate stores 3.0")
	razor._process(0.5)
	ck(is_equal_approx(float(agent.health), 8.5), "3 HP/s removes 1.5 HP per 0.5 s tick")
	razor.set_damage_rate(1.0)
	razor._process(0.5)
	ck(is_equal_approx(float(agent.health), 8.0), "1 HP/s removes 0.5 HP per 0.5 s tick")
	razor.queue_free()
	agent.free()
