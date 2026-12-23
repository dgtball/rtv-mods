extends RefCounted
# Чистая логика строки SkyWatch: состояние игры -> текст/ключ иконки.
# Не грузит ресурсы игры и не трогает сцены — только данные, поэтому
# тестируется headless.


# Текст дня с хвостовым разделителем перед иконкой: "Day 1 - ".
static func day_text(day: int) -> String:
	return "Day %d - " % day


# Время как в ванильном Interface.DisplayTime(): HHMM -> "HH:MM",
# минуты округляются вниз до 5, часы по модулю 24.
static func format_time(time: float) -> String:
	var hours := int(time / 100.0) % 24
	var minutes := int(floor(float(int(time) % 100) / 5.0) * 5)
	return "%02d:%02d" % [hours, minutes]


# Две буквы дня недели, как в ванильном HUD: "Monday" -> "MO".
static func weekday_abbr(weekday: String) -> String:
	return weekday.left(2).to_upper()


# Ключ иконки погоды (имя файла без расширения). Зимой (season == 2)
# дождь показывается снегом — так игра рисует погоду в зимнем сезоне.
# Неизвестные состояния деградируют до солнца.
static func icon_key(weather: String, winter: bool) -> String:
	match weather:
		"Neutral":
			return "Neutral"
		"Overcast":
			return "Overcast"
		"Rain":
			return "snow" if winter else "rain"
		"Storm":
			return "storm"
		"Wind":
			return "Wind"
		"Aurora":
			return "Aurora"
		"Fog":
			return "Fog"
	return "Neutral"


# Уровень часов по предмету в Time-слоте: 0 — слота/часов нет,
# 1 — любые часы (показывают только время), 2 — Tactical Watch (плюс день).
static func watch_level(item_file: String) -> int:
	if item_file.is_empty():
		return 0
	if item_file == "Watch_Tactical":
		return 2
	return 1


# Хвост строки после иконки: "" | " - 18:35" | " - 18:35 - MO".
static func tail(level: int, time: float, weekday: String) -> String:
	if level <= 0:
		return ""
	var s := " - " + format_time(time)
	if level >= 2:
		s += " - " + weekday_abbr(weekday)
	return s
