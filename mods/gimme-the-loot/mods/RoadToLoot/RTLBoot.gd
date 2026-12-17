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
const RTLPersist = preload("res://mods/RoadToLoot/RTLPersist.gd")
const AffixPanel = preload("res://mods/RoadToLoot/RTLAffixPanel.gd")
const RTLGTLTool = preload("res://mods/RoadToLoot/RTLGTLTool.gd")
const RTLWorldCarry = preload("res://mods/RoadToLoot/RTLWorldCarry.gd")

const MCM_HELPERS := "res://ModConfigurationMenu/Scripts/Doink Oink/MCM_Helpers.tres"


var _lib = null
var _cfg = ConfigRec.new()
var _debug = DebugMod.new()
var _display = Display.new()
var _stats = null


var _persist = null
var _gtl_tool = null
var _world_carry = null

func _ensure_persist() -> void:
	if _persist == null:
		_persist = RTLPersist.new()
		_persist.setup(self)

func _ensure_gtl_tool() -> void:
	if _gtl_tool == null:
		_gtl_tool = RTLGTLTool.new()
		_gtl_tool.setup(self)

func _ensure_world_carry() -> void:
	if _world_carry == null:
		_world_carry = RTLWorldCarry.new()
		_world_carry.setup(self)

func _init() -> void:
	_ensure_persist()
	_ensure_gtl_tool()
	_ensure_world_carry()

func _ready() -> void:
	set_process(true)
	Log.clear()
	register_mcm()
	_debug.configure(_cfg)
	_display.configure(_cfg)
	_display.set_host(self)
	_ensure_persist()
	_ensure_gtl_tool()
	_ensure_world_carry()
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
		_lib.hook("item-initialize-pre", Callable(self, "on_item_initialize_pre"), 100)
		_lib.hook("item-initialize-post", Callable(self, "on_item_initialize"), 100)
		_lib.hook("loader-savecharacter-post", Callable(self, "on_save_character"), 100)
		_lib.hook("loader-loadcharacter-post", Callable(self, "on_load_character"), 100)
		_lib.hook("loader-newgame-post", Callable(self, "on_new_game"), 100)
		_lib.hook("interface-drop-pre", Callable(self, "on_drop_pre"), 100)
		_lib.hook("interface-drop-post", Callable(self, "on_drop_post"), 100)
		_lib.hook("loader-loadshelter-pre", Callable(self, "on_shelter_pre"), 100)
		_lib.hook("loader-loadshelter-post", Callable(self, "on_shelter_loaded"), 100)
		_lib.hook("interface-open-pre", Callable(self, "on_interface_open_pre"), 100)
		_lib.hook("interface-open-post", Callable(self, "on_interface_open_post"), 100)
		_lib.hook("interface-hidealltools-post", Callable(self, "on_hide_all_tools_post"), 100)
		_lib.hook("interface-updatestats-post", Callable(self, "on_interface_updatestats_post"), 100)
		_display.attach(get_tree())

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

func _log_slot_data(label: String, sd) -> void:
	if sd == null:
		Log.warn(label + " slotData=<null>")
		return
	if not (sd is Object):
		Log.warn(label + " slotData=" + str(sd))
		return
	var cls := str(sd.get_class()) if sd.has_method("get_class") else "?"
	var script_path := ""
	var scr = sd.get_script() if sd.has_method("get_script") else null
	if scr != null and scr is Object and scr.has_method("get_path"):
		script_path = str(scr.get_path())
	var d = sd.get("itemData") if ("itemData" in sd) else null
	var dcls := "no-prop"
	var dscript := ""
	var dfile := "<none>"
	var dtype := "<none>"
	var dsub := "<none>"
	var dres := ""
	if "itemData" in sd:
		if d == null:
			dcls = "null"
		elif d is Object:
			dcls = str(d.get_class()) if d.has_method("get_class") else "Object"
			var ds = d.get_script() if d.has_method("get_script") else null
			if ds != null and ds is Object and ds.has_method("get_path"):
				dscript = str(ds.get_path())
			if "resource_path" in d:
				dres = str(d.get("resource_path"))
			if "file" in d:
				dfile = str(d.get("file"))
			else:
				dfile = "<missing-file-prop>"
			if "type" in d:
				dtype = str(d.get("type"))
			if "subtype" in d:
				dsub = str(d.get("subtype"))
		else:
			dcls = str(typeof(d))
			dfile = str(d)
	var extra := ""
	if "slot" in sd:
		extra += " slot=" + str(sd.get("slot"))
	if "gridPosition" in sd:
		extra += " grid=" + str(sd.get("gridPosition"))
	if "gridRotated" in sd:
		extra += " rot=" + str(sd.get("gridRotated"))
	if "amount" in sd:
		extra += " amount=" + str(sd.get("amount"))
	if "condition" in sd:
		extra += " condition=" + str(sd.get("condition"))
	if "nested" in sd:
		var nested = sd.get("nested")
		if nested is Array:
			extra += " nested=" + str(nested.size())
	if "storage" in sd:
		var storage = sd.get("storage")
		if storage is Array:
			extra += " storage=" + str(storage.size())
	Log.warn(label + " slot cls=" + cls + " script=" + script_path + " id=" + str(sd.get_instance_id()) + extra + " | itemData cls=" + dcls + " script=" + dscript + " res=" + dres + " file=[" + dfile + "] type=" + dtype + " subtype=" + dsub)

func _log_bad_item_init(where: String, item, data) -> void:
	if item == null:
		Log.warn(where + " item=<null>")
		return
	var iname := "<no-name>"
	if item is Object and "name" in item:
		iname = str(item.name)
	var ipath := ""
	if item is Object and item is Node and is_instance_valid(item):
		ipath = str((item as Node).get_path())
	Log.warn(where + " item_name=[" + iname + "] item_id=" + str(item.get_instance_id()) + " item_cls=" + (str(item.get_class()) if item.has_method("get_class") else "?") + " path=" + ipath)
	if item is Object and item is Node:
		_log_bad_item_context(item as Node)
	if item is Object and "slotData" in item:
		_log_slot_data(where + " item.slotData:", item.slotData)
	_log_slot_data(where + " data:", data)

func _log_bad_item_context(item: Node) -> void:
	var p = item.get_parent()
	var hops := 0
	while p != null and hops < 6:
		var info := "init-pre ctx depth=" + str(hops) + " name=[" + str(p.name) + "] cls=" + (str(p.get_class()) if p.has_method("get_class") else "?")
		if "slotData" in p:
			var psd = p.get("slotData")
			if psd is Object and "itemData" in psd:
				var pd = psd.get("itemData")
				var pf := "<null>"
				var pdc := "null"
				if pd is Object:
					pdc = str(pd.get_class()) if pd.has_method("get_class") else "Object"
					if "file" in pd:
						pf = str(pd.get("file"))
				info += " hasSlotData itemData=" + pdc + " file=[" + pf + "]"
			else:
				info += " hasSlotData slotData=" + str(psd)
		if "storage" in p:
			var st = p.get("storage")
			if st is Array:
				info += " storage=" + str(st.size())
		Log.warn(info)
		p = p.get_parent()
		hops += 1

func on_item_initialize_pre(_source, data) -> void:
	if _lib == null or not ("_caller" in _lib):
		return
	var item = _lib._caller
	var sd = item.slotData if (item != null and ("slotData" in item)) else null
	var d = sd.get("itemData") if (sd != null and sd is Object and ("itemData" in sd)) else null
	var bad := false
	if d == null:
		bad = true
	elif d is Object and ("file" in d):
		bad = str(d.get("file")).strip_edges() == ""
	elif d is Object:
		bad = true
	if bad:
		_log_bad_item_init("init-pre bad itemData", item, data)
		# Last line of defence: try to repair the incoming slot in place. Vanilla
		# Initialize() calls slotData.Update(data) again, so the data object must
		# be fixed (not just the item's copy) to avoid the set_name() crash.
		if data != null and data is Object and ("itemData" in data):
			if Store.repair_item_data(data, "item.initialize"):
				Log.warn("init-pre: repaired broken data before Initialize")

func on_item_initialize(_source, data) -> void:
	if _lib == null or not ("_caller" in _lib):
		return
	var item = _lib._caller
	if item == null or not ("slotData" in item) or item.slotData == null:
		return
	var sd = item.slotData
	var d = sd.get("itemData") if ("itemData" in sd) else null
	if d == null or (d is Object and ("file" in d) and str(d.get("file")).strip_edges() == ""):
		_log_bad_item_init("init-post bad itemData", item, data)
	Store.sync(sd)
	# On load vanilla hands Initialize() the saved SlotData, which carries the
	# roll in its metadata (see _patch_character_save). adopt() moves it onto the
	# live copy that Update() just rebuilt.
	if not Store.adopt(sd, data):
		return
	Store.sync(sd)
	if _persist != null: _persist._pending_add_container(sd)
	_display.paint(item)

func _input(event: InputEvent) -> void:
	if _debug.matches_reroll(event):
		if _display.reroll_hovered(get_tree()):
			Log.line("rerolled hovered item")

func reroll_item(item) -> bool:
	if item == null or item.slotData == null:
		return false
	if item.slotData.itemData == null or not Category.rollable(item.slotData.itemData):
		return false
	var ctx := {"rarity_roll": 100}
	if _debug.force_tier() == 0:
		ctx["rarity_roll"] = randi_range(1, 100)
	var r: Dictionary = roll_for(item.slotData.itemData, ctx, RandomNumberGenerator.new(), _slot_condition(item.slotData))
	if r["tier"] <= 0:
		r = {"tier": Roll.pick_tier(Roll.tier_weights(ctx, _cfg.freq_mult, 1), randf()),
			 "affixes": Roll.build_affixes(Category.of_item(item.slotData.itemData), 1, item.slotData.itemData, blocked_stats(), RandomNumberGenerator.new(), _slot_condition(item.slotData))}
	Store.stamp(item.slotData, r["tier"], r["affixes"])
	RTLSidecar.ensure_uid(item.slotData)
	_roll_nested_plates_runtime(item.slotData, ctx, true)
	if _persist != null: _persist._pending_add_container(item.slotData)
	_display.paint(item)
	_display.invalidate_tooltip()
	return true

func tag_created_loot(item) -> void:
	var slotData = _created_slot()
	if slotData == null or slotData.itemData == null:
		return
	_roll_into(slotData, {"item": item, "rarity_roll": _caller_rarity_roll()})
	if _persist != null: _persist._pending_add_container(slotData)
	if _persist != null: _persist._queue_sidecar_save()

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
	if _persist != null: _persist._pending_add_container(slotData)
	if _persist != null: _persist._queue_sidecar_save()

func on_world_loot_spawned() -> void:
	# LootSimulation.SpawnItems() is void and takes no arguments: this callback
	# must match, or Callable.callv silently skips it.
	if _lib == null:
		return
	var caller = _lib._caller if "_caller" in _lib else null
	if caller == null or not caller.has_method("get_children"):
		return
	var ctx := {"rarity_roll": _caller_rarity_roll()}
	for c in caller.get_children():
		if not is_instance_valid(c) or not ("slotData" in c):
			continue
		var sd = c.slotData
		if sd == null or not ("itemData" in sd) or sd.itemData == null:
			continue
		if Store.is_stamped(sd):
			continue
		# Detach from the scene's shared SlotData before stamping: vanilla/scene
		# resources may be reused across instances, so mutating in place would leak
		# affixes into later spawns of the same pickup.
		var fresh := SlotData.new()
		_copy_slot_fields(sd, fresh)
		if fresh.itemData == null:
			# Broken slotData without itemData: never stamp/replace with an empty shell.
			continue
		_roll_into(fresh, ctx, false)
		c.slotData = fresh
		if _world_carry != null:
			_world_carry._scrub_template_rtl(sd)

# Interface.Drop() adds the ground pickup to Map first and only then calls
# slotData.Update(), which copies vanilla fields and drops the roll. The pre hook
# remembers the source slot and the map's current children; the post hook finds
# the pickups Drop just added (id diff, so nodes that were already on the ground
# are out of scope) and copies the roll onto each of them.
func on_drop_pre(target) -> void:
	if _world_carry != null: _world_carry.on_drop_pre(target)

func on_drop_post(_target) -> void:
	if _world_carry != null: _world_carry.on_drop_post(_target)

# LoadShelter() is a coroutine: the post hook runs after vanilla finished, so the
# pickups exist. It only receives the shelter's name, so the saved records are
# read back from the same file. SaveShelter() stores the live SlotData and
# ResourceSaver writes metadata, so the roll is in the .tres already -- only the
# new pickup's Update() copy is missing it.
func on_shelter_pre(_shelter_name) -> void:
	if _world_carry != null: _world_carry.on_shelter_pre(_shelter_name)

func on_shelter_loaded(shelter_name) -> void:
	if _world_carry != null: _world_carry.on_shelter_loaded(shelter_name)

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
	var used_src: Dictionary = {}
	for node in nodes:
		if node == null or not ("slotData" in node) or node.slotData == null:
			continue
		var src = node.slotData
		if src == null:
			continue
		Store.sanitize_slot(src)
		var t: int = Store.tier(src)
		if t <= 0:
			continue
		var sid := int(src.get_instance_id())
		# Find matching storage slot by identity, then by uid. Never copy by index:
		# grid order is not guaranteed to match container.storage.
		var dst = null
		for s in stored:
			if s != null and s is Object and int(s.get_instance_id()) == sid:
				dst = s
				break
		if dst != null:
			# Same object as storage entry; nothing to copy.
			continue
		var uid := RTLSidecar.get_uid(src)
		if uid != "":
			for s in stored:
				if s != null and s is Object and RTLSidecar.get_uid(s) == uid:
					dst = s
					break
		if dst == null:
			continue
		if used_src.has(sid):
			continue
		used_src[sid] = true
		Store.sanitize_slot(dst)
		if Store.is_non_rollable(dst):
			continue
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
	if _persist != null:
		_persist.tick()

func _roll_into(slotData, ctx: Dictionary, persist: bool = true) -> void:
	if slotData == null or not ("itemData" in slotData) or slotData.itemData == null:
		return
	if Store._item_data(slotData) == null:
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
		_dbg("world roll " + str(slotData.itemData.name) + " tier=" + str(r["tier"]) + " affixes=" + str(r["affixes"]))
		return
	var uid := RTLSidecar.get_uid(slotData)
	if uid == "":
		uid = RTLSidecar.ensure_uid(slotData)
	_dbg("roll " + str(slotData.itemData.name) + " by_uid=" + uid + " tier=" + str(r["tier"]) + " affixes=" + str(r["affixes"]))
	if _persist != null: _persist._sidecar_upsert_uid(uid, str(slotData.itemData.file), int(r["tier"]), r["affixes"])
	if _persist != null: _persist._queue_sidecar_save()


# «прочности нет» (шлем и разгрузка всегда спавнятся со 100%, но поле у них есть).
func _slot_condition(slotData) -> float:
	if slotData == null or not ("condition" in slotData):
		return -1.0
	var raw = slotData.get("condition")
	if raw == null:
		return -1.0
	return float(raw)

static func _copy_slot_fields(src, dst) -> void:
	if src == null or dst == null:
		return
	var src_item = src.get("itemData") if (src is Object and ("itemData" in src)) else null
	if src_item == null:
		return
	# Never copy a SlotData into another slot's itemData. Vanilla Item.Initialize
	# reads `.file` from it immediately and dies with an empty node name.
	if not Store.has_usable_item_data(src):
		var uid: String = RTLSidecar.get_uid(src)
		Log.warn("_copy_slot_fields: broken src uid=" + uid + "; attempting repair")
		if not Store.repair_item_data(src):
			Log.warn("_copy_slot_fields: repair failed uid=" + uid)
			return
		src_item = src.get("itemData")
	if src_item == null:
		return
	dst.itemData = src_item
	if "nested" in src and src.nested is Array:
		dst.nested = src.nested.duplicate()
	if "storage" in src and src.storage is Array:
		dst.storage = src.storage.duplicate()
	for f in ["condition", "amount", "position", "mode", "zoom", "chamber", "casing", "state"]:
		if f in src:
			dst.set(f, src.get(f))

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

static func _roll_plate(itemData, ctx: Dictionary, freq_mult: float, force_tier: int, blocked: Array, rng: RandomNumberGenerator) -> Dictionary:
	if itemData == null or not Category.is_armor_plate(itemData):
		return {"tier": 0, "affixes": []}
	var cat: String = Category.of_item(itemData)
	var rarity_roll: int = int(ctx.get("rarity_roll", 100))
	var ctx_dict := {"rarity_roll": rarity_roll, "corpse": bool(ctx.get("corpse", false)), "joker": bool(ctx.get("joker", false))}
	var weights: Array = Roll.tier_weights(ctx_dict, freq_mult, force_tier)
	var tier: int = Roll.pick_tier(weights, rng.randf())
	var affixes: Array = Roll.build_affixes(cat, tier, itemData, blocked, rng, -1.0)
	return {"tier": tier, "affixes": affixes}

func roll_for_plate(itemData, ctx: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return _roll_plate(itemData, ctx, _cfg.freq_mult, _debug.force_tier(), blocked_stats(), rng)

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
		if Store.is_shared_res(itemData):
			var dup = itemData.duplicate(true)
			if dup != itemData:
				nested[i] = dup
				itemData = dup
		if Store.is_stamped(itemData):
			continue
		var r: Dictionary = _roll_plate(itemData, ctx, freq_mult, force_tier, blocked, rng)
		Store.stamp(itemData, int(r.get("tier", 0)), r.get("affixes", []))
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
		if Store.is_shared_res(itemData):
			var dup = itemData.duplicate(true)
			if dup != itemData:
				nested[i] = dup
				itemData = dup
		if Store.is_stamped(itemData):
			if persist:
				var uid0 := RTLSidecar.ensure_uid(itemData)
				if uid0 != "":
					if _persist != null: _persist._sidecar_upsert_uid(uid0, RTLSidecar._item_file(itemData), Store.tier(itemData), Store.affixes(itemData))
			continue
		var r: Dictionary = roll_for_plate(itemData, ctx)
		Store.stamp(itemData, int(r.get("tier", 0)), r.get("affixes", []))
		var uid := RTLSidecar.ensure_uid(itemData)
		if persist and uid != "":
			if _persist != null: _persist._sidecar_upsert_uid(uid, RTLSidecar._item_file(itemData), int(r.get("tier", 0)), r.get("affixes", []))

# Статы, чей replace-хук занят другим модом: ролл такого стата был бы пустышкой.
func blocked_stats() -> Array:
	if _stats == null:
		return []
	return _stats.blocked_stats()

func _dbg(msg: String) -> void:
	if _debug.should_log():
		Log.line(msg)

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
func on_save_character() -> void:
	if _persist != null:
		_persist.on_save_character()

# SaveCharacter() builds a fresh SlotData per item with Update(), and Update()
# copies vanilla fields only -- the roll's metadata never makes it in. The save
# has already hit the disk by the time this runs, so reload it, put the rolls
# back on the saved copies in vanilla's own order, and write it again.
func on_load_character() -> void:
	if _persist != null:
		_persist.on_load_character()

func on_new_game(_difficulty, _season) -> void:
	if _persist != null:
		_persist.on_new_game(_difficulty, _season)


func on_interface_open_pre() -> void:
	# Interface.Open() -> FillContainerGrid() -> LoadGridItem()/Create() ->
	# Item.Initialize() dereferences `slotData.itemData.file` immediately. A
	# broken slot (null itemData, or SlotData nested as itemData) crashes in
	# set_name() before any post-hook can run. Repair/remove such entries before
	# the vanilla open builds the grid, regardless of where they came from.
	var iface := _iface()
	if iface == null or not ("container" in iface):
		return
	var container = iface.get("container")
	if container == null or not (container is Object):
		return
	var storaged := bool(container.get("storaged")) if ("storaged" in container) else false
	if "storage" in container and container.storage is Array:
		var n := Store.repair_slot_array(container.storage, "interface.container.storage")
		if n > 0:
			Log.warn("interface-open-pre: repaired " + str(n) + " broken container slot(s)")
	if not storaged and "loot" in container and container.loot is Array:
		var n := Store.repair_slot_array(container.loot, "interface.container.loot")
		if n > 0:
			Log.warn("interface-open-pre: repaired " + str(n) + " broken container loot slot(s)")

func on_interface_open_post() -> void:
	if _gtl_tool != null: _gtl_tool.on_interface_open_post()

func on_hide_all_tools_post() -> void:
	if _gtl_tool != null: _gtl_tool.on_hide_all_tools_post()

func on_interface_updatestats_post(_update_labels = null) -> void:
	var iface = _iface()
	if iface != null:
		if _persist != null: _persist._sync_all_slotdata(iface)
	if _persist != null: _persist._restore_equipped_nested_plates()
	if _gtl_tool != null: _gtl_tool.on_interface_updatestats_post()

func _iface_node():
	var iface = _iface()
	if iface != null:
		return iface
	return _gtl_tool.iface_fallback() if _gtl_tool != null else null

