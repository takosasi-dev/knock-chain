# Phase 1 の画面: 部屋 1-1〜1-3 を順に遊ぶ。経った時間ぶん world.step() を回し(1 フレームの上限は balance)、snapshot を描き、events を演出と音に渡す。
# 当たり・位置・連鎖は core だけが決める(INV-2)。扉に入ると次の部屋、やり直しの長押しで今の部屋の最初から。起動引数 --shake=0|half|full・--no-flash。
# --smoke: 1-1〜1-3 を記録(data/replays)のとおり自動で遊び、期待した events が出たら SMOKE_OK と終了コード 0。
extends Node2D

const B := preload("res://core/balance.gd")
const S := preload("res://core/strings.gd")
const World := preload("res://core/world.gd")
const RoomStore := preload("res://core/room_store.gd")
const Replay := preload("res://core/replay.gd")
const Player := preload("res://core/player.gd")
const Sprites := preload("res://ui/sprites.gd")
const Actor := preload("res://ui/actor.gd")
const Kit := preload("res://ui/kit.gd")
const Fx := preload("res://ui/fx.gd")
const Sfx := preload("res://audio/sfx.gd")

# キーボードとゲームパッドの初期の割り当て(§9.1)。[キー, ボタン, 軸, 軸の向き]
const BINDINGS := {
	"move_left": [KEY_A, JOY_BUTTON_DPAD_LEFT, JOY_AXIS_LEFT_X, -1.0],
	"move_right": [KEY_D, JOY_BUTTON_DPAD_RIGHT, JOY_AXIS_LEFT_X, 1.0],
	"aim_up": [KEY_W, JOY_BUTTON_DPAD_UP, JOY_AXIS_LEFT_Y, -1.0],
	"aim_down": [KEY_S, JOY_BUTTON_DPAD_DOWN, JOY_AXIS_LEFT_Y, 1.0],
	"jump": [KEY_SPACE, JOY_BUTTON_A, -1, 0.0],
	"hit": [KEY_J, JOY_BUTTON_X, -1, 0.0],
	"dodge": [KEY_K, JOY_BUTTON_B, -1, 0.0],
	"restart": [KEY_R, JOY_BUTTON_BACK, -1, 0.0],
}

var room_ids: Array = []
var room_index := 0
var world: World
var snap: Dictionary = {}
var fx := Fx.new()
var sfx: Sfx
var view := Node2D.new()  # 部屋と敵と自分。揺れはこのノードの位置で出す
var top := Node2D.new()  # 字(揺らさない)
var actor: Actor
var sheet: Dictionary = {}
var hit_mark_frame := 0
var room_error := ""
var _acc := 0.0
var _restart_ms := 0.0
var _clear_at := -1
var _player_anim := ""
# --smoke
var smoke := false
var _smoke_inputs: Array = []
var _smoke_pos := 0
var _smoke_seen := {"launch": 0, "collide": 0, "down": 0, "door_open": 0, "room_clear": 0}
var _smoke_best_chain := 0
var _draws := 0  # 部屋と字を描いた回数(--smoke で描く所まで通ったかを見る)


static func register_inputs() -> void:
	for action: String in BINDINGS:
		if InputMap.has_action(action):
			continue
		var b: Array = BINDINGS[action]
		InputMap.add_action(action, 0.5)
		var key := InputEventKey.new()
		key.physical_keycode = b[0]
		InputMap.action_add_event(action, key)
		var pad := InputEventJoypadButton.new()
		pad.button_index = b[1]
		InputMap.action_add_event(action, pad)
		if int(b[2]) >= 0:
			var axis := InputEventJoypadMotion.new()
			axis.axis = b[2]
			axis.axis_value = b[3]
			InputMap.action_add_event(action, axis)


func _ready() -> void:
	register_inputs()
	var args := Array(OS.get_cmdline_user_args()) + Array(OS.get_cmdline_args())
	smoke = "--smoke" in args
	for a: String in args:
		if a.begins_with("--shake="):
			fx.shake_scale = float(B.SHAKE_LEVELS.get(a.trim_prefix("--shake="), 1.0))
		elif a == "--no-flash":
			fx.flash_on = false
	sfx = Sfx.new()
	add_child(sfx)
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
	room_ids = RoomStore.list_ids()
	_start_room(0)
	if smoke:
		get_tree().create_timer(B.SMOKE_TIMEOUT_SECONDS).timeout.connect(_smoke_end.bind(false))


func _start_room(index: int) -> void:
	room_index = index
	_clear_at = -1
	fx = _fresh_fx()
	var loaded := RoomStore.load_room(room_ids[index]) if index < room_ids.size() else {"room": {}, "errors": ["?"]}
	if not loaded["errors"].is_empty():  # INV-8: 読み込まずに理由を出す(区域選択は Phase 3。今は出して次の部屋へ)
		room_error = "%s\n%s" % [S.ROOM_ERROR, "\n".join(loaded["errors"])]
		push_warning(room_error)
		world = null
		_clear_at = Time.get_ticks_msec() + 2000
		return
	room_error = ""
	var rec := Replay.load_replay(room_ids[index]) if smoke else {}
	world = World.new(loaded["room"], int(rec.get("seed", 1)))
	if smoke:
		_smoke_inputs = Replay.expand(rec.get("inputs", []))
		_smoke_pos = 0
	snap = world.snapshot()


func _fresh_fx() -> Fx:
	var f := Fx.new()
	f.shake_scale = fx.shake_scale
	f.flash_on = fx.flash_on
	return f


func _read_input() -> Dictionary:
	if smoke:
		var i: Dictionary = _smoke_inputs[_smoke_pos] if _smoke_pos < _smoke_inputs.size() else Replay.input_of("")
		_smoke_pos += 1
		return i
	var move := int(Input.is_action_pressed("move_right")) - int(Input.is_action_pressed("move_left"))
	var aim := int(Input.is_action_pressed("aim_down")) - int(Input.is_action_pressed("aim_up"))
	return {"move": move, "aim": aim, "jump": Input.is_action_pressed("jump"), "hit": Input.is_action_pressed("hit"),
		"dodge": Input.is_action_pressed("dodge")}


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec()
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
				_on_event(e, now)
			if world.state() != "playing":
				_clear_at = now + B.NEXT_ROOM_MS
				break
		snap = world.snapshot()
		fx.on_chain_count(int(snap["chain"]["count"]), now)
	if _clear_at >= 0 and now >= _clear_at:
		if smoke and room_index == room_ids.size() - 1:
			_smoke_end(true)
			return
		_start_room((room_index + 1) % room_ids.size())
	# やり直し(FR-27): 長押しで今の部屋の最初から
	if not smoke and Input.is_action_pressed("restart"):
		_restart_ms += delta * 1000.0
		if _restart_ms >= B.RESTART_HOLD_MS:
			_restart_ms = -INF  # 離すまでもう一度は効かない
			_start_room(room_index)
	elif not Input.is_action_pressed("restart"):
		_restart_ms = 0.0
	_update_actor()
	view.position = fx.offset(now)
	view.queue_redraw()
	top.queue_redraw()


func _on_event(e: Dictionary, now: int) -> void:
	fx.on_event(e, now)
	if _smoke_seen.has(e["type"]):
		_smoke_seen[e["type"]] += 1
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
			_smoke_best_chain = maxi(_smoke_best_chain, int(e["count"]))
			sfx.play("chain_end")
		"door_open":
			sfx.play("door")


func _update_actor() -> void:
	if actor == null or snap.is_empty():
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
		"jump", "dodge":  # Phase 1 は跳ぶ・避けるの絵が無い(走るの 1 コマで止める)
			actor.show_anim("run", face, 1, true)
		_:
			actor.show_anim(anim, face)
	actor.modulate.a = 0.6 if int(p["invuln"]) > 0 else 1.0
	_player_anim = anim


func _draw_view() -> void:
	_draws += 1
	if world == null:
		return
	var now := Time.get_ticks_msec()
	for r: Rect2 in RoomStore.solids_of(world.room):
		view.draw_rect(r, Kit.C_SOLID)
		view.draw_rect(Rect2(r.position, Vector2(r.size.x, 4)), Kit.C_SOLID_TOP)
	var door := world.door_rect()
	view.draw_rect(door, Kit.C_DOOR_OPEN if snap["door"]["open"] else Kit.C_DOOR_SHUT)
	view.draw_rect(door, Kit.C_LINE, false, 3.0)
	var lit := fx.flash_ids(now)
	for e: Dictionary in snap["enemies"]:
		_draw_enemy(e, now, int(e["id"]) in lit)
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


## 形だけの敵(Phase 5 で Blender の絵にする)。倒れたら目を回して縮み、消える。
func _draw_enemy(e: Dictionary, now: int, lit: bool) -> void:
	var c := Vector2(e["pos"][0], e["pos"][1])
	var r: float = e["r"]
	var a := 1.0
	if e["state"] == "down":
		var t := fx.down_t(int(e["id"]), now)
		if t < 0.0 or t >= 1.0:
			return
		a = 1.0 - t
		r *= 1.0 - 0.4 * t
	view.draw_circle(c, r + 3.0, Color(Kit.C_LINE, a))
	view.draw_circle(c, r, Color(Kit.C_LIGHT, a))
	var f: int = e["facing"]
	for k: int in [-1, 1]:
		var eye := c + Vector2(f * r * 0.35 + k * r * 0.28, -r * 0.2)
		if e["state"] == "down":
			view.draw_arc(eye, r * 0.16, now * 0.02, now * 0.02 + 4.5, 10, Color(Kit.C_LINE, a), 2.0)
		elif e["state"] == "fly":
			view.draw_line(eye - Vector2(5, 5), eye + Vector2(5, 5), Kit.C_LINE, 3.0)
			view.draw_line(eye - Vector2(5, -5), eye + Vector2(5, -5), Kit.C_LINE, 3.0)
		else:
			view.draw_circle(eye, r * 0.18, Kit.C_EYE_WHITE)
			view.draw_circle(eye + Vector2(f * 2.5, 0), r * 0.09, Kit.C_LINE)
	if lit:  # 白く光る 1 コマ(光を切ったら fx が空を返す。INV-7)
		view.draw_circle(c, r + 3.0, Color(1, 1, 1, 0.9))


func _draw_top() -> void:
	var font := ThemeDB.fallback_font
	var now := Time.get_ticks_msec()
	if room_error != "":
		top.draw_string(font, Vector2(0, 340), room_error, HORIZONTAL_ALIGNMENT_CENTER, B.SCREEN_W, 26, Kit.C_TEXT)
		return
	if world == null:
		return
	top.draw_string(font, Vector2(48, 44), S.HUD_ROOM % world.room["id"], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Kit.C_TEXT)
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


func _smoke_end(finished: bool) -> void:
	var cleared: int = _smoke_seen["room_clear"]
	print("SMOKE rooms=%d cleared=%d launch=%d collide=%d down=%d door_open=%d best_chain=%d sfx=%d draws=%d" % [room_ids.size(), cleared,
		_smoke_seen["launch"], _smoke_seen["collide"], _smoke_seen["down"], _smoke_seen["door_open"], _smoke_best_chain, sfx.played, _draws])
	var ok: bool = finished and cleared == room_ids.size() and cleared >= 3 and _smoke_best_chain >= 3 and _smoke_seen["collide"] > 0
	if ok:
		print("SMOKE_OK")
	get_tree().quit(0 if ok else 1)
