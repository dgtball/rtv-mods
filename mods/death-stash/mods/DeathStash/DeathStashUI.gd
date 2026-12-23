extends Node

const TAB_NAMES := ["Inventory", "Equipment", "Furniture"]
const TAB_IDS := ["inventory", "equipment", "furniture"]

signal tab_changed(tab_id: String)
signal take_all_pressed()

var _tab_bar: TabBar = null
var _take_all_button: Button = null
var _active_tab := "inventory"
var _visible := false

func attach(interface) -> void:
	if interface == null or not is_instance_valid(interface):
		return
	if _tab_bar == null or not is_instance_valid(_tab_bar):
		_tab_bar = TabBar.new()
		_tab_bar.name = "DeathStashTabs"
		for tab_name in TAB_NAMES:
			_tab_bar.add_tab(str(tab_name))
		_tab_bar.position = Vector2(736, 90)
		_tab_bar.size = Vector2(360, 24)
		_tab_bar.tab_alignment = TabBar.ALIGNMENT_RIGHT
		_tab_bar.clip_tabs = false
		_tab_bar.add_theme_font_size_override("font_size", 12)
		_tab_bar.tab_changed.connect(_on_tab_changed)
	var parent = _tab_bar.get_parent()
	if parent != interface:
		if parent != null:
			parent.remove_child(_tab_bar)
		interface.add_child(_tab_bar)
	_tab_bar.visible = _visible
	if _take_all_button == null or not is_instance_valid(_take_all_button):
		_take_all_button = Button.new()
		_take_all_button.name = "DeathStashTakeAll"
		_take_all_button.text = "Take all"
		_take_all_button.tooltip_text = "Take everything from this tab."
		_take_all_button.position = Vector2(1016, 62)
		_take_all_button.size = Vector2(80, 24)
		_take_all_button.add_theme_font_size_override("font_size", 12)
		_take_all_button.pressed.connect(_on_take_all_pressed)
	var bparent = _take_all_button.get_parent()
	if bparent != interface:
		if bparent != null:
			bparent.remove_child(_take_all_button)
		interface.add_child(_take_all_button)
	_take_all_button.visible = _visible

func open(default_tab: String = "inventory") -> void:
	_active_tab = default_tab if TAB_IDS.has(default_tab) else "inventory"
	_visible = true
	if _tab_bar != null and is_instance_valid(_tab_bar):
		var index := TAB_IDS.find(_active_tab)
		if index < 0:
			index = 0
		_tab_bar.current_tab = index
		_tab_bar.visible = true
	if _take_all_button != null and is_instance_valid(_take_all_button):
		_take_all_button.visible = true
	tab_changed.emit(_active_tab)

func close() -> void:
	_visible = false
	if _tab_bar != null and is_instance_valid(_tab_bar):
		_tab_bar.visible = false
	if _take_all_button != null and is_instance_valid(_take_all_button):
		_take_all_button.visible = false

func active_tab() -> String:
	return _active_tab

func _on_take_all_pressed() -> void:
	if _visible:
		take_all_pressed.emit()

func _on_tab_changed(index: int) -> void:
	if index < 0 or index >= TAB_IDS.size():
		return
	var next_tab := str(TAB_IDS[index])
	if next_tab == _active_tab and _visible:
		# Still emit? no - avoid redundant churn; but keep simple.
		pass
	_active_tab = next_tab
	if _visible:
		tab_changed.emit(_active_tab)