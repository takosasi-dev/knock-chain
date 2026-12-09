# 区域 2〜4 のボス(boss_2〜boss_4。Phase 4)のテスト: どのボスの攻撃も予兆が TELEGRAPH_MIN_TICKS 以上・扇撃ちの弾の数と開き・
# 盾のボスは前からの直撃を受け(削れない)後ろと上からは削れる・向き直りが遅れる・宙のボスは自分の真上へ動き、落ちて地響き → 床で休む → 戻る・
# 床で休んでいる間に当てると削れる・どのボスの部屋でも必ず止まる(INV-4)。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const Flight := preload("res://core/flight.gd")
const Rng := preload("res://core/rng.gd")
const TestFlight := preload("res://tests/test_flight.gd")
const TestEnemies := preload("res://tests/test_enemies.gd")

const HOVER_Y := 300.0  # 宙のボスを置く高さ(中心)


## 床と左右の壁の箱にボス kind 1 体(id 0)と雑魚。宙のボスは HOVER_Y、ほかは床の上。
static func room_with(kind: String, minions: Array = [], waves: Array = [{"kind": "floater", "pos": [1100, 400]}],
		start: Array = [300, 640], boss_x: float = 800.0, facing: int = -1) -> Dictionary:
	var p: Dictionary = B.BOSS[kind]
	var y := HOVER_Y if p.get("hover", false) else 640.0 - float(p["r"])
	var room := TestFlight.box_room([], "light", false)
	room["kind"] = "boss"
	room["enemies"] = [{"kind": kind, "pos": [boss_x, y], "facing": facing}]
	for m: Array in minions:
		room["enemies"].append({"kind": m[0], "pos": [m[1], m[2]], "facing": -1})
	room["waves"] = waves
	room["player_start"] = start
	return room


static func run(w: World, keys: String, n: int) -> Array:
	return TestEnemies.run(w, keys, n)


static func count(ev: Array, type: String) -> int:
	return TestEnemies.count(ev, type)


func test_every_boss_attack_has_a_windup() -> bool:
	# 予兆の最短(FR-17): どのボスも、pattern の攻撃ごとに <攻撃>_windup があり、全部の *_windup が TELEGRAPH_MIN_TICKS 以上
	for kind: String in B.BOSS:
		var p: Dictionary = B.BOSS[kind]
		for attack: String in p["pattern"]:
			ok(p.has(attack + "_windup"), "%s の %s に構えの長さ" % [kind, attack])
		for k: String in p:
			if k.ends_with("_windup"):
				ok(int(p[k]) >= B.TELEGRAPH_MIN_TICKS, "%s.%s = %d" % [kind, k, int(p[k])])
		ok(p.get("hover", false) or not "drop" in p["pattern"], "%s: 落下は宙のボスだけ" % kind)
	ok(["boss_1", "boss_2", "boss_3", "boss_4"].all(func(k: String) -> bool: return B.BOSS.has(k)), "ボス 4 体")
	return true


func test_new_bosses_hurt_only_after_telegraph() -> bool:
	# 立って待っていれば当たる。当たりはどれも、直前の予兆から TELEGRAPH_MIN_TICKS 以上あと(湧くのは攻撃しない浮遊の敵だけ)
	for kind: String in ["boss_2", "boss_3", "boss_4"]:
		var w := World.new(room_with(kind, [], [{"kind": "floater", "pos": [1100, 400]}], [500, 640]), 1)
		var ev: Array = []
		for i in 3000:
			ev.append_array(run(w, "", 1))
			w.player.hp = B.PLAYER_HP  # 倒れないように
		var gaps := TestEnemies.hurt_gaps(ev)
		ok(gaps.size() >= 2, "%s で当たった: %s" % [kind, gaps])
		for g: int in gaps:
			ok(g >= B.TELEGRAPH_MIN_TICKS, "%s: 予兆から当たりまで %d tick" % [kind, g])
	return true


func test_volley_fires_a_fan() -> bool:
	var p: Dictionary = B.BOSS["boss_2"]
	var w := World.new(room_with("boss_2", [], [{"kind": "floater", "pos": [1100, 400]}], [300, 640]), 1)
	var ev := run(w, "", 600)
	var shots: Array = ev.filter(func(te: Array) -> bool: return te[1]["type"] == "shot")
	ok(shots.size() >= int(p["volley_count"]), "撃った: %d" % shots.size())
	var t0: int = shots[0][0] if not shots.is_empty() else -1
	var same: Array = shots.filter(func(te: Array) -> bool: return te[0] == t0)
	eq(same.size(), int(p["volley_count"]), "同じ tick に volley_count 発")
	var tel := TestEnemies.first(ev, "telegraph")
	eq(t0 - tel, int(p["volley_windup"]), "構えの長さのあとに撃つ")
	var angles: Array = w.bullets.map(func(bl: Dictionary) -> float: return rad_to_deg((bl["vel"] as Vector2).angle()))
	if angles.size() >= 2:
		ok(absf(absf(angles[1] - angles[0]) - float(p["volley_spread"])) < 0.01, "volley_spread 度ずつ開く: %s" % [angles])
	ok(w.bullets.all(func(bl: Dictionary) -> bool: return (bl["vel"] as Vector2).x < 0.0), "自分の方へ")
	return true


func test_shield_boss_guards_front_but_not_back_or_top() -> bool:
	var hp := int(B.BOSS["boss_3"]["hp"])
	# 前から(自分は左、ボスは左を向いている): 受ける
	var w := World.new(room_with("boss_3", [["light", 500, 600]], [{"kind": "floater", "pos": [1100, 400]}], [100, 640]), 1)
	w.launch(1, Vector2(1300, -60))
	var ev := run(w, "", 60)
	eq(count(ev, "boss_guard"), 1, "前からは盾で受ける")
	eq(count(ev, "boss_hit"), 0, "削れない")
	eq(w.boss().hp, hp, "体力はそのまま")
	# 後ろから: 削れる
	var w2 := World.new(room_with("boss_3", [["light", 1100, 600]], [{"kind": "floater", "pos": [200, 400]}], [100, 640]), 1)
	w2.launch(1, Vector2(-1300, -60))
	var ev2 := run(w2, "", 60)
	eq(count(ev2, "boss_hit"), 1, "後ろからは削れる")
	eq(w2.boss().hp, hp - 1, "1 減る")
	# 上から(前の側から、45 度より急に落ちてくる): 削れる
	var w3 := World.new(room_with("boss_3", [["light", 760, 380]], [{"kind": "floater", "pos": [1100, 400]}], [100, 640]), 1)
	w3.launch(1, Vector2(150, 900))
	var ev3 := run(w3, "", 60)
	eq(count(ev3, "boss_hit"), 1, "上からは削れる: %s" % [ev3.filter(func(te: Array) -> bool: return te[1]["type"] in ["collide", "boss_guard"])])
	return true


func test_shield_boss_turns_late() -> bool:
	# 自分が後ろへ回っても、turn_ticks 経つまで向き直らない(後ろから当てる間)
	var turn := int(B.BOSS["boss_3"]["turn_ticks"])
	var w := World.new(room_with("boss_3", [], [{"kind": "floater", "pos": [1100, 400]}], [1100, 640], 800.0, -1), 1)
	run(w, "", turn - 5)
	eq(w.boss().facing, -1, "turn_ticks の前はまだ前(左)を向いている")
	run(w, "", 10)
	eq(w.boss().facing, 1, "turn_ticks を過ぎたら向き直る")
	return true


func test_hover_boss_follows_drops_rests_and_rises() -> bool:
	var p: Dictionary = B.BOSS["boss_4"]
	var w := World.new(room_with("boss_4", [], [{"kind": "floater", "pos": [1100, 400]}], [650, 640], 800.0), 1)
	w.player.invuln = 1000000
	var bs: Flight.Body = w.boss()
	run(w, "", 60)
	ok(bs.pos.x < 800.0 and is_equal_approx(bs.pos.y, HOVER_Y), "宙のまま自分の方へ横に動く: %s" % bs.pos)
	var ev: Array = []
	for i in 1500:
		ev.append_array(run(w, "", 1))
		if bs.act == "low":
			break
	ok(count(ev, "boss_stomp") == 1, "落ちて地響き")
	eq(bs.pos.y, 640.0 - bs.r, "床の上に降りる")
	ok(absf(bs.pos.x - 650.0) < 60.0, "自分の真上から落ちる: %s" % bs.pos)
	# 床で休んでいる間に、飛ばした雑魚を当てると削れる
	var minion := w._add_body({"kind": "light", "pos": [bs.pos.x - 300.0, 614], "facing": -1})
	w.launch(minion.id, Vector2(1300, -60))
	ev = run(w, "", 60)
	eq(count(ev, "boss_hit"), 1, "床で休んでいる間に当てると削れる")
	run(w, "", int(p["low_ticks"]))
	ok(bs.act == "rise" or bs.pos.y < 640.0 - bs.r, "休んだら戻り始める")
	run(w, "", ceili((640.0 - bs.r - HOVER_Y) / float(p["rise_speed"]) * B.TICK_HZ) + 5)
	eq(bs.pos.y, HOVER_Y, "元の高さへ戻る")
	return true


func test_new_boss_rooms_always_stop() -> bool:
	# INV-4: 新しいボスの部屋でも、でたらめに飛ばして必ず止まる(宙のボスの面・盾の面の反射も反射の回数に数える)
	var rng := Rng.new(9)
	for kind: String in ["boss_2", "boss_3", "boss_4"]:
		for trial in 20:
			var minions: Array = []
			for i in 10:
				minions.append(["light", 60.0 + rng.unit() * 1160.0, 40.0 + rng.unit() * 200.0])
			var w := World.new(room_with(kind, minions), trial)
			w.player.invuln = 1000000  # 自分が倒れると部屋が止まり、飛んでいる物も止まらないので
			for i in range(1, 11):
				var ang := rng.unit() * TAU
				w.launch(i, Vector2(cos(ang), sin(ang)) * (300.0 + rng.unit() * 1500.0))
			ok(TestFlight.run_until_still(w, 20000) >= 0, "%s の試験 %d が止まる" % [kind, trial])
	return true
