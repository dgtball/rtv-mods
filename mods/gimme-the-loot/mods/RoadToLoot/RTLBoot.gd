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
const RTLPersist = preload("res://mods/RoadToLoot/RTLPersist.gd")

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
var _persist = null

func _ensure_persist() -> void:
	if _persist == null:
		_persist = RTLPersist.new()
		_persist.setup(self)

func _init() -> void:
	_ensure_persist()

func _ready() -> void:
	set_process(true)
	Log.clear()
	register_mcm()
	_debug.configure(_cfg)
	_display.configure(_cfg)
	_display.set_host(self)
	_ensure_persist()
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
	if _persist != null:
		_persist.tick()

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
		if Store.is_shared_res(itemData):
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
		if Store.is_shared_res(itemData):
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


static func _replace(from_path: String, to_path: String) -> int:
	var g_from := ProjectSettings.globalize_path(from_path)
	var g_to := ProjectSettings.globalize_path(to_path)
	var err := DirAccess.rename_absolute(g_from, g_to)
	if err == OK:
		return OK
	DirAccess.remove_absolute(g_to)
	return DirAccess.rename_absolute(g_from, g_to)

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

# --- RTLPersist delegates ---
func _pending_add_container(slotData) -> void:
	if _persist != null: _persist._pending_add_container(slotData)

func _queue_sidecar_save() -> void:
	if _persist != null: _persist._queue_sidecar_save()

func try_restore_container() -> void:
	if _persist != null: _persist.try_restore_container()

func _sidecar_write() -> void:
	if _persist != null: _persist._sidecar_write()

func _sidecar_read() -> Dictionary:
	return _persist._sidecar_read() if _persist != null else {}

func _sidecar_invalidate() -> void:
	if _persist != null: _persist._sidecar_invalidate()

func _sidecar_upsert_uid(uid: String, file: String, tier: int, affixes: Array) -> void:
	if _persist != null: _persist._sidecar_upsert_uid(uid, file, tier, affixes)

func _restore_nested_plates(slotData, by_uid: Dictionary, claimed_uids: Dictionary = {}) -> int:
	return _persist._restore_nested_plates(slotData, by_uid, claimed_uids) if _persist != null else 0

func _patch_character_save() -> void:
	if _persist != null: _persist._patch_character_save()

func _scan_collect_slots(node: Node, out: Array) -> void:
	if _persist != null: _persist._scan_collect_slots(node, out)

func _scan_collect_nested(slotData, out: Array) -> void:
	if _persist != null: _persist._scan_collect_nested(slotData, out)

func _collect_grid(kind: String, grid, out: Dictionary) -> void:
	if _persist != null: _persist._collect_grid(kind, grid, out)

func _collect_all_under(kind: String, root: Node, out: Dictionary, by_uid_out: Dictionary = {}, for_write: bool = false) -> void:
	if _persist != null: _persist._collect_all_under(kind, root, out, by_uid_out, for_write)

func _is_equipment_slot(slot) -> bool:
	return _persist._is_equipment_slot(slot) if _persist != null else false

func _collect_slots(kind: String, equipment, out: Dictionary) -> void:
	if _persist != null: _persist._collect_slots(kind, equipment, out)

func _apply_grid(kind: String, grid, data: Dictionary) -> void:
	if _persist != null: _persist._apply_grid(kind, grid, data)

func _apply_all_under(kind: String, root: Node, data: Dictionary) -> void:
	if _persist != null: _persist._apply_all_under(kind, root, data)

func _apply_slots(kind: String, equipment, data: Dictionary) -> void:
	if _persist != null: _persist._apply_slots(kind, equipment, data)

func _get_container_grid(iface):
	return _persist._get_container_grid(iface) if _persist != null else null

func _live_grid_slots(grid) -> Array:
	return _persist._live_grid_slots(grid) if _persist != null else []

func _live_equip_slots(root: Node) -> Array:
	return _persist._live_equip_slots(root) if _persist != null else []

func _restore_equipped_nested_plates() -> void:
	if _persist != null: _persist._restore_equipped_nested_plates()

func _sync_all_slotdata(iface) -> void:
	if _persist != null: _persist._sync_all_slotdata(iface)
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