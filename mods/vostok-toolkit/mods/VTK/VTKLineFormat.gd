extends RefCounted
# Чистая логика строки SkyWatch: состояние игры -> текст.
# Не грузит ресурсы игры и не трогает сцены — только данные, поэтому
# тестируется headless.


static func weather_name(weather: String, winter: bool) -> String:
	match weather:
		"Neutral", "Overcast", "Storm", "Wind", "Aurora", "Fog":
			return weather
		"Rain":
			return "Snow" if winter else "Rain"
	return "Neutral"


# Время как в ванильном Interface.DisplayTime(): HHMM -> "HH:MM",
# минуты округляются вниз до 5, часы по модулю 24.
static func format_time(time: float) -> String:
	var hours := int(time / 100.0)
	var minutes := int(floor(float(int(time) % 100) / 5.0) * 5)
	if minutes >= 60:
		minutes = 0
		hours += 1
	hours = hours % 24
	return "%02d:%02d" % [hours, minutes]


# Три буквы дня недели: "Tuesday" -> "Tue".
static func weekday_abbr(weekday: String) -> String:
	if weekday.length() < 3:
		return weekday
	return weekday.left(3)


# Уровень часов по предмету в Time-слоте: 0 — слота/часов нет,
# 1 — любые часы (показывают только время), 2 — Tactical Watch (плюс день).
static func watch_level(item_file: String) -> int:
	if item_file.is_empty():
		return 0
	if item_file == "Watch_Tactical":
		return 2
	return 1


# with_weather=false — строка без сегмента погоды: так SkyWatch выглядит в
# убежище, где погоды нет, но день/время остаются.
static func format_line(weather: String, winter: bool, day: int, level: int, time: float, weekday: String, with_weather: bool = true) -> String:
	var parts := ""
	if with_weather:
		parts = "Weather: %s  •  " % weather_name(weather, winter)
	if level >= 2:
		parts += "%s, Day %d" % [weekday_abbr(weekday), day]
	else:
		parts += "Day %d" % day
	if level >= 1:
		parts += "  •  %s" % format_time(time)
	return parts


# Снимок состояния Simulation в виде обычного словаря. null/не-узел -> {}.
static func sim_state(sim: Node) -> Dictionary:
	if sim == null:
		return {}
	var weekday := ""
	if sim.has_method("Weekday"):
		weekday = str(sim.call("Weekday"))
	return {
		"day": int(sim.get("day")),
		"time": float(sim.get("time")),
		"weather": str(sim.get("weather")),
		"winter": int(sim.get("season")) == 2,
		"weekday": weekday,
	}


# Уровень часов по содержимому панели Equipment (Time-слот = 19-й ребёнок,
# индекс 18). Принимает сам узел Equipment; null/короткий/пустой слот -> 0.
static func watch_level_of(equipment: Node) -> int:
	if equipment == null:
		return 0
	if equipment.get_child_count() <= 18:
		return 0
	var slot := equipment.get_child(18)
	if slot == null or slot.get_child_count() == 0:
		return 0
	var item := slot.get_child(0)
	if item == null:
		return 0
	var slot_data = item.get("slotData")
	if slot_data == null:
		return 0
	var item_data = slot_data.get("itemData")
	if item_data == null:
		return 0
	var file := str(item_data.get("file"))
	return watch_level(file)