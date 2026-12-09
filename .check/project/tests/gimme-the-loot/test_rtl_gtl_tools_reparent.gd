extends SceneTree

# Regression: Evolve moves `Interface/Tools` into its own tab container on the
# first `Interface.Open`. GTL used to resolve Tools by an absolute path, so the
# button stayed visible (it moved together with Tools) but every later click
# built a panel that was never attached -- the panel silently disappeared.

const GTLTool = preload("res://mods/RoadToLoot/RTLGTLTool.gd")

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    " + msg)
	else:
		fails += 1
		print("FAIL  " + msg)

class FakeIface extends Control:
	var toolsUI = null
	var hide_all_tools_calls: int = 0
	var play_click_calls: int = 0

	func HideAllTools() -> void:
		hide_all_tools_calls += 1

	func PlayClick() -> void:
		play_click_calls += 1

class FakeBoot extends RefCounted:
	var iface = null
	var _lib = null

	func _iface():
		return iface

	func _iface_node():
		return iface

func _make_tools(iface) -> Control:
	var tools := Control.new()
	tools.name = "Tools"
	iface.add_child(tools)
	var crafting := Control.new()
	crafting.name = "Crafting"
	crafting.anchor_right = 1.0
	crafting.anchor_bottom = 1.0
	tools.add_child(crafting)
	var buttons_panel := Control.new()
	buttons_panel.name = "Buttons"
	tools.add_child(buttons_panel)
	var margin := MarginContainer.new()
	margin.name = "Margin"
	buttons_panel.add_child(margin)
	var buttons := GridContainer.new()
	buttons.name = "Buttons"
	margin.add_child(buttons)
	var events := Button.new()
	events.name = "Events"
	buttons.add_child(events)
	return tools

func _make_iface():
	var iface := FakeIface.new()
	iface.name = "Interface"
	var tools := _make_tools(iface)
	iface.toolsUI = tools
	return iface

# What Evolve does in `_interface_init_ui` + `EVO_InventoryTabsUI.initialize`.
func _move_tools_to_evolve_tab(iface, tools) -> Control:
	var tabs := PanelContainer.new()
	tabs.name = "EVO_InventoryTabsUI"
	iface.add_child(tabs)
	var vbox := VBoxContainer.new()
	vbox.name = "VBoxContainer"
	tabs.add_child(vbox)
	var content := PanelContainer.new()
	content.name = "EVO_ContentContainer"
	vbox.add_child(content)
	tools.get_parent().remove_child(tools)
	content.add_child(tools)
	return content

func _make_tool(iface):
	var boot := FakeBoot.new()
	boot.iface = iface
	var tool = GTLTool.new()
	tool.setup(boot)
	return tool

func _init() -> void:
	# Case 1: GTL opens first (its priority loads it before Evolve), Evolve then
	# moves Tools. The next click must attach the panel under the moved node.
	var iface = _make_iface()
	var tools = iface.get_node("Tools")
	var tool = _make_tool(iface)
	tool._inject_gtl(iface)
	var buttons = tools.get_node("Buttons/Margin/Buttons")
	ck(buttons.get_node_or_null("GTL") != null, "GTL button injected before reparent")
	ck(tool._gtl_panel_root != null and tool._gtl_panel_root.get_parent() == tools,
		"panel starts attached to Tools")
	ck(tool._gtl_panel_root != null and not tool._gtl_panel_root.visible,
		"panel starts hidden")

	var content = _move_tools_to_evolve_tab(iface, tools)
	ck(iface.get_node_or_null("Tools") == null, "Tools is no longer a direct Interface child")

	tool._on_gtl_pressed()
	ck(tool._gtl_panel_root != null and is_instance_valid(tool._gtl_panel_root),
		"panel rebuilt after Tools was reparented")
	ck(tool._gtl_panel_root != null and tool._gtl_panel_root.get_parent() == tools,
		"rebuilt panel attached under moved Tools")
	ck(tool._gtl_panel_root != null and tool._gtl_panel_root.visible,
		"panel visible after GTL press")
	ck(iface.hide_all_tools_calls == 1, "vanilla HideAllTools still called")
	ck(tool._gtl_button != null and tool._gtl_button.button_pressed,
		"GTL button stays pressed")

	# A second Interface.Open after the move must keep working too.
	tool.on_interface_open_post()
	ck(tool._gtl_panel_root != null and tool._gtl_panel_root.get_parent() == tools,
		"panel rebuilt on later Interface.Open")
	ck(tool._gtl_panel_root != null and tool._gtl_panel_root.visible,
		"open panel survives a later Interface.Open")

	# Case 2: Evolve loads first, so GTL injects after Tools is already moved.
	var iface2 = _make_iface()
	var tools2 = iface2.get_node("Tools")
	_move_tools_to_evolve_tab(iface2, tools2)
	var tool2 = _make_tool(iface2)
	tool2._inject_gtl(iface2)
	ck(tools2.get_node("Buttons/Margin/Buttons").get_node_or_null("GTL") != null,
		"GTL button injected after Tools moved")
	tool2._on_gtl_pressed()
	ck(tool2._gtl_panel_root != null and tool2._gtl_panel_root.get_parent() == tools2,
		"panel attached when GTL loads after Evolve")
	ck(tool2._gtl_panel_root != null and tool2._gtl_panel_root.visible,
		"panel visible when GTL loads after Evolve")

	iface.free()
	iface2.free()

	if fails == 0:
		print("tests passed")
	quit()
