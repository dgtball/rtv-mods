extends RefCounted

const SLOT_PRIMARY := "Primary"
const SLOT_SECONDARY := "Secondary"
const SLOT_KNIFE := "Knife"

const CLASS_PISTOL := "pistol"
const CLASS_SMG := "smg"

# Reads a field from an item resource or a plain Dictionary. Godot's Object.get()
# takes exactly one argument, so no default is passed here.
static func prop(src, key: String) -> Variant:
	if src == null:
		return null
	return src.get(key)

static func _field(src, key: String) -> String:
	var value = prop(src, key)
	if value == null:
		return ""
	return str(value).strip_edges().to_lower()

static func is_gun(item_data) -> bool:
	return _field(item_data, "type") == "weapon"

static func is_harmonica(item_data) -> bool:
	return _field(item_data, "type") == "instrument" and _field(item_data, "file") == "harmonica"

static func weapon_class(item_data) -> String:
	var cls := _field(item_data, "weaponType")
	if cls.is_empty():
		cls = _field(item_data, "subtype")
	return cls

static func _vec2(value) -> Vector2:
	if value is Vector2:
		return value
	if value is Dictionary:
		return Vector2(float(value.get("x", 0.0)), float(value.get("y", 0.0)))
	return Vector2.ZERO

# Returns the slots this item should have, or null when the item is not a gun
# or Harmonica we can patch (wrong type, missing or non-positive size).
static func allowed_slots(item_data, knife_smgs := true) -> Variant:
	if is_harmonica(item_data):
		return [SLOT_KNIFE]
	if not is_gun(item_data):
		return null
	var size := _vec2(prop(item_data, "size"))
	if size.x <= 0.0 or size.y <= 0.0:
		return null
	if size.x >= 7.0 or size.y >= 3.0:
		return [SLOT_PRIMARY]
	var wanted := [SLOT_PRIMARY, SLOT_SECONDARY]
	if size.x <= 4.0 and size.y <= 2.0:
		var cls := weapon_class(item_data)
		if cls == CLASS_PISTOL or (cls == CLASS_SMG and knife_smgs):
			wanted.append(SLOT_KNIFE)
	return wanted

# Appends into the caller's array (itemData.slots) instead of building a new one,
# so the live resource keeps the added slots. Never removes an existing slot.
static func apply_slots(slots, wanted) -> bool:
	if not (slots is Array) or not (wanted is Array):
		return false
	var changed := false
	for slot_name in wanted:
		if not slots.has(slot_name):
			slots.append(slot_name)
			changed = true
	return changed

static func patch_items(items) -> int:
	if not (items is Array):
		return 0
	var changed := 0
	for item in items:
		var wanted = allowed_slots(item)
		if wanted == null:
			continue
		if apply_slots(prop(item, "slots"), wanted):
			changed += 1
	return changed

static func should_alias(drawn_knife: bool, slot_count: int, item_data) -> bool:
	return drawn_knife and slot_count > 0 and is_gun(item_data)

static func should_stamina_alias(primary: bool, secondary: bool, knife: bool, item_data) -> bool:
	return knife and not primary and not secondary and is_gun(item_data)

# Reads itemData from a slot node without assuming the child and its slotData
# exist: a transient malformed slot must not throw inside a hook callback.
static func slot_item_data(slot) -> Variant:
	if slot == null:
		return null
	if not slot.has_method("get_child_count") or not slot.has_method("get_child"):
		return null
	if slot.get_child_count() <= 0:
		return null
	var child = slot.get_child(0)
	if child == null:
		return null
	var sd = prop(child, "slotData")
	if sd == null:
		return null
	return prop(sd, "itemData")

# Vanilla fits an equipped sprite by one dominant axis and ignores the other, so
# e.g. a 3x2 pistol in the 2x1 knife slot spills over in height. This returns the
# scale that fits both axes while keeping the attachment factor the vanilla hook
# already applied (applied_scale / vanilla_base), or -1 when no shrink is needed.
static func fit_scale(item_size, slot_size, applied_scale: float) -> float:
	var size := _vec2(item_size)
	var slot := _vec2(slot_size)
	if size.x <= 0.0 or size.y <= 0.0 or slot.x <= 0.0 or slot.y <= 0.0:
		return -1.0
	var sprite_w := size.x * 64.0
	var sprite_h := size.y * 64.0
	var base := 0.5
	if sprite_w >= sprite_h:
		if sprite_w > slot.x:
			base = slot.x / (sprite_w * 2.0)
	else:
		if sprite_h > slot.y:
			base = slot.y / (sprite_h * 2.0)
	if base <= 0.0:
		return -1.0
	var factor := applied_scale / base
	var fit := minf(slot.x / (sprite_w * 2.0), slot.y / (sprite_h * 2.0))
	var final := fit * factor
	if final >= applied_scale:
		return -1.0
	return final
