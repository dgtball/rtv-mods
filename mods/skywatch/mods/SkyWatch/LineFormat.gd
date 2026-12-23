extends RefCounted
# Чистая логика строки SkyWatch: состояние игры -> текст/ключ иконки.
# Не грузит ресурсы игры и не трогает сцены — только данные, поэтому
# тестируется headless.


# Середина строки: " MO, Day: 1" (тактические часы, есть день недели)
# или " Day: 1" (без дня недели).
static func middle_text(weekday: String, day: int, show_weekday: bool) -> String:
	if show_weekday:
		return " %s, Day: %d" % [weekday_abbr(weekday), day]
	return " Day: %d" % day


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


# Иконка часов: "" (нет), "clock" (обычные), "watch" (тактические).
static func clock_icon_key(level: int) -> String:
	match level:
		1:
			return "clock"
		2:
			return "watch"
	return ""


# Время для хвоста строки: "" без часов, иначе " HH:MM".
static func time_tail(level: int, time: float) -> String:
	if level <= 0:
		return ""
	return " " + format_time(time)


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
