extends SceneTree

const AWS = preload("res://mods/AnyWeaponSlots/AnyWeaponSlots.gd")

var fails := 0

class FakeGD:
	extends RefCounted
	var primary := false
	var secondary := false
	var knife := false

class FakeLib:
	extends RefCounted
	var _caller = null
	var hooks := {}
	func hook(name: String, cb: Callable) -> void:
		hooks[name] = cb

class FakeChild:
	extends Node
	var slotData = null

class FakeRM:
	extends Node
	var knifeSlot = null

class FakeChar:
	extends Node
	var rigManager = null

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func gun_item() -> Dictionary:
	return {"type": "Weapon", "weaponType": "Pistol", "size": Vector2(2, 2)}

# Builds a detached AWS node (NOT added to SceneTree, so _process/_ready never run).
# Returns [mod, gd, lib, slot, rm, character]; cleanup via free_env(env).
func make_env(item = null) -> Array:
	var mod = AWS.new()
	var gd := FakeGD.new()
	var lib := FakeLib.new()
	var slot := Node.new()
	if item != null:
		var child := FakeChild.new()
		child.slotData = {"itemData": item}
		slot.add_child(child)
	var rm := FakeRM.new()
	rm.knifeSlot = slot
	var character := FakeChar.new()
	character.rigManager = rm
	mod._lib = lib
	mod._gd = gd
	lib._caller = character
	return [mod, gd, lib, slot, rm, character]

func free_env(env: Array) -> void:
	var mod = env[0]
	var rm = env[4]
	var slot = env[3]
	if is_instance_valid(slot):
		slot.free()
	if is_instance_valid(rm):
		rm.free()
	var ch = env[5]
	if is_instance_valid(ch):
		ch.free()
	if is_instance_valid(mod):
		mod.free()

func _init() -> void:
	t_register_hooks()
	t_stamina_pre_post_pistol()
	t_stamina_real_registered_callables()
	t_no_stamina_alias_cases()
	t_reentrant_and_restore()
	t_mod_txt_declares_hook_and_version()
	print("")
	if fails == 0:
		print("AnyWeaponSlots stamina tests passed")
		quit(0)
	else:
		print("AnyWeaponSlots stamina checks not ok: ", fails)
		quit(1)

func t_register_hooks() -> void:
	var mod = AWS.new()
	var lib := FakeLib.new()
	mod._lib = lib
	mod._register()
	ck(lib.hooks.size() == 7, "seven hooks registered in total")
	var expected := [
		"weaponrig-_ready-pre",
		"rigmanager-updaterig-pre",
		"rigmanager-updaterig-post",
		"loader-loadcharacter-post",
		"item-updatesprite-post",
		"character-stamina-pre",
		"character-stamina-post",
	]
	for key in expected:
		ck(lib.hooks.has(key), "hook registered: " + key)
	ck(lib.hooks.get("character-stamina-pre") is Callable, "stamina pre value is Callable")
	ck(lib.hooks.get("character-stamina-post") is Callable, "stamina post value is Callable")
	mod.free()

func t_stamina_pre_post_pistol() -> void:
	var env := make_env(gun_item())
	var mod = env[0]
	var gd = env[1]
	gd.knife = true
	mod._on_stamina_pre(0.016)
	ck(gd.primary == true, "stamina pre sets primary for knife slot pistol")
	ck(mod._stamina_alias_active == true, "stamina alias flag active")
	mod._on_stamina_post(0.016)
	ck(gd.primary == false, "stamina post restores primary false")
	ck(mod._stamina_alias_active == false, "stamina alias flag cleared")
	mod._on_stamina_pre(0.016)
	ck(gd.primary == true, "second stamina pre sets primary again")
	mod._on_stamina_post(0.016)
	ck(gd.primary == false, "second stamina post restores primary false")
	free_env(env)

func t_stamina_real_registered_callables() -> void:
	var env := make_env(gun_item())
	var mod = env[0]
	var gd = env[1]
	var lib = env[2]
	gd.knife = true
	mod._register()
	var pre_cb: Callable = lib.hooks["character-stamina-pre"]
	var post_cb: Callable = lib.hooks["character-stamina-post"]
	pre_cb.call(0.016)
	ck(gd.primary == true, "registered pre callable runs with single arg")
	post_cb.call(0.016)
	ck(gd.primary == false and not mod._stamina_alias_active, "registered post callable runs with single arg")
	free_env(env)

func _check_no_alias(env: Array, label: String, expect_primary_after: bool, expect_secondary_after: bool) -> void:
	var mod = env[0]
	var gd = env[1]
	mod._on_stamina_pre(0.016)
	ck(not mod._stamina_alias_active and gd.primary == expect_primary_after and gd.secondary == expect_secondary_after, label + ": pre leaves alias inactive")
	mod._on_stamina_post(0.016)
	ck(not mod._stamina_alias_active and gd.primary == expect_primary_after and gd.secondary == expect_secondary_after, label + ": post leaves state unchanged")
	free_env(env)

func t_no_stamina_alias_cases() -> void:
	var env_h := make_env({"type": "Instrument", "file": "Harmonica"})
	env_h[1].knife = true
	_check_no_alias(env_h, "harmonica in knife slot", false, false)

	var env_k := make_env({"type": "Knife"})
	env_k[1].knife = true
	_check_no_alias(env_k, "knife item in knife slot", false, false)

	var env_g := make_env({"type": "Grenade"})
	env_g[1].knife = true
	_check_no_alias(env_g, "grenade in knife slot", false, false)

	var env_undrawn := make_env(gun_item())
	env_undrawn[1].knife = false
	_check_no_alias(env_undrawn, "undrawn pistol in knife slot", false, false)

	var env_p := make_env(gun_item())
	env_p[1].knife = true
	env_p[1].primary = true
	_check_no_alias(env_p, "vanilla primary already true", true, false)

	var env_s := make_env(gun_item())
	env_s[1].knife = true
	env_s[1].secondary = true
	_check_no_alias(env_s, "vanilla secondary already true", false, true)

	var env_empty := make_env(null)
	env_empty[1].knife = true
	_check_no_alias(env_empty, "empty knife slot", false, false)

	var env_nrm := make_env(gun_item())
	env_nrm[1].knife = true
	env_nrm[5].rigManager = null
	_check_no_alias(env_nrm, "missing rigManager", false, false)

	var env_ncaller := make_env(gun_item())
	env_ncaller[1].knife = true
	env_ncaller[2]._caller = null
	_check_no_alias(env_ncaller, "missing caller", false, false)

	var env_noitem := make_env(null)
	var mod_noitem = env_noitem[0]
	env_noitem[1].knife = true
	var bare_child := FakeChild.new()
	env_noitem[3].add_child(bare_child)
	mod_noitem._on_stamina_pre(0.016)
	ck(env_noitem[1].primary == false and not mod_noitem._stamina_alias_active, "child without slotData gives no alias")
	mod_noitem._on_stamina_post(0.016)
	free_env(env_noitem)

func t_reentrant_and_restore() -> void:
	var env := make_env(gun_item())
	var mod = env[0]
	var gd = env[1]
	gd.knife = true
	mod._on_stamina_pre(0.016)
	mod._on_stamina_pre(0.016)
	ck(mod._stamina_primary_prev == false and gd.primary == true and mod._stamina_alias_active, "double pre keeps previous primary value")
	mod._on_stamina_post(0.016)
	ck(gd.primary == false and mod._stamina_alias_active == false, "single post after double pre restores primary")

	gd.primary = true
	mod._on_stamina_post(0.016)
	ck(gd.primary == true, "out-of-band post does not clobber vanilla primary")
	gd.primary = false

	mod._on_stamina_pre(0.016)
	ck(mod._stamina_alias_active and gd.primary == true, "safety restore setup active")
	mod._restore_stamina_alias()
	ck(gd.primary == false and mod._stamina_alias_active == false, "direct safety restore resets primary and flag")
	gd.primary = true
	mod._restore_stamina_alias()
	ck(gd.primary == true, "second safety restore is a no-op")
	free_env(env)

	var bare = AWS.new()
	bare._restore_stamina_alias()
	bare._on_stamina_post(0.016)
	ck(bare._gd == null and not bare._stamina_alias_active, "inactive restore is safe without game data")
	bare.free()

func t_mod_txt_declares_hook_and_version() -> void:
	var repoRoot := ProjectSettings.globalize_path("res://").path_join("../..").simplify_path()
	var modTxtPath := repoRoot.path_join("mods/any-weapon-slots/mod.txt")
	ck(FileAccess.file_exists(modTxtPath), "mod.txt path resolves from project dir")
	var txt := FileAccess.get_file_as_string(modTxtPath)
	ck(txt.contains("version=\"1.1.0\""), "mod.txt version is 1.1.0")
	var hpos := txt.find("[hooks]")
	ck(hpos >= 0, "mod.txt has hooks section")
	var nextSec := txt.find("\n[", hpos + 8)
	var hooks_section := txt.substr(hpos, (nextSec - hpos) if nextSec != -1 else txt.length() - hpos)
	ck(hooks_section.contains("res://Scripts/Character.gd = Stamina"), "mod.txt hooks include Character.gd Stamina")
	ck(hooks_section.count("res://Scripts/Character.gd") == 1, "Character.gd declared once in hooks")
