extends SceneTree

const KC = preload("res://mods/VTK/VTKKillCounter.gd")
const Hud = preload("res://mods/VTK/VTKHud.gd")
const Items = preload("res://mods/VTK/VTKItemStore.gd")
const Item = preload("res://stubs/ItemData.gd")

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

class FakeVariant extends RefCounted:
	var faction := 0
	var name := "Bandit"

# Ложный Interface: тот же контракт, что у игры — свойство gameData, из которого
# HUD читает убежище и флаг перехода между картами.
class FakeIface extends Node:
	var gameData: Dictionary = {"shelter": false, "isTransitioning": false}

# Ложный Simulation: ровно те поля, что LineFormat.sim_state читает из игры.
class FakeSim extends Node:
	var day := 5
	var time := 1235.0
	var weather := "Rain"
	var season := 0

	func Weekday() -> String:
		return "Tuesday"

# Узел-заглушка с той же сигнатурой, что и игровой AI: Node3D + Activate() + dead
# + variant: AIData (источник фракции и имени).
class FakeAgent extends Node3D:
	var dead := false
	var active := true
	var variant = FakeVariant.new()
	var nickname := ""

	func Activate() -> void:
		pass

func _init() -> void:
	process_frame.connect(_run)

func _run() -> void:
	t_agent_kind()
	t_kc_disabled_ignores_nodes()
	t_agent_display_name()
	t_feed_segments()
	t_feed_distance_segment()
	t_feed_fade()
	t_longest_kill_event()
	t_feed_evict()
	t_feed_hs_png()
	t_feed_mine_png()
	t_feed_norm_weapon()
	t_feed_index_second_pass()
	t_hud_anchor_layout()
	t_hud_block_placement()
	t_hud_skywatch_y()
	t_hud_stack_layout()
	t_hud_stack_no_overlap()
	t_hud_font_metrics()
	t_hud_vanilla_font_style()
	t_streak_helpers()
	t_log_warn_once()
	t_hud_shared()
	t_lineformat_shelter_line()
	t_hud_loading_shelter_visibility()
	t_hud_canvas_below_mod_panels()
	print("")
	if fails == 0:
		print("tests passed")
		quit(0)
	else:
		print("Feed tests failed: ", fails)
		quit(1)

func t_agent_kind() -> void:
	var n := FakeAgent.new()
	root.add_child(n)
	n.variant.faction = 1
	ck(KC.agent_kind(n) == "enemy", "Bandit (faction 1) -> enemy")
	n.variant.faction = 0
	ck(KC.agent_kind(n) == "nomad", "Nomad (faction 0) -> nomad")
	n.variant.faction = 2
	ck(KC.agent_kind(n) == "enemy", "Guard (faction 2) -> enemy")
	n.variant.faction = 4
	ck(KC.agent_kind(n) == "", "Punisher/Bogeyman (faction 4) не считается в счётчике")
	var plain := Node3D.new()
	root.add_child(plain)
	ck(KC.agent_kind(plain) == "", "узел без variant -> пусто")
	n.queue_free()
	plain.queue_free()

# Выключенный счётчик не должен ни крутить _process, ни копить в _pending id
# узлов: в _pending раньше попадал любой узел дерева, включая UI мода, хотя
# разбирать его было некому.
func t_kc_disabled_ignores_nodes() -> void:
	var Feed = preload("res://mods/VTK/VTKFeed.gd")
	var block = Feed.new()
	root.add_child(block)
	# Рождается выключенным.
	ck(not block.is_processing(), "рождённый выключенным не крутит _process")
	block.configure(false, false, false)
	ck(not block.is_processing(), "выключенный блок не крутит _process")

	var probe := Node.new()
	root.add_child(probe)
	ck(block._pending.is_empty(), "выключенный блок не копит узлы (в т.ч. UI мода)")

	block.configure(true, true, true)
	ck(block.is_processing(), "включённый блок снова обрабатывается")
	ck(block._pending.is_empty(), "включение не оставляет мусора в _pending")

	var probe2 := Node.new()
	root.add_child(probe2)
	ck(block._pending.size() == 1, "включённый блок копит фиктивный узел в _pending")

	probe.free()
	probe2.free()
	block.free()

func t_agent_display_name() -> void:
	var n := FakeAgent.new()
	root.add_child(n)
	n.variant.name = "Bandit"
	ck(KC.agent_display_name(n) == "Bandit", "variant Bandit -> Bandit")
	n.variant.name = "Nomad"
	ck(KC.agent_display_name(n) == "Nomad", "variant Nomad -> Nomad")
	n.variant.name = "Punisher"
	ck(KC.agent_display_name(n) == "Punisher", "variant Punisher -> Punisher")
	n.queue_free()
	ck(KC.agent_display_name(null) == "NPC", "null -> NPC")
	ck(KC.display_name_of("Nomad", "Mikko") == "Mikko", "никнейм побеждает имя варианта")
	ck(KC.display_name_of("Nomad", "  Mikko  ") == "Mikko", "никнейм обрезается")
	ck(KC.display_name_of("Nomad", "   ") == "Nomad", "пустой никнейм -> имя варианта")
	ck(KC.display_name_of("", "") == "NPC", "оба пустые -> NPC")
	var nomad := FakeAgent.new()
	nomad.variant.name = "Nomad"
	nomad.nickname = "Aino"
	root.add_child(nomad)
	ck(KC.agent_display_name(nomad) == "Aino", "узел с nickname -> никнейм")
	nomad.queue_free()
	var plain := Node3D.new()
	root.add_child(plain)
	ck(KC.agent_display_name(plain) == "NPC", "узел без variant и nickname -> NPC")
	plain.queue_free()

func t_feed_segments() -> void:
	var Feed = preload("res://mods/VTK/VTKFeed.gd")
	var ev := {
		"killer_kind": "player", "killer_name": "Player",
		"victim_kind": "enemy", "victim_name": "Bandit",
		"weapon": "AKM", "headshot": true, "grenade": false, "t": 0,
	}
	var segs: Array = Feed.segments(ev)
	ck(segs.size() == 4, "сегментов 4: имя, оружие, HS, жертва")
	ck(str(segs[0]["text"]) == "Player" and segs[0]["color"] == Feed.GREEN, "игрок зелёный первым")
	ck(str(segs[1]["icon"]) == "weapon", "иконка оружия до HS")
	ck(str(segs[2]["icon"]) == "hs", "HS после оружия")
	ck(str(segs[3]["text"]) == "Bandit" and segs[3]["color"] == Feed.RED, "враг красным")
	# Граната: только иконка гранаты, без оружия и без HS.
	var gr := {
		"killer_kind": "enemy", "killer_name": "Bandit",
		"victim_kind": "nomad", "victim_name": "Nomad",
		"weapon": "F1", "headshot": true, "grenade": true, "t": 0,
	}
	segs = Feed.segments(gr)
	ck(segs.size() == 3, "граната: 3 сегмента")
	ck(str(segs[1]["icon"]) == "grenade", "иконка гранаты вместо оружия")
	# Без оружия и без HS — только два имени.
	var bare := {
		"killer_kind": "player", "killer_name": "Player",
		"victim_kind": "enemy", "victim_name": "Bandit",
		"weapon": "", "headshot": false, "grenade": false, "t": 0,
	}
	segs = Feed.segments(bare)
	ck(segs.size() == 2, "без оружия и HS: только имена")
	# Старая рана: только череп и имя жертвы, подробности игнорируются.
	var self_death := {
		"self_death": true,
		"killer_kind": "", "killer_name": "",
		"victim_kind": "nomad", "victim_name": "Mikko",
		"weapon": "AKM", "headshot": true, "grenade": true, "t": 0,
	}
	segs = Feed.segments(self_death)
	ck(segs.size() == 2, "self_death: ровно имя и череп")
	ck(str(segs[0]["text"]) == "Mikko" and segs[0]["color"] == Feed.GREEN, "self_death: имя жертвы своим цветом")
	ck(str(segs[1]["icon"]) == "skull", "self_death: череп после имени")
	ck(Feed.kind_color("nomad") == Feed.GREEN, "номад зелёный")
	ck(Feed.kind_color("") == Feed.RED, "неизвестный kind красный (hostile fallback)")
	# Мина сработала сама: имя убийцы не рисуется, иконка после жертвы.
	var mine_kill := {
		"killer_kind": "mine", "killer_name": "",
		"victim_kind": "enemy", "victim_name": "Bandit",
		"weapon": "", "headshot": false, "grenade": true, "mine": true, "t": 0,
	}
	segs = Feed.segments(mine_kill)
	ck(segs.size() == 2, "мина: ровно жертва и иконка (пустой строки убийцы нет)")
	ck(str(segs[0]["text"]) == "Bandit", "мина: жертва первой")
	ck(str(segs[1]["icon"]) == "mine", "мина: иконка после жертвы")
	# Выстрел по мине: обычный порядок, иконка мины перебивает гранату/оружие/HS.
	var mine_shot := {
		"killer_kind": "player", "killer_name": "Player",
		"victim_kind": "enemy", "victim_name": "Bandit",
		"weapon": "AKM", "headshot": true, "grenade": true, "mine": true, "t": 0,
	}
	segs = Feed.segments(mine_shot)
	ck(segs.size() == 3, "выстрел по мине: 3 сегмента")
	ck(str(segs[1]["icon"]) == "mine", "mine перебивает grenade, weapon и hs")
	ck(str(segs[2]["text"]) == "Bandit", "жертва последней")
	ck(Feed.segments(mine_shot, false).size() == 3, "show_distance=false ничего не добавляет")
	mine_shot["distance"] = 30.0
	segs = Feed.segments(mine_shot, true)
	ck(segs.size() == 4 and str(segs[3]["text"]) == "  •  30m", "дистанция идёт последней")

func t_feed_fade() -> void:
	var Feed = preload("res://mods/VTK/VTKFeed.gd")
	ck(Feed.alpha_at(0.0) == 1.0, "начало: полностью видно")
	ck(Feed.alpha_at(Feed.FEED_DURATION) == 1.0, "на границе duration ещё видно")
	var mid := Feed.alpha_at(Feed.FEED_DURATION + Feed.FADE_TIME * 0.5)
	ck(absf(mid - 0.5) < 0.001, "середина затухания: alpha 0.5")
	ck(Feed.alpha_at(Feed.FEED_DURATION + Feed.FADE_TIME + 1.0) == 0.0, "после fade: 0")

func t_feed_evict() -> void:
	var Feed = preload("res://mods/VTK/VTKFeed.gd")
	var rows: Array = []
	for i in Feed.MAX_ROWS + 2:
		var dropped: Array = Feed.push_entry(rows, {"id": i}, Feed.MAX_ROWS)
		if i < Feed.MAX_ROWS:
			ck(dropped.is_empty(), "строка " + str(i) + " не вытесняет")
		else:
			ck(dropped.size() == 1 and int(dropped[0]["id"]) == i - Feed.MAX_ROWS,
				"строка " + str(i) + " вытесняет самую старую")
	ck(rows.size() == Feed.MAX_ROWS, "размер ограничен MAX_ROWS")
	ck(int(rows[0]["id"]) == Feed.MAX_ROWS + 1, "свежая строка сверху (индекс 0)")

# HS — растровая иконка из строки base64, а не вектор: текстура обязана
# декодироваться в память без файлов игры, иначе лента снова уйдёт в
# текстовый фолбэк "HS".
func t_feed_hs_png() -> void:
	var Feed = preload("res://mods/VTK/VTKFeed.gd")
	var tex = Feed.Surface.png_texture(Feed.HS_PNG)
	ck(tex is Texture2D, "HS_PNG декодируется в текстуру")
	if tex is Texture2D:
		ck(tex.get_width() >= 32, "HS_PNG не мельче 32 px по ширине")
		ck(tex.get_height() > 0, "у HS_PNG есть высота")
	ck(Feed.Surface.png_texture("не-base64") == null, "битая строка даёт null, а не падение")

# Мина в ленте — растровая PNG-иконка в золоте #FFD669, как headshot:
# декодируется в память без файлов игры.
func t_feed_mine_png() -> void:
	var Feed = preload("res://mods/VTK/VTKFeed.gd")
	var tex = Feed.Surface.png_texture(Feed.MINE_PNG)
	ck(tex is Texture2D, "MINE_PNG декодируется в текстуру")
	if tex is Texture2D:
		ck(tex.get_width() >= 32, "MINE_PNG не мельче 32 px по ширине")
		ck(tex.get_height() > 0, "у MINE_PNG есть высота")

func t_feed_norm_weapon() -> void:
	var Feed = preload("res://mods/VTK/VTKFeed.gd")
	ck(Feed.norm_weapon("AKS-74U") == Feed.norm_weapon("AKS_74U"), "дефис и подчёркивание равны")
	ck(Feed.norm_weapon("AK-12") == Feed.norm_weapon("ak_12"), "регистр и дефис схлопываются")
	ck(Feed.norm_weapon(" HP DA ") == "hp_da", "пробелы по краям и внутри схлопываются")
	ck(Feed.norm_weapon("M28") == "m28", "простое имя не ломается")
	ck(Feed.norm_weapon("Remington 870") == Feed.norm_weapon("Remington-870"), "пробел и дефис равны")
	ck(Feed.norm_weapon("AKM") != Feed.norm_weapon("AKM_Magazine"), "магазин не путается со стволом")
	ck(Feed.norm_weapon("AKS-74U") == Items.norm_name("AKS-74U"),
		"лента нормализует имя тем же правилом, что и каталог")

func t_log_warn_once() -> void:
	var Log = preload("res://mods/VTK/VTKLog.gd")
	Log._warned.clear()
	# Промах при выключенном debug не защёлкивается: включив лог позже, мод
	# всё ещё сообщит о недостающей привязке.
	Log.enabled = false
	Log.warn_once("/root/Off", "behind the gate")
	ck(Log._warned.is_empty(), "warn_once: при выключенном логе след не ставится")
	Log.enabled = true
	Log.warn_once("/root/Nope", "missing A")
	Log.warn_once("/root/Nope", "missing A")
	Log.warn_once("/root/Other", "missing B")
	ck(Log._warned.size() == 2, "warn_once: один след на путь, повтор не плодит")
	ck(Log._warned.has("/root/Nope") and Log._warned.has("/root/Other"), "warn_once: оба пути помечены")
	Log.enabled = false
func t_feed_index_second_pass() -> void:
	var Feed = preload("res://mods/VTK/VTKFeed.gd")
	var renamed: Variant = Item.new()
	renamed.name = "RGAAN Renamed Rifle"
	renamed.resource_path = "res://Items/Weapons/AKS/AKS-74U.tres"
	renamed.type = "Weapon"
	renamed.slots = ["Primary"]
	Items.clear()
	Items.rebuild([renamed])
	ck(Items.item_by_name("AKS_74U") == renamed,
		"vtoroy prokhod po imeni fayla nakhodit pereimenovannyy predmet")
	ck(Feed.norm_weapon("AKS_74U") == Items.norm_name("AKS-74U"),
		"lenta normalizuet imya uzla tem zhe pravilom, chto i katalog")
	Items.clear()

# Плашка, чтение убежища и каденция тика жили двумя копиями в счётчике и ленте:
# контракт общих частей держим здесь, чтобы копии снова не разошлись.
func t_hud_shared() -> void:
	var sb := Hud.plaque_style(1.0, 1.0)
	ck(is_equal_approx(sb.bg_color.a, 0.45), "плашка: чёрный 0.45")
	ck(is_equal_approx(sb.content_margin_left, 6.0) and is_equal_approx(sb.content_margin_right, 6.0),
		"плашка: поля 6 px по горизонтали")
	var bare := Hud.plaque_style()
	ck(is_equal_approx(bare.content_margin_top, 0.0) and is_equal_approx(bare.content_margin_bottom, 0.0),
		"плашка: у ленты без вертикальных полей")
	ck(Hud.in_shelter({"gameData": {"shelter": true}}), "убежище: gameData.shelter = true")
	ck(not Hud.in_shelter({"gameData": {"shelter": false}}), "убежище: shelter = false")
	ck(not Hud.in_shelter({"gameData": null}), "убежище: gameData нет")
	ck(not Hud.in_shelter(null), "убежище: интерфейса нет")
	var ticker = Hud.Ticker.new()
	ck(not ticker.step(0.3), "тикер: 0.3 с — ещё не тик")
	ck(ticker.step(0.3), "тикер: 0.6 с — тик")
	ck(not ticker.step(0.3), "тикер: остаток сброшен, тик снова через 0.5 с")


func t_hud_anchor_layout() -> void:
	var Hud = preload("res://mods/VTK/VTKHud.gd")
	var Feed = preload("res://mods/VTK/VTKFeed.gd")
	ck(Hud.ANCHOR_KEYS.size() == 6, "6 presetov yakorya")
	var l = Hud.anchor_layout("top_left")
	ck(l["anchor"] == Vector2(0, 0), "top_left anchor")
	ck(l["grow_h"] == Control.GROW_DIRECTION_END and l["grow_v"] == Control.GROW_DIRECTION_END, "top_left grow")
	ck(l["sx"] == 1 and l["sy"] == 1, "top_left sign")
	l = Hud.anchor_layout("bottom_right")
	ck(l["anchor"] == Vector2(1, 1), "bottom_right anchor")
	ck(l["sx"] == -1 and l["sy"] == -1, "bottom_right sign")
	l = Hud.anchor_layout("nope")
	ck(l["anchor"] == Vector2(0, 0), "invalid -> top_left")
	var c = Control.new()
	root.add_child(c)
	Hud.place_block(c, "top_right", 10, 20)
	ck(is_equal_approx(c.anchor_left, 1.0), "place anchor x")
	ck(is_equal_approx(c.offset_left, -10.0), "place offset sign x")
	c.free()

func t_hud_block_placement() -> void:
	var Feed = preload("res://mods/VTK/VTKFeed.gd")
	var block = Feed.new()
	root.add_child(block)
	var cp: Control = block._counter_label
	var feed: Control = block._feed_root
	var stack: Control = block._hud_stack
	ck(cp is Label, "counter is plain label (HUD style)")
	ck(stack is VBoxContainer, "hud stack is VBoxContainer")
	ck(cp.get_parent() == stack, "counter inside stack")
	for preset in Hud.ANCHOR_KEYS:
		block.apply_layout(preset, 10, 90, 16, preset, 10, 90)
		ck(feed.custom_minimum_size.x == 420.0, "feed fixed width 420 (%s)" % preset)
		ck(feed.get_parent() != stack, "feed is independent for %s" % preset)
	block.free()

func t_hud_skywatch_y() -> void:
	var Hud = preload("res://mods/VTK/VTKHud.gd")
	ck(is_equal_approx(Hud.skywatch_y(true, true, 55.0, 82.0, 32.0, 4.0), 86.0), "both visible -> below FPS")
	ck(is_equal_approx(Hud.skywatch_y(true, false, 55.0, 82.0, 32.0, 4.0), 59.0), "FPS hidden -> below MAP")
	ck(is_equal_approx(Hud.skywatch_y(false, true, 55.0, 55.0, 32.0, 4.0), 59.0), "MAP hidden -> below FPS row")
	ck(is_equal_approx(Hud.skywatch_y(false, false, 55.0, 82.0, 32.0, 4.0), 36.0), "both hidden -> right below counter")
	ck(is_equal_approx(Hud.skywatch_y(false, false, 0.0, 0.0, 200.0, 4.0), 204.0), "SkyWatch never above a moved counter")

# Счётчик, SkyWatch и лента — один вертикальный стек: общий X, авто-стек без
# магического перекрытия (фид не может наехать на SkyWatch).
func t_hud_stack_layout() -> void:
	var Hud = preload("res://mods/VTK/VTKHud.gd")
	var Feed = preload("res://mods/VTK/VTKFeed.gd")
	var block = Feed.new()
	root.add_child(block)
	var stack: Control = block._hud_stack
	var cp: Control = block._counter_label
	var sw: Control = block._skywatch_label
	var feed: Control = block._feed_root
	ck(stack is VBoxContainer, "HUD: one vertical stack")
	ck(cp.get_parent() == stack and sw.get_parent() == stack, "HUD: counter and SkyWatch share one container")
	ck(feed.get_parent() != stack, "HUD: feed is positioned separately")
	block.apply_layout("top_left", int(Hud.HUD_X), int(Hud.COUNTER_Y), 16, "top_left", int(Hud.HUD_X), 113)
	ck(is_equal_approx(stack.anchor_left, 0.0) and is_equal_approx(stack.anchor_top, 0.0), "top_left anchor")
	ck(is_equal_approx(stack.offset_left, Hud.HUD_X) and is_equal_approx(stack.offset_top, Hud.COUNTER_Y), "stack offset (33,10)")
	ck(is_equal_approx(stack.custom_minimum_size.x, Hud.STACK_WIDTH), "stack fixed width 420")
	ck(is_equal_approx(feed.custom_minimum_size.x, Hud.STACK_WIDTH), "feed fixed width 420")
	for preset in Hud.ANCHOR_KEYS:
		block.apply_layout(preset, 10, 90, 16, preset, 20, 200)
		var l: Dictionary = Hud.anchor_layout(preset)
		var a: Vector2 = l["anchor"]
		ck(is_equal_approx(stack.anchor_left, a.x) and is_equal_approx(stack.anchor_top, a.y),
			"stack anchor %s" % preset)
		ck(is_equal_approx(stack.offset_left, float(l["sx"]) * 10.0) and is_equal_approx(stack.offset_top, float(l["sy"]) * 90.0),
			"stack offset %s" % preset)
		ck(is_equal_approx(feed.anchor_left, a.x) and is_equal_approx(feed.anchor_top, a.y),
			"feed anchor %s" % preset)
		ck(is_equal_approx(feed.offset_left, float(l["sx"]) * 20.0) and is_equal_approx(feed.offset_top, float(l["sy"]) * 200.0),
			"feed offset %s" % preset)
		ck(cp.get_parent() == stack and sw.get_parent() == stack, "counter+skywatch stay in stack for %s" % preset)
	# default top-left: feed auto-shifts below skywatch when placed too high
	block.apply_layout("top_left", int(Hud.HUD_X), int(Hud.COUNTER_Y), 16, "top_left", int(Hud.HUD_X), 0)
	var min_feed_y: float = float(Hud.COUNTER_Y) + Hud.row_height(16.0) + block._info_spacer.custom_minimum_size.y + Hud.FEED_GAP
	ck(feed.offset_top >= min_feed_y - 0.1, "top-left feed auto-shifts below skywatch")
	ck(is_equal_approx(cp.position.x, 0.0) and is_equal_approx(sw.position.x, 0.0), "X is owned by the stack, not duplicated in labels")
	block.free()

func t_hud_stack_no_overlap() -> void:
	var Hud = preload("res://mods/VTK/VTKHud.gd")
	var counter_h: float = Hud.row_height(16.0)
	var map_bottom := 55.0
	var fps_bottom := 82.0
	for map_vis in [true, false]:
		for fps_vis in [true, false]:
			var sw_y: float = Hud.skywatch_y(map_vis, fps_vis, map_bottom, fps_bottom,
				Hud.COUNTER_Y + counter_h, Hud.ROW_GAP)
			var spacer: float = Hud.spacer_height(sw_y, Hud.COUNTER_Y, counter_h)
			var feed_y: float = Hud.COUNTER_Y + counter_h + spacer + counter_h + Hud.FEED_GAP
			ck(is_equal_approx(Hud.COUNTER_Y + counter_h + spacer, sw_y),
				"spacer puts SkyWatch under MAP/FPS (%s/%s)" % [str(map_vis), str(fps_vis)])
			ck(feed_y >= sw_y + counter_h + Hud.FEED_GAP,
				"feed starts below SkyWatch (%s/%s)" % [str(map_vis), str(fps_vis)])
	ck(is_equal_approx(Hud.spacer_height(86.0, Hud.COUNTER_Y, counter_h), 54.0), "both visible -> 54px spacer")
	ck(is_equal_approx(Hud.spacer_height(36.0, Hud.COUNTER_Y, counter_h), 4.0), "both hidden -> 4px spacer")
	ck(is_equal_approx(Hud.spacer_height(10.0, 100.0, 22.0), 0.0), "spacer clamps at 0")

func t_hud_font_metrics() -> void:
	var Hud = preload("res://mods/VTK/VTKHud.gd")
	ck(is_equal_approx(Hud.row_height(17.0), 23.0), "row_height(17)=23")
	ck(is_equal_approx(Hud.icon_size(17.0), 16.0), "icon_size(17)=16")
	ck(Hud.hs_fallback_size(17) == 11, "hs_fallback_size(17)=11")

func t_streak_helpers() -> void:
	var Feed = preload("res://mods/VTK/VTKFeed.gd")
	var evp = {"killer_kind": "player"}
	var r = Feed.streak_after_event(2, 2, evp)
	ck(int(r["current"]) == 3 and int(r["best"]) == 3, "igrok +1 i best")
	var eve = {"killer_kind": "enemy"}
	r = Feed.streak_after_event(3, 5, eve)
	ck(int(r["current"]) == 3 and int(r["best"]) == 5, "vrag bez izmeneniy best sokhranyayetsya")
	var rr = Feed.streak_reset(7)
	ck(int(rr["current"]) == 0 and int(rr["best"]) == 7, "reset current=0 best sokhranyayetsya")

func t_feed_distance_segment() -> void:
	var Feed = preload("res://mods/VTK/VTKFeed.gd")
	var ev := {
		"killer_kind": "player", "killer_name": "Player",
		"victim_kind": "enemy", "victim_name": "Bandit",
		"weapon": "AKM", "headshot": true, "grenade": false, "t": 0,
		"distance": 120.0,
	}
	ck(Feed.segments(ev, true).size() == 5, "distance segment added")
	ck(Feed.segments(ev, false).size() == 4, "show_distance=false hides distance")
	var selfev := {"self_death": true, "victim_kind": "enemy", "victim_name": "Bandit", "distance": 120.0, "t": 0}
	ck(Feed.segments(selfev, true).size() == 2, "self-death ignores distance segment")

func t_longest_kill_event() -> void:
	var Feed = preload("res://mods/VTK/VTKFeed.gd")
	var r = Feed.longest_kill_event(0.0, 120.0, 100.0, true)
	ck(bool(r["new_best"]) and is_equal_approx(float(r["best"]), 120.0), "first kill sets best and new_best")
	ck(str(r["message"]) == "New longest kill: 120m", "record toast")
	r = Feed.longest_kill_event(120.0, 110.0, 100.0, true)
	ck((not bool(r["new_best"])) and str(r["message"]) == "Long shot: 110m", "below record but far -> long shot")
	r = Feed.longest_kill_event(120.0, 80.0, 100.0, true)
	ck(str(r["message"]) == "", "below threshold -> no toast")
	r = Feed.longest_kill_event(120.0, 130.0, 100.0, false)
	ck(is_equal_approx(float(r["best"]), 130.0) and str(r["message"]) == "", "disabled: best updates, no toast")
	r = Feed.longest_kill_event(120.0, -1.0, 100.0, true)
	ck(is_equal_approx(float(r["best"]), 120.0) and str(r["message"]) == "", "no distance leaves best untouched")

# Строка SkyWatch в убежище: та же строка, но без сегмента погоды.
func t_lineformat_shelter_line() -> void:
	var LF = preload("res://mods/VTK/VTKLineFormat.gd")
	var full := LF.format_line("Rain", false, 5, 1, 1235.0, "Tuesday")
	ck(full.begins_with("Weather: Rain"), "строка: погода по умолчанию на месте")
	var bare := LF.format_line("Rain", false, 5, 1, 1235.0, "Tuesday", false)
	ck(not bare.contains("Weather:"), "строка без погоды: сегмента Weather нет")
	ck(bare == "Day 5  •  12:35", "строка без погоды: день и время остаются (" + bare + ")")
	var winter := LF.format_line("Rain", true, 5, 1, 1235.0, "Tuesday", false)
	ck(not winter.contains("Snow"), "строка без погоды: зимняя подмена тоже убрана")

# Правила видимости HUD на игровых узлах: экран загрузки, убежище, флаг
# перехода и размер шрифта. Узлы лежат по реальным путям игры, поэтому
# проверяется именно то правило, по которому HUD живёт в игре.
func t_hud_loading_shelter_visibility() -> void:
	var Feed = preload("res://mods/VTK/VTKFeed.gd")
	var w := _fake_game()
	var block = Feed.new()
	root.add_child(block)
	block.set_skywatch_enabled(true)
	ck(block._skywatch_label.visible, "обычное состояние: SkyWatch виден")
	# 1) Экран загрузки закрывает HUD целиком, а текст его не возвращает.
	w["screen"].visible = true
	block._apply_visibility()
	ck(not block._skywatch_label.visible, "загрузка: Screen виден -> SkyWatch скрыт")
	ck(block._counter_label.modulate.a == 0.0, "загрузка: счётчик скрыт")
	block._update_skywatch_text()
	ck(not block._skywatch_label.visible, "загрузка: обновление текста не возвращает видимость")
	w["screen"].visible = false
	block._apply_visibility()
	ck(block._skywatch_label.visible, "загрузка: Screen скрыт -> SkyWatch снова виден")
	w["iface"].gameData["isTransitioning"] = true
	block._apply_visibility()
	ck(not block._skywatch_label.visible, "загрузка: gameData.isTransitioning -> HUD скрыт")
	w["iface"].gameData["isTransitioning"] = false
	block._apply_visibility()
	ck(block._skywatch_label.visible, "загрузка: флаг снят -> HUD снова виден")
	# 2) Убежище: строка остаётся, но уже без погоды; счётчик скрыт.
	w["iface"].gameData["shelter"] = true
	block._process(0.6)
	ck(block._counter_label.modulate.a == 0.0, "убежище: счётчик скрыт")
	ck(block._skywatch_label.visible, "убежище: SkyWatch остаётся видимым")
	ck(not block._skywatch_label.text.begins_with("Weather:"), "убежище: строка без сегмента погоды")
	ck(block._skywatch_label.text.find("Day 5") != -1, "убежище: день остаётся в строке")
	# 3) Размер килфида не меняет счётчик и SkyWatch: они остаются на ванильном 16.
	block.apply_layout("top_left", 33, 10, 20, "top_left", 33, 113)
	ck(block._counter_label.get_theme_font_size("font_size") == 16, "размер: счётчик остаётся 16")
	ck(block._skywatch_label.get_theme_font_size("font_size") == 16, "размер: SkyWatch остаётся 16")
	block.free()
	w["map"].free()
	w["sim"].free()
	w["loader"].free()

# Счётчик и SkyWatch берут шрифт, размер и цвет только из ванильного HUD;
# настройка размера влияет только на строки килфида. Если HUD появился позже,
# стиль сам переприменяется, без залипания на фолбэке.
func t_hud_vanilla_font_style() -> void:
	var Feed = preload("res://mods/VTK/VTKFeed.gd")
	var w := _fake_game()
	var block = Feed.new()
	root.add_child(block)
	# Источника стиля ещё нет: не навязываем Lora и не фиксируем шрифт.
	block.apply_layout("top_left", 33, 10, 24, "top_left", 33, 113)
	ck(not block._styled_from_source, "до появления HUD стиль из источника не применён")
	ck(block._hud_font() == null, "нет жёсткой привязки к Lora до HUD")
	ck(block._counter_label.get_theme_font_size("font_size") == 16, "счётчик остаётся на ванильном 16 до HUD")
	ck(block._skywatch_label.get_theme_font_size("font_size") == 16, "SkyWatch остаётся на ванильном 16 до HUD")

	# Появился ванильный Info/Map со своим шрифтом, размером 18 и цветом.
	var fake_font := FontFile.new()
	var info := Control.new()
	info.name = "Info"
	w["hud"].add_child(info)
	var map := Label.new()
	map.name = "Map"
	map.add_theme_font_override("font", fake_font)
	map.add_theme_font_size_override("font_size", 18)
	map.add_theme_color_override("font_color", Color(0.2, 0.3, 0.4, 1.0))
	info.add_child(map)
	block._apply_visibility()

	ck(block._styled_from_source, "стиль сам переприменился, когда HUD стал доступен")
	ck(block._counter_label.get_theme_font("font") == fake_font, "счётчик берёт шрифт ванильного HUD")
	ck(block._skywatch_label.get_theme_font("font") == fake_font, "SkyWatch берёт шрифт ванильного HUD")
	ck(block._counter_label.get_theme_font_size("font_size") == 18, "счётчик берёт размер ванильного HUD")
	ck(block._skywatch_label.get_theme_font_size("font_size") == 18, "SkyWatch берёт размер ванильного HUD")
	ck(block._skywatch_label.get_theme_color("font_color") == Color(0.2, 0.3, 0.4, 1.0), "SkyWatch берёт цвет ванильного HUD")

	# Строки килфида используют отдельный feed_font_size, а не ванильный размер.
	block._add_row({"killer_kind": "player", "killer_name": "Player", "victim_kind": "enemy", "victim_name": "Bandit", "t": 0})
	var row_lbl := block._feed_root.get_child(0).get_child(0).get_child(0) as Label
	ck(row_lbl != null and row_lbl.get_theme_font_size("font_size") == 24, "килфид берёт feed_font_size = 24")
	block.apply_layout("top_left", 33, 10, 12, "top_left", 33, 113)
	ck(block._counter_label.get_theme_font_size("font_size") == 18, "смена feed_font_size не трогает счётчик")
	ck(block._skywatch_label.get_theme_font_size("font_size") == 18, "смена feed_font_size не трогает SkyWatch")

	block.free()
	w["map"].free()
	w["sim"].free()
	w["loader"].free()

# Игровой набор узлов по реальным путям: HUD, Interface с gameData, Simulation
# и Loader с экраном загрузки.
func t_hud_canvas_below_mod_panels() -> void:
	# Vanilla HUD lives on layer 0 (under RPG panel on layer 95), so VTK HUD
	# (counter, SkyWatch, feed) must share that layer instead of drawing above
	# other mods' panels.
	const Features = preload("res://mods/VTK/VTKFeatureHost.gd")
	var host := Features.new(root)
	host._ensure_hud()
	var canvas = host._hud_canvas
	ck(canvas != null and canvas is CanvasLayer, "HUD canvas created")
	if canvas is CanvasLayer:
		ck((canvas as CanvasLayer).layer == 0, "HUD canvas layer is 0, got " + str((canvas as CanvasLayer).layer))
		ck(String(canvas.name) == "VTKKC_Canvas", "HUD canvas name kept for external observers")
	host._hud_canvas.queue_free()
	host._hud_node.queue_free()

func _fake_game() -> Dictionary:
	var map := Node.new()
	map.name = "Map"
	root.add_child(map)
	var core := Node.new()
	core.name = "Core"
	map.add_child(core)
	var ui := Node.new()
	ui.name = "UI"
	core.add_child(ui)
	var iface := FakeIface.new()
	iface.name = "Interface"
	ui.add_child(iface)
	var hud := Control.new()
	hud.name = "HUD"
	ui.add_child(hud)
	var sim := FakeSim.new()
	sim.name = "Simulation"
	root.add_child(sim)
	var loader := Node.new()
	loader.name = "Loader"
	root.add_child(loader)
	var screen := Control.new()
	screen.name = "Screen"
	# В игре экран загрузки скрыт, пока идёт анимация Fade_In_Loading.
	screen.visible = false
	loader.add_child(screen)
	return {"map": map, "hud": hud, "iface": iface, "sim": sim, "loader": loader, "screen": screen}
