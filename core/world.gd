# 1 部屋の全状態と step()(§9.2): 自分・敵・飛んでいる物・連鎖・ヒットストップ・扉。core は ui を知らない(RefCounted だけ)。
# 敵を飛ばす入口は launch() 1 つ(自分の溜め打ちもテストもここを通す)。軌道と当たりは flight.gd、連鎖は chain.gd。
# 同じ部屋・同じ種・同じ入力の列なら snapshot は毎回同じ(INV-1)。押した・離したは前の tick と比べて core が決める。
extends RefCounted

const B := preload("res://core/balance.gd")
const Rng := preload("res://core/rng.gd")
const Flight := preload("res://core/flight.gd")
const Chain := preload("res://core/chain.gd")
const Player := preload("res://core/player.gd")
const RoomStore := preload("res://core/room_store.gd")

const BUTTONS := ["jump", "hit", "dodge"]

var room: Dictionary
var rng: Rng  # Phase 1 では使わない(敵の動きの乱れは Phase 2)。種は INV-1 の口として持つ
var tick := 0
var hitstop_left := 0
var player: Player
var enemies: Array = []  # Flight.Body、id の小さい順
var solids: Array = []  # 部屋の壁と床 + 画面の枠の外の見えない壁
var chain := Chain.new()
var max_chain := 0
var hurt_count := 0  # Phase 2(被弾)で使う
var door_open := false
var _state := "playing"
var _events: Array = []
var _prev := {"jump": false, "hit": false, "dodge": false}
var _latched := {}  # ヒットストップの間に押した・離した(明けた tick に効かせる。§10)
var _aim_now := 0  # 溜めている間の向きの印(FR-4)のため、今の方向入力を覚える
var _move_now := 0


func _init(room_doc: Dictionary, seed_value: int) -> void:
	room = room_doc
	rng = Rng.new(seed_value)
	solids = RoomStore.solids_of(room) + RoomStore.border_solids()
	player = Player.new(Vector2(room["player_start"][0], room["player_start"][1]))
	var i := 0
	for en: Dictionary in room["enemies"]:
		var b := Flight.Body.new()
		b.id = i
		b.kind = en["kind"]
		b.pos = Vector2(en["pos"][0], en["pos"][1])
		b.r = B.ENEMY_RADIUS[b.kind]
		b.facing = int(en.get("facing", -1))
		enemies.append(b)
		i += 1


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
	if not shot.is_empty():
		_strike(shot["level"], shot["aim"])
	_apply(Flight.step(enemies, solids))
	for b: Flight.Body in enemies:
		if b.state == "stand":
			b.facing = 1 if player.pos.x > b.pos.x else -1
	if chain.active and not enemies.any(func(b: Flight.Body) -> bool: return b.state == "fly"):
		var done := chain.finish()
		_events.append({"type": "chain_end", "count": done["count"], "score": done["score"]})
	if not door_open and enemies.all(func(b: Flight.Body) -> bool: return b.state == "down"):
		door_open = true
		_events.append({"type": "door_open"})
	if door_open and player.box().intersects(door_rect()):
		_state = "cleared"
		_events.append({"type": "room_clear"})  # 評価(grade)は Phase 2


func door_rect() -> Rect2:
	return Rect2(float(room["door"][0]) - B.DOOR_W / 2.0, float(room["door"][1]) - B.DOOR_H, B.DOOR_W, B.DOOR_H)


## 殴る(FR-5・FR-6)。当たりの円に入った、立っているか浮いている敵のうち一番近い 1 体に当てる。
func _strike(level: int, aim: String) -> void:
	var a: Array = B.HIT_AREA[aim]
	var center := player.pos + Vector2(float(a[0]) * player.facing, -float(a[1]))
	var best: Flight.Body = null
	var best_d := INF
	for b: Flight.Body in enemies:
		if b.state != "stand" and b.state != "float":
			continue
		var d := center.distance_to(b.pos)
		if d < float(a[2]) + b.r and d < best_d:
			best = b
			best_d = d
	if best == null:
		return
	_events.append({"type": "hit", "by": "player", "target": best.id, "level": level})
	var dir := Player.aim_vector(aim, player.facing)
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
				if r["launched"]:
					_counted(enemies[r["b"]])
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
		list.append({"id": b.id, "kind": b.kind, "pos": _xy(b.pos), "vel": _xy(b.vel), "state": b.state, "facing": b.facing, "r": b.r})
	return {
		"tick": tick,
		"hitstop_left": hitstop_left,
		"state": _state,
		"player": {"pos": _xy(player.pos), "vel": _xy(player.vel), "facing": player.facing, "anim": player.anim(),
			"charge_level": player.charge_level(), "hp": player.hp, "invuln": player.invuln,
			"aim": Player.aim_of(_aim_now, _move_now, player.on_ground)},
		"enemies": list,
		"chain": {"active": chain.active, "count": chain.count, "score": chain.score},
		"hits_left": null,  # 詰め部屋は Phase 2
		"boss": null,  # ボスは Phase 3・4
		"door": {"pos": room["door"], "open": door_open},
	}

