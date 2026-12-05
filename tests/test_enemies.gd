# 敵 6 種のテスト(§9.6・FR-14〜FR-18): 種類ごとに「この並びでこう動き、こう倒せる」を tick の単位で確かめる。
# 予兆の最短(TELEGRAPH_MIN_TICKS)を攻撃のある全部の敵で見る。被弾・体力 0 で失敗・飛んでいる敵は痛くない(D-7)。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const Flight := preload("res://core/flight.gd")
const Replay := preload("res://core/replay.gd")
const TestFlight := preload("res://tests/test_flight.gd")
const Player := preload("res://core/player.gd")


## 敵が動く部屋(passive でない)。自分は start に立つ。
static func live(kind: String, enemy_pos: Array, start: Array = [400, 640]) -> World:
	var room := TestFlight.box_room(enemy_pos, kind, false)
	room["player_start"] = start
	return World.new(room, 1)


## keys を n tick 押して、[[tick, event], ...] を返す。
static func run(w: World, keys: String, n: int) -> Array:
	var out: Array = []
	for i in n:
		w.step(Replay.input_of(keys))
		for e: Dictionary in w.events():
			out.append([w.tick, e])
	return out


static func first(ev: Array, type: String) -> int:
	for te: Array in ev:
		if te[1]["type"] == type:
			return te[0]
	return -1


static func count(ev: Array, type: String) -> int:
	return ev.filter(func(te: Array) -> bool: return te[1]["type"] == type).size()


## 被弾のたびに、その前の一番新しい予兆からの tick を返す(予兆が無ければ -1)。
static func hurt_gaps(ev: Array) -> Array:
	var gaps: Array = []
	var last := -1
	for te: Array in ev:
		if te[1]["type"] == "telegraph":
			last = te[0]
		elif te[1]["type"] == "player_hurt":
			gaps.append(te[0] - last if last >= 0 else -1)
	return gaps


func check_telegraph(ev: Array, what: String) -> void:
	var gaps := hurt_gaps(ev)
	ok(not gaps.is_empty(), "%s: 当たった" % what)
	for g: int in gaps:
		ok(g >= B.TELEGRAPH_MIN_TICKS, "%s: 予兆から当たりまで %d tick(%d 以上のはず)" % [what, g, B.TELEGRAPH_MIN_TICKS])


func test_windups_at_least_telegraph_min() -> bool:
	# balance の *_WINDUP(予兆の長さ)を全部見る
	var consts: Dictionary = (B as Script).get_script_constant_map()
	var names := consts.keys().filter(func(k: String) -> bool: return k.ends_with("_WINDUP"))
	ok(names.size() >= 1, "予兆の値がある")
	ok(["LIGHT_WINDUP", "HEAVY_WINDUP", "BOMB_WINDUP", "SHOOTER_WINDUP"].all(func(n: String) -> bool: return n in names), "攻撃のある敵の予兆")
	for name: String in names:
		ok(int(consts[name]) >= B.TELEGRAPH_MIN_TICKS, "%s が TELEGRAPH_MIN_TICKS 以上(FR-17)" % name)
	return true


func test_light_walks_up_and_punches_after_telegraph() -> bool:
	var w := live("light", [[800, 614]])
	var x0: float = w.enemies[0].pos.x
	var ev := run(w, "", 700)
	ok(w.enemies[0].pos.x < x0 - 200.0, "近づく: x=%f" % w.enemies[0].pos.x)
	ok(first(ev, "telegraph") > 0, "構える(予兆)")
	check_telegraph(ev, "軽い")
	eq(w.player.hp, B.PLAYER_HP - count(ev, "player_hurt"), "体力が減る")
	ok(count(ev, "player_hurt") >= 1, "殴られる")
	return true


func test_light_dodge_through_punch() -> bool:
	# 予兆を見て、殴りが出る直前に避ける: 踏み込みの無敵で当たらない(FR-2)
	var w := live("light", [[800, 614]])
	var ev := run(w, "", 1)
	while first(ev, "telegraph") < 0:
		ev.append_array(run(w, "", 1))
	ev.append_array(run(w, "", B.LIGHT_WINDUP - 4))
	ev.append_array(run(w, "K", 1))
	ev.append_array(run(w, "", 30))
	eq(count(ev, "player_hurt"), 0, "避けたら当たらない")
	return true


func test_light_windup_cancelled_when_floated() -> bool:
	# 構えの途中で弱打を当てて浮かせると、殴りは出ない
	var w := live("light", [[520, 614]])
	var ev := run(w, "", 1)
	while first(ev, "telegraph") < 0:
		ev.append_array(run(w, "", 1))
	ev.append_array(run(w, "H", 2))
	ev.append_array(run(w, "", 1))
	eq(w.enemies[0].state, "float", "弱打で浮く")
	eq(w.enemies[0].act, "", "予兆は取り消し")
	var before := count(ev, "player_hurt")
	ev.append_array(run(w, "", 30))
	eq(count(ev, "player_hurt"), before, "浮いている間は殴らない")
	return true


func test_hitstop_does_not_shorten_telegraph() -> bool:
	var w := live("light", [[520, 614], [1100, 614]])
	var ev := run(w, "", 1)
	while first(ev, "telegraph") < 0:
		ev.append_array(run(w, "", 1))
	w.hitstop_left = 30  # 予兆の途中で止めが入る
	ev.append_array(run(w, "", 200))
	check_telegraph(ev, "止めを挟んだ軽い")
	return true


func test_flying_enemy_does_not_hurt() -> bool:
	# D-7: 自分は飛んでいる敵に当たっても痛くない
	var w := live("light", [[300, 600]])
	w.launch(0, Vector2(900, -100))
	var ev := run(w, "", 60)
	eq(count(ev, "player_hurt"), 0, "飛んでいる敵は痛くない")
	return true


func test_hp_zero_fails_room() -> bool:
	var w := live("light", [[800, 614]])
	w.player.hp = 1
	var ev := run(w, "", 600)
	eq(w.state(), "failed", "体力 0 で失敗(FR-18)")
	eq(count(ev, "room_fail"), 1, "room_fail は 1 回")
	var t := w.tick
	run(w, "R", 10)
	eq(w.snapshot()["tick"], t + 10, "失敗の後も tick は進む")
	eq(w.player.hp, 0, "体力 0")
	return true


func test_passive_room_enemies_stay() -> bool:
	var w := World.new(TestFlight.box_room([[700, 614]], "light", true), 1)
	var ev := run(w, "", 600)
	eq(w.enemies[0].pos, Vector2(700, 614), "passive の部屋の敵は歩かない")
	eq(count(ev, "telegraph"), 0, "攻撃しない")
	return true


## 自分の前(x=470)に敵を 1 体置き(passive)、段 level の溜め打ちを前へ入れる。[world, events] を返す。
static func punch(kind: String, enemy_pos: Array, level: int, keys: String = "", start: Array = [400, 640]) -> Array:
	var room := TestFlight.box_room([enemy_pos], kind, true)
	room["player_start"] = start
	var w := World.new(room, 1)
	var ev := run(w, "", 2)
	ev.append_array(run(w, "H" + keys, int(B.CHARGE_TICKS[level]) + 1))
	ev.append_array(run(w, keys, 1))
	return [w, ev]


func test_heavy_needs_charge_two() -> bool:
	for level in 4:
		var r := punch("heavy", [470, 604], level)
		var w: World = r[0]
		var ev: Array = r[1]
		ok(first(ev, "hit") > 0, "段 %d: 当たる" % level)
		if level < 2:
			eq(w.enemies[0].state, "stand", "段 %d では飛ばない" % level)
			eq(count(ev, "block"), 1, "段 %d は跳ね返す(block)" % level)
		else:
			eq(w.enemies[0].state, "fly", "段 %d で飛ぶ" % level)
			eq(count(ev, "block"), 0, "段 %d は跳ね返さない" % level)
	return true


func test_heavy_repels_slow_flyer_and_takes_fast() -> bool:
	# 遅い飛び物は跳ね返す(重い敵は立ったまま)、速い飛び物なら飛ぶ(§9.5)
	for sp: float in [B.HEAVY_MIN_SPEED - 100.0, B.HEAVY_MIN_SPEED + 100.0]:
		var room := TestFlight.box_room([[400, 560]], "light", true)
		room["enemies"].append({"kind": "heavy", "pos": [520, 604], "facing": -1})
		var w := World.new(room, 1)
		w.launch(0, Vector2(sp, 0))
		var ev := run(w, "", 20)
		var a: Flight.Body = w.enemies[0]
		var h: Flight.Body = w.enemies[1]
		if sp < B.HEAVY_MIN_SPEED:
			eq(h.state, "stand", "遅いと飛ばない")
			ok(a.vel.x < 0.0, "当てた側が跳ね返る")
			ok(count(ev, "block") == 1 and a.bounces == 1, "跳ね返りを反射に数える(INV-4)")
		else:
			eq(h.state, "fly", "速いと飛ぶ")
			ok(ev.any(func(te: Array) -> bool: return te[1]["type"] == "launch" and te[1]["id"] == 1), "連鎖に数える")
	return true


func test_heavy_approaches_dashes_after_telegraph() -> bool:
	var w := live("heavy", [[1000, 604]])
	var ev := run(w, "", 900)
	ok(first(ev, "telegraph") > 0, "構える")
	check_telegraph(ev, "重い")
	ok(w.enemies[0].pos.x < 1000.0 - 100.0, "近づく")
	return true


func test_shield_front_repels_back_launches() -> bool:
	# 盾が自分の方(左)を向いている: 前から殴ると跳ね返す。弱打も同じ
	for level: int in [0, 1, 3]:
		var r := punch("shield", [470, 612], level)
		eq((r[0] as World).enemies[0].state, "stand", "前から段 %d は飛ばない" % level)
		eq(count(r[1], "block"), 1, "前から段 %d は block" % level)
	# 盾が向こう(右)を向いている = 後ろから殴る: 飛ぶ
	var room := TestFlight.box_room([[470, 612]], "shield", true)
	room["enemies"][0]["facing"] = 1
	room["player_start"] = [400, 640]
	var w := World.new(room, 1)
	run(w, "", 2)
	var ev := run(w, "H", B.CHARGE_TICKS[1] + 1)
	ev.append_array(run(w, "", 1))
	eq(w.enemies[0].state, "fly", "後ろからは飛ぶ")
	eq(count(ev, "block"), 0, "後ろからは跳ね返さない")
	return true


func test_shield_flyers_front_side_and_top() -> bool:
	# 飛んできた敵: 前からは跳ね返す、上からは通す(FR-16)
	var cases := {"front": [[300, 590], Vector2(1200, -100), "stand"], "top": [[470, 420], Vector2(0, 900), "fly"]}
	for name: String in cases:
		var c: Array = cases[name]
		var room := TestFlight.box_room([c[0]], "light", true)
		room["enemies"].append({"kind": "shield", "pos": [470, 612], "facing": -1})
		var w := World.new(room, 1)
		w.launch(0, c[1])
		run(w, "", 40)
		eq(w.enemies[1].state if w.enemies[1].state != "down" else "fly", c[2], "%s から当てた盾の敵" % name)
	ok(not Flight.repels(_shield(-1), Vector2(0.3, 1.0).normalized(), 900.0), "上からは通す")
	ok(Flight.repels(_shield(-1), Vector2(1, -0.2).normalized(), 900.0), "前からは跳ね返す")
	ok(not Flight.repels(_shield(-1), Vector2(-1, -0.2).normalized(), 900.0), "後ろからは通す")
	return true


func test_shield_hit_from_air_down_passes() -> bool:
	# 盾が自分の方(左)を向いている。跳んで空中で「下」「前斜め下」の溜め 1: どちらも上からなので通って飛ぶ(FR-16)
	var hold := {"D": 60, "DR": 70}  # 跳んで溜め、落ちてくる途中で盾の上に当たる tick
	for keys: String in hold:
		var room := TestFlight.box_room([[470, 612]], "shield", true)
		room["player_start"] = [450, 640]
		var w := World.new(room, 1)
		run(w, "", 2)
		var ev := run(w, "JH", hold[keys])
		ev.append_array(run(w, "J" + keys, 1))  # 空中で離す
		ok(first(ev, "hit") > 0, "%s: 当たる" % keys)
		eq(count(ev, "block"), 0, "%s: 上からは跳ね返さない" % keys)
		ok(w.enemies[0].state == "fly" or w.enemies[0].state == "down", "%s: 飛ぶ" % keys)
	ok(not Flight.repels(_shield(-1), Player.aim_vector("down_front", 1), 900.0), "前斜め下(45 度)は上から扱い")
	return true


static func _shield(facing: int) -> Flight.Body:
	var b := Flight.Body.new()
	b.kind = "shield"
	b.facing = facing
	return b


func test_shield_turns_after_delay() -> bool:
	# 自分が後ろへ回っても、SHIELD_TURN_TICKS の間は向き直らない(その間に後ろから殴れる)
	var room := TestFlight.box_room([[600, 612]], "shield", false)
	room["player_start"] = [700, 640]
	var w := World.new(room, 1)
	run(w, "", B.SHIELD_TURN_TICKS - 1)
	eq(w.enemies[0].facing, -1, "まだ向き直らない")
	run(w, "", 1)
	eq(w.enemies[0].facing, 1, "向き直る")
	eq(count(run(w, "", 600), "telegraph"), 0, "盾の敵は攻撃しない")
	return true


## 敵を並べた部屋(passive)。list は [kind, x, y, facing] の列。
static func mixed(list: Array, start: Array = [80, 640]) -> World:
	var room := TestFlight.box_room([], "light", true)
	for e: Array in list:
		room["enemies"].append({"kind": e[0], "pos": [e[1], e[2]], "facing": e[3] if e.size() > 3 else -1})
	room["player_start"] = start
	return World.new(room, 1)


func test_bomb_flying_explodes_and_chains() -> bool:
	# 飛ばした爆発する敵が軽い敵に当たると爆発し、半径の中の敵が外向きに飛ぶ。連鎖に数える(FR-15)
	var w := mixed([["bomb", 300, 590], ["light", 560, 614], ["light", 640, 614], ["light", 1100, 614]])
	w.launch(0, Vector2(1000, -100))
	var ev := run(w, "", 1500)
	eq(count(ev, "explode"), 1, "爆発は 1 回")
	var at := first(ev, "explode")
	var launched := ev.filter(func(te: Array) -> bool: return te[1]["type"] == "launch" and te[0] == at).map(func(te: Array) -> int: return te[1]["id"])
	ok(1 in launched and 2 in launched, "半径の中の 2 体が爆発の tick に飛ぶ: %s" % [launched])
	ok(not 3 in launched, "遠い敵は爆発では飛ばない")
	ok(w.enemies[1].vel.x >= 0.0 or w.enemies[1].state == "down", "外向き")
	var ends := ev.filter(func(te: Array) -> bool: return te[1]["type"] == "chain_end")
	ok(ends.size() == 1 and int(ends[0][1]["count"]) >= 3, "連鎖 3 以上: %s" % [ends])
	eq(count(ev, "player_hurt"), 0, "飛ばした敵の爆発は痛くない(D-7)")
	return true


func test_bomb_explosion_spreads_one_stage_per_tick() -> bool:
	# 爆発に巻き込まれた爆発する敵は、次の tick に爆発する(§10)。ヒットストップの間は世界が止まるので、進んだ tick で数える
	var w := mixed([["bomb", 300, 590], ["bomb", 500, 616], ["light", 640, 614]])
	w.launch(0, Vector2(900, -150))
	var ev: Array = []
	var advanced := {}  # tick → それまでに進んだ(止めでない)tick の数
	var moved := 0
	for i in 400:
		if w.hitstop_left == 0:
			moved += 1
		ev.append_array(run(w, "", 1))
		advanced[w.tick] = moved
	var booms := ev.filter(func(te: Array) -> bool: return te[1]["type"] == "explode")
	eq(booms.size(), 2, "2 回爆発する")
	if booms.size() == 2:
		eq(int(advanced[booms[1][0]]) - int(advanced[booms[0][0]]), 1, "2 つ目は進んだ tick で 1 つ後")
	var light_launch := ev.filter(func(te: Array) -> bool: return te[1]["type"] == "launch" and te[1]["id"] == 2)
	ok(light_launch.size() == 1 and booms.size() == 2 and light_launch[0][0] == booms[1][0], "軽い敵は 2 つ目の爆発で飛ぶ")
	var ids := {}
	for te: Array in ev:
		if te[1]["type"] == "launch":
			ok(not ids.has(te[1]["id"]), "同じ敵を 2 回数えない(INV-3)")
			ids[te[1]["id"]] = true
	return true


func test_bomb_explosion_heavy_flies_shield_front_blocks() -> bool:
	# 自分は右に置く(盾が自分の方 = 右 = 爆発の方を向いたまま)
	var w := mixed([["bomb", 500, 616], ["heavy", 610, 604], ["shield", 400, 612, 1]], [1100, 640])
	w.launch(0, Vector2(0, -300))
	var ev := run(w, "", 120)
	eq(count(ev, "explode"), 1, "床に落ちて爆発")
	ok(w.enemies[1].state == "fly" or w.enemies[1].state == "down", "重い敵も爆発では飛ぶ(EXPLODE_SPEED ≥ HEAVY_MIN_SPEED)")
	eq(w.enemies[2].state, "stand", "盾の前からの爆発は跳ね返す")
	ok(ev.any(func(te: Array) -> bool: return te[1]["type"] == "block" and te[1]["id"] == 2), "block")
	return true


func test_bomb_weak_hit_floats_no_explode() -> bool:
	var r := punch("bomb", [470, 616], 0)
	var w: World = r[0]
	var ev: Array = r[1]
	eq(w.enemies[0].state, "float", "弱打で浮く")
	ev.append_array(run(w, "", 300))
	eq(w.enemies[0].state, "stand", "着地して立つ")
	eq(count(ev, "explode"), 0, "浮いて着地しても爆発しない(飛んで当たった時だけ)")
	return true


func test_bomb_fuse_near_player_hurts_after_telegraph() -> bool:
	var w := live("bomb", [[640, 616]])
	var ev: Array = []
	while first(ev, "telegraph") < 0 and w.tick < 1200:
		ev.append_array(run(w, "R", 1))
	ok(first(ev, "telegraph") > 0, "近づくと点滅する")
	ev.append_array(run(w, "", B.BOMB_WINDUP + 5))
	eq(count(ev, "explode"), 1, "点滅の後に爆発する")
	check_telegraph(ev, "爆発する")
	eq(w.enemies[0].state, "down", "自分で爆発した敵は倒れる")
	return true


func test_bomb_wanders_with_seed() -> bool:
	# うろつきは種つきの乱数(同じ種なら同じ動き、INV-1)
	var xs: Array = []
	for i in 2:
		var w := live("bomb", [[800, 616]], [100, 640])
		run(w, "", 600)
		xs.append(w.enemies[0].pos.x)
	eq(xs[0], xs[1], "同じ種で同じ位置")
	ok(xs[0] != 800.0, "動く")
	return true


func test_floater_hovers_without_gravity() -> bool:
	var w := live("floater", [[700, 400]])
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var ev: Array = []
	for i in B.FLOATER_PERIOD:
		ev.append_array(run(w, "", 1))
		var p: Vector2 = w.enemies[0].pos
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	ok(hi.x - lo.x > float(B.FLOATER_DRIFT[0]), "横に漂う: %s〜%s" % [lo, hi])
	ok(hi.y - lo.y <= 2.0 * float(B.FLOATER_DRIFT[1]) + 0.01 and hi.y < 420.0, "落ちない(重力無し)")
	eq(w.enemies[0].state, "stand", "漂っている")
	eq(count(ev, "telegraph"), 0, "攻撃しない")
	return true


func test_floater_launched_falls_and_downs() -> bool:
	# 溜め打ちで飛ばすと重力が効いて落ち、止まって倒れる
	var w := mixed([["floater", 470, 560]], [400, 640])
	run(w, "", 2)
	var ev := run(w, "H", B.CHARGE_TICKS[1] + 1)
	ev.append_array(run(w, "", 1))
	eq(w.enemies[0].state, "fly", "飛ぶ")
	ev.append_array(run(w, "", 1200))
	eq(w.enemies[0].state, "down", "倒れる")
	ok(w.enemies[0].pos.y > 560.0, "落ちてから倒れる")
	return true


func test_floater_weak_hit_drifts_and_settles_midair() -> bool:
	var w := mixed([["floater", 470, 500]], [400, 640])
	run(w, "", 2)
	run(w, "UH", 2)  # 上へ弱打(上の当たりの円は頭の上)
	run(w, "U", 1)
	var b: Flight.Body = w.enemies[0]
	eq(b.state, "float", "弱打で浮く")
	run(w, "", 240)
	eq(b.state, "stand", "遅くなったら漂い直す(倒れない)")
	ok(b.pos.y < 520.0, "落ちていない: y=%f" % b.pos.y)
	eq(b.home, b.pos, "止まった所を中心にする")
	return true


func test_floater_returns_to_its_height() -> bool:
	# 上へ弱打で浮かせても、漂う中心の高さは置いた所へゆっくり戻る(弱打を重ねて届かない高さに止まらない。Phase 3 の直し)
	var w := live("floater", [[430, 500]], [430, 640])
	var b: Flight.Body = w.enemies[0]
	run(w, "", 2)
	run(w, "UH", 2)
	run(w, "U", 1)
	eq(b.state, "float", "弱打で浮く")
	for i in 240:
		if b.state == "stand":
			break
		run(w, "", 1)
	ok(b.state == "stand" and b.home.y < 500.0 - 50.0, "上で止まって漂う: home.y=%f" % b.home.y)
	var back := ceili((500.0 - b.home.y) / B.FLOATER_RETURN * B.TICK_HZ) + 2
	run(w, "", back)
	eq(b.home.y, 500.0, "%d tick で元の高さへ戻る" % back)
	# 戻った後は地上から上の弱打が届く(中心の真下へ寄って殴る)
	w.player.pos.x = b.pos.x
	var ev := run(w, "UH", 2)
	ev.append_array(run(w, "U", 1))
	eq(count(ev, "hit"), 1, "地上から届く")
	return true


func test_shooter_shoots_after_telegraph_and_bullet_hurts() -> bool:
	var w := live("shooter", [[900, 614]])
	var ev := run(w, "", 400)
	ok(first(ev, "telegraph") > 0 and first(ev, "shot") > first(ev, "telegraph"), "構えてから撃つ")
	eq(first(ev, "shot") - first(ev, "telegraph"), B.SHOOTER_WINDUP, "構えの長さ")
	check_telegraph(ev, "撃つ")
	ok(w.player.hp < B.PLAYER_HP, "弾に当たると体力が減る")
	return true


func test_shooter_backs_away() -> bool:
	var w := live("shooter", [[700, 614]], [500, 640])
	run(w, "", 60)
	ok(w.enemies[0].pos.x > 700.0 + 30.0, "近いと離れる: x=%f" % w.enemies[0].pos.x)
	return true


func test_hit_breaks_bullet() -> bool:
	# 弾は殴ると消える(弱打でも)。打ち返しは無い
	var w := mixed([], [400, 640])
	run(w, "", 2)
	w.bullets.append({"id": 99, "pos": Vector2(470, 600), "vel": Vector2.ZERO, "t": 0})
	var ev := run(w, "H", 2)
	ev.append_array(run(w, "", 1))
	eq(w.bullets.size(), 0, "弾が消える")
	eq(count(ev, "bullet_break"), 1, "bullet_break")
	eq(count(ev, "player_hurt"), 0, "当たらない")
	return true


func test_bullet_dies_on_wall_and_passes_when_invuln() -> bool:
	var w := mixed([], [400, 640])
	w.bullets.append({"id": 1, "pos": Vector2(100, 300), "vel": Vector2(-360, 0), "t": 0})
	run(w, "", 60)
	eq(w.bullets.size(), 0, "壁で消える")
	w.player.invuln = 60
	w.bullets.append({"id": 2, "pos": Vector2(300, 590), "vel": Vector2(360, 0), "t": 0})
	var ev := run(w, "", 50)
	eq(count(ev, "player_hurt"), 0, "無敵の間は当たらない")
	ok(w.bullets.size() == 1 and w.bullets[0]["pos"].x > 420.0, "抜けて進む")
	return true
