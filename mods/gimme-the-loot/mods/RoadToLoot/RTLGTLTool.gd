extends RefCounted

const AffixPanel = preload("res://mods/RoadToLoot/RTLAffixPanel.gd")
const StatsAppl = preload("res://mods/RoadToLoot/RTLStatsApplicator.gd")
const Stats = preload("res://mods/RoadToLoot/RTLStats.gd")

const TOOLS_PATH := "Tools"
const TOOLS_BUTTONS_REL := "Buttons/Margin/Buttons"
const TOOLS_BUTTONS_PANEL_REL := "Buttons"
const TOOLS_TEMPLATE_REL := "Crafting"
const GTL_BUTTON_NAME := "GTL"

const PANEL_GEOMETRY := ["anchor_left", "anchor_top", "anchor_right", "anchor_bottom",
	"offset_left", "offset_top", "offset_right", "offset_bottom",
	"grow_horizontal", "grow_vertical", "size_flags_horizontal", "size_flags_vertical"]

const BUTTON_STATES := ["normal", "hover", "pressed", "hover_pressed", "disabled"]

var boot = null
var _affix_panel = null
var _gtl_button = null
var _gtl_panel_root = null
var _gtl_iface = null
var _gtl_opening := false

func setup(b) -> void:
	boot = b

func _iface():
	return boot._iface() if boot != null else null

func _lib():
	return boot._lib if boot != null else null

func iface_fallback():
	if not is_instance_valid(_gtl_iface):
		_gtl_iface = null
	return _gtl_iface



func on_interface_open_post() -> void:
	var iface = _gtl_caller_iface()
	if iface == null:
		iface = _iface()
	var was_visible: bool = _gtl_panel_root != null and is_instance_valid(_gtl_panel_root) and _gtl_panel_root.visible
	_inject_gtl(iface)
	if was_visible:
		_rebuild_gtl_content(iface)
		_affix_panel.show()
		if _gtl_button != null and is_instance_valid(_gtl_button):
			_gtl_button.set_pressed_no_signal(true)
	else:
		_hide_gtl_panel()

func on_hide_all_tools_post() -> void:
	if _gtl_opening:
		return
	_hide_gtl_panel()

func on_interface_updatestats_post() -> void:
	if _gtl_panel_root == null or not is_instance_valid(_gtl_panel_root):
		return
	if not _gtl_panel_root.visible:
		return
	var iface2 = boot._iface_node() if boot != null else null
	if iface2 == null:
		return
	_rebuild_gtl_content(iface2)
	_affix_panel.show()

func _gtl_caller_iface():
	var lib = _lib()
	if lib == null or not ("_caller" in lib):
		return null
	var caller = lib._caller
	if caller == null or not (caller is Object):
		return null
	return caller

# UI mods (Evolve, for one) reparent `Interface/Tools` into their own tab
# container, so `iface.get_node_or_null("Tools")` only works until the first
# open. Prefer the interface's own `toolsUI` reference: it survives reparenting.
func _tools_of(iface):
	if iface == null or not (iface is Node) or not is_instance_valid(iface):
		return null
	var tools = iface.get("toolsUI") if "toolsUI" in iface else null
	if tools == null or not (tools is Node) or not is_instance_valid(tools):
		tools = iface.get_node_or_null(TOOLS_PATH)
	if tools == null or not (tools is Node) or not is_instance_valid(tools):
		tools = iface.find_child(TOOLS_PATH, true, false)
	return tools

func _buttons_of(iface):
	var tools = _tools_of(iface)
	if tools == null:
		return null
	return tools.get_node_or_null(TOOLS_BUTTONS_REL)

func _inject_gtl(iface) -> void:
	if iface == null or not (iface is Node):
		return
	_gtl_iface = iface
	var buttons = _buttons_of(iface)
	if buttons == null:
		return
	if _affix_panel == null:
		_affix_panel = AffixPanel.new()
	_affix_panel.attach(iface)
	# Keep an existing, still-valid button; rebuild everything after a map change.
	if _gtl_button != null and is_instance_valid(_gtl_button) and _gtl_button.get_parent() == buttons:
		_ensure_gtl_panel(iface)
		return
	if buttons.get_node_or_null(GTL_BUTTON_NAME) != null:
		_gtl_button = buttons.get_node_or_null(GTL_BUTTON_NAME)
		_ensure_gtl_panel(iface)
		return
	var rows_before := _count_grid_rows(buttons)
	var btn := Button.new()
	btn.name = GTL_BUTTON_NAME
	btn.text = GTL_BUTTON_NAME
	btn.toggle_mode = true
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var ref_button = buttons.get_node_or_null("Events")
	if ref_button is BaseButton:
		btn.custom_minimum_size = ref_button.custom_minimum_size
		btn.focus_mode = ref_button.focus_mode
		for state in BUTTON_STATES:
			if ref_button.has_theme_stylebox(state):
				btn.add_theme_stylebox_override(state, ref_button.get_theme_stylebox(state))
		# Share vanilla's group: one active tool at a time.
		if ref_button.button_group != null:
			btn.button_group = ref_button.button_group
	buttons.add_child(btn)
	_gtl_button = btn
	btn.pressed.connect(_on_gtl_pressed)
	_make_room_tools_buttons(iface, buttons, rows_before)
	_ensure_gtl_panel(iface)

# Builds (or rebuilds) our panel hidden; shown only by `_on_gtl_pressed`.
func _ensure_gtl_panel(iface) -> void:
	if iface == null or not (iface is Node):
		return
	if _affix_panel == null:
		_affix_panel = AffixPanel.new()
	_affix_panel.attach(iface)
	# Start with no groups; content is rebuilt from equipment on open.
	var panel: Control = _affix_panel.content_build_from_groups([])
	if _replace_gtl_panel(iface, panel):
		panel.hide()

func _copy_panel_geometry(iface, panel: Control) -> void:
	var tools = _tools_of(iface)
	var template = tools.get_node_or_null(TOOLS_TEMPLATE_REL) if tools != null else null
	if template == null or not (template is Control):
		return
	for prop in PANEL_GEOMETRY:
		panel.set(prop, template.get(prop))
	panel.custom_minimum_size = template.custom_minimum_size

func _on_gtl_pressed() -> void:
	var iface = boot._iface_node() if boot != null else _iface()
	if iface == null:
		return
	_gtl_opening = true
	if iface.has_method("HideAllTools"):
		iface.HideAllTools()
	_gtl_opening = false
	if _affix_panel == null:
		_affix_panel = AffixPanel.new()
	_affix_panel.attach(iface)
	_rebuild_gtl_content(iface)
	_affix_panel.show()
	if _gtl_button != null and is_instance_valid(_gtl_button):
		_gtl_button.set_pressed_no_signal(true)
	if iface.has_method("PlayClick"):
		iface.PlayClick()

func _rebuild_gtl_content(iface) -> void:
	var equipment = iface.get("equipment") if iface.has_method("get") else null
	var totals := StatsAppl.totals_from_equipment(equipment)
	var groups: Array = Stats.effect_groups(totals)
	# Rebuild panel content from current equipment; keep panel position.
	var panel: Control = _affix_panel.content_build_from_groups(groups, totals, iface)
	_replace_gtl_panel(iface, panel)

# Swap in a fresh panel root under `Tools`, replacing any previous one. Removes
# the old child before adding so no duplicate name / lingering node remains.
func _replace_gtl_panel(iface, panel: Control) -> bool:
	if iface == null or not (iface is Node):
		return false
	var tools = _tools_of(iface)
	if tools == null:
		return false
	_remove_gtl_panel_root()
	_copy_panel_geometry(iface, panel)
	panel.name = "AffixPanel"
	tools.add_child(panel)
	_gtl_panel_root = panel
	return true

func _remove_gtl_panel_root() -> void:
	var old_root = _gtl_panel_root
	_gtl_panel_root = null
	if old_root == null or not is_instance_valid(old_root):
		return
	if old_root.get_parent() != null:
		old_root.get_parent().remove_child(old_root)
	old_root.queue_free()

func _hide_gtl_panel() -> void:
	if _affix_panel != null:
		_affix_panel.hide()
	if _gtl_button != null and is_instance_valid(_gtl_button):
		_gtl_button.set_pressed_no_signal(false)

# One extra button can push the grid to another row; grow the grid with a new
# column if possible, else extend the Tools/Buttons panel downward (JCM pattern).
func _make_room_tools_buttons(iface, buttons, rows_before: int) -> void:
	if buttons == null or not (buttons is GridContainer) or rows_before <= 0:
		return
	var button_count: int = _count_visible_children(buttons)
	var grid: GridContainer = buttons
	while _count_grid_rows(buttons) > rows_before and grid.columns < button_count:
		grid.columns += 1
	var rows_after: int = _count_grid_rows(buttons)
	if rows_after <= rows_before:
		return
	var tools = _tools_of(iface)
	var panel = tools.get_node_or_null(TOOLS_BUTTONS_PANEL_REL) if tools != null else null
	var margin = buttons.get_parent()
	if panel == null or margin == null or not (panel is Control):
		return
	var v_sep: int = buttons.get_theme_constant("v_separation")
	var margin_total: int = margin.get_theme_constant("margin_top") + margin.get_theme_constant("margin_bottom")
	var grid_height: float = panel.offset_bottom - panel.offset_top - margin_total
	var row_height: float = (grid_height - v_sep * (rows_before - 1)) / float(rows_before)
	panel.offset_bottom += (rows_after - rows_before) * (row_height + v_sep)

func _count_visible_children(grid) -> int:
	var visible_count: int = 0
	for child in grid.get_children():
		if child is Control and child.visible:
			visible_count += 1
	return visible_count

func _count_grid_rows(grid) -> int:
	return int(ceil(_count_visible_children(grid) / float(max(grid.columns, 1))))