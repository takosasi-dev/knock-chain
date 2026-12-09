# 飛んでいる敵・浮いている敵の 1 tick の動き(§9.5): 重力・壁と床と天井の反射・敵同士の当たり。物理エンジンは使わない(D-1)。
# 連鎖の数え方・点・ヒットストップは知らない。起きた事を生の出来事の列で返し、world.gd が連鎖と events に直す。
# 軌道と当たりはここと world.gd にだけ書く(§0)。ui は位置を動かさない(INV-2)。
extends RefCounted

const B := preload("res://core/balance.gd")


## 敵 1 体。当たりは円(INV-5。半径は balance)。
class Body:
	var id: int
	var kind: String
	var pos: Vector2
	var vel := Vector2.ZERO
	var r: float
	var state := "stand"  # "stand" | "float" | "fly" | "down"
	var facing := -1
	var bounces := 0
	# 立っている間の動き(enemy_kinds.gd が使う)。act: "" | "walk" | "windup"(予兆)| "attack" | "rest" | "hover"
	var act := ""
	var act_t := 0  # act の残り tick(hover は進んだ tick)
	var home := Vector2.ZERO  # 浮遊の敵が漂う中心
	var origin := Vector2.ZERO  # 置いた所(浮遊の敵は漂う中心の高さをここへゆっくり戻す)
	var turn_t := 0  # 盾の敵が向き直るまでの tick
	var wander := 0  # 爆発する敵のうろつく向き(0 はまだ決めていない)
	# ボスだけが使う(balance の BOSS)
	var hp := 0
	var attack := ""  # 構えている攻撃(pattern の 1 つ)
	var turn := 0  # 次の攻撃が pattern の何番目か


static func is_boss(kind: String) -> bool:
	return B.BOSS.has(kind)


static func radius_of(kind: String) -> float:
	return float(B.BOSS[kind]["r"]) if is_boss(kind) else float(B.ENEMY_RADIUS[kind])


## 来た物を跳ね返すか(§9.6): 重い敵は速さが HEAVY_MIN_SPEED より遅いと飛ばない。盾の敵は前から来た物を跳ね返す(FR-16)。
## dir は来た物の進む向き、speed はその速さ。前 = 盾の向きへ向かって進んでくる。
## 上から = 下向きが 45 度以上(通す。空中からの「前斜め下」の殴りは盾を越える)。
## 殴り(world.gd)・飛んできた敵(下の _hit_bodies)・爆発で同じ決まりを使う。
static func repels(t: Body, dir: Vector2, speed: float) -> bool:
	if is_boss(t.kind):  # ボスは何が来ても飛ばない(D-8。飛んできた敵はボスの面で反射する = §10)
		return true
	if t.kind == "heavy":
		return speed < B.HEAVY_MIN_SPEED
	if t.kind == "shield":
		return dir.x * t.facing < 0.0 and dir.y < absf(dir.x) - 0.001
	return false


## 盾のボス(balance の BOSS の shield)が、from から飛んできた敵を盾で受けるか(削れない)。盾の敵と同じ決まり(前から・上からでない)。
## 向きは位置から見る(当たった時には飛んできた敵の速さはもう跳ね返っている)。
static func shield_blocks(t: Body, from: Vector2) -> bool:
	if not is_boss(t.kind) or not B.BOSS[t.kind].get("shield", false) or from == t.pos:
		return false
	var dir := (t.pos - from).normalized()
	return dir.x * t.facing < 0.0 and dir.y < absf(dir.x) - 0.001


## 床に立っていた敵を飛ばす向きを、少しだけ上へ向ける(床へ向くと数 tick で反射の上限を使い切り、その場で倒れる)。
static func lift(dir: Vector2) -> Vector2:
	return Vector2(dir.x, minf(dir.y, -sin(deg_to_rad(B.LAUNCH_MIN_LIFT_DEG)))).normalized()


## 飛んでいる爆発する敵が何かに当たった: その場で倒れ、爆発を world に知らせる(FR-15。広げるのは world.gd)。
static func _boom(b: Body, out: Array) -> void:
	b.state = "down"
	b.vel = Vector2.ZERO
	out.append({"type": "explode", "id": b.id})
	out.append({"type": "down", "id": b.id})


## 円が長方形のどれかに食い込んでいるか(接しているだけなら偽)。
static func circle_hits(c: Vector2, r: float, rects: Array) -> bool:
	for s: Rect2 in rects:
		var q := Vector2(clampf(c.x, s.position.x, s.end.x), clampf(c.y, s.position.y, s.end.y))
		if c.distance_to(q) < r - 0.5:
			return true
	return false


## 円と箱が重なっているか(自分の当たりの箱と、敵の攻撃・弾・爆発の円)。
static func circle_box(c: Vector2, r: float, box: Rect2) -> bool:
	var q := Vector2(clampf(c.x, box.position.x, box.end.x), clampf(c.y, box.position.y, box.end.y))
	return c.distance_squared_to(q) < r * r


## 円を長方形の外へ押し出す。重なっていなければ Vector2.ZERO、重なっていれば押し出した向き(面の向き)。
static func push_out(b: Body, rect: Rect2) -> Vector2:
	var q := Vector2(clampf(b.pos.x, rect.position.x, rect.end.x), clampf(b.pos.y, rect.position.y, rect.end.y))
	var d := b.pos - q
	var d2 := d.length_squared()
	if d2 >= b.r * b.r:
		return Vector2.ZERO
	if d2 > 0.0:
		var n := d / sqrt(d2)
		b.pos = q + n * b.r
		return n
	# 中心が中に入った: 一番浅い辺から出す
	var left := b.pos.x - rect.position.x
	var right := rect.end.x - b.pos.x
	var top := b.pos.y - rect.position.y
	var bottom := rect.end.y - b.pos.y
	var m := minf(minf(left, right), minf(top, bottom))
	if m == top:
		b.pos.y = rect.position.y - b.r
		return Vector2.UP
	if m == bottom:
		b.pos.y = rect.end.y + b.r
		return Vector2.DOWN
	if m == left:
		b.pos.x = rect.position.x - b.r
		return Vector2.LEFT
	b.pos.x = rect.end.x + b.r
	return Vector2.RIGHT


static func surface_name(n: Vector2) -> String:
	if n.y < -0.5:
		return "floor"
	if n.y > 0.5:
		return "ceiling"
	return "wall"


## 1 tick 進める。bodies は id の小さい順。返す生の出来事:
## {type: "bounce", id, surface} / {type: "down", id} / {type: "land", id} / {type: "collide", a, b, launched: bool, repelled: bool(あれば)}
## {type: "explode", id}(飛んでいる爆発する敵が当たった。続けて同じ id の down が来る)
## launched が真の collide は、立っているか浮いている b が飛び始めた(連鎖に数える候補)。
static func step(bodies: Array, solids: Array) -> Array:
	var out: Array = []
	var movers: Array = bodies.filter(func(b: Body) -> bool: return b.state == "fly" or b.state == "float")
	if movers.is_empty():
		return out
	var fastest := 0.0
	for b: Body in movers:
		if b.kind == "floater" and b.state == "float":  # 浮遊の敵は浮いても重力が無い。遅くなったらその場で漂い直す
			b.vel *= B.FLOATER_DRAG
			if b.vel.length() < B.FLOATER_SETTLE:
				b.state = "stand"
				b.vel = Vector2.ZERO
				b.home = b.pos
				out.append({"type": "land", "id": b.id})
		else:
			b.vel.y += B.G_FLY * B.DT
		fastest = maxf(fastest, b.vel.length())
	# 1 tick に SUBSTEP_PX より長く進む時は割って当たりを見る(§10 すり抜け)
	var n := maxi(1, ceili(fastest * B.DT / B.SUBSTEP_PX))
	var h := B.DT / n
	for _s in n:
		for b: Body in movers:
			if b.state == "fly" or b.state == "float":
				b.pos += b.vel * h
				_hit_solids(b, solids, out)
		_hit_bodies(bodies, out)
	return out


static func _hit_solids(b: Body, solids: Array, out: Array) -> void:
	var sum := Vector2.ZERO
	for rect: Rect2 in solids:
		sum += push_out(b, rect)
	if sum == Vector2.ZERO:
		return
	var nrm := sum.normalized()
	if b.state == "float":
		if nrm.y < -0.5:  # 浮いた敵は着地すると立つ(倒れない。D-4)
			b.state = "stand"
			b.vel = Vector2.ZERO
			b.home = b.pos
			out.append({"type": "land", "id": b.id})
		elif b.vel.dot(nrm) < 0.0:
			b.vel = b.vel.bounce(nrm) * B.RESTITUTION
		return
	if b.vel.dot(nrm) >= 0.0:
		return  # 離れていく向き。押し出すだけ
	if b.kind == "bomb":
		_boom(b, out)
		return
	b.vel = b.vel.bounce(nrm) * B.RESTITUTION
	b.bounces += 1
	out.append({"type": "bounce", "id": b.id, "surface": surface_name(nrm)})
	# 止まる(D-3): 反射の回数を使い切ったか、面に当たった時に遅い
	if b.bounces > B.MAX_BOUNCES or b.vel.length() < B.STOP_SPEED:
		b.state = "down"
		b.vel = Vector2.ZERO
		out.append({"type": "down", "id": b.id})


static func _overlap(a: Body, b: Body) -> bool:
	var rr := a.r + b.r
	return a.pos.distance_squared_to(b.pos) < rr * rr


static func _normal(a: Body, b: Body) -> Vector2:
	var d := b.pos - a.pos
	return d.normalized() if d != Vector2.ZERO else (a.vel.normalized() if a.vel != Vector2.ZERO else Vector2.RIGHT)


static func _hit_bodies(bodies: Array, out: Array) -> void:
	var flyers: Array = bodies.filter(func(b: Body) -> bool: return b.state == "fly")
	if flyers.is_empty():
		return
	# 飛んでいる A が、立っているか浮いている B に当たる(D-5)。同じ B に 2 つ当たったら id の小さい A だけ効かせる(§9.5)
	var launched := {}
	for t: Body in bodies:
		if t.state != "stand" and t.state != "float":
			continue
		for a: Body in flyers:
			if a.state != "fly" or not _overlap(a, t):
				continue
			var nrm := _normal(a, t)
			if a.vel.dot(nrm) <= 0.0:
				continue  # 近づいていない
			if a.kind == "bomb":  # 当てた側が爆発する敵: 爆発で飛ばす(world.gd)
				out.append({"type": "collide", "a": a.id, "b": t.id, "launched": false})
				_boom(a, out)
				break
			if repels(t, a.vel.normalized(), a.vel.length()):  # 飛ばずに A を跳ね返す。反射に数える(INV-4: 往復しても止まる)
				a.vel = a.vel.bounce(nrm) * B.RESTITUTION
				a.bounces += 1
				a.pos = t.pos - nrm * (a.r + t.r)
				out.append({"type": "collide", "a": a.id, "b": t.id, "launched": false, "repelled": true})
				break
			var dir := (a.vel.normalized() * (1.0 - B.NORMAL_MIX) + nrm * B.NORMAL_MIX).normalized()
			if t.state == "stand":
				dir = lift(dir)
			t.vel = dir * a.vel.length() * B.TRANSFER
			t.state = "fly"
			t.bounces = 0
			a.vel *= B.AFTER_HIT
			launched[t.id] = true
			out.append({"type": "collide", "a": a.id, "b": t.id, "launched": true})
			break
	# 飛んでいる同士(§10)。近づいている組だけ当てる(重なったままの 2 体が毎 tick 当たり直して速さが増え続けないように)
	for i in flyers.size():
		var p: Body = flyers[i]
		if p.state != "fly":
			continue
		for j in range(i + 1, flyers.size()):
			var q: Body = flyers[j]
			if q.state != "fly" or launched.has(q.id) or launched.has(p.id) or not _overlap(p, q):
				continue
			var nrm := _normal(p, q)
			var pv := p.vel.dot(nrm)  # p が q へ寄る速さ
			var qv := -q.vel.dot(nrm)  # q が p へ寄る速さ
			if pv + qv <= 0.0:
				continue
			if p.kind == "bomb" or q.kind == "bomb":  # 爆発する敵が混じっていたら、その敵が爆発する
				out.append({"type": "collide", "a": p.id, "b": q.id, "launched": false})
				for x: Body in [p, q]:
					if x.kind == "bomb":
						_boom(x, out)
				break
			if pv > 0.0 and qv > 0.0:  # 互いに当たった: 両方を当てた側として速さを入れ替える。連鎖は増やさない
				var tmp := p.vel
				p.vel = q.vel
				q.vel = tmp
			elif pv > qv:  # すでに飛んでいる敵に当てた: 当たった側の速さに足す。連鎖に数えない(INV-3)
				q.vel += p.vel * B.TRANSFER
				p.vel *= B.AFTER_HIT
			else:
				p.vel += q.vel * B.TRANSFER
				q.vel *= B.AFTER_HIT
			var push := (p.r + q.r - p.pos.distance_to(q.pos)) * 0.5
			p.pos -= nrm * push
			q.pos += nrm * push
			out.append({"type": "collide", "a": p.id, "b": q.id, "launched": false})
