extends RefCounted

const MOD_ID := "death-stash"
const MOD_NAME := "Death Stash"
const DESCRIPTION := "Recover your belongings from a stash left where you died."
const MCM_CONFIG := "res://ModConfigurationMenu/Scripts/MCM_Config.gd"
const MCM_HELPERS := "res://ModConfigurationMenu/Scripts/Doink Oink/MCM_Helpers.tres"

var keep_mode := "keep_last"
var marker_enabled := true

func register() -> void:
	if not ResourceLoader.exists(MCM_CONFIG) or not ResourceLoader.exists(MCM_HELPERS):
		return
	var mcm = load(MCM_CONFIG).new(MOD_ID, MOD_NAME, DESCRIPTION, apply)
	mcm.CreateDropdownValue("keep_mode", "Keep death stashes", "How many death stashes to keep.", keep_mode, ["keep_last", "keep_all"]).setCategory("General").setMenuPos(1)
	mcm.CreateBoolValue("marker_enabled", "Show stash marker", "Show a marker over your death stash.", marker_enabled).setCategory("General").setMenuPos(2)
	mcm.RegisterMod()
	apply(load(MCM_HELPERS).GetModConfigFile(MOD_ID))

func apply(config: ConfigFile) -> void:
	keep_mode = str(_read(config, "Dropdown", "keep_mode", keep_mode))
	if keep_mode != "keep_all":
		keep_mode = "keep_last"
	marker_enabled = bool(_read(config, "Bool", "marker_enabled", marker_enabled))

static func _read(config: ConfigFile, section: String, key: String, fallback):
	if config == null or not config.has_section_key(section, key):
		return fallback
	var entry = config.get_value(section, key)
	if not (entry is Dictionary) or not entry.has("value"):
		return fallback
	var value = entry["value"]
	var numeric := [TYPE_INT, TYPE_FLOAT]
	if typeof(value) == typeof(fallback) or (typeof(value) in numeric and typeof(fallback) in numeric):
		return value
	return fallback