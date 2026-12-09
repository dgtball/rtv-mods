extends Node

signal tab_changed(tab_id: String)

func attach(_iface) -> void:
	pass

func open(_default_tab: String = "inventory") -> void:
	pass

func close() -> void:
	pass

func is_open() -> bool:
	return false

func active_tab() -> String:
	return "inventory"
