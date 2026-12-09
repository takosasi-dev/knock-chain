# 1 部屋の全状態と step()(§9.2): 自分・敵・飛んでいる物・連鎖・ヒットストップ・被弾・弾・爆発・詰め部屋・ボスと湧き・扉と評価。core は ui を知らない。
# 敵を飛ばす入口は launch() 1 つ(自分の溜め打ちもテストもここを通す)。軌道と当たりは flight.gd、連鎖は chain.gd。
# 同じ部屋・同じ種・同じ入力の列なら snapshot は毎回同じ(INV-1)。押した・離したは前の tick と比べて core が決める。
extends RefCounted

const B := preload("res://core/balance.gd")
const Rng := preload("res://core/rng.gd")
const Flight := preload("res://core/flight.gd")
const Chain := preload("res://core/chain.gd")
const Player := preload("res://core/player.gd")
const RoomStore := preload("res://core/room_store.gd")
const EnemyKinds := preload("res://core/enemy_kinds.gd")
const Grade := preload("res://core/grade.gd")

const BUTTONS := ["jump", "hit", "dodge"]

var room: Dictionary
var rng: Rng  # 敵の動きの乱れ(爆発する敵のうろつき)だけが使う
var passive := false  # 敵が歩かず攻撃しない部屋(room の passive か、詰め部屋 = D-10)
var tick := 0
var hitstop_left := 0
var player: Player
var enemies: Array = []  # Flight.Body、id の小さい順
var solids: Array = []  # 部屋の壁と床 + 画面の枠の外の見えない壁
var chain := Chain.new()
var max_chain := 0
var hurt_count := 0  # 被弾の回数(評価 §9.8)
var hits_left := -1  # 詰め部屋の残りの殴れる回数(FR-20)。詰め部屋でなければ -1
var door_open := false
var _state := "playing"
var _events: Array = []
var _prev := {"jump": false, "hit": false, "dodge": false}
var _latched := {}  # ヒットストップの間に押した・離した(明けた tick に効かせる。§10)
var bullets: Array = []  # 撃つ敵の弾 {id, pos: Vector2, vel: Vector2, t}
var _bullet_seq := 0
var _pending_booms: Array = []  # 爆発で飛ばされた爆発する敵の id。次の tick に爆発する(§10: 1 tick に 1 段ずつ広げる)
var _aim_now := 0  # 溜めている間の向きの印(FR-4)のため、今の方向入力を覚える
var _move_now := 0
# ボスの部屋(FR-21): ボスの id(いなければ -1)と、waves から雑魚を湧かせる順番と最後に湧かせた tick
var boss_id := -1
var _wave_i := 0
var _last_spawn := 0


func _init(room_doc: Dictionary, seed_value: int) -> void:
	room = room_doc
	rng = Rng.new(seed_value)
	passive = bool(room.get("passive", false)) or room["kind"] == "puzzle"
	if room["kind"] == "puzzle":
		hits_left = int(room["hits_limit"])
	solids = RoomStore.solids_of(room) + RoomStore.border_solids()
	player = Player.new(Vector2(room["player_start"][0], room["player_start"][1]))
	for en: Dictionary in room["enemies"]:
		var b := _add_body(en)
		if Flight.is_boss(b.kind):
			boss_id = b.id
			b.hp = int(B.BOSS[b.kind]["hp"])


## 敵を 1 体足す(部屋の最初と、ボスの部屋で湧かせる時)。id は配列の添字。倒れた敵も消さない(id がずれないように)。
func _add_body(en: Dictionary) -> Flight.Body:
	var b := Flight.Body.new()
	b.id = enemies.size()
	b.kind = en["kind"]
	b.pos = Vector2(en["pos"][0], en["pos"][1])
	b.r = Flight.radius_of(b.kind)
	b.facing = int(en.get("facing", -1))
	b.home = b.pos
	b.origin = b.pos
	enemies.append(b)
	return b


func boss() -> Flight.Body:
	return enemies[boss_id] if boss_id >= 0 else null


func state() -> String:
	return _state


func events() -> Array:
	var out := _events
	_events = []
	return out


func step(input: Dictionary) -> void:
	tick += 1
	_aim_now = int(input["aim"])
	_move_now = int(input["move"])
	var edges := {}
	for k: String in BUTTONS:
		var now := bool(input[k])
		edges[k + "_pressed"] = now and not _prev[k]
		edges[k + "_released"] = not now and _prev[k]
		_prev[k] = now
	if _state != "playing":
		return
	if hitstop_left > 0:  # 止めの間は進めない。押した・離したは貯める(溜めも進まない)
		hitstop_left -= 1
		for k: String in edges:
			_latched[k] = _latched.get(k, false) or edges[k]
		return
	for k: String in _latched:
		edges[k] = edges[k] or _latched[k]
	_latched.clear()

	var shot := player.step(input, edges, solids)
	if not shot.is_empty() and hits_left != 0:  # 詰め部屋で回数を使い切ったら、殴っても何も起きない
		if hits_left > 0:
			hits_left -= 1
		_strike(shot["level"], shot["aim"])
	var pend := _pending_booms
	_pending_booms = []
	for id: int in pend:
		if enemies[id].state != "down":
			_explode(enemies[id], false)
	_apply(Flight.step(enemies, solids))
	_think()
	_spawn()
	_move_bullets()
	if _state != "playing":
		return
	if chain.active and _pending_booms.is_empty() and not enemies.any(func(b: Flight.Body) -> bool: return b.state == "fly"):
		var done := chain.finish()
		_events.append({"type": "chain_end", "count": done["count"], "score": done["score"]})
	if not door_open and enemies.all(func(b: Flight.Body) -> bool: return b.state == "down"):
		door_open = true
		_events.append({"type": "door_open"})
	# 詰め部屋(FR-20): 殴れる回数を使い切り、動いている物が全部止まった時に敵が残っていたら失敗
	if hits_left == 0 and not door_open and hitstop_left == 0 and _pending_booms.is_empty() \
			and not enemies.any(func(b: Flight.Body) -> bool: return b.state == "fly" or b.state == "float"):
		_state = "failed"
		_events.append({"type": "room_fail", "reason": "hits"})
		return
	if door_open and player.box().intersects(door_rect()):
		_state = "cleared"
		_events.append({"type": "room_clear", "grade": Grade.of(room, max_chain, hurt_count), "max_chain": max_chain,
			"hurt": hurt_count, "ticks": tick})


## 立っている敵の動き(enemy_kinds.gd)。痛い円が自分の箱に重なったら被弾。
func _think() -> void:
	var ctx := {"player_pos": player.pos, "solids": solids, "bodies": enemies, "rng": rng, "passive": passive}
	var out: Array = []
	for b: Flight.Body in enemies:
		EnemyKinds.think(b, ctx, out)
	for a: Dictionary in out:
		match a["type"]:
			"telegraph":
				_events.append(a)
			"strike":
				if Flight.circle_box(a["pos"], a["r"], player.box()):
					hurt()
			"fuse":  # 爆発する敵が自分のそばで爆発した(自分が痛い)
				_explode(enemies[a["id"]], true)
			"shoot":
				_bullet_seq += 1
				bullets.append({"id": _bullet_seq, "pos": a["pos"], "vel": a["vel"], "t": 0})
				_events.append({"type": "shot", "id": _bullet_seq, "by": a["id"]})
			"stomp":
				_stomp(a)


## ボスの地響き: 同じ床に立っている自分が横 range 以内なら痛い。同じ床に立っている雑魚は浮く(倒れない。D-4 の弱打と同じ浮き)。
func _stomp(a: Dictionary) -> void:
	var bs := boss()
	var floor_y: float = a["pos"].y + bs.r
	var range_x: float = a["range"]
	_events.append({"type": "boss_stomp", "id": a["id"], "pos": _xy(a["pos"]), "range": range_x, "floor": floor_y})
	if player.on_ground and absf(player.pos.y - floor_y) < 2.0 and absf(player.pos.x - a["pos"].x) <= range_x:
		hurt()
	for e: Flight.Body in enemies:
		if e != bs and e.state == "stand" and absf(e.pos.y + e.r - floor_y) < 2.0 and absf(e.pos.x - a["pos"].x) <= range_x:
			e.state = "float"
			e.vel = Vector2(0, -float(a["lift"]))


## ボスの部屋で雑魚を湧かせる(FR-21): 生きている雑魚が min_minions より少なく、前に湧かせてから spawn_gap 経ったら、
## waves の次の 1 体を置く。自分や生きている敵に重なる所なら、その次の場所を見る。
func _spawn() -> void:
	var bs := boss()
	if bs == null or bs.state == "down":
		return
	var p: Dictionary = B.BOSS[bs.kind]
	if tick - _last_spawn < int(p["spawn_gap"]):
		return
	var alive := enemies.filter(func(e: Flight.Body) -> bool: return e != bs and e.state != "down").size()
	if alive >= int(p["min_minions"]) or alive + 1 >= B.MAX_ENEMIES:
		return
	var waves: Array = room["waves"]
	for k in waves.size():  # 順番の場所がふさがっていたら次の場所を見る(全部ふさがっていたら、この tick は待つ)
		var en: Dictionary = waves[(_wave_i + k) % waves.size()]
		var pos := Vector2(en["pos"][0], en["pos"][1])
		var r := Flight.radius_of(en["kind"])
		if pos.distance_to(player.pos + Vector2(0, -B.PLAYER_H / 2.0)) < float(p["spawn_clear"]) + r:
			continue
		if enemies.any(func(e: Flight.Body) -> bool: return e.state != "down" and e.pos.distance_to(pos) < e.r + r):
			continue
		# ponytail: 倒れた敵の場所を使い回さず末尾に足す(ボス戦 1 回で数十体。重くなったら倒れた id を連鎖の外で使い回す)
		var b := _add_body(en)
		b.act = "rest"  # 湧いてすぐは動かない
		b.act_t = int(p["spawn_grace"])
		_wave_i += k + 1
		_last_spawn = tick
		_events.append({"type": "spawn", "id": b.id, "kind": b.kind, "pos": _xy(b.pos)})
		return


## 飛んできた敵がボスに当たった(D-8): 1 減らす。0 になったらボスも残りの雑魚も倒れ、扉が開く(world.step の「全員 down」で開く)。
func _boss_hit(by: int) -> void:
	var bs := boss()
	if bs.state == "down":
		return
	bs.hp -= 1
	_events.append({"type": "boss_hit", "id": bs.id, "by": by, "hp": bs.hp})
	if bs.hp > 0:
		return
	_events.append({"type": "boss_down", "id": bs.id})
	bullets.clear()
	_pending_booms.clear()
	for e: Flight.Body in enemies:
		if e.state == "down":
			continue
		e.state = "down"
		e.vel = Vector2.ZERO
		e.act = ""
		chain.on_down(e.id, e.kind)
		_events.append({"type": "down", "id": e.id})


## 弾(撃つ敵): まっすぐ進む。壁・床・画面の枠に当たるか古くなったら消える。自分に当たったら被弾して消える(無敵の間は抜ける)。
func _move_bullets() -> void:
	var keep: Array = []
	for bl: Dictionary in bullets:
		bl["pos"] += bl["vel"] * B.DT
		bl["t"] += 1
		if bl["t"] > B.BULLET_LIFE or Flight.circle_hits(bl["pos"], B.BULLET_R, solids):
			continue
		if Flight.circle_box(bl["pos"], B.BULLET_R, player.box()) and hurt():
			continue
		keep.append(bl)
	bullets = keep


## 爆発(FR-15): 半径に入った敵を外向きに飛ばす。連鎖の途中なら数える(同じ敵は 1 回だけ。INV-3)。
## 巻き込んだ爆発する敵は次の tick に爆発する。自分が痛いのは、爆発する敵が自分で爆発した時だけ(D-7: 飛ばした敵の爆発は痛くない)。
func _explode(b: Flight.Body, hurts_player: bool) -> void:
	_events.append({"type": "explode", "id": b.id, "pos": _xy(b.pos), "radius": B.EXPLODE_RADIUS})
	if b.state != "down":
		b.state = "down"
		b.vel = Vector2.ZERO
		chain.on_down(b.id, b.kind)
		_events.append({"type": "down", "id": b.id})
	for e: Flight.Body in enemies:
		if e == b or e.state == "down" or e.pos.distance_to(b.pos) >= B.EXPLODE_RADIUS + e.r:
			continue
		var dir := (e.pos - b.pos).normalized() if e.pos != b.pos else Vector2.UP
		if e.state == "stand":
			dir = Flight.lift(dir)
		if Flight.repels(e, dir, B.EXPLODE_SPEED):
			_events.append({"type": "block", "id": e.id})
			continue
		if e.state != "fly":  # すでに飛んでいる敵は反射の回数を戻さない(INV-4)
			e.bounces = 0
		e.state = "fly"
		e.vel = dir * B.EXPLODE_SPEED
		if chain.active:
			_counted(e)
		if e.kind == "bomb" and not e.id in _pending_booms:
			_pending_booms.append(e.id)
	if hurts_player and Flight.circle_box(b.pos, B.EXPLODE_RADIUS, player.box()):
		hurt()


## 被弾(FR-17): 無敵でなければ体力を 1 減らし、短い無敵にする。0 になったら部屋は失敗(FR-18: ui が部屋の最初からやり直す)。
func hurt() -> bool:
	if player.invuln > 0 or _state != "playing":
		return false
	player.hp -= 1
	player.invuln = B.HURT_INVULN
	hurt_count += 1
	_events.append({"type": "player_hurt", "hp": player.hp})
	if player.hp <= 0:
		_state = "failed"
		_events.append({"type": "room_fail", "reason": "hp"})
	return true


func door_rect() -> Rect2:
	return Rect2(float(room["door"][0]) - B.DOOR_W / 2.0, float(room["door"][1]) - B.DOOR_H, B.DOOR_W, B.DOOR_H)


## 殴る(FR-5・FR-6)。当たりの円に入った、立っているか浮いている敵のうち一番近い 1 体に当てる。
func _strike(level: int, aim: String) -> void:
	var a: Array = B.HIT_AREA[aim]
	var center := player.pos + Vector2(float(a[0]) * player.facing, -float(a[1]))
	var keep: Array = []  # 弾は殴ると消える(打ち返しは無い。§9.6)
	for bl: Dictionary in bullets:
		if center.distance_to(bl["pos"]) < float(a[2]) + B.BULLET_R:
			_events.append({"type": "bullet_break", "id": bl["id"]})
		else:
			keep.append(bl)
	bullets = keep
	var best: Flight.Body = null
	var best_d := INF
	for b: Flight.Body in enemies:
		if b.state != "stand" and b.state != "float" or b.id == boss_id:
			continue
		var d := center.distance_to(b.pos)
		if d < float(a[2]) + b.r and d < best_d:
			best = b
			best_d = d
	var bs := boss()  # ボスは、ほかに当たる敵がいない時だけ的にする(雑魚を殴ったつもりが大きいボスに吸われないように)
	if best == null and bs != null and bs.state == "stand" and center.distance_to(bs.pos) < float(a[2]) + bs.r:
		best = bs
	if best == null:
		return
	_events.append({"type": "hit", "by": "player", "target": best.id, "level": level})
	var dir := Player.aim_vector(aim, player.facing)
	if Flight.repels(best, dir, float(B.LAUNCH_SPEED[level])):  # 重い敵に弱い殴り・盾の前から(§9.6)
		_events.append({"type": "block", "id": best.id})
		hitstop_left = maxi(hitstop_left, B.HITSTOP_WEAK)
		return
	if level == 0:  # 弱打は浮かせるだけ。倒さない(D-4)
		best.state = "float"
		best.vel = dir * float(B.LAUNCH_SPEED[0]) + Vector2(0, -B.WEAK_LIFT)
		hitstop_left = maxi(hitstop_left, B.HITSTOP_WEAK)
	else:
		launch(best.id, dir * float(B.LAUNCH_SPEED[level]))


## 敵を飛ばす入口(自分の溜め打ち・テスト)。連鎖に数え(始まっていなければ始める)、launch を出し、止めを入れる。
func launch(id: int, vel: Vector2) -> void:
	var b: Flight.Body = enemies[id]
	b.state = "fly"
	b.vel = vel
	b.bounces = 0
	_counted(b)


func _counted(b: Flight.Body) -> void:
	var stage := chain.add(b.id)
	if stage == 0:
		return
	max_chain = maxi(max_chain, stage)
	_events.append({"type": "launch", "id": b.id, "speed": b.vel.length(), "chain_index": stage})
	hitstop_left = maxi(hitstop_left, mini(B.HITSTOP_CHARGE + B.HITSTOP_PER_STAGE * (stage - 1), B.HITSTOP_MAX))


func _apply(raw: Array) -> void:
	for r: Dictionary in raw:
		match r["type"]:
			"bounce":
				_events.append({"type": "bounce", "id": r["id"], "surface": r["surface"]})
			"collide":
				_events.append({"type": "collide", "a": r["a"], "b": r["b"]})
				if r.get("repelled", false):
					_events.append({"type": "block", "id": r["b"]})
				if r["b"] == boss_id:  # 直撃だけ削る(爆発する敵は当たって爆発する前の直撃で数える)。盾のボスは前からの直撃を受ける
					if Flight.shield_blocks(boss(), enemies[r["a"]].pos):
						_events.append({"type": "boss_guard", "id": boss_id, "by": r["a"]})
					else:
						_boss_hit(r["a"])
				# 連鎖の外(自分で爆発した敵に飛ばされた等)で飛んだ物は数えない(§9.7)。ボスが倒れて一緒に倒れた物も数えない
				if r["launched"] and chain.active and enemies[r["b"]].state != "down":
					_counted(enemies[r["b"]])
			"explode":
				_explode(enemies[r["id"]], false)
			"down":
				var b: Flight.Body = enemies[r["id"]]
				chain.on_down(b.id, b.kind)
				_events.append({"type": "down", "id": b.id})


static func _xy(v: Vector2) -> Array:
	return [v.x, v.y]


## 描くための状態(§9.3)。位置と速さは [x, y] の数(json にしても桁が丸まらない)。
func snapshot() -> Dictionary:
	var list: Array = []
	for b: Flight.Body in enemies:
		list.append({"id": b.id, "kind": b.kind, "pos": _xy(b.pos), "vel": _xy(b.vel), "state": b.state, "facing": b.facing, "r": b.r,
			"act": b.act, "act_left": b.act_t})
	return {
		"tick": tick,
		"hitstop_left": hitstop_left,
		"state": _state,
		"player": {"pos": _xy(player.pos), "vel": _xy(player.vel), "facing": player.facing, "anim": player.anim(),
			"charge_level": player.charge_level(), "hp": player.hp, "invuln": player.invuln,
			"aim": Player.aim_of(_aim_now, _move_now, player.on_ground)},
		"enemies": list,
		"bullets": bullets.map(func(bl: Dictionary) -> Dictionary: return {"id": bl["id"], "pos": _xy(bl["pos"])}),
		"chain": {"active": chain.active, "count": chain.count, "score": chain.score},
		"hits_left": hits_left if hits_left >= 0 else null,  # 詰め部屋だけ
		"boss": {"id": boss_id, "hp": boss().hp, "max": int(B.BOSS[boss().kind]["hp"])} if boss_id >= 0 else null,
		"door": {"pos": room["door"], "open": door_open},
	}

