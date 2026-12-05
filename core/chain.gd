# 連鎖の数え方と点(§9.7)。自分の溜め打ちで敵が飛んだ tick に始まり、飛んでいる物が全部止まった tick に終わる(world が終わりを告げる)。
# 1 つの連鎖で同じ敵を 2 回数えない(INV-3)。点 = 倒した敵ごとに BASE_SCORE[kind] × その敵の連鎖の段。
extends RefCounted

const B := preload("res://core/balance.gd")

var active := false
var count := 0
var score := 0
var _stage := {}  # id → 段(1 から)


## 飛んだ敵を数える。初めてなら段(1 から)を返す。この連鎖ですでに数えた敵なら 0(INV-3)。
func add(id: int) -> int:
	if _stage.has(id):
		return 0
	active = true
	count += 1
	_stage[id] = count
	return count


## 倒れた敵の点を足す。この連鎖で数えていない敵(弱打で浮いて落ちた等)は 0。
func on_down(id: int, kind: String) -> void:
	if _stage.has(id):
		score += int(B.BASE_SCORE[kind]) * int(_stage[id])


## 終わらせて {count, score} を返す。
func finish() -> Dictionary:
	var result := {"count": count, "score": score}
	active = false
	count = 0
	score = 0
	_stage.clear()
	return result
