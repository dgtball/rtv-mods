extends SceneTree

const Store = preload("res://mods/DeathStash/DeathStashStore.gd")

var fails := 0

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("ok    ", msg)
	else:
		fails += 1
		print("FAIL  ", msg)

func _init() -> void:
	# keep_last replaces previous stash
	var state = Store.empty_state()
	var a = Store.make_stash("a", "Vostok", {"x": 1.0, "y": 2.0, "z": 3.0}, [{"file": "res://a.tres"}], [], [])
	var b = Store.make_stash("b", "Forest", {"x": 4.0, "y": 5.0, "z": 6.0}, [], [{"file": "res://b.tres"}], [])
	state = Store.add_stash(state, a, "keep_last")
	state = Store.add_stash(state, b, "keep_last")
	ck(state["stashes"].size() == 1, "keep_last leaves one stash")
	ck(str(state["stashes"][0]["id"]) == "b", "keep_last keeps newest stash")

	# keep_all accumulates stashes
	state = Store.empty_state()
	state = Store.add_stash(state, Store.make_stash("a", "Vostok", {"x":0,"y":0,"z":0}, [{"file":"res://a.tres"}], [], []), "keep_all")
	state = Store.add_stash(state, Store.make_stash("b", "Vostok", {"x":1,"y":0,"z":0}, [{"file":"res://b.tres"}], [], []), "keep_all")
	ck(state["stashes"].size() == 2, "keep_all accumulates stashes")

	# stashes_for_map filters
	state = Store.empty_state()
	state = Store.add_stash(state, Store.make_stash("a", "Vostok", {"x":0,"y":0,"z":0}, [{"file":"res://a.tres"}], [], []), "keep_all")
	state = Store.add_stash(state, Store.make_stash("b", "Forest", {"x":0,"y":0,"z":0}, [{"file":"res://b.tres"}], [], []), "keep_all")
	var got = Store.stashes_for_map(state, "Vostok")
	ck(got.size() == 1, "stashes_for_map returns only matching map")
	ck(str(got[0]["id"]) == "a", "stashes_for_map returns correct stash")

	# remove_stash and empty cleanup
	var stash = Store.make_stash("a", "Vostok", {"x":0,"y":0,"z":0}, [], [], [])
	ck(Store.is_empty_stash(stash), "empty stash detected")
	state = Store.empty_state()
	state = Store.add_stash(state, Store.make_stash("a", "Vostok", {"x":0,"y":0,"z":0}, [{"file":"res://a.tres"}], [], []), "keep_all")
	state = Store.remove_stash(state, "a")
	ck(state["stashes"].size() == 0, "remove_stash removes by id")

	# serialize round trip
	state = Store.empty_state()
	stash = Store.make_stash("a", "Vostok", {"x": 1.0, "y": 2.0, "z": 3.0}, [{"file": "res://a.tres", "amount": 2, "condition": 50.0, "grid_position": {"x": 64.0, "y": 128.0}, "grid_rotated": true}], [{"file": "res://e.tres"}], [{"file": "res://f.tres", "storage": []}])
	state = Store.add_stash(state, stash, "keep_all")
	var loaded = Store.parse_state(Store.serialize_state(state))
	ck(int(loaded["version"]) == 1, "round trip preserves version")
	ck(loaded["stashes"].size() == 1, "round trip preserves stash count")
	ck(str(loaded["stashes"][0]["inventory"][0]["file"]) == "res://a.tres", "round trip preserves inventory file")
	ck(int(loaded["stashes"][0]["inventory"][0]["amount"]) == 2, "round trip preserves inventory amount")

	# parse invalid returns empty state
	loaded = Store.parse_state("{not json")
	ck(loaded["stashes"].size() == 0, "invalid json returns empty state")

	print("")
	if fails > 0:
		print("FAILED: %d" % fails)
		quit(1)
	else:
		print("tests passed")
		quit(0)
