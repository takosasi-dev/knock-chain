# 自分の動き(FR-1〜FR-4): 走る・跳ぶ(押す長さで高さ)・避ける(短い無敵の踏み込み)・殴る(押して離す。溜めの段)・殴る向き 5 つ(D-2)。
# 位置は足元(当たりの箱の下の真ん中)。壁と床との当たりは軸ごとに押し戻す。殴りの当たる相手は world が決める。
# step() は、離して殴った tick だけ {level, aim} を返す(それ以外は空)。
extends RefCounted

const B := preload("res://core/balance.gd")

var pos: Vector2
var vel := Vector2.ZERO
var facing := 1
var on_ground := false
var hp := B.PLAYER_HP
var invuln := 0  # 無敵の残り tick
var charging := false
var charge := 0  # 溜めている tick
var recover := 0  # 殴った後の戻り
var dodge_left := 0
var dodge_cool := 0
var _armed := false  # 殴るを押した(戻りの間に押したら、戻り終わってから溜め始める)


func _init(start: Vector2) -> void:
	pos = start


func box() -> Rect2:
	return Rect2(pos.x - B.PLAYER_W / 2.0, pos.y - B.PLAYER_H, B.PLAYER_W, B.PLAYER_H)


static func level_of(ticks: int) -> int:
	var level := 0
	for i in B.CHARGE_TICKS.size():
		if ticks >= B.CHARGE_TICKS[i]:
			level = i
	return level


func charge_level() -> int:
	return level_of(charge) if charging else -1


## 離した時の向き(D-2)。aim: -1 上・1 下。下と前斜め下は空中だけ。
static func aim_of(aim: int, move: int, grounded: bool) -> String:
	if aim < 0:
		return "up_front" if move != 0 else "up"
	if aim > 0 and not grounded:
		return "down_front" if move != 0 else "down"
	return "front"


## 向きの名前と左右から、飛ばす向きの単位ベクトル(画面は y が下向き)。
static func aim_vector(aim: String, face: int) -> Vector2:
	var rad := deg_to_rad(float(B.AIM_DEG[aim]))
	return Vector2(cos(rad) * face, -sin(rad))


func anim() -> String:
	if dodge_left > 0:
		return "dodge"
	if recover > 0:
		return "hit"
	if charging:
		return "charge"
	if not on_ground:
		return "jump"
	if vel.x != 0.0:
		return "run"
	return "idle"


## 1 tick。input は §9.1 の形、edges は {jump_pressed, jump_released, hit_pressed, hit_released, dodge_pressed}。
func step(input: Dictionary, edges: Dictionary, solids: Array) -> Dictionary:
	var move: int = input["move"]
	var shot := {}
	invuln = maxi(invuln - 1, 0)
	recover = maxi(recover - 1, 0)
	if dodge_left > 0:
		dodge_left -= 1
		if dodge_left == 0:
			dodge_cool = B.DODGE_COOLDOWN
	else:
		dodge_cool = maxi(dodge_cool - 1, 0)
	if move != 0 and dodge_left == 0:
		facing = move

	if edges["dodge_pressed"] and dodge_left == 0 and dodge_cool == 0:
		dodge_left = B.DODGE_TICKS
		invuln = maxi(invuln, B.DODGE_TICKS)
		charging = false
		_armed = false

	# 殴る(FR-3): 押して溜め、離して打つ。戻りと踏み込みの間は溜め始めない
	if edges["hit_pressed"]:
		_armed = true
	if _armed and not charging and recover == 0 and dodge_left == 0:
		charging = true
		charge = 0
		_armed = false
	if charging:
		if input["hit"] and not edges["hit_released"]:
			charge += 1
		else:
			shot = {"level": level_of(charge), "aim": aim_of(input["aim"], move, on_ground)}
			charging = false
			charge = 0
			recover = B.HIT_RECOVER
	elif edges["hit_released"]:
		_armed = false

	# 走る・跳ぶ(FR-1)
	if dodge_left > 0:
		vel = Vector2(facing * B.DODGE_SPEED, 0.0)
	else:
		vel.x = move * B.RUN_SPEED * (B.CHARGE_MOVE_MUL if charging else 1.0)
		vel.y = minf(vel.y + B.G_PLAYER * B.DT, B.FALL_MAX)
		if edges["jump_pressed"] and on_ground:
			vel.y = -B.JUMP_SPEED
		elif edges["jump_released"] and vel.y < 0.0:
			vel.y *= B.JUMP_CUT
	_move(solids)
	return shot


func _move(solids: Array) -> void:
	pos.x += vel.x * B.DT
	for r: Rect2 in solids:
		var bx := box()
		if bx.intersects(r):
			pos.x = r.position.x - B.PLAYER_W / 2.0 if vel.x > 0.0 else r.end.x + B.PLAYER_W / 2.0
	pos.y += vel.y * B.DT
	on_ground = false
	for r: Rect2 in solids:
		var bx := box()
		if bx.intersects(r):
			if vel.y >= 0.0:
				pos.y = r.position.y
				on_ground = true
			else:
				pos.y = r.end.y + B.PLAYER_H
			vel.y = 0.0
