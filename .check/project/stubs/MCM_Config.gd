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

class MCM_ValueStub extends RefCounted:
    var id: String
    var value_name: String
    var tooltip: String
    var default: Variant
    var category: String = ""
    var modifiers: Array[MCM_Config.MCM_Modifiers] = []

    func _init(_id: String, _name: String, _tooltip: String, _default: Variant) -> void:
        id = _id
        value_name = _name
        tooltip = _tooltip
        default = _default

    func setCategory(value: String) -> MCM_ValueStub:
        category = value
        return self

    func setDefaultModifiers(value: Array[MCM_Config.MCM_Modifiers]) -> MCM_ValueStub:
        modifiers = value
        return self

class MCM_HelpersStub extends RefCounted:
    var CurrentModLoaderProfile: String = "config"
    var DefaultConfigFileName: String = "config"


var FilePath: String = "user://MCM//jcm-freeze-stub"
var FileOnSaveCallback = null
var McmHelpers = MCM_HelpersStub.new()
var values: Dictionary = {}


func _init(_mod_id: String, _name: String, _desc: String, _save_cb, _obj = null) -> void:
    FileOnSaveCallback = _save_cb

func CreateConfigFile() -> ConfigFile:
    var cfg := ConfigFile.new()
    for id in values:
        var v: MCM_ValueStub = values[id]
        var entry := {
            "name": v.value_name,
            "tooltip": v.tooltip,
            "default": v.default,
            "default_type": "Key",
            "default_modifiers": {
                "alt": MCM_Modifiers.ALT in v.modifiers,
                "control": MCM_Modifiers.CONTROL in v.modifiers,
                "meta": MCM_Modifiers.META in v.modifiers,
                "shift": MCM_Modifiers.SHIFT in v.modifiers,
            },
        }
        if v.category != "":
            entry["category"] = v.category
        cfg.set_value("Keycode", id, entry)
    return cfg

func CreateKeycodeValue(id: String, name: String, tooltip: String, default: Key, _type: int) -> MCM_ValueStub:
    var v := MCM_ValueStub.new(id, name, tooltip, default)
    values[id] = v
    return v

func RegisterMod() -> void:
    pass
