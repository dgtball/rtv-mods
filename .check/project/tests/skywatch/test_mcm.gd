extends SceneTree

const SW = preload("res://mods/SkyWatch/SkyWatch.gd")

var fails := 0


func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)


func _init() -> void:
	t_mcm_val()
	t_mcm_defaults()
	print("")
	if fails == 0:
		print("SkyWatch mcm tests passed")
		quit(0)
	else:
		print("SkyWatch mcm tests failed: ", fails)
		quit(1)


func t_mcm_val() -> void:
	var cfg := ConfigFile.new()
	ck(SW.mcm_val(cfg, "Bool", "enabled", true) == true, "missing key -> fallback")
	cfg.set_value("Bool", "enabled", {"value": false, "default": true})
	ck(SW.mcm_val(cfg, "Bool", "enabled", true) == false, "value from dict")
	cfg.set_value("Int", "pos_x", 55)
	ck(SW.mcm_val(cfg, "Int", "pos_x", 25) == 55, "plain value")


func t_mcm_defaults() -> void:
	var sw = SW.new()
	sw.mcm_apply(ConfigFile.new())      # пустой конфиг, файла user:// нет
	ck(sw._enabled == true, "enabled by default (Review Focus 5)")
	ck(sw._pos_x == 25, "default x 25")
	ck(sw._pos_y == -1, "default y auto")
	ck(sw._font_size == -1, "default font size follows FPS")
