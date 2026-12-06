extends RefCounted

# Single-screen Affixes panel: effect groups from Stats.EFFECT_GROUPS with
# laconic before/after formatting. RefCounted builder; content is built from
# totals, attaching into the scene is the host's job.

const Text = preload("res://mods/RoadToLoot/RTLText.gd")
const Pool = preload("res://mods/RoadToLoot/RTLPool.gd")
const Stats = preload("res://mods/RoadToLoot/RTLStats.gd")

const VERSION_FILE := "res://mods/RoadToLoot/version.txt"
const VALUE_GREEN := Color(0.58, 0.75, 0.48)
const ACCENT := Color(0.72, 0.63, 0.40)
const GROUP_BG := Color(0.047, 0.063, 0.067, 0.96)
const GROUP_EDGE := Color(0.23, 0.27, 0.27, 0.95)
const ROW_BG := Color(1.0, 1.0, 1.0, 0.03)
const TITLE_COLOR := Color(0.85, 0.85, 0.85, 0.96)
const STAT_COLOR := Color(0.76, 0.76, 0.76, 1.0)

const BEFORE_AFTER_STATS := ["insulation", "max_hp", "noise", "capacity"]

var _root = null

static func mod_version() -> String:
	var vf := FileAccess.open(VERSION_FILE, FileAccess.READ)
	if vf == null:
		return "unknown"
	var v := vf.get_as_text().strip_edges()
	vf.close()
	return v if v != "" else "unknown"

func attach(iface) -> bool:
	return iface != null and is_instance_valid(iface)

func show() -> void:
	if _root == null or not is_instance_valid(_root):
		return
	_root.show()

func hide() -> void:
	if _root == null or not is_instance_valid(_root):
		return
	_root.hide()

# Builds the single-screen panel from applied-affix totals. All group members are
# shown; Insulation/Max HP/Noise/Capacity use before/after values.
func content_build_from_groups(groups: Array, totals: Dictionary = {}, iface = null) -> Control:
	var use_totals := totals
	if use_totals.is_empty() and not groups.is_empty():
		# Back-compat: older callers pass groups only.
		for group in groups:
			for member in group.get("stats", []):
				var stat := str(member.get("stat", ""))
				if stat != "":
					use_totals[stat] = float(use_totals.get(stat, 0.0)) + float(member.get("value", 0.0))
	var root := PanelContainer.new()
	root.name = "AffixPanel"
	root.add_theme_stylebox_override("panel", _box(Color(0.035, 0.043, 0.047, 0.97), Color(0.16, 0.20, 0.20, 0.9), 8, 14, 12))

	var box := VBoxContainer.new()
	box.name = "AffixPanelVBox"
	box.add_theme_constant_override("separation", 8)
	root.add_child(box)

	var title := Label.new()
	title.name = "AffixPanelHeader"
	title.text = "Gimme The Loot v: " + mod_version()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", TITLE_COLOR)
	title.add_theme_font_size_override("font_size", 15)
	box.add_child(title)

	for group in Stats.EFFECT_GROUPS:
		var block := PanelContainer.new()
		block.name = "AffixGroup"
		block.add_theme_stylebox_override("panel", _box(GROUP_BG, GROUP_EDGE, 6, 12, 8))
		var vbox := VBoxContainer.new()
		vbox.name = "AffixGroupVBox"
		vbox.add_theme_constant_override("separation", 2)
		block.add_child(vbox)

		var head := HBoxContainer.new()
		head.name = "AffixGroupHead"
		head.add_theme_constant_override("separation", 8)
		vbox.add_child(head)
		var tick := ColorRect.new()
		tick.color = ACCENT
		tick.custom_minimum_size = Vector2(3, 14)
		tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(tick)
		var header := Label.new()
		header.name = "AffixGroupHeader"
		header.text = str(group.get("name", ""))
		header.add_theme_color_override("font_color", ACCENT)
		header.add_theme_font_size_override("font_size", 14)
		head.add_child(header)

		var sep := HSeparator.new()
		sep.add_theme_constant_override("separation", 4)
		sep.modulate = Color(0.18, 0.24, 0.24, 0.9)
		vbox.add_child(sep)

		var member_stats: Array = group.get("stats", [])
		for i in range(member_stats.size()):
			var stat := str(member_stats[i])
			var row_wrap := PanelContainer.new()
			row_wrap.name = "AffixGroupRowWrap"
			if i % 2 == 1:
				row_wrap.add_theme_stylebox_override("panel", _box(ROW_BG, Color(0, 0, 0, 0), 3, 8, 3))
			else:
				row_wrap.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 3, 8, 3))
			var row := HBoxContainer.new()
			row.name = "AffixGroupRow"
			row_wrap.add_child(row)
			var stat_label := Label.new()
			stat_label.name = "AffixGroupRowStat"
			stat_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			stat_label.text = _stat_label(stat)
			stat_label.add_theme_color_override("font_color", STAT_COLOR)
			stat_label.add_theme_font_size_override("font_size", 13)
			var value_label := Label.new()
			value_label.name = "AffixGroupRowValue"
			value_label.text = _value_text(stat, float(use_totals.get(stat, 0.0)), iface)
			value_label.add_theme_color_override("font_color", VALUE_GREEN)
			value_label.add_theme_font_size_override("font_size", 13)
			row.add_child(stat_label)
			row.add_child(value_label)
			vbox.add_child(row_wrap)
		box.add_child(block)

	_root = root
	return root

func _stat_label(stat: String) -> String:
	if stat == "noise":
		return "Noise (run / walk)"
	var label: String = Text.stat_label(stat)
	return label.trim_suffix(":")

func _box(fill: Color, edge: Color, radius: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = edge
	sb.set_border_width_all(1 if edge.a > 0.0 else 0)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb

func _value_text(stat: String, value: float, iface) -> String:
	if stat == "insulation":
		return _insulation_text(value, iface)
	if stat == "max_hp":
		return _max_hp_text(value)
	if stat == "noise":
		return _noise_text(value)
	if stat == "capacity":
		return _capacity_text(value, iface)
	if stat == "frost_resistant":
		return "Yes" if value > 0.0 else "No"
	return Text.stat_value(stat, value, str(Pool.entry("clothing", stat).get("unit", "pct")))

func _insulation_text(value: float, iface) -> String:
	var after := _iface_insulation(iface)
	var base := after
	if absf(value) > 0.00001:
		base = after - value
	return _before_after(str(int(round(base))), str(int(round(after))))

func _max_hp_text(value: float) -> String:
	var base := 100
	var after := int(round(100.0 * Stats.bonus_factor({"max_hp": value}, "max_hp")))
	return _before_after(str(base), str(after))

func _noise_text(value: float) -> String:
	var base_run := 20
	var base_walk := 5
	var after_run := int(round(maxf(4.0, 20.0 * Stats.reduction_factor({"noise": value}, "noise"))))
	var after_walk := int(round(maxf(4.0, 5.0 * Stats.reduction_factor({"noise": value}, "noise"))))
	var before := "%dm / %dm" % [base_run, base_walk]
	var after := "%dm / %dm" % [after_run, after_walk]
	return _before_after(before, after)

func _capacity_text(value: float, iface) -> String:
	var after := _iface_capacity(iface)
	var bonus := Stats.capacity_bonus({"capacity": value})
	var base := after
	if bonus > 0.0:
		base = after - bonus
	return _before_after("%dkg" % int(round(base)), "%dkg" % int(round(after)))

func _iface_insulation(iface) -> float:
	if iface != null and is_instance_valid(iface) and (iface is Object) and "currentEquipmentInsulation" in iface:
		var v := float(iface.get("currentEquipmentInsulation"))
		if iface.has_meta("rtl_insulation_total"):
			v = maxf(v, float(iface.get_meta("rtl_insulation_total")))
		return v
	return 0.0

func _iface_capacity(iface) -> float:
	if iface != null and is_instance_valid(iface) and (iface is Object) and "currentInventoryCapacity" in iface:
		var v := float(iface.get("currentInventoryCapacity"))
		if iface.has_meta("rtl_capacity_total"):
			v = maxf(v, float(iface.get_meta("rtl_capacity_total")))
		return v
	return 0.0

func _before_after(before: String, after: String) -> String:
	if before == after:
		return after
	return "%s -> %s" % [before, after]
