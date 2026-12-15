# 手応えの演出(共通 §4・D-12): world.events() を受けて、画面の揺れ(カメラのずれ)・白く光る敵・ボスの被弾の姿・倒れた敵の消え方・連鎖数の跳ね・連鎖の合計の大きな表示・
# 爆発・地響き・湧きの輪、失敗の表示、ボスを倒した表示を持つ(部屋を抜けた時の評価は結果の画面 ui/result.gd)。
# 判定はしない(INV-2)。時間は画面の時計(ms)。揺れ 0 ならずれは常に (0, 0)、光を切ったら光る敵を持たない(INV-7)。
extends RefCounted

const B := preload("res://core/balance.gd")

var shake_scale := 1.0  # 0・0.5・1(B.SHAKE_LEVELS)
var flash_on := true
var flashes := {}  # 敵の id → 光り始めた ms
var downs := {}  # 敵の id → 倒れた ms
var hurts := {}  # ボスの id → 被弾した ms(光の設定に関わらず記録する。被弾の姿は光ではない)
var guards := {}  # 跳ね返した・盾で受けた敵とボスの id → その ms(光の設定に関わらず記録する。小さな盾の印を出す)
var popup := {}  # {count, score, at}。連鎖の合計(1 つの連鎖に 1 回だけ)
var bump_at := -100000  # 連鎖数が増えた ms
var booms: Array = []  # 輪 {kind: boom|stomp|spawn, pos: Vector2, radius, at}
var boss_down_at := -1  # ボスを倒した ms
var fail := {}  # 失敗 {reason, at}
var _shake_at := -100000
var _flash_at := -100000  # 今の白い光が始まった ms
var _shake_amp := 0.0
var _count := 0


func on_event(e: Dictionary, now: int) -> void:
	match e["type"]:
		"hit":
			_flash(int(e["target"]), now)
			if int(e["level"]) > 0:
				_shake(B.SHAKE_HIT, now)
		"collide":
			_flash(int(e["b"]), now)
			_shake(B.SHAKE_COLLIDE, now)
		"down":
			downs[int(e["id"])] = now
		"chain_end":
			popup = {"count": int(e["count"]), "score": int(e["score"]), "at": now}
			_shake(B.SHAKE_CHAIN_END, now)
		"block", "boss_guard":
			_flash(int(e["id"]), now)
			guards[int(e["id"])] = now
		"explode":
			booms.append({"kind": "boom", "pos": Vector2(e["pos"][0], e["pos"][1]), "radius": float(e["radius"]), "at": now})
			_shake(B.SHAKE_EXPLODE, now)
		"boss_stomp":
			booms.append({"kind": "stomp", "pos": Vector2(e["pos"][0], e["floor"]), "radius": float(e["range"]), "at": now})  # pos は床の上
			_shake(B.SHAKE_STOMP, now)
		"spawn":
			booms.append({"kind": "spawn", "pos": Vector2(e["pos"][0], e["pos"][1]), "radius": B.SPAWN_RING, "at": now})
		"boss_hit":
			_flash(int(e["id"]), now)
			hurts[int(e["id"])] = now
			_shake(B.SHAKE_BOSS_HIT, now)
		"boss_down":
			boss_down_at = now
			_shake(B.SHAKE_CHAIN_END, now)
		"player_hurt":
			_shake(B.SHAKE_HURT, now)
		"room_fail":
			fail = {"reason": e["reason"], "at": now}


## いま描く輪 [{kind, pos, radius, t(0〜1)}]。古い物は捨てる。
func boom_rings(now: int) -> Array:
	booms = booms.filter(func(b: Dictionary) -> bool: return now - int(b["at"]) < B.BOOM_MS)
	return booms.map(func(b: Dictionary) -> Dictionary: return {"kind": b["kind"], "pos": b["pos"], "radius": b["radius"],
		"t": float(now - int(b["at"])) / B.BOOM_MS})


## ボスを倒した表示の進み(0〜1)。出していなければ -1。
func boss_down_t(now: int) -> float:
	if boss_down_at < 0:
		return -1.0
	var t := float(now - boss_down_at) / B.POPUP_MS
	return t if t < 1.0 else -1.0


## snapshot の連鎖数を見る。増えたら字を跳ねさせる(FR-11)。
func on_chain_count(count: int, now: int) -> void:
	if count > _count:
		bump_at = now
	_count = count


## 白く光らせる。画面全体で、光り始めは FLASH_MIN_GAP_MS より詰めない(連鎖で続けて当たっても 1 秒に 2 回まで)。
## 今の光の間(FLASH_MS)に来た物は同じ 1 回の光に入れる(同じ時刻に光り始める)。
func _flash(id: int, now: int) -> void:
	if not flash_on:
		return
	if now - _flash_at < B.FLASH_MS:
		flashes[id] = _flash_at
	elif now - _flash_at >= B.FLASH_MIN_GAP_MS:
		_flash_at = now
		flashes[id] = now


func _shake(amp: float, now: int) -> void:
	if amp >= _remaining(now):
		_shake_amp = amp
		_shake_at = now


func _remaining(now: int) -> float:
	var t := float(now - _shake_at) / B.SHAKE_MS
	return 0.0 if t >= 1.0 or t < 0.0 else _shake_amp * (1.0 - t)


## カメラのずれ(px)。揺れ 0 なら必ず (0, 0)(INV-7)。
func offset(now: int) -> Vector2:
	if shake_scale <= 0.0:
		return Vector2.ZERO
	var a := _remaining(now) * shake_scale
	if a <= 0.0:
		return Vector2.ZERO
	return Vector2(sin(now * 0.091) * a, cos(now * 0.127) * a).round()


## いま白く光らせる敵の id。光を切っていれば空(INV-7)。
func flash_ids(now: int) -> Array:
	if not flash_on:
		return []
	return flashes.keys().filter(func(id: int) -> bool: return now - int(flashes[id]) < B.FLASH_MS)


## 跳ね返した・盾で受けた印の進み(0〜1)。出していなければ -1。光を切っていても出す。
func guard_t(id: int, now: int) -> float:
	if not guards.has(id):
		return -1.0
	var t := float(now - int(guards[id])) / B.GUARD_MARK_MS
	return t if t >= 0.0 and t < 1.0 else -1.0


## ボスが被弾の姿でいるか(被弾から BOSS_HURT_MS の間)。光を切っていても真になる。
func hurt(id: int, now: int) -> bool:
	return hurts.has(id) and now - int(hurts[id]) < B.BOSS_HURT_MS


## 倒れた敵の消え具合(0 = 倒れた直後、1 = 消えた)。倒れていなければ -1。
func down_t(id: int, now: int) -> float:
	if not downs.has(id):
		return -1.0
	return clampf(float(now - int(downs[id])) / B.DOWN_FADE_MS, 0.0, 1.0)


## 字の跳ね(1 が普段)。
func bump(now: int) -> float:
	var t := float(now - bump_at) / B.BUMP_MS
	return 1.0 if t < 0.0 or t >= 1.0 else 1.0 + B.BUMP_SCALE * (1.0 - t) * (1.0 - t)


## 連鎖の合計の表示の進み(0〜1)。出していなければ -1。
func popup_t(now: int) -> float:
	if popup.is_empty():
		return -1.0
	var t := float(now - int(popup["at"])) / B.POPUP_MS
	return t if t < 1.0 else -1.0
