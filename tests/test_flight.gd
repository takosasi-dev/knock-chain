# 飛び方と連鎖のテスト(§9.5・§9.7・§10): 反射・止まる・敵同士の当たり・連鎖の数え方。AC-6・AC-7(1000 回の でたらめな試験)。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const Rng := preload("res://core/rng.gd")
const World := preload("res://core/world.gd")
const Flight := preload("res://core/flight.gd")
const Chain := preload("res://core/chain.gd")


## 床と左右の壁だけの部屋に、敵を置く。passive(敵が歩かず攻撃しない)が既定。kind を渡すと全部その種類。
static func box_room(enemy_pos: Array, kind: String = "light", passive: bool = true) -> Dictionary:
	var list: Array = []
	for p: Array in enemy_pos:
		list.append({"kind": kind, "pos": p, "facing": -1})
	return {"version": 1, "id": "9-9", "kind": "battle", "hits_limit": null, "passive": passive,
		"solids": [{"x": 0, "y": 640, "w": 1280, "h": 80}, {"x": 0, "y": 0, "w": 32, "h": 640}, {"x": 1248, "y": 0, "w": 32, "h": 640}],
		"player_start": [80, 640], "enemies": list, "waves": [], "door": [1180, 640], "grade": {"s_chain": 3, "a_chain": 2, "par_seconds": 30}}


const IDLE := {"move": 0, "aim": 0, "jump": false, "hit": false, "dodge": false}


static func run_until_still(w: World, limit: int) -> int:
	for i in limit:
		w.step(IDLE)
		if w.hitstop_left == 0 and not w.enemies.any(func(b: Flight.Body) -> bool: return b.state == "fly" or b.state == "float"):
			return i + 1
	return -1


func test_floor_bounce_reflects_and_slows() -> bool:
	var w := World.new(box_room([[640, 300]]), 1)
	w.launch(0, Vector2(0, 600))
	var ev: Array = []
	for i in 120:
		w.step(IDLE)
		ev.append_array(w.events())
		if ev.any(func(e: Dictionary) -> bool: return e["type"] == "bounce"):
			break
	var b: Flight.Body = w.enemies[0]
	ok(ev.any(func(e: Dictionary) -> bool: return e["type"] == "bounce" and e["surface"] == "floor"), "床で反射の event")
	ok(b.vel.y < 0.0, "床に当たったら上向きに返る")
	eq(b.bounces, 1, "反射の回数")
	ok(b.pos.y <= 614.0 + 0.001, "床に埋まらない")
	return true


func test_stops_after_max_bounces() -> bool:
	var w := World.new(box_room([[640, 200]]), 1)
	w.launch(0, Vector2(1800, -400))
	var n := run_until_still(w, 20000)
	ok(n > 0, "止まる")
	eq(w.enemies[0].state, "down", "止まったら倒れる(D-3)")
	ok(w.enemies[0].bounces <= B.MAX_BOUNCES + 1, "反射の上限")
	return true


func test_straight_up_does_not_stop_in_air() -> bool:
	# 真上に飛ばすと頂点で速さが 0 になる。空中では止まらず、落ちて床で止まる
	var w := World.new(box_room([[640, 614]]), 1)
	w.launch(0, Vector2(0, -900))
	run_until_still(w, 20000)
	var b: Flight.Body = w.enemies[0]
	eq(b.state, "down", "倒れる")
	ok(b.pos.y > 600.0, "床まで落ちてから倒れる: y=%f" % b.pos.y)
	return true


func test_no_tunneling_through_thin_wall() -> bool:
	var room := box_room([[200, 300]])
	room["solids"].append({"x": 600, "y": 0, "w": 4, "h": 640})
	var w := World.new(room, 1)
	w.launch(0, Vector2(1800, 0))
	for i in 60:
		w.step(IDLE)
	ok(w.enemies[0].pos.x < 600.0, "速くても薄い壁を抜けない(§10)")
	return true


func test_fly_hits_stand_transfers() -> bool:
	var w := World.new(box_room([[400, 500], [460, 500]]), 1)
	w.launch(0, Vector2(800, 0))
	var ev: Array = []
	for i in 10:
		w.step(IDLE)
		ev.append_array(w.events())
	var a: Flight.Body = w.enemies[0]
	var t: Flight.Body = w.enemies[1]
	eq(t.state, "fly", "当たった敵も飛ぶ(D-5)")
	ok(ev.any(func(e: Dictionary) -> bool: return e["type"] == "launch" and e["id"] == 1 and e["chain_index"] == 2), "2 段目の launch")
	ok(ev.any(func(e: Dictionary) -> bool: return e["type"] == "collide" and e["a"] == 0 and e["b"] == 1), "collide")
	ok(t.vel.length() < 800.0 * B.TRANSFER + 20.0, "渡す速さは受けた速さ × 割合")
	ok(a.vel.length() < 800.0 * B.AFTER_HIT + 40.0, "当てた側は遅くなる")
	return true


func test_two_hitters_same_tick_lowest_id_wins() -> bool:
	# 同じ tick に 2 つが同じ敵に当たったら、id の小さい方だけ効かせる(§9.5)
	var w := World.new(box_room([[400, 400], [640, 300], [880, 400]]), 1)
	var bodies: Array = w.enemies
	var t: Flight.Body = bodies[1]
	bodies[0].pos = t.pos + Vector2(-40, 0)
	bodies[2].pos = t.pos + Vector2(40, 0)
	bodies[0].state = "fly"
	bodies[0].vel = Vector2(500, 0)
	bodies[2].state = "fly"
	bodies[2].vel = Vector2(-500, 0)
	var raw := Flight.step(bodies, [])
	var hits := raw.filter(func(e: Dictionary) -> bool: return e["type"] == "collide" and e["launched"])
	eq(hits.size(), 1, "飛ばすのは 1 つだけ")
	if hits.size() == 1:
		eq(hits[0]["a"], 0, "id の小さい方")
	ok(t.vel.x > 0.0, "id 0(左から右へ)の向きに飛ぶ")
	return true


func test_two_flyers_meet_swap() -> bool:
	# 飛んでいる 2 体が互いに当たる: 速さを入れ替える。連鎖は増やさない(§10)
	var w := World.new(box_room([[600, 300], [660, 300]]), 1)
	w.launch(0, Vector2(400, 0))
	w.launch(1, Vector2(-300, 0))
	w.events()
	var before := w.chain.count
	var bodies: Array = w.enemies
	bodies[0].pos = Vector2(600, 300)
	bodies[1].pos = Vector2(650, 300)
	var raw := Flight.step(bodies, [])
	ok(raw.any(func(e: Dictionary) -> bool: return e["type"] == "collide" and not e["launched"]), "collide")
	ok(bodies[0].vel.x < 0.0 and bodies[1].vel.x > 0.0, "入れ替わって離れる")
	eq(w.chain.count, before, "連鎖は増えない")
	return true


func test_chain_counts_once_and_scores_by_stage() -> bool:
	var c := Chain.new()
	eq(c.add(5), 1, "1 段目")
	eq(c.add(7), 2, "2 段目")
	eq(c.add(5), 0, "同じ敵は 2 回数えない(INV-3)")
	c.on_down(5, "light")
	c.on_down(7, "light")
	c.on_down(9, "light")  # 数えていない敵
	eq(c.finish(), {"count": 2, "score": 100 * 1 + 100 * 2}, "点 = BASE × 段")
	eq(c.active, false, "終わったら止まる")
	return true


func test_chain_end_once_when_all_stopped() -> bool:
	var w := World.new(box_room([[600, 614], [700, 614]]), 1)
	w.launch(0, Vector2(900, -200))
	var ends: Array = []
	for i in 3000:
		w.step(IDLE)
		for e: Dictionary in w.events():
			if e["type"] == "chain_end":
				ends.append(e)
	eq(ends.size(), 1, "連鎖の終わりは 1 回だけ(D-12)")
	if ends.size() == 1:
		eq(ends[0]["count"], w.max_chain, "数")
		ok(int(ends[0]["score"]) >= 100, "点")
	return true


func test_hitstop_grows_by_stage_and_caps() -> bool:
	var w := World.new(box_room([[200, 300], [400, 300], [600, 300], [800, 300]]), 1)
	w.launch(0, Vector2(100, 0))
	eq(w.hitstop_left, B.HITSTOP_CHARGE, "1 段目")
	w.hitstop_left = 0
	w.launch(1, Vector2(100, 0))
	eq(w.hitstop_left, B.HITSTOP_CHARGE + B.HITSTOP_PER_STAGE, "2 段目は 1 tick 長い(D-11)")
	var many := World.new(box_room([[100, 100], [200, 100], [300, 100], [400, 100], [500, 100], [600, 100], [700, 100], [800, 100], [900, 100], [1000, 100]]), 1)
	for i in 10:
		many.hitstop_left = 0
		many.launch(i, Vector2(10, 0))
	eq(many.hitstop_left, B.HITSTOP_MAX, "上限で止まる")
	return true


## INV-4・AC-7 を 6 種を混ぜて: 重い敵・盾の跳ね返し・爆発(1 tick に 1 段ずつ)・浮遊があっても、必ず止まり、同じ敵を 2 回数えない。
func test_mixed_kinds_random_200_stop() -> bool:
	var rng := Rng.new(20261205)
	var kinds: Array = B.ENEMY_RADIUS.keys()
	var worst := 0
	var fails := 0
	var booms := 0
	for trial in 200:
		var room := box_room([])
		for i in 20:
			room["enemies"].append({"kind": kinds[rng.range_int(kinds.size())], "pos": [60.0 + rng.unit() * 1160.0, 40.0 + rng.unit() * 560.0],
				"facing": 1 if rng.range_int(2) == 0 else -1})
		var w := World.new(room, trial)
		for i in 1 + rng.range_int(20):
			var ang := rng.unit() * TAU
			w.launch(i, Vector2(cos(ang), sin(ang)) * (B.STOP_SPEED + rng.unit() * (float(B.LAUNCH_SPEED[3]) - B.STOP_SPEED)))
		var seen := {}
		var ticks := -1
		for t in 20000:
			w.step(IDLE)
			for e: Dictionary in w.events():
				if e["type"] == "launch":
					if seen.has(e["id"]):
						errors.append("AC-7: 試験 %d で id %d の launch が 1 つの連鎖で 2 回" % [trial, e["id"]])
					seen[e["id"]] = true
				elif e["type"] == "chain_end":
					seen.clear()
				elif e["type"] == "explode":
					booms += 1
			if w.hitstop_left == 0 and not w.enemies.any(func(b: Flight.Body) -> bool: return b.state == "fly" or b.state == "float"):
				ticks = t + 1
				break
		if ticks < 0:
			fails += 1
			if fails <= 3:
				errors.append("INV-4: 試験 %d が 2 万 tick で止まらない" % trial)
		worst = maxi(worst, ticks)
	ok(booms > 0, "爆発が起きた")
	print("      6 種: 200 回、止まらなかった %d 回、一番長い %d tick、爆発 %d 回" % [fails, worst, booms])
	return true


## AC-6・AC-7: 20 体をでたらめな位置に置き、そのうち何体かをでたらめな速さで飛ばす。1000 回とも 2 万 tick 以内に止まり、
## 1 つの連鎖で同じ id の launch が 2 回出ない。
func test_ac6_ac7_random_1000() -> bool:
	var rng := Rng.new(20261204)
	var worst := 0
	var launches := 0
	var fails := 0
	for trial in 1000:
		var pos: Array = []
		for i in 20:
			pos.append([60.0 + rng.unit() * 1160.0, 40.0 + rng.unit() * 570.0])
		var w := World.new(box_room(pos), trial)
		var n_fly := 1 + rng.range_int(20)
		for i in n_fly:
			var ang := rng.unit() * TAU
			var sp := B.STOP_SPEED + rng.unit() * (float(B.LAUNCH_SPEED[3]) - B.STOP_SPEED)
			w.launch(i, Vector2(cos(ang), sin(ang)) * sp)
		var seen := {}
		var ticks := -1
		for t in 20000:
			w.step(IDLE)
			for e: Dictionary in w.events():
				if e["type"] == "launch":
					launches += 1
					if seen.has(e["id"]):
						errors.append("AC-7: 試験 %d で id %d の launch が 1 つの連鎖で 2 回" % [trial, e["id"]])
					seen[e["id"]] = true
				elif e["type"] == "chain_end":
					seen.clear()
			if w.hitstop_left == 0 and not w.enemies.any(func(b: Flight.Body) -> bool: return b.state == "fly" or b.state == "float"):
				ticks = t + 1
				break
		if ticks < 0:
			fails += 1
			if fails <= 3:
				errors.append("AC-6: 試験 %d が 2 万 tick で止まらない" % trial)
		worst = maxi(worst, ticks)
	print("      AC-6: 1000 回、止まらなかった %d 回、一番長い %d tick、launch %d 回" % [fails, worst, launches])
	return true
