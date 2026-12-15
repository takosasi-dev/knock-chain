# シートの絵を足元の点で立たせる AnimatedSprite2D。ノードの位置 = 足元。左向きは flip_h(足元の点も左右を返す)。
# 印(marks)の付いたコマに入ると mark を出す(演出の時刻合わせ用)。
extends AnimatedSprite2D

signal mark(name: String)

var sheet: Dictionary = {}
var frames_seen := 0  # コマが切り替わった回数(--smoke で「動いた」を確かめる)


func setup(data: Dictionary, anim: String, facing: int = 1) -> void:
	sheet = data
	sprite_frames = data["frames"]
	centered = false
	scale = Vector2.ONE * float(data["scale"])
	flip_h = facing < 0
	frame_changed.connect(_on_frame_changed)
	play(anim)
	_place()


## 動きと向きを変える。frame_index を渡すとそのコマから、hold が真ならそのコマで止める(溜めの構え・跳ぶの上がる / 落ちる)。
func show_anim(anim: String, facing: int, frame_index: int = 0, hold: bool = false) -> void:
	flip_h = facing < 0
	if anim != animation or hold != _held:
		play(anim)
		frame = frame_index
		if hold:
			pause()
		_held = hold
	elif hold and frame != frame_index:  # 止めたまま別のコマへ(跳んで上がる → 落ちる)
		frame = frame_index
	_place()


var _held := false


func _on_frame_changed() -> void:
	frames_seen += 1
	_place()
	for m: String in sheet["marks"][animation][frame]:
		mark.emit(m)


func _place() -> void:
	var pivot: Vector2 = sheet["pivots"][animation][frame]
	var size: Vector2 = sheet["size"][animation][frame]
	offset = Vector2(-(size.x - pivot.x) if flip_h else -pivot.x, -pivot.y)
