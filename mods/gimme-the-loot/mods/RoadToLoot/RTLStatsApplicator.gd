extends Node

# Applies RTL affix stats to the player, the equipped weapon and the gadget
# slots. Pre/post hooks carry the effect; the only replace hooks are noise,
# max HP and WeaponRig.Malfunction, each owned separately.
# The module is created and parented by RTLBoot, and registers itself in setup().

const Stats = preload("res://mods/RoadToLoot/RTLStats.gd")
const Store = preload("res://mods/RoadToLoot/RTLStore.gd")
const Category = preload("res://mods/RoadToLoot/RTLCategory.gd")

const IFACE_PATH := "/root/Map/Core/UI/Interface"
const CONTROLLER_PATH := "/root/Map/Core/Controller"

const META_BODY := "rtl_tick_body"
const META_ARM := "rtl_tick_arm"
const META_ENERGY := "rtl_tick_energy"
const META_HYDRATION := "rtl_tick_hydration"
const META_MENTAL := "rtl_tick_mental"
const META_TICK_DELTA := "rtl_tick_delta"

const META_SPRINT := "rtl_sprint_applied"
const META_WALK := "rtl_walk_applied"
const META_FIRE_RATE := "rtl_fire_rate_applied"
const META_WEAPON_BASE := "rtl_weapon_base"
const META_SHOT_PRE := "rtl_shot_pre"
const META_BATTERY_PRE := "rtl_battery_pre"
const META_HELMET_WEAR_PRE := "rtl_helmet_wear_pre"
const META_PLATE_WEAR_PRE := "rtl_plate_wear_pre"
const META_CARRIER_UNBREAKABLE := "rtl_unbreakable_carrier_base"
const META_BASE_CARRY := "rtl_base_carry"
const META_CARRY_APPLIED := "rtl_carry_applied"
const META_CAP_TOTAL := "rtl_capacity_total"
const META_INS_TOTAL := "rtl_insulation_total"

const RECOIL_FIELDS := ["horizontalRecoil", "verticalRecoil", "kick"]

var _lib = null
var _totals: Dictionary = {}
var _dirty := true
var _unbreakable_present: bool = false
var _unbreakable_dirty: bool = true
var _vitality_owned := false
var _noise_owned := false
var _never_jam_owned := false

# aim_wobble: weapon totals are re-read only when the rig or its slot changes,
# or when the equipment snapshot is rebuilt.
var _aim_rig = null
var _aim_rig_id := -1
var _aim_slot_id := -1
var _aim_factor := 1.0
var _aim_dirty := true

# Gadget slot lookup follows the caller identity; equipment rebuilds invalidate it.
var _gadget_caller_id: int = -1
var _gadget_resolved_slot = null
var _gadget_dirty := true

# Total of every clothing affix currently worn. Called from RTLBoot when the
# loader or the drop path changes the equipment; the interface post hook keeps
# it fresh in between.
func mark_dirty() -> void:
	_dirty = true
	_unbreakable_dirty = true
	_aim_dirty = true
	_gadget_dirty = true

func setup(lib) -> void:
	if lib == null:
		return
	_lib = lib
	_vitality_owned = (_lib.hook("character-clamp", Callable(self, "_hook_character_clamp"), -999) != -1)
	_lib.hook("character-_physics_process-pre", Callable(self, "on_physics_process_pre"), 1000)
	_lib.hook("character-_physics_process-post", Callable(self, "on_physics_process_post"), 1000)
	_lib.hook("character-overweight-pre", Callable(self, "on_overweight_pre"), 1000)
	if not _vitality_owned:
		_lib.hook("character-health-post", Callable(self, "on_health_post"), 1000)
	_lib.hook("interface-updatestats-pre", Callable(self, "on_updatestats_pre"), 1000)
	_lib.hook("interface-updatestats-post", Callable(self, "on_updatestats_post"), 1000)
	_lib.hook("interface-platecheck-pre", Callable(self, "on_platecheck_pre"), 1000)
	_lib.hook("interface-platecheck-post", Callable(self, "on_platecheck_post"), 1000)
	_lib.hook("interface-helmetcheck-pre", Callable(self, "on_helmetcheck_pre"), 1000)
	_lib.hook("interface-helmetcheck-post", Callable(self, "on_helmetcheck_post"), 1000)
	_lib.hook("lootcontainer-interact-post", Callable(self, "on_lootcontainer_interact_post"), 1000)
	# replace-hooks for Phase 2 (noise + vitality): owned separately; priority=-1 makes RTL first
	_noise_owned = (_lib.hook("sensor-playerheardetection", Callable(self, "_hook_sensor_playerheardetection"), -999) != -1)
	_lib.hook("weaponrig-fireevent-pre", Callable(self, "on_fireevent_pre"), 1000)
	_lib.hook("weaponrig-fireevent-post", Callable(self, "on_fireevent_post"), 1000)
	_lib.hook("weaponrig-fireinput-post", Callable(self, "on_fireinput_post"), 1000)
	_lib.hook("flashlight-consumption-pre", Callable(self, "on_consumption_pre"), 1000)
	_lib.hook("flashlight-consumption-post", Callable(self, "on_consumption_post"), 1000)
	_lib.hook("nvg-consumption-pre", Callable(self, "on_consumption_pre"), 1000)
	_lib.hook("nvg-consumption-post", Callable(self, "on_consumption_post"), 1000)
	_lib.hook("interface-casetteconsumption-pre", Callable(self, "on_consumption_pre"), 1000)
	_lib.hook("interface-casetteconsumption-post", Callable(self, "on_consumption_post"), 1000)
	_lib.hook("damage-_physics_process-post", Callable(self, "on_damage_physics_process_post"), 1000)
	_lib.hook("noise-_physics_process-post", Callable(self, "on_noise_physics_process_post"), 1000)
	_never_jam_owned = (_lib.hook("weaponrig-malfunction", Callable(self, "_hook_weaponrig_malfunction"), -999) != -1)

# Статы, чей replace-хук не достался RTL: метод уже занят другим модом, и ролл
# был бы пустышкой. RTLBoot передаёт этот список в Roll.build_affixes.
func blocked_stats() -> Array:
	var out: Array = []
	if not _noise_owned:
		out.append("noise")
	if not _never_jam_owned:
		out.append("never_jam")
	return out

# --- totals ---------------------------------------------------------------

# Pure shape for Stats.clothing_totals: item and slot are flattened to the
# plain dictionaries the helper reads, because Object.get() takes one argument
# and the helper uses Dictionary.get().
static func totals_from_equipment(equipment) -> Dictionary:
	var rows: Array = []
	if equipment == null or not (equipment is Object) or not equipment.has_method("get_children"):
		return Stats.clothing_totals(rows)
	for slot in equipment.get_children():
		if slot == null or not (slot is Node) or slot.get_child_count() == 0:
			continue
		var item = slot.get_child(0)
		if item == null or not ("slotData" in item):
			continue
		var slot_data = item.slotData
		if slot_data == null or not ("itemData" in slot_data):
			continue
		var item_data = slot_data.itemData
		if item_data == null:
			continue
		var cat: String = Category.of_item(item_data)
		if cat != Category.CLOTHING and cat != Category.GADGET:
			continue
		var aff: Array = Store.affixes(slot_data)
		var inherited: Array = inherited_plate_affixes(slot_data)
		if not inherited.is_empty():
			aff.append_array(inherited)
		rows.append({
			"item_data": {"insulation": _num(item_data.get("insulation"), 0.0)},
			"slot_data": {"loot_affixes": aff},
		})
	return Stats.clothing_totals(rows)

static func inherited_plate_affixes(rig_slot_data) -> Array:
	var out: Array = []
	if rig_slot_data == null or not ("nested" in rig_slot_data):
		return out
	var nested = rig_slot_data.nested
	if not (nested is Array):
		return out
	for itemData in nested:
		if itemData == null:
			continue
		if not ("type" in itemData) or str(itemData.type) != "Armor":
			continue
		var affixes: Array = Store.affixes(itemData)
		if affixes.is_empty():
			continue
		for a in affixes:
			if a is Dictionary:
				out.append(a.duplicate(true))
	return out

static func _num(value, fallback: float) -> float:
	if value == null:
		return fallback
	return float(value)

func _ensure_totals() -> Dictionary:
	if _dirty:
		_refresh_totals()
	return _totals

func _refresh_totals() -> void:
	_dirty = false
	var iface = _iface()
	if iface == null:
		_totals = {}
		return
	_totals = totals_from_equipment(iface.get("equipment"))

# --- character ticks ------------------------------------------------------

# Vanilla subtracts in one branch and regenerates in the other, so only a
# negative delta is scaled: a drain reduction must not slow recovery down.
func _scaled_tick(instance, meta_key: String, now: float, factor: float) -> float:
	if not instance.has_meta(meta_key):
		return now
	var before := float(instance.get_meta(meta_key))
	instance.remove_meta(meta_key)
	if factor >= 0.999:
		return now
	var diff := now - before
	if diff >= 0.0:
		return now
	return before + diff * factor

func _game_data(instance) -> Variant:
	if instance == null:
		return null
	return instance.get("gameData")

func _capture(data, meta_key: String, field: String) -> void:
	if data == null:
		return
	var value = data.get(field)
	if value != null:
		data.set_meta(meta_key, float(value))

static func _clear_tick_metas(instance, data) -> void:
	if data != null:
		for key in [META_BODY, META_ARM, META_ENERGY, META_HYDRATION, META_MENTAL]:
			if data.has_meta(key):
				data.remove_meta(key)
	if instance != null and instance.has_meta(META_TICK_DELTA):
		instance.remove_meta(META_TICK_DELTA)

func on_physics_process_pre(delta) -> void:
	var instance = _caller()
	var data = _game_data(instance)
	if data == null:
		return
	_clear_tick_metas(instance, data)
	if bool(data.get("isTransitioning")) or bool(data.get("isCaching")):
		return
	_capture(data, META_BODY, "bodyStamina")
	_capture(data, META_ARM, "armStamina")
	_capture(data, META_ENERGY, "energy")
	_capture(data, META_HYDRATION, "hydration")
	_capture(data, META_MENTAL, "mental")
	instance.set_meta(META_TICK_DELTA, float(delta))
	# frost-resistant: while worn, keep the character at full warmth so the
	# vanilla Temperature() cannot drain it back below freezing between frames.
	# Runs before Temperature in Character._physics_process; also clears an
	# already-active frostbite when the item was equipped after the player started
	# freezing. A floor of 1.0 was not enough: the winter tick drained it in ~6 s.
	var totals := _ensure_totals()
	if float(totals.get("frost_resistant", 0.0)) <= 0.0:
		return
	if float(data.get("temperature")) < 100.0:
		data.set("temperature", 100.0)
	if bool(data.get("frostbite")):
		data.set("frostbite", false)

func on_physics_process_post(_delta) -> void:
	var instance = _caller()
	var data = _game_data(instance)
	if data == null:
		return
	if bool(data.get("isTransitioning")) or bool(data.get("isCaching")):
		_clear_tick_metas(instance, data)
		return
	var totals := _ensure_totals()
	_apply_scaled_field(data, META_BODY, "bodyStamina", totals, "stamina_drain")
	_apply_scaled_field(data, META_ARM, "armStamina", totals, "stamina_drain")
	_apply_scaled_field(data, META_ENERGY, "energy", totals, "hunger_drain")
	_apply_scaled_field(data, META_HYDRATION, "hydration", totals, "thirst_drain")
	_apply_scaled_field(data, META_MENTAL, "mental", totals, "mental_drain")
	_clear_tick_metas(instance, data)

func _apply_scaled_field(data, meta_key: String, field: String, totals: Dictionary, stat: String) -> void:
	var factor := Stats.reduction_factor(totals, stat)
	var now := _scaled_tick(data, meta_key, float(data.get(field)), factor)
	data.set(field, now)

# Health runs before Clamp(), and death is already decided before the post hook,
# so a dead character is never healed back.
func _apply_health_regen(data, delta) -> void:
	if data == null:
		return
	var dead = data.get("isDead")
	if dead is bool and dead:
		return
	var totals := _ensure_totals()
	var rate := float(totals.get("regen", 0.0))
	if Stats.is_low_hp(float(data.get("health"))):
		rate += float(totals.get("low_hp_regen", 0.0))
	if rate <= 0.0:
		return
	data.set("health", minf(1000.0, float(data.get("health")) + rate * float(delta)))

func on_health_post(delta) -> void:
	_apply_health_regen(_game_data(_caller()), delta)

func on_overweight_pre(active) -> bool:
	if not active:
		return false
	var iface = _iface()
	if iface == null or not (iface is Object):
		return false
	var cap := float(iface.get("currentInventoryCapacity")) if "currentInventoryCapacity" in iface else 0.0
	var meta_cap := -1.0
	if iface.has_meta(META_CAP_TOTAL):
		meta_cap = float(iface.get_meta(META_CAP_TOTAL))
		cap = maxf(cap, meta_cap)
	var weight := float(iface.get("currentInventoryWeight")) if "currentInventoryWeight" in iface else 0.0
	var skip := cap > 0.0 and weight <= cap
	print("[GTL-OW] pre active=", active, " weight=", weight, " cap=", cap, " meta_cap=", meta_cap, " baseCarry=", iface.get("baseCarryWeight"), " skip=", skip)
	if skip:
		_lib.skip_super()
		return false
	return false

# --- capacity, insulation, sprint ----------------------------------------

func on_updatestats_pre(_updateLabels = null) -> void:
	var iface = _caller()
	if iface == null:
		return
	var current := float(iface.baseCarryWeight)
	var applied = iface.get_meta(META_CARRY_APPLIED) if iface.has_meta(META_CARRY_APPLIED) else null
	# Bake into baseCarryWeight so vanilla's own overweight check uses the real
	# capacity (prevents groan/spam when the bake survives the await). Post also
	# adds the bonus when the bake was lost during vanilla's await-physics_frame.
	var base := current
	if applied != null and absf(current - float(applied)) < 0.00001:
		base = float(iface.get_meta(META_BASE_CARRY)) if iface.has_meta(META_BASE_CARRY) else current
	var bonus := Stats.capacity_bonus(totals_from_equipment(iface.get("equipment")))
	print("[GTL-CAP] pre cur=", current, " base=", base, " bonus=", bonus, " baked_meta=", applied)
	if bonus > 0.0:
		iface.baseCarryWeight = base + bonus
		iface.set_meta(META_BASE_CARRY, base)
		iface.set_meta(META_CARRY_APPLIED, base + bonus)
	elif applied != null:
		iface.baseCarryWeight = base
		iface.remove_meta(META_BASE_CARRY)
		iface.remove_meta(META_CARRY_APPLIED)

func on_updatestats_post(updateLabels) -> void:
	var iface = _caller()
	if iface == null:
		return
	_dirty = false
	_unbreakable_dirty = true
	_aim_dirty = true
	_gadget_dirty = true
	_totals = totals_from_equipment(iface.get("equipment"))
	_apply_capacity(iface, updateLabels)
	_apply_insulation(iface)
	_apply_sprint()
	_apply_walk()

func _apply_capacity(iface, updateLabels) -> void:
	var bonus := Stats.capacity_bonus(_totals)
	var capacity := float(iface.currentInventoryCapacity)
	var applied = iface.get_meta(META_CARRY_APPLIED) if iface.has_meta(META_CARRY_APPLIED) else null
	var baked_survived := bonus > 0.0 and applied != null and absf(float(iface.baseCarryWeight) - float(applied)) < 0.00001
	if bonus > 0.0 and not baked_survived:
		capacity += bonus
		iface.currentInventoryCapacity = capacity
	if bonus > 0.0:
		iface.set_meta(META_CAP_TOTAL, capacity)
	elif iface.has_meta(META_CAP_TOTAL):
		iface.remove_meta(META_CAP_TOTAL)
	print("[GTL-CAP] post cap=", capacity, " weight=", iface.get("currentInventoryWeight"), " bonus=", bonus, " baked=", baked_survived, " baseCarry=", iface.get("baseCarryWeight"))
	if capacity <= 0.0:
		return
	var weight := float(iface.currentInventoryWeight)
	var data = _game_data(iface)
	var character = iface.get("character")
	if data != null and character != null and weight <= capacity:
		if data.get("overweight") == true:
			character.Overweight(false)
	if not updateLabels:
		return
	var percentage := weight / capacity
	iface.inventoryWeightPercentage = percentage
	iface.inventoryCapacity.text = str("%.1f" % capacity)
	iface.equipmentCapacity.text = str(int(round(capacity))) + "kg"
	if percentage > 1.0:
		iface.inventoryWeight.modulate = Color.RED
	elif percentage >= 0.5:
		iface.inventoryWeight.modulate = Color.YELLOW
	else:
		iface.inventoryWeight.modulate = Color.GREEN

func _apply_insulation(iface) -> void:
	var bonus := float(_totals.get("insulation", 0.0))
	if bonus <= 0.0:
		if iface.has_meta(META_INS_TOTAL):
			iface.remove_meta(META_INS_TOTAL)
		return
	var total := float(iface.currentEquipmentInsulation) + bonus
	iface.currentEquipmentInsulation = total
	iface.set_meta(META_INS_TOTAL, total)
	var multiplier := clampf(1.0 - total / 100.0, 0.0, 1.0)
	iface.insulationMultiplier = multiplier
	var character = iface.get("character")
	if character != null:
		character.insulation = multiplier
	if iface.get("equipmentInsulation") == null:
		return
	iface.equipmentInsulation.text = str(int(round(total)))
	if total <= 25.0:
		iface.equipmentInsulation.modulate = Color.RED
	elif total <= 50.0:
		iface.equipmentInsulation.modulate = Color.YELLOW
	else:
		iface.equipmentInsulation.modulate = Color.GREEN

# The controller has no reset pass of its own, so the applied value is stored
# next to the base it came from: a second pass over the same value is a no-op,
# a value written by someone else becomes the new base, and dropping the affix
# restores the original speed.
func _apply_sprint(controller = null) -> void:
	if controller == null:
		controller = _controller()
	if controller == null or not ("sprintSpeed" in controller):
		return
	_apply_speed(controller, "sprint", "sprintSpeed", META_SPRINT)

func _apply_walk(controller = null) -> void:
	if controller == null:
		controller = _controller()
	if controller == null or not ("walkSpeed" in controller):
		return
	_apply_speed(controller, "walk_speed", "walkSpeed", META_WALK)

func _apply_speed(controller, stat: String, field: String, meta_key: String) -> void:
	var factor := Stats.bonus_factor(_totals, stat)
	var current := float(controller.get(field))
	var applied = controller.get_meta(meta_key) if controller.has_meta(meta_key) else null
	if applied is Dictionary and absf(current - float(applied.get("scaled", -1.0))) < 0.00001:
		if factor <= 1.00001:
			controller.set(field, float(applied.get("base", current)))
			controller.remove_meta(meta_key)
		return
	if factor <= 1.00001:
		if applied is Dictionary:
			controller.remove_meta(meta_key)
		return
	var scaled := current * factor
	controller.set(field, scaled)
	controller.set_meta(meta_key, {"base": current, "scaled": scaled})

# --- weapon ---------------------------------------------------------------

func on_fireevent_pre() -> void:
	var rig = _caller()
	if rig == null:
		return
	var data = rig.get("data")
	var slot_data = rig.get("slotData")
	if data == null or slot_data == null:
		return
	var totals := Stats.weapon_totals({"loot_affixes": Store.affixes(slot_data)})
	var ammo_chance := Stats.ammo_save_chance(totals)
	var wear_chance := clampf(float(totals.get("wear", 0.0)), 0.0, 1.0)
	if ammo_chance > 0.0 or wear_chance > 0.0:
		var amt = slot_data.get("amount")
		var cham = slot_data.get("chamber")
		if amt != null and cham != null:
			var cond = slot_data.get("condition")
			rig.set_meta(META_SHOT_PRE, {
				"amount": int(amt),
				"chamber": bool(cham),
				"chance": ammo_chance,
				"wear": wear_chance,
				"condition": float(cond) if cond != null else -1.0,
			})
	var base: Dictionary = {}
	var damage_factor := Stats.damage_factor(totals, Stats.is_low_hp(_health(rig)))
	if absf(damage_factor - 1.0) > 0.00001 and "damage" in data:
		base["damage"] = float(data.get("damage"))
		data.set("damage", float(base["damage"]) * damage_factor)
	var recoil := Stats.reduction_factor(totals, "recoil")
	if recoil < 0.999:
		for field in RECOIL_FIELDS:
			if not (field in data):
				continue
			base[field] = float(data.get(field))
			data.set(field, float(base[field]) * recoil)
	if base.is_empty():
		return
	rig.set_meta(META_WEAPON_BASE, base)

# data is shared by every rig of the same weapon scene, so it is restored
# right after the shot instead of being left scaled.
func on_fireevent_post() -> void:
	var rig = _caller()
	if rig == null:
		return
	# The restore is optional: a weapon with only wear/ammo_save never sets this meta.
	if rig.has_meta(META_WEAPON_BASE):
		var base: Dictionary = rig.get_meta(META_WEAPON_BASE)
		rig.remove_meta(META_WEAPON_BASE)
		var data = rig.get("data")
		if data != null:
			for field in base.keys():
				data.set(field, base[field])
	var slot_data = rig.get("slotData")
	var pre = null
	if rig.has_meta(META_SHOT_PRE):
		pre = rig.get_meta(META_SHOT_PRE)
	rig.remove_meta(META_SHOT_PRE)
	if slot_data == null or not (pre is Dictionary):
		return
	var wtot := Stats.weapon_totals({"loot_affixes": Store.affixes(slot_data)})
	var wear := clampf(float(wtot.get("wear", 0.0)), 0.0, 1.0)
	var amt = slot_data.get("amount")
	var cham = slot_data.get("chamber")
	var spent := false
	if amt != null and cham != null:
		spent = Stats.shot_spent_round(int(pre.get("amount", 0)), int(amt), bool(pre.get("chamber", false)), bool(cham))
	# wear — шанс не потерять единицу прочности, которую ваниль только что списала.
	if spent and wear > 0.0 and "condition" in slot_data:
		var before := float(pre.get("condition", -1.0))
		var after := float(slot_data.condition)
		if before >= 0.0 and after < before and randf() < wear:
			slot_data.condition = before
	_ammo_save(rig, slot_data, pre)

func _ammo_save(rig, slot_data, pre) -> void:
	if not (pre is Dictionary):
		return
	if float(pre.get("chance", 0.0)) <= 0.0:
		return
	var amt = slot_data.get("amount")
	var cham = slot_data.get("chamber")
	if amt == null or cham == null:
		return
	if not Stats.shot_spent_round(int(pre.get("amount", 0)), int(amt), bool(pre.get("chamber", false)), bool(cham)):
		return
	if randf() >= float(pre.get("chance", 0.0)):
		return
	slot_data.amount = int(amt) + 1
	if rig.has_method("UpdateBullets"):
		rig.UpdateBullets()
	if rig.has_method("UpdateHUD"):
		rig.UpdateHUD()

# --- battery_save (flashlight, NVG, cassette player) -----------------------

# Слот батарейки у каждого вызывающего свой: Flashlight/NVG держат его полем,
# кассетный плеер лежит 21-м ребёнком equipmentUI.
func _gadget_slot(instance) -> Variant:
	if instance == null:
		return null
	var caller_id: int = instance.get_instance_id()
	if not _gadget_dirty and caller_id == _gadget_caller_id and _gadget_resolved_slot != null and is_instance_valid(_gadget_resolved_slot):
		return _gadget_resolved_slot
	_gadget_caller_id = caller_id
	_gadget_resolved_slot = _resolve_gadget_slot(instance)
	_gadget_dirty = false
	return _gadget_resolved_slot

func _resolve_gadget_slot(instance) -> Variant:
	if instance == null:
		return null
	if "lightSlot" in instance:
		return instance.get("lightSlot")
	if "NVGSlot" in instance:
		return instance.get("NVGSlot")
	var ui = null
	if "equipmentUI" in instance:
		ui = instance.get("equipmentUI")
	else:
		var iface = _iface()
		if iface != null:
			ui = iface.get("equipmentUI")
	if ui == null or not (ui is Object) or not ui.has_method("get_child"):
		return null
	if ui.get_child_count() <= 20:
		return null
	return ui.get_child(20)

func _gadget_slot_data(instance) -> Variant:
	var slot = _gadget_slot(instance)
	if slot == null or not (slot is Node) or slot.get_child_count() == 0:
		return null
	var item = slot.get_child(0)
	if item == null or not ("slotData" in item):
		return null
	return item.slotData

func on_consumption_pre(_delta) -> void:
	var instance = _caller()
	var sd = _gadget_slot_data(instance)
	if instance == null or sd == null or not ("condition" in sd):
		return
	instance.set_meta(META_BATTERY_PRE, float(sd.condition))

func on_consumption_post(_delta) -> void:
	var instance = _caller()
	if instance == null or not instance.has_meta(META_BATTERY_PRE):
		return
	var before := float(instance.get_meta(META_BATTERY_PRE))
	instance.remove_meta(META_BATTERY_PRE)
	var sd = _gadget_slot_data(instance)
	if sd == null or not ("condition" in sd):
		return
	var after := float(sd.condition)
	if after >= before:
		return
	var factor := Stats.battery_factor(Store.affixes(sd))
	if factor >= 0.999:
		return
	sd.condition = before + (after - before) * factor

# fireRate is a cooldown, so a fire-rate bonus divides it. Vanilla writes a fresh
# base only on the frames it fires, which is exactly what the stored pair detects.
func on_fireinput_post() -> void:
	var rig = _caller()
	if rig == null:
		return
	var current := float(rig.fireRate)
	var applied = rig.get_meta(META_FIRE_RATE) if rig.has_meta(META_FIRE_RATE) else null
	var slot_data = rig.get("slotData")
	var totals := Stats.weapon_totals({"loot_affixes": Store.affixes(slot_data)})
	var factor := Stats.bonus_factor(totals, "fire_rate")
	if applied is Dictionary and absf(current - float(applied.get("scaled", -1.0))) < 0.00001:
		if factor <= 1.00001:
			rig.fireRate = float(applied.get("base", current))
			rig.remove_meta(META_FIRE_RATE)
		return
	if factor <= 1.00001 or current <= 0.0:
		if applied is Dictionary:
			rig.remove_meta(META_FIRE_RATE)
		return
	var scaled := current / factor
	rig.fireRate = scaled
	rig.set_meta(META_FIRE_RATE, {"base": current, "scaled": scaled})


# --- protection (per-instance, temp mutate of shared ItemData) ---------------

const META_PROTECTION := "rtl_protection_base"

func on_platecheck_pre(_penetration) -> void:
	var iface = _caller()
	if iface == null or not (iface is Object) or not iface.has_method("get"):
		return
	var rigSlot = iface.get("equipmentUI")
	if rigSlot == null or not rigSlot.has_method("get_child"):
		return
	if rigSlot.get_child_count() < 8:
		return
	rigSlot = rigSlot.get_child(7)
	if rigSlot == null or not (rigSlot is Node) or rigSlot.get_child_count() == 0:
		return
	var rig_item = rigSlot.get_child(0)
	var sd = rig_item.slotData if "slotData" in rig_item else null
	if sd == null:
		return
	if not ("nested" in sd):
		return
	var nested = sd.nested
	if not (nested is Array):
		return
	for itemData in nested:
		_stash_apply_protection(itemData, itemData)
	if not ("condition" in sd):
		return
	var decisive = decisive_plate(nested, sd, int(_penetration))
	rig_item.set_meta(META_PLATE_WEAR_PRE, {"before": float(sd.condition), "source": decisive})

func on_platecheck_post(_penetration, _result) -> void:
	var iface = _caller()
	if iface == null or not iface.has_method("get"):
		return
	var rigSlot = iface.get("equipmentUI")
	if rigSlot == null or rigSlot.get_child_count() < 8:
		return
	rigSlot = rigSlot.get_child(7)
	if rigSlot == null or rigSlot.get_child_count() == 0:
		return
	var rig_item = rigSlot.get_child(0)
	var sd = rig_item.slotData if "slotData" in rig_item else null
	if sd == null or not ("nested" in sd):
		return
	var nested = sd.nested
	if not (nested is Array):
		return
	for itemData in nested:
		_restore_protection(itemData)
	_apply_wear_restore(rig_item, sd, META_PLATE_WEAR_PRE)

func on_helmetcheck_pre(_penetration) -> void:
	var iface = _caller()
	if iface == null or not iface.has_method("get"):
		return
	var equipmentUI = iface.get("equipmentUI")
	if equipmentUI == null or equipmentUI.get_child_count() < 9:
		return
	var helmetSlot = equipmentUI.get_child(8)
	if helmetSlot == null or not (helmetSlot is Node) or helmetSlot.get_child_count() == 0:
		return
	var item = helmetSlot.get_child(0)
	if item == null or not ("slotData" in item) or item.slotData == null:
		return
	if "condition" in item.slotData:
		item.set_meta(META_HELMET_WEAR_PRE, float(item.slotData.condition))
	var itemData = item.slotData.itemData
	_stash_apply_protection(itemData, item.slotData)

func on_helmetcheck_post(_penetration, _result) -> void:
	var iface = _caller()
	if iface == null or not iface.has_method("get"):
		return
	var equipmentUI = iface.get("equipmentUI")
	if equipmentUI == null or equipmentUI.get_child_count() < 9:
		return
	var helmetSlot = equipmentUI.get_child(8)
	if helmetSlot == null or helmetSlot.get_child_count() == 0:
		return
	var item = helmetSlot.get_child(0)
	if item == null or not ("slotData" in item) or item.slotData == null:
		return
	var itemData = item.slotData.itemData
	_restore_protection(itemData)
	_apply_wear_restore(item, item.slotData, META_HELMET_WEAR_PRE)

static func wear_should_restore(before: float, after: float, wear: float, roll: float) -> bool:
	return before >= 0.0 and after < before and wear > 0.0 and roll < wear

func _apply_wear_restore(item, slotData, meta_key: String, wear_source = null, roll: float = -1.0) -> bool:
	if item == null or slotData == null or not item.has_meta(meta_key):
		return false
	var meta = item.get_meta(meta_key)
	item.remove_meta(meta_key)
	var before := -1.0
	var src = wear_source if wear_source != null else slotData
	if meta is Dictionary:
		before = float(meta.get("before", -1.0))
		if wear_source == null and meta.has("source"):
			src = meta.get("source")
	elif meta is float or meta is int:
		before = float(meta)
	else:
		return false
	if not ("condition" in slotData):
		return false
	var after := float(slotData.condition)
	var wear := _source_wear(src)
	var r := roll if roll >= 0.0 else randf()
	if wear_should_restore(before, after, wear, r):
		slotData.condition = before
		return true
	return false

func _source_wear(source) -> float:
	var total := 0.0
	for affix in Store.affixes(source):
		if affix is Dictionary and str(affix.get("stat", "")) == "wear":
			total += float(affix.get("value", 0.0))
	return clampf(total, 0.0, 1.0)

static func decisive_plate(nested: Array, rig_sd, penetration: int):
	if rig_sd == null or not ("condition" in rig_sd):
		return null
	if int(rig_sd.condition) == 0:
		return null
	for itemData in nested:
		if itemData == null:
			continue
		if not ("type" in itemData) or str(itemData.type) != "Armor":
			continue
		if not ("protection" in itemData):
			continue
		var prot := int(itemData.protection)
		if prot >= penetration:
			return itemData
	return null

func _stash_apply_protection(itemData, source) -> void:
	if itemData == null or not (itemData is Object):
		return
	if itemData.has_meta(META_PROTECTION):
		return
	var bonus := _affix_protection_for_source(source)
	if bonus <= 0.0:
		# mark as visited so restore is a no-op
		itemData.set_meta(META_PROTECTION, {"base": -1.0})
		return
	if not ("protection" in itemData):
		return
	var before := float(itemData.protection)
	itemData.protection = int(round(before + bonus))
	itemData.set_meta(META_PROTECTION, {"base": before})

func _restore_protection(itemData) -> void:
	if itemData == null or not (itemData is Object):
		return
	if not itemData.has_meta(META_PROTECTION):
		return
	var m: Dictionary = itemData.get_meta(META_PROTECTION)
	itemData.remove_meta(META_PROTECTION)
	if m.has("base") and float(m.base) >= 0.0:
		if "protection" in itemData:
			itemData.protection = m.base if m.base is int else int(round(float(m.base)))

func _affix_protection_for_source(source) -> float:
	# Protection bonus comes only from the checked item's own affix source.
	# Helmet: source is the helmet SlotData. Nested plate: source is the nested
	# ItemData itself; current RTL flow does not stamp nested ItemData, so this
	# returns 0 unless rtl affix meta is present.
	var total := 0.0
	for affix in Store.affixes(source):
		if affix is Dictionary and str(affix.get("stat", "")) == "protection":
			total += float(affix.get("value", 0.0))
	return total

# --- extra_loot (extra loot on container open) ------------------------------

func on_lootcontainer_interact_post() -> void:
	var container = _caller()
	if container == null or not (container is Object):
		return
	# Interface lock state mirrors Evolve's guard
	var iface = null
	# attempt lock check via the same key Evolve uses
	if "locked" in container and bool(container.locked):
		return
	var totals := _ensure_totals()
	var chance := clampf(float(totals.get("extra_loot", 0.0)), 0.0, 1.0)
	if chance <= 0.0:
		return
	if randf() >= chance:
		return
	# replicate Evolve's random-item selection from container buckets
	var item_data = _random_container_item(container)
	if item_data == null:
		return
	if container.has_method("CreateLoot"):
		container.CreateLoot(item_data)

func _random_container_item(container) -> Variant:
	if container == null:
		return null
	var rarityRoll: int = randi_range(1, 30) if ("corpse" in container and bool(container.corpse)) else randi_range(1, 100)
	if (rarityRoll == 1 or rarityRoll == 100) and "legendaryBucket" in container:
		var lb = container.legendaryBucket
		if lb is Array and lb.size() > 0 and randi_range(1, 4) == 1:
			return lb.pick_random()
	if rarityRoll <= 5 and "rareBucket" in container:
		var rb = container.rareBucket
		if rb is Array and rb.size() > 0 and randi_range(1, 2) == 1:
			return rb.pick_random()
	if "commonBucket" in container:
		var cb = container.commonBucket
		if cb is Array and cb.size() > 0:
			return cb.pick_random()
	return null



# --- Phase 2 replace-hooks (noise + max HP) -----------------------------

func _hook_character_clamp() -> void:
	_lib.skip_super()
	var instance = _lib._caller
	if instance == null:
		return
	var totals := _ensure_totals()
	var max_health := 100.0 * float(Stats.bonus_factor(totals, "max_hp"))
	var game_data = instance.get("gameData")
	if game_data == null:
		return
	var delta := 0.0
	if instance.has_meta(META_TICK_DELTA):
		delta = float(instance.get_meta(META_TICK_DELTA))
		instance.remove_meta(META_TICK_DELTA)
	_apply_health_regen(game_data, delta)
	game_data.set("health", clampf(float(game_data.get("health")), 0.0, max_health))
	game_data.set("energy", clampf(float(game_data.get("energy")), 0.0, 100.0))
	game_data.set("hydration", clampf(float(game_data.get("hydration")), 0.0, 100.0))
	game_data.set("mental", clampf(float(game_data.get("mental")), 0.0, 100.0))
	game_data.set("temperature", clampf(float(game_data.get("temperature")), 0.0, 100.0))
	game_data.set("cat", clampf(float(game_data.get("cat")), 0.0, 100.0))
	game_data.set("bodyStamina", clampf(float(game_data.get("bodyStamina")), 0.0, 100.0))
	game_data.set("armStamina", clampf(float(game_data.get("armStamina")), 0.0, 100.0))
	game_data.set("oxygen", clampf(float(game_data.get("oxygen")), 0.0, 100.0))
	game_data.set("reputation", clampf(float(game_data.get("reputation")), 0.0, 100.0))

func _hook_sensor_playerheardetection() -> void:
	_lib.skip_super()
	var instance = _lib._caller
	if instance == null:
		return
	if not instance.has_method("PlayerValid") or not instance.PlayerValid():
		return
	var totals := _ensure_totals()
	var running_threshold := maxf(4.0, 20.0 * float(Stats.reduction_factor(totals, "noise")))
	var walking_threshold := maxf(4.0, 5.0 * float(Stats.reduction_factor(totals, "noise")))
	var game_data = instance.get("gameData")
	if game_data == null:
		return
	var player_distance: float = instance.global_position.distance_to(game_data.playerPosition)
	var owner = instance.get("owner")
	if (player_distance < running_threshold and game_data.isRunning) or (player_distance < walking_threshold and game_data.isWalking):
		if owner != null and owner.has("State") and owner.get("currentState") != owner.State.Ambush:
			instance.Threat(get_tree().get_first_node_in_group("Player"))


# WeaponRig.Malfunction() -> bool. RTL владеет методом только когда аффикс есть
# и оружие ещё целое: при condition == 0 ванильные пороги клина остаются, ремонт
# по-прежнему обязателен.
func _hook_weaponrig_malfunction() -> bool:
	var rig = _lib._caller if _lib != null else null
	if rig == null:
		return false
	var slot_data = rig.get("slotData")
	if slot_data == null:
		return false
	if not Stats.has_flag(Store.affixes(slot_data), "never_jam"):
		return false
	var condition = slot_data.get("condition")
	if condition != null and float(condition) <= 0.0:
		return false
	_lib.skip_super()
	if "state" in slot_data and str(slot_data.state) == "Jammed":
		slot_data.state = ""
	return false

func on_damage_physics_process_post(_delta) -> void:
	var instance = _caller()
	if instance == null or not is_instance_valid(instance):
		return
	var gd = instance.get("gameData")
	if gd == null:
		return
	if not bool(gd.get("impact")) and not bool(gd.get("damage")):
		return
	var totals := _ensure_totals()
	var factor := Stats.reduction_factor(totals, "hit_damping")
	if factor >= 0.999:
		return
	instance.rotation.x *= factor
	instance.rotation.y *= factor
	instance.rotation.z *= factor

func _aim_factor_for(rig) -> float:
	if rig == null or not is_instance_valid(rig):
		return 1.0
	var slot = rig.get("slotData")
	if slot == null or not is_instance_valid(slot):
		return 1.0
	var rig_id: int = rig.get_instance_id()
	var slot_id: int = slot.get_instance_id()
	if not _aim_dirty and rig_id == _aim_rig_id and slot_id == _aim_slot_id:
		return _aim_factor
	_aim_rig = rig
	_aim_rig_id = rig_id
	_aim_slot_id = slot_id
	var affixes := {"loot_affixes": Store.affixes(slot)}
	_aim_factor = Stats.reduction_factor(Stats.weapon_totals(affixes), "aim_wobble")
	_aim_dirty = false
	return _aim_factor

func on_noise_physics_process_post(_delta) -> void:
	var instance = _caller()
	if instance == null or not is_instance_valid(instance):
		return
	var gd = instance.get("gameData")
	if gd == null:
		return
	if not bool(gd.get("isAiming")) or bool(gd.get("isFiring")):
		return
	var rig = _active_weapon_rig()
	if rig == null or not ("slotData" in rig) or rig.slotData == null:
		return
	var factor := _aim_factor_for(rig)
	if factor >= 0.999:
		return
	instance.rotation.x *= factor
	instance.rotation.y *= factor
	instance.rotation.z *= factor

# --- unbreakable -----------------------------------------------------------

# Износ идёт тремя путями, ремонт — четвёртым, поэтому прочность сводится к базе
# обходом, а не хуками: обход покрывает все четыре. Сам обход нужен только пока
# надет хоть один unbreakable; признак пересчитывается при смене экипировки.
static func has_unbreakable(equipment) -> bool:
	if equipment == null or not (equipment is Object) or not equipment.has_method("get_child_count"):
		return false
	for index in equipment.get_child_count():
		var slot = equipment.get_child(index)
		if slot == null or not (slot is Node) or slot.get_child_count() == 0:
			continue
		var item = slot.get_child(0)
		if item == null or not ("slotData" in item) or item.slotData == null:
			continue
		var slot_data = item.slotData
		if _direct_unbreakable_affix(slot_data) != null:
			return true
		if _nested_plate_has_unbreakable(slot_data):
			return true
	return false

static func _direct_unbreakable_affix(slot_data) -> Variant:
	if slot_data == null:
		return null
	for a in Store.affix_ref(slot_data):
		if a is Dictionary and str(a.get("stat", "")) == "unbreakable":
			return a
	return null

static func _nested_plate_has_unbreakable(slot_data) -> bool:
	if slot_data == null or not ("nested" in slot_data):
		return false
	var nested = slot_data.nested
	if not (nested is Array):
		return false
	for itemData in nested:
		if itemData == null or not ("type" in itemData) or str(itemData.type) != "Armor":
			continue
		for a in Store.affix_ref(itemData):
			if a is Dictionary and str(a.get("stat", "")) == "unbreakable":
				return true
	return false

func _process(_delta: float) -> void:
	if not _unbreakable_present and not _unbreakable_dirty:
		return
	var iface = _iface()
	if iface == null:
		return
	var equipment = iface.get("equipmentUI")
	if _unbreakable_dirty:
		_unbreakable_present = has_unbreakable(equipment)
		_unbreakable_dirty = false
		if not _unbreakable_present:
			clear_carrier_unbreakable(equipment)
			return
	if not _unbreakable_present:
		return
	freeze_equipment(equipment)

# Индексы слотов не зашиты: игру перестраивают, а кто носит unbreakable — решает
# сам аффикс, который роллится только на оружие, шлеме и разгрузке. Обход
# переживёт новый слот, а предмет без аффикса не трогается.
func freeze_equipment(equipment) -> void:
	if equipment == null or not (equipment is Object) or not equipment.has_method("get_child_count"):
		return
	for index in equipment.get_child_count():
		var slot = equipment.get_child(index)
		if slot == null or not (slot is Node) or slot.get_child_count() == 0:
			continue
		var item = slot.get_child(0)
		if item == null or not ("slotData" in item) or item.slotData == null:
			continue
		_freeze_condition(item, item.slotData)

func _freeze_condition(item, slot_data) -> void:
	if not ("condition" in slot_data):
		return
	var affix = _direct_unbreakable_affix(slot_data)
	if affix != null:
		_clear_carrier_unbreakable(slot_data)
		var base := float(affix.get("base", -1.0))
		var condition := float(slot_data.condition)
		var step := Stats.unbreakable_step(base, condition)
		if not bool(step.get("changed", false)):
			return
		affix["base"] = float(step.get("base", condition))
		slot_data.condition = float(step.get("condition", condition))
		if item != null and item.has_method("UpdateDetails"):
			item.UpdateDetails()
		return
	if _nested_plate_has_unbreakable(slot_data):
		var carrier_base := -1.0
		if slot_data is Object and slot_data.has_meta(META_CARRIER_UNBREAKABLE):
			carrier_base = float(slot_data.get_meta(META_CARRIER_UNBREAKABLE))
		var condition2 := float(slot_data.condition)
		var step2 := Stats.unbreakable_step(carrier_base, condition2)
		if not bool(step2.get("changed", false)):
			return
		if slot_data is Object:
			slot_data.set_meta(META_CARRIER_UNBREAKABLE, float(step2.get("base", condition2)))
		slot_data.condition = float(step2.get("condition", condition2))
		if item != null and item.has_method("UpdateDetails"):
			item.UpdateDetails()
		return
	_clear_carrier_unbreakable(slot_data)

static func _clear_carrier_unbreakable(slot_data) -> void:
	if slot_data == null or not (slot_data is Object):
		return
	if slot_data.has_meta(META_CARRIER_UNBREAKABLE):
		slot_data.remove_meta(META_CARRIER_UNBREAKABLE)

static func clear_carrier_unbreakable(equipment) -> void:
	if equipment == null or not (equipment is Object) or not equipment.has_method("get_child_count"):
		return
	for index in equipment.get_child_count():
		var slot = equipment.get_child(index)
		if slot == null or not (slot is Node) or slot.get_child_count() == 0:
			continue
		var item = slot.get_child(0)
		if item == null or not ("slotData" in item) or item.slotData == null:
			continue
		_clear_carrier_unbreakable(item.slotData)

func _caller() -> Variant:
	if _lib == null or not ("_caller" in _lib):
		return null
	return _lib._caller

func _active_weapon_rig():
	var iface = _iface()
	if iface != null:
		for key in ["weaponRig", "activeWeapon", "weapon_rig", "active_weapon"]:
			if key in iface:
				var rig = iface.get(key)
				if rig != null and is_instance_valid(rig):
					return rig
	if _aim_rig != null and is_instance_valid(_aim_rig) and _aim_rig.is_inside_tree():
		var slot = _aim_rig.get("slotData")
		if slot != null and is_instance_valid(slot):
			return _aim_rig
	var tree = get_tree()
	if tree == null:
		return null
	for rig in tree.get_nodes_in_group("WeaponRig"):
		if rig != null and is_instance_valid(rig) and rig.is_inside_tree():
			if rig.get("slotData") != null:
				return rig
	return null

func _health(instance) -> float:
	var data = _game_data(instance)
	if data == null:
		return Stats.MAX_HEALTH
	var value = data.get("health")
	return Stats.MAX_HEALTH if value == null else float(value)

func _iface() -> Variant:
	var scene = _scene()
	if scene == null:
		return null
	return scene.get_node_or_null(IFACE_PATH)

func _controller() -> Variant:
	var scene = _scene()
	if scene == null:
		return null
	return scene.get_node_or_null(CONTROLLER_PATH)

func _scene() -> Variant:
	if not is_inside_tree():
		return null
	var tree := get_tree()
	if tree == null:
		return null
	return tree.current_scene
