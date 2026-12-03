extends SceneTree

const Rules = preload("res://mods/MoreCatFood/MoreCatFoodRules.gd")

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func approx(a: float, b: float) -> bool:
	return is_equal_approx(a, b)

func _init() -> void:
	t_spin_factor()
	t_lift_and_descent()
	t_cat_state()
	t_chaos_and_scale()
	t_beer_path()
	print("")
	if fails == 0:
		print("MoreCatFood rules tests passed")
		quit(0)
	else:
		print("MoreCatFood rules tests failed: ", fails)
		quit(1)

func t_spin_factor() -> void:
	ck(approx(Rules.spin_factor(0.0), 0.0), "spin at 0")
	ck(approx(Rules.spin_factor(0.5), Rules.SPIN_BASE_FACTOR * 0.5), "spin ramps up during lift")
	ck(approx(Rules.spin_factor(10.0), Rules.SPIN_BASE_FACTOR), "spin base before full start")
	ck(approx(Rules.spin_factor(23.0), 1.0), "spin full after 22s")
	ck(approx(Rules.spin_factor(31.0), 0.1), "spin slows down in box")
	ck(approx(Rules.spin_factor(32.5), 0.0), "spin stops while hidden")
	ck(approx(Rules.spin_factor(34.0), 1.5), "spin speeds up after reveal")
	ck(approx(Rules.spin_factor(40.0), Rules.SPIN_FAST_FACTOR), "spin fast before merge")
	ck(approx(Rules.spin_factor(59.0), 0.0), "spin stopped after merge")

func t_lift_and_descent() -> void:
	ck(approx(Rules.lift_at(0.0), 0.0), "lift at 0")
	ck(approx(Rules.lift_at(1.0), Rules.LIFT_HEIGHT), "lift at 1s")
	ck(approx(Rules.lift_at(31.0), Rules.LIFT_HEIGHT * 0.5), "lift descends in box")
	ck(approx(Rules.lift_at(32.5), 0.0), "lift hidden at 32.5")
	ck(approx(Rules.lift_at(40.0), Rules.LIFT_HEIGHT), "lift restored after reveal")
	ck(approx(Rules.descent_factor(59.0), 0.0), "descent not started")
	ck(approx(Rules.descent_factor(60.0), 1.0), "descent complete")
	ck(approx(Rules.descent_factor(59.5), 0.5), "descent midpoint")

func t_cat_state() -> void:
	ck(Rules.cat_state_at(10.0) == -1, "vanilla state before 27s")
	ck(Rules.cat_state_at(27.0) == Rules.STATE_SIT, "sit at 27s")
	ck(Rules.cat_state_at(33.0) == Rules.STATE_IDLE, "idle at 33s")
	ck(Rules.cat_state_at(38.0) == Rules.STATE_SIT, "sit at 38s")
	ck(Rules.state_anim(Rules.STATE_IDLE) == "Cat_Idle", "idle anim name")
	ck(Rules.state_anim(Rules.STATE_SIT) == "Cat_Sit", "sit anim name")

func t_chaos_and_scale() -> void:
	ck(approx(Rules.chaos_amount(32.0), 0.0), "chaos before start")
	ck(approx(Rules.chaos_amount(34.0), 0.5), "chaos ramps at 34s")
	ck(approx(Rules.chaos_amount(36.0), 1.0), "chaos full after ramp")
	ck(approx(Rules.chaos_amount(58.0), 0.0), "chaos ends at merge end")
	var h0 := Rules.cat_height(40.0, 0)
	var h1 := Rules.cat_height(40.0, 1)
	ck(abs(h0 - h1) > 0.0001, "chaos gives different heights per cat")
	ck(Rules.scale_wave(10.0, 0) != Rules.scale_wave(10.0, 1), "scale wave staggers by index")
	ck(approx(Rules.orbit_scale(1.0, 1.0), 1.0), "orbit scale returns to 1 at merge")
	ck(approx(Rules.orbit_scale(1.0, 0.0), Rules.ORBIT_PULSE), "orbit scale pulses at flash")

func t_beer_path() -> void:
	ck(Rules.is_beer_path(Rules.BEER_PATH), "beer path detected")
	ck(not Rules.is_beer_path(Rules.FOOD_PATHS[0]), "meatballs not beer")
