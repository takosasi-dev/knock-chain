# 自分の動きと殴りのテスト(FR-1〜FR-6・D-2・D-4)と、ヒットストップの間の入力(§10)。tick の単位で確かめる。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const Player := preload("res://core/player.gd")
const Replay := preload("res://core/replay.gd")
const TestFlight := preload("res://tests/test_flight.gd")


static func world_with(enemy_pos: Array, start: Array = [400, 640]) -> World:
	var room := TestFlight.box_room(enemy_pos)
	room["player_start"] = start
	return World.new(room, 1)


static func run(w: World, keys: String, n: int) -> Array:
	var ev: Array = []
	for i in n:
		w.step(Replay.input_of(keys))
		ev.append_array(w.events())
	return ev


func test_run_and_stand_on_floor() -> bool:
	var w := world_with([])
	run(w, "", 5)
	ok(w.player.on_ground, "床に立つ")
	eq(w.player.pos.y, 640.0, "足元は床の上")
	run(w, "R", 120)
	ok(absf(w.player.pos.x - (400.0 + B.RUN_SPEED)) < 4.0, "1 秒で RUN_SPEED 進む: %f" % w.player.pos.x)
	eq(w.player.facing, 1, "右を向く")
	run(w, "L", 1)
	eq(w.player.facing, -1, "左を向く")
	run(w, "L", 600)
	ok(w.player.pos.x >= 32.0 + B.PLAYER_W / 2.0 - 0.01, "壁で止まる")
	return true


func test_jump_height_depends_on_hold() -> bool:
	var tall := world_with([])
	var short := world_with([])
	run(tall, "", 2)
	run(short, "", 2)
	var top_tall := 640.0
	var top_short := 640.0
	for i in 80:
		tall.step(Replay.input_of("J"))
		short.step(Replay.input_of("J" if i < 4 else ""))
		top_tall = minf(top_tall, tall.player.pos.y)
		top_short = minf(top_short, short.player.pos.y)
	ok(640.0 - top_tall > 100.0, "押し続けると高い: %f" % (640.0 - top_tall))
	ok(640.0 - top_short < (640.0 - top_tall) * 0.5, "すぐ離すと低い(FR-1): %f" % (640.0 - top_short))
	eq(tall.player.on_ground, true, "着地する")
	return true


func test_dodge_invuln_and_cooldown() -> bool:
	var w := world_with([])
	run(w, "", 2)
	run(w, "K", 1)
	eq(w.player.invuln, B.DODGE_TICKS, "踏み込みの間は無敵(FR-2)")
	var x0 := w.player.pos.x
	run(w, "", B.DODGE_TICKS)
	ok(w.player.pos.x - x0 > B.DODGE_SPEED * (B.DODGE_TICKS - 1) / B.TICK_HZ - 1.0, "向いている方へ踏み込む")
	run(w, "K", 1)
	eq(w.player.dodge_left, 0, "待ちの間はもう一度使えない")
	run(w, "", B.DODGE_COOLDOWN)
	run(w, "K", 1)
	ok(w.player.dodge_left > 0, "待ちが明けたら使える")
	return true


func test_charge_levels_by_hold_time() -> bool:
	for want in 4:
		var hold: int = B.CHARGE_TICKS[want] + 1
		var w := world_with([[470, 614]])
		run(w, "", 2)
		var ev := run(w, "H", hold)
		ev.append_array(run(w, "", 1))
		var hits := ev.filter(func(e: Dictionary) -> bool: return e["type"] == "hit")
		eq(hits.size(), 1, "段 %d: 当たる" % want)
		if hits.size() == 1:
			eq(hits[0]["level"], want, "押していた長さ %d tick の段" % hold)
	eq(Player.level_of(B.CHARGE_TICKS[1] - 1), 0, "境い目の 1 tick 前は弱打")
	return true


func test_charge_slows_walk() -> bool:
	var w := world_with([])
	run(w, "", 2)
	run(w, "H", 1)
	var x0 := w.player.pos.x
	run(w, "RH", 60)
	ok(absf((w.player.pos.x - x0) - B.RUN_SPEED * B.CHARGE_MOVE_MUL * 0.5) < 3.0, "溜めている間は歩く速さが落ちる(FR-3)")
	eq(w.snapshot()["player"]["anim"], "charge", "溜めの絵")
	ok(w.snapshot()["player"]["charge_level"] >= 1, "溜めの段が snapshot に出る")
	return true


func test_weak_hit_floats_but_does_not_down() -> bool:
	var w := world_with([[470, 614]])
	run(w, "", 2)
	run(w, "H", 2)
	run(w, "", 400)
	var b: Variant = w.enemies[0]
	eq(b.state, "stand", "弱打は浮かせるだけで、着地したら立つ(D-4)")
	ok(b.pos.x > 470.0, "少し押す(FR-5)")
	eq(w.max_chain, 0, "連鎖は始まらない(§9.7)")
	return true


func test_charged_hit_launches_and_downs() -> bool:
	var w := world_with([[470, 614]])
	run(w, "", 2)
	var ev := run(w, "H", 30)
	ev.append_array(run(w, "", 600))
	ok(ev.any(func(e: Dictionary) -> bool: return e["type"] == "launch" and e["chain_index"] == 1), "溜め打ちで飛ぶ(FR-6)")
	ok(ev.any(func(e: Dictionary) -> bool: return e["type"] == "down"), "止まったら倒れる(FR-9)")
	ok(ev.any(func(e: Dictionary) -> bool: return e["type"] == "door_open"), "全部倒したら扉が開く")
	return true


func test_aim_five_directions() -> bool:
	eq(Player.aim_of(0, 0, true), "front", "何も押さない: 前")
	eq(Player.aim_of(-1, 1, true), "up_front", "上+横: 前斜め上")
	eq(Player.aim_of(-1, 0, true), "up", "上: 上")
	eq(Player.aim_of(1, 1, false), "down_front", "空中で下+横: 前斜め下")
	eq(Player.aim_of(1, 0, false), "down", "空中で下: 下")
	eq(Player.aim_of(1, 0, true), "front", "下は空中だけ(D-2)")
	var v := Player.aim_vector("up_front", -1)
	ok(v.x < 0.0 and v.y < 0.0, "左向きの前斜め上は左上")
	eq(Player.aim_vector("front", 1).y < 0.0, true, "前は少しだけ上向き")
	return true


func test_up_hit_sends_up() -> bool:
	var w := world_with([[470, 614]])
	run(w, "", 2)
	run(w, "UH", 30)
	run(w, "UR", 1)
	var b: Variant = w.enemies[0]
	eq(b.state, "fly", "前斜め上で当たる")
	ok(b.vel.y < 0.0 and b.vel.x > 0.0, "右上へ飛ぶ")
	return true


func test_hitstop_freezes_and_buffers_input() -> bool:
	var w := world_with([[470, 614], [700, 614]])
	run(w, "", 2)
	run(w, "H", 30)
	run(w, "", 1)  # 離して溜め 1。止めが入る
	ok(w.hitstop_left > 0, "殴ったら止まる(FR-13)")
	var b: Variant = w.enemies[0]
	var p0: Vector2 = b.pos
	var px := w.player.pos.x
	# 止めの間に跳ぶを押して離す: 止めが明けた tick に効く(§10)
	w.step(Replay.input_of("J"))
	w.step(Replay.input_of(""))
	eq(b.pos, p0, "止めの間は飛んでいる敵が動かない")
	eq(w.player.pos.x, px, "自分も動かない")
	while w.hitstop_left > 0:
		w.step(Replay.input_of(""))
	w.step(Replay.input_of(""))  # 止めが明けた最初の tick
	ok(w.player.vel.y < 0.0, "貯めた「押した」が明けた tick に効いて跳ぶ")
	return true


func test_charge_does_not_advance_during_hitstop() -> bool:
	var w := world_with([[470, 614], [900, 614]])
	run(w, "", 2)
	run(w, "H", 30)
	run(w, "", 1)
	var stop := w.hitstop_left
	ok(stop > 0, "止まっている")
	run(w, "", 120)  # 戻りが明けるまで待つ(止めの間は戻りも進まない)
	w.hitstop_left = 3
	run(w, "H", 3)  # 止めの間に押す
	eq(w.player.charging, false, "止めの間は溜め始めない")
	run(w, "H", 1)
	eq(w.player.charging, true, "明けた tick に溜め始める")
	eq(w.player.charge, 1, "止めの間の分は溜まっていない(押した tick の 1 だけ)")
	return true
