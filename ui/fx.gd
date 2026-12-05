# 手応えの演出(共通 §4・D-12): world.events() を受けて、画面の揺れ(カメラのずれ)・白く光る敵・倒れた敵の消え方・連鎖数の跳ね・連鎖の合計の大きな表示を持つ。
# 判定はしない(INV-2)。時間は画面の時計(ms)。揺れ 0 ならずれは常に (0, 0)、光を切ったら光る敵を持たない(INV-7)。
extends RefCounted

const B := preload("res://core/balance.gd")

var shake_scale := 1.0  # 0・0.5・1(B.SHAKE_LEVELS)
var flash_on := true
var flashes := {}  # 敵の id → 光り始めた ms
var downs := {}  # 敵の id → 倒れた ms
var popup := {}  # {count, score, at}。連鎖の合計(1 つの連鎖に 1 回だけ)
var bump_at := -100000  # 連鎖数が増えた ms
var _shake_at := -100000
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


## snapshot の連鎖数を見る。増えたら字を跳ねさせる(FR-11)。
func on_chain_count(count: int, now: int) -> void:
	if count > _count:
		bump_at = now
	_count = count


func _flash(id: int, now: int) -> void:
	if flash_on:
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
