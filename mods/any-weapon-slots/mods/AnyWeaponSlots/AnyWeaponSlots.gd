extends Node

const Rules := preload("res://mods/AnyWeaponSlots/SlotRules.gd")
const DATABASE := "/root/Database"
const GAME_DATA := "res://Resources/GameData.tres"
const PATCH_RETRY_FRAMES := 600
const CONFLICT_NODE := "/root/KnifeOrPistol"

var _lib = null
var _gd = null
var _guarded := false
var _patched := false
var _retry := 0
var _alias_active := false
var _alias_rm = null
var _alias_primary := false
var _alias_primary_slot = null
var _stamina_alias_active := false
var _stamina_primary_prev := false


func _ready() -> void:
	if Engine.has_meta("RTVModLib"):
		_lib = Engine.get_meta("RTVModLib")


func _process(_delta: float) -> void:
	if _lib == null:
		if not Engine.has_meta("RTVModLib"):
			return
		_lib = Engine.get_meta("RTVModLib")
	if not _lib.get("_is_ready"):
		return
	if not _guarded:
		_guarded = true
		if get_node_or_null(CONFLICT_NODE) != null:
			print("[AnyWeaponSlots] KnifeOrPistol detected; disabling.")
			set_process(false)
			return
		_register()
	_restore_alias()
	_restore_stamina_alias()
	if _patched or _retry >= PATCH_RETRY_FRAMES:
		return
	_retry += 1
	_try_patch()


func _register() -> void:
	if _lib == null:
		return
	_lib.hook("weaponrig-_ready-pre", _on_weapon_ready_pre)
	_lib.hook("rigmanager-updaterig-pre", _on_update_rig_pre)
	_lib.hook("rigmanager-updaterig-post", _on_update_rig_post)
	_lib.hook("loader-loadcharacter-post", _on_load_character_post)
	_lib.hook("item-updatesprite-post", _on_update_sprite_post)
	_lib.hook("character-stamina-pre", _on_stamina_pre)
	_lib.hook("character-stamina-post", _on_stamina_post)


func _game_data() -> Variant:
	if _gd == null:
		_gd = load(GAME_DATA)
	return _gd


func _try_patch() -> void:
	var db = get_node_or_null(DATABASE)
	if db == null:
		return
	var master = db.get("master")
	if master == null:
		return
	var items = master.get("items")
	if not (items is Array):
		return
	_patched = true
	var patched := Rules.patch_items(items)
	print("[AnyWeaponSlots] items patched: %d" % patched)


func _on_load_character_post() -> void:
	_patched = false
	_retry = 0


func _on_weapon_ready_pre() -> void:
	if _lib == null:
		return
	var rig = _lib._caller
	if rig == null:
		return
	if not ("weaponSlot" in rig):
		return
	if rig.get("slotData") != null:
		return
	var gd = _game_data()
	if gd == null or not bool(gd.get("knife")):
		return
	var rm = rig.get_parent()
	if rm == null:
		return
	var slot = rm.get("knifeSlot")
	var item = Rules.slot_item_data(slot)
	if not Rules.is_gun(item):
		return
	rig.set("weaponSlot", slot)
	rig.set("slotData", Rules.prop(slot.get_child(0), "slotData"))


func _on_update_rig_pre(_animate) -> void:
	if _lib == null:
		return
	var rm = _lib._caller
	if rm == null:
		return
	var gd = _game_data()
	if gd == null:
		return
	var slot = rm.get("knifeSlot")
	if slot == null:
		return
	var count: int = slot.get_child_count()
	var item = Rules.slot_item_data(slot)
	if not Rules.should_alias(bool(gd.get("knife")), count, item):
		return
	_alias_rm = rm
	_alias_primary = bool(gd.get("primary"))
	_alias_primary_slot = rm.get("primarySlot")
	_alias_active = true
	gd.set("primary", true)
	rm.set("primarySlot", slot)


func _on_update_rig_post(_animate) -> void:
	_restore_alias()


func _on_stamina_pre(_delta: float) -> void:
	if _lib == null or _stamina_alias_active:
		return
	var gd = _game_data()
	if gd == null:
		return
	var caller = _lib._caller
	var rm = caller.get("rigManager") if caller != null else null
	var slot = rm.get("knifeSlot") if rm != null else null
	var item = Rules.slot_item_data(slot)
	if not Rules.should_stamina_alias(bool(gd.get("primary")), bool(gd.get("secondary")), bool(gd.get("knife")), item):
		return
	_stamina_primary_prev = bool(gd.get("primary"))
	_stamina_alias_active = true
	gd.set("primary", true)


func _on_stamina_post(_delta: float) -> void:
	_restore_stamina_alias()


func _restore_stamina_alias() -> void:
	if not _stamina_alias_active:
		return
	_stamina_alias_active = false
	var gd = _game_data()
	if gd != null:
		gd.set("primary", _stamina_primary_prev)


func _on_update_sprite_post() -> void:
	if _lib == null:
		return
	var item = _lib._caller
	if item == null or not bool(item.get("equipped")):
		return
	var slot = item.get("equipSlot")
	if slot == null:
		return
	var sd = item.get("slotData")
	if sd == null:
		return
	var data = sd.get("itemData")
	if not Rules.is_gun(data):
		return
	var sprite = item.get("sprite")
	if sprite == null:
		return
	var scale = sprite.get("scale")
	var fit: float = Rules.fit_scale(data.get("size"), slot.get("size"), float(scale.x))
	if fit < 0.0:
		return
	sprite.set("scale", Vector2(fit, fit))


func _restore_alias() -> void:
	if not _alias_active:
		return
	_alias_active = false
	var gd = _game_data()
	if gd != null:
		gd.set("primary", _alias_primary)
	if is_instance_valid(_alias_rm):
		_alias_rm.set("primarySlot", _alias_primary_slot)
	_alias_rm = null
	_alias_primary_slot = null
