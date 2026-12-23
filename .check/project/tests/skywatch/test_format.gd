extends SceneTree

const LF = preload("res://mods/SkyWatch/LineFormat.gd")

var fails := 0


func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)


func _init() -> void:
	t_day()
	t_time()
	t_weekday()
	print("")
	if fails == 0:
		print("SkyWatch tests passed")
		quit(0)
	else:
		print("SkyWatch tests failed: ", fails)
		quit(1)


func t_day() -> void:
	ck(LF.day_text(1) == "Day 1 - ", "day 1")
	ck(LF.day_text(42) == "Day 42 - ", "day 42")


func t_time() -> void:
	ck(LF.format_time(1835.0) == "18:35", "18:35")
	ck(LF.format_time(1839.0) == "18:35", "minutes round down to 5")
	ck(LF.format_time(5.0) == "00:05", "early morning with leading zero")
	ck(LF.format_time(0.0) == "00:00", "midnight")
	ck(LF.format_time(2357.0) == "23:55", "late evening rounds down")
	ck(LF.format_time(2400.0) == "00:00", "2400 wraps to 00:00")
	ck(LF.format_time(905.0) == "09:05", "single-digit hour")


func t_weekday() -> void:
	ck(LF.weekday_abbr("Monday") == "MO", "monday")
	ck(LF.weekday_abbr("Sunday") == "SU", "sunday")
	ck(LF.weekday_abbr("") == "", "empty weekday")
