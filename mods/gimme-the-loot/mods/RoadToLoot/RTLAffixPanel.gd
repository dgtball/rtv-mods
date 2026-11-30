extends RefCounted

# Single-screen Affixes panel: effect groups from the Task 1 pure helper
# (Stats.effect_groups), member value rows and the version footer. RefCounted
# builder; content is built from groups, attaching into the scene is the host's
# job (Task 3).

const Text = preload("res://mods/RoadToLoot/RTLText.gd")
const Pool = preload("res://mods/RoadToLoot/RTLPool.gd")

const FOOTER := "Gimme The Loot v: 1.2.11"
const VALUE_GREEN := Color.GREEN

var _iface = null
var _root = null

# Host-injected interface node; the builder itself stays free of scene paths.
func attach(iface) -> bool:
	_iface = iface
	return iface != null and is_instance_valid(iface)

func show() -> void:
	if _root == null or not is_instance_valid(_root):
		return
	_root.visible = true

func hide() -> void:
	if _root == null or not is_instance_valid(_root):
		return
	_root.visible = false

# Builds the single-screen panel (no tabs, no scrolling) from the effect groups
# Task 1 produced; groups without an applied member are already skipped there,
# so an empty groups array yields the bare footer panel.
func content_build_from_groups(groups: Array) -> Control:
	var root := PanelContainer.new()
	root.name = "AffixPanel"
	var box := VBoxContainer.new()
	box.name = "AffixPanelVBox"
	root.add_child(box)
	for group in groups:
		var member_stats: Array = group["stats"]
		var block := PanelContainer.new()
		block.name = "AffixGroup"
		var vbox := VBoxContainer.new()
		vbox.name = "AffixGroupVBox"
		block.add_child(vbox)
		var header := Label.new()
		header.name = "AffixGroupHeader"
		header.text = str(group["name"])
		vbox.add_child(header)
		for member in member_stats:
			var row := HBoxContainer.new()
			row.name = "AffixGroupRow"
			var stat_label := Label.new()
			stat_label.name = "AffixGroupRowStat"
			stat_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			stat_label.text = Text.stat_label(str(member["stat"]))
			var value_label := Label.new()
			value_label.name = "AffixGroupRowValue"
			value_label.text = _value_text(str(member["stat"]), float(member["value"]))
			value_label.modulate = VALUE_GREEN
			row.add_child(stat_label)
			row.add_child(value_label)
			vbox.add_child(row)
		box.add_child(block)
	var footer := Label.new()
	footer.name = "AffixPanelFooter"
	footer.text = FOOTER
	box.add_child(footer)
	_root = root
	return root

func _value_text(stat: String, value: float) -> String:
	var category := "gadget" if stat == "battery_save" else "clothing"
	return Text.stat_value(stat, value, str(Pool.entry(category, stat).get("unit", "pct")))
