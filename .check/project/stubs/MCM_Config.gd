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

func _init(_mod_id: String, _name: String, _desc: String, _save_cb, _obj = null) -> void:
    pass

func CreateKeycodeValue(_id: String, _name: String, _tooltip: String, _default: Key, _type: int) -> MCM_Config:
    return self

func setDefaultModifiers(_default_modifiers: Array[MCM_Config.MCM_Modifiers]) -> MCM_Config:
    return self

func setCategory(_category: String) -> MCM_Config:
    return self

func RegisterMod() -> void:
    pass
