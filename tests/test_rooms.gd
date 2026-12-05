# 部屋の json の検査(§9.4・INV-8)と、記録の再生(data/replays)で 1-1〜1-3 を通しで遊べること。AC-2・AC-4・AC-5・INV-1。
extends "res://tests/suite.gd"

const World := preload("res://core/world.gd")
const RoomStore := preload("res://core/room_store.gd")
const Replay := preload("res://core/replay.gd")


## 記録を流して、{world, events} を返す。
static func play(room_id: String) -> Dictionary:
	var rec := Replay.load_replay(room_id)
	var w := World.new(RoomStore.load_room(room_id)["room"], int(rec["seed"]))
	var ev: Array = []
	for inp: Dictionary in Replay.expand(rec["inputs"]):
		w.step(inp)
		ev.append_array(w.events())
	return {"world": w, "events": ev}


## 記録を流して、tick ごとの {ms, events} の列を返す(1 tick = 1000/120 ms とみなす)。
static func play_frames(room_id: String) -> Dictionary:
	var rec := Replay.load_replay(room_id)
	var w := World.new(RoomStore.load_room(room_id)["room"], int(rec["seed"]))
	var frames: Array = []
	for inp: Dictionary in Replay.expand(rec["inputs"]):
		w.step(inp)
		frames.append({"ms": int(w.tick * 1000.0 / 120.0), "events": w.events()})
	return {"world": w, "frames": frames}


func test_phase1_rooms_exist() -> bool:
	var ids := RoomStore.list_ids()
	for id: String in ["1-1", "1-2", "1-3"]:
		ok(id in ids, "部屋 %s がある" % id)
	return true


func test_all_rooms_valid() -> bool:
	var seen := {}
	for id: String in RoomStore.list_ids():
		var r := RoomStore.load_room(id)
		eq(r["errors"], [], "%s の検査(AC-2)" % id)
		eq(RoomStore.validate(r["room"], seen), [], "%s の id の重複" % id)
	return true


func test_validate_rejects_bad_rooms() -> bool:
	var good: Dictionary = RoomStore.load_room("1-1")["room"]
	var cases := {
		"version": func(r: Dictionary) -> void: r["version"] = 2,
		"kind": func(r: Dictionary) -> void: r["kind"] = "boss_rush",
		"puzzle": func(r: Dictionary) -> void: r["kind"] = "puzzle",
		"enemy_kind": func(r: Dictionary) -> void: r["enemies"][0]["kind"] = "dragon",
		"enemy_in_wall": func(r: Dictionary) -> void: r["enemies"][0]["pos"] = [640, 680],
		"player_in_wall": func(r: Dictionary) -> void: r["player_start"] = [16, 640],
		"door_in_air": func(r: Dictionary) -> void: r["door"] = [1180, 300],
		"too_many": func(r: Dictionary) -> void: r["enemies"].append_array(range(20).map(func(i: int) -> Dictionary: return {"kind": "light", "pos": [100 + i * 50, 300], "facing": -1})),
		"no_solids": func(r: Dictionary) -> void: r.erase("solids"),
		"bad_pos": func(r: Dictionary) -> void: r["player_start"] = "here",
	}
	for name: String in cases:
		var r: Dictionary = good.duplicate(true)
		cases[name].call(r)
		ok(not RoomStore.validate(r).is_empty(), "検査が %s を通した" % name)
	var dup := {}
	RoomStore.validate(good, dup)
	ok(not RoomStore.validate(good, dup).is_empty(), "id の重複を通した")
	eq(RoomStore.load_room("7-7")["errors"].size(), 1, "無い部屋は読めないと返す(落ちない)")
	return true


func test_replays_clear_rooms() -> bool:
	for id: String in ["1-1", "1-2", "1-3"]:
		var r := play(id)
		var w: World = r["world"]
		eq(w.state(), "cleared", "%s を記録で通せる" % id)
		var ev: Array = r["events"]
		ok(ev.any(func(e: Dictionary) -> bool: return e["type"] == "door_open"), "%s で扉が開く" % id)
		ok(ev.any(func(e: Dictionary) -> bool: return e["type"] == "room_clear"), "%s で room_clear" % id)
	return true


func test_ac4_same_replay_same_snapshot() -> bool:
	# AC-4・INV-1: 1-2 で同じ記録を 2 回流すと、最後の snapshot が同じ(json にして比べる)
	var a: World = play("1-2")["world"]
	var b: World = play("1-2")["world"]
	var ja := JSON.stringify(a.snapshot(), "", true, true)
	var jb := JSON.stringify(b.snapshot(), "", true, true)
	eq(ja, jb, "最後の snapshot")
	ok(ja.length() > 200, "snapshot が空でない")
	return true


func test_ac5_one_charge_chains_three() -> bool:
	# AC-5: 1-2 に前向きの溜め 1 を 1 回入れる記録(最初の殴り)で、連鎖数が 3 以上
	var ev: Array = play("1-2")["events"]
	var first_hit := -1
	var first_end := -1
	for i in ev.size():
		if ev[i]["type"] == "hit" and first_hit < 0:
			first_hit = i
		if ev[i]["type"] == "chain_end" and first_end < 0:
			first_end = i
	ok(first_hit >= 0 and first_end > first_hit, "殴って連鎖が終わる")
	if first_end > first_hit:
		eq(ev[first_hit]["level"], 1, "溜め 1")
		var hits_before := ev.slice(0, first_end).filter(func(e: Dictionary) -> bool: return e["type"] == "hit").size()
		eq(hits_before, 1, "連鎖の終わりまでに殴ったのは 1 回")
		ok(int(ev[first_end]["count"]) >= 3, "連鎖数 %d が 3 以上" % int(ev[first_end]["count"]))
	return true


func test_replay_input_letters() -> bool:
	eq(Replay.input_of("RUH"), {"move": 1, "aim": -1, "jump": false, "hit": true, "dodge": false}, "文字から入力")
	eq(Replay.expand([[2, "L"], [1, "JK"]]).size(), 3, "回数ぶん広げる")
	return true
