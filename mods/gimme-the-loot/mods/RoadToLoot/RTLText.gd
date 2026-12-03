extends RefCounted

const STAT_LABELS := {
	"capacity": "Capacity",
	"low_hp_regen": "Low HP Regen",
	"low_hp_damage": "Low HP Damage",
	"fire_rate": "Fire Rate",
	"max_hp": "Max HP",
	"wear": "Wear Resistance",
	"never_jam": "Never Jam",
	"unbreakable": "Unbreakable",
	"battery_save": "Battery Save",
	"frost_resistant": "Frost Resistant",
	"mental_drain": "Mental Drain",
	"hit_damping": "Hit Damping",
	"aim_wobble": "Aim Wobble",
	"walk_speed": "Walk Speed",
}

# Меньше — лучше: минус читается как бонус, плюс сбивал бы с толку.
const NEGATIVE_STATS := ["stamina_drain", "thirst_drain", "hunger_drain", "mental_drain", "noise", "recoil", "aim_wobble", "hit_damping"]

static func stat_key(stat: String) -> String:
	return "mental_drain" if stat == "sanity_drain" else stat

static func _stat_key(stat: String) -> String:
	return stat_key(stat)

static func stat_label(stat: String) -> String:
	var key := stat_key(stat)
	var label: String = STAT_LABELS.get(key, key.capitalize().replace("_", " "))
	return label + ":"

static func stat_sign(stat: String) -> String:
	return "-" if NEGATIVE_STATS.has(stat_key(stat)) else "+"

static func stat_value(stat: String, value: float, unit: String) -> String:
	if unit == "flag":
		return "Yes"
	var prefix := stat_sign(stat)
	match unit:
		"pct":
			return "%s%d%%" % [prefix, int(round(absf(value) * 100.0))]
		"rate":
			return "%s%.2f HP/s" % [prefix, absf(value)]
		"kg":
			return "%s%dkg" % [prefix, int(round(absf(value)))]
		"mult":
			return "x%.1f" % absf(value)
		_:
			return "%s%d" % [prefix, int(round(absf(value)))]

# Сумма аффикса с ванильной базой. Формат повторяет ванильные строки:
# Damage — голое число, Insulation — "+N", Capacity — "+Nkg", Protection — "Level N".
# int() отсекает, а не округляет: так же считает ванильный Tooltip.
static func merged_value(stat: String, value: float, base: float) -> String:
	match stat:
		"damage":
			return str(int(base * (1.0 + value)))
		"insulation":
			return "+%d" % int(base * (1.0 + value))
		"capacity":
			return "+%dkg" % int(base + value)
		"protection":
			return "Level %d" % int(base + value)
	return str(int(base + value))
