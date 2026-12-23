extends SceneTree

const Store = preload("res://mods/DeathStash/DeathStashStore.gd")

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _mk_slot() -> SlotData:
	var sd := SlotData.new()
	return sd

func _init() -> void:
	# keep_last replaces previous stash
	var state = Store.empty_state()
	var a = Store.make_stash("a", "Vostok", Vector3(1,2,3), [_mk_slot()], [], [])
	var b = Store.make_stash("b", "Forest", Vector3(4,5,6), [], [_mk_slot()], [])
	state = Store.add_stash(state, a, "keep_last")
	state = Store.add_stash(state, b, "keep_last")
	ck((state.stashes as Array).size() == 1, "keep_last leaves one stash")
	ck(str(state.stashes[0].id) == "b", "keep_last keeps newest stash")

	# keep_all accumulates stashes
	state = Store.empty_state()
	state = Store.add_stash(state, Store.make_stash("a", "Vostok", Vector3.ZERO, [_mk_slot()], [], []), "keep_all")
	state = Store.add_stash(state, Store.make_stash("b", "Vostok", Vector3(1,0,0), [_mk_slot()], [], []), "keep_all")
	ck((state.stashes as Array).size() == 2, "keep_all accumulates stashes")

	# stashes_for_map filters
	state = Store.empty_state()
	state = Store.add_stash(state, Store.make_stash("a", "Vostok", Vector3.ZERO, [_mk_slot()], [], []), "keep_all")
	state = Store.add_stash(state, Store.make_stash("b", "Forest", Vector3.ZERO, [_mk_slot()], [], []), "keep_all")
	var got = Store.stashes_for_map(state, "Vostok")
	ck(got.size() == 1, "stashes_for_map returns only matching map")
	ck(str(got[0].id) == "a", "stashes_for_map returns correct stash")

	# remove_stash and empty cleanup
	var stash = Store.make_stash("a", "Vostok", Vector3.ZERO, [], [], [])
	ck(Store.is_empty_stash(stash), "empty stash detected")
	state = Store.empty_state()
	state = Store.add_stash(state, Store.make_stash("a", "Vostok", Vector3.ZERO, [_mk_slot()], [], []), "keep_all")
	state = Store.remove_stash(state, "a")
	ck((state.stashes as Array).size() == 0, "remove_stash removes by id")

	# upsert_stash replaces by id
	state = Store.empty_state()
	state = Store.add_stash(state, Store.make_stash("a", "Vostok", Vector3.ZERO, [_mk_slot()], [], []), "keep_all")
	var updated = Store.make_stash("a", "Vostok", Vector3(9,9,9), [], [_mk_slot()], [])
	state = Store.upsert_stash(state, updated)
	ck((state.stashes as Array).size() == 1, "upsert replaces existing stash")
	var found = Store.find_stash(state, "a")
	ck(found != null and (found.equipment as Array).size() == 1, "upsert keeps updated data")
	ck(found != null and found.position == Vector3(9,9,9), "upsert updates position")

	# missing stash
	ck(Store.find_stash(state, "missing") == null, "find_stash returns null for missing id")

	print("")
	if fails > 0:
		print("FAILED: %d" % fails)
		quit(1)
	else:
		print("tests passed")
		quit(0)
