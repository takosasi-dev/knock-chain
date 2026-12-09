# 部屋の画面: 1 部屋を遊ぶ。経った時間ぶん world.step() を回し(1 フレームの上限は balance)、snapshot を描き、events を演出と音に渡す。
# 当たり・位置・連鎖は core だけが決める(INV-2)。時計は自分で持ち、一時停止の間は進めない(演出・失敗の待ち・長押しも止まる)。
# 抜けたら cleared(結果)、読めない部屋は理由を出してから load_failed(INV-8)。体力 0・詰め部屋の失敗・長押しでこの部屋の最初から。
extends Node2D

const B := preload("res://core/balance.gd")
const S := preload("res://core/strings.gd")
const World := preload("res://core/world.gd")
const RoomStore := preload("res://core/room_store.gd")
const Replay := preload("res://core/replay.gd")
const Player := preload("res://core/player.gd")
const Flight := preload("res://core/flight.gd")
const Sprites := preload("res://ui/sprites.gd")
const Actor := preload("res://ui/actor.gd")
const Kit := preload("res://ui/kit.gd")
const Fx := preload("res://ui/fx.gd")
const Sfx := preload("res://audio/sfx.gd")

signal cleared(info: Dictionary)  # room_clear の event に id を足した物
signal load_failed(room_id: String)
signal event_seen(e: Dictionary)  # --smoke が数える

var room_id := ""
var world: World
var snap: Dictionary = {}
var fx := Fx.new()
var sfx: Sfx
var shake_scale := 1.0
var flash_on := true
var paused := false
var clock := 0  # この画面の時計(ms)。止めている間は進まない
var _clock_f := 0.0
var view := Node2D.new()  # 部屋と敵と自分。揺れはこのノードの位置で出す
var top := Node2D.new()  # 字(揺らさない)
var actor: Actor
var sheet: Dictionary = {}
var hit_mark_frame := 0
var room_error := ""
var smoke := false  # 入力の記録(data/replays)のとおりに遊ぶ
var _inputs: Array = []
var _input_pos := 0
var _acc := 0.0
var _restart_ms := 0.0
var _wait_until := -1  # 抜けた・失敗・読めない時に、次へ進む時刻
var _player_anim := ""


func _ready() -> void:
	add_child(view)
	add_child(top)
	view.draw.connect(_draw_view)
	top.draw.connect(_draw_top)
	sheet = Sprites.load_sheet("player")
	if not sheet.is_empty():
		actor = Actor.new()
		view.add_child(actor)
		actor.setup(sheet, "idle")
		var marks: Array = sheet["marks"]["hit"]
		for i in marks.size():
			if "hit" in marks[i]:
				hit_mark_frame = i


## 部屋を始める。retry が真なら同じ部屋のやり直し(--smoke では記録の続きを流す)。
func start(id: String, retry: bool = false) -> void:
	room_id = id
	_wait_until = -1
	paused = false
	fx = Fx.new()
	fx.shake_scale = shake_scale
	fx.flash_on = flash_on
	var loaded := RoomStore.load_room(id)
	if not loaded["errors"].is_empty():  # INV-8: 読み込まずに理由を出し、区域選択へ戻る
		room_error = "%s\n%s" % [S.ROOM_ERROR, id]
		push_warning("\n".join(loaded["errors"]))
		world = null
		_wait_until = clock + B.ERROR_MS
		return
	room_error = ""
	var rec := Replay.load_replay(id) if smoke else {}
	world = World.new(loaded["room"], int(rec.get("seed", 1)))
	if smoke and not retry:
		_inputs = Replay.expand(rec.get("inputs", []))
		_input_pos = 0
	snap = world.snapshot()


func set_effects(shake: float, flash: bool) -> void:
	shake_scale = shake
	flash_on = flash
	fx.shake_scale = shake
	fx.flash_on = flash


func _read_input() -> Dictionary:
	if smoke:
		var i: Dictionary = _inputs[_input_pos] if _input_pos < _inputs.size() else Replay.input_of("")
		_input_pos += 1
		return i
	var move := int(Input.is_action_pressed("move_right")) - int(Input.is_action_pressed("move_left"))
	var aim := int(Input.is_action_pressed("aim_down")) - int(Input.is_action_pressed("aim_up"))
	return {"move": move, "aim": aim, "jump": Input.is_action_pressed("jump"), "hit": Input.is_action_pressed("hit"),
		"dodge": Input.is_action_pressed("dodge")}


func _process(delta: float) -> void:
	if paused:
		return
	_clock_f += delta * 1000.0  # 端数を貯める(1 フレームが 1 ms より短くても時計が進むように)
	clock = int(_clock_f)
	if world != null and world.state() == "playing":
		var steps := B.MAX_STEPS_PER_FRAME
		if not smoke:
			_acc += delta
			steps = int(_acc * B.TICK_HZ)
			if steps > B.MAX_STEPS_PER_FRAME:  # 長すぎるフレームは打ち切り、残りの時間は捨てる(§10)
				steps = B.MAX_STEPS_PER_FRAME
				_acc = 0.0
			else:
				_acc -= float(steps) / B.TICK_HZ
		for i in steps:
			world.step(_read_input())
			for e: Dictionary in world.events():
				_on_event(e)
			if world.state() != "playing":  # 失敗か抜けたかを出してから次へ(--smoke は待たない)
				_wait_until = clock + (0 if smoke else (B.FAIL_MS if world.state() == "failed" else B.RESULT_DELAY_MS))
				break
		snap = world.snapshot()
		fx.on_chain_count(int(snap["chain"]["count"]), clock)
	if _wait_until >= 0 and clock >= _wait_until:
		_wait_until = -1
		if world == null:
			load_failed.emit(room_id)
			return
		if world.state() == "failed":  # 体力 0・詰め部屋の失敗: 同じ部屋の最初から(FR-18・FR-20)
			start(room_id, true)
		elif world.state() == "cleared":
			var info: Dictionary = _last_clear.duplicate()
			info["id"] = room_id
			cleared.emit(info)
			return
	# やり直し(FR-27): 長押しで今の部屋の最初から
	if not smoke and world != null and Input.is_action_pressed("restart"):
		_restart_ms += delta * 1000.0
		if _restart_ms >= B.RESTART_HOLD_MS:
			_restart_ms = -INF  # 離すまでもう一度は効かない
			start(room_id)
	elif not Input.is_action_pressed("restart"):
		_restart_ms = 0.0
	_update_actor()
	view.position = fx.offset(clock)
	view.queue_redraw()
	top.queue_redraw()


var _last_clear := {}


func _on_event(e: Dictionary) -> void:
	fx.on_event(e, clock)
	event_seen.emit(e)
	match e["type"]:
		"hit":
			sfx.play("smash" if int(e["level"]) > 0 else "tap")
		"launch":
			if int(e["chain_index"]) >= 2:  # 連鎖の段ごとに音程を 1 段上げる(FR-11)
				sfx.play("chain", mini(int(e["chain_index"]) - 2, B.CHAIN_PITCH_MAX))
		"bounce":
			sfx.play("bounce")
		"down":
			sfx.play("pop")
		"chain_end":
			sfx.play("chain_end")
		"door_open":
			sfx.play("door")
		"block":
			sfx.play("block")
		"explode", "boss_stomp":
			sfx.play("boom")
		"boss_hit":
			sfx.play("smash")
		"boss_down":
			sfx.play("chain_end")
		"player_hurt":
			sfx.play("hurt")
		"shot":
			sfx.play("shot")
		"bullet_break":
			sfx.play("tap")
		"telegraph":
			sfx.play("warn")
		"room_fail":
			sfx.play("fail")
		"room_clear":
			_last_clear = e


func _update_actor() -> void:
	if actor == null:
		return
	actor.visible = world != null
	if world == null or snap.is_empty():
		return
	var p: Dictionary = snap["player"]
	actor.position = Vector2(p["pos"][0], p["pos"][1])
	var anim: String = p["anim"]
	var face: int = p["facing"]
	match anim:
		"charge":  # 殴るの構えのコマで止める
			actor.show_anim("hit", face, maxi(hit_mark_frame - 1, 0), true)
		"hit":  # 打ち込みのコマから流す(当たりの時刻は core が決める。絵は合わせるだけ)
			if _player_anim != "hit":
				actor.show_anim("hit", face, hit_mark_frame)
			else:
				actor.show_anim("hit", face, actor.frame)
		"jump", "dodge":  # 跳ぶ・避けるの絵はまだ無い(走るの 1 コマで止める)
			actor.show_anim("run", face, 1, true)
		_:
			actor.show_anim(anim, face)
	var inv: int = p["invuln"]  # 無敵の間は点滅(薄い・普通をくり返す)
	actor.modulate.a = 0.35 if inv > 0 and (inv / B.HURT_BLINK_TICKS) % 2 == 1 else (0.7 if inv > 0 else 1.0)
	_player_anim = anim


func _draw_view() -> void:
	if world == null:
		return
	var now := clock
	for r: Rect2 in RoomStore.solids_of(world.room):
		view.draw_rect(r, Kit.C_SOLID)
		view.draw_rect(Rect2(r.position, Vector2(r.size.x, 4)), Kit.C_SOLID_TOP)
	var door := world.door_rect()
	view.draw_rect(door, Kit.C_DOOR_OPEN if snap["door"]["open"] else Kit.C_DOOR_SHUT)
	view.draw_rect(door, Kit.C_LINE, false, 3.0)
	var lit := fx.flash_ids(now)
	for e: Dictionary in snap["enemies"]:
		if Flight.is_boss(e["kind"]):
			_draw_boss(e, now, int(e["id"]) in lit)
		else:
			_draw_enemy(e, now, int(e["id"]) in lit)
	for bl: Dictionary in snap["bullets"]:
		var bp := Vector2(bl["pos"][0], bl["pos"][1])
		view.draw_circle(bp, B.BULLET_R + 2.0, Kit.C_LINE)
		view.draw_circle(bp, B.BULLET_R, Kit.C_BULLET)
	for ring: Dictionary in fx.boom_rings(now):  # 爆発の輪(半径は core の値)・地響きの床の波・湧いた所の輪
		var rt: float = ring["t"]
		var rp: Vector2 = ring["pos"]
		var rad: float = ring["radius"]
		match ring["kind"]:
			"boom":
				view.draw_arc(rp, rad * (0.4 + 0.6 * rt), 0.0, TAU, 48, Color(Kit.C_BOOM, 1.0 - rt), 10.0 * (1.0 - rt) + 2.0)
			"stomp":
				var fy := rp.y - 4.0
				var w := rad * (0.3 + 0.7 * rt)
				view.draw_line(Vector2(rp.x - w, fy), Vector2(rp.x + w, fy), Color(Kit.C_WARN, 1.0 - rt), 12.0 * (1.0 - rt) + 2.0)
			"spawn":
				view.draw_arc(rp, rad * (1.2 - 0.8 * rt), 0.0, TAU, 32, Color(Kit.C_SPAWN, 1.0 - rt), 4.0)
	var p: Dictionary = snap["player"]
	if int(p["charge_level"]) >= 0:  # 溜めている間、向きの印を前に出す(FR-4)
		var lv: int = p["charge_level"]
		var c := Vector2(p["pos"][0], p["pos"][1] - B.PLAYER_H * 0.5)
		var d := Player.aim_vector(p["aim"], int(p["facing"]))
		var tip := c + d * (70.0 + 18.0 * lv)
		var side := Vector2(-d.y, d.x) * 12.0
		var col: Color = Kit.C_AIM[lv]
		view.draw_line(c + d * 36.0, tip, col, 5.0, true)
		view.draw_colored_polygon(PackedVector2Array([tip + d * 16.0, tip + side, tip - side]), col)


## 形だけの敵(Phase 5 で Blender の絵にする)。種類ごとに色と飾り。予兆の間は「!」と輪(爆発する敵は点滅)。
## 倒れたら目を回して縮み、消える。
func _draw_enemy(e: Dictionary, now: int, lit: bool) -> void:
	var c := Vector2(e["pos"][0], e["pos"][1])
	var r: float = e["r"]
	var a := 1.0
	var kind: String = e["kind"]
	var f: int = e["facing"]
	if e["state"] == "down":
		var t := fx.down_t(int(e["id"]), now)
		if t < 0.0 or t >= 1.0:
			return
		a = 1.0 - t
		r *= 1.0 - 0.4 * t
	var line := Color(Kit.C_LINE, a)
	var body := Color(Kit.C_ENEMY[kind], a)
	var windup: bool = e["act"] == "windup" and e["state"] == "stand"
	if kind == "bomb" and windup and (int(e["act_left"]) / 6) % 2 == 0:  # 点滅(予兆)
		body = Color(Kit.C_WARN, a)
	match kind:  # 体の後ろの飾り
		"heavy":
			for k: int in [-1, 1]:
				var base := c + Vector2(k * r * 0.5, -r * 0.8)
				view.draw_colored_polygon(PackedVector2Array([base + Vector2(-8, 4), base + Vector2(8, 4), base + Vector2(k * 6, -18)]), Color(Kit.C_HORN, a))
		"floater":
			for k: int in [-1, 1]:
				view.draw_circle(c + Vector2(k * r * 1.05, -r * 0.3 + sin(now * 0.02) * 4.0), r * 0.42, Color(Kit.C_EYE_WHITE, a * 0.8))
		"shooter":
			view.draw_rect(Rect2(c + Vector2(f * r * 0.6 - (0.0 if f > 0 else r * 0.9), -6), Vector2(r * 0.9, 12)), line)
		"bomb":
			view.draw_line(c + Vector2(0, -r), c + Vector2(6, -r - 12), line, 3.0)
			view.draw_circle(c + Vector2(6, -r - 14), 4.0, Color(Kit.C_FUSE, a))
	view.draw_circle(c, r + 3.0, line)
	view.draw_circle(c, r, body)
	if kind == "shield":  # 盾(前)
		view.draw_rect(Rect2(c + Vector2(f * (r - 2.0) - (0.0 if f > 0 else 12.0), -r * 1.0), Vector2(12, r * 2.0)), Color(Kit.C_SHIELD_PLATE, a))
		view.draw_rect(Rect2(c + Vector2(f * (r - 2.0) - (0.0 if f > 0 else 12.0), -r * 1.0), Vector2(12, r * 2.0)), line, false, 3.0)
	_draw_eyes(c, r, f, e["state"], a, now)
	if lit:  # 白く光る 1 コマ(光を切ったら fx が空を返す。INV-7)
		view.draw_circle(c, r + 3.0, Color(1, 1, 1, 0.9))
	if windup:
		_draw_telegraph(c, r, int(e["act_left"]))
	elif e["act"] == "attack" and e["state"] == "stand":  # 攻撃の当たりが出ている間
		if kind == "light":
			var fist := c + Vector2(f * float(B.LIGHT_PUNCH[0]), 0)
			view.draw_circle(fist, float(B.LIGHT_PUNCH[1]) * 0.5, Kit.C_WARN)
		else:
			view.draw_arc(c, r + 6.0, 0.0, TAU, 32, Kit.C_WARN, 4.0)


func _draw_eyes(c: Vector2, r: float, f: int, state: String, a: float, now: int) -> void:
	for k: int in [-1, 1]:
		var eye := c + Vector2(f * r * 0.35 + k * r * 0.28, -r * 0.2)
		if state == "down":
			view.draw_arc(eye, r * 0.16, now * 0.02, now * 0.02 + 4.5, 10, Color(Kit.C_LINE, a), 2.0)
		elif state == "fly":
			view.draw_line(eye - Vector2(5, 5), eye + Vector2(5, 5), Kit.C_LINE, 3.0)
			view.draw_line(eye - Vector2(5, -5), eye + Vector2(5, -5), Kit.C_LINE, 3.0)
		else:
			view.draw_circle(eye, r * 0.18, Kit.C_EYE_WHITE)
			view.draw_circle(eye + Vector2(f * 2.5, 0), r * 0.09, Kit.C_LINE)


## 予兆(FR-17): 頭の上の「!」と、縮んでいく輪。
func _draw_telegraph(c: Vector2, r: float, left: int) -> void:
	var k := float(left) / 60.0
	view.draw_arc(c, r + 8.0 + 18.0 * clampf(k, 0.0, 1.0), 0.0, TAU, 32, Kit.C_WARN, 3.0)
	view.draw_string_outline(Kit.font(800), c + Vector2(-8, -r - 14), S.TELEGRAPH, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, 6, Kit.C_LINE)
	view.draw_string(Kit.font(800), c + Vector2(-8, -r - 14), S.TELEGRAPH, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Kit.C_WARN)


## ボス(形だけ。Phase 5 で Blender の絵にする): 大きな丸い体に、区域ごとの飾り(冠・筒・兜と盾・羽)。
## 構え(予兆)でしゃがむ、突進と落下は体の輪。盾は向いている側に出す(盾の側から当てても削れない)。
func _draw_boss(e: Dictionary, now: int, lit: bool) -> void:
	var kind: String = e["kind"]
	if kind == "boss_1":
		_draw_boss_1(e, now, lit)
		return
	var c := Vector2(e["pos"][0], e["pos"][1])
	var r: float = e["r"]
	var a := 1.0
	if e["state"] == "down":
		var t := fx.down_t(int(e["id"]), now)
		if t < 0.0 or t >= 1.0:
			return
		a = 1.0 - t
	var f: int = e["facing"]
	var windup: bool = e["act"] == "windup"
	var squash := 0.85 if windup else 1.0
	var cc := c + Vector2(0, r * (1.0 - squash))
	var line := Color(Kit.C_LINE, a)
	match kind:  # 体の後ろの飾り
		"boss_2":  # 頭の上の筒(扇撃ち)
			var base := cc + Vector2(0, -r * squash * 0.8)
			var tip := base + Vector2(f * r * 0.55, -r * 0.55)
			view.draw_line(base, tip, line, r * 0.42 + 6.0)
			view.draw_line(base, tip, Color(Kit.C_BOSS_METAL, a), r * 0.42)
		"boss_4":  # 両脇の羽(宙に浮く)
			var flap := sin(now * 0.012) * r * 0.25
			for k: int in [-1, 1]:
				var wing := PackedVector2Array([cc + Vector2(k * r * 0.7, -r * 0.2), cc + Vector2(k * r * 1.7, -r * 0.9 + flap),
					cc + Vector2(k * r * 1.5, r * 0.1 + flap * 0.5)])
				view.draw_colored_polygon(wing, Color(Kit.C_BOSS_WING, a))
				view.draw_polyline(wing + PackedVector2Array([wing[0]]), line, 3.0)
	view.draw_set_transform(cc, 0.0, Vector2(1.0, squash))
	view.draw_circle(Vector2.ZERO, r + 4.0, line)
	view.draw_circle(Vector2.ZERO, r, Color(Kit.C_BOSS[kind], a))
	view.draw_circle(Vector2(0, r * 0.35), r * 0.55, Color(Kit.C_EYE_WHITE, a * 0.25))
	if kind == "boss_3":  # 兜
		view.draw_arc(Vector2.ZERO, r * 0.92, PI * 1.08, PI * 1.92, 24, Color(Kit.C_BOSS_METAL, a), r * 0.3)
	if lit:
		view.draw_circle(Vector2.ZERO, r + 4.0, Color(1, 1, 1, 0.9))
	view.draw_set_transform(Vector2.ZERO)
	_draw_eyes(cc + Vector2(0, -r * 0.1), r * 0.7, f, e["state"], a, now)
	if kind == "boss_3":  # 前の大きな盾
		var plate := Rect2(cc + Vector2(f * (r - 4.0) - (0.0 if f > 0 else 18.0), -r * 1.1), Vector2(18, r * 2.2))
		view.draw_rect(plate, Color(Kit.C_SHIELD_PLATE, a))
		view.draw_rect(plate, line, false, 4.0)
	if windup:
		_draw_telegraph(cc, r, int(e["act_left"]))
	elif e["act"] in ["attack", "drop"]:
		view.draw_arc(cc, r + 10.0, 0.0, TAU, 48, Kit.C_WARN, 6.0)


## 区域 1 のボス(Phase 3 の形): 大きな丸い体に冠。
func _draw_boss_1(e: Dictionary, now: int, lit: bool) -> void:
	var c := Vector2(e["pos"][0], e["pos"][1])
	var r: float = e["r"]
	var a := 1.0
	if e["state"] == "down":
		var t := fx.down_t(int(e["id"]), now)
		if t < 0.0 or t >= 1.0:
			return
		a = 1.0 - t
	var f: int = e["facing"]
	var windup: bool = e["act"] == "windup"
	var squash := 0.85 if windup else 1.0  # 構えでしゃがむ
	var body := Rect2(c.x - r, c.y + r - 2.0 * r * squash, 2.0 * r, 2.0 * r * squash)
	var cc := body.get_center()
	var crown := PackedVector2Array([cc + Vector2(-r * 0.6, -r * squash * 0.8), cc + Vector2(-r * 0.45, -r * squash * 1.25),
		cc + Vector2(-r * 0.15, -r * squash * 0.95), cc + Vector2(0, -r * squash * 1.35), cc + Vector2(r * 0.15, -r * squash * 0.95),
		cc + Vector2(r * 0.45, -r * squash * 1.25), cc + Vector2(r * 0.6, -r * squash * 0.8)])
	view.draw_colored_polygon(crown, Color(Kit.C_BOSS_CROWN, a))
	view.draw_polyline(crown, Color(Kit.C_LINE, a), 3.0)
	view.draw_set_transform(cc, 0.0, Vector2(1.0, squash))
	view.draw_circle(Vector2.ZERO, r + 4.0, Color(Kit.C_LINE, a))
	view.draw_circle(Vector2.ZERO, r, Color(Kit.C_BOSS["boss_1"], a))
	view.draw_circle(Vector2(0, r * 0.35), r * 0.55, Color(Kit.C_EYE_WHITE, a * 0.25))  # お腹
	if lit:
		view.draw_circle(Vector2.ZERO, r + 4.0, Color(1, 1, 1, 0.9))
	view.draw_set_transform(Vector2.ZERO)
	_draw_eyes(cc + Vector2(0, -r * 0.1), r * 0.7, f, e["state"], a, now)
	if windup:
		_draw_telegraph(cc, r, int(e["act_left"]))
	elif e["act"] == "attack":
		view.draw_arc(cc, r + 10.0, 0.0, TAU, 48, Kit.C_WARN, 6.0)


func _draw_top() -> void:
	var font := Kit.font(700)
	var now := clock
	if room_error != "":
		top.draw_string(font, Vector2(0, 340), room_error, HORIZONTAL_ALIGNMENT_CENTER, B.SCREEN_W, 28, Kit.C_TEXT)
		return
	if world == null:
		return
	top.draw_string(font, Vector2(48, 44), S.HUD_ROOM % world.room["id"], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Kit.C_TEXT)
	var hp: int = snap["player"]["hp"]
	for i in B.PLAYER_HP:  # 体力の丸
		top.draw_circle(Vector2(60 + i * 26, 66), 9.0, Kit.C_HP if i < hp else Kit.C_HP_EMPTY)
	if snap["hits_left"] != null:  # 詰め部屋の残り回数(FR-20)
		top.draw_string(font, Vector2(0, 44), S.HUD_PUZZLE, HORIZONTAL_ALIGNMENT_RIGHT, B.SCREEN_W - 48, 24, Kit.C_TEXT)
		top.draw_string(font, Vector2(0, 76), S.HUD_HITS % int(snap["hits_left"]), HORIZONTAL_ALIGNMENT_RIGHT, B.SCREEN_W - 48, 28, Kit.C_DOOR_OPEN)
	var boss: Variant = snap["boss"]
	var boss_name := ""
	if boss != null:  # ボスの体力(右上)
		boss_name = S.BOSS_NAMES[world.boss().kind]
		var bw := 360.0
		var bx := B.SCREEN_W - 48.0 - bw
		top.draw_string(font, Vector2(bx, 40), S.HUD_BOSS % [boss_name, int(boss["hp"]), int(boss["max"])], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Kit.C_TEXT)
		top.draw_rect(Rect2(bx, 52, bw, 16), Kit.C_HP_EMPTY)
		top.draw_rect(Rect2(bx, 52, bw * float(boss["hp"]) / float(boss["max"]), 16), Kit.C_BOSS[world.boss().kind])
		top.draw_rect(Rect2(bx, 52, bw, 16), Kit.C_LINE, false, 2.0)
	if not fx.fail.is_empty():
		var msg: String = S.FAIL[fx.fail["reason"]]
		top.draw_string_outline(font, Vector2(0, 340), msg, HORIZONTAL_ALIGNMENT_CENTER, B.SCREEN_W, 56, 10, Kit.C_LINE)
		top.draw_string(font, Vector2(0, 340), msg, HORIZONTAL_ALIGNMENT_CENTER, B.SCREEN_W, 56, Kit.C_HP)
	var bt := fx.boss_down_t(now)
	if bt >= 0.0 and boss_name != "":
		var msg := S.BOSS_DOWN % boss_name
		top.draw_string_outline(font, Vector2(0, 200), msg, HORIZONTAL_ALIGNMENT_CENTER, B.SCREEN_W, 60, 12, Kit.C_LINE)
		top.draw_string(font, Vector2(0, 200), msg, HORIZONTAL_ALIGNMENT_CENTER, B.SCREEN_W, 60, Kit.C_DOOR_OPEN)
	var count: int = snap["chain"]["count"]
	if snap["chain"]["active"] and count > 0:
		var size := int(32 * fx.bump(now))
		top.draw_string_outline(font, Vector2(0, 96), S.HUD_CHAIN % count, HORIZONTAL_ALIGNMENT_CENTER, B.SCREEN_W, size, 8, Kit.C_LINE)
		top.draw_string(font, Vector2(0, 96), S.HUD_CHAIN % count, HORIZONTAL_ALIGNMENT_CENTER, B.SCREEN_W, size, Kit.C_TEXT)
	var t := fx.popup_t(now)
	if t >= 0.0:  # 連鎖の合計を 1 回だけ大きく出す(FR-12・D-12)
		var fade := 1.0 if t < 0.7 else 1.0 - (t - 0.7) / 0.3
		var pop := 1.0 + 0.35 * maxf(0.0, 1.0 - t * 6.0)
		var y := 250.0 - 30.0 * t
		var big := int(72 * pop)
		var text := S.POPUP % int(fx.popup["count"])
		top.draw_string_outline(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, B.SCREEN_W, big, 12, Color(Kit.C_LINE, fade))
		top.draw_string(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, B.SCREEN_W, big, Color(Kit.C_DOOR_OPEN, fade))
		var score := S.POPUP_SCORE % int(fx.popup["score"])
		top.draw_string_outline(font, Vector2(0, y + 52), score, HORIZONTAL_ALIGNMENT_CENTER, B.SCREEN_W, 36, 8, Color(Kit.C_LINE, fade))
		top.draw_string(font, Vector2(0, y + 52), score, HORIZONTAL_ALIGNMENT_CENTER, B.SCREEN_W, 36, Color(Kit.C_TEXT, fade))
