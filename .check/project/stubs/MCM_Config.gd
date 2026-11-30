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


func _init(_mod_id: String, _name: String, _desc: String, _save_cb, _obj = null) -> void:
    FileOnSaveCallback = _save_cb

func CreateConfigFile() -> ConfigFile:
    var cfg := ConfigFile.new()
    for id in ["freezeNpcKey", "timeBackKey", "timeForwardKey", "pauseTimeKey"]:
        cfg.set_value("Keycode", id, {
            "name": id,
            "tooltip": "test",
            "default": 0,
            "default_type": "Key",
            "default_modifiers": {"alt": false, "control": false, "meta": false, "shift": false},
        })
    return cfg

func CreateKeycodeValue(_id: String, _name: String, _tooltip: String, _default: Key, _type: int) -> MCM_Config:
    return self

func setDefaultModifiers(_default_modifiers: Array[MCM_Config.MCM_Modifiers]) -> MCM_Config:
    return self

func setCategory(_category: String) -> MCM_Config:
    return self

func RegisterMod() -> void:
    pass
