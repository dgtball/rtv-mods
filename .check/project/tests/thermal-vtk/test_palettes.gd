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
	t_classic_matches_246()
	t_forest_and_ice_heat_hue_shifts_without_brightness_change()
	t_amber_matches_2041()
	t_forest_and_ice_stay_untouched()
	t_every_palette_has_five_stops()
	t_ladder()
	t_luminance_ascends()
	t_index_is_clamped()
	t_stops_are_a_copy()
	print("")
	if fails == 0:
		print("Palette tests passed")
		quit(0)
	else:
		print("Palette tests failed: ", fails)
		quit(1)

func t_count() -> void:
	ck(P.count() == 4, "four palettes")

func t_classic_matches_246() -> void:
	var want: Array[Color] = [
		Color(0.00, 0.00, 0.03), Color(0.24, 0.10, 0.38), Color(0.65, 0.00, 0.10),
		Color(0.90, 0.65, 0.00), Color(1.00, 1.00, 0.80),
	]
	ck(P.stops(0) == want, "classic stops are the 2.4.6 ramp")

func t_forest_and_ice_heat_hue_shifts_without_brightness_change() -> void:
	var old_forest: Array = [
		Color(0.00, 0.02, 0.02), Color(0.05, 0.18, 0.12), Color(0.10, 0.38, 0.22),
		Color(0.35, 0.62, 0.30), Color(0.80, 0.95, 0.65),
	]
	var now_forest: Array[Color] = P.stops(2)
	for j in 5:
		ck(absf(P.luma(now_forest[j]) - P.luma(old_forest[j])) <= 0.012, "forest stop %d keeps its luminance" % j)
	ck(now_forest[2].r >= old_forest[2].r + 0.08 and now_forest[2].g <= old_forest[2].g, "forest hot mid stop shifts warmer")
	ck(now_forest[3].r >= old_forest[3].r + 0.05 and now_forest[3].g <= old_forest[3].g, "forest hot top stop shifts warmer")

	var now_ice: Array[Color] = P.stops(3)
	ck(now_ice[2].b > now_ice[2].r and now_ice[2].b > now_ice[2].g, "ice hot mid stop is blue-dominant")
	ck(now_ice[3].b >= now_ice[3].r, "ice hot top stop stays blue-leaning")
	ck(now_ice[3].g > now_ice[3].r, "ice hot top stop moves toward cyan, not purple")


func t_amber_matches_2041() -> void:
	var want: Array[Color] = [
		Color(0.02, 0.01, 0.00), Color(0.25, 0.12, 0.02), Color(0.55, 0.30, 0.05),
		Color(0.80, 0.58, 0.18), Color(1.00, 0.92, 0.70),
	]
	var now: Array[Color] = P.stops(1)
	for j in 5:
		ck(now[j] == want[j], "amber stop %d matches 2.10.41" % j)


func t_forest_and_ice_stay_untouched() -> void:
	var forest: Array[Color] = P.stops(2)
	var ice: Array[Color] = P.stops(3)
	ck(forest[2] == Color(0.20, 0.34, 0.08), "forest hot mid stop is unchanged")
	ck(forest[3] == Color(0.55, 0.56, 0.12), "forest hot top stop is unchanged")
	ck(ice[2] == Color(0.10, 0.40, 0.75), "ice hot mid stop is blue")
	ck(ice[3] == Color(0.45, 0.78, 0.95), "ice hot top stop is blue-cyan")


func t_every_palette_has_five_stops() -> void:
	for i in P.count():
		ck(P.stops(i).size() == 5, "palette %d has five stops" % i)

func t_ladder() -> void:
	ck(P.LADDER.size() == 5, "ladder has five edges")
	ck(is_equal_approx(P.LADDER[0], 0.0) and is_equal_approx(P.LADDER[4], 1.0), "ladder spans 0..1")
	ck(is_equal_approx(P.output(), 0.7), "output factor is the 2.4.6 0.7")

func t_luminance_ascends() -> void:
	for i in P.count():
		ck(P.is_ascending(i), "palette %d ascends in luminance" % i)
	ck(P.luma(P.stops(0)[1]) < P.luma(P.stops(0)[2]), "classic stop 1 sits below stop 2")

func t_index_is_clamped() -> void:
	ck(P.stops(99) == P.stops(3), "an index past the end clamps to the last palette")
	ck(P.stops(-5) == P.stops(0), "a negative index clamps to the first palette")

func t_stops_are_a_copy() -> void:
	var s := P.stops(0)
	s[0] = Color(1.0, 0.0, 1.0)
	ck(P.stops(0)[0] == Color(0.0, 0.0, 0.03), "mutating the returned array leaves the table alone")
