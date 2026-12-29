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
	t_weather_name()
	t_time()
	t_weekday()
	t_watch_level()
	t_line()
	print("")
	if fails == 0:
		print("SkyWatch tests passed")
		quit(0)
	else:
		print("SkyWatch tests failed: ", fails)
		quit(1)


func t_weather_name() -> void:
	ck(LF.weather_name("Neutral", false) == "Neutral", "neutral")
	ck(LF.weather_name("Overcast", false) == "Overcast", "overcast")
	ck(LF.weather_name("Rain", false) == "Rain", "rain")
	ck(LF.weather_name("Rain", true) == "Snow", "winter rain -> Snow")
	ck(LF.weather_name("Storm", false) == "Storm", "storm")
	ck(LF.weather_name("Storm", true) == "Storm", "winter storm unchanged")
	ck(LF.weather_name("Wind", false) == "Wind", "wind")
	ck(LF.weather_name("Aurora", false) == "Aurora", "aurora")
	ck(LF.weather_name("Fog", false) == "Fog", "fog")
	ck(LF.weather_name("Custom", false) == "Neutral", "custom -> Neutral")
	ck(LF.weather_name("", false) == "Neutral", "empty -> Neutral")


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
	ck(LF.weekday_abbr("Monday") == "Mon", "monday")
	ck(LF.weekday_abbr("Tuesday") == "Tue", "tuesday")
	ck(LF.weekday_abbr("Sunday") == "Sun", "sunday")
	ck(LF.weekday_abbr("") == "", "empty weekday")


func t_watch_level() -> void:
	ck(LF.watch_level("") == 0, "no watch")
	ck(LF.watch_level("Alarm_Clock") == 1, "alarm clock shows time only")
	ck(LF.watch_level("Flashlight") == 1, "any other item in slot shows time")
	ck(LF.watch_level("Watch_Tactical") == 2, "tactical watch shows weekday")


func t_line() -> void:
	ck(LF.format_line("Neutral", false, 2, 0, 300.0, "Tuesday") == "Weather: Neutral  •  Day 2", "no watch")
	ck(LF.format_line("Neutral", false, 2, 1, 300.0, "Tuesday") == "Weather: Neutral  •  Day 2  •  03:00", "normal watch")
	ck(LF.format_line("Neutral", false, 2, 2, 1435.0, "Tuesday") == "Weather: Neutral  •  Tue, Day 2  •  14:35", "tactical watch")
	ck(LF.format_line("Rain", true, 4, 2, 1435.0, "Tuesday") == "Weather: Snow  •  Tue, Day 4  •  14:35", "winter rain shows Snow")