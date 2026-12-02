extends Node

const Log = preload("res://mods/RoadToLoot/RTLLog.gd")
const ConfigRec = preload("res://mods/RoadToLoot/RTLConfig.gd")
const DebugMod = preload("res://mods/RoadToLoot/RTLDebug.gd")
const Display = preload("res://mods/RoadToLoot/RTLDisplay.gd")

const Roll = preload("res://mods/RoadToLoot/RTLRoll.gd")
const Store = preload("res://mods/RoadToLoot/RTLStore.gd")
const Category = preload("res://mods/RoadToLoot/RTLCategory.gd")
const RTLSidecar = preload("res://mods/RoadToLoot/RTLSidecar.gd")
const World = preload("res://mods/RoadToLoot/RTLWorld.gd")
const StatsAppl = preload("res://mods/RoadToLoot/RTLStatsApplicator.gd")
const Stats = preload("res://mods/RoadToLoot/RTLStats.gd")
const AffixPanel = preload("res://mods/RoadToLoot/RTLAffixPanel.gd")

const MCM_HELPERS := "res://ModConfigurationMenu/Scripts/Doink Oink/MCM_Helpers.tres"

const TOOLS_BUTTONS_PATH := "Tools/Buttons/Margin/Buttons"
const TOOLS_BUTTONS_PANEL_PATH := "Tools/Buttons"
const TOOLS_PATH := "Tools"
const TOOLS_TEMPLATE_PAGE := "Crafting"
const GTL_BUTTON_NAME := "GTL"

# Tool-page geometry copied from the vanilla Crafting page so our single-screen
# panel sits exactly where vanilla tool pages sit.
const PANEL_GEOMETRY := ["anchor_left", "anchor_top", "anchor_right", "anchor_bottom",
	"offset_left", "offset_top", "offset_right", "offset_bottom",
	"grow_horizontal", "grow_vertical", "size_flags_horizontal", "size_flags_vertical"]

const BUTTON_STATES := ["normal", "hover", "pressed", "hover_pressed", "disabled"]

var _lib = null
var _cfg = ConfigRec.new()
var _debug = DebugMod.new()
var _display = Display.new()
var _stats = null
var _sidecar_deferred := false
var _sidecar_cached: Dictionary = {}
var _sidecar_cache_valid := false
var _container_watch := 0

var _pending_container: Dictionary = {} # instance_id -> { "sd": slotData, "uid": String, "file": String, "t": int, "a": Array }
var _drop_src = null
var _drop_file := ""
var _drop_ids: Dictionary = {}
var _shelter_ids: Dictionary = {}

# GTL affixes tool: one button in the vanilla Tools block + one single-screen panel.
var _affix_panel = null
var _gtl_button = null
var _gtl_panel_root = null
var _gtl_iface = null
var _gtl_opening := false

func _ready() -> void:
	set_process(true)
	Log.clear()
	register_mcm()
	_debug.configure(_cfg)
	_display.configure(_cfg)
	_display.set_host(self)
	Log.line("booted (debug=" + str(_cfg.debug_enabled) + ")")
	var lib = Engine.get_meta("RTVModLib") if Engine.has_meta("RTVModLib") else null
	if lib == null:
		Log.warn("RTVModLib not found; loot hooks are inactive")
	else:
		_lib = lib
		_stats = StatsAppl.new()
		_stats.name = "RTLStatsApplicator"
		add_child(_stats)
		_stats.setup(_lib)
		_lib.hook("lootcontainer-createloot-post", Callable(self, "tag_created_loot"), 100)
		_lib.hook("lootcontainer-ailoot-post", Callable(self, "tag_ai_loot"), 100)
		_lib.hook("lootcontainer-storage-post", Callable(self, "on_container_storage"), 100)
		_lib.hook("lootsimulation-spawnitems-post", Callable(self, "on_world_loot_spawned"), 100)
		_lib.hook("tooltip-update-post", Callable(self, "on_tooltip_update"), 100)
		_lib.hook("tooltip-info-post", Callable(self, "on_tooltip_info"), 100)
		_lib.hook("item-initialize-post", Callable(self, "on_item_initialize"), 100)
		_lib.hook("loader-savecharacter-post", Callable(self, "on_save_character"), 100)
		_lib.hook("loader-loadcharacter-post", Callable(self, "on_load_character"), 100)
		_lib.hook("loader-newgame-post", Callable(self, "on_new_game"), 100)
		_lib.hook("interface-drop-pre", Callable(self, "on_drop_pre"), 100)
		_lib.hook("interface-drop-post", Callable(self, "on_drop_post"), 100)
		_lib.hook("loader-loadshelter-pre", Callable(self, "on_shelter_pre"), 100)
		_lib.hook("loader-loadshelter-post", Callable(self, "on_shelter_loaded"), 100)
		_lib.hook("interface-open-post", Callable(self, "on_interface_open_post"), 100)
		_lib.hook("interface-hidealltools-post", Callable(self, "on_hide_all_tools_post"), 100)
		_lib.hook("interface-updatestats-post", Callable(self, "on_interface_updatestats_post"), 100)
		_display.attach(get_tree())
		_affix_panel = AffixPanel.new()

func register_mcm() -> void:
	if not ResourceLoader.exists(MCM_HELPERS):
		_cfg.read(ConfigFile.new())
		return
	var mcm = load(MCM_HELPERS)
	if mcm == null or not mcm.has_method("RegisterConfiguration"):
		_cfg.read(ConfigFile.new())
		return
	var cfg := build_config()
	var path := "user://MCM/gimme-the-loot"
	_migrate_mcm_dir("user://MCM/road-to-loot", path)
	_migrate_mcm_dir("user://MCM/lootershooter", path)
	DirAccess.make_dir_recursive_absolute(path)
	var cfile := path + "/config.ini"
	if FileAccess.file_exists(cfile):
		var existing := ConfigFile.new()
		if existing.load(cfile) == OK:
			merge_user_values(cfg, existing)
	cfg.save(cfile)
	mcm.RegisterConfiguration("gimme-the-loot", "Gimme The Loot", path, "Per-instance loot rarity and affixes", Callable(self, "apply_config"), self)
	apply_config(ConfigFile.new())

static func _migrate_mcm_dir(old_path: String, new_path: String) -> void:
	if not DirAccess.dir_exists_absolute(old_path):
		return
	if DirAccess.dir_exists_absolute(new_path):
		return
	DirAccess.make_dir_recursive_absolute(new_path)
	var dir := DirAccess.open(old_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != "":
		if not dir.current_is_dir():
			DirAccess.copy_absolute(old_path + "/" + f, new_path + "/" + f)
		f = dir.get_next()
	dir.list_dir_end()

static func build_config() -> ConfigFile:
	var cfg := ConfigFile.new()
	var cat := "01. Display"
	cfg.set_value("Bool", "paint_cells", {"name": "Paint item cells", "default": true, "value": true, "category": cat, "menu_pos": 0, "tooltip": "Tint the inventory cell by loot rarity."})
	cfg.set_value("Bool", "show_affix_block", {"name": "Show affix block in tooltip", "default": true, "value": true, "category": cat, "menu_pos": 1, "tooltip": "List the rolled affixes below the item tooltip."})

	var bal := "02. Balance"
	cfg.set_value("Float", "freq_mult", {"name": "Rarity frequency", "default": ConfigRec.FREQ_DEFAULT, "value": ConfigRec.FREQ_DEFAULT, "minRange": 0.5, "maxRange": 2.0, "step": 0.5, "category": bal, "menu_pos": 0, "tooltip": "Scales how often higher tiers appear."})
	cfg.set_value("Bool", "env_hint", {"name": "Container context hint", "default": true, "value": true, "category": bal, "menu_pos": 1, "tooltip": "Let military and elite containers shift the odds upward."})

	# Debug tools only appear on a developer build, with a user://rtl_dev marker,
	# or when debug_enabled=true in the existing config, so retail players
	# never see them unless explicitly enabled.
	var dev := OS.is_debug_build() or FileAccess.file_exists("user://rtl_dev")
	var cfg_path := "user://MCM/gimme-the-loot/config.ini"
	var existing := ConfigFile.new()
	if existing.load(cfg_path) == OK and debug_flag_wanted(existing):
		dev = true
	Log.ensure_dir()
	Log.line("MCM build_config dev=" + str(dev) + " path=" + cfg_path)
	if dev:
		var dbg := "03. Debug"
		cfg.set_value("Bool", "debug_enabled", {"name": "Debug mode", "default": false, "value": false, "category": dbg, "menu_pos": 0, "tooltip": "Enable the debug tools below."})
		cfg.set_value("Int", "debug_force_tier", {"name": "Force tier (0=off)", "default": 0, "value": 0, "minRange": 0, "maxRange": 3, "step": 1, "category": dbg, "menu_pos": 1, "tooltip": "1=Common, 2=Rare, 3=Legendary."})
		cfg.set_value("Keycode", "debug_reroll_key", {"name": "Re-roll hovered item", "default": 0, "default_type": "Keycode", "value": 0, "category": dbg, "menu_pos": 2, "tooltip": "Press to re-roll the item under the cursor."})
		cfg.set_value("Bool", "log_rolls", {"name": "Log rolls", "default": false, "value": false, "category": dbg, "menu_pos": 3, "tooltip": "Print every loot roll to the log."})
	cfg.set_value("Info", "version", mod_version())

	return cfg

# Version lives in mod.txt; pack.ps1 also drops it into version.txt. Read the
# copy rather than parsing mod.txt, so the number cannot drift from the release.
static func mod_version() -> String:
	return AffixPanel.mod_version()

# A hand-edited config.ini may hold either MCM's dictionary form
# (`debug_enabled={"value": true}`) or a plain bool, which is what people
# actually type. Both must switch the debug section on, otherwise the plain
# line is dropped by the next save and debug can never be enabled from the file.
static func debug_flag_wanted(cfg: ConfigFile) -> bool:
	if cfg == null:
		return false
	for section in cfg.get_sections():
		if not cfg.has_section_key(section, "debug_enabled"):
			continue
		var v = cfg.get_value(section, "debug_enabled", null)
		if v is Dictionary:
			if v.has("value"):
				return bool(v["value"])
			continue
		if v is bool:
			return v
	return false

static func merge_user_values(cfg: ConfigFile, existing: ConfigFile) -> void:
	for section in cfg.get_sections():
		for key in cfg.get_section_keys(section):
			var new_v = cfg.get_value(section, key)
			if not (new_v is Dictionary) or not existing.has_section_key(section, key):
				continue
			var old_v = existing.get_value(section, key)
			if old_v is Dictionary and old_v.has("value"):
				new_v["value"] = old_v["value"]
			elif old_v is bool or old_v is int or old_v is float or old_v is String:
				# Hand-edited plain value: keep it instead of resetting the key.
				new_v["value"] = old_v
			else:
				continue
			cfg.set_value(section, key, new_v)

func apply_config(cfg: ConfigFile) -> void:
	if cfg == null or cfg.get_sections().is_empty():
		var path := "user://MCM/gimme-the-loot/config.ini"
		if FileAccess.file_exists(path):
			var c := ConfigFile.new()
			c.load(path)
			_cfg.read(c)
	if cfg != null and not cfg.get_sections().is_empty():
		_cfg.read(cfg)
	_debug.configure(_cfg)
	_display.configure(_cfg)

func on_tooltip_update(hint) -> void:
	_display.apply_tooltip(hint)

func on_tooltip_info(_info) -> void:
	_display.clear_tooltip()

func on_item_initialize(_source, data) -> void:
	if _lib == null or not ("_caller" in _lib):
		return
	var item = _lib._caller
	if item == null or not ("slotData" in item) or item.slotData == null:
		return
	var sd = item.slotData
	Store.sync(sd)
	# On load vanilla hands Initialize() the saved SlotData, which carries the
	# roll in its metadata (see _patch_character_save). adopt() moves it onto the
	# live copy that Update() just rebuilt.
	if not Store.adopt(sd, data):
		return
	Store.sync(sd)
	_pending_add_container(sd)
	_display.paint(item)

func _input(event: InputEvent) -> void:
	if _debug.matches_reroll(event):
		if _display.reroll_hovered(get_tree()):
			Log.line("rerolled hovered item")

func reroll_item(item) -> bool:
	if item == null or item.slotData == null:
		return false
	var ctx := {"rarity_roll": 100}
	if _debug.force_tier() == 0:
		ctx["rarity_roll"] = randi_range(1, 100)
	var r: Dictionary = roll_for(item.slotData.itemData, ctx, RandomNumberGenerator.new(), _slot_condition(item.slotData))
	if r["tier"] <= 0:
		r = {"tier": Roll.pick_tier(Roll.tier_weights(ctx, _cfg.freq_mult, 1), randf()),
			 "affixes": Roll.build_affixes(Category.of_item(item.slotData.itemData), 1, item.slotData.itemData, blocked_stats(), RandomNumberGenerator.new(), _slot_condition(item.slotData))}
	Store.stamp(item.slotData, r["tier"], r["affixes"])
	_roll_nested_plates_runtime(item.slotData, ctx, true)
	_pending_add_container(item.slotData)
	_display.paint(item)
	_display.invalidate_tooltip()
	return true

func tag_created_loot(item) -> void:
	var slotData = _created_slot()
	if slotData == null or slotData.itemData == null:
		return
	_roll_into(slotData, {"item": item, "rarity_roll": _caller_rarity_roll()})
	_pending_add_container(slotData)
	_queue_sidecar_save()

func _created_slot():
	if _lib == null:
		return null
	var caller = _lib._caller if "_caller" in _lib else null
	if caller == null or not ("loot" in caller):
		return null
	var loot = caller.loot
	if loot is Array and loot.size() > 0:
		return loot[loot.size() - 1]
	return null

func tag_ai_loot(slotData) -> void:
	if slotData == null or slotData.itemData == null:
		return
	var ctx := {"rarity_roll": _caller_rarity_roll()}
	_roll_into(slotData, ctx)
	_pending_add_container(slotData)
	_queue_sidecar_save()

func on_world_loot_spawned() -> void:
	# LootSimulation.SpawnItems() is void and takes no arguments: this callback
	# must match, or Callable.callv silently skips it.
	if _lib == null:
		return
	var caller = _lib._caller if "_caller" in _lib else null
	if caller == null or not caller.has_method("get_children"):
		return
	var ctx := {"rarity_roll": _caller_rarity_roll()}
	for sd in World.fresh_slots(caller.get_children()):
		_roll_into(sd, ctx, false)

# Interface.Drop() adds the ground pickup to Map first and only then calls
# slotData.Update(), which copies vanilla fields and drops the roll. The pre hook
# remembers the source slot and the map's current children; the post hook finds
# the pickups Drop just added (id diff, so nodes that were already on the ground
# are out of scope) and copies the roll onto each of them.
func on_drop_pre(target) -> void:
	_drop_src = null
	_drop_file = ""
	_drop_ids = {}
	if target == null or not ("slotData" in target) or target.slotData == null:
		return
	var sd = target.slotData
	if sd.itemData == null or Store.tier(sd) <= 0:
		return
	_drop_src = sd
	_drop_file = str(sd.itemData.file)
	_drop_ids = _id_set(_map())

func on_drop_post(_target) -> void:
	_stats_dirty()
	if _drop_src == null:
		return
	var src = _drop_src
	var file := _drop_file
	_drop_src = null
	_drop_file = ""
	var ids := _drop_ids
	_drop_ids = {}
	var map := _map()
	if map == null:
		return
	var carried := 0
	for node in _new_children(map, ids, file):
		if _carry_roll(src, node):
			carried += 1
	if carried > 0 and _debug.should_log():
		Log.line("drop: carried " + str(carried) + " roll(s) onto the ground")

# LoadShelter() is a coroutine: the post hook runs after vanilla finished, so the
# pickups exist. It only receives the shelter's name, so the saved records are
# read back from the same file. SaveShelter() stores the live SlotData and
# ResourceSaver writes metadata, so the roll is in the .tres already -- only the
# new pickup's Update() copy is missing it.
func on_shelter_pre(_shelter_name) -> void:
	_shelter_ids = _id_set(_map())

func on_shelter_loaded(shelter_name) -> void:
	_stats_dirty()
	var ids := _shelter_ids
	_shelter_ids = {}
	var map := _map()
	if map == null:
		return
	var saved: Array = _shelter_saved_items(shelter_name)
	if saved.is_empty():
		return
	var carried: int = _carry_pairs(saved, _new_children(map, ids))
	if carried > 0 and _debug.should_log():
		Log.line("shelter: carried " + str(carried) + " roll(s) back onto the ground")

func on_container_storage(containerGrid) -> void:
	if containerGrid == null or _lib == null or not ("_caller" in _lib):
		return
	var container = _lib._caller
	if container == null or not ("storage" in container):
		return
	var stored = container.storage
	if not (stored is Array):
		return
	var nodes: Array = containerGrid.get_children()
	var count: int = nodes.size()
	if stored.size() < count:
		count = stored.size()
	for i in count:
		var node = nodes[i]
		if node == null or not ("slotData" in node) or node.slotData == null:
			continue
		var src = node.slotData
		var t: int = Store.tier(src)
		if t <= 0:
			continue
		var dst = stored[i]
		if dst == null:
			continue
		var uid := RTLSidecar.get_uid(src)
		if uid != "":
			RTLSidecar.set_uid(dst, uid)
		Store.stamp(dst, t, Store.affixes(src))

func _caller_rarity_roll() -> int:
	if _lib == null:
		return 100
	var caller = _lib._caller if "_caller" in _lib else null
	if caller != null and "rarityRoll" in caller:
		return int(caller.rarityRoll)
	return 100

func _process(_delta: float) -> void:
	if _container_watch <= 0:
		return
	_container_watch -= 1
	if _pending_container.size() > 0:
		_sidecar_write()
		try_restore_container()
		return
	# Idle watching: don't run full sidecar scan/writes every frame
	if _container_watch == 12 or _container_watch == 6 or _container_watch == 1:
		try_restore_container()
	return

func _pending_add_container(slotData) -> void:
	if slotData == null:
		return
	if not ("itemData" in slotData) or slotData.itemData == null:
		return
	var t: int = Store.tier(slotData)
	if t <= 0:
		return
	var id: int = slotData.get_instance_id()
	var file := str(slotData.itemData.file)
	if file.is_empty():
		return
	var uid := RTLSidecar.get_uid(slotData)
	var found_in_prev := false
	if uid == "":
		var prev := _sidecar_read()
		var pbu = prev.get("by_uid", {})
		if pbu is Dictionary:
			for puk in pbu.keys():
				var pe = pbu[puk]
				if pe is Dictionary and str(pe.get("file", "")) == file and int(pe.get("t", 0)) == t:
					RTLSidecar.set_uid(slotData, str(puk))
					uid = str(puk)
					found_in_prev = true
					break
	if uid == "":
		uid = RTLSidecar.ensure_uid(slotData)
	if found_in_prev:
		return
	_pending_container[id] = {
		"sd": slotData,
		"uid": uid,
		"file": file,
		"t": t,
		"a": Store.affixes(slotData).duplicate(true)
	}
	_queue_sidecar_save()

func _queue_sidecar_save() -> void:
	_container_watch = 60
	if _sidecar_deferred:
		return
	_sidecar_deferred = true
	call_deferred("_flush_sidecar_save")

func try_restore_container() -> void:
	var iface = _iface()
	if iface == null:
		return
	var container_node = iface.get_node_or_null("Container")
	if container_node != null:
		var data := _sidecar_read()
		if not data.is_empty():
			_apply_all_under("cont", container_node, data)
			return
	var cont = _get_container_grid(iface)
	if cont == null:
		return
	var data := _sidecar_read()
	if data.is_empty():
		return
	_apply_grid("cont", cont, data)

func _flush_sidecar_save() -> void:
	_sidecar_deferred = false
	if _pending_container.size() > 0:
		_sidecar_write()
		try_restore_container()
	else:
		# When opening/rebuilding container grid, avoid full _sidecar_write() scan
		try_restore_container()
	_container_watch = max(_container_watch, 15)
	call_deferred("_retry_sidecar_save")

func _retry_sidecar_save() -> void:
	if _pending_container.size() > 0:
		_sidecar_write()
	try_restore_container()

func _roll_into(slotData, ctx: Dictionary, persist: bool = true) -> void:
	if slotData == null or slotData.itemData == null:
		return
	if not Category.rollable(slotData.itemData):
		return
	var r: Dictionary = roll_for(slotData.itemData, ctx, RandomNumberGenerator.new(), _slot_condition(slotData))
	if r["tier"] <= 0 and Store.has_tier(slotData):
		return
	Store.stamp(slotData, r["tier"], r["affixes"])
	_roll_nested_plates_runtime(slotData, ctx, persist)
	if not persist:
		# World loot is rebuilt on every map load: stamping the slot is enough,
		# a sidecar entry per pickup would grow the file without bound.
		if _debug.should_log():
			Log.line("world roll " + str(slotData.itemData.name) + " tier=" + str(r["tier"]) + " affixes=" + str(r["affixes"]))
		return
	var uid := RTLSidecar.get_uid(slotData)
	if uid == "":
		uid = RTLSidecar.ensure_uid(slotData)
	if _debug.should_log():
		Log.line("roll " + str(slotData.itemData.name) + " by_uid=" + uid + " tier=" + str(r["tier"]) + " affixes=" + str(r["affixes"]))
	_sidecar_upsert_uid(uid, str(slotData.itemData.file), int(r["tier"]), r["affixes"])
	_queue_sidecar_save()

func _sidecar_upsert_uid(uid: String, file: String, tier: int, affixes: Array) -> void:
	if uid == "" or file == "":
		return
	var prev := _sidecar_read()
	var bu = prev.get("by_uid", {})
	if not (bu is Dictionary):
		bu = {}
	var items_prev = prev.get("items", {})
	if not (items_prev is Dictionary):
		items_prev = {}
	var by_ft_prev = prev.get("by_ft", {})
	if not (by_ft_prev is Dictionary):
		by_ft_prev = {}
	var new_bu: Dictionary = bu.duplicate(true)
	new_bu[uid] = {"t": tier, "a": affixes.duplicate(true), "file": file}
	var f = FileAccess.open(SIDECAR_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"v": SIDECAR_VERSION, "items": items_prev, "by_uid": new_bu, "by_ft": by_ft_prev}))
	f.close()
	_sidecar_invalidate()

# Прочность на момент ролла: unbreakable замораживает именно её. -1.0 значит
# «прочности нет» (шлем и разгрузка всегда спавнятся со 100%, но поле у них есть).
func _slot_condition(slotData) -> float:
	if slotData == null or not ("condition" in slotData):
		return -1.0
	var raw = slotData.get("condition")
	if raw == null:
		return -1.0
	return float(raw)

func roll_for(itemData, ctx: Dictionary, rng: RandomNumberGenerator, condition: float = -1.0) -> Dictionary:
	var cat: String = Category.of_item(itemData)
	if cat == Category.OTHER:
		return {"tier": 0, "affixes": []}
	var rarity_roll: int = int(ctx.get("rarity_roll", 100))
	var ctx_dict := {"rarity_roll": rarity_roll, "corpse": bool(ctx.get("corpse", false)), "joker": bool(ctx.get("joker", false))}
	var weights: Array = Roll.tier_weights(ctx_dict, _cfg.freq_mult, _debug.force_tier())
	var tier: int = Roll.pick_tier(weights, rng.randf())
	var affixes: Array = Roll.build_affixes(cat, tier, itemData, blocked_stats(), rng, condition)
	return {"tier": tier, "affixes": affixes}

func roll_for_plate(itemData, ctx: Dictionary) -> Dictionary:
	if itemData == null or not Category.is_armor_plate(itemData):
		return {"tier": 0, "affixes": []}
	var cat: String = Category.of_item(itemData)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var rarity_roll: int = int(ctx.get("rarity_roll", 100))
	var ctx_dict := {"rarity_roll": rarity_roll, "corpse": bool(ctx.get("corpse", false)), "joker": bool(ctx.get("joker", false))}
	var weights: Array = Roll.tier_weights(ctx_dict, _cfg.freq_mult, _debug.force_tier())
	var tier: int = Roll.pick_tier(weights, rng.randf())
	var affixes: Array = Roll.build_affixes(cat, tier, itemData, blocked_stats(), rng, -1.0)
	return {"tier": tier, "affixes": affixes}

static func roll_nested_plates(slotData, ctx: Dictionary, freq_mult: float, force_tier: int, blocked: Array) -> int:
	if slotData == null or not ("nested" in slotData):
		return 0
	var nested = slotData.nested
	if not (nested is Array):
		return 0
	var rolled := 0
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in range(nested.size()):
		var itemData = nested[i]
		if itemData == null or not Category.is_armor_plate(itemData):
			continue
		if itemData is Resource and str(itemData.resource_path).begins_with("res://") and not "::" in str(itemData.resource_path):
			var dup = itemData.duplicate(true)
			if dup != itemData:
				nested[i] = dup
				itemData = dup
		if Store.is_stamped(itemData):
			continue
		var cat: String = Category.of_item(itemData)
		var rarity_roll: int = int(ctx.get("rarity_roll", 100))
		var ctx_dict := {"rarity_roll": rarity_roll, "corpse": bool(ctx.get("corpse", false)), "joker": bool(ctx.get("joker", false))}
		var weights: Array = Roll.tier_weights(ctx_dict, freq_mult, force_tier)
		var tier: int = Roll.pick_tier(weights, rng.randf())
		var affixes: Array = Roll.build_affixes(cat, tier, itemData, blocked, rng, -1.0)
		Store.stamp(itemData, tier, affixes)
		RTLSidecar.ensure_uid(itemData)
		rolled += 1
	return rolled

func _roll_nested_plates_runtime(slotData, ctx: Dictionary, persist: bool) -> void:
	if slotData == null or not ("nested" in slotData):
		return
	var nested = slotData.nested
	if not (nested is Array):
		return
	for i in range(nested.size()):
		var itemData = nested[i]
		if itemData == null or not Category.is_armor_plate(itemData):
			continue
		if itemData is Resource and str(itemData.resource_path).begins_with("res://") and not "::" in str(itemData.resource_path):
			var dup = itemData.duplicate(true)
			if dup != itemData:
				nested[i] = dup
				itemData = dup
		if Store.is_stamped(itemData):
			if persist:
				var uid0 := RTLSidecar.ensure_uid(itemData)
				if uid0 != "":
					_sidecar_upsert_uid(uid0, RTLSidecar._item_file(itemData), Store.tier(itemData), Store.affixes(itemData))
			continue
		var r: Dictionary = roll_for_plate(itemData, ctx)
		Store.stamp(itemData, int(r.get("tier", 0)), r.get("affixes", []))
		var uid := RTLSidecar.ensure_uid(itemData)
		if persist and uid != "":
			_sidecar_upsert_uid(uid, RTLSidecar._item_file(itemData), int(r.get("tier", 0)), r.get("affixes", []))

# Статы, чей replace-хук занят другим модом: ролл такого стата был бы пустышкой.
func blocked_stats() -> Array:
	if _stats == null:
		return []
	return _stats.blocked_stats()

func _stats_dirty() -> void:
	if _stats != null:
		_stats.mark_dirty()

func _iface() -> Node:
	var tree := get_tree()
	if tree == null:
		return null
	var scene = tree.current_scene
	if scene == null:
		return null
	return scene.get_node_or_null("/root/Map/Core/UI/Interface")

# Same root as _iface(), one level up: Interface.Drop() and Loader.LoadShelter()
# both parent their pickups straight to /root/Map.
func _map() -> Node:
	var tree := get_tree()
	if tree == null:
		return null
	var scene = tree.current_scene
	if scene == null:
		return null
	return scene.get_node_or_null("/root/Map")

func _id_set(node) -> Dictionary:
	var out: Dictionary = {}
	if node == null or not node.has_method("get_children"):
		return out
	for c in node.get_children():
		if is_instance_valid(c):
			out[c.get_instance_id()] = true
	return out

# Children that appeared since the snapshot. The file filter narrows a drop: one
# Drop() call can add several pickups (a stackable item is split into boxes) but
# only those of the dropped model may take its roll.
func _new_children(map, before: Dictionary, file_filter: String = "") -> Array:
	var out: Array = []
	if map == null or not map.has_method("get_children"):
		return out
	for c in map.get_children():
		if not is_instance_valid(c):
			continue
		if before.has(c.get_instance_id()):
			continue
		if not ("slotData" in c) or c.slotData == null:
			continue
		if not ("itemData" in c.slotData) or c.slotData.itemData == null:
			continue
		if file_filter != "" and str(c.slotData.itemData.file) != file_filter:
			continue
		out.append(c)
	return out

# Copy the roll onto a SlotData of our own rather than stamping in place: the
# pickup's slotData comes from its scene and is shared by every instance of that
# scene, so stamping it would hand the roll to unrelated pickups. Vanilla does
# the same in LootSimulation.SpawnItems(). Update() keeps the vanilla fields
# vanilla just wrote -- the amount of a split stack, attachments in nested.
func _carry_roll(src, node) -> bool:
	if src == null or node == null:
		return false
	if not ("slotData" in node) or node.slotData == null:
		return false
	if not ("itemData" in node.slotData) or node.slotData.itemData == null:
		return false
	if Store.tier(src) <= 0:
		return false
	var fresh := SlotData.new()
	fresh.Update(node.slotData)
	if not Store.mirror(src, fresh):
		return false
	node.slotData = fresh
	return true

# A node with no usable slotData still takes a slot in the live list, so the
# indexes pair_positions() returns keep pointing at the right node.
func _carry_pairs(saved: Array, nodes: Array) -> int:
	if not (nodes is Array) or nodes.is_empty():
		return 0
	var live: Array = []
	for node in nodes:
		if node == null or not ("slotData" in node) or node.slotData == null:
			live.append({})
			continue
		var sd = node.slotData
		if not ("itemData" in sd) or sd.itemData == null or not ("global_position" in node):
			live.append({})
			continue
		live.append({"file": str(sd.itemData.file), "pos": node.global_position})
	var carried := 0
	for pair in World.pair_positions(saved, live):
		if _carry_roll(saved[int(pair[0])]["slotData"], nodes[int(pair[1])]):
			carried += 1
	return carried

func _shelter_saved_items(shelter_name) -> Array:
	var out: Array = []
	if shelter_name == null:
		return out
	var key := str(shelter_name)
	if key == "":
		return out
	var path := "user://" + key + ".tres"
	if not ResourceLoader.exists(path):
		return out
	var shelter = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if shelter == null or not ("items" in shelter):
		return out
	var items = shelter.items
	if not (items is Array):
		return out
	for entry in items:
		if entry == null or not ("slotData" in entry) or entry.slotData == null:
			continue
		var sd = entry.slotData
		if not ("itemData" in sd) or sd.itemData == null:
			continue
		if Store.tier(sd) <= 0:
			continue
		if not ("position" in entry):
			continue
		var pos = entry.position
		if not (pos is Vector3) or not pos.is_finite():
			continue
		out.append({"file": str(sd.itemData.file), "pos": pos, "slotData": sd})
	return out

const SIDECAR_PATH := "user://roadtoloot_moddata.json"
const SIDECAR_TMP := "user://roadtoloot_moddata.json.tmp"
const SIDECAR_VERSION := 3
const CHARACTER_PATH := "user://Character.tres"

func _restore_nested_plates(slotData, by_uid: Dictionary, claimed_uids: Dictionary = {}) -> int:
	if slotData == null or not ("nested" in slotData):
		return 0
	var nested = slotData.nested
	if not (nested is Array):
		return 0
	if by_uid == null or not (by_uid is Dictionary):
		by_uid = {}
	var restored := 0
	for i in range(nested.size()):
		var itemData = nested[i]
		if itemData == null or not Category.is_armor_plate(itemData):
			continue
		var shared_res := itemData is Resource and str(itemData.resource_path).begins_with("res://") and not "::" in str(itemData.resource_path)
		var pre_uid := ""
		var pre_tier := 0
		var pre_aff: Array = []
		if shared_res:
			if itemData.has_meta("rtl_uid"):
				pre_uid = str(itemData.get_meta("rtl_uid", ""))
			if itemData.has_meta("rtl_loot_tier"):
				pre_tier = int(itemData.get_meta("rtl_loot_tier", 0))
			if itemData.has_meta("rtl_loot_affixes"):
				var m = itemData.get_meta("rtl_loot_affixes")
				if m is Array:
					pre_aff = m.duplicate(true)
			if itemData.has_meta("rtl_loot_tier"): itemData.remove_meta("rtl_loot_tier")
			if itemData.has_meta("rtl_loot_affixes"): itemData.remove_meta("rtl_loot_affixes")
			if itemData.has_meta("rtl_uid"): itemData.remove_meta("rtl_uid")
			if itemData.has_meta("rtl_plate"): itemData.remove_meta("rtl_plate")
			if "loot_tier" in itemData: itemData.loot_tier = 0
			if "loot_affixes" in itemData: itemData.loot_affixes = []
		else:
			pre_uid = RTLSidecar.get_uid(itemData)
			pre_tier = Store.tier(itemData)
			pre_aff = Store.affixes(itemData)
		if shared_res:
			var dup = itemData.duplicate(true)
			if dup != itemData:
				nested[i] = dup
				itemData = dup
				if pre_uid != "":
					RTLSidecar.set_uid(itemData, pre_uid)
				if pre_tier > 0 or not pre_aff.is_empty():
					Store.stamp(itemData, pre_tier, pre_aff)
		if Store.has_tier(itemData):
			continue
		var uid := RTLSidecar.get_uid(itemData)
		if uid != "" and by_uid.has(uid):
			var entry = by_uid[uid]
			if entry is Dictionary:
				Store.stamp(itemData, int(entry.get("t", 0)), entry.get("a", []))
				RTLSidecar.set_uid(itemData, uid)
				if claimed_uids != null:
					claimed_uids[uid] = true
				restored += 1
				continue
		var file := RTLSidecar._item_file(itemData)
		if file == "":
			continue
		# File fallback: only when exactly one unclaimed by_uid entry matches this file.
		var match_uid := ""
		var match_count := 0
		for puk in by_uid.keys():
			var pe = by_uid[puk]
			if not (pe is Dictionary):
				continue
			if str(pe.get("file", "")) != file:
				continue
			var puk_s := str(puk)
			if claimed_uids != null and claimed_uids.has(puk_s):
				continue
			match_uid = puk_s
			match_count += 1
			if match_count > 1:
				break
		if match_count == 1 and match_uid != "" and by_uid.has(match_uid):
			var entry2 = by_uid[match_uid]
			if entry2 is Dictionary:
				Store.stamp(itemData, int(entry2.get("t", 0)), entry2.get("a", []))
				RTLSidecar.set_uid(itemData, match_uid)
				if claimed_uids != null:
					claimed_uids[match_uid] = true
				restored += 1
	return restored

func _collect_grid(kind: String, grid, out: Dictionary) -> void:
	if grid == null:
		return
	var seen: Dictionary = {}
	for item in grid.get_children():
		if item == null or not ("slotData" in item) or item.slotData == null:
			continue
		var itemData = item.slotData.itemData
		if itemData == null:
			continue
		var file: String = str(itemData.file)
		var n: int = int(seen.get(file, 0))
		seen[file] = n + 1
		var t: int = Store.tier(item.slotData)
		if t <= 0:
			continue
		out[kind + "|" + file + "|" + str(n)] = {"t": t, "a": Store.affixes(item.slotData)}

func _collect_all_under(kind: String, root: Node, out: Dictionary, by_uid_out: Dictionary = {}, for_write: bool = false) -> void:
	if root == null:
		return
	var seen: Dictionary = {}
	var stack: Array = [root]
	while stack.size() > 0:
		var cur = stack.pop_back()
		if cur == null:
			continue
		for c in cur.get_children():
			if c == null:
				continue
			stack.push_back(c)
			if "slotData" in c and c.slotData != null and c.slotData.itemData != null:
				var slotData_c = c.slotData
				var itemData = slotData_c.itemData
				if kind == "cont":
					var pid_c: int = slotData_c.get_instance_id()
					if _pending_container.has(pid_c):
						_pending_container.erase(pid_c)
					var t_c := Store.tier(slotData_c)
					if t_c > 0 and by_uid_out != null:
						var uid_c := ""
						if for_write:
							uid_c = RTLSidecar.get_uid(slotData_c)
						else:
							uid_c = RTLSidecar.ensure_uid(slotData_c)
						if uid_c != "":
							var file_c := str(itemData.file)
							if file_c != "":
								by_uid_out[uid_c] = {"t": t_c, "a": Store.affixes(slotData_c).duplicate(true), "file": file_c}
					continue
				var file: String = str(itemData.file)
				var n: int = int(seen.get(file, 0))
				seen[file] = n + 1
				var t: int = Store.tier(slotData_c)
				if t <= 0:
					continue
				out[kind + "|" + file + "|" + str(n)] = {"t": t, "a": Store.affixes(slotData_c)}

func _is_equipment_slot(slot) -> bool:
	if slot == null or not (slot is Node):
		return false
	var script = slot.get_script()
	return script != null and str(script.get_global_name()) == "Slot"

func _collect_slots(kind: String, equipment, out: Dictionary) -> void:
	if equipment == null:
		return
	for slot in equipment.get_children():
		if not _is_equipment_slot(slot) or slot.get_child_count() == 0:
			continue
		var item = slot.get_child(0)
		if item == null or not ("slotData" in item) or item.slotData == null:
			continue
		var itemData = item.slotData.itemData
		if itemData == null:
			continue
		var t: int = Store.tier(item.slotData)
		if t <= 0:
			continue
		out[kind + "|" + str(itemData.file) + "|" + str(slot.name)] = {"t": t, "a": Store.affixes(item.slotData)}

func _apply_grid(kind: String, grid, data: Dictionary) -> void:
	if grid == null or data.is_empty():
		return
	var by_uid: Dictionary = {}
	if data.has("by_uid") and data["by_uid"] is Dictionary:
		by_uid = data["by_uid"]
	var by_ft: Dictionary = {}
	if data.has("by_ft") and data["by_ft"] is Dictionary:
		by_ft = data["by_ft"]
	var seen: Dictionary = {}
	var used_ft: Dictionary = {}
	for item in grid.get_children():
		if item == null or not ("slotData" in item) or item.slotData == null:
			continue
		var slotData = item.slotData
		var itemData = slotData.itemData
		if itemData == null:
			continue
		_restore_nested_plates(slotData, by_uid)
		if kind == "cont":
			var uid = RTLSidecar.get_uid(slotData)
			if uid != "" and by_uid.has(uid):
				var entry_uid = by_uid[uid]
				if entry_uid is Dictionary:
					RTLSidecar.set_uid(slotData, uid)
					Store.stamp(slotData, int(entry_uid.get("t", 0)), entry_uid.get("a", []))
					_display.paint(item)
					continue
			var t_cur := Store.tier(slotData)
			var file_cand := str(itemData.file)
			if t_cur > 0 and by_ft is Dictionary:
				var ftk_cand := file_cand + "|" + str(t_cur)
				if by_ft.has(ftk_cand) and by_ft[ftk_cand] is Array:
					var arr_c = by_ft[ftk_cand]
					var idx := int(used_ft.get(ftk_cand, 0))
					if arr_c is Array and idx < arr_c.size():
						var cand = arr_c[idx]
						if cand is Dictionary:
							var na = cand.get("a", [])
							var nuid = str(cand.get("uid", ""))
							if nuid != "":
								RTLSidecar.set_uid(slotData, nuid)
								if not by_uid.has(nuid):
									by_uid[nuid] = {"t": t_cur, "a": na, "file": file_cand}
							Store.stamp(slotData, t_cur, na)
							_display.paint(item)
							used_ft[ftk_cand] = idx + 1
							continue
			# fallback: search by_uid by file+tier
			if t_cur > 0 and by_uid is Dictionary:
				for puk in by_uid.keys():
					var pe = by_uid[puk]
					if pe is Dictionary and str(pe.get("file", "")) == file_cand and int(pe.get("t", 0)) == t_cur:
						RTLSidecar.set_uid(slotData, str(puk))
						Store.stamp(slotData, int(pe.get("t", 0)), pe.get("a", []))
						_display.paint(item)
						break
				continue
		var file: String = str(itemData.file)
		var n: int = int(seen.get(file, 0))
		seen[file] = n + 1
		# The roll now travels inside the save itself. The positional sidecar key
		# is a fallback for saves written by older builds, so it must never
		# overwrite a roll that came from metadata: the key is "Nth item with this
		# file" and a reshuffled grid would hand it to a different item.
		if Store.has_tier(slotData):
			continue
		var entry = data.get(kind + "|" + file + "|" + str(n))
		if not (entry is Dictionary):
			var items_dict = data.get("items", null)
			if items_dict is Dictionary:
				entry = items_dict.get(kind + "|" + file + "|" + str(n))
		if not (entry is Dictionary):
			continue
		Store.stamp(slotData, int(entry.get("t", 0)), entry.get("a", []))
		_display.paint(item)

func _apply_all_under(kind: String, root: Node, data: Dictionary) -> void:
	if root == null or data.is_empty():
		return
	var by_uid: Dictionary = {}
	if data.has("by_uid") and data["by_uid"] is Dictionary:
		by_uid = data["by_uid"]
	var by_ft: Dictionary = {}
	if data.has("by_ft") and data["by_ft"] is Dictionary:
		by_ft = data["by_ft"]
	var items_dict_fallback: Dictionary = {}
	if data.has("items") and data["items"] is Dictionary:
		items_dict_fallback = data["items"]
	var seen: Dictionary = {}
	var used_ft: Dictionary = {}
	var stack: Array = [root]
	while stack.size() > 0:
		var cur = stack.pop_back()
		if cur == null:
			continue
		for c in cur.get_children():
			if c == null:
				continue
			stack.push_back(c)
			if "slotData" in c and c.slotData != null and c.slotData.itemData != null:
				var slotData_c = c.slotData
				var itemData = slotData_c.itemData
				_restore_nested_plates(slotData_c, by_uid)
				if kind == "cont":
					var uid_c = RTLSidecar.get_uid(slotData_c)
					if uid_c != "" and by_uid.has(uid_c):
						var entry_uid_c = by_uid[uid_c]
						if entry_uid_c is Dictionary:
							RTLSidecar.set_uid(slotData_c, uid_c)
							Store.stamp(slotData_c, int(entry_uid_c.get("t", 0)), entry_uid_c.get("a", []))
							_display.paint(c)
							continue
					var t_cur_c := Store.tier(slotData_c)
					if t_cur_c > 0 and by_ft is Dictionary:
						var file_cand_c := str(itemData.file)
						var ftk_cand_c := file_cand_c + "|" + str(t_cur_c)
						if by_ft.has(ftk_cand_c) and by_ft[ftk_cand_c] is Array:
							var arr_c2 = by_ft[ftk_cand_c]
							var idx_c := int(used_ft.get(ftk_cand_c, 0))
							if arr_c2 is Array and idx_c < arr_c2.size():
								var cand_c = arr_c2[idx_c]
								if cand_c is Dictionary:
									var nuid_c := str(cand_c.get("uid", ""))
									if nuid_c != "":
										RTLSidecar.set_uid(slotData_c, nuid_c)
									Store.stamp(slotData_c, t_cur_c, cand_c.get("a", []))
									_display.paint(c)
									used_ft[ftk_cand_c] = idx_c + 1
									if nuid_c != "" and not by_uid.has(nuid_c):
										by_uid[nuid_c] = {"t": t_cur_c, "a": cand_c.get("a", []), "file": file_cand_c}
									continue
				var file: String = str(itemData.file)
				var n: int = int(seen.get(file, 0))
				seen[file] = n + 1
				var entry = data.get(kind + "|" + file + "|" + str(n))
				if not (entry is Dictionary):
					entry = items_dict_fallback.get(kind + "|" + file + "|" + str(n))
				if not (entry is Dictionary):
					continue
				Store.stamp(slotData_c, int(entry.get("t", 0)), entry.get("a", []))
				_display.paint(c)

func _apply_slots(kind: String, equipment, data: Dictionary) -> void:
	if equipment == null:
		return
	var by_uid: Dictionary = {}
	if data.has("by_uid") and data["by_uid"] is Dictionary:
		by_uid = data["by_uid"]
	for slot in equipment.get_children():
		if not _is_equipment_slot(slot) or slot.get_child_count() == 0:
			continue
		var item = slot.get_child(0)
		if item == null or not ("slotData" in item) or item.slotData == null:
			continue
		var itemData = item.slotData.itemData
		if itemData == null:
			continue
		_restore_nested_plates(item.slotData, by_uid)
		# Same rule as _apply_grid: metadata wins, the sidecar only fills gaps
		# left by saves written by older builds.
		if Store.has_tier(item.slotData):
			continue
		var key := kind + "|" + str(itemData.file) + "|" + str(slot.name)
		var entry = data.get(key)
		if not (entry is Dictionary):
			# _sidecar_read() nests the positional keys under "items", so the
			# top-level lookup above always misses. Without this fallback the
			# equipment half of every legacy save stayed unrolled.
			var items_dict = data.get("items", null)
			if items_dict is Dictionary:
				entry = items_dict.get(key)
		if not (entry is Dictionary):
			continue
		Store.stamp(item.slotData, int(entry.get("t", 0)), entry.get("a", []))
		_display.paint(item)

func _get_container_grid(iface) -> Node:
	if iface == null:
		return null
	var c = iface.get("Container")
	if c == null:
		c = iface.get_node_or_null("Container")
	if c != null and c.get_child_count() > 0:
		# try direct grid children
		for child in c.get_children():
			if child == null:
				continue
			var cn = str(child.name).to_lower()
			if child.get_child_count() >= 0 and ("grid" in cn or child.has_method("get_children")):
				# prefer nodes that look like grids (have item children)
				if child.get_child_count() > 0:
					var first = child.get_child(0)
					if first != null and ("slotData" in first):
						return child
		# fallback: first child
		var first_child = c.get_child(0)
		if first_child != null and ("slotData" in first_child or first_child.get_child_count() >= 0):
			# if first child has slotData items maybe it's the grid
			if first_child.get_child_count() > 0:
				var fc = first_child.get_child(0)
				if fc != null and ("slotData" in fc):
					return first_child
			# or maybe items are direct children? unlikely
			return first_child
		return c
	return c

func _sidecar_write() -> void:
	var iface = _iface()
	if _debug.should_log():
		Log.line("[RTL-DBG] _sidecar_write: iface=" + str(iface) + " (null=" + str(iface == null) + ")")
	if iface == null:
		return

	var inv = iface.get("inventoryGrid")
	var cat = iface.get("catalogGrid")
	var eqp = iface.get("equipment")
	var cont = _get_container_grid(iface)
	var items: Dictionary = {}
	_collect_grid("inv", iface.get("inventoryGrid"), items)
	_collect_grid("cat", iface.get("catalogGrid"), items)
	_collect_slots("eq", iface.get("equipment"), items)
	var container_node = iface.get_node_or_null("Container")
	var by_uid: Dictionary = {}
	var prev_raw: Dictionary = _sidecar_read()
	if _debug.should_log():
		Log.line("[RTL-DBG] _sidecar_write: prev sidecar size=" + str(prev_raw.size()))
	var prev_by_uid: Dictionary = {}
	if prev_raw.has("by_uid") and prev_raw["by_uid"] is Dictionary:
		prev_by_uid = prev_raw["by_uid"]
	var prev_by_ft: Dictionary = {}
	if prev_raw.has("by_ft") and prev_raw["by_ft"] is Dictionary:
		prev_by_ft = prev_raw["by_ft"]
	# merge pending container loot
	var pending_added := 0
	if _pending_container.size() > 0:
		for pid in _pending_container.keys().duplicate():
			var e = _pending_container[pid]
			if not is_instance_valid(e.get("sd", null)):
				_pending_container.erase(pid)
				continue
			var sd_e = e["sd"]
			if sd_e == null or not ("itemData" in sd_e) or sd_e.itemData == null:
				_pending_container.erase(pid)
				continue
			var t2 := Store.tier(sd_e)
			if t2 <= 0:
				_pending_container.erase(pid)
				continue
			var file2 := str(sd_e.itemData.file)
			if file2.is_empty():
				file2 = str(e.get("file", ""))
			if file2.is_empty():
				continue
			var uid_e := str(e.get("uid", ""))
			if uid_e == "":
				uid_e = RTLSidecar.get_uid(sd_e)
			if uid_e == "":
				for puk in prev_by_uid.keys():
					var pe = prev_by_uid[puk]
					if pe is Dictionary and str(pe.get("file", "")) == file2 and int(pe.get("t", 0)) == t2:
						uid_e = str(puk)
						if uid_e != "":
							RTLSidecar.set_uid(sd_e, uid_e)
							e["uid"] = uid_e
							break
			if uid_e == "":
				_pending_container.erase(pid)
				continue
			if prev_by_uid.has(uid_e):
				RTLSidecar.set_uid(sd_e, uid_e)
				e["uid"] = uid_e
				_pending_container.erase(pid)
				continue
			if by_uid.has(uid_e):
				_pending_container.erase(pid)
				continue
			if container_node != null:
				_collect_all_under("cont", container_node, items, by_uid, true)
			else:
				_collect_grid("cont", cont, items)
			by_uid[uid_e] = {"t": t2, "a": Store.affixes(sd_e).duplicate(true), "file": file2}
			var ftk2 := file2 + "|" + str(t2)
			if not (prev_by_ft.has(ftk2) and prev_by_ft[ftk2] is Array):
				prev_by_ft[ftk2] = []
			if prev_by_ft[ftk2] is Array:
				prev_by_ft[ftk2].append({"uid": uid_e, "a": Store.affixes(sd_e).duplicate(true)})
			pending_added += 1
			_pending_container.erase(pid)
			continue
	else:
		by_uid = {}
	if container_node != null:
		_collect_all_under("cont", container_node, items, by_uid, true)
	elif cont != null:
		_collect_grid("cont", cont, items)
	if _debug.should_log():
		Log.line("[RTL-DBG] _sidecar_write: collected rolls=" + str(items.size()))
	var prev_items: Dictionary = {}
	if prev_raw.has("items") and prev_raw["items"] is Dictionary:
		prev_items = prev_raw["items"]
	var merged: Dictionary = prev_items.duplicate(true)
	for k in items.keys():
		merged[k] = items[k]
	var merged_by_uid: Dictionary = prev_by_uid.duplicate(true)
	# Merge live by_uid from scans
	for uk in by_uid.keys():
		var new_e = by_uid[uk]
		if not (new_e is Dictionary):
			continue
		if merged_by_uid.has(uk):
			var old_e = merged_by_uid[uk]
			if old_e is Dictionary:
				var old_a = old_e.get("a", [])
				var new_a = new_e.get("a", [])
				if (old_a is Array and old_a.size() > 0) and (new_a is Array and new_a.size() == 0):
					continue
		merged_by_uid[uk] = new_e
	# Also scan all current slotData to rebuild mapping from live objects
	var all_slots: Array = []
	if iface != null:
		_scan_collect_slots(iface, all_slots)
	if container_node != null:
		_scan_collect_slots(container_node, all_slots)
	for sd in all_slots:
		if sd == null:
			continue
		var f_live := ""
		if "itemData" in sd and sd.itemData != null:
			f_live = str(sd.itemData.file)
		else:
			f_live = RTLSidecar._item_file(sd)
		if f_live == "":
			continue
		var t_live := Store.tier(sd)
		if t_live <= 0:
			continue
		var u_live := RTLSidecar.get_uid(sd)
		if u_live == "":
			continue
		var a_live := Store.affixes(sd)
		if not merged_by_uid.has(u_live):
			merged_by_uid[u_live] = {"t": t_live, "a": a_live, "file": f_live}
		else:
			var me = merged_by_uid[u_live]
			if me is Dictionary:
				var ma = me.get("a", [])
				if (ma is Array and ma.size() == 0) and (a_live is Array and a_live.size() > 0):
					me["a"] = a_live
					me["t"] = t_live
					me["file"] = f_live
					merged_by_uid[u_live] = me
	if _debug.should_log():
		Log.line("[RTL-DBG] _sidecar_write: after merge size=" + str(merged.size()) + " by_uid=" + str(merged_by_uid.size()) + " (_container_watch=" + str(_container_watch) + ")")
	if merged.is_empty() and merged_by_uid.is_empty():
		if _debug.should_log():
			Log.line("[RTL-DBG] _sidecar_write: SKIP WRITE (no rolls)")
		return
	if merged.size() == prev_items.size() and merged_by_uid.size() == prev_by_uid.size() and pending_added == 0:
		if _container_watch <= 0:
			if _debug.should_log():
				Log.line("[RTL-DBG] _sidecar_write: SKIP WRITE (no new rolls and not watching)")
			return
		if _debug.should_log():
			Log.line("[RTL-DBG] _sidecar_write: SKIP WRITE (watching but unchanged)")
		return
	var f = FileAccess.open(SIDECAR_TMP, FileAccess.WRITE)
	if f == null:
		Log.warn("sidecar: cannot open " + SIDECAR_TMP)
		return
	var by_ft_out: Dictionary = prev_by_ft.duplicate(true)
	if not (by_ft_out is Dictionary):
		by_ft_out = {}
	f.store_string(JSON.stringify({"v": SIDECAR_VERSION, "items": merged, "by_uid": merged_by_uid, "by_ft": by_ft_out}))
	f.close()
	var err := _replace(SIDECAR_TMP, SIDECAR_PATH)
	if err != OK:
		Log.warn("sidecar: replace failed (code " + str(err) + ")")
		_sidecar_invalidate()
		return
	_sidecar_invalidate()
	if _debug.should_log():
		Log.line("[RTL-DBG] _sidecar_write: wrote items=" + str(merged.size()) + " by_uid=" + str(merged_by_uid.size()) + " (prev_items=" + str(prev_items.size()) + " prev_by_uid=" + str(prev_by_uid.size()) + " new=" + str(items.size()) + ")")
	if _debug.should_log():
		Log.line("sidecar: wrote " + str(merged.size()) + " rolls (new=" + str(items.size()) + ")")

static func _replace(from_path: String, to_path: String) -> int:
	var g_from := ProjectSettings.globalize_path(from_path)
	var g_to := ProjectSettings.globalize_path(to_path)
	var err := DirAccess.rename_absolute(g_from, g_to)
	if err == OK:
		return OK
	DirAccess.remove_absolute(g_to)
	return DirAccess.rename_absolute(g_from, g_to)

func _scan_collect_slots(node: Node, out: Array) -> void:
	if node == null:
		return
	if "slotData" in node and node.slotData != null:
		out.append(node.slotData)
		_scan_collect_nested(node.slotData, out)
	for c in node.get_children():
		if c != null:
			_scan_collect_slots(c, out)

func _scan_collect_nested(slotData, out: Array) -> void:
	if slotData == null or not ("nested" in slotData):
		return
	var nested = slotData.nested
	if not (nested is Array):
		return
	for itemData in nested:
		if itemData != null and Category.is_armor_plate(itemData):
			out.append(itemData)

func _sidecar_read() -> Dictionary:
	if not _sidecar_cache_valid:
		_sidecar_cached = _sidecar_parse()
		_sidecar_cache_valid = true
	# restore-пути правят by_uid на месте; кэш должен остаться нетронутым
	return _sidecar_cached.duplicate(true)

func _sidecar_invalidate() -> void:
	_sidecar_cached = {}
	_sidecar_cache_valid = false

func _sidecar_parse() -> Dictionary:
	if not FileAccess.file_exists(SIDECAR_PATH):
		return {}
	var txt := FileAccess.get_file_as_string(SIDECAR_PATH)
	var parsed = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		Log.warn("sidecar: unreadable, ignoring")
		return {}
	var v := int(parsed.get("v", 0))
	if v != SIDECAR_VERSION and v != 2:
		return {}
	# Positional keys ("Nth item with this file") are not an identity: after a
	# reload a plain item can occupy that slot and inherit somebody else's roll.
	# v3 carries the roll in Character.tres and by_uid, so those keys are ignored.
	# v2 is still read once so an old save migrates before its next write.
	if v == SIDECAR_VERSION:
		parsed["items"] = {}
	if parsed.has("items") and parsed["items"] is Dictionary:
		var out := {}
		out["items"] = parsed["items"]
		if parsed.has("by_uid") and parsed["by_uid"] is Dictionary:
			out["by_uid"] = parsed["by_uid"]
		else:
			out["by_uid"] = {}
		if parsed.has("by_ft") and parsed["by_ft"] is Dictionary:
			out["by_ft"] = parsed["by_ft"]
		else:
			out["by_ft"] = {}
		return out
	if parsed.has("by_uid") and parsed["by_uid"] is Dictionary and parsed.has("items") and parsed["items"] is Dictionary:
		var out2 := {}
		out2["items"] = parsed["items"]
		out2["by_uid"] = parsed["by_uid"]
		out2["by_ft"] = parsed.get("by_ft", {})
		return out2
	return {}

func on_save_character() -> void:
	if _debug.should_log():
		Log.line("[RTL-DBG] HOOK on_save_character called")
	# Runs on every character save, not only while a container is open: the
	# metadata pass is what keeps the roll inside the save file itself.
	_patch_character_save()
	if _pending_container.is_empty() and _container_watch <= 0:
		if _debug.should_log():
			Log.line("[RTL-DBG] HOOK on_save_character: SKIP sidecar write (no pending)")
		return
	_sidecar_write()

# SaveCharacter() builds a fresh SlotData per item with Update(), and Update()
# copies vanilla fields only -- the roll's metadata never makes it in. The save
# has already hit the disk by the time this runs, so reload it, put the rolls
# back on the saved copies in vanilla's own order, and write it again.
func _patch_character_save() -> void:
	var iface = _iface()
	if iface == null:
		return
	if not ResourceLoader.exists(CHARACTER_PATH):
		return
	var character = ResourceLoader.load(CHARACTER_PATH, "", ResourceLoader.CACHE_MODE_REPLACE)
	if character == null or not ("inventory" in character):
		return
	var inventory = character.get("inventory")
	var equipment = character.get("equipment")
	var catalog = character.get("catalog")
	var copied := 0
	if inventory is Array:
		copied += Store.mirror_list(_live_grid_slots(iface.get("inventoryGrid")), inventory)
	if equipment is Array:
		copied += Store.mirror_list(_live_equip_slots(iface.get("equipment")), equipment)
	if catalog is Array:
		copied += Store.mirror_list(_live_grid_slots(iface.get("catalogGrid")), catalog)
	if copied <= 0:
		return
	var err := ResourceSaver.save(character, CHARACTER_PATH)
	if err != OK:
		Log.warn("save: could not write the roll into Character.tres (code " + str(err) + ")")
		return
	Log.line("save: mirrored " + str(copied) + " roll(s) into Character.tres")

# Vanilla's loop: every child of the grid becomes one saved SlotData, in child
# order, with no filtering. null keeps the indexes aligned.
func _live_grid_slots(grid) -> Array:
	var out: Array = []
	if grid == null:
		return out
	for item in grid.get_children():
		if item != null and ("slotData" in item):
			out.append(item.slotData)
		else:
			out.append(null)
	return out

# Vanilla's loop: only real Slot nodes that hold an item contribute an entry.
func _live_equip_slots(equipment) -> Array:
	var out: Array = []
	if equipment == null:
		return out
	for slot in equipment.get_children():
		if not _is_equipment_slot(slot) or slot.get_child_count() == 0:
			continue
		var item = slot.get_child(0)
		if item != null and ("slotData" in item):
			out.append(item.slotData)
		else:
			out.append(null)
	return out

func on_load_character() -> void:
	_stats_dirty()
	if _debug.should_log():
		Log.line("[RTL-DBG] HOOK on_load_character called")
	var data := _sidecar_read()
	var data_count := 0
	if data is Dictionary:
		if data.has("items") and data["items"] is Dictionary:
			data_count += data["items"].size()
		if data.has("by_uid") and data["by_uid"] is Dictionary:
			data_count += data["by_uid"].size()
	if _debug.should_log():
		Log.line("[RTL-DBG] on_load_character: data.size=" + str(data_count))
	if data.is_empty():
		return
	var iface = _iface()
	if _debug.should_log():
		Log.line("[RTL-DBG] on_load_character: iface=" + str(iface))
	if iface == null:
		return
	if _debug.should_log():
		Log.line("[RTL-DBG] on_load_character: about to apply grid/cat/slots/cont")
	_apply_grid("inv", iface.get("inventoryGrid"), data)
	_apply_grid("cat", iface.get("catalogGrid"), data)
	var container_node2 = iface.get_node_or_null("Container")
	if container_node2 != null:
		_apply_all_under("cont", container_node2, data)
	else:
		_apply_grid("cont", _get_container_grid(iface), data)
	_apply_slots("eq", iface.get("equipment"), data)
	if _debug.should_log():
		Log.line("sidecar: restored " + str(data_count) + " rolls")

func on_new_game(_difficulty, _season) -> void:
	_stats_dirty()
	if FileAccess.file_exists(SIDECAR_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SIDECAR_PATH))
	_sidecar_invalidate()
	Log.line("sidecar: cleared for a new run")


# --- GTL affixes tool (Tools button + single-screen panel) ------------------
#
# New "GTL" button in vanilla `Tools/Buttons/Margin/Buttons`; panel is our own
# Control placed next to vanilla tool pages under `Tools`. Exclusive through
# vanilla's button group; hides via `interface-hidealltools-post`, opens and
# refreshes content on press. Injection re-runs on `interface-open-post`
# (a map change frees the old nodes).

func on_interface_open_post() -> void:
	var iface = _gtl_caller_iface()
	if iface == null:
		iface = _iface()
	var was_visible: bool = _gtl_panel_root != null and is_instance_valid(_gtl_panel_root) and _gtl_panel_root.visible
	_inject_gtl(iface)
	if was_visible:
		_rebuild_gtl_content(iface)
		_affix_panel.show()
		if _gtl_button != null and is_instance_valid(_gtl_button):
			_gtl_button.set_pressed_no_signal(true)
	else:
		_hide_gtl_panel()

func on_hide_all_tools_post() -> void:
	# `_gtl_opening` guards the call we make ourselves from `_on_gtl_pressed`:
	# vanilla's HideAllTools would otherwise hide the panel we are about to show.
	if _gtl_opening:
		return
	_hide_gtl_panel()

func on_interface_updatestats_post(_update_labels = null) -> void:
	var iface = _iface()
	if iface != null:
		_sync_all_slotdata(iface)
	_restore_equipped_nested_plates()
	if _gtl_panel_root == null or not is_instance_valid(_gtl_panel_root):
		return
	if not _gtl_panel_root.visible:
		return
	var iface2 = _iface_node()
	if iface2 == null:
		return
	_rebuild_gtl_content(iface2)
	_affix_panel.show()

func _sync_all_slotdata(iface) -> void:
	var all: Array = []
	_scan_collect_slots(iface, all)
	for sd in all:
		if sd != null:
			Store.sync(sd)

func _restore_equipped_nested_plates() -> void:
	var iface = _iface_node()
	if iface == null:
		return
	var equipment = iface.get("equipmentUI")
	if equipment == null or not (equipment is Object) or not equipment.has_method("get_child_count"):
		return
	var sc := _sidecar_read()
	var by_uid = sc.get("by_uid", {})
	if not (by_uid is Dictionary):
		by_uid = {}
	var claimed_uids: Dictionary = {}
	var all: Array = []
	_scan_collect_slots(iface, all)
	for sd in all:
		if sd == null:
			continue
		var u := RTLSidecar.get_uid(sd)
		if u != "":
			claimed_uids[u] = true
	for i in equipment.get_child_count():
		var slot = equipment.get_child(i)
		if slot == null or not (slot is Node) or slot.get_child_count() == 0:
			continue
		var item = slot.get_child(0)
		if item == null or not ("slotData" in item) or item.slotData == null:
			continue
		_restore_nested_plates(item.slotData, by_uid, claimed_uids)

func _gtl_caller_iface():
	if _lib == null or not ("_caller" in _lib):
		return null
	var caller = _lib._caller
	if caller == null or not (caller is Object):
		return null
	return caller

func _iface_node():
	var iface = _iface()
	if iface != null:
		return iface
	if not is_instance_valid(_gtl_iface):
		_gtl_iface = null
	return _gtl_iface

func _inject_gtl(iface) -> void:
	if iface == null or not (iface is Node):
		return
	_gtl_iface = iface
	var buttons = iface.get_node_or_null(TOOLS_BUTTONS_PATH)
	if buttons == null:
		return
	if _affix_panel == null:
		_affix_panel = AffixPanel.new()
	_affix_panel.attach(iface)
	# Keep an existing, still-valid button; rebuild everything after a map change.
	if _gtl_button != null and is_instance_valid(_gtl_button) and _gtl_button.get_parent() == buttons:
		_ensure_gtl_panel(iface)
		return
	if buttons.get_node_or_null(GTL_BUTTON_NAME) != null:
		_gtl_button = buttons.get_node_or_null(GTL_BUTTON_NAME)
		_ensure_gtl_panel(iface)
		return
	var rows_before := _count_grid_rows(buttons)
	var btn := Button.new()
	btn.name = GTL_BUTTON_NAME
	btn.text = GTL_BUTTON_NAME
	btn.toggle_mode = true
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var ref_button = buttons.get_node_or_null("Events")
	if ref_button is BaseButton:
		btn.custom_minimum_size = ref_button.custom_minimum_size
		btn.focus_mode = ref_button.focus_mode
		for state in BUTTON_STATES:
			if ref_button.has_theme_stylebox(state):
				btn.add_theme_stylebox_override(state, ref_button.get_theme_stylebox(state))
		# Share vanilla's group: one active tool at a time.
		if ref_button.button_group != null:
			btn.button_group = ref_button.button_group
	buttons.add_child(btn)
	_gtl_button = btn
	btn.pressed.connect(_on_gtl_pressed)
	_make_room_tools_buttons(iface, buttons, rows_before)
	_ensure_gtl_panel(iface)

# Builds (or rebuilds) our panel hidden; shown only by `_on_gtl_pressed`.
func _ensure_gtl_panel(iface) -> void:
	if iface == null or not (iface is Node):
		return
	if _affix_panel == null:
		_affix_panel = AffixPanel.new()
	_affix_panel.attach(iface)
	# Start with no groups; content is rebuilt from equipment on open.
	var panel: Control = _affix_panel.content_build_from_groups([])
	if _replace_gtl_panel(iface, panel):
		panel.hide()

func _copy_panel_geometry(iface, panel: Control) -> void:
	var template = iface.get_node_or_null(TOOLS_PATH + "/" + TOOLS_TEMPLATE_PAGE)
	if template == null or not (template is Control):
		return
	for prop in PANEL_GEOMETRY:
		panel.set(prop, template.get(prop))
	panel.custom_minimum_size = template.custom_minimum_size

func _on_gtl_pressed() -> void:
	var iface = _iface_node()
	if iface == null:
		return
	_gtl_opening = true
	if iface.has_method("HideAllTools"):
		iface.HideAllTools()
	_gtl_opening = false
	if _affix_panel == null:
		_affix_panel = AffixPanel.new()
	_affix_panel.attach(iface)
	_rebuild_gtl_content(iface)
	_affix_panel.show()
	if _gtl_button != null and is_instance_valid(_gtl_button):
		_gtl_button.set_pressed_no_signal(true)
	if iface.has_method("PlayClick"):
		iface.PlayClick()

func _rebuild_gtl_content(iface) -> void:
	var equipment = iface.get("equipment") if iface.has_method("get") else null
	var totals := StatsAppl.totals_from_equipment(equipment)
	var groups: Array = Stats.effect_groups(totals)
	# Rebuild panel content from current equipment; keep panel position.
	var panel: Control = _affix_panel.content_build_from_groups(groups, totals, iface)
	_replace_gtl_panel(iface, panel)

# Swap in a fresh panel root under `Tools`, replacing any previous one. Removes
# the old child before adding so no duplicate name / lingering node remains.
func _replace_gtl_panel(iface, panel: Control) -> bool:
	if iface == null or not (iface is Node):
		return false
	var tools = iface.get_node_or_null(TOOLS_PATH)
	if tools == null:
		return false
	_remove_gtl_panel_root()
	_copy_panel_geometry(iface, panel)
	panel.name = "AffixPanel"
	tools.add_child(panel)
	_gtl_panel_root = panel
	return true

func _remove_gtl_panel_root() -> void:
	var old_root = _gtl_panel_root
	_gtl_panel_root = null
	if old_root == null or not is_instance_valid(old_root):
		return
	if old_root.get_parent() != null:
		old_root.get_parent().remove_child(old_root)
	old_root.queue_free()

func _hide_gtl_panel() -> void:
	if _affix_panel != null:
		_affix_panel.hide()
	if _gtl_button != null and is_instance_valid(_gtl_button):
		_gtl_button.set_pressed_no_signal(false)

# One extra button can push the grid to another row; grow the grid with a new
# column if possible, else extend the Tools/Buttons panel downward (JCM pattern).
func _make_room_tools_buttons(iface, buttons, rows_before: int) -> void:
	if buttons == null or not (buttons is GridContainer) or rows_before <= 0:
		return
	var button_count: int = _count_visible_children(buttons)
	var grid: GridContainer = buttons
	while _count_grid_rows(buttons) > rows_before and grid.columns < button_count:
		grid.columns += 1
	var rows_after: int = _count_grid_rows(buttons)
	if rows_after <= rows_before:
		return
	var panel = iface.get_node_or_null(TOOLS_BUTTONS_PANEL_PATH)
	var margin = buttons.get_parent()
	if panel == null or margin == null or not (panel is Control):
		return
	var v_sep: int = buttons.get_theme_constant("v_separation")
	var margin_total: int = margin.get_theme_constant("margin_top") + margin.get_theme_constant("margin_bottom")
	var grid_height: float = panel.offset_bottom - panel.offset_top - margin_total
	var row_height: float = (grid_height - v_sep * (rows_before - 1)) / float(rows_before)
	panel.offset_bottom += (rows_after - rows_before) * (row_height + v_sep)

func _count_visible_children(grid) -> int:
	var visible_count: int = 0
	for child in grid.get_children():
		if child is Control and child.visible:
			visible_count += 1
	return visible_count

func _count_grid_rows(grid) -> int:
	return int(ceil(_count_visible_children(grid) / float(max(grid.columns, 1))))
