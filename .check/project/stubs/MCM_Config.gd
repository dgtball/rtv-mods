class_name MCM_Config
extends RefCounted

enum MCM_Key_Types {
	KEY,
	MOUSE
}

enum MCM_Modifiers {
	ALT,
	CONTROL,
	META,
	SHIFT
}

class MCM_HelpersStub extends RefCounted:
	var CurrentModLoaderProfile: String = "config"
	var DefaultConfigFileName: String = "config"


var FilePath: String = "user://MCM//jcm-freeze"
var FileOnSaveCallback = null
var McmHelpers = MCM_HelpersStub.new()
var _values: Array[Dictionary] = []
var _current: Dictionary = {}


func _init(_mod_id: String, _name: String, _desc: String, _save_cb, _obj = null) -> void:
	FileOnSaveCallback = _save_cb

func CreateConfigFile() -> ConfigFile:
	var cfg := ConfigFile.new()
	for entry in _values:
		cfg.set_value("Keycode", entry["name"], entry)
	return cfg

func CreateKeycodeValue(id: String, _name: String, tooltip: String, default: Key, type: int) -> MCM_Config:
	var entry := {
		"name": id,
		"tooltip": tooltip,
		"default": default,
		"value": default,
		"default_type": "Key" if type == MCM_Key_Types.KEY else "Mouse",
		"altPressed": false,
		"controlPressed": false,
		"metaPressed": false,
		"shiftPressed": false,
		"default_modifiers": {"alt": false, "control": false, "meta": false, "shift": false},
	}
	_values.append(entry)
	_current = entry
	return self

func setDefaultModifiers(default_modifiers: Array[MCM_Config.MCM_Modifiers]) -> MCM_Config:
	var mods := {
		"alt": MCM_Modifiers.ALT in default_modifiers,
		"control": MCM_Modifiers.CONTROL in default_modifiers,
		"meta": MCM_Modifiers.META in default_modifiers,
		"shift": MCM_Modifiers.SHIFT in default_modifiers,
	}
	_current["default_modifiers"] = mods
	_current["altPressed"] = mods["alt"]
	_current["controlPressed"] = mods["control"]
	_current["metaPressed"] = mods["meta"]
	_current["shiftPressed"] = mods["shift"]
	return self

func setCategory(category: String) -> MCM_Config:
	_current["category"] = category
	return self

func RegisterMod() -> void:
	pass
