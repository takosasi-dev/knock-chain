# ボス(区域 1 のボス boss_1。FR-21・D-8・§10)のテスト: 直接殴っても減らない・飛んできた敵でだけ減って反射する・爆風では減らない・
# 0 で全員倒れて扉が開く・雑魚が出続ける(waves の順、自分の近くには湧かない)・攻撃の予兆の最短・地響きは跳べばかわせて雑魚が浮く・
# ほかの敵がいれば殴りはボスに吸われない・ボスの部屋でも必ず止まる(INV-4)・同じ入力なら同じ(INV-1)・部屋の検査。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const Flight := preload("res://core/flight.gd")
const RoomStore := preload("res://core/room_store.gd")
const Rng := preload("res://core/rng.gd")
const TestFlight := preload("res://tests/test_flight.gd")
const TestEnemies := preload("res://tests/test_enemies.gd")

const P: Dictionary = B.BOSS["boss_1"]
const BOSS_Y := 640.0 - 64.0


## 床と左右の壁の箱にボス 1 体(id 0)と雑魚。waves は湧かせる並び。
static func boss_room(minions: Array, waves: Array = [{"kind": "light", "pos": [1100, 614], "facing": -1}], start: Array = [200, 640],
		boss_x: float = 800.0) -> Dictionary:
	var room := TestFlight.box_room([], "light", false)
	room["kind"] = "boss"
	room["enemies"] = [{"kind": "boss_1", "pos": [boss_x, BOSS_Y], "facing": -1}]
	for m: Array in minions:
		room["enemies"].append({"kind": m[0], "pos": [m[1], m[2]], "facing": -1})
	room["waves"] = waves
	room["player_start"] = start
	return room


static func run(w: World, keys: String, n: int) -> Array:
	return TestEnemies.run(w, keys, n)


static func count(ev: Array, type: String) -> int:
	return TestEnemies.count(ev, type)


func test_boss_room_validates() -> bool:
	var good := boss_room([["light", 500, 614]])
	eq(RoomStore.validate(good), [], "ボスの部屋の検査")
	var cases := {
		"no_waves": func(r: Dictionary) -> void: r["waves"] = [],
		"two_bosses": func(r: Dictionary) -> void: r["enemies"].append({"kind": "boss_1", "pos": [300, BOSS_Y]}),
		"no_boss": func(r: Dictionary) -> void: r["enemies"].remove_at(0),
		"boss_in_wave": func(r: Dictionary) -> void: r["waves"] = [{"kind": "boss_1", "pos": [300, BOSS_Y]}],
		"wave_in_wall": func(r: Dictionary) -> void: r["waves"] = [{"kind": "light", "pos": [640, 680]}],
		"passive": func(r: Dictionary) -> void: r["passive"] = true,
		"battle_with_boss": func(r: Dictionary) -> void: r["kind"] = "battle",
	}
	for name: String in cases:
		var r: Dictionary = good.duplicate(true)
		cases[name].call(r)
		ok(not RoomStore.validate(r).is_empty(), "検査が %s を通した" % name)
	var battle := TestFlight.box_room([[500, 614]])
	battle["waves"] = [{"kind": "light", "pos": [300, 614]}]
	ok(not RoomStore.validate(battle).is_empty(), "ボスの部屋でない部屋の waves を通した")
	return true


func test_direct_hit_does_not_hurt_boss() -> bool:
	# D-8: 直接殴っても飛ばず減らない(弱打も溜め 3 も跳ね返す)
	var w := World.new(boss_room([], [{"kind": "light", "pos": [1100, 614]}], [720, 640]), 1)
	var bs: Flight.Body = w.boss()
	run(w, "", 2)
	var ev := run(w, "H", B.CHARGE_TICKS[3] + 1)
	ev.append_array(run(w, "", 2))
	ev.append_array(run(w, "", 20))
	ev.append_array(run(w, "H", 2))
	ev.append_array(run(w, "", 2))
	eq(count(ev, "hit"), 2, "2 回当たった")
	eq(count(ev, "block"), 2, "2 回とも跳ね返す")
	eq(bs.hp, int(P["hp"]), "減らない")
	eq(bs.state, "stand", "飛ばない")
	eq(count(ev, "launch"), 0, "連鎖にならない")
	return true


func test_flying_enemy_hurts_boss_and_reflects() -> bool:
	var w := World.new(boss_room([["light", 500, 600]]), 1)
	var bs: Flight.Body = w.boss()
	w.launch(1, Vector2(1300, -60))
	var ev := run(w, "", 60)
	eq(count(ev, "boss_hit"), 1, "1 回当たった")
	eq(bs.hp, int(P["hp"]) - 1, "1 減る")
	ok(w.enemies[1].vel.x < 0.0 or w.enemies[1].state == "down", "当たった敵はボスの面で反射する(§10)")
	eq(w.snapshot()["boss"], {"id": 0, "hp": int(P["hp"]) - 1, "max": int(P["hp"])}, "snapshot の boss")
	return true


func test_bomb_hit_counts_but_blast_alone_does_not() -> bool:
	# 飛んできた爆発する敵の直撃は 1 減る。そばで爆発しただけ(爆風)では減らない
	var w := World.new(boss_room([["bomb", 500, 600]]), 1)
	w.launch(1, Vector2(1300, -60))
	var ev := run(w, "", 60)
	ok(count(ev, "explode") == 1 and count(ev, "boss_hit") == 1, "直撃で爆発して 1 減る")
	var w2 := World.new(boss_room([["bomb", 600, 616]]), 1)
	w2._explode(w2.enemies[1], false)
	var ev2 := w2.events()
	ok(ev2.any(func(e: Dictionary) -> bool: return e["type"] == "block" and e["id"] == 0), "爆風はボスで跳ね返す")
	eq(w2.boss().hp, int(P["hp"]), "爆風だけでは減らない")
	return true


func test_boss_down_opens_door_and_clears() -> bool:
	var w := World.new(boss_room([["light", 500, 600], ["light", 300, 614]], [{"kind": "light", "pos": [1100, 614]}], [100, 640]), 1)
	var bs: Flight.Body = w.boss()
	bs.hp = 1
	w.launch(1, Vector2(1300, -60))
	var ev := run(w, "", 60)
	eq(count(ev, "boss_down"), 1, "体力 0 で倒れる")
	ok(w.enemies.all(func(b: Flight.Body) -> bool: return b.state == "down"), "残りの雑魚も倒れる")
	eq(count(ev, "door_open"), 1, "扉が開く")
	ev.append_array(run(w, "", 400))
	eq(count(ev, "spawn"), 0, "倒れた後は湧かない")
	ev.append_array(run(w, "R", 600))
	eq(w.state(), "cleared", "扉に入れる")
	return true


func test_minions_keep_spawning_in_wave_order() -> bool:
	var waves := [{"kind": "light", "pos": [1100, 614], "facing": -1}, {"kind": "bomb", "pos": [400, 616], "facing": 1}]
	var w := World.new(boss_room([], waves, [100, 640]), 1)
	var ev := run(w, "", int(P["spawn_gap"]) * 5)
	var spawns: Array = ev.filter(func(te: Array) -> bool: return te[1]["type"] == "spawn")
	ok(spawns.size() >= int(P["min_minions"]), "生きている雑魚が min_minions になるまで湧く: %d" % spawns.size())
	var alive := w.enemies.filter(func(b: Flight.Body) -> bool: return b.id != w.boss_id and b.state != "down").size()
	ok(alive <= int(P["min_minions"]), "生きている雑魚は min_minions まで: %d" % alive)
	ok(spawns.size() >= 2 and spawns[0][1]["kind"] == "light" and spawns[1][1]["kind"] == "bomb", "waves の順")
	for i in range(1, spawns.size()):
		ok(spawns[i][0] - spawns[i - 1][0] >= int(P["spawn_gap"]), "spawn_gap の間を空ける")
	# 倒すとまた湧く(出続ける = FR-21)
	for b: Flight.Body in w.enemies:
		if b.id != w.boss_id:
			b.state = "down"
	ev = run(w, "", int(P["spawn_gap"]) + 2)
	ok(count(ev, "spawn") >= 1, "倒すとまた湧く")
	return true


func test_no_spawn_on_player() -> bool:
	var w := World.new(boss_room([], [{"kind": "light", "pos": [300, 614]}], [300, 640]), 1)
	w.player.invuln = 100000
	var ev := run(w, "", int(P["spawn_gap"]) * 3)
	eq(count(ev, "spawn"), 0, "自分のそばには湧かない")
	return true


func test_boss_attacks_have_telegraph() -> bool:
	# 地響きも突進も、予兆から当たりまで TELEGRAPH_MIN_TICKS 以上(FR-17)。立って待っていれば当たる
	ok(int(P["stomp_windup"]) >= B.TELEGRAPH_MIN_TICKS and int(P["rush_windup"]) >= B.TELEGRAPH_MIN_TICKS, "構えの長さ")
	# 湧くのは攻撃しない浮遊の敵だけにする(被弾がボスの攻撃だけになるように)
	var w := World.new(boss_room([], [{"kind": "floater", "pos": [1100, 400]}], [500, 640]), 1)
	var ev: Array = []
	for i in 2400:
		ev.append_array(run(w, "", 1))
		w.player.hp = B.PLAYER_HP  # 倒れないように
	var gaps := TestEnemies.hurt_gaps(ev)
	ok(gaps.size() >= 2, "当たった: %s" % [gaps])
	for g: int in gaps:
		ok(g >= B.TELEGRAPH_MIN_TICKS, "予兆から当たりまで %d tick" % g)
	ok(count(ev, "boss_stomp") >= 1, "地響き")
	return true


## 地響きの構えが始まるまで進め、着地の tick を返す(構えの長さ + 跳んで落ちるまで)。
static func to_stomp(w: World) -> void:
	for i in 600:
		w.step(TestFlight.IDLE)
		if w.boss().act == "windup" and w.boss().attack == "stomp":
			return


func test_stomp_dodged_by_jump_and_floats_minions() -> bool:
	var w := World.new(boss_room([], [{"kind": "light", "pos": [1100, 614]}], [400, 640]), 1)
	to_stomp(w)
	eq(w.boss().attack, "stomp", "最初の攻撃は地響き")
	w.player.invuln = 0
	w.player.hp = B.PLAYER_HP
	# 着地の少し前に跳ぶ: 構えの残り + 空中の長さ(2 * 速さ / 重力)
	var air := ceili(2.0 * float(P["stomp_jump"]) / B.G_PLAYER * B.TICK_HZ)
	var land := w.boss().act_t + air
	var ev := run(w, "", land - 12)
	ev.append_array(run(w, "J", 30))
	ev.append_array(run(w, "", 60))
	eq(count(ev, "boss_stomp"), 1, "着地した")
	eq(count(ev, "player_hurt"), 0, "跳んでいればかわせる")
	# 立って待っていれば痛い・同じ床の雑魚は浮く(雑魚はボスの後ろで止まっている)
	var w2 := World.new(boss_room([["light", 1000, 614]], [{"kind": "light", "pos": [1100, 614]}], [400, 640]), 1)
	to_stomp(w2)
	var lifted := false
	var ev2: Array = []
	for i in 300:
		ev2.append_array(run(w2, "", 1))
		lifted = lifted or w2.enemies[1].state == "float"
	eq(count(ev2, "boss_stomp"), 1, "着地した")
	ok(count(ev2, "player_hurt") >= 1, "立っていれば痛い")
	ok(lifted, "同じ床の雑魚は浮く")
	return true


func test_strike_prefers_minion_over_boss() -> bool:
	# 雑魚とボスが両方届き、ボスの方が当たりの円の真ん中に近くても、殴りは雑魚に当たる
	var w := World.new(boss_room([["light", 628, 614]], [{"kind": "light", "pos": [1100, 614]}], [640, 640], 745.0), 1)
	run(w, "", 2)
	var ev := run(w, "H", B.CHARGE_TICKS[1] + 1)
	ev.append_array(run(w, "", 1))
	var hits: Array = ev.filter(func(te: Array) -> bool: return te[1]["type"] == "hit")
	ok(hits.size() == 1 and hits[0][1]["target"] == 1, "雑魚に当たる: %s" % [hits])
	return true


func test_boss_room_always_stops() -> bool:
	# INV-4: ボスのいる部屋で、でたらめに飛ばしても必ず止まる(ボスの面の反射も反射の回数に数える)
	var rng := Rng.new(5)
	for trial in 60:
		var minions: Array = []
		for i in 12:
			minions.append(["light", 60.0 + rng.unit() * 1160.0, 40.0 + rng.unit() * 400.0])
		var w := World.new(boss_room(minions), trial)
		for i in range(1, 13):
			var ang := rng.unit() * TAU
			w.launch(i, Vector2(cos(ang), sin(ang)) * (300.0 + rng.unit() * 1500.0))
		var stopped := false
		for t in 20000:
			w.step(TestFlight.IDLE)
			w.events()
			if w.hitstop_left == 0 and not w.enemies.any(func(b: Flight.Body) -> bool: return b.state == "fly"):
				stopped = true
				break
		ok(stopped, "試験 %d が止まる" % trial)
	return true


func test_boss_room_same_inputs_same_snapshot() -> bool:
	# INV-1: 雑魚の湧き・ボスの攻撃も含めて、同じ入力なら同じ
	var snaps: Array = []
	for k in 2:
		var w := World.new(boss_room([["bomb", 500, 616]], [{"kind": "light", "pos": [1100, 614]}, {"kind": "bomb", "pos": [700, 616]}], [200, 640]), 3)
		for i in 1500:
			w.step({"move": 1 if (i / 200) % 2 == 0 else -1, "aim": 0, "jump": i % 90 < 10, "hit": i % 70 < 30, "dodge": false})
			w.events()
		snaps.append(JSON.stringify(w.snapshot(), "", true, true))
	eq(snaps[0], snaps[1], "最後の snapshot")
	return true
