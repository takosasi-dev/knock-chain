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
const EnemyArt := preload("res://ui/enemy_art.gd")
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
var art := EnemyArt.new()  # 敵とボスのシート
var bg_sheet: Dictionary = {}  # 区域ごとの奥の背景(art_src/bg.py)
var tile_sheet: Dictionary = {}  # 区域ごとの床・壁の模様(art_src/tiles.py)
var door_sheet: Dictionary = {}  # 扉の閉じた・開いた(art_src/door.py)
var bullet_sheet: Dictionary = {}  # 弾(art_src/bullet.py)
var draws := 0  # 部屋を描いた回数(窓なしで全部の絵を描かせる tools/draw_probe.gd と --smoke が数える)
var art_ms := 0.0  # 敵の絵のコマと回りの時計(ms)。ヒットストップの間は進めない(止めの間に飛んでいる敵が回り続けない)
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
	bg_sheet = Sprites.load_sheet("bg")
	tile_sheet = Sprites.load_sheet("tiles")
	door_sheet = Sprites.load_sheet("door")
	bullet_sheet = Sprites.load_sheet("bullet")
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
	snap = take_snapshot()
	queue_redraw()  # 奥の背景は部屋が替わった時だけ描き直す


## world の snapshot に、描くためだけの値を足す: ボスが構えている攻撃(attack。構えの絵を攻撃ごとに描き分ける)。
## core の snapshot(§9.3)には次の攻撃が無いので、ボスの体の attack を読むだけ(core は変えない・判定に使わない)。
func take_snapshot() -> Dictionary:
	var s := world.snapshot()
	var boss := world.boss()
	if boss != null:
		for e: Dictionary in s["enemies"]:
			if int(e["id"]) == boss.id:
				e["attack"] = boss.attack
	return s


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
		snap = take_snapshot()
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
	advance_art_clock(delta)
	_update_actor()
	view.position = fx.offset(clock)
	view.queue_redraw()
	top.queue_redraw()


var _last_clear := {}


func _on_event(e: Dictionary) -> void:
	fx.on_event(e, clock)
	event_seen.emit(e)
	var s := sound_of(e)
	if not s.is_empty():
		sfx.play(s[0], s[1])
	if e["type"] == "room_clear":
		_last_clear = e


## event に鳴らす音 [名前, 半音]。鳴らさない event は空。連鎖は段ごとに音程を 1 段上げ(FR-11)、溜め打ちは段が上がるほど低く重く。
static func sound_of(e: Dictionary) -> Array:
	match e["type"]:
		"hit":
			return ["smash", -B.SMASH_PITCH_STEP * (int(e["level"]) - 1)] if int(e["level"]) > 0 else ["tap", 0]
		"launch":
			return ["chain", mini(int(e["chain_index"]) - 2, B.CHAIN_PITCH_MAX)] if int(e["chain_index"]) >= 2 else []
		"boss_hit":
			return ["smash", 0]
		"boss_down":
			return ["chain_end", 0]
		"explode", "boss_stomp":
			return ["boom", 0]
		"bullet_break":
			return ["tap", 0]
	return [SOUNDS[e["type"]], 0] if SOUNDS.has(e["type"]) else []


const SOUNDS := {"bounce": "bounce", "collide": "bonk", "down": "pop", "chain_end": "chain_end", "door_open": "door", "block": "block",
	"boss_guard": "guard", "player_hurt": "hurt", "shot": "shot", "telegraph": "warn", "spawn": "spawn", "room_fail": "fail",
	"room_clear": "clear"}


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
		"jump":  # 上がる間はコマ 0、落ちる間はコマ 1 で止める
			actor.show_anim("jump", face, jump_frame(float(p["vel"][1])), true)
		_:
			actor.show_anim(anim, face)
	actor.modulate.a = invuln_alpha(int(p["invuln"]))
	_player_anim = anim


## 無敵の残り tick から自分の濃さ: 無敵でなければ 1、無敵の間は薄い・普通を HURT_BLINK_TICKS ずつくり返す(当たった直後が薄い)。
static func invuln_alpha(inv: int) -> float:
	if inv <= 0:
		return 1.0
	return B.HURT_BLINK_ALPHA[((B.HURT_INVULN - inv) / B.HURT_BLINK_TICKS) % 2]


## 跳ぶの絵のコマ: 上がっている間(上向きの速さ)は 0、落ちている間は 1。
static func jump_frame(vel_y: float) -> int:
	return 0 if vel_y < 0.0 else 1


## 連鎖の合計の大きな表示の字の下の線(y)。ボスを倒した後(倒した表示は y = BOSS_DOWN_Y)はその下へずらす(0.5.2。窓で見たら 2 つの字が重なっていた)。
static func popup_y(t: float, under_boss_down: bool) -> float:
	return 250.0 - 30.0 * t + (POPUP_BELOW_BOSS_DOWN if under_boss_down else 0.0)


const BOSS_DOWN_Y := 200.0  # ボスを倒した表示の字の下の線
const POPUP_BELOW_BOSS_DOWN := 110.0


## 奥の背景(区域ごとの 1 枚。揺らさない: このノード自身に描き、揺れる view の下に敷く)。シートが無ければ何も描かない(画面の地の色)。
func _draw() -> void:
	if world == null or bg_sheet.is_empty():
		return
	var area := area_key()
	var frames: SpriteFrames = bg_sheet["frames"]
	if frames.has_animation(area):
		draw_texture(frames.get_frame_texture(area, 0), Vector2.ZERO)


## 敵の絵の時計を進める。core が止めている間(ヒットストップ)は進めない。
func advance_art_clock(delta: float) -> void:
	if int(snap.get("hitstop_left", 0)) == 0:
		art_ms += delta * 1000.0


## 今の部屋の区域の名前(シートの動きの名前 a1〜a4)。
func area_key() -> String:
	return "a" + str(world.room["id"]).split("-")[0]


func _draw_view() -> void:
	if world == null:
		return
	draws += 1
	var now := clock
	for r: Rect2 in RoomStore.solids_of(world.room):
		_draw_solid(r)
	var door := world.door_rect()
	if door_sheet.is_empty():  # シートが無ければ形だけ
		view.draw_rect(door, Kit.C_DOOR_OPEN if snap["door"]["open"] else Kit.C_DOOR_SHUT)
		view.draw_rect(door, Kit.C_LINE, false, 3.0)
	else:  # 扉の絵(art_src/door.py)は扉の当たりの四角をちょうど埋める
		view.draw_texture_rect((door_sheet["frames"] as SpriteFrames).get_frame_texture("open" if snap["door"]["open"] else "shut", 0), door, false)
	var lit := fx.flash_ids(now)
	for e: Dictionary in snap["enemies"]:
		_draw_enemy(e, now, int(e["id"]) in lit)
	for bl: Dictionary in snap["bullets"]:
		var bp := Vector2(bl["pos"][0], bl["pos"][1])
		if bullet_sheet.is_empty():
			view.draw_circle(bp, B.BULLET_R + 2.0, Kit.C_LINE)
			view.draw_circle(bp, B.BULLET_R, Kit.C_BULLET)
			continue
		# 弾の絵(art_src/bullet.py)は回転対称のとげの玉。snapshot に弾の速さは無いので、向きではなく絵の時計で回す
		var k := float(bullet_sheet["scale"])
		view.draw_set_transform(bp, deg_to_rad(B.BULLET_SPIN_DEG) * art_ms / 1000.0, Vector2(k, k))
		view.draw_texture((bullet_sheet["frames"] as SpriteFrames).get_frame_texture("fly", 0), -bullet_sheet["pivots"]["fly"][0])
		view.draw_set_transform(Vector2.ZERO)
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


## 床・壁・段(solids): 区域の模様のシートを左上から並べ(端は切る)、上の縁と輪郭を描く。シートが無ければ平らな色。
func _draw_solid(r: Rect2) -> void:
	var area := area_key()
	var frames: SpriteFrames = tile_sheet["frames"] if not tile_sheet.is_empty() else null
	if frames == null or not frames.has_animation(area):
		view.draw_rect(r, Kit.C_SOLID)
	else:
		var at := frames.get_frame_texture(area, 0) as AtlasTexture
		var k := float(tile_sheet["scale"])
		var step := at.region.size * k  # 画面での 1 枚の大きさ
		var y := 0.0
		while y < r.size.y:
			var x := 0.0
			var h := minf(step.y, r.size.y - y)
			while x < r.size.x:
				var w := minf(step.x, r.size.x - x)
				view.draw_texture_rect_region(at.atlas, Rect2(r.position + Vector2(x, y), Vector2(w, h)),
					Rect2(at.region.position, Vector2(w, h) / k))
				x += step.x
			y += step.y
	view.draw_rect(Rect2(r.position, Vector2(r.size.x, B.SOLID_LIP)), Kit.C_SOLID_LIP.get(area, Kit.C_SOLID_TOP))
	view.draw_rect(r, Kit.C_LINE, false, 2.0)


## 敵とボス: シートの絵(ui/enemy_art.gd)。シートが読めない種類は色の丸だけ。倒れたら目を回して薄れ、縮んで消える。
func _draw_enemy(e: Dictionary, now: int, lit: bool) -> void:
	var c := Vector2(e["pos"][0], e["pos"][1])
	var r: float = e["r"]
	var a := 1.0
	var shrink := 0.0
	if e["state"] == "down":
		var t := fx.down_t(int(e["id"]), now)
		if t < 0.0 or t >= 1.0:
			return
		a = 1.0 - t
		shrink = t
		r *= 1.0 - B.DOWN_SHRINK * t
	if not art.draw(view, e, int(art_ms), a, shrink, flash_on, fx.hurt(int(e["id"]), now)):
		var kind: String = e["kind"]
		view.draw_circle(c, r + 3.0, Color(Kit.C_LINE, a))
		view.draw_circle(c, r, Color(Kit.C_BOSS[kind] if Flight.is_boss(kind) else Kit.C_ENEMY[kind], a))
	_draw_enemy_marks(e, c, r, lit)


## 絵の上に重ねる物: 白く光る 1 コマ(光を切ったら fx が空を返す。INV-7)・予兆の「!」と輪(FR-17)・攻撃の当たりが出ている間の予兆の色の印。
func _draw_enemy_marks(e: Dictionary, c: Vector2, r: float, lit: bool) -> void:
	if lit:
		view.draw_circle(c, r + 3.0, Color(1, 1, 1, 0.9))
	var gt := fx.guard_t(int(e["id"]), clock)
	if gt >= 0.0:  # 跳ね返した・盾で受けた: 前の上に小さな盾の印(光ではない形の合図。光を切っても出る)
		_draw_guard_mark(c + Vector2(int(e["facing"]) * (r + 6.0), -r - 4.0), 1.0 - maxf(0.0, gt - 0.7) / 0.3)
	if e["state"] != "stand":
		return
	if e["act"] == "windup":
		_draw_telegraph(c, r, int(e["act_left"]))
	elif Flight.is_boss(e["kind"]):
		if e["act"] in EnemyArt.HURTS_BODY:  # 突進・落下の間は体が痛い
			view.draw_arc(c, r + 10.0, 0.0, TAU, 48, Kit.C_WARN, 6.0)
	elif e["act"] == "attack":
		if e["kind"] == "light":
			var fist := c + Vector2(int(e["facing"]) * float(B.LIGHT_PUNCH[0]), 0)
			view.draw_circle(fist, float(B.LIGHT_PUNCH[1]) * 0.5, Kit.C_WARN)
		else:
			view.draw_arc(c, r + 6.0, 0.0, TAU, 32, Kit.C_WARN, 4.0)


## 小さな盾の印(幅 16 px ほど。上が平らで下が尖る)。a は薄さ(消える前の 3 割で薄れる)。
func _draw_guard_mark(at: Vector2, a: float) -> void:
	var pts := PackedVector2Array([at + Vector2(-8, -9), at + Vector2(8, -9), at + Vector2(8, 1), at + Vector2(0, 10), at + Vector2(-8, 1)])
	view.draw_colored_polygon(pts, Color(Kit.C_GUARD, a))
	pts.append(pts[0])
	view.draw_polyline(pts, Color(Kit.C_LINE, a), 2.0, true)


## 予兆(FR-17): 頭の上の「!」と、縮んでいく輪。
func _draw_telegraph(c: Vector2, r: float, left: int) -> void:
	var k := float(left) / 60.0
	view.draw_arc(c, r + 8.0 + 18.0 * clampf(k, 0.0, 1.0), 0.0, TAU, 32, Kit.C_WARN, 3.0)
	view.draw_string_outline(Kit.font(800), c + Vector2(-8, -r - 14), S.TELEGRAPH, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, 6, Kit.C_LINE)
	view.draw_string(Kit.font(800), c + Vector2(-8, -r - 14), S.TELEGRAPH, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Kit.C_WARN)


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
		top.draw_string_outline(font, Vector2(0, BOSS_DOWN_Y), msg, HORIZONTAL_ALIGNMENT_CENTER, B.SCREEN_W, 60, 12, Kit.C_LINE)
		top.draw_string(font, Vector2(0, BOSS_DOWN_Y), msg, HORIZONTAL_ALIGNMENT_CENTER, B.SCREEN_W, 60, Kit.C_DOOR_OPEN)
	var count: int = snap["chain"]["count"]
	if snap["chain"]["active"] and count > 0:
		var size := int(32 * fx.bump(now))
		top.draw_string_outline(font, Vector2(0, 96), S.HUD_CHAIN % count, HORIZONTAL_ALIGNMENT_CENTER, B.SCREEN_W, size, 8, Kit.C_LINE)
		top.draw_string(font, Vector2(0, 96), S.HUD_CHAIN % count, HORIZONTAL_ALIGNMENT_CENTER, B.SCREEN_W, size, Kit.C_TEXT)
	var t := fx.popup_t(now)
	if t >= 0.0:  # 連鎖の合計を 1 回だけ大きく出す(FR-12・D-12)
		var fade := 1.0 if t < 0.7 else 1.0 - (t - 0.7) / 0.3
		var pop := 1.0 + 0.35 * maxf(0.0, 1.0 - t * 6.0)
		var y := popup_y(t, fx.boss_down_at >= 0 and boss_name != "")  # 倒した後は下のまま(倒した表示が消えても途中で跳ばない)
		var big := int(72 * pop)
		var text := S.POPUP % int(fx.popup["count"])
		top.draw_string_outline(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, B.SCREEN_W, big, 12, Color(Kit.C_LINE, fade))
		top.draw_string(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, B.SCREEN_W, big, Color(Kit.C_DOOR_OPEN, fade))
		var score := S.POPUP_SCORE % int(fx.popup["score"])
		top.draw_string_outline(font, Vector2(0, y + 52), score, HORIZONTAL_ALIGNMENT_CENTER, B.SCREEN_W, 36, 8, Color(Kit.C_LINE, fade))
		top.draw_string(font, Vector2(0, y + 52), score, HORIZONTAL_ALIGNMENT_CENTER, B.SCREEN_W, 36, Color(Kit.C_TEXT, fade))
