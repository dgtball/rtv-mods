extends SceneTree

const P = preload("res://mods/ThermalVTK/VTKPalettes.gd")

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _init() -> void:
	process_frame.connect(_run)

func _run() -> void:
	t_count()
	t_hue_identity()
	t_output()
	t_index_is_clamped()
	t_tint_is_a_copy()
	print("")
	if fails == 0:
		print("Palette tests passed")
		quit(0)
	else:
		print("Palette tests failed: ", fails)
		quit(1)

func t_count() -> void:
	ck(P.count() == 4, "four palettes")

# BetterNVG single-tint palettes: one hue per mode, brightness comes from the
# frame luminance. The channel order is the identity the player sees.
func t_hue_identity() -> void:
	ck(P.tint(0).b > P.tint(0).r and P.tint(0).r > P.tint(0).g, "classic is violet")
	ck(P.tint(1).r > P.tint(1).g and P.tint(1).g > P.tint(1).b, "amber is warm")
	ck(P.tint(2).g > P.tint(2).r and P.tint(2).g > P.tint(2).b, "forest is green")
	ck(P.tint(3).b > P.tint(3).g and P.tint(3).g > P.tint(3).r, "ice is blue")

func t_output() -> void:
	ck(is_equal_approx(P.output(), 0.7), "output factor keeps the 2.4.6 0.7")

func t_index_is_clamped() -> void:
	ck(P.tint(99) == P.tint(3), "an index past the end clamps to the last palette")
	ck(P.tint(-5) == P.tint(0), "a negative index clamps to the first palette")

# Color is a value type: a caller mutating the returned tint cannot corrupt the
# table for the next frame.
func t_tint_is_a_copy() -> void:
	var c := P.tint(0)
	var was := c.r
	c.r = 9.0
	ck(is_equal_approx(P.tint(0).r, was), "mutating the returned tint leaves the table alone")
