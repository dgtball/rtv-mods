extends RefCounted
# Thermal palettes as one tint colour per mode. The NVG canvas shader turns the
# frame into a single brightness (max of R, G, B -- the BetterNVG math) and
# multiplies it by `normalize(tint)`, so each palette is one hue and heat reads
# as brightness through it. Order matches the old worldPaletteMode: F6 still
# cycles 0..3 = Classic (violet), Amber, Forest (green), Ice (blue).
# Static-only, no scene access, no load(), so it runs headless.

const OUTPUT := 0.7

const TINTS: Array[Color] = [
	Color(0.62, 0.22, 1.00),
	Color(1.00, 0.72, 0.22),
	Color(0.30, 1.00, 0.42),
	Color(0.28, 0.64, 1.00),
]


static func count() -> int:
	return TINTS.size()


# Clamped: a profile or an F6 wrap can never fault the push. Color is a value
# type, so the caller receives a copy and cannot corrupt the table.
static func tint(index: int) -> Color:
	return TINTS[clampi(index, 0, TINTS.size() - 1)]


static func output() -> float:
	return OUTPUT
