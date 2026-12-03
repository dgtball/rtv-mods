extends RefCounted

const WEAPON := "weapon"
const CLOTHING := "clothing"
const GADGET := "gadget"
const OTHER := "other"

const PROFILE_WEAPON_FIREARM := "weapon_firearm"
const PROFILE_WEAPON_MELEE := "weapon_melee"
const PROFILE_RIG := "rig"
const PROFILE_HELMET := "helmet"
const PROFILE_ARMOR_PLATE := "armor_plate"
const PROFILE_CLOTHING_BODY := "clothing_body"
const PROFILE_GADGET_BATTERY := "gadget_battery"
const PROFILE_GADGET_COMFORT := "gadget_comfort"
const PROFILE_GADGET_PLAYER := "gadget_player"
const PROFILE_OTHER := "other"

const WEAPON_SLOTS := ["Primary", "Secondary", "Knife"]
const CLOTHING_SLOTS := ["Backpack", "Rig", "Helmet", "Head", "Torso", "Legs", "Belt", "Feet", "Hands"]
const GADGET_BATTERY_SLOTS := ["Light", "NVG", "Player"]
const GADGET_COMFORT_SLOTS := ["Time", "Map"]
const NON_WEAPON_TYPES := ["Fishing", "Instrument"]
const KNIFE_TYPE := "Knife"
const KNIFE_BLOCKED := ["recoil", "aim_wobble", "fire_rate", "wear", "unbreakable"]

static func _field_str(itemData, field: String) -> String:
	if itemData == null:
		return ""
	var raw = itemData.get(field)
	if raw == null:
		return ""
	var s := str(raw)
	return s.strip_edges()

static func _slots(itemData) -> Array:
	if itemData == null:
		return []
	var raw = itemData.get("slots")
	if raw is Array:
		return raw
	return []

static func _has_any(slots: Array, allowed: Array) -> bool:
	for s in slots:
		var ss := str(s).strip_edges()
		if allowed.has(ss):
			return true
	return false

static func profile_of(itemData) -> String:
	if itemData == null:
		return PROFILE_OTHER
	var t := _field_str(itemData, "type")
	if NON_WEAPON_TYPES.has(t):
		return PROFILE_OTHER
	var slots := _slots(itemData)
	if _has_any(slots, WEAPON_SLOTS):
		if t == KNIFE_TYPE:
			return PROFILE_WEAPON_MELEE
		return PROFILE_WEAPON_FIREARM
	if _has_any(slots, CLOTHING_SLOTS):
		if t == "Rig":
			return PROFILE_RIG
		if t == "Helmet":
			return PROFILE_HELMET
		return PROFILE_CLOTHING_BODY
	if _has_any(slots, ["Player"]):
		return PROFILE_GADGET_PLAYER
	if _has_any(slots, ["Light", "NVG"]):
		return PROFILE_GADGET_BATTERY
	if _has_any(slots, GADGET_COMFORT_SLOTS):
		return PROFILE_GADGET_COMFORT
	if is_armor_plate(itemData):
		return PROFILE_ARMOR_PLATE
	return PROFILE_OTHER

static func category_of_profile(profile: String) -> String:
	match profile:
		PROFILE_WEAPON_FIREARM, PROFILE_WEAPON_MELEE:
			return WEAPON
		PROFILE_RIG, PROFILE_HELMET, PROFILE_ARMOR_PLATE, PROFILE_CLOTHING_BODY:
			return CLOTHING
		PROFILE_GADGET_BATTERY, PROFILE_GADGET_COMFORT, PROFILE_GADGET_PLAYER:
			return GADGET
		_:
			return OTHER

static func of_item(itemData) -> String:
	return category_of_profile(profile_of(itemData))

# Какой аффиксный набор получает гаджет: батарейный или комфортный.
static func gadget_kind(itemData) -> String:
	if itemData == null:
		return ""
	var slots := _slots(itemData)
	if _has_any(slots, GADGET_BATTERY_SLOTS):
		return "battery"
	if _has_any(slots, GADGET_COMFORT_SLOTS):
		return "comfort"
	return ""

# unbreakable: оружие (кроме ножа), шлем и разгрузка. Пластина без SlotData
# сюда не попадает, её прочность защищает разгрузка.
static func is_durable(itemData) -> bool:
	if itemData == null:
		return false
	var cat := of_item(itemData)
	if cat == WEAPON:
		return _field_str(itemData, "type") != KNIFE_TYPE
	if cat != CLOTHING:
		return false
	var t := _field_str(itemData, "type")
	return t == "Helmet" or t == "Rig"

static func is_armor_plate(itemData) -> bool:
	if itemData == null:
		return false
	return _field_str(itemData, "type") == "Armor"

static func rollable(itemData) -> bool:
	return of_item(itemData) != OTHER

static func is_firearm(itemData) -> bool:
	if of_item(itemData) != WEAPON:
		return false
	return _field_str(itemData, "type") != KNIFE_TYPE

static func stat_allowed(itemData, stat: String) -> bool:
	if itemData == null:
		return true
	if not KNIFE_BLOCKED.has(stat):
		return true
	return _field_str(itemData, "type") != KNIFE_TYPE
