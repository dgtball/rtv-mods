extends SceneTree

const Appl = preload("res://mods/RoadToLoot/RTLStatsApplicator.gd")
const Stats = preload("res://mods/RoadToLoot/RTLStats.gd")
const Pool = preload("res://mods/RoadToLoot/RTLPool.gd")
const Text = preload("res://mods/RoadToLoot/RTLText.gd")

class FakeItem extends Node:
	var slotData = null

class FakeProt extends Node:
	var protection: int = 0

class FakeSlotData extends Resource:
	var itemData = null

class FakeRig extends Node:
	var data = null
	var slotData = null
	var bullets := 0
	var hud := 0
	func UpdateBullets() -> void:
		bullets += 1
	func UpdateHUD() -> void:
		hud += 1

class FakeSlot extends Resource:
	var loot_affixes: Array = []
	var amount := 0
	var chamber := false
	var condition := 100.0
	var state := ""

class FakeLib extends RefCounted:
	var _caller = null
	var skipped := false
	func skip_super() -> void:
		skipped = true

class FakeGadget extends Node:
	var lightSlot = null

class FakeIface extends Node:
	var equipmentUI = null

class FakeGameData extends RefCounted:
	var temperature := -5.0
	var frostbite := true
	var bodyStamina := 100.0
	var armStamina := 100.0
	var energy := 100.0
	var hydration := 100.0
	var mental := 100.0
	var cat := 100.0
	var oxygen := 100.0
	var reputation := 0.0
	var health := 100.0
	var isDead := false
	var isTransitioning := false
	var isCaching := false

class FakeCharacter extends Node:
	var gameData = null

# Stand-ins for Interface.UpdateStats so the capacity hook can be exercised
# without the game: the vanilla pass is a plain function, the hook sequence is
# driven by the test.
class CarryCharacter extends Node:
	var overweight_calls: Array = []
	func Overweight(active: bool) -> void:
		overweight_calls.append(active)

class CarryGameData extends RefCounted:
	var overweight := false

class CarryIface extends Node:
	var baseCarryWeight := 10.0
	var currentInventoryCapacity := 0.0
	var currentInventoryWeight := 8.0
	var inventoryWeightPercentage := 0.0
	var inventoryCapacity: Label
	var equipmentCapacity: Label
	var inventoryWeight: Label
	var equipment = null
	var character = null
	var gameData = null
	func _init() -> void:
		inventoryCapacity = Label.new()
		equipmentCapacity = Label.new()
		inventoryWeight = Label.new()
		add_child(inventoryCapacity)
		add_child(equipmentCapacity)
		add_child(inventoryWeight)

# аффикс есть, счётчика патронов нет: pre обязан не сохранить снимок, post — не упасть
class FakeSlotNoCounter extends Resource:
	var loot_affixes: Array = [{"stat": "ammo_save", "value": 0.9, "unit": "pct"}]

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _make_slot(slot_data) -> Node:
	var slot := Node.new()
	var item := FakeItem.new()
	item.slotData = slot_data
	slot.add_child(item)
	return slot

func _fire(appl, rig, amount_before: int, amount_after: int, chamber_before: bool, chamber_after: bool) -> void:
	rig.slotData.amount = amount_before
	rig.slotData.chamber = chamber_before
	appl.on_fireevent_pre()
	rig.slotData.amount = amount_after
	rig.slotData.chamber = chamber_after
	appl.on_fireevent_post()

func _stats_of(groups: Array, name: String) -> Array:
	var out: Array = []
	for g in groups:
		if str(g["name"]) == name:
			for s in g["stats"]:
				out.append(str(s["stat"]))
	return out

func _carry_rig() -> Array:
	var iface := CarryIface.new()
	var char := CarryCharacter.new()
	var data := CarryGameData.new()
	iface.character = char
	iface.gameData = data
	iface.equipment = Node.new()
	iface.add_child(iface.equipment)
	iface.equipment.add_child(_make_slot({
		"itemData": {"type": "Clothing", "slots": ["Torso"], "capacity": 5.0, "insulation": 0.0},
		"loot_affixes": [{"stat": "capacity", "value": 9.0, "unit": "kg"}],
	}))
	iface.equipment.add_child(_make_slot({
		"itemData": {"type": "Clothing", "slots": ["Legs"], "capacity": 3.0, "insulation": 0.0},
		"loot_affixes": [{"stat": "capacity", "value": 8.0, "unit": "kg"}],
	}))
	var appl := Appl.new()
	var lib := FakeLib.new()
	lib._caller = iface
	appl._lib = lib
	return [iface, appl, lib, char]

# Mirrors the capacity part of Interface.UpdateStats: itemData.capacity plus
# baseCarryWeight. The test drives pre/post around it itself, which is what
# lets it insert a reentrant pass in the same window the async wrapper opens.
func _vanilla_capacity(iface) -> void:
	var capacity := 0.0
	for slot in iface.equipment.get_children():
		if slot.get_child_count() != 0:
			capacity += float(slot.get_child(0).slotData.itemData.get("capacity", 0.0))
	iface.currentInventoryCapacity = capacity + float(iface.baseCarryWeight)

func _init() -> void:
	# пустое или неподходящее снаряжение
	ck(Appl.totals_from_equipment(null).is_empty(), "null equipment -> empty")
	ck(Appl.totals_from_equipment({}).is_empty(), "non-node equipment -> empty")

	# --- effect groups: Vitality / Survival / Loot & Mobility из тоталов ---
	ck(Stats.effect_groups({}).is_empty(), "no affixes -> no effect groups")

	var vitality_groups: Array = Stats.effect_groups({
		"hit_damping": 0.1, "max_hp": 0.15, "regen": 0.05, "low_hp_regen": 0.1,
	})
	ck(vitality_groups.size() == 1, "vitality alone -> one group")
	ck(str(vitality_groups[0]["name"]) == "Vitality", "vitality group name is English")
	ck(_stats_of(vitality_groups, "Vitality") == ["hit_damping", "max_hp", "regen", "low_hp_regen"],
		"vitality members keep the design order")

	var survival_groups: Array = Stats.effect_groups({
		"insulation": 4.0, "frost_resistant": 1.0, "stamina_drain": 0.15,
		"thirst_drain": 0.1, "hunger_drain": 0.05, "mental_drain": 0.02, "noise": 0.2,
	})
	ck(survival_groups.size() == 1, "survival alone -> one group")
	ck(str(survival_groups[0]["name"]) == "Survival", "survival group name is English")
	ck(_stats_of(survival_groups, "Survival") == ["insulation", "frost_resistant", "stamina_drain", "thirst_drain", "hunger_drain", "mental_drain", "noise"],
		"survival members keep the design order")

	var loot_groups: Array = Stats.effect_groups({
		"capacity": 5.0, "extra_loot": 0.03, "sprint": 0.08, "walk_speed": 0.1,
	})
	ck(loot_groups.size() == 1, "loot and mobility alone -> one group")
	ck(str(loot_groups[0]["name"]) == "Loot & Mobility", "loot and mobility group name")
	ck(_stats_of(loot_groups, "Loot & Mobility") == ["capacity", "extra_loot", "sprint", "walk_speed"],
		"loot and mobility members keep design order")

	var groups: Array = Stats.effect_groups({
		"max_hp": 0.15, "regen": 0.05,
		"insulation": 4.0, "stamina_drain": 0.15, "noise": 0.2,
		"capacity": 5.0, "sprint": 0.08, "walk_speed": 0.1,
	})
	ck(groups.size() == 3, "mixed totals -> three groups")
	ck(str(groups[0]["name"]) == "Vitality", "group order: vitality first")
	ck(str(groups[1]["name"]) == "Survival", "group order: survival second")
	ck(str(groups[2]["name"]) == "Loot & Mobility", "group order: loot and mobility last")
	ck(_stats_of(groups, "Vitality") == ["max_hp", "regen"], "vitality keeps only applied members")
	ck(_stats_of(groups, "Survival") == ["insulation", "stamina_drain", "noise"], "survival keeps only applied members")
	ck(_stats_of(groups, "Loot & Mobility") == ["capacity", "sprint", "walk_speed"], "loot and mobility keeps only applied members")
	ck(absf(float(groups[0]["stats"][0]["value"]) - 0.15) < 0.001, "vitality value passes through: " + str(groups[0]["stats"][0]["value"]))
	ck(absf(float(groups[1]["stats"][0]["value"]) - 4.0) < 0.001, "survival value passes through: " + str(groups[1]["stats"][0]["value"]))
	ck(absf(float(groups[2]["stats"][0]["value"]) - 5.0) < 0.001, "loot value passes through: " + str(groups[2]["stats"][0]["value"]))

	# weapon affixes are not part of the summed groups: they are per-weapon
	var weapon_groups: Array = Stats.effect_groups({
		"damage": 0.2, "max_hp": 0.15,
	})
	ck(weapon_groups.size() == 1, "weapon affix creates no group of its own")
	ck(str(weapon_groups[0]["name"]) == "Vitality", "mixed totals land in their design groups")
	ck(_stats_of(weapon_groups, "Vitality") == ["max_hp"], "weapon affix is excluded from the members")

	ck(_stats_of(Stats.effect_groups({"protection": 2.0, "max_hp": 0.1}), "Vitality") == ["max_hp"],
		"protection is excluded from panel groups")
	ck(Stats.effect_groups({"battery_save": 0.9}).is_empty(), "battery_save is excluded from panel groups")

	var walk_groups: Array = Stats.effect_groups({"walk_speed": 0.1})
	ck(walk_groups.size() == 1, "walk speed alone -> one group")
	if walk_groups.size() > 0:
		ck(str(walk_groups[0]["name"]) == "Loot & Mobility", "walk speed lands in Loot & Mobility")
		ck(_stats_of(walk_groups, "Loot & Mobility") == ["walk_speed"], "walk speed group member")

	var affix_groups: Array = Stats.effect_groups([
		{"stat": "capacity", "value": 5.0, "unit": "kg"},
		{"stat": "capacity", "value": 10.0, "unit": "kg"},
	])
	ck(affix_groups.size() == 1, "affix array -> loot and mobility group")
	ck(_stats_of(affix_groups, "Loot & Mobility") == ["capacity"], "affix array sums capacity")
	ck(absf(float(affix_groups[0]["stats"][0]["value"]) - 15.0) < 0.001, "affix array sums to 15: " + str(affix_groups[0]["stats"][0]["value"]))

	var Panel := preload("res://mods/RoadToLoot/RTLAffixPanel.gd")
	var panel = Panel.new()
	var root: Control = panel.content_build_from_groups([], {"max_hp": 0.15}, null)
	var labels := []
	for n in root.find_children("*", "Label", true, false):
		labels.append(str(n.text))
	ck(labels.has("Regen"), "full panel shows Regen even at zero")
	ck(labels.has("Low HP Regen"), "full panel shows Low HP Regen even at zero")
	ck(not labels.has("Protection"), "full panel hides Protection")
	ck(not labels.has("Battery Save"), "full panel hides Battery Save")

	# обычный SlotData-словарь: одежда считается, оружие и пустой слот — нет
	var equipment := Node.new()
	equipment.add_child(_make_slot({
		"itemData": {"type": "Clothing", "slots": ["Torso"], "insulation": 50.0},
		"loot_affixes": [
			{"stat": "insulation", "value": 0.2, "unit": "pct"},
			{"stat": "capacity", "value": 5.0, "unit": "kg"},
			{"stat": "stamina_drain", "value": 0.1, "unit": "pct"},
			{"stat": "foo_stat", "value": 3.0, "unit": "flat"},
		],
	}))
	equipment.add_child(_make_slot({
		"itemData": {"type": "Weapon", "slots": ["Primary"]},
		"loot_affixes": [{"stat": "damage", "value": 0.2, "unit": "pct"}],
	}))
	equipment.add_child(Node.new())

	var totals: Dictionary = Appl.totals_from_equipment(equipment)
	ck(abs(totals.get("insulation", 0.0) - 10.0) < 0.001, "insulation = base 50 * 0.2")
	ck(abs(totals.get("capacity", 0.0) - 5.0) < 0.001, "capacity = 5")
	ck(abs(totals.get("stamina_drain", 0.0) - 0.1) < 0.001, "stamina_drain = 0.1")
	ck(not totals.has("damage"), "weapon affix does not leak into clothing")
	ck(not totals.has("foo_stat"), "stat outside the pool is ignored")

	# ресурс SlotData: аффиксы лежат только в метаданных (как после adopt)
	var slot_data := FakeSlotData.new()
	slot_data.itemData = {"type": "Clothing", "slots": ["Legs"], "insulation": 20.0}
	slot_data.set_meta("rtl_loot_affixes", [{"stat": "insulation", "value": 0.5, "unit": "pct"}])
	var meta_equipment := Node.new()
	meta_equipment.add_child(_make_slot(slot_data))
	var meta_totals: Dictionary = Appl.totals_from_equipment(meta_equipment)
	ck(abs(meta_totals.get("insulation", 0.0) - 10.0) < 0.001, "resource slot: meta affix 20 * 0.5")

	# два предмета складываются
	var pair := Node.new()
	pair.add_child(_make_slot({
		"itemData": {"type": "Clothing", "slots": ["Head"], "insulation": 0.0},
		"loot_affixes": [{"stat": "stamina_drain", "value": 0.05, "unit": "pct"}],
	}))
	pair.add_child(_make_slot({
		"itemData": {"type": "Clothing", "slots": ["Feet"], "insulation": 0.0},
		"loot_affixes": [{"stat": "stamina_drain", "value": 0.07, "unit": "pct"}],
	}))
	var pair_totals: Dictionary = Appl.totals_from_equipment(pair)
	ck(abs(pair_totals.get("stamina_drain", 0.0) - 0.12) < 0.001, "two items sum up")
	ck(abs(Stats.reduction_factor(pair_totals, "stamina_drain") - 0.88) < 0.001,
		"totals feed the drain factor")

	equipment.free()
	meta_equipment.free()
	pair.free()

	# --- ammo_save: возврат патрона в on_fireevent_post ---
	var appl := Appl.new()
	var lib := FakeLib.new()
	appl._lib = lib
	var rig := FakeRig.new()
	var slot := FakeSlot.new()
	rig.slotData = slot
	rig.data = {"damage": 10.0}
	lib._caller = rig

	# выстрел не потратил патрон (кулдаун/осечка) -> возврата нет
	slot.loot_affixes = [{"stat": "ammo_save", "value": 0.9, "unit": "pct"}]
	for i in 200:
		_fire(appl, rig, 100, 100, true, true)
	ck(slot.amount == 100, "no refund when the shot did not spend a round")

	# потратил -> возврат примерно в 90% случаев
	var refunds := 0
	for i in 400:
		_fire(appl, rig, 100, 99, true, true)
		if slot.amount == 100:
			refunds += 1
	ck(refunds >= 300, "ammo_save refunds ~90%% of 400 spent shots: " + str(refunds))
	ck(rig.bullets > 0, "UpdateBullets called on refund")
	ck(rig.hud > 0, "UpdateHUD called on refund")

	# болт: amount не меняется, патронник пустеет -> возврат в amount.
	# Считаем проки за серию, а не состояние после последнего выстрела:
	# одиночный промах в конце сделал бы проверку случайной.
	var bolt_refunds := 0
	for i in 50:
		_fire(appl, rig, 5, 5, true, false)
		if slot.amount == 6:
			bolt_refunds += 1
	ck(bolt_refunds >= 35, "manual bolt: chambered round refunded into amount: " + str(bolt_refunds))

	# без аффикса возврата нет
	slot.loot_affixes = []
	_fire(appl, rig, 30, 29, true, true)
	ck(slot.amount == 29, "no ammo_save: no refund")

	# повторный post без pre не возвращает второй патрон
	slot.loot_affixes = [{"stat": "ammo_save", "value": 0.9, "unit": "pct"}]
	var doubles := 0
	for i in 200:
		rig.slotData.amount = 100
		rig.slotData.chamber = true
		appl.on_fireevent_pre()
		rig.slotData.amount = 99
		appl.on_fireevent_post()
		var after_first: int = slot.amount
		appl.on_fireevent_post()
		if slot.amount != after_first:
			doubles += 1
	ck(doubles == 0, "repeated post without pre never refunds twice: " + str(doubles))

	# слот без полей счётчика не должен падать и не должен копить мету
	var bare := FakeSlotNoCounter.new()
	rig.slotData = bare
	appl.on_fireevent_pre()
	ck(not rig.has_meta("rtl_shot_pre"), "slot without amount/chamber: no snapshot stored")
	appl.on_fireevent_post()
	ck(not rig.has_meta("rtl_shot_pre"), "slot without amount/chamber does not crash the post hook")
	rig.slotData = slot

	# --- wear: теперь сопротивление, а не ускорение износа ---
	slot.loot_affixes = [{"stat": "wear", "value": 0.12, "unit": "pct"}]
	slot.amount = 30
	slot.chamber = true
	appl.on_fireevent_pre()
	ck(rig.has_meta("rtl_shot_pre"), "wear-only weapon snapshots the shot in pre")
	appl.on_fireevent_post()

	# выстрел без траты патрона: прочность не трогаем
	slot.loot_affixes = [{"stat": "wear", "value": 1.0, "unit": "pct"}]
	slot.condition = 100
	for i in 200:
		_fire(appl, rig, 30, 30, true, true)
	ck(slot.condition == 100, "wear does not roll when the dispatch spent no round: " + str(slot.condition))

	# потратил патрон: ваниль списала 1, wear возвращает её всегда при 100%
	var restored := 0
	for i in 200:
		slot.condition = 100
		rig.slotData.amount = 30
		rig.slotData.chamber = true
		appl.on_fireevent_pre()
		rig.slotData.amount = 29
		slot.condition = 99
		appl.on_fireevent_post()
		if slot.condition == 100:
			restored += 1
	ck(restored == 200, "wear restores the lost point at 100%: " + str(restored))

	# снимок не переживает post, вышедший по slotData == null
	slot.amount = 30
	slot.chamber = true
	appl.on_fireevent_pre()
	ck(rig.has_meta("rtl_shot_pre"), "pre stores the snapshot before a bailing post")
	rig.slotData = null
	appl.on_fireevent_post()
	rig.slotData = slot
	ck(not rig.has_meta("rtl_shot_pre"), "post clears the snapshot even when slotData is null")

	# --- гаджеты входят в общие тоталы, battery_save — нет ---
	var gear := Node.new()
	gear.add_child(_make_slot({
		"itemData": {"type": "Electronics", "slots": ["Time"], "insulation": 0.0},
		"loot_affixes": [
			{"stat": "extra_loot", "value": 0.03, "unit": "pct"},
			{"stat": "sanity_drain", "value": 0.05, "unit": "pct"},
			{"stat": "battery_save", "value": 0.9, "unit": "pct"},
		],
	}))
	gear.add_child(_make_slot({
		"itemData": {"type": "Electronics", "slots": ["Light"], "insulation": 0.0},
		"loot_affixes": [{"stat": "battery_save", "value": 0.9, "unit": "pct"}],
	}))
	var gear_totals: Dictionary = Appl.totals_from_equipment(gear)
	ck(absf(float(gear_totals.get("extra_loot", 0.0)) - 0.03) < 0.001, "gadget extra_loot is counted")
	ck(absf(float(gear_totals.get("mental_drain", 0.0)) - 0.05) < 0.001, "gadget mental_drain is counted from legacy sanity_drain")
	ck(not gear_totals.has("battery_save"), "battery_save stays out of the totals")
	gear.free()

	# --- battery_save: post режет только убыль ---
	var gadget := FakeGadget.new()
	var torch_slot := FakeSlot.new()
	torch_slot.loot_affixes = [{"stat": "battery_save", "value": 0.5, "unit": "pct"}]
	torch_slot.condition = 100
	gadget.lightSlot = _make_slot(torch_slot)
	lib._caller = gadget
	appl.on_consumption_pre(0.1)
	torch_slot.condition = 90
	appl.on_consumption_post(0.1)
	ck(absf(float(torch_slot.condition) - 95.0) < 0.001, "battery_save halves the drain: " + str(torch_slot.condition))

	# без аффикса убыль не трогаем
	torch_slot.loot_affixes = []
	appl.on_consumption_pre(0.1)
	torch_slot.condition = 80
	appl.on_consumption_post(0.1)
	ck(absf(float(torch_slot.condition) - 80.0) < 0.001, "no battery_save: drain untouched")

	# зарядка/рост condition не масштабируется
	torch_slot.loot_affixes = [{"stat": "battery_save", "value": 0.5, "unit": "pct"}]
	appl.on_consumption_pre(0.1)
	torch_slot.condition = 85
	appl.on_consumption_post(0.1)
	ck(absf(float(torch_slot.condition) - 85.0) < 0.001, "battery_save never slows a recharge")

	# плеер: слот берётся из equipmentUI.get_child(20)
	var iface_node := FakeIface.new()
	var ui := Node.new()
	for i in 21:
		ui.add_child(Node.new())
	var player_slot := FakeSlot.new()
	player_slot.loot_affixes = [{"stat": "battery_save", "value": 0.9, "unit": "pct"}]
	player_slot.condition = 100
	ui.get_child(20).add_child(FakeItem.new())
	ui.get_child(20).get_child(0).slotData = player_slot
	iface_node.equipmentUI = ui
	lib._caller = iface_node
	appl.on_consumption_pre(0.1)
	player_slot.condition = 90
	appl.on_consumption_post(0.1)
	ck(absf(float(player_slot.condition) - 99.0) < 0.001, "cassette drain comes from slot 20: " + str(player_slot.condition))
	iface_node.free()
	lib._caller = rig

	# --- aim_wobble: фактор пересчитывается только по смене rig или mark_dirty ---
	var wobble_appl := Appl.new()
	var wobble_slot := FakeSlot.new()
	wobble_slot.loot_affixes = [{"stat": "aim_wobble", "value": 0.5, "unit": "pct"}]
	var wobble_rig := FakeRig.new()
	wobble_rig.slotData = wobble_slot

	ck(absf(wobble_appl._aim_factor_for(wobble_rig) - 0.5) < 0.001,
		"aim factor comes from the weapon affix")
	wobble_slot.loot_affixes = [{"stat": "aim_wobble", "value": 0.1, "unit": "pct"}]
	ck(absf(wobble_appl._aim_factor_for(wobble_rig) - 0.5) < 0.001,
		"aim factor is cached while the rig is unchanged")
	wobble_appl.mark_dirty()
	ck(absf(wobble_appl._aim_factor_for(wobble_rig) - 0.9) < 0.001,
		"mark_dirty refreshes the aim factor")

	wobble_rig.free()
	wobble_appl.free()

	# --- battery_save: слот гаджета кэшируется до mark_dirty ---
	var cache_appl := Appl.new()
	var cache_lib := FakeLib.new()
	cache_appl._lib = cache_lib
	var cache_gadget := FakeGadget.new()
	var slot_a := FakeSlot.new()
	slot_a.loot_affixes = [{"stat": "battery_save", "value": 0.5, "unit": "pct"}]
	slot_a.condition = 100.0
	cache_gadget.lightSlot = _make_slot(slot_a)
	cache_lib._caller = cache_gadget

	cache_appl.on_consumption_pre(0.1)
	slot_a.condition = 90.0
	cache_appl.on_consumption_post(0.1)
	ck(absf(slot_a.condition - 95.0) < 0.001, "first drain is halved")

	var slot_b := FakeSlot.new()
	slot_b.loot_affixes = [{"stat": "battery_save", "value": 0.5, "unit": "pct"}]
	slot_b.condition = 100.0
	cache_gadget.lightSlot = _make_slot(slot_b)
	slot_a.condition = 100.0
	slot_b.condition = 100.0
	cache_appl.on_consumption_pre(0.1)
	slot_a.condition = 80.0
	slot_b.condition = 80.0
	cache_appl.on_consumption_post(0.1)
	ck(absf(slot_a.condition - 90.0) < 0.001, "cached slot is reused")
	ck(absf(slot_b.condition - 80.0) < 0.001, "replaced slot is ignored until dirty")

	cache_appl.mark_dirty()
	slot_b.condition = 100.0
	cache_appl.on_consumption_pre(0.1)
	slot_a.condition = 70.0
	slot_b.condition = 70.0
	cache_appl.on_consumption_post(0.1)
	ck(absf(slot_b.condition - 85.0) < 0.001, "mark_dirty refreshes the gadget slot")

	cache_gadget.free()
	cache_appl.free()

	# --- never_jam: replace-хук WeaponRig.Malfunction ---
	var rifle_slot := FakeSlot.new()
	rifle_slot.condition = 100
	rifle_slot.loot_affixes = [{"stat": "never_jam", "value": 1.0, "unit": "flag"}]
	rifle_slot.state = ""
	rig.slotData = rifle_slot
	lib.skipped = false
	ck(not appl._hook_weaponrig_malfunction(), "never_jam returns false (no jam)")
	ck(lib.skipped, "never_jam skips vanilla")
	rifle_slot.state = "Jammed"
	appl._hook_weaponrig_malfunction()
	ck(str(rifle_slot.state) == "", "a stale Jammed state is cleared")

	rifle_slot.condition = 0
	lib.skipped = false
	ck(not appl._hook_weaponrig_malfunction(), "broken weapon returns false from the hook")
	ck(not lib.skipped, "broken weapon falls through to vanilla")

	rifle_slot.condition = 50
	rifle_slot.loot_affixes = []
	lib.skipped = false
	appl._hook_weaponrig_malfunction()
	ck(not lib.skipped, "no affix: vanilla runs")

	# --- unbreakable: обход оборудования без зашитых индексов ---
	var durable := FakeSlot.new()
	durable.condition = 42.0
	durable.loot_affixes = [{"stat": "unbreakable", "value": 1.0, "unit": "flag", "base": -1.0}]
	var equip := Node.new()
	for i in 5:
		equip.add_child(Node.new())
	equip.add_child(_make_slot(durable))
	appl.freeze_equipment(equip)
	ck(absf(float(durable.condition) - 42.0) < 0.001, "freeze captures the drop value")
	ck(absf(float(durable.loot_affixes[0].get("base", -1.0)) - 42.0) < 0.001, "the base lives on the affix")
	durable.condition = 17.0
	appl.freeze_equipment(equip)
	ck(absf(float(durable.condition) - 42.0) < 0.001, "wear returns the condition to the base")
	durable.condition = 100.0
	appl.freeze_equipment(equip)
	ck(absf(float(durable.condition) - 100.0) < 0.001, "a repair is kept")
	ck(absf(float(durable.loot_affixes[0].get("base", -1.0)) - 100.0) < 0.001, "a repair raises the base")
	durable.condition = 55.0
	appl.freeze_equipment(equip)
	ck(absf(float(durable.condition) - 100.0) < 0.001, "after a repair the new base is the floor")
	var plain := FakeSlot.new()
	plain.condition = 30.0
	equip.add_child(_make_slot(plain))
	appl.freeze_equipment(equip)
	ck(absf(float(plain.condition) - 30.0) < 0.001, "an item without the affix is left alone")
	equip.free()

	# --- frost_resistant: не даёт ванили поднять обморожение ---
	var fr_appl := Appl.new()
	var fr_lib := FakeLib.new()
	fr_appl._lib = fr_lib
	var fr_char := FakeCharacter.new()
	var fr_data := FakeGameData.new()
	fr_char.gameData = fr_data
	fr_lib._caller = fr_char

	# аффикс надет: держим температуру на максимуме и сбрасываем флаг
	fr_appl._totals = {"frost_resistant": 1.0}
	fr_appl._dirty = false
	fr_appl.on_physics_process_pre(0.016)
	ck(absf(float(fr_data.temperature) - 100.0) < 0.001, "frost_resistant holds temperature at 100: " + str(fr_data.temperature))
	ck(not fr_data.frostbite, "frost_resistant clears an active frostbite")

	# ванильный зимний тик на улице: 6 с холода не должны сбить температуру к нулю
	for i in range(400):
		fr_appl.on_physics_process_pre(0.016)
		fr_data.set("temperature", float(fr_data.get("temperature")) - (0.016 / 5.0) * 1.0)
		if float(fr_data.get("temperature")) <= 0.0:
			fr_data.set("frostbite", true)
	ck(float(fr_data.temperature) > 90.0, "frost_resistant survives winter drain: " + str(fr_data.temperature))
	ck(not fr_data.frostbite, "frost_resistant keeps frostbite off through winter")

	# аффикс снят: ванильная температура и флаг не трогаются
	fr_data.temperature = -5.0
	fr_data.frostbite = true
	fr_appl._totals = {}
	fr_appl.on_physics_process_pre(0.016)
	ck(fr_data.temperature <= 0.0, "without frost_resistant temperature untouched")
	ck(fr_data.frostbite, "without frost_resistant frostbite untouched")

	fr_char.free()
	fr_appl.free()

	# --- character cluster: one pre/post pair scales all five ticks ---
	var tick_appl := Appl.new()
	var tick_lib := FakeLib.new()
	tick_appl._lib = tick_lib
	var tick_char := FakeCharacter.new()
	var tick_data := FakeGameData.new()
	tick_char.gameData = tick_data
	tick_lib._caller = tick_char
	tick_appl._totals = {
		"stamina_drain": 0.5, "hunger_drain": 0.5, "thirst_drain": 0.5,
		"mental_drain": 0.5, "regen": 20.0, "low_hp_regen": 10.0,
	}
	tick_appl._dirty = false

	ck(Callable(tick_appl, "on_physics_process_pre").get_argument_count() == 1,
		"physics pre takes delta")
	ck(Callable(tick_appl, "on_physics_process_post").get_argument_count() == 1,
		"physics post takes delta")

	tick_appl.on_physics_process_pre(0.1)
	tick_data.bodyStamina -= 10.0
	tick_data.armStamina -= 10.0
	tick_data.energy -= 10.0
	tick_data.hydration -= 10.0
	tick_data.mental -= 10.0
	tick_appl.on_physics_process_post(0.1)
	ck(absf(tick_data.bodyStamina - 95.0) < 0.001, "body stamina halved once")
	ck(absf(tick_data.armStamina - 95.0) < 0.001, "arm stamina halved once")
	ck(absf(tick_data.energy - 95.0) < 0.001, "energy halved once")
	ck(absf(tick_data.hydration - 95.0) < 0.001, "hydration halved once")
	ck(absf(tick_data.mental - 95.0) < 0.001, "mental halved once")
	ck(not tick_data.has_meta("rtl_tick_body"), "post consumes body snapshot")
	ck(not tick_data.has_meta("rtl_tick_energy"), "post consumes energy snapshot")

	# переход: ваниль не тикает, старые снимки не должны примениться позже
	tick_data.isTransitioning = true
	tick_appl.on_physics_process_pre(0.1)
	ck(not tick_data.has_meta("rtl_tick_body"), "transition does not snapshot")
	tick_data.energy -= 10.0
	tick_appl.on_physics_process_post(0.1)
	ck(absf(tick_data.energy - 85.0) < 0.001, "transition drain is untouched")
	tick_data.isTransitioning = false

	# реген живёт до клэмпа и не зависит от владельца Clamp
	tick_data.health = 25.0
	tick_data.isDead = false
	tick_appl.on_physics_process_pre(0.1)
	tick_data.health -= 5.0
	tick_appl._hook_character_clamp()
	ck(tick_lib.skipped, "our clamp skips the vanilla clamp")
	ck(absf(tick_data.health - 23.0) < 0.001,
		"regen runs before clamp: 20 + (20 + 10) * 0.1 = 23")
	ck(not tick_char.has_meta("rtl_tick_delta"), "clamp consumes tick delta")

	# --- walk speed: отдельный clothing-стат, не часть sprint ---
	var walk_ctrl := CharacterBody3D.new()
	var ws := GDScript.new()
	ws.source_code = "extends CharacterBody3D\nvar walkSpeed = 2.5\nvar sprintSpeed = 5.0\n"
	ws.reload()
	walk_ctrl.set_script(ws)
	get_root().add_child(walk_ctrl)
	var walk_appl := Appl.new()
	walk_appl._totals = {"walk_speed": 0.1}
	walk_appl._apply_walk(walk_ctrl)
	ck(absf(float(walk_ctrl.walkSpeed) - 2.75) < 0.001, "walk speed scales independently: " + str(walk_ctrl.walkSpeed))
	ck(absf(float(walk_ctrl.sprintSpeed) - 5.0) < 0.001, "walk speed does not touch sprint: " + str(walk_ctrl.sprintSpeed))
	walk_appl._totals = {}
	walk_appl._apply_walk(walk_ctrl)
	ck(absf(float(walk_ctrl.walkSpeed) - 2.5) < 0.001, "walk speed restores base: " + str(walk_ctrl.walkSpeed))
	walk_ctrl.free()
	walk_appl.free()

	tick_data.health = 25.0
	tick_appl._vitality_owned = false
	tick_appl.on_health_post(0.1)
	ck(absf(tick_data.health - 28.0) < 0.001, "fallback health post still regenerates")

	tick_char.free()
	tick_appl.free()

	# --- blocked_stats: только невзятые replace-хуки ---
	appl._noise_owned = true
	appl._never_jam_owned = true
	ck(appl.blocked_stats().is_empty(), "all replace hooks owned: nothing blocked")
	appl._noise_owned = false
	appl._never_jam_owned = false
	var blocked_now: Array = appl.blocked_stats()
	ck(blocked_now.has("noise"), "unowned noise is blocked")
	ck(blocked_now.has("never_jam"), "unowned never_jam is blocked")

	# --- non-void post hooks: callv adds _result, so the callback needs 2 args ---
	ck(Callable(appl, "on_platecheck_pre").get_argument_count() == 1, "plate pre takes 1 argument")
	ck(Callable(appl, "on_platecheck_post").get_argument_count() == 2, "plate post takes 1 argument + _result")
	ck(Callable(appl, "on_helmetcheck_pre").get_argument_count() == 1, "helmet pre takes 1 argument")
	ck(Callable(appl, "on_helmetcheck_post").get_argument_count() == 2, "helmet post takes 1 argument + _result")

	# --- protection: per-source, not global sum ---
	var prot_item := FakeProt.new()
	prot_item.protection = 1
	var prot_source := Node.new()
	prot_source.set_meta("rtl_loot_affixes", [{"stat": "protection", "value": 1.0, "unit": "flat"}])
	var other_source := Node.new()
	other_source.set_meta("rtl_loot_affixes", [{"stat": "protection", "value": 1.0, "unit": "flat"}])
	var appl2 := Appl.new()
	appl2.call("_stash_apply_protection", prot_item, prot_source)
	ck(int(prot_item.protection) == 2, "protection uses only its own source, not global sum")
	appl2.call("_restore_protection", prot_item)
	ck(int(prot_item.protection) == 1, "protection restores after per-source stash")
	prot_item.free()
	prot_source.free()
	other_source.free()
	appl2.free()

	# --- frame consumer: unbreakable presence is scanned only when dirty ---
	var empty_eq := Node.new()
	ck(not Appl.has_unbreakable(empty_eq), "no unbreakable in empty equipment")

	var ub_slot := _make_slot({
		"itemData": {"type": "Weapon", "slots": ["Primary"]},
		"loot_affixes": [{"stat": "unbreakable", "value": 1.0, "unit": "flag"}],
	})
	var ub_eq := Node.new()
	ub_eq.add_child(ub_slot)
	ck(Appl.has_unbreakable(ub_eq), "weapon unbreakable is found outside clothing totals")

	var ub_appl := Appl.new()
	ub_appl._unbreakable_present = true
	ub_appl._unbreakable_dirty = false
	ub_appl.mark_dirty()
	ck(ub_appl._dirty and ub_appl._unbreakable_dirty, "mark_dirty marks both totals and presence dirty")
	ub_appl.free()
	empty_eq.free()
	ub_eq.free()

	# --- capacity affix: hybrid (pre-bake + post fallback) ---
	var carry := _carry_rig()
	var c_iface = carry[0]
	var c_appl = carry[1]
	c_appl.on_updatestats_pre()
	_vanilla_capacity(c_iface)
	c_appl.on_updatestats_post(true)
	ck(absf(c_iface.currentInventoryCapacity - 35.0) < 0.001,
		"capacity affix is applied: " + str(c_iface.currentInventoryCapacity))
	ck(absf(c_iface.baseCarryWeight - 27.0) < 0.001,
		"pre bakes bonus into base carry: " + str(c_iface.baseCarryWeight))
	# Bare vanilla pass with no hooks keeps the baked value.
	_vanilla_capacity(c_iface)
	ck(absf(c_iface.currentInventoryCapacity - 35.0) < 0.001,
		"bare vanilla pass keeps baked capacity: " + str(c_iface.currentInventoryCapacity))
	# If the bake was lost during await, post still restores the bonus.
	c_iface.baseCarryWeight = 10.0
	_vanilla_capacity(c_iface)
	ck(absf(c_iface.currentInventoryCapacity - 18.0) < 0.001,
		"lost bake yields vanilla capacity: " + str(c_iface.currentInventoryCapacity))
	c_appl.on_updatestats_post(true)
	ck(absf(c_iface.currentInventoryCapacity - 35.0) < 0.001,
		"post restores capacity when bake was lost: " + str(c_iface.currentInventoryCapacity))
	ck(absf(float(c_iface.inventoryCapacity.text) - 35.0) < 0.05,
		"header shows the affix capacity: " + c_iface.inventoryCapacity.text)

	# Removing the affixes restores the vanilla total.
	for eq_slot in c_iface.equipment.get_children():
		eq_slot.get_child(0).slotData.loot_affixes = []
	c_appl.on_updatestats_pre()
	_vanilla_capacity(c_iface)
	c_appl.on_updatestats_post(true)
	ck(absf(c_iface.baseCarryWeight - 10.0) < 0.001,
		"base carry returns to vanilla when affixes are gone: " + str(c_iface.baseCarryWeight))
	ck(absf(c_iface.currentInventoryCapacity - 18.0) < 0.001,
		"capacity returns to vanilla when affixes are gone: " + str(c_iface.currentInventoryCapacity))
	c_iface.free()
	c_appl.free()
	carry[3].free()

	rig.free()
	appl.free()

	print("")
	if fails > 0:
		print("FAILED: %d" % fails)
		quit(1)
	else:
		print("tests passed")
		quit(0)
