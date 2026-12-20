extends Node
const Paths = preload("res://mods/VTK/VTKPaths.gd")
const Log = preload("res://mods/VTK/VTKLog.gd")

var _registered: bool = false
# Stable contract marker for observers (RTV MiniHUD). We bump this ONLY when
# observation semantics change (lethal gate, dedup, kill_event payload/ordering).
# Cosmetic or perf changes never bump it; not pinned against source hashes.
const OBSERVER_CONTRACT := 1
var _lib = null
var _kill_count: int = 0
# Хэндлы всех 27 хуков: единственный источник цифры в логе регистрации.
var _hook_ids: Array[int] = []

const KC = preload("res://mods/VTK/VTKKillCounter.gd")
const Notes = preload("res://mods/VTK/VTKNotes.gd")
const CraftNotes = preload("res://mods/VTK/VTKCraftNotes.gd")
const VTKDeposits = preload("res://mods/VTK/VTKDeposits.gd")
const VTKData = preload("res://mods/VTK/VTKData.gd")
const EquipFlow = preload("res://mods/VTK/VTKEquip.gd")
const Items := preload("res://mods/VTK/VTKItemStore.gd")
const ConfigRec := preload("res://mods/VTK/VTKConfig.gd")
const SEASONS := preload("res://mods/VTK/VTKSeasons.gd")
const SEASON_DRV := preload("res://mods/VTK/VTKSeasonDriver.gd")
const Blasts := preload("res://mods/VTK/VTKBlasts.gd")
const HIT_WINDOW_MSEC := 15000
const SEEN_DEATHS_TTL_MSEC := 600000
# Сезон меняется раз в season_cycle_days: проверять его 60 раз в секунду
# незачем, а get_node_or_null по /root/Simulation — не бесплатная операция.
const SEASON_APPLY_SEC := 0.5
# Обход _seen_deaths/_last_damager идёт физическим кадром контроллера; полезная
# работа — только чистка записей, поэтому 500 мс достаточно.
const SWEEP_MSEC := 500

var _equip_on: bool = true
# Имя игрока в ленте. Дефолт совпадает с прежним литералом: без настройки
# поведение мода не меняется.
var _player_name: String = "Player"
var _pickup_pending: int = 0
# Авто-экип из контейнера: запоминаем узел/ресурс/количество между pre и post.
var _xfer_node: Node = null
var _xfer_res = null
var _xfer_amount: int = 0
var _drag_node: Node = null
var _drag_res = null
var _drag_amount: int = 0
# Интерфейс живёт до выгрузки карты; путь резолвим один раз, не каждый кадр.
var _iface_cache = null

signal kill_event(ev: Dictionary)
signal player_died
signal new_game_started
signal travel_arrived
# Взвод мины: VTKMines вешает на него дым. Флаг «чей» сигналу не нужен.
signal mine_detonated(pos: Vector3)

var _last_damager: Dictionary = {}
var _seen_deaths: Dictionary = {}
# Кольцо недавних взводов: ai-explosiondamage с id == null приходит без
# бросившего, и покрывающая запись восстанавливает убийцу.
var _blasts: Array = []

var _craft_state: Dictionary = {}
var _craft_loaded: bool = false
var _pending_craft_key: String = ""
var _craft_node_added: bool = false
var _craft_scan_queued: bool = false
var _sweep_at: int = 0

# [DEBUG-NOTESFPS] Временные счётчики для диагностики просадки с открытой
# вкладкой Notes. Печатаются только при включённом Debug log, раз в 2 секунды,
# и обнуляются после каждого отчёта. Удалить вместе с диагностикой.
const PERF_REPORT_SEC := 2.0
var _perf_t: float = 0.0
var _perf_node_added: int = 0
var _perf_node_pass: int = 0
var _perf_node_craft: int = 0
var _perf_scan: int = 0
var _perf_scan_us: int = 0
var _perf_notes: int = 0
var _perf_notes_us: int = 0
var _perf_tasks: int = 0
var _perf_cards: int = 0
var _perf_augment: int = 0

var _gd_node = null

# Динамические сезоны: драйвер сцены поднимается лениво, только если забег начат
# сезоном Dynamic (3) и настройка включена. Текущий сезон выводится из дня, а не
# хранится: стартовый offset фиксируется один раз на старте забега.
var _season_driver: Variant = null
var _dyn_enabled := false
var _dyn_start_offset := 1
# Выбор из MCM ("random"/"spring"/...), с которым начат забег. Нужен, чтобы
# отличать явную смену настройки от её повторного применения на каждом MCM.
var _dyn_start_choice := ""
var _dyn_cycle_days := 30
var _dyn_last_idx := -1
var _season_poll: float = 0.0
var _dyn_visuals := true
var _scene_ref: Node = null
# Вне зимы vanilla (ItemEffects) не размораживает еду, поэтому замёрзшая зимой
# еда так и остаётся ледяной после смены сезона. В тёплое время года тикаем
# разморозку сами, пока включены динамические сезоны.
var _thaw_timer: float = 0.0
const THAW_CYCLE := 5.0

# Ironman respawn drops you somewhere random out of these instead of always
# Highway, so a death run can't be re-learned as one fixed route.
const IRONMAN_MAPS := ["Highway", "School", "Outpost", "Apartments"]

func _ready() -> void:
	name = "VTKHooks"
	Log.log("[VTK] Hooks node ready, RTVModLib=" + str(Engine.has_meta("RTVModLib")))
	_ensure_craft_node_added()

func get_kill_count() -> int:
	return _kill_count

func reset_kills() -> void:
	_kill_count = 0
	_last_damager.clear()
	_seen_deaths.clear()

func _process(delta: float) -> void:
	if not _registered:
		_try_register()
	# Смена сцены редка, lookup по MENU_DYNAMIC_SELECT оправдан только на ней.
	# restore раньше звали лишь новый забег и загрузка сейва: выход в меню из
	# Dynamic-забега оставлял сезонную тонировку в общих материалах (§7.3-5 —
	# подтверждено игроком). Внутри забега lookup промахнётся, смена карты
	# между картами игры тонировку не трогает; смерть/рестарт покрывает
	# _season_new_run.
	var sc := get_tree().current_scene
	if sc != null and sc != _scene_ref:
		_scene_ref = sc
		if _dyn_enabled and sc.has_node(Paths.MENU_DYNAMIC_SELECT):
			_season_restore()
	if _dyn_enabled:
		_season_poll += delta
		if _season_poll >= SEASON_APPLY_SEC:
			_season_poll -= SEASON_APPLY_SEC
			_season_apply()
		if _season_driver != null:
			_season_driver.tick(delta)
		_thaw_frozen_food(delta)
	# [DEBUG-NOTESFPS] Отчёт только при Debug log; без галочки — несколько
	# прибавлений к int за кадр и никакого вывода.
	if Log.enabled:
		_perf_report(delta)

func _perf_report(delta: float) -> void:
	_perf_t += delta
	if _perf_t < PERF_REPORT_SEC:
		return
	var span := _perf_t
	_perf_t = 0.0
	var iface = _resolve_interface()
	var notes_on := false
	var craft_on := false
	var tasks_on := false
	var supply_on := false
	if iface != null and is_instance_valid(iface):
		var nu = iface.get("notesUI")
		var cu = iface.get("craftingUI")
		var tu = iface.get("tasksUI")
		var su = iface.get("supplyUI")
		notes_on = nu != null and nu is CanvasItem and (nu as CanvasItem).visible
		craft_on = cu != null and cu is CanvasItem and (cu as CanvasItem).visible
		tasks_on = tu != null and tu is CanvasItem and (tu as CanvasItem).visible
		supply_on = su != null and su is CanvasItem and (su as CanvasItem).visible
	Log.log("[VTK][perf][DEBUG-NOTESFPS] fps=" + str(Engine.get_frames_per_second()) \
		+ " ui(notes=" + str(notes_on) + ",craft=" + str(craft_on) \
		+ ",tasks=" + str(tasks_on) + ",supply=" + str(supply_on) \
		+ ",paused=" + str(get_tree().paused) + ")" \
		+ " per_s node_added=" + str(_perf_node_added / span) \
		+ " pass=" + str(_perf_node_pass / span) \
		+ " craft=" + str(_perf_node_craft / span) \
		+ " scan=" + str(_perf_scan / span) \
		+ " notes=" + str(_perf_notes / span) \
		+ " tasks=" + str(_perf_tasks / span) \
		+ " cards=" + str(_perf_cards / span) \
		+ " augment=" + str(_perf_augment / span) \
		+ " us_total scan=" + str(_perf_scan_us) + " notes=" + str(_perf_notes_us))
	_perf_node_added = 0
	_perf_node_pass = 0
	_perf_node_craft = 0
	_perf_scan = 0
	_perf_scan_us = 0
	_perf_notes = 0
	_perf_notes_us = 0
	_perf_tasks = 0
	_perf_cards = 0
	_perf_augment = 0

func set_equip_enabled(on: bool) -> void:
	_equip_on = on

func set_player_name(v: String) -> void:
	var name := v.strip_edges()
	_player_name = name if name != "" else "Player"

# Разморозка еды в тёплые сезоны: vanilla делает это только при season==2
# (зима, в укрытии/у огня), поэтому после смены сезона на весну/лето/осень
# замёрзшая еда навсегда оставалась "Frozen". Здесь та же механика, что Melt в
# Interface.gd, но без привязки к укрытию — в тёплое время года еда оттаивает сама.
func _thaw_frozen_food(delta: float) -> void:
	if _dyn_last_idx < 0 or _dyn_last_idx == 3:
		_thaw_timer = 0.0
		return
	_thaw_timer += delta
	if _thaw_timer <= THAW_CYCLE:
		return
	_thaw_timer = 0.0
	var iface = get_node_or_null(Paths.INTERFACE)
	if iface == null or not is_instance_valid(iface):
		return
	var ig = iface.get("inventoryGrid")
	if ig == null or not (ig is Node):
		return
	var meltables: Array = []
	for child in ig.get_children():
		if child == null or not is_instance_valid(child):
			continue
		var sd = child.get("slotData")
		if sd == null:
			continue
		if str(sd.get("state")) == "Frozen":
			meltables.append(child)
	if meltables.is_empty():
		return
	var item = meltables.pick_random()
	var sd = item.get("slotData")
	if sd == null:
		return
	sd.set("state", "")
	if item.has_method("UpdateDetails"):
		item.call("UpdateDetails")

const GAME_DATA_RES := Paths.GAME_DATA

func _resolve_gamedata() -> Variant:
	if _gd_node != null and is_instance_valid(_gd_node):
		return _gd_node
	# Only the real resource: GameData.tres is a known path (Paths.GAME_DATA).
	# Scanning the tree for a node that happens to expose isDead/permadeath was a
	# guess that could latch onto an unrelated object; the typed load is exact.
	if ResourceLoader.exists(GAME_DATA_RES):
		var direct = load(GAME_DATA_RES)
		if direct != null:
			_gd_node = direct
	return _gd_node

func _try_register() -> void:
	if Engine.has_meta("RTVModLib"):
		_lib = Engine.get_meta("RTVModLib")
		if _lib.get("_is_ready"):
			_do_register()
		else:
			if not _lib.frameworks_ready.is_connected(_do_register):
				_lib.frameworks_ready.connect(_do_register)
	else:
		var mml = get_node_or_null(Paths.RTVMODLIB)
		if mml == null:
			mml = get_node_or_null(Paths.MML)
		if mml and mml.has_method("hook"):
			_lib = mml
			_do_register()

func _do_register() -> void:
	if _registered:
		return
	if _lib == null and Engine.has_meta("RTVModLib"):
		_lib = Engine.get_meta("RTVModLib")
	if _lib == null or not _lib.has_method("hook"):
		Log.log("[VTK] Cannot register hooks: no RTVModLib")
		return
	Log.log("[VTK] Registering hooks...")
	_hook_ids.append(_lib.hook("controller-_physics_process-post", _on_controller_process))
	_hook_ids.append(_lib.hook("ai-weapondamage-pre", _on_ai_weapon_damage))
	_hook_ids.append(_lib.hook("ai-explosiondamage-pre", _on_ai_explosion))
	_hook_ids.append(_lib.hook("ai-death-pre", _on_ai_death))
	_hook_ids.append(_lib.hook("trader-completetask-post", _on_task_completed))
	_hook_ids.append(_lib.hook("interface-initializenotes-post", _on_notes_rendered))
	_hook_ids.append(_lib.hook("interface-initializetasks-post", _on_tasks_rendered))
	_hook_ids.append(_lib.hook("interface-startinput-post", _on_tasks_startinput))
	_hook_ids.append(_lib.hook("interface-resetinput-post", _on_tasks_resetinput))
	_hook_ids.append(_lib.hook("task-_on_complete_pressed", _on_task_complete_pressed))
	_hook_ids.append(_lib.hook("task-_on_add_pressed-post", _on_task_add_pressed_post))
	_hook_ids.append(_lib.hook("task-_on_remove_pressed-post", _on_task_remove_pressed_post))
	_hook_ids.append(_lib.hook("loader-newgame-post", _on_newgame_post))
	_hook_ids.append(_lib.hook("compiler-spawn-post", _on_compiler_spawn))
	_hook_ids.append(_lib.hook("death-_ready-post", _on_death_ready))
	_hook_ids.append(_lib.hook("death-_on_load_pressed", _on_death_load_pressed))
	_hook_ids.append(_lib.hook("loader-loadcharacter-post", _on_loadcharacter_post))
	_hook_ids.append(_lib.hook("context-update-post", _on_context_update_post))
	# replace-хук возвращает -1, если слот replace уже занят другим модом;
	# pre-хук надёжен для slot-case (ванильное тело печатает Null при contextGrid==null).
	_hook_ids.append(_lib.hook("interface-contexttake-pre", _on_context_take_pre))
	_hook_ids.append(_lib.hook("interface-contextsplit-pre", _on_context_split_pre))
	_hook_ids.append(_lib.hook("interface-contexttake", _on_context_take_replace))
	_hook_ids.append(_lib.hook("interface-contextsplit", _on_context_split_replace))
	_hook_ids.append(_lib.hook("pickup-interact-pre", _on_pickup_interact_pre))
	_hook_ids.append(_lib.hook("pickup-interact-post", _on_pickup_interact_post))
	_hook_ids.append(_lib.hook("interface-fasttransfer-pre", _on_fasttransfer_pre))
	_hook_ids.append(_lib.hook("interface-fasttransfer-post", _on_fasttransfer_post))
	_hook_ids.append(_lib.hook("interface-contexttransfer-pre", _on_contexttransfer_pre))
	_hook_ids.append(_lib.hook("interface-contexttransfer-post", _on_contexttransfer_post))
	_hook_ids.append(_lib.hook("interface-grab-pre", _on_grab_pre))
	_hook_ids.append(_lib.hook("interface-release-post", _on_release_post))
	_hook_ids.append(_lib.hook("interface-enabletools-post", _on_enabletools_post))
	# Выстрел по мине: WeaponRig.Raycast — единственный вызов InstantDetonate.
	_hook_ids.append(_lib.hook("weaponrig-raycast-post", _on_weapon_raycast))
	_registered = true
	Log.log("[VTK] Per-frame hooks registered (" + str(_hook_ids.size()) + " hooks)")

# Compiler.Spawn() - точный момент готовности карты: контроллер уже расставлен
# ванилой (Compiler.gd:205-220). Телепорт ждёт именно это, а не крутит кадры.
func _on_compiler_spawn() -> void:
	if _dyn_enabled:
		_season_apply()
		if _season_driver != null:
			_season_driver.on_world_ready()
	travel_arrived.emit()

# Late Start (and any mod that saves the world from its own loader-newgame-post
# handler) writes world.difficulty from gameData.difficulty. That value is stale:
# the new-game menu passes difficulty to Loader.NewGame as an argument but never
# stores it in gameData, whose difficulty is only assigned by Loader.LoadWorld
# from a previous save. Left alone, a difficulty-3 run is persisted back as 1 and
# LoadWorld no longer restores permadeath. Sync the live value and patch the saved
# world so the chosen difficulty survives regardless of hook order.
func _on_newgame_post(difficulty, season) -> void:
	_traders_cache = null
	_traders_cached = false	# Граница забега: счёт и атрибуции прошлого забега не должны дотянуться
	# до нового, когда HUD был выключен в момент рестарта (сцену считывает
	# только включённый счётчик). В set_enabled нельзя - его зовёт
	# apply_config на каждом применении MCM, счёт посреди забега обнулился бы.
	reset_kills()
	new_game_started.emit()
	var diff := int(difficulty)
	var gd = _resolve_gamedata()
	if gd != null:
		gd.set("difficulty", diff)
		if diff == 3:
			gd.set("permadeath", true)
	patch_world_difficulty(diff)
	_season_new_run(int(season))
	Log.log("[VTK] newgame-post: difficulty=" + str(diff) + " season=" + str(int(season)))

func patch_world_difficulty(diff: int) -> void:
	var path := Paths.WORLD_SAVE
	if not FileAccess.file_exists(path):
		return
	var world = load(path)
	if world == null or world.get("difficulty") == null:
		return
	world.set("difficulty", diff)
	ResourceSaver.save(world, path)

func _on_loadcharacter_post() -> void:
	Log.log("[VTK] loadcharacter-post")
	# Сейв загружен в том же процессе: кэш TraderSave (_traders_cache) может
	# указывать на объект прошлого забега, поэтому инвалидируем его перед
	# чтением свежих данных. Граница забега, как _on_newgame_post.
	_traders_cache = null
	_traders_cached = false
	_season_resume()

# --- Динамические сезоны ----------------------------------------------------
# Идут только в забеге, начатом сезоном Dynamic (Menu передаёт season=3 в
# Loader.NewGame). NewGame пересоздаёт Traders.tres, поэтому мета vtk_season
# пишется на свежий файл сразу после старта и хранит только стартовые
# параметры (случайный стартовый сезон фиксируется один раз). Текущий сезон
# всегда выводится из Simulation.day, отдельно его хранить не нужно.
const SEASON_META := "vtk_season"
const MCM_CONFIG := "user://MCM/vostok-toolkit/config.ini"
const DYNAMIC_SEASON := 3

func _season_new_run(season: int) -> void:
	_season_poll = 0.0
	_season_restore()
	_dyn_last_idx = -1
	_dyn_enabled = false
	if season != DYNAMIC_SEASON:
		return
	var cfg := _season_config()
	if not cfg.season_enabled:
		Log.log("[VTK] dynamic seasons: disabled by config")
		return
	# "random" перекатывается здесь - один раз за забег; выбор фиксируется в мете.
	_dyn_start_choice = SEASONS.choice_key(str(cfg.season_start))
	_dyn_start_offset = _season_offset_of(_dyn_start_choice)
	_dyn_cycle_days = cfg.season_cycle_days
	_dyn_visuals = cfg.season_visuals
	_dyn_enabled = true
	_season_meta_write({
		"dynamic": true,
		"start_choice": _dyn_start_choice,
		"start_offset": _dyn_start_offset,
		"cycle_days": _dyn_cycle_days,
	})
	_season_apply()
	Log.log("[VTK] dynamic seasons: start_offset=" + str(_dyn_start_offset))

# Загрузка сейва: хук newgame-post не звался, параметры забега берём из меты.
# Пустая мета (чужой слот без динамики) состояние текущей сессии не трогает.
func _season_resume() -> void:
	_season_poll = 0.0
	var m := _season_meta()
	var sim = get_node_or_null(Paths.SIMULATION)
	var sim_season = sim.get("season") if sim != null else null
	Log.log("[VTK][season-diag] resume: meta_empty=" + str(m.is_empty()) + " day=" + str(_season_day()) + " sim_season=" + str(sim_season) + " meta=" + str(m))
	if m.is_empty():
		return
	if not bool(m.get("dynamic", false)):
		Log.log("[VTK][season-diag] resume: meta not dynamic, restoring")
		_season_restore()
		_dyn_enabled = false
		_dyn_last_idx = -1
		return
	var cfg := _season_config()
	# Тумблер выключен - динамика не должна включаться обратно на загрузке карты.
	if not cfg.season_enabled:
		Log.log("[VTK][season-diag] resume: disabled by config, restoring")
		_dyn_enabled = false
		_dyn_last_idx = -1
		_season_restore()
		return
	_dyn_start_offset = clampi(int(m.get("start_offset", _dyn_start_offset)), 0, SEASONS.SEASONS.size() - 1)
	_dyn_cycle_days = maxi(1, int(m.get("cycle_days", _dyn_cycle_days)))
	_dyn_visuals = cfg.season_visuals
	# Мета старых версий не знала выбора - восстанавливаем его из offset,
	# иначе первый же apply() в MCM переиграл бы забег.
	var saved := str(m.get("start_choice", ""))
	_dyn_start_choice = saved if saved != "" else SEASONS.seed_choice(str(cfg.season_start), _dyn_start_offset)
	_dyn_enabled = true
	_dyn_last_idx = -1
	Log.log("[VTK][season-diag] resume: choice=" + str(_dyn_start_choice) + " offset=" + str(_dyn_start_offset) + " cycle=" + str(_dyn_cycle_days) + " visuals=" + str(_dyn_visuals) + " day=" + str(_season_day()) + " sim_season=" + str(sim_season))
	if _season_driver != null:
		_season_driver.reset_transition()
	_season_apply()

# MCM зовёт это на каждом закрытии меню и на каждом изменении настройки, поэтому
# стартовый сезон забега меняется только при явной смене выбора: иначе каждое
# открытие MCM переигрывало бы цикл, а "random" перекатывался бы заново.
func apply_season_config() -> void:
	var cfg := _season_config()
	if not cfg.season_enabled:
		if _dyn_enabled:
			_dyn_enabled = false
			_dyn_last_idx = -1
			_season_restore()
		return
	if not _dyn_enabled:
		# Тумблер включили посреди Dynamic-забега: параметры берём из меты.
		_season_resume()
		return
	var choice := SEASONS.choice_key(str(cfg.season_start))
	var cycle := maxi(1, int(cfg.season_cycle_days))
	var rebind := SEASONS.rebind_needed(_dyn_start_choice, choice)
	var cycle_changed := cycle != _dyn_cycle_days
	_dyn_cycle_days = cycle
	_dyn_visuals = cfg.season_visuals
	if rebind:
		# Явная смена "Starting season" переигрывает забег с выбранного сезона.
		_dyn_start_choice = choice
		_dyn_start_offset = _season_offset_of(choice)
	_dyn_last_idx = -1
	_season_apply()
	if rebind or cycle_changed:
		_season_meta_write({
			"dynamic": true,
			"start_choice": _dyn_start_choice,
			"start_offset": _dyn_start_offset,
			"cycle_days": _dyn_cycle_days,
		})
	Log.log("[VTK] season config applied: start=" + str(_dyn_start_choice) + " cycle=" + str(_dyn_cycle_days) + " visuals=" + str(_dyn_visuals) + " rebind=" + str(rebind))

func _season_restore() -> void:
	if _season_driver != null:
		_season_driver.restore()

func _season_apply() -> void:
	if not _dyn_enabled:
		return
	if _season_driver == null:
		_season_driver = SEASON_DRV.new()
	var idx := SEASONS.resolve_index(_season_day(), _dyn_cycle_days, _dyn_start_offset)
	var sim = get_node_or_null(Paths.SIMULATION)
	var sim_before = sim.get("season") if sim != null else null
	Log.log("[VTK][season-diag] apply: day=" + str(_season_day()) + " idx=" + str(idx) + " name=" + str(SEASONS.SEASONS[idx]) + " last_idx=" + str(_dyn_last_idx) + " sim_before=" + str(sim_before) + " visuals=" + str(_dyn_visuals) + " driver_last=" + str(_season_driver._last_index))
	if idx == _dyn_last_idx:
		return
	_season_driver.set_season(idx, true, _dyn_visuals)
	# Мир может быть ещё не поднят (start до Compiler.Spawn) - драйвер молча
	# пропустит; тогда отметку не ставим и повторим на compiler-spawn-post.
	var sim_after = sim.get("season") if sim != null else null
	Log.log("[VTK][season-diag] apply-result: idx=" + str(idx) + " driver_last=" + str(_season_driver._last_index) + " sim_after=" + str(sim_after))
	if int(_season_driver._last_index) != idx:
		return
	_dyn_last_idx = idx
	Log.log("[VTK] season -> " + str(SEASONS.SEASONS[idx]))

func _season_day() -> int:
	var sim = get_node_or_null(Paths.SIMULATION)
	if sim != null:
		var d = sim.get("day")
		if d != null:
			return int(d)
	return 1

func _season_offset_of(choice: String) -> int:
	return SEASONS.start_offset_for(choice)

func _season_config() -> ConfigRec:
	var c: ConfigRec = ConfigRec.new()
	var cf := ConfigFile.new()
	if cf.load(MCM_CONFIG) == OK:
		c.read(cf)
	return c

func _season_meta() -> Dictionary:
	return VTKData.trader_meta(_traders(), SEASON_META)

func _season_meta_write(data: Dictionary) -> void:
	VTKData.trader_meta_write(_traders(), SEASON_META, data)

# --- Контекстное меню предмета: Destroy вне декора --------------------------
# Удаление в игре — ванильная кнопка Destroy в Context (Panel/Margin/Buttons/
# Destroy) с удержанием: Context._physics_process -> DestroyProgress копит
# Progress, при >=100 зовёт Interface.ContextDestroy(). Но ванила показывает её
# только в режиме декора (gameData.decor). Для предмета в гриде мод показывает
# ту же кнопку вне декора и переименовывает в "Delete" — отдельной кнопки мод
# не держит, вся логика удержания/прогресса/удаления остаётся ванильной.
# Пост-хук нужен потому, что ванильный Update в начале прячет всех детей
# контейнера, а Progress сбрасываем, чтобы открытие меню не начиналось с
# накопленного прошлого значения.
func _on_context_update_post(_slot_data) -> void:
	var ctx = _lib._caller if _lib else null
	if ctx == null or not is_instance_valid(ctx):
		return
	var destroy_btn = ctx.get_node_or_null("Panel/Margin/Buttons/Destroy")
	if destroy_btn == null or not (destroy_btn is Button):
		return
	destroy_btn.text = "Delete"
	var iface = _context_interface(ctx)
	if iface == null or not is_instance_valid(iface):
		return
	if iface.get("contextGrid") == null or iface.get("contextItem") == null:
		return
	destroy_btn.show()
	var progress = destroy_btn.get_node_or_null("Progress")
	if progress != null and progress is ProgressBar:
		progress.value = 0.0

func _context_interface(ctx):
	var iface = ctx.get("interface") if ctx != null else null
	if iface == null:
		iface = _resolve_interface()
	return iface

# Ванильные кнопки несут персональный theme_override_font_sizes/font_size (12),
# а не общий для темы Button; новый Button унаследовал бы дефолт темы (16).
# Берём размер у соседа-ванилы, пропуская наши VTK*-кнопки, и не привязываемся
# к жёсткому числу, если игра его сменит.
func _sibling_button_font_size(buttons) -> int:
	for child in buttons.get_children():
		if child is Button and not str(child.name).begins_with("VTK"):
			return child.get_theme_font_size("font_size")
	return 12

# --- Take/Split из слота экипировки ----------------------------------------
# Ванильные ContextTake/ContextSplit требуют contextGrid != null и в слоте
# молча выходят: кнопки в меню есть, эффекта нет. Если предмет лежит в слоте,
# сами возвращаем долю стака в инвентарь (AutoStack/Create) и пропускаем
# ванильное тело; для предметов в гриде не вмешиваемся (contextGrid != null).
func _on_context_take_pre() -> void:
	_context_slot_share(true)

func _on_context_split_pre() -> void:
	_context_slot_share(false)

func _on_context_take_replace() -> void:
	_context_slot_share(true)

func _on_context_split_replace() -> void:
	_context_slot_share(false)

func _context_slot_share(is_take: bool) -> void:
	var iface = _lib._caller if _lib else null
	if iface == null or not is_instance_valid(iface):
		return
	if iface.get("contextGrid") != null:
		return
	var item = iface.get("contextItem")
	var slot = iface.get("contextSlot")
	if item == null or slot == null or not is_instance_valid(item):
		return
	var sd = item.get("slotData")
	if sd == null:
		return
	var res = sd.get("itemData")
	if res == null:
		return
	var amount := int(VTKData.prop(sd, "amount", 0))
	if amount <= 0:
		# Если amount=0 у нестакающегося предмета, берём defaultAmount, как
		# показывает игра в гриде инвентаря.
		amount = int(VTKData.prop(res, "defaultAmount", 1)) if bool(VTKData.prop(res, "stackable", false)) else 1
		if amount <= 0:
			amount = 1
	var share := EquipFlow.take_share(int(res.get("defaultAmount"))) if is_take else EquipFlow.split_share(amount)
	if share <= 0:
		return
	if share > amount:
		share = amount
	var left := amount - share
	var ig = iface.get("inventoryGrid")
	var new_sd = SlotData.new()
	new_sd.itemData = res
	new_sd.amount = share
	if ig != null and is_instance_valid(ig):
		if not iface.AutoStack(new_sd, ig):
			iface.Create(new_sd, ig, true)
	if left <= 0:
		sd.set("amount", 0)
		var hint = slot.get("hint")
		if hint != null and hint is CanvasItem:
			hint.show()
		item.queue_free()
	else:
		sd.set("amount", left)
		if item.has_method("UpdateDetails"):
			item.UpdateDetails()
	if iface.has_method("HideContext"):
		iface.HideContext()
	if iface.has_method("Reset"):
		iface.Reset()
	if iface.has_method("PlayStack"):
		iface.PlayStack()
	if _lib != null:
		_lib.skip_super()

func _resolve_interface() -> Node:
	if _iface_cache != null and is_instance_valid(_iface_cache):
		return _iface_cache
	var root = get_tree().root
	if root == null:
		return null
	_iface_cache = root.get_node_or_null(Paths.INTERFACE)
	return _iface_cache

# Авто-экип по событию подбора: Pickup.Interact удалил узел, значит предмет
# лёг в инвентарь. Переносим в слот ровно подобранное количество (не больше
# свободного места), отложенное в инвентаре не трогаем.
func _on_pickup_interact_pre() -> void:
	_pickup_pending = 0
	if not _equip_on or _lib == null:
		return
	var p = _lib._caller
	if p == null or not is_instance_valid(p):
		return
	var sd = p.get("slotData")
	if sd == null:
		return
	var res = sd.get("itemData")
	if res == null or not EquipFlow.is_equipment(res):
		return
	var amt := int(sd.get("amount"))
	_pickup_pending = amt if amt > 0 else 1

func _on_pickup_interact_post() -> void:
	var picked := _pickup_pending
	_pickup_pending = 0
	if not _equip_on or picked <= 0 or _lib == null:
		return
	var p = _lib._caller
	# Подбор удался только если ванильный Interact вызвал queue_free.
	if p == null or not is_instance_valid(p) or not p.is_queued_for_deletion():
		return
	var sd = p.get("slotData")
	if sd == null:
		return
	var res = sd.get("itemData")
	if res == null or not EquipFlow.is_equipment(res):
		return
	var iface = p.get("interface")
	if iface == null or not is_instance_valid(iface):
		iface = _resolve_interface()
	if iface == null or not is_instance_valid(iface):
		return
	var ig = iface.get("inventoryGrid")
	if ig == null or not is_instance_valid(ig):
		return
	_equip_picked(iface, ig, res, picked)

# --- Авто-экип из контейнера ------------------------------------------------
# Двойной клик (FastTransfer), контекстное Transfer (ContextTransfer) и
# перетаскивание (Grab/Release) переносят предмет из открытого контейнера в
# инвентарь. Ловим успешный перенос и уводим предмет в слот, как при подборе с
# земли. Источник — только контейнер (его грид назван "Container"), торговец не
# задет. Успех: узел либо слился в стек (queue_free), либо переехал в
# inventoryGrid; иначе предмет остался в контейнере и трогать нечего.

func _xfer_arm(grid, item) -> void:
	_xfer_node = null
	_xfer_res = null
	_xfer_amount = 0
	if not _equip_on or grid == null or item == null:
		return
	if not is_instance_valid(grid) or not is_instance_valid(item):
		return
	var parent = grid.get_parent()
	if parent == null or str(parent.name) != "Container":
		return
	var sd = item.get("slotData")
	if sd == null:
		return
	var res = sd.get("itemData")
	if res == null or not EquipFlow.is_equipment(res):
		return
	var amt := int(sd.get("amount"))
	_xfer_node = item
	_xfer_res = res
	_xfer_amount = amt if amt > 0 else 1

func _xfer_post() -> void:
	var node = _xfer_node
	var res = _xfer_res
	var picked := _xfer_amount
	_xfer_node = null
	_xfer_res = null
	_xfer_amount = 0
	if not _equip_on or node == null or res == null or picked <= 0 or _lib == null:
		return
	if not is_instance_valid(node):
		return
	var iface = _lib._caller
	if iface == null or not is_instance_valid(iface):
		return
	var ig = iface.get("inventoryGrid")
	if ig == null or not is_instance_valid(ig):
		return
	if not node.is_queued_for_deletion() and node.get_parent() != ig:
		return
	_equip_picked(iface, ig, res, picked)

func _iface_caller() -> Variant:
	var iface = _lib._caller if _lib else null
	if iface == null or not is_instance_valid(iface):
		return null
	return iface

func _on_fasttransfer_pre() -> void:
	var iface = _iface_caller()
	if iface == null:
		return
	_xfer_arm(iface.get("hoverGrid"), iface.get("hoverItem"))

func _on_fasttransfer_post() -> void:
	_xfer_post()

func _on_contexttransfer_pre() -> void:
	var iface = _iface_caller()
	if iface == null:
		return
	_xfer_arm(iface.get("contextGrid"), iface.get("contextItem"))

func _on_contexttransfer_post() -> void:
	_xfer_post()

# Перетаскивание: запоминаем предмет, взятый именно из контейнера, и после
# отпускания проверяем, где он оказался. Drop в мир освобождает узел, поэтому
# здесь нельзя опираться на is_queued_for_deletion — только на родителя.
func _on_grab_pre() -> void:
	_drag_node = null
	_drag_res = null
	_drag_amount = 0
	var iface = _iface_caller()
	if iface == null or not _equip_on:
		return
	var grid = iface.get("hoverGrid")
	var item = iface.get("hoverItem")
	if grid == null or item == null:
		return
	if not is_instance_valid(grid) or not is_instance_valid(item):
		return
	var parent = grid.get_parent()
	if parent == null or str(parent.name) != "Container":
		return
	var sd = item.get("slotData")
	if sd == null:
		return
	var res = sd.get("itemData")
	if res == null or not EquipFlow.is_equipment(res):
		return
	var amt := int(sd.get("amount"))
	_drag_node = item
	_drag_res = res
	_drag_amount = amt if amt > 0 else 1

func _on_release_post() -> void:
	var node = _drag_node
	var res = _drag_res
	var picked := _drag_amount
	_drag_node = null
	_drag_res = null
	_drag_amount = 0
	if not _equip_on or node == null or res == null or picked <= 0:
		return
	if not is_instance_valid(node):
		return
	var iface = _iface_caller()
	if iface == null:
		return
	var ig = iface.get("inventoryGrid")
	if ig == null or not is_instance_valid(ig):
		return
	if node.get_parent() != ig:
		return
	_equip_picked(iface, ig, res, picked)

func _equip_picked(iface, ig, res, picked: int) -> void:
	if picked <= 0:
		return
	var equip_root = iface.get("equipment")
	if equip_root == null or not is_instance_valid(equip_root):
		return
	var node = _find_inventory_node(ig, res)
	if node == null:
		return
	var free_sl = VTKData._find_free_slot(equip_root, EquipFlow.wanted_slots(res), 0)
	if free_sl != null:
		_equip_move(iface, ig, node, free_sl, picked)
		return
	var occ_sl = VTKData._find_occupied_slot(equip_root, res, 0)
	if occ_sl == null:
		Log.log("[VTK] equip: skip '" + str(res.get("name")) + "' (no free/occupied slot)")
		return
	var occ = VTKData._slot_item(occ_sl)
	if occ == null:
		return
	var occ_sd = occ.get("slotData")
	if occ_sd == null:
		return
	if EquipFlow.decide(res, occ_sd.get("itemData")) != "merge":
		Log.log("[VTK] equip: skip '" + str(res.get("name")) + "' (no merge)")
		return
	_merge_picked(iface, ig, node, occ, occ_sd, res, picked)

# Узел инвентаря того же предмета с наибольшим количеством (после подбора игра
# могла доложить подобранное в уже лежащий стек).
func _find_inventory_node(ig, res) -> Node:
	if ig == null or not is_instance_valid(ig):
		return null
	var best: Node = null
	var best_amt := -1
	for c in ig.get_children():
		if not is_instance_valid(c):
			continue
		var sd = c.get("slotData")
		if sd == null:
			continue
		if not EquipFlow.same_item(res, sd.get("itemData")):
			continue
		var amt := int(sd.get("amount"))
		if amt > best_amt:
			best_amt = amt
			best = c
	return best

func _equip_move(iface, ig, node, sl, picked: int) -> void:
	var sd = node.get("slotData")
	if sd == null:
		return
	var res = sd.get("itemData")
	var moved := EquipFlow.equip_move(picked, 0, int(VTKData.prop(res, "maxAmount", 0)))
	if moved <= 0:
		return
	var amt := int(sd.get("amount"))
	var have := amt if amt > 0 else 1
	if moved >= have:
		_do_equip_move(iface, ig, node, sl)
		return
	# Часть узла: в слот уезжает moved, остаток возвращаем в инвентарь на
	# освободившуюся (после переноса) клетку.
	var leftover := have - moved
	sd.set("amount", moved)
	if node.has_method("UpdateDetails"):
		node.UpdateDetails()
	_do_equip_move(iface, ig, node, sl)
	var new_sd = SlotData.new()
	new_sd.itemData = res
	new_sd.amount = leftover
	if not iface.AutoStack(new_sd, ig):
		iface.Create(new_sd, ig, true)

func _do_equip_move(iface, ig, node, sl) -> void:
	if ig != null and ig.has_method("Pick"):
		ig.Pick(node)
	if iface.has_method("Equip"):
		iface.Equip(node, sl)
	if iface.has_method("PlayEquip"):
		iface.PlayEquip()
	if iface.has_method("UpdateStats"):
		iface.UpdateStats(true)
	Log.log("[VTK] equip: moved item -> " + str(sl.name))

func _merge_picked(iface, ig, node, occ, occ_sd, res, picked: int) -> void:
	var occ_amt := int(occ_sd.get("amount"))
	var moved := EquipFlow.equip_move(picked, occ_amt, int(VTKData.prop(res, "maxAmount", 0)))
	if moved <= 0:
		return
	occ_sd.set("amount", VTKData._whole(float(occ_amt) + float(moved)))
	var sd = node.get("slotData")
	var amt := int(sd.get("amount"))
	var have := amt if amt > 0 else 1
	var leftover := have - moved
	if leftover <= 0:
		if ig != null and ig.has_method("Pick"):
			ig.Pick(node)
		node.queue_free()
	else:
		sd.set("amount", leftover)
		if node.has_method("UpdateDetails"):
			node.UpdateDetails()
	if occ.has_method("UpdateDetails"):
		occ.UpdateDetails()
	if iface.has_method("UpdateStats"):
		iface.UpdateStats(true)
	Log.log("[VTK] equip: merged " + str(moved) + " into stack (left " + str(leftover) + ")")

func _on_ai_weapon_damage(_hitbox, _damage, _vector, id) -> void:
	var victim_ai = _lib._caller if _lib else null
	if victim_ai == null or not is_instance_valid(victim_ai) or not (victim_ai is Node):
		return
	var rec := {
		"t": Time.get_ticks_msec(),
		"hitbox": str(_hitbox),
		"killer_kind": "",
		"killer_name": "",
		"weapon": "",
	}
	if id != null and is_instance_valid(id) and id is Node:
		if id.is_in_group("Player"):
			rec["killer_kind"] = "player"
			rec["killer_name"] = _player_name
			rec["weapon"] = _rig_weapon_name()
		else:
			# Игра отдаёт атакующего как ID-маркер, а не агента:
			# kind/display/weapon живут на агенте-предке. Снимаем их сразу:
			# запись переживёт атакующего.
			var atk := _agent_root(id)
			var kind := KC.agent_kind(atk)
			rec["killer_kind"] = kind if kind != "" else "enemy"
			rec["killer_name"] = KC.agent_display_name(atk)
			rec["weapon"] = _weapon_name_of(atk)
	_last_damager[victim_ai.get_instance_id()] = rec

# Взвод мины фиксируется здесь, а не хуком Mine.gd: этот скрипт в
# runtime-sensitive skip-list модлоадера (queue_free после взрыва), и хуки на
# него не встают вовсе. Срабатывание от NPC зовёт VTKMines сам, выстрел игрока
# ловит post-хук WeaponRig.Raycast. Запись нужна до ExplosionDamage: взрыв
# приходит с id == null и без неё останется без убийцы.
# Высота — та, на которой рвётся мина: Detonate (NPC) поднимает её на 2 м,
# InstantDetonate (выстрел) бьёт сразу с 0.5 м.
func arm_mine_blast(pos: Vector3, h: float, player: bool) -> void:
	_blasts = Blasts.record(_blasts, pos, Time.get_ticks_msec(), h, player)
	mine_detonated.emit(pos)

# Post-хук WeaponRig.Raycast: ваниль рвёт мину сама
# (`elif hitCollider.owner is Mine: ... InstantDetonate()`), до нас доходит только
# результат рейкаста. Проверки duck-typed: Mine в стенде нет, как и RayCast3D.
func _on_weapon_raycast(_spread: float) -> void:
	if _lib == null:
		return
	var rig = _lib._caller
	if rig == null or not is_instance_valid(rig):
		return
	var ray = rig.get("raycast")
	if ray == null or not is_instance_valid(ray) or not ray.has_method("is_colliding"):
		return
	if not bool(ray.call("is_colliding")):
		return
	var col = ray.call("get_collider")
	if col == null or not is_instance_valid(col):
		return
	var mine = col.get("owner")
	if mine == null or not is_instance_valid(mine):
		return
	# Мина — пара «InstantDetonate + isDetonated»; у гранаты Detonate есть,
	# InstantDetonate нет.
	if not mine.has_method("InstantDetonate") or not ("isDetonated" in mine):
		return
	arm_mine_blast(mine.global_position, 0.5, true)

# Гранаты и взрывы идут мимо ai-weapondamage (probe Task 1, п.4):
# ai-explosiondamage(_direction, id), caller=жертва, id=Area бросившего
# (grpP=true). Без записи здесь взрывной килл не попадает ни в счётчик,
# ни в ленту.
func _on_ai_explosion(_direction, id) -> void:
	var victim_ai = _lib._caller if _lib else null
	if victim_ai == null or not is_instance_valid(victim_ai) or not (victim_ai is Node):
		return
	var rec := {
		"t": Time.get_ticks_msec(),
		"hitbox": "",
		"killer_kind": "",
		"killer_name": "",
		"weapon": "",
		"grenade": true,
	}
	if id != null and is_instance_valid(id) and id is Node:
		if id.is_in_group("Player"):
			rec["killer_kind"] = "player"
			rec["killer_name"] = _player_name
		else:
			var atk := _agent_root(id)
			var kind := KC.agent_kind(atk)
			rec["killer_kind"] = kind if kind != "" else "enemy"
			rec["killer_name"] = KC.agent_display_name(atk)
	# Мина не отдаёт бросившего (id == null): убийцу восстанавливаем по кольцу
	# взводов. Раньше такой взрыв уходил в _on_ai_death с пустым killer_kind, и
	# _resolve_kill возвращал {} — килл пропадал и из ленты, и из счётчика.
	if id == null and victim_ai is Node3D:
		var blast: Dictionary = Blasts.match(_blasts, victim_ai.global_position, int(rec["t"]))
		if not blast.is_empty():
			if bool(blast["player"]):
				rec["killer_kind"] = "player"
				rec["killer_name"] = _player_name
			else:
				rec["killer_kind"] = "mine"
			rec["mine"] = true
	_last_damager[victim_ai.get_instance_id()] = rec

func _on_ai_death(_direction, _force) -> void:
	var ai = _lib._caller if _lib else null
	if ai == null or not is_instance_valid(ai) or not (ai is Node):
		return
	var iid = ai.get_instance_id()
	# Дедуп до гейта: ExplosionDamage в ванили не проверяет dead, и второй
	# взрыв по трупу не должен ни показать строку, ни тикнуть счётчик.
	if _seen_deaths.has(iid):
		return
	_seen_deaths[iid] = Time.get_ticks_msec()
	# Гейт целиком в pre: до ванильного тела Death видно исходное состояние.
	# Труп (dead уже true) и живая жертва оружейного удара (health > 0)
	# убийством не считаются; взрыв приходит без урона здоровью, поэтому для
	# него хватает dead. Пост-хук не нужен: ваниль ставит dead первой строкой
	# Death, значит труп отсеян ещё здесь.
	var rec = _last_damager.get(iid, null)
	var explosion: bool = rec != null and bool(rec.get("grenade", false))
	if not KC.death_is_lethal(_ai_prop(ai, "dead"), _ai_prop(ai, "health"), explosion):
		_last_damager.erase(iid)
		return
	var ev := _resolve_kill(ai)
	_last_damager.erase(iid)
	if ev.is_empty():
		return
	if str(ev["killer_kind"]) == "player":
		_kill_count += 1
	kill_event.emit(ev)

# Свойство AI читается только если оно есть: get() на отсутствующем ключе
# печатает ошибку в лог, а нам нужен null.
func _ai_prop(ai: Node, key: String):
	if not (key in ai):
		return null
	return ai.get(key)

# Одно решение на смерть: счётчик и лента читают его, поэтому разойтись не
# могут. Запись о ране причинна всегда; свежесть решает только подробности:
# старая рана -> NPC умер сам (череп + имя жертвы), свежая -> обычная строка.
func _resolve_kill(ai: Node) -> Dictionary:
	var now := Time.get_ticks_msec()
	var rec = _last_damager.get(ai.get_instance_id(), null)
	if rec == null:
		return {}
	var victim_kind := KC.agent_kind(ai)
	var victim_name := KC.agent_display_name(ai)
	if now - int(rec["t"]) > HIT_WINDOW_MSEC:
		return {
			"self_death": true,
			"killer_kind": "",
			"killer_name": "",
			"victim_kind": victim_kind,
			"victim_name": victim_name,
			"weapon": "",
			"headshot": false,
			"grenade": false,
			"mine": bool(rec.get("mine", false)),
			"t": now,
			"distance": -1.0,
		}
	var killer_kind := str(rec.get("killer_kind", ""))
	if killer_kind == "":
		return {}
	var weapon := str(rec.get("weapon", ""))
	var distance := -1.0
	if killer_kind == "player" and ai is Node3D:
		# Тело игрока — Controller: в Core.tscn у Controller/Character локальный
		# сдвиг (-5, 0, 20), его трансформ ваниль не использует, и дистанция от
		# него завышалась на ~20 м (ESP показывал 50 м, лента — 70 м).
		var player = get_tree().root.get_node_or_null(Paths.CONTROLLER)
		if player != null and player is Node3D:
			distance = player.global_position.distance_to(ai.global_position)
	return {
		"self_death": false,
		"killer_kind": killer_kind,
		"killer_name": str(rec.get("killer_name", "")),
		"victim_kind": victim_kind,
		"victim_name": victim_name,
		"weapon": weapon,
		"headshot": str(rec.get("hitbox", "")).to_lower() == "head",
		"grenade": bool(rec.get("grenade", false)) or _is_grenade(weapon),
		"mine": bool(rec.get("mine", false)),
		"t": now,
		"distance": distance,
	}

# Ни GameData, ни узел игрока не несут имени оружия (probe, Task 1): настоящее
# оружие — WeaponRig под Camera/Manager, у него data.file (AKM, M4A1...).
func _rig_weapon_name() -> String:
	var mgr = get_tree().root.get_node_or_null(Paths.CAMERA_MANAGER)
	if mgr == null:
		return ""
	var first := ""
	for c in mgr.get_children():
		if c == null or not ("data" in c):
			continue
		var d = c.get("data")
		if d == null or not (d is Dictionary or d is Object) or not ("file" in d):
			continue
		var f := str(d.get("file")).strip_edges()
		if f == "":
			continue
		if "/" in f:
			f = f.get_file().get_basename()
		# Если ригов несколько, видимый — текущее оружие.
		if "visible" in c and c.visible:
			return f
		if first == "":
			first = f
	return first

# Атакующий приходит как ID-маркер (/root/Map/Core/Camera/ID, .../Identifier/ID):
# на нём нет ни Activate/dead, ни weapon, ни script-имени модели. Поднимаемся
# по родителям к ближайшему агенту; если агента нет — исходный узел.
func _agent_root(n: Node) -> Node:
	return KC.agent_root(n)

func _weapon_name_of(n: Node) -> String:
	if n != null and is_instance_valid(n) and "weaponData" in n:
		var wd = n.get("weaponData")
		if wd != null and "name" in wd:
			var s := str(wd.get("name")).strip_edges()
			if s != "":
				return s
	for p in ["currentWeaponName", "weaponName", "currentWeapon", "weapon", "equippedWeapon", "activeWeapon"]:
		if p in n:
			var s2 := _weapon_str(n.get(p))
			if s2 != "":
				return s2
	return ""

# Значение свойства может быть строкой, именем или ресурсом предмета.
func _weapon_str(v) -> String:
	if v is String or v is StringName:
		return str(v).strip_edges()
	if v is Object and is_instance_valid(v) and "name" in v:
		return str(v.get("name")).strip_edges()
	return ""

# Граната: имя оружия — это предмет из папки Grenades (принадлежность по
# resource_path, как подкатегории в Picker). Поиск идёт по индексу имён каталога:
# нормализация общая, поэтому имена с дефисом/пробелом находятся надёжнее, а
# перебора всего списка предметов на каждое событие боя нет.
func _is_grenade(weapon: String) -> bool:
	if weapon == "":
		return false
	var item = Items.item_by_name(weapon)
	if item == null:
		return false
	return String(item.resource_path).contains("/Grenades/")

func _on_controller_process(_delta: float) -> void:
	var controller = _lib._caller if _lib else null
	if not is_instance_valid(controller):
		return
	# Пустые словари проверяются до времени: после первого же убийства это
	# самый частый случай, и он не должен ждать окна.
	if _seen_deaths.is_empty() and _last_damager.is_empty():
		return
	var now = Time.get_ticks_msec()
	if now - _sweep_at < SWEEP_MSEC:
		return
	_sweep_at = now
	_sweep_deaths(now)

func _sweep_deaths(now: int) -> void:
	var stale_seen: Array = []
	for iid in _seen_deaths:
		if now - int(_seen_deaths[iid]) > SEEN_DEATHS_TTL_MSEC:
			stale_seen.append(iid)
	for s in stale_seen:
		_seen_deaths.erase(s)
	# Запись о ране живёт, пока жива жертва: возраст — это порог свежести,
	# а не срок хранения. Мёртвый узел освобождает запись.
	var gone: Array = []
	for iid in _last_damager:
		if instance_from_id(int(iid)) == null:
			gone.append(iid)
	for g in gone:
		_last_damager.erase(g)

# Сдача задачи во вкладке торговца: убираем её заметку из Notes сразу.
# Notes в этот момент обычно закрыт, поэтому чистим данные (Loader) и уже
# построенные карточки: ваниль перерисовывает список только по кнопке вкладки,
# и сданная заметка висела бы в нём до переоткрытия.
func _on_task_completed(task_data) -> void:
	if task_data == null:
		return
	_clear_ledger_key(task_data)
	var ldr = get_node_or_null(Paths.LOADER)
	if ldr != null and ldr.has_method("LoadTaskNotes") and ldr.has_method("SaveTaskNotes"):
		var inst = Notes.find_note(ldr.call("LoadTaskNotes"), task_data)
		if inst != null:
			ldr.call("SaveTaskNotes", inst, false)
	_drop_open_note_card(task_data)

# Карточка сданной задачи в уже построенном списке Notes. Ищем по данным
# задачи (имя + торговец), как find_note, чтобы не зависеть от порядка списка.
func _drop_open_note_card(task_data) -> void:
	var iface = get_node_or_null(Paths.INTERFACE)
	if iface == null or not is_instance_valid(iface):
		return
	var list = iface.get("notesList")
	if list == null or not (list is Node):
		return
	for card in _live_note_cards(list):
		var card_task = card.get("taskData")
		if card_task != null and Notes.find_note([card_task], task_data) != null:
			card.queue_free()

# Отрисовка вкладки Notes: сданные заметки убираем, у остальных меняем текст
# списка предметов на ряд иконок. Страховка для задач, сданных в обход
# Trader.CompleteTask, и заметок из сессий до установки мода.
func _on_notes_rendered(_result = null) -> void:
	# [DEBUG-NOTESFPS] Полное время перерисовки Notes: если вкладка открыта,
	# а счётчик растёт каждый кадр, причина просадки здесь.
	var t0 := Time.get_ticks_usec()
	_perf_notes += 1
	var iface = _lib._caller if _lib else null
	if iface == null or not is_instance_valid(iface):
		return
	var list = iface.get("notesList")
	if list == null or not (list is Node):
		return
	var ldr = get_node_or_null(Paths.LOADER)
	var notes = []
	if ldr != null and ldr.has_method("LoadTaskNotes"):
		notes = ldr.call("LoadTaskNotes")
		_sync_task_notes(iface, notes)
	var traders = _traders()
	_prune_note_cards(_live_note_cards(list), notes, Notes.completed_lists(traders), ldr, _ledger_from(traders))
	_render_craft_notes(iface)
	_rebuild_note_groups(list)
	_scan_recipe_cards()
	_perf_notes_us += Time.get_ticks_usec() - t0

# Add to Notes/Remove перестраивают только notesList, а карточка в taskList
# остаётся с прежним флагом noted. Без синхронизации Selected() после Start
# Delivery возвращал кнопку Add to Notes. Цикл вынесен из _on_notes_rendered,
# чтобы его можно было проверить headless, не читая user://Traders.tres.
func _sync_task_notes(iface, notes) -> void:
	if iface == null or not is_instance_valid(iface):
		return
	var tasks = iface.get("taskList")
	if tasks == null or not (tasks is Node):
		return
	for card in _live_children(tasks):
		var task_data = card.get("taskData")
		if task_data == null:
			continue
		var noted := Notes.find_note(notes, task_data) != null
		if bool(card.get("noted")) == noted:
			continue
		card.set("noted", noted)
		if card.has_method("UpdateNoteButtons"):
			card.call("UpdateNoteButtons")

# Сданные заметки: данные уже почищены при сдаче задачи, но ваниль построила
# карточки до post-хука, поэтому строку надо убрать здесь же - иначе она
# висит до переоткрытия вкладки. Цикл вынесен из _on_notes_rendered, чтобы
# его можно было проверить headless, не читая user://Traders.tres.
func _prune_note_cards(cards: Array, notes: Array, completed: Dictionary, ldr, ledger = null) -> void:
	for card in cards:
		if card == null or not is_instance_valid(card):
			continue
		var task_data = card.get("taskData")
		if task_data == null:
			continue
		if Notes.is_completed(task_data, completed):
			var note = Notes.find_note(notes, task_data)
			if note != null and ldr != null and ldr.has_method("SaveTaskNotes"):
				ldr.call("SaveTaskNotes", note, false)
			card.queue_free()
			continue
		_perf_augment += 1 # [DEBUG-NOTESFPS]
		Notes.augment_note(card, _notes_cov_map(task_data, ledger))

const DEPOSITS_META := "vtk_deposits"

var _traders_cache: Variant = null
var _traders_cached: bool = false

func _traders(force_reload: bool = false) -> Variant:
	if force_reload:
		_traders_cache = null
		_traders_cached = false
	if _traders_cached:
		return _traders_cache
	if not FileAccess.file_exists(Paths.TRADER_SAVE):
		_traders_cache = null
		_traders_cached = true
		return null
	_traders_cache = load(Paths.TRADER_SAVE)
	_traders_cached = true
	return _traders_cache

func _ledger_from(traders) -> Dictionary:
	if traders == null:
		return {}
	var m = traders.get_meta(DEPOSITS_META, {})
	return m if typeof(m) == TYPE_DICTIONARY else {}

func _ledger() -> Dictionary:
	return _ledger_from(_traders())

func _ledger_set(data: Dictionary) -> bool:
	var traders = _traders()
	if traders == null:
		return false
	traders.set_meta(DEPOSITS_META, data)
	var err := ResourceSaver.save(traders, Paths.TRADER_SAVE)
	if err != OK:
		Log.log("[VTK] deposit ledger save failed (code " + str(err) + ")")
		return false
	return true

func _key_of(task_data) -> String:
	return VTKDeposits.task_key(str(task_data.get("resource_path")), str(task_data.get("name")), str(task_data.get("trader")))

func _clear_ledger_key(task_data) -> void:
	if task_data == null:
		return
	var key := _key_of(task_data)
	var ledger := _ledger()
	if not ledger.has(key):
		return
	_ledger_set(VTKDeposits.clear_task(ledger, key))

# GC леджера вкладов: сносим ключи задач, чей ресурс больше не существует
# (задачу переименовал или удалил апдейт игры). Ключи-фолбэки (name::trader)
# не трогаем — их не с чем сверить. Пишем в сейв только при изменениях.
# Ключи не появляются и не исчезают в течение сессии (только с апдейтом игры),
# поэтому проверка существования ресурсов делается один раз. Пустой леджер
# проход не защёлкивает: вклад мог появиться позже.
var _gc_done := false

func _gc_ledger_once() -> void:
	if _gc_done:
		return
	var ledger := _ledger()
	if ledger.is_empty():
		return
	_gc_done = true
	var pruned := VTKDeposits.prune_missing(ledger, Callable(self, "_resource_exists"))
	if pruned.size() != ledger.size():
		_ledger_set(pruned)

func _resource_exists(path: String) -> bool:
	return ResourceLoader.exists(path)

func _live_children(grid) -> Array:
	return VTKDeposits._live_children(grid)

func _slots_from_grid(grid) -> Array:
	var entries: Array = []
	for cell in _live_children(grid):
		var file := ""
		var nm := ""
		var amount := 1
		if cell != null and is_instance_valid(cell):
			var sd = cell.get("slotData")
			if sd != null:
				var item = sd.get("itemData")
				if item != null:
					file = str(item.get("file"))
					nm = str(item.get("name"))
				amount = int(VTKData.prop(sd, "amount", 1))
		entries.append({"file": file, "name": nm, "amount": amount})
	return VTKDeposits.normalize_slots(entries)

func _card_covered(card) -> bool:
	if card == null or not is_instance_valid(card):
		return false
	var task_data = card.get("taskData")
	var grid = card.get("inputGrid")
	if task_data == null or grid == null or not (grid is Node):
		return false
	var slots := _slots_from_grid(grid)
	if slots.is_empty():
		return false
	var key := _key_of(task_data)
	return VTKDeposits.is_covered(VTKDeposits.coverage(_ledger(), key, slots))

# Покрытие для Notes: карточка заметки не строит ячейки inputGrid, поэтому
# берём deliver напрямую и сопоставляем с леджером по индексу (порядок deliver
# = порядок ячеек в Tasks). Считаем need так же, как Task.Initialize.
func _notes_cov_map(task_data, ledger = null) -> Dictionary:
	var out := {}
	if task_data == null:
		return out
	var deliver = task_data.get("deliver")
	if typeof(deliver) != TYPE_ARRAY:
		return out
	var task: Dictionary = {}
	var led: Dictionary = ledger if typeof(ledger) == TYPE_DICTIONARY else _ledger()
	var key := _key_of(task_data)
	if typeof(led.get(key)) == TYPE_DICTIONARY:
		task = led[key]
	for i in range(deliver.size()):
		var item = deliver[i]
		var req := VTKDeposits.required_for(item)
		var dep := int(task.get(i, 0))
		if dep > req:
			dep = req
		var k := Notes.item_key(item)
		if not out.has(k):
			out[k] = {"got": 0, "need": 0}
		out[k]["need"] = int(out[k]["need"]) + req
		out[k]["got"] = int(out[k]["got"]) + dep
	return out

# Notes-панель можно держать открытой рядом с задачами: после вклада
# перерисовываем её карточку, иначе она остаётся со старым прогрессом до
# повторного открытия вкладки.
func _refresh_notes_for(iface, task_data) -> void:
	if iface == null or not is_instance_valid(iface) or task_data == null:
		return
	var list = iface.get("notesList")
	if list == null or not (list is Node):
		return
	var key := _key_of(task_data)
	var cov := _notes_cov_map(task_data)
	for card in _live_note_cards(list):
		if card == null or not is_instance_valid(card) or card.is_queued_for_deletion():
			continue
		var td = card.get("taskData")
		if td != null and _key_of(td) == key:
			_perf_augment += 1 # [DEBUG-NOTESFPS]
			Notes.augment_note(card, cov)

func _on_tasks_rendered() -> void:
	var iface = _lib._caller if _lib else null
	if iface == null or not is_instance_valid(iface):
		iface = get_node_or_null(Paths.INTERFACE)
	if iface == null or not is_instance_valid(iface):
		return
	_gc_ledger_once()
	_render_all_tasks(iface)

func _on_tasks_startinput(target) -> void:
	var iface = _lib._caller if _lib else null
	var td = null
	if target != null and is_instance_valid(target) and target is Node:
		td = target.get("taskData")
	_notes_diag("startinput-post", td, target if target is Node else null)
	# StartInput toggles active task (Start/Stop). After Stop vanilla may rebuild
	# the task list and reset the Add button even when the note is already saved.
	if iface == null or not is_instance_valid(iface) or target == null or not (target is Node):
		call_deferred("_on_tasks_rendered")
		return
	_render_task_card(iface, target, _traders())
	call_deferred("_sync_task_note_button", target, td)
	# Vanilla can rebuild/reset task UI after Start/Stop; resync on next frame.
	call_deferred("_on_tasks_rendered")

func _on_tasks_resetinput() -> void:
	# Stop delivery and other flows call Interface.ResetInput() directly (not
	# StartInput), which runs Task.Default() and resets the Add button from the
	# stale task.noted field. Resync all visible task cards on next frame.
	_notes_diag("resetinput-post", null, null)
	call_deferred("_on_tasks_rendered")

func _render_all_tasks(iface) -> void:
	# [DEBUG-NOTESFPS] Сколько раз за секунду VTK перерисовывает Tasks.
	_perf_tasks += 1
	var list = iface.get("taskList")
	if list == null or not (list is Node):
		return
	# Traders.tres - файл на диске: читаем один раз на проход, а не на карточку.
	var traders = _traders()
	for card in _live_children(list):
		_perf_cards += 1 # [DEBUG-NOTESFPS]
		_render_task_card(iface, card, traders)

func _card_completed(card, traders = null) -> bool:
	if card == null or not is_instance_valid(card):
		return false
	var task_data = card.get("taskData")
	if task_data == null:
		return false
	var tr = traders if traders != null else _traders()
	return Notes.is_completed(task_data, Notes.completed_lists(tr))

func _ensure_task_input_hook(card) -> void:
	# [DEBUG-NOTESFPS] (kept: not perf-related) Re-sync Add/Notes button after
	# vanilla Start/Stop toggles. Stop goes through ResetInput() (no StartInput
	# hook), and Default()/Selected() rebuild buttons from task.noted which vanilla
	# never sets on Add. A deferred resync restores the real "noted" state.
	if card == null or not is_instance_valid(card):
		return
	if card.has_meta("_vtk_input_hooked"):
		return
	var btn = card.get_node_or_null("Margin/Elements/Buttons/Input")
	if btn == null:
		btn = card.find_child("Input", true, false)
	if btn == null or not (btn is BaseButton):
		return
	if not (btn as BaseButton).toggled.is_connected(_on_task_input_toggled):
		(btn as BaseButton).toggled.connect(_on_task_input_toggled.bind(card))
	card.set_meta("_vtk_input_hooked", true)

func _on_task_input_toggled(_toggled_on: bool, card) -> void:
	if card == null or not is_instance_valid(card):
		return
	var td = card.get("taskData")
	call_deferred("_sync_task_note_button", card, td)

func _untoggle_task_input(card) -> void:
	if card == null or not is_instance_valid(card):
		return
	var btn = card.get_node_or_null("Margin/Elements/Buttons/Input")
	if btn == null:
		btn = card.find_child("Input", true, false)
	if btn != null and btn is BaseButton and (btn as BaseButton).button_pressed:
		(btn as BaseButton).set_pressed_no_signal(false)

func _sync_task_note_button(card, task_data) -> void:
	if card == null or not is_instance_valid(card) or task_data == null:
		return
	var ldr = get_node_or_null(Paths.LOADER)
	if ldr == null or not ldr.has_method("LoadTaskNotes"):
		return
	var notes = ldr.call("LoadTaskNotes")
	var in_notes := typeof(notes) == TYPE_ARRAY and Notes.find_note(notes, task_data) != null
	var ab = card.get_node_or_null("Margin/Elements/Buttons/Add")
	if ab == null:
		ab = card.find_child("Add", true, false)
	if ab == null or not is_instance_valid(ab):
		return
	if in_notes:
		if ab is Button:
			(ab as Button).text = "Added"
		if ab is BaseButton:
			(ab as BaseButton).disabled = true
		if ab is CanvasItem:
			(ab as CanvasItem).visible = true
	else:
		# Keep vanilla Start/Stop flow from looking like "Add" was never used.
		if ab is Button and str((ab as Button).text) == "Added":
			(ab as Button).text = "Add to Notes"
			if ab is BaseButton:
				(ab as BaseButton).disabled = false

func _render_task_card(iface, card, traders = null) -> void:
	if card == null or not is_instance_valid(card):
		return
	var grid = card.get("inputGrid")
	var task_data = card.get("taskData")
	if grid == null or not (grid is Node) or task_data == null:
		return
	_ensure_task_input_hook(card)
	_sync_task_note_button(card, task_data)
	# Одиночные вызовы (клик по Deposit/Complete) приходят без traders:
	# файл читается здесь один раз и отдаётся дальше, а не дважды.
	var tr = traders if traders != null else _traders()
	var btn := _find_deposit_button(card)
	if _card_completed(card, tr):
		_clear_badges(grid)
		if btn != null:
			btn.queue_free()
		return
	var cells := _live_children(grid)
	var slots := _slots_from_grid(grid)
	if slots.is_empty():
		return
	var key := _key_of(task_data)
	var cov := VTKDeposits.coverage(_ledger_from(tr), key, slots)
	for s in cov["slots"]:
		_paint_cell(cells, s)
	if btn == null:
		btn = _make_deposit_button(card)
	if btn != null:
		btn.disabled = iface.get("inputTarget") != card or VTKDeposits.is_covered(cov)
	var cbtn = card.get_node_or_null("Margin/Elements/Buttons/Complete")
	if cbtn != null and cbtn is Button and VTKDeposits.is_covered(cov):
		cbtn.disabled = false

func _find_deposit_button(card) -> Button:
	var buttons = card.get_node_or_null("Margin/Elements/Buttons")
	if buttons == null or not (buttons is Node):
		return null
	var b = buttons.get_node_or_null("VTKDepositButton")
	return b if (b != null and b is Button) else null

func _make_deposit_button(card) -> Button:
	var buttons = card.get_node_or_null("Margin/Elements/Buttons")
	if buttons == null or not (buttons is Node):
		return null
	var btn := Button.new()
	btn.name = "VTKDepositButton"
	btn.text = "Deposit"
	btn.tooltip_text = "Deposit selected items toward this task"
	btn.add_theme_font_size_override("font_size", _sibling_button_font_size(buttons))
	btn.pressed.connect(_on_deposit_pressed.bind(card))
	buttons.add_child(btn)
	_balance_buttons(buttons)
	return btn

# Ванильное Input/Complete живут в GridContainer(columns=3) и за счёт
# content-based столбцов имеют разную ширину. Растягиваем все кнопки задачи до
# общего минимума — три столбца становятся равными.
func _balance_buttons(buttons) -> void:
	if buttons == null or not (buttons is Node):
		return
	var maxw := 0.0
	var maxh := 0.0
	for c in buttons.get_children():
		if c is Control:
			var m: Vector2 = (c as Control).get_combined_minimum_size()
			maxw = max(maxw, m.x)
			maxh = max(maxh, m.y)
	if maxw <= 0.0:
		return
	for c in buttons.get_children():
		if c is Control:
			(c as Control).custom_minimum_size = Vector2(maxw, maxh)

func _paint_cell(cells: Array, s) -> void:
	var idx := int(s["index"])
	if idx < 0 or idx >= cells.size():
		return
	var cell = cells[idx]
	if cell == null or not is_instance_valid(cell):
		return
	var satisfied := bool(s["satisfied"])
	var amount_lbl = cell.get_node_or_null("Details/Amount")
	if amount_lbl != null and amount_lbl is Node:
		amount_lbl.visible = not satisfied
	var badge = cell.get_node_or_null("VTKDepositBadge")
	if not satisfied:
		if badge != null:
			badge.queue_free()
		return
	if badge == null or not (badge is Label):
		badge = Label.new()
		badge.name = "VTKDepositBadge"
		badge.anchor_left = 0.0
		badge.anchor_top = 0.5
		badge.anchor_right = 1.0
		badge.anchor_bottom = 1.0
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		badge.add_theme_font_size_override("font_size", 11)
		cell.add_child(badge)
	badge.text = "✓"
	if cell.has_method("State"):
		cell.call("State", "Selected")

func _clear_badges(grid) -> void:
	for cell in _live_children(grid):
		if cell == null or not is_instance_valid(cell):
			continue
		var badge = cell.get_node_or_null("VTKDepositBadge")
		if badge != null:
			badge.queue_free()

func _selected_stacks(iface) -> Array:
	var out: Array = []
	var grid = iface.get("inventoryGrid")
	if grid == null or not (grid is Node):
		return out
	# _live_children отбрасывает ячейки, помеченные на удаление: queue_free
	# отложен, и без фильтра в вклад уходил предмет, которого уже нет.
	for cell in _live_children(grid):
		if not bool(cell.get("selected")):
			continue
		var sd = cell.get("slotData")
		if sd == null:
			continue
		var item = sd.get("itemData")
		if item == null:
			continue
		# Нестакающиеся предметы игра хранит с amount = 0: Task.Initialize
		# проставляет amount только при defaultAmount != 0, поэтому почти все
		# сдаваемые предметы лежат в инвентаре нулём. У обойм amount — это
		# патроны, а не количество, поэтому зачёт всегда один предмет на ячейку.
		var amt := VTKDeposits.deposit_amount(item, int(VTKData.prop(sd, "amount", 0)))
		out.append({
			"file": str(item.get("file")),
			"name": str(item.get("name")),
			"amount": amt,
			"ref": cell,
		})
	return out

func _consume(take: Array) -> void:
	for t in take:
		if t == null or typeof(t) != TYPE_DICTIONARY:
			continue
		var node = t.get("ref")
		var amt := int(t.get("amount", 0))
		if node == null or not is_instance_valid(node) or amt <= 0:
			continue
		var sd = node.get("slotData")
		if sd == null:
			continue
		var item = sd.get("itemData")
		# Нестакающийся предмет — одна ячейка = один предмет, даже если amount
		# хранит патроны обоймы или заряд. Уменьшать amount нельзя: обойма
		# осталась бы в инвентаре с 19 патронами вместо того, чтобы уйти.
		if item == null or VTKData.prop(item, "stackable", false) != true:
			var grid = node.get_parent()
			if grid != null and grid.has_method("Pick"):
				grid.Pick(node)
			node.queue_free()
			continue
		var left := int(VTKData.prop(sd, "amount", 0)) - amt
		if left <= 0:
			var grid = node.get_parent()
			if grid != null and grid.has_method("Pick"):
				grid.Pick(node)
			node.queue_free()
		else:
			sd.set("amount", left)
			node.call("UpdateDetails")
			node.call("State", "Static")

func _on_deposit_pressed(card) -> void:
	if card == null or not is_instance_valid(card):
		return
	var iface = card.get("interface")
	if iface == null or not is_instance_valid(iface):
		return
	if iface.get("inputTarget") != card:
		return
	var task_data = card.get("taskData")
	var grid = card.get("inputGrid")
	if task_data == null or grid == null or not (grid is Node):
		return
	var slots := _slots_from_grid(grid)
	if slots.is_empty():
		return
	var offered := _selected_stacks(iface)
	if offered.is_empty():
		return
	var key := _key_of(task_data)
	# Леджер сохраняется до списания: если персист не удался, commit отдаёт
	# пустой take и предметы остаются у игрока, а вклад не фиксируется.
	var committed := VTKDeposits.commit(_ledger(), key, slots, offered, Callable(self, "_ledger_set"))
	if not bool(committed.get("ok", false)):
		return
	var take: Array = committed.get("take", [])
	if take.is_empty():
		return
	var next_ledger: Dictionary = committed.get("ledger", {})
	var covered := VTKDeposits.is_covered(VTKDeposits.coverage(next_ledger, key, slots))
	_notes_diag("deposit-before-consume", task_data, card)
	_consume(take)
	_refresh_notes_for(iface, task_data)
	if covered:
		# Последние предметы: Deposit сразу запускает Complete, второй клик не нужен.
		_notes_diag("deposit-after", task_data, card)
		_finish_card(iface, card, task_data)
		return
	# Часть предметов: Deposit работает как Stop Delivery и выходит из доставки.
	if iface.has_method("ResetInput"):
		iface.call("ResetInput")
	_render_task_card(iface, card)
	_notes_diag("deposit-after", task_data, card)

func _finish_card(iface, card, task_data) -> void:
	# Ванильный путь завершения: StartInput ставит inputTarget=card, Complete сам
	# делает CompleteTask/UpdateTraderInfo/DestroyInputItems/GetOutputItems/ResetInput.
	if iface.has_method("StartInput"):
		iface.call("StartInput", card)
	if card.has_method("Completed"):
		card.Completed()
	if iface.has_method("Complete"):
		iface.call("Complete", task_data)
	_render_task_card(iface, card)

func _notes_diag(label: String, task_data = null, card: Node = null) -> void:
	var ldr = get_node_or_null(Paths.LOADER)
	var in_notes := false
	var notes_count := -1
	if ldr != null and ldr.has_method("LoadTaskNotes") and task_data != null:
		var notes = ldr.call("LoadTaskNotes")
		if typeof(notes) == TYPE_ARRAY:
			notes_count = notes.size()
			in_notes = Notes.find_note(notes, task_data) != null
	var tname := ""
	var ttrader := ""
	if task_data != null:
		tname = str(task_data.get("name"))
		ttrader = str(task_data.get("trader"))
	var add_state := ""
	var remove_state := ""
	if card != null and is_instance_valid(card):
		var ab = card.get_node_or_null("Margin/Elements/Buttons/Add")
		if ab == null:
			ab = card.find_child("Add", true, false)
		if ab != null and is_instance_valid(ab):
			if ab is CanvasItem:
				add_state += " add_visible=" + str((ab as CanvasItem).visible)
			if ab is BaseButton:
				add_state += " add_disabled=" + str((ab as BaseButton).disabled)
			if ab is Button:
				add_state += " add_text=\"" + str((ab as Button).text) + "\""
		var rb = card.get_node_or_null("Margin/Elements/Buttons/Remove")
		if rb == null:
			rb = card.find_child("Remove", true, false)
		if rb != null and is_instance_valid(rb) and rb is CanvasItem:
			remove_state += " remove_visible=" + str((rb as CanvasItem).visible)
	var it_name := ""
	var iface = get_node_or_null(Paths.INTERFACE)
	if iface != null and is_instance_valid(iface):
		var it = iface.get("inputTarget")
		if it != null and is_instance_valid(it) and it is Node:
			it_name = str((it as Node).name)
	Log.log("[VTK][notes-diag] " + label + " task=" + ttrader + ":" + tname + " in_notes=" + str(in_notes) + " notes=" + str(notes_count) + add_state + remove_state + " inputTarget=" + it_name)

func _on_task_add_pressed_post() -> void:
	var task = _lib._caller if _lib else null
	if task == null or not is_instance_valid(task):
		return
	var td = task.get("taskData")
	_sync_task_note_button(task, td)
	_notes_diag("task-add-post", td, task)

func _on_task_remove_pressed_post() -> void:
	var task = _lib._caller if _lib else null
	if task == null or not is_instance_valid(task):
		return
	var td = task.get("taskData")
	_sync_task_note_button(task, td)
	_notes_diag("task-remove-post", td, task)


func _complete_card(card) -> bool:
	if card == null or not is_instance_valid(card) or not _card_covered(card):
		return false
	var iface = card.get("interface")
	if iface == null or not is_instance_valid(iface):
		return false
	var task_data = card.get("taskData")
	if task_data == null:
		return false
	_notes_diag("task-complete-before-startinput", task_data, card)
	_finish_card(iface, card, task_data)
	return true

func _on_task_complete_pressed() -> void:
	var card = _lib._caller if _lib else null
	if not _complete_card(card):
		return
	if _lib != null:
		_lib.skip_super()

func _on_death_ready() -> void:
	var death = _lib._caller if _lib else null
	if death == null:
		return
	player_died.emit()
	var pd = death.get_node_or_null("Main/Permadeath")
	if pd == null:
		Log.log("[VTK] death: Main/Permadeath not found; leaving vanilla death screen")
		return
	if not pd.visible:
		return
	var btn = death.get_node_or_null("Main/Buttons/Load")
	if btn == null:
		Log.log("[VTK] death: Main/Buttons/Load not found; leaving vanilla death screen")
		return
	btn.text = "Restart"
	btn.disabled = false

func _on_death_load_pressed() -> void:
	var death = _lib._caller if _lib else null
	if death == null:
		return
	var pd = death.get_node_or_null("Main/Permadeath")
	if pd == null:
		Log.log("[VTK] death: Main/Permadeath not found; vanilla Load runs")
		return
	if not pd.visible:
		return
	_lib.skip_super()
	var blocker = death.get_node_or_null("Blocker")
	if blocker != null:
		blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	if death.has_method("PlayClick"):
		death.PlayClick()
	_on_restart_pressed(VTKData.prop(death, "gameData", null), true)

func _resolve_start_season() -> int:
	if _dyn_enabled:
		return DYNAMIC_SEASON
	var sim = get_node_or_null(Paths.SIMULATION)
	if sim != null:
		var s = sim.get("season")
		if s != null:
			return int(s)
	return 1

func _on_restart_pressed(gd, ironman: bool) -> void:
	Log.log("[VTK] Restart: starting new game...")
	_gd_node = null
	if gd == null:
		Log.log("[VTK] Restart: no GameData, aborting")
		return
	gd.set("isDead", false)
	gd.set("previousMap", "")
	var start_map = "Cabin"
	if ironman:
		start_map = IRONMAN_MAPS[randi() % IRONMAN_MAPS.size()]
		gd.set("difficulty", 3)
	gd.set("currentMap", start_map)
	var ldr = get_node_or_null(Paths.LOADER)
	if ldr == null:
		Log.log("[VTK] Restart: ERROR - Loader not found")
		return
	var difficulty := 1
	if ironman:
		difficulty = 3
	elif gd.get("difficulty") != null:
		difficulty = int(gd.get("difficulty"))
	ldr.call("NewGame", difficulty, _resolve_start_season())
	ldr.LoadScene(start_map)
	Log.log("[VTK] Restart: loading " + start_map + " ironman=" + str(ironman))

# --- Craft notes (pinned recipes) ---------------------------------------------

func _ensure_craft_node_added() -> void:
	var tree := get_tree()
	if tree == null:
		return
	if not _craft_node_added:
		if not tree.node_added.is_connected(_on_craft_node_added):
			tree.node_added.connect(_on_craft_node_added)
		_craft_node_added = true
		Log.log("[VTK] craft-notes: node_added connected")
	_scan_recipe_cards()

func _queue_craft_scan() -> void:
	if _craft_scan_queued:
		return
	_craft_scan_queued = true
	call_deferred("_run_craft_scan")

func _run_craft_scan() -> void:
	_craft_scan_queued = false
	_scan_recipe_cards()

func _scan_recipe_cards() -> void:
	# [DEBUG-NOTESFPS] Время одного прохода по карточкам рецептов.
	var t0 := Time.get_ticks_usec()
	_perf_scan += 1
	var iface = get_node_or_null(Paths.INTERFACE)
	if iface == null or not is_instance_valid(iface):
		return
	var list = iface.get("recipeList")
	if list == null or not (list is Node):
		return
	for c in (list as Node).get_children():
		_try_inject_recipe_pin_button(c)
	_perf_scan_us += Time.get_ticks_usec() - t0

func _on_craft_node_added(node: Node) -> void:
	# [DEBUG-NOTESFPS] Считаем весь поток node_added, чтобы увидеть, не залипает
	# ли мод на каждом узле сцены во время боя.
	_perf_node_added += 1
	if node == null or not is_instance_valid(node):
		return
	if not (node is Control) or not node.has_method("Initialize"):
		return
	_perf_node_pass += 1
	var iface = get_node_or_null(Paths.INTERFACE)
	if iface == null or not is_instance_valid(iface):
		return
	var list = iface.get("recipeList")
	if list == null or not (list is Node) or node.get_parent() != list:
		return
	_perf_node_craft += 1
	_queue_craft_scan()

func _try_inject_recipe_pin_button(node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if not (node is Node) or not (node as Node).is_inside_tree():
		return
	var recipe = node.get("recipeData")
	if recipe == null:
		return
	_inject_recipe_pin_button(node as Node, recipe)

func _craft_ensure() -> void:
	if _craft_loaded:
		return
	_craft_state = CraftNotes.load_state()
	_craft_loaded = true

func _craft_save() -> void:
	_craft_ensure()
	CraftNotes.save_state(_craft_state)

func _craft_is_pinned(key: String) -> bool:
	_craft_ensure()
	var recipes = _craft_state.get("recipes", {})
	return typeof(recipes) == TYPE_DICTIONARY and recipes.has(key)

func _craft_toggle_pin(recipe) -> void:
	if recipe == null:
		return
	_craft_ensure()
	var pin: Dictionary = CraftNotes.build_pin(recipe)
	var key := str(pin.get("key", ""))
	if key == "":
		return
	if _craft_is_pinned(key):
		_craft_state = CraftNotes.remove_pin(_craft_state, key)
	else:
		_craft_state = CraftNotes.upsert_pin(_craft_state, pin)
	_craft_save()

func _craft_unpin(key: String) -> void:
	_craft_ensure()
	_craft_state = CraftNotes.remove_pin(_craft_state, key)
	_craft_save()
	_refresh_craft_notes()
	_refresh_recipe_pin_buttons()

func _craft_toggle_slot(key: String, slot_index: int) -> void:
	_craft_ensure()
	_craft_state = CraftNotes.toggle_state_slot(_craft_state, key, slot_index)
	_craft_save()
	_refresh_craft_notes()

func _inject_recipe_pin_button(card: Node, recipe) -> void:
	var key := CraftNotes.recipe_key(recipe)
	var btn := card.find_child("VTKPinButton", true, false)
	if btn == null:
		btn = Button.new()
		btn.name = "VTKPinButton"
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_on_recipe_pin_pressed.bind(card))
		var buttons = card.get_node_or_null("Margin/Elements/Content/Buttons")
		if buttons != null and buttons is Container:
			buttons.add_child(btn)
			if buttons is GridContainer:
				(buttons as GridContainer).columns = maxi(2, buttons.get_child_count())
			var fsz := _sibling_button_font_size(buttons)
			btn.add_theme_font_size_override("font_size", fsz)
			Log.log("[VTK] craft-notes: injected Pin button for " + key)
		else:
			Log.log("[VTK] craft-notes: Buttons container not found for " + key)
			card.add_child(btn)
		var complete = card.get("completeButton")
		if complete != null and complete is BaseButton and not complete.is_connected("pressed", _on_recipe_craft_pressed):
			complete.pressed.connect(_on_recipe_craft_pressed.bind(card))
	else:
		Log.log("[VTK] craft-notes: Pin button already exists for " + key)
	_refresh_recipe_pin_button(card)

func _refresh_recipe_pin_button(card: Node) -> void:
	if card == null or not is_instance_valid(card):
		return
	var btn = card.find_child("VTKPinButton", true, false)
	if btn == null or not (btn is Button):
		return
	var recipe = card.get("recipeData")
	var key := CraftNotes.recipe_key(recipe) if recipe != null else ""
	var pinned := key != "" and _craft_is_pinned(key)
	(btn as Button).text = "Pinned" if pinned else "Pin to Notes"
	(btn as Button).tooltip_text = "Remove this recipe from Notes" if pinned else "Add this recipe to Notes"
	var buttons = card.get_node_or_null("Margin/Elements/Content/Buttons")
	if buttons != null and buttons is Container:
		var fsz := _sibling_button_font_size(buttons)
		(btn as Button).add_theme_font_size_override("font_size", fsz)

func _refresh_recipe_pin_buttons() -> void:
	var iface = get_node_or_null(Paths.INTERFACE)
	if iface == null or not is_instance_valid(iface):
		return
	var list = iface.get("recipeList")
	if list == null or not (list is Node):
		return
	for c in (list as Node).get_children():
		if c != null and is_instance_valid(c):
			_refresh_recipe_pin_button(c)


func _on_recipe_pin_pressed(card: Node) -> void:
	if card == null or not is_instance_valid(card):
		return
	var recipe = card.get("recipeData")
	if recipe == null:
		return
	_craft_toggle_pin(recipe)
	_refresh_recipe_pin_button(card)
	_refresh_craft_notes()

func _on_recipe_craft_pressed(card: Node) -> void:
	if card == null or not is_instance_valid(card):
		return
	var recipe = card.get("recipeData")
	if recipe == null:
		return
	var key := CraftNotes.recipe_key(recipe)
	if key != "" and _craft_is_pinned(key):
		_pending_craft_key = key

func _on_enabletools_post() -> void:
	var iface = _lib._caller if _lib else null
	if iface == null or not is_instance_valid(iface):
		return
	var crafting := bool(iface.get("isCrafting"))
	if _pending_craft_key == "":
		return
	# Wait for crafting to finish; unpin once tools are re-enabled after craft.
	if crafting:
		return
	var key := _pending_craft_key
	_pending_craft_key = ""
	if _craft_is_pinned(key):
		_craft_unpin(key)

func _refresh_craft_notes() -> void:
	var iface = get_node_or_null(Paths.INTERFACE)
	if iface == null or not is_instance_valid(iface):
		return
	var notes_list = iface.get("notesList")
	if notes_list == null or not (notes_list is Node):
		return
	# Only refresh when notes UI exists; safe no-op otherwise.
	_render_craft_notes(iface)

# Заметки из списка Notes: карточки бывают прямыми детьми списка или внутри
# блоков (групп по трейдерам). Собираем карточки любой глубины.
func _live_note_cards(list, depth := 0) -> Array:
	var cards := []
	for c in _live_children(list):
		if c == null or not is_instance_valid(c):
			continue
		if str(c.name) == "VTKCraftNotesBlock":
			continue
		if c.get("taskData") != null:
			cards.append(c)
		elif depth < 4 and c is Container:
			cards.append_array(_live_note_cards(c, depth + 1))
	return cards

# Блок с заголовком и кнопкой Show/Hide (как у рецептов в Crafting): заголовок
# остаётся видимым, содержимое скрывается/показывается кнопкой.
func _make_collapsible_block(title: String, children: Array, separation := 6) -> Node:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Notes.apply_note_block_style(panel)
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 6)
	panel.add_child(block)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	var toggle := Button.new()
	toggle.text = "Hide"
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.toggle_mode = false
	toggle.add_theme_font_size_override("font_size", 12)
	toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	toggle.custom_minimum_size = Vector2(64, 24)
	var title_label := Label.new()
	title_label.text = title
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.add_theme_font_size_override("font_size", 14)
	title_label.add_theme_color_override("font_color", Color(0.878, 0.710, 0.353))
	header.add_child(toggle)
	header.add_child(title_label)
	block.add_child(header)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", separation)
	block.add_child(content)
	for c in children:
		if c != null and is_instance_valid(c):
			content.add_child(c)
	toggle.pressed.connect(_on_block_toggled.bind(toggle, content))
	return Notes.wrap_note_block(panel)

func _on_block_toggled(toggle: Button, content: Container) -> void:
	content.visible = not content.visible
	toggle.text = "Hide" if content.visible else "Show"

# Переносит карточки заметок в блоки по трейдерам (одна группа на трейдера).
func _rebuild_note_groups(list) -> void:
	var cards := _live_note_cards(list)
	for c in cards:
		if c != null and is_instance_valid(c) and c.get_parent() != null:
			c.get_parent().remove_child(c)
	for c in _live_children(list):
		if c == null or not is_instance_valid(c):
			continue
		if c.get("taskData") != null:
			continue
		if str(c.name) == "VTKCraftNotesBlock":
			continue
		c.queue_free()
	var order: Array = []
	var groups: Dictionary = {}
	for c in cards:
		var td = c.get("taskData")
		var trader := "" if td == null else str(td.get("trader"))
		if not groups.has(trader):
			groups[trader] = []
			order.append(trader)
		groups[trader].append(c)
	for trader in order:
		var content := VBoxContainer.new()
		content.add_theme_constant_override("separation", 6)
		for c in groups[trader]:
			content.add_child(c)
		var block := _make_collapsible_block(trader, [content])
		list.add_child(block)

func _render_craft_notes(iface) -> void:
	if iface == null or not is_instance_valid(iface):
		return
	var list = iface.get("notesList")
	if list == null or not (list is Node):
		return
	for child in list.get_children():
		if child != null and is_instance_valid(child) and str(child.name) == "VTKCraftNotesBlock":
			if child.get_parent() == list:
				list.remove_child(child)
			child.queue_free()
	_craft_ensure()
	var recipes = _craft_state.get("recipes", {})
	if typeof(recipes) != TYPE_DICTIONARY or recipes.is_empty():
		return
	var craft_cards := []
	for k in recipes.keys():
		var pin: Dictionary = CraftNotes.normalize_pin(recipes[k])
		craft_cards.append(Notes.build_craft_card(pin, Callable(self, "_craft_toggle_slot"), Callable(self, "_craft_unpin")))
	var block := _make_collapsible_block("Crafts", craft_cards, 12)
	block.name = "VTKCraftNotesBlock"
	list.add_child(block)
	list.move_child(block, 0)
