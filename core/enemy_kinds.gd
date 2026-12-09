# 敵 6 種とボスの決まり(§9.6): 立っている間の動き(歩く・予兆・攻撃・休み)。予兆は必ず TELEGRAPH_MIN_TICKS 以上出す(FR-17)。
# think() は立っている敵 1 体を 1 tick 動かし、起きた事を out に足す。痛みを実際に与えるのは world.gd。
# 位置と当たりはここと flight.gd・world.gd にだけ書く(§0)。数値は balance.gd。
extends RefCounted

const B := preload("res://core/balance.gd")
const Flight := preload("res://core/flight.gd")
const Rng := preload("res://core/rng.gd")


## 立っている敵の 1 tick。ctx: {player_pos(足元), solids, bodies, rng, passive}。
## out に足す物: {type: "telegraph", id, ticks}(予兆を出し始めた) / {type: "strike", id, pos, r}(この tick に痛い円が出ている)
## / {type: "fuse", id}(爆発する敵の点滅が終わった。world が爆発させる) / {type: "shoot", id, pos, vel}(弾を 1 つ出す)
## / {type: "stomp", id, pos, range, lift}(ボスが地響きで着地した。痛みと雑魚を浮かせるのは world)
static func think(b: Flight.Body, ctx: Dictionary, out: Array) -> void:
	if b.state != "stand":  # 浮く・飛ぶ・倒れたら、予兆も攻撃も取り消す
		b.act = ""
		b.act_t = 0
		return
	var player_pos: Vector2 = ctx["player_pos"]
	var side := 1 if player_pos.x > b.pos.x else -1
	if b.kind == "shield":  # 盾を自分に向ける(歩かず攻撃しない。passive の部屋でも向き直る)
		b.turn_t = 0 if side == b.facing else b.turn_t + 1
		if b.turn_t >= B.SHIELD_TURN_TICKS:
			b.facing = side
			b.turn_t = 0
		return
	if Flight.is_boss(b.kind):
		_boss(b, ctx, side, out)
		return
	if ctx["passive"]:
		b.facing = side
		return
	match b.kind:
		"light":
			_light(b, ctx, side, out)
		"heavy":
			_heavy(b, ctx, side, out)
		"bomb":
			_bomb(b, ctx, out)
		"floater":
			_floater(b, ctx, side)
		"shooter":
			_shooter(b, ctx, side, out)
		_:
			b.facing = side


## 自分と同じ高さか(体の真ん中と敵の中心の差)。
static func same_level(b: Flight.Body, player_pos: Vector2) -> bool:
	return absf(player_pos.y - B.PLAYER_H / 2.0 - b.pos.y) <= B.SAME_LEVEL_DY


static func _windup(b: Flight.Body, ticks: int, out: Array) -> void:
	b.act = "windup"
	b.act_t = ticks
	out.append({"type": "telegraph", "id": b.id, "ticks": ticks})


## 予兆を 1 tick 進める。出し終わったら真。
static func _windup_done(b: Flight.Body) -> bool:
	b.act_t -= 1
	return b.act_t <= 0


## 休みを 1 tick 進める。休み中なら真(この tick は何もしない)。
static func _resting(b: Flight.Body) -> bool:
	if b.act != "rest":
		return false
	b.act_t -= 1
	if b.act_t > 0:
		return true
	b.act = ""
	return false


## 床の上を横に dx 歩く。壁・床の切れ目・ほかの敵に当たるなら歩かずに偽。
static func walk(b: Flight.Body, dx: float, ctx: Dictionary) -> bool:
	var np := b.pos + Vector2(dx, 0)
	var solids: Array = ctx["solids"]
	if Flight.circle_hits(np, b.r, solids):
		return false
	var ground := solids.any(func(s: Rect2) -> bool:
		return absf(s.position.y - (np.y + b.r)) < 1.0 and np.x >= s.position.x and np.x <= s.end.x)
	if not ground:
		return false
	for o: Flight.Body in ctx["bodies"]:
		if o != b and o.state != "down" and np.distance_to(o.pos) < b.r + o.r and np.distance_to(o.pos) < b.pos.distance_to(o.pos):
			return false
	b.pos = np
	return true


## 軽い: 近づいて殴る。届く所で構え(予兆)→ 殴り(当たりが LIGHT_ACTIVE tick 出る)→ 休み。
static func _light(b: Flight.Body, ctx: Dictionary, side: int, out: Array) -> void:
	if b.act == "windup":
		if not _windup_done(b):
			return
		b.act = "attack"
		b.act_t = B.LIGHT_ACTIVE
	if b.act == "attack":
		out.append({"type": "strike", "id": b.id, "pos": b.pos + Vector2(float(B.LIGHT_PUNCH[0]) * b.facing, 0), "r": float(B.LIGHT_PUNCH[1])})
		b.act_t -= 1
		if b.act_t <= 0:
			b.act = "rest"
			b.act_t = B.LIGHT_REST
		return
	if _resting(b):
		return
	b.facing = side
	var player_pos: Vector2 = ctx["player_pos"]
	if absf(player_pos.x - b.pos.x) <= B.LIGHT_REACH and same_level(b, player_pos):
		_windup(b, B.LIGHT_WINDUP, out)
	else:
		b.act = "walk" if walk(b, side * B.LIGHT_WALK * B.DT, ctx) else ""


## 重い: ゆっくり近づき、届く距離で構え(予兆)→ 突進(体が痛い。壁・床の切れ目・ほかの敵で止まる)→ 休み。
static func _heavy(b: Flight.Body, ctx: Dictionary, side: int, out: Array) -> void:
	if b.act == "windup":
		if not _windup_done(b):
			return
		b.act = "attack"
		b.act_t = B.HEAVY_DASH_TICKS
	if b.act == "attack":
		out.append({"type": "strike", "id": b.id, "pos": b.pos, "r": b.r})
		b.act_t -= 1
		if not walk(b, b.facing * B.HEAVY_DASH * B.DT, ctx) or b.act_t <= 0:
			b.act = "rest"
			b.act_t = B.HEAVY_REST
		return
	if _resting(b):
		return
	b.facing = side
	var player_pos: Vector2 = ctx["player_pos"]
	if absf(player_pos.x - b.pos.x) <= B.HEAVY_RANGE and same_level(b, player_pos):
		_windup(b, B.HEAVY_WINDUP, out)
	else:
		b.act = "walk" if walk(b, side * B.HEAVY_WALK * B.DT, ctx) else ""


## 爆発する敵: うろつく(向きは乱数で選び直す)。自分が近づくと点滅(予兆)して、終わったら爆発する(fuse)。
static func _bomb(b: Flight.Body, ctx: Dictionary, out: Array) -> void:
	if b.act == "windup":
		if _windup_done(b):
			out.append({"type": "fuse", "id": b.id})
		return
	var player_pos: Vector2 = ctx["player_pos"]
	if b.pos.distance_to(player_pos + Vector2(0, -B.PLAYER_H / 2.0)) <= B.BOMB_TRIGGER:
		_windup(b, B.BOMB_WINDUP, out)
		return
	if b.act != "walk" or b.act_t <= 0:
		var rng: Rng = ctx["rng"]
		b.wander = 1 if rng.range_int(2) == 0 else -1
		b.act = "walk"
		b.act_t = int(B.BOMB_TURN_TICKS[0]) + rng.range_int(int(B.BOMB_TURN_TICKS[1]) - int(B.BOMB_TURN_TICKS[0]) + 1)
	b.act_t -= 1
	b.facing = b.wander
	if not walk(b, b.wander * B.BOMB_WALK * B.DT, ctx):
		b.wander = -b.wander


## 浮遊: home を中心に横 8 の字に漂う(重力無し。壁に食い込む所へは動かない)。攻撃しない。
## 弱打で浮いて止まった所が中心になるが、その高さは置いた所の高さへゆっくり戻す(弱打を重ねて届かない高さに止まらないように)。
static func _floater(b: Flight.Body, ctx: Dictionary, side: int) -> void:
	b.facing = side
	b.home.y = move_toward(b.home.y, b.origin.y, B.FLOATER_RETURN * B.DT)
	if b.act != "hover":
		b.act = "hover"
		b.act_t = 0
	b.act_t += 1
	var t := TAU * b.act_t / B.FLOATER_PERIOD
	var np := b.home + Vector2(sin(t) * float(B.FLOATER_DRIFT[0]), sin(2.0 * t) * float(B.FLOATER_DRIFT[1]))
	if not Flight.circle_hits(np, b.r, ctx["solids"]):
		b.pos = np


## 撃つ: 近いと離れる方へ歩く。離れたか歩けなければ構え(予兆)→ 自分の体の真ん中へ弾を 1 つ → 休み。
static func _shooter(b: Flight.Body, ctx: Dictionary, side: int, out: Array) -> void:
	var player_pos: Vector2 = ctx["player_pos"]
	if b.act == "windup":
		if not _windup_done(b):
			return
		var from := b.pos + Vector2(b.facing * b.r, 0)
		var aim := (player_pos + Vector2(0, -B.PLAYER_H / 2.0) - from).normalized()
		out.append({"type": "shoot", "id": b.id, "pos": from, "vel": aim * B.BULLET_SPEED})
		b.act = "rest"
		b.act_t = B.SHOOTER_REST
		return
	if _resting(b):
		return
	b.facing = side
	if absf(player_pos.x - b.pos.x) < B.SHOOTER_KEEP and walk(b, -side * B.SHOOTER_WALK * B.DT, ctx):
		b.act = "walk"
		return
	_windup(b, B.SHOOTER_WINDUP, out)


## ボス(balance の BOSS): 自分へ歩く(hover は宙を横に動く)→ 構え(予兆)→ pattern の順に攻撃 → 休み。直接殴っても飛ばない(Flight.repels)。
## 攻撃: stomp(跳んで着地の地響き)・rush(突進)・volley(扇に弾をまとめて撃つ)・drop(宙から落ちて地響き → 床で low の間休む → rise で戻る)。
static func _boss(b: Flight.Body, ctx: Dictionary, side: int, out: Array) -> void:
	var p: Dictionary = B.BOSS[b.kind]
	if b.act == "windup":
		if not _windup_done(b):
			return
		match b.attack:
			"stomp":
				b.act = "jump"
				b.vel = Vector2(0, -float(p["stomp_jump"]))
			"rush":
				b.act = "attack"
				b.act_t = int(p["rush_ticks"])
			"volley":
				_volley(b, ctx, p, out)
				_boss_rest(b, p)
				return
			"drop":
				b.act = "drop"
				b.vel = Vector2.ZERO
	if b.act == "drop":  # 宙から落ちる。落ちている間は体が痛い。床に着いたら地響き
		out.append({"type": "strike", "id": b.id, "pos": b.pos, "r": b.r})
		b.vel.y += B.G_PLAYER * B.DT
		b.pos.y += b.vel.y * B.DT
		var landed := false
		for s: Rect2 in ctx["solids"]:  # 食い込んだ床の上に乗せる
			if s.position.y > b.pos.y - b.r and Flight.circle_hits(b.pos, b.r, [s]):
				b.pos.y = s.position.y - b.r
				landed = true
		if landed:
			b.vel = Vector2.ZERO
			out.append({"type": "stomp", "id": b.id, "pos": b.pos, "range": float(p["stomp_range"]), "lift": float(p["stomp_lift"])})
			b.act = "low"
			b.act_t = int(p["low_ticks"])
		return
	if b.act == "low":  # 床で休む(床の雑魚を当てやすい間)
		b.act_t -= 1
		if b.act_t <= 0:
			b.act = "rise"
		return
	if b.act == "rise":  # 置いた所の高さへ戻る
		b.pos.y = move_toward(b.pos.y, b.origin.y, float(p["rise_speed"]) * B.DT)
		if b.pos.y <= b.origin.y:
			_boss_rest(b, p)
		return
	if b.act == "jump":  # 跳んで、置いた所の高さに着地する(ボスの部屋の床は平ら)
		b.vel.y += B.G_PLAYER * B.DT
		b.pos.y += b.vel.y * B.DT
		if b.pos.y >= b.origin.y:
			b.pos.y = b.origin.y
			b.vel = Vector2.ZERO
			out.append({"type": "stomp", "id": b.id, "pos": b.pos, "range": float(p["stomp_range"]), "lift": float(p["stomp_lift"])})
			_boss_rest(b, p)
		return
	if b.act == "attack":
		out.append({"type": "strike", "id": b.id, "pos": b.pos, "r": b.r})
		b.act_t -= 1
		if not walk(b, b.facing * float(p["rush_speed"]) * B.DT, ctx) or b.act_t <= 0:
			_boss_rest(b, p)
		return
	if _resting(b):
		return
	_boss_face(b, p, side)
	if b.act != "walk":
		b.act = "walk"
		b.act_t = int(p["walk_ticks"])
	b.act_t -= 1
	var player_pos: Vector2 = ctx["player_pos"]
	if p.get("hover", false):  # 宙に浮くボス: 自分の真上へ横に動く(壁に食い込む所へは動かない)
		var dx := clampf(player_pos.x - b.pos.x, -float(p["walk"]) * B.DT, float(p["walk"]) * B.DT)
		if not Flight.circle_hits(b.pos + Vector2(dx, 0), b.r, ctx["solids"]):
			b.pos.x += dx
	elif absf(player_pos.x - b.pos.x) > b.r:
		walk(b, side * float(p["walk"]) * B.DT, ctx)
	if b.act_t <= 0:
		var pattern: Array = p["pattern"]
		b.attack = pattern[b.turn % pattern.size()]
		b.turn += 1
		_windup(b, int(p[b.attack + "_windup"]), out)


## 向き: turn_ticks があるボス(盾)は、自分が後ろへ回ってから turn_ticks 経って向き直る(後ろから当てる間を作る)。無ければすぐ向く。
static func _boss_face(b: Flight.Body, p: Dictionary, side: int) -> void:
	var turn := int(p.get("turn_ticks", 0))
	if turn <= 0:
		b.facing = side
		return
	b.turn_t = 0 if side == b.facing else b.turn_t + 1
	if b.turn_t >= turn:
		b.facing = side
		b.turn_t = 0


## 扇に弾をまとめて撃つ: 自分の体の真ん中へ向けて volley_count 発、volley_spread 度ずつ開く。弾は体の縁から出る。
static func _volley(b: Flight.Body, ctx: Dictionary, p: Dictionary, out: Array) -> void:
	var player_pos: Vector2 = ctx["player_pos"]
	var aim := (player_pos + Vector2(0, -B.PLAYER_H / 2.0) - b.pos).normalized()
	var n := int(p["volley_count"])
	for k in n:
		var dir := aim.rotated(deg_to_rad(float(p["volley_spread"]) * (k - (n - 1) / 2.0)))
		out.append({"type": "shoot", "id": b.id, "pos": b.pos + dir * b.r, "vel": dir * float(p["volley_speed"])})


## 攻撃の後の休み。体力が半分以下なら短い。
static func _boss_rest(b: Flight.Body, p: Dictionary) -> void:
	b.act = "rest"
	b.act_t = int(p["angry_rest"]) if b.hp * 2 <= int(p["hp"]) else int(p["rest"])
