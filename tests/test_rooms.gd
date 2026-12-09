# 部屋の json の検査(§9.4・INV-8)と、記録の再生(data/replays)で 1-1〜1-3 を通しで遊べること。AC-2・AC-4・AC-5・INV-1。
extends "res://tests/suite.gd"

const World := preload("res://core/world.gd")
const RoomStore := preload("res://core/room_store.gd")
const Replay := preload("res://core/replay.gd")
const Grade := preload("res://core/grade.gd")
const B := preload("res://core/balance.gd")
const TestFlight := preload("res://tests/test_flight.gd")


## 記録を流して、{world, events, tries} を返す。失敗したら(画面と同じく)部屋の最初から、記録の続きを流す。
static func play(room_id: String) -> Dictionary:
	var rec := Replay.load_replay(room_id)
	var room: Dictionary = RoomStore.load_room(room_id)["room"]
	var w := World.new(room, int(rec["seed"]))
	var ev: Array = []
	var tries := 1
	for inp: Dictionary in Replay.expand(rec["inputs"]):
		if w.state() == "failed":
			w = World.new(room, int(rec["seed"]))
			tries += 1
		w.step(inp)
		ev.append_array(w.events())
	return {"world": w, "events": ev, "tries": tries}


## 記録を流して、tick ごとの {ms, events} の列を返す(1 tick = 1000/120 ms とみなす)。
static func play_frames(room_id: String) -> Dictionary:
	var rec := Replay.load_replay(room_id)
	var w := World.new(RoomStore.load_room(room_id)["room"], int(rec["seed"]))
	var frames: Array = []
	for inp: Dictionary in Replay.expand(rec["inputs"]):
		w.step(inp)
		frames.append({"ms": int(w.tick * 1000.0 / 120.0), "events": w.events()})
	return {"world": w, "frames": frames}


func test_rooms_exist_with_replays() -> bool:
	var ids := RoomStore.list_ids()
	for id: String in ["1-1", "1-2", "1-3", "1-4", "1-5", "1-6", "1-7", "1-8", "1-9"]:
		ok(id in ids, "部屋 %s がある" % id)
	for id: String in ids:
		ok(not Replay.load_replay(id).is_empty(), "部屋 %s の通しの記録がある" % id)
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
		"passive": func(r: Dictionary) -> void: r["passive"] = "yes",
		"no_grade": func(r: Dictionary) -> void: r["grade"] = {"par_seconds": 30},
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
	for id: String in RoomStore.list_ids():
		var r := play(id)
		var w: World = r["world"]
		eq(w.state(), "cleared", "%s を記録で通せる" % id)
		var ev: Array = r["events"]
		ok(ev.any(func(e: Dictionary) -> bool: return e["type"] == "door_open"), "%s で扉が開く" % id)
		ok(ev.any(func(e: Dictionary) -> bool: return e["type"] == "room_clear"), "%s で room_clear" % id)
	return true


func test_replays_reach_grade_targets() -> bool:
	# 評価の目標に届く(S が出せない部屋を作らない): 戦闘部屋は記録で s_chain、ボスの部屋は a_chain の連鎖が出る
	for id: String in RoomStore.list_ids():
		var room: Dictionary = RoomStore.load_room(id)["room"]
		if room["kind"] == "puzzle":
			continue
		var best := best_chain_of(play(id)["events"])
		var want := int(room["grade"]["s_chain"]) if room["kind"] == "battle" else int(room["grade"]["a_chain"])
		ok(best >= want, "%s: 記録の最大連鎖 %d が目標 %d 以上" % [id, best, want])
	return true


func test_inv1_every_room_same_snapshot() -> bool:
	# INV-1: 敵が動く部屋(乱数を使う爆発する敵・弾・失敗からのやり直しを含む)でも、同じ記録なら最後の snapshot が同じ
	for id: String in RoomStore.list_ids():
		var a := JSON.stringify((play(id)["world"] as World).snapshot(), "", true, true)
		var b := JSON.stringify((play(id)["world"] as World).snapshot(), "", true, true)
		eq(a, b, "%s の最後の snapshot" % id)
	return true


static func types_of(id: String) -> Array:
	return play(id)["events"].map(func(e: Dictionary) -> String: return e["type"])


static func best_chain_of(ev: Array) -> int:
	var best := 0
	for e: Dictionary in ev:
		if e["type"] == "chain_end":
			best = maxi(best, int(e["count"]))
	return best


## 区域 1 の 1-4〜1-9: 部屋ごとの狙いの連鎖が記録で起きる(依頼者が遊ぶ手順の「見どころ」と同じ流れ)。
func test_area1_rooms_play_as_designed() -> bool:
	var r4 := play("1-4")
	ok("telegraph" in r4["events"].map(func(e: Dictionary) -> String: return e["type"]) and best_chain_of(r4["events"]) >= 4,
		"1-4: 重い敵が構え、溜め 3 で後ろの 3 体まで 4 連鎖")
	var t5 := types_of("1-5")
	ok("block" in t5 and best_chain_of(play("1-5")["events"]) >= 3, "1-5: 上から盾を越えて 3 連鎖、前からの飛び物は跳ね返す")
	var r6 := play("1-6")
	ok(r6["events"].any(func(e: Dictionary) -> bool: return e["type"] == "explode") and best_chain_of(r6["events"]) >= 4, "1-6: 爆発で 4 連鎖")
	var r7 := play("1-7")
	ok(r7["events"].any(func(e: Dictionary) -> bool: return e["type"] == "shot") and best_chain_of(r7["events"]) >= 4, "1-7: 浮遊から撃つ敵まで 4 連鎖")
	var r8 := play("1-8")
	eq(r8["tries"], 2, "1-8: 1 回目は失敗して最初から")
	ok(r8["events"].any(func(e: Dictionary) -> bool: return e["type"] == "room_fail" and e["reason"] == "hits"), "1-8: 回数を使い切って失敗")
	ok(best_chain_of(r8["events"]) >= 6, "1-8: 1 回の殴りで 6 連鎖")
	var r9 := play("1-9")
	var t9: Array = r9["events"].map(func(e: Dictionary) -> String: return e["type"])
	ok(t9.count("boss_hit") >= int(B.BOSS["boss_1"]["hp"]) and "boss_down" in t9 and "spawn" in t9 and "boss_stomp" in t9,
		"1-9: 雑魚が湧き、地響きがあり、飛ばした雑魚でボスを倒す")
	eq(RoomStore.load_room("1-9")["room"]["kind"], "boss", "1-9 はボスの部屋")
	return true


## AC-10: 区域 1〜4 に部屋 8(詰め部屋が 1 つ以上)とボス部屋 1。ボス部屋は区域の番号のボス(boss_<区域>)で、記録で倒せる。
func test_every_area_has_eight_rooms_and_boss() -> bool:
	for area in range(1, 5):
		var kinds := {}
		var ids: Array = RoomStore.list_ids().filter(func(i: String) -> bool: return i.begins_with("%d-" % area))
		for id: String in ids:
			var room: Dictionary = RoomStore.load_room(id)["room"]
			kinds[room["kind"]] = kinds.get(room["kind"], 0) + 1
			if room["kind"] == "boss":
				ok(room["enemies"].any(func(en: Dictionary) -> bool: return en["kind"] == "boss_%d" % area), "%s のボスは boss_%d" % [id, area])
				var t: Array = play(id)["events"].map(func(e: Dictionary) -> String: return e["type"])
				ok(t.count("boss_hit") >= int(B.BOSS["boss_%d" % area]["hp"]) and "boss_down" in t and "spawn" in t,
					"%s: 雑魚が湧き、飛ばした雑魚でボスを倒す" % id)
		eq(kinds.get("boss", 0), 1, "区域 %d のボス部屋" % area)
		eq(kinds.get("battle", 0) + kinds.get("puzzle", 0), 8, "区域 %d の部屋" % area)
		ok(kinds.get("puzzle", 0) >= 1, "区域 %d に詰め部屋がある" % area)
	return true


func test_tutorial_rooms_stay_passive() -> bool:
	# 1-1〜1-3 は教える部屋: 敵は歩かず攻撃しない(1-2 の並びは json のとおり = AC-5)
	for id: String in ["1-1", "1-2", "1-3"]:
		ok(not types_of(id).has("telegraph"), "%s の敵は攻撃しない" % id)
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


func test_grade_table() -> bool:
	# §9.8: S = 最大連鎖 ≥ s_chain かつ被弾 0、A = 最大連鎖 ≥ a_chain、B = 被弾 ≤ 2、それ以外 C。詰め部屋は成功で S
	var room := {"kind": "battle", "grade": {"s_chain": 4, "a_chain": 3}}
	eq(Grade.of(room, 4, 0), "S", "4 連鎖・被弾 0")
	eq(Grade.of(room, 4, 1), "A", "4 連鎖でも被弾 1 なら A")
	eq(Grade.of(room, 3, 5), "A", "3 連鎖")
	eq(Grade.of(room, 2, 2), "B", "被弾 2")
	eq(Grade.of(room, 2, 3), "C", "被弾 3")
	eq(Grade.of({"kind": "puzzle"}, 0, 0), "S", "詰め部屋")
	return true


## 詰め部屋の箱。軽い敵を床に並べる(passive は書かない。詰め部屋は書かなくても攻撃しない = D-10)。
static func puzzle_room(xs: Array, limit: int) -> Dictionary:
	var room := TestFlight.box_room(xs.map(func(x: float) -> Array: return [x, 614]), "light", false)
	room.erase("passive")
	room["kind"] = "puzzle"
	room["hits_limit"] = limit
	room["player_start"] = [400, 640]
	return room


static func run_keys(w: World, keys: String, n: int) -> Array:
	var ev: Array = []
	for i in n:
		w.step(Replay.input_of(keys))
		ev.append_array(w.events())
	return ev


func test_puzzle_success_grade_s() -> bool:
	var w := World.new(puzzle_room([470, 560], 1), 1)
	eq(w.snapshot()["hits_left"], 1, "残り回数が snapshot に出る")
	var ev := run_keys(w, "", 2)
	ev.append_array(run_keys(w, "H", B.CHARGE_TICKS[1] + 1))
	ev.append_array(run_keys(w, "", 1))
	eq(w.snapshot()["hits_left"], 0, "1 回使った")
	ev.append_array(run_keys(w, "", 600))
	ok(ev.any(func(e: Dictionary) -> bool: return e["type"] == "door_open"), "全部倒して扉が開く")
	ev.append_array(run_keys(w, "R", 600))
	eq(w.state(), "cleared", "扉に入る")
	var clear := ev.filter(func(e: Dictionary) -> bool: return e["type"] == "room_clear")
	ok(clear.size() == 1 and clear[0]["grade"] == "S", "詰め部屋の成功は S: %s" % [clear])
	ok(not ev.any(func(e: Dictionary) -> bool: return e["type"] == "telegraph"), "詰め部屋の敵は攻撃しない(D-10)")
	return true


func test_puzzle_fail_after_everything_stops() -> bool:
	# 弱打 1 回(浮くだけ)で使い切る: 浮いている間は待ち、着地して全部止まったら失敗(FR-20・§10)
	var w := World.new(puzzle_room([470, 900], 1), 1)
	var ev := run_keys(w, "", 2)
	ev.append_array(run_keys(w, "H", 2))
	ev.append_array(run_keys(w, "", 1))
	eq(w.enemies[0].state, "float", "浮いている")
	eq(w.state(), "playing", "動いている間は待つ")
	var hits_before := ev.filter(func(e: Dictionary) -> bool: return e["type"] == "hit").size()
	ev.append_array(run_keys(w, "H", 30))  # 使い切った後に殴っても何も起きない
	ev.append_array(run_keys(w, "", 300))
	eq(ev.filter(func(e: Dictionary) -> bool: return e["type"] == "hit").size(), hits_before, "使い切った後は当たらない")
	eq(w.state(), "failed", "止まって敵が残っていたら失敗")
	var fails := ev.filter(func(e: Dictionary) -> bool: return e["type"] == "room_fail")
	ok(fails.size() == 1 and fails[0]["reason"] == "hits", "room_fail(回数)")
	return true


func test_battle_clear_has_grade() -> bool:
	var r := play("1-2")
	var clear: Array = r["events"].filter(func(e: Dictionary) -> bool: return e["type"] == "room_clear")
	ok(clear.size() == 1 and clear[0]["grade"] in ["S", "A", "B", "C"], "room_clear に評価: %s" % [clear])
	ok(clear.size() == 1 and clear[0]["max_chain"] >= 3 and clear[0]["hurt"] == 0 and clear[0]["ticks"] > 0, "最大連鎖・被弾・時間")
	return true


func test_replay_input_letters() -> bool:
	eq(Replay.input_of("RUH"), {"move": 1, "aim": -1, "jump": false, "hit": true, "dodge": false}, "文字から入力")
	eq(Replay.expand([[2, "L"], [1, "JK"]]).size(), 3, "回数ぶん広げる")
	return true
