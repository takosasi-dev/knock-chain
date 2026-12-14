# 敵とボスのシートの絵(Phase 5。Blender の台本 art_src/enemy_*.py・boss_*.py): core の状態(state・act)から動きを選び、足元の点(= 体の円の中心)で描く。
# 飛んでいる敵は進む向きへ回し、後ろへ速さの線を引く(立っている敵と輪郭と動きで見分ける)。倒れた敵は薄れて縮む。
# 描くだけで、位置・速さ・状態は snapshot の値(INV-2)。当たりの大きさは core の r で、絵は台本で当たりに合わせてある(INV-5)。
extends RefCounted

const B := preload("res://core/balance.gd")
const Sprites := preload("res://ui/sprites.gd")
const KINDS := ["light", "heavy", "shield", "bomb", "floater", "shooter", "boss_1", "boss_2", "boss_3", "boss_4"]
const STATES := ["stand", "float", "fly", "down"]
const ACTS := ["", "walk", "windup", "attack", "rest", "hover", "jump", "drop", "low", "rise"]  # core が使う act の全部(テストが見る)

var sheets := {}  # 種類 → シート(Sprites.load_sheet)


func _init() -> void:
	for kind: String in KINDS:
		if not FileAccess.file_exists(Sprites.DIR.path_join(sheet_name(kind) + ".json")):
			continue
		var s := Sprites.load_sheet(sheet_name(kind))
		if not s.is_empty():
			sheets[kind] = s


static func sheet_name(kind: String) -> String:
	return kind if kind.begins_with("boss_") else "enemy_" + kind


## 状態から欲しい動き: 倒れた・飛んでいる・浮いた、立っている間は act(歩く・構え・攻撃。跳ぶ・落ちるも攻撃の絵)。他は待機。
static func wanted(state: String, act: String) -> String:
	match state:
		"down", "fly", "float":
			return state
	match act:
		"walk", "windup":
			return act
		"attack", "jump", "drop":
			return "attack"
	return "idle"


## そのシートにある動き(無い物は待機。盾・浮遊は構えも攻撃も無い)。シートが無ければ ""。
func anim_of(kind: String, state: String, act: String) -> String:
	if not sheets.has(kind):
		return ""
	var frames: SpriteFrames = sheets[kind]["frames"]
	var want := wanted(state, act)
	return want if frames.has_animation(want) else "idle"


## 繰り返しのコマ。id でずらして、同じ種類が並んでも揃って動かない。
func frame_of(kind: String, anim: String, now: int, id: int) -> int:
	var frames: SpriteFrames = sheets[kind]["frames"]
	var n := frames.get_frame_count(anim)
	return int(float(now + id * 137) * frames.get_animation_speed(anim) / 1000.0) % n


## 回す角度(ラジアン)。飛んでいる間だけ、横の速さの向きへ回る。
static func spin_of(e: Dictionary, now: int) -> float:
	if e["state"] != "fly":
		return 0.0
	var vx: float = e["vel"][0]
	return deg_to_rad(B.FLY_SPIN_DEG) * float(now) / 1000.0 * (1.0 if vx >= 0.0 else -1.0)


## e(snapshot の敵 1 つ)を描く。シートが無ければ偽(呼ぶ側が形だけの絵で描く)。alpha・shrink は倒れて消える間の薄さと縮み。
func draw(canvas: CanvasItem, e: Dictionary, now: int, alpha: float, shrink: float) -> bool:
	var kind: String = e["kind"]
	var anim := anim_of(kind, e["state"], e["act"])
	if anim == "":
		return false
	var s: Dictionary = sheets[kind]
	var c := Vector2(e["pos"][0], e["pos"][1])
	if e["state"] == "fly":
		_streaks(canvas, e, c, alpha)
	var i := frame_of(kind, anim, now, int(e["id"]))
	var tex := (s["frames"] as SpriteFrames).get_frame_texture(anim, i)
	var pivot: Vector2 = s["pivots"][anim][i]
	var k := float(s["scale"]) * (1.0 - B.DOWN_SHRINK * shrink)
	canvas.draw_set_transform(c, spin_of(e, now), Vector2(k * (-1.0 if int(e["facing"]) < 0 else 1.0), k))
	canvas.draw_texture(tex, -pivot, Color(1, 1, 1, alpha))
	canvas.draw_set_transform(Vector2.ZERO)
	return true


## 飛んでいる敵の後ろの速さの線(進む向きと逆へ。速いほど長い)。光ではなく線なので、白い光の設定とは別。
static func _streaks(canvas: CanvasItem, e: Dictionary, c: Vector2, alpha: float) -> void:
	var v := Vector2(e["vel"][0], e["vel"][1])
	if v.length() < 1.0:
		return
	var d := v.normalized()
	var side := Vector2(-d.y, d.x)
	var r: float = e["r"]
	var length := clampf(v.length() * B.FLY_STREAK_PER_SPEED, B.FLY_STREAK_LEN[0], B.FLY_STREAK_LEN[1])
	for k in B.FLY_STREAKS:
		var off := side * r * 0.6 * (float(k) - float(B.FLY_STREAKS - 1) / 2.0)
		var a := c - d * (r + 4.0) + off
		canvas.draw_line(a, a - d * length * (1.0 if k == 1 else 0.7), Color(1, 1, 1, 0.55 * alpha), 4.0, true)
