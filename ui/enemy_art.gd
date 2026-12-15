# 敵とボスのシートの絵(Phase 5。Blender の台本 art_src/enemy_*.py・boss_*.py): core の状態(state・act)から動きを選び、足元の点(= 体の円の中心)で描く。
# 飛んでいる敵は進む向きへ回し、後ろへ速さの線を引く(白い光を切ったら線は引かない)。倒れた敵は薄れて縮む。
# 描くだけで、位置・速さ・状態は snapshot の値(INV-2)。当たりの大きさは core の r で、絵は台本で当たりに合わせてある(INV-5)。
extends RefCounted

const B := preload("res://core/balance.gd")
const Sprites := preload("res://ui/sprites.gd")
const KINDS := ["light", "heavy", "shield", "bomb", "floater", "shooter", "boss_1", "boss_2", "boss_3", "boss_4"]
const STATES := ["stand", "float", "fly", "down"]
const HURTS_BODY := ["attack", "drop"]  # ボスの体が痛い act(突進・落下)。この間は被弾の姿より攻撃の絵(room_view の輪と同じ act)
const ACTS := ["", "walk", "windup", "attack", "rest", "hover", "jump", "drop", "low", "rise"]  # core が使う act の全部(テストが見る)

# 色が入れ替わって点滅する動き(爆発する敵の構え: 予兆の色 2 コマ・普段の色 2 コマ)は、シートの 12 コマ/秒(1 秒に 3 回)より遅く流す。
# 光に弱い人のために 1 秒に 3 回から離す(0.5.2。8 コマ/秒で 1 秒に 2 回。構えは 0.7 秒あるので予兆の色は必ず出る)
const BLINKS := {"bomb": "windup"}
const BLINK_FPS := 8.0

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
## hurt はボスが被弾した直後(fx.hurt)。被弾の姿は倒れた・構え(予兆)・体が痛い間(突進・落下の act)より後回し(危ない絵は隠さない)。
## attack はボスが構えている攻撃(room_view が snapshot に足す)。ボスの構えは攻撃ごとの絵 windup_<攻撃>。
func anim_of(kind: String, state: String, act: String, hurt: bool = false, attack: String = "") -> String:
	if not sheets.has(kind):
		return ""
	var frames: SpriteFrames = sheets[kind]["frames"]
	var want := wanted(state, act)
	if want == "windup" and B.BOSS.has(kind):
		want = "windup_" + windup_attack(kind, attack)
	var danger := state == "stand" and act in HURTS_BODY
	if hurt and not danger and want != "down" and not want.begins_with("windup") and frames.has_animation("hurt"):
		return "hurt"
	return want if frames.has_animation(want) else "idle"


## ボスの構えの絵に使う攻撃: pattern にある攻撃ならそれ、知らない・空なら pattern の最初(窓なしの試しの偽の敵など)。
static func windup_attack(kind: String, attack: String) -> String:
	var pattern: Array = B.BOSS[kind]["pattern"]
	return attack if attack in pattern else str(pattern[0])


## 繰り返しのコマ。id でずらして、同じ種類が並んでも揃って動かない。
func frame_of(kind: String, anim: String, now: int, id: int) -> int:
	var frames: SpriteFrames = sheets[kind]["frames"]
	var n := frames.get_frame_count(anim)
	var fps := BLINK_FPS if BLINKS.get(kind, "") == anim else frames.get_animation_speed(anim)
	return int(float(now + id * 137) * fps / 1000.0) % n


## 回す角度(ラジアン)。飛んでいる間だけ、横の速さの向きへ回る。
static func spin_of(e: Dictionary, now: int) -> float:
	if e["state"] != "fly":
		return 0.0
	var vx: float = e["vel"][0]
	return deg_to_rad(B.FLY_SPIN_DEG) * float(now) / 1000.0 * (1.0 if vx >= 0.0 else -1.0)


## e(snapshot の敵 1 つ)を描く。シートが無ければ偽(呼ぶ側が形だけの絵で描く)。alpha・shrink は倒れて消える間の薄さと縮み。
## flash_on は設定の白い光。切っていれば速さの線(白い線が出ては消える)も引かない。hurt はボスの被弾の姿(anim_of)。
func draw(canvas: CanvasItem, e: Dictionary, now: int, alpha: float, shrink: float, flash_on: bool = true, hurt: bool = false) -> bool:
	var kind: String = e["kind"]
	var anim := anim_of(kind, e["state"], e["act"], hurt, str(e.get("attack", "")))
	if anim == "":
		return false
	var s: Dictionary = sheets[kind]
	var c := Vector2(e["pos"][0], e["pos"][1])
	for seg: Array in streak_lines(e, c, alpha, flash_on):
		canvas.draw_line(seg[0], seg[1], seg[2], 4.0, true)
	var i := frame_of(kind, anim, now, int(e["id"]))
	var tex := (s["frames"] as SpriteFrames).get_frame_texture(anim, i)
	var pivot: Vector2 = s["pivots"][anim][i]
	var k := float(s["scale"]) * (1.0 - B.DOWN_SHRINK * shrink)
	canvas.draw_set_transform(c, spin_of(e, now), Vector2(k * (-1.0 if int(e["facing"]) < 0 else 1.0), k))
	canvas.draw_texture(tex, -pivot, Color(1, 1, 1, alpha))
	canvas.draw_set_transform(Vector2.ZERO)
	return true


## 飛んでいる敵の後ろの速さの線 [[始め, 終わり, 色], ...](進む向きと逆へ。速いほど長い)。白い線が出ては消えるので、
## 白い光を切っていれば引かない(INV-7。飛んでいるのは回りと目をつぶった絵で分かる)。
static func streak_lines(e: Dictionary, c: Vector2, alpha: float, flash_on: bool) -> Array:
	var v := Vector2(e["vel"][0], e["vel"][1])
	if not flash_on or e["state"] != "fly" or v.length() < 1.0:
		return []
	var d := v.normalized()
	var side := Vector2(-d.y, d.x)
	var r: float = e["r"]
	var length := clampf(v.length() * B.FLY_STREAK_PER_SPEED, B.FLY_STREAK_LEN[0], B.FLY_STREAK_LEN[1])
	var out: Array = []
	for k in B.FLY_STREAKS:
		var off := side * r * 0.6 * (float(k) - float(B.FLY_STREAKS - 1) / 2.0)
		var a := c - d * (r + 4.0) + off
		out.append([a, a - d * length * (1.0 if k == 1 else 0.7), Color(1, 1, 1, 0.55 * alpha)])
	return out
