extends Node
# Урон от колючей проволоки по NPC. Ваниль держит только игрока: Character.RazorDamage
# и gameData.isRazor, а у AI нет ни состояния раны, ни системы кровотечения. Мод даёт
# прямой периодический урон NPC в razor-зоне без счёта убийств и без репутации.
# Скорость живёт в MCM: по умолчанию 3 HP/с, ползунок 1–5.
#
# Узел висит под /root/VTKUI (создаёт VTKFeatureHost). Зоны ищутся по Area3D с
# res://Scripts/Area.gd и type == "Razor"; NPC — по дочерней Area3D с mask 4096
# (слой ID-детектора): тело AI — StaticBody3D, и area_entered у Area3D<->Area3D
# надёжнее, чем body_entered (тот же приём, что в VTKMines).

const Log = preload("res://mods/VTK/VTKLog.gd")
const KC = preload("res://mods/VTK/VTKKillCounter.gd")
const ConfigRec = preload("res://mods/VTK/VTKConfig.gd")

const DETECTOR_NAME := "VTK_Razor_Detector"
const DETECTOR_GROUP := "VTKRazorDetector"
const DETECTION_HEIGHT := 1.5
const DETECTOR_MASK := 4096
# Godot посылает area_entered даже для уже пересекающихся зон, поэтому первые
# физические кадры после постановки детектора пропускаются: иначе NPC рядом с
# проволокой получил бы урон мгновенно.
const TRIGGER_GRACE_FRAMES := 2
const RAZOR_SCRIPT := "res://Scripts/Area.gd"
const RAZOR_TYPE := "Razor"
const TICK_SEC := 0.5

var _damage_rate: float = float(ConfigRec.DEFAULTS["npc_razorwire_dps"])
var _enabled := false
var _tick_accum := 0.0
# agent_iid -> {agent: Node, refs: int}
var _inside: Dictionary = {}

static func _is_razor_area(node: Node) -> bool:
	if node == null or not (node is Area3D):
		return false
	if str(node.get("type")) != RAZOR_TYPE:
		return false
	var sc = node.get_script()
	if sc == null:
		return false
	return str(sc.resource_path) == RAZOR_SCRIPT

func set_damage_rate(rate: float) -> void:
	_damage_rate = clampf(rate, float(ConfigRec.RAZOR_MIN_DPS), float(ConfigRec.RAZOR_MAX_DPS))

func set_enabled(v: bool) -> void:
	if v == _enabled:
		return
	_enabled = v
	_tick_accum = 0.0
	var tree := get_tree()
	if v:
		if tree != null and not tree.node_added.is_connected(_on_node_added):
			tree.node_added.connect(_on_node_added)
		_scan_existing()
	else:
		if tree != null and tree.node_added.is_connected(_on_node_added):
			tree.node_added.disconnect(_on_node_added)
		_remove_detectors()
		_inside.clear()

func _process(delta: float) -> void:
	if not _enabled or _inside.is_empty():
		return
	_tick_accum += delta
	if _tick_accum < TICK_SEC:
		return
	var ticks := int(_tick_accum / TICK_SEC)
	_tick_accum -= float(ticks) * TICK_SEC
	_apply_damage(float(ticks) * TICK_SEC * _damage_rate)

func _apply_damage(dmg: float) -> void:
	if dmg <= 0.0:
		return
	var gone: Array = []
	for iid in _inside.keys():
		var rec = _inside[iid]
		var agent = rec.get("agent", null)
		if agent == null or not is_instance_valid(agent):
			gone.append(iid)
			continue
		if not KC._is_agent(agent):
			gone.append(iid)
			continue
		if "dead" in agent and bool(agent.get("dead")):
			gone.append(iid)
			continue
		var hp = agent.get("health")
		if hp == null or not (hp is int or hp is float):
			continue
		var next_hp := float(hp) - dmg
		agent.set("health", next_hp)
		if next_hp <= 0.0 and not bool(agent.get("dead")) and agent.has_method("Death"):
			agent.call("Death", Vector3.ZERO, 10.0)
	for iid in gone:
		_inside.erase(iid)

func _scan_existing() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var start: Node = tree.current_scene
	if start == null:
		start = tree.root
	if start != null:
		_scan(start)

func _scan(node: Node) -> void:
	if _is_razor_area(node) and not node.has_node(DETECTOR_NAME):
		_attach(node)
	for c in node.get_children():
		_scan(c)

func _on_node_added(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if not _is_razor_area(node) or node.has_node(DETECTOR_NAME):
		return
	if node.is_inside_tree():
		_attach(node)
	else:
		_attach.call_deferred(node)

func _attach(area: Node) -> void:
	if area == null or not is_instance_valid(area) or not (area is Area3D):
		return
	if area.has_node(DETECTOR_NAME):
		return
	var detector := Area3D.new()
	detector.name = DETECTOR_NAME
	detector.collision_layer = 0
	detector.collision_mask = DETECTOR_MASK
	detector.monitoring = true
	detector.monitorable = false
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = _fit_radius(area)
	shape.height = DETECTION_HEIGHT
	cs.shape = shape
	cs.position = Vector3(0, DETECTION_HEIGHT * 0.5, 0)
	detector.add_child(cs)
	detector.add_to_group(DETECTOR_GROUP)
	area.add_child(detector)
	detector.set_meta("vtk_born", Engine.get_physics_frames())
	detector.area_entered.connect(_on_area_entered.bind(detector))
	detector.area_exited.connect(_on_area_exited.bind(detector))

# Радиус берётся из формы самой зоны, а не из константы: на Bridge это
# BoxShape3D, а Cylinder подошёл бы только для круглых проволок.
static func _fit_radius(area: Area3D) -> float:
	for c in area.get_children():
		if c is CollisionShape3D and c.shape != null:
			var sh = c.shape
			if sh is BoxShape3D:
				var sx: float = abs(float(c.scale.x)) * float(sh.size.x)
				var sz: float = abs(float(c.scale.z)) * float(sh.size.z)
				return clampf(maxf(sx, sz) * 0.5, 0.5, 4.0)
			if sh is CylinderShape3D:
				return clampf(float(sh.radius), 0.5, 4.0)
			if sh is SphereShape3D:
				return clampf(float(sh.radius), 0.5, 4.0)
			if sh is CapsuleShape3D:
				return clampf(float(sh.radius), 0.5, 4.0)
	return 1.5

func _on_area_entered(agent_area: Node3D, detector: Area3D) -> void:
	if detector == null or not is_instance_valid(detector):
		return
	if Engine.get_physics_frames() - int(detector.get_meta("vtk_born", 0)) < TRIGGER_GRACE_FRAMES:
		return
	var agent := KC.agent_root(agent_area)
	if not KC._is_agent(agent):
		return
	if "dead" in agent and bool(agent.get("dead")):
		return
	var iid := agent.get_instance_id()
	if _inside.has(iid):
		_inside[iid]["refs"] = int(_inside[iid].get("refs", 0)) + 1
		return
	_inside[iid] = {"agent": agent, "refs": 1}

func _on_area_exited(agent_area: Node3D, _detector: Area3D) -> void:
	var agent := KC.agent_root(agent_area)
	if agent == null or not is_instance_valid(agent):
		return
	var iid := agent.get_instance_id()
	if not _inside.has(iid):
		return
	var refs := int(_inside[iid].get("refs", 1)) - 1
	if refs <= 0:
		_inside.erase(iid)
	else:
		_inside[iid]["refs"] = refs

func _remove_detectors() -> void:
	var tree := get_tree()
	if tree == null:
		return
	for det in tree.get_nodes_in_group(DETECTOR_GROUP):
		if det != null and is_instance_valid(det):
			det.queue_free()
