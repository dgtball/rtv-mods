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
	t_time()
	t_weekday()
	t_icons()
	t_watch_level()
	t_clock_icon()
	t_middle()
	t_tail()
	print("")
	if fails == 0:
		print("SkyWatch tests passed")
		quit(0)
	else:
		print("SkyWatch tests failed: ", fails)
		quit(1)


func t_time() -> void:
	ck(LF.format_time(1835.0) == "18:35", "18:35")
	ck(LF.format_time(1839.0) == "18:35", "minutes round down to 5")
	ck(LF.format_time(5.0) == "00:05", "early morning with leading zero")
	ck(LF.format_time(0.0) == "00:00", "midnight")
	ck(LF.format_time(2357.0) == "23:55", "late evening rounds down")
	ck(LF.format_time(2400.0) == "00:00", "2400 wraps to 00:00")
	ck(LF.format_time(905.0) == "09:05", "single-digit hour")
	ck(LF.format_time(165.0) == "02:00", "raw minutes overflow carries hour")
	ck(LF.format_time(160.0) == "02:00", "raw 60 minutes carries hour")


func t_weekday() -> void:
	ck(LF.weekday_abbr("Monday") == "MO", "monday")
	ck(LF.weekday_abbr("Sunday") == "SU", "sunday")
	ck(LF.weekday_abbr("") == "", "empty weekday")


func t_icons() -> void:
	ck(LF.icon_key("Neutral", false) == "Neutral", "neutral -> sun")
	ck(LF.icon_key("Overcast", false) == "Overcast", "overcast -> clouds")
	ck(LF.icon_key("Rain", false) == "rain", "summer rain -> rain")
	ck(LF.icon_key("Rain", true) == "snow", "winter rain -> snow (Review Focus 3)")
	ck(LF.icon_key("Storm", false) == "storm", "storm -> storm")
	ck(LF.icon_key("Storm", true) == "storm", "winter storm unchanged")
	ck(LF.icon_key("Wind", false) == "Wind", "wind")
	ck(LF.icon_key("Aurora", false) == "Aurora", "aurora")
	ck(LF.icon_key("Fog", false) == "Fog", "fog")
	ck(LF.icon_key("Custom", false) == "Neutral", "custom degrades to sun")
	ck(LF.icon_key("Rainn", false) == "Neutral", "unknown weather degrades to sun")
	ck(LF.icon_key("", false) == "Neutral", "empty weather degrades to sun")


func t_watch_level() -> void:
	ck(LF.watch_level("") == 0, "no watch")
	ck(LF.watch_level("Alarm_Clock") == 1, "alarm clock shows time only")
	ck(LF.watch_level("Flashlight") == 1, "any other item in slot shows time")
	ck(LF.watch_level("Watch_Tactical") == 2, "tactical watch shows weekday")


func t_clock_icon() -> void:
	ck(LF.clock_icon_key(0) == "", "no watch -> no clock icon")
	ck(LF.clock_icon_key(1) == "clock", "normal watch -> clock")
	ck(LF.clock_icon_key(2) == "watch", "tactical watch -> watch icon")


func t_middle() -> void:
	ck(LF.middle_text("Monday", 1, false) == " Day: 1", "no weekday")
	ck(LF.middle_text("Monday", 1, true) == " MO, Day: 1", "with weekday")
	ck(LF.middle_text("", 5, true) == " , Day: 5", "tactical but empty weekday")


func t_tail() -> void:
	ck(LF.time_tail(0, 1835.0) == "", "no watch -> no time")
	ck(LF.time_tail(1, 1835.0) == " 18:35", "normal watch -> time")
	ck(LF.time_tail(2, 1835.0) == " 18:35", "tactical watch -> time")
	ck(LF.time_tail(2, 0.0) == " 00:00", "midnight")
