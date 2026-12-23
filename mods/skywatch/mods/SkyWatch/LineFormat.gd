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
