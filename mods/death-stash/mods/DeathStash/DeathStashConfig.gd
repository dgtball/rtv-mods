extends RefCounted

const MOD_ID := "death-stash"
const MOD_NAME := "Death Stash"
const DESCRIPTION := "Recover your belongings from a stash left where you died."
const MCM_CONFIG := "res://ModConfigurationMenu/Scripts/MCM_Config.gd"
const MCM_HELPERS := "res://ModConfigurationMenu/Scripts/Doink Oink/MCM_Helpers.tres"

var keep_mode := "keep_last"
var marker_enabled := true
var marker_radius_m := 120
var on_changed: Callable = Callable()

func register() -> void:
	if not ResourceLoader.exists(MCM_CONFIG) or not ResourceLoader.exists(MCM_HELPERS):
		return
	var mcm = load(MCM_CONFIG).new(MOD_ID, MOD_NAME, DESCRIPTION, apply)
	mcm.CreateDropdownValue("keep_mode", "Keep death stashes", "How many death stashes to keep.", keep_mode, {"keep_last": "Only last", "keep_all": "All"}).setCategory("General").setMenuPos(1)
	mcm.CreateBoolValue("marker_enabled", "Show stash marker", "Show a marker over your death stash.", marker_enabled).setCategory("General").setMenuPos(2)
	mcm.CreateIntValue("marker_radius_m", "Marker radius", "How far the death stash marker is visible (meters).", marker_radius_m).setMinRange(20).setMaxRange(250).setStep(5).setCategory("General").setMenuPos(3)
	mcm.RegisterMod()
	apply(load(MCM_HELPERS).GetModConfigFile(MOD_ID))

func apply(config: ConfigFile) -> void:
	keep_mode = str(_read(config, "Dropdown", "keep_mode", keep_mode))
	if keep_mode != "keep_all":
		keep_mode = "keep_last"
	marker_enabled = bool(_read(config, "Bool", "marker_enabled", marker_enabled))
	marker_radius_m = int(_read(config, "Int", "marker_radius_m", marker_radius_m))
	marker_radius_m = clampi(marker_radius_m, 20, 250)
	if on_changed.is_valid():
		on_changed.call()

func _read(config: ConfigFile, type_name: String, key: String, fallback):
	if config == null:
		return fallback
	if config.has_section_key(type_name, key):
		var v = config.get_value(type_name, key, fallback)
		if v is Dictionary and v.has("value"):
			return v["value"]
		if v is Dictionary:
			return fallback
		return v
	var old_section := type_name + " " + key
	if config.has_section_key(old_section, "value"):
		return config.get_value(old_section, "value", fallback)
	return fallback