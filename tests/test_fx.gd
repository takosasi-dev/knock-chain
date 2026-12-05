# 演出と音のテスト: 揺れ 0 でカメラのずれが全部のフレームで (0, 0)(AC-8・INV-7)、光を切ったら光らせない(INV-7)、
# 連鎖の合計は 1 回だけ大きく出す(FR-12)、同じ音を同じフレームに重ねない(共通 §4)。fx には 1-2 の記録で出た events を流す。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const Fx := preload("res://ui/fx.gd")
const Sfx := preload("res://audio/sfx.gd")
const TestRooms := preload("res://tests/test_rooms.gd")


## 1-2 の記録を流し、1 tick を 1 フレーム(約 8 ms)として fx に渡す。毎フレームのずれと光る敵を返す。
static func feed(fx: Fx) -> Dictionary:
	var rec: Dictionary = TestRooms.play_frames("1-2")
	var offsets: Array = []
	var lit := 0
	for f: Dictionary in rec["frames"]:
		var now: int = f["ms"]
		for e: Dictionary in f["events"]:
			fx.on_event(e, now)
		offsets.append(fx.offset(now))
		lit += fx.flash_ids(now).size()
	return {"offsets": offsets, "lit": lit}


func test_ac8_shake_zero_never_moves_camera() -> bool:
	var fx := Fx.new()
	fx.shake_scale = float(B.SHAKE_LEVELS["0"])
	var r := feed(fx)
	ok(r["offsets"].size() > 500, "フレームが流れた")
	var moved: Array = r["offsets"].filter(func(o: Vector2) -> bool: return o != Vector2.ZERO)
	eq(moved.size(), 0, "揺れ 0 でずれたフレームの数")
	# 比べ: 普通の揺れなら、ずれたフレームがある(テストが空振りしていない)
	var full := Fx.new()
	var rf := feed(full)
	ok(rf["offsets"].any(func(o: Vector2) -> bool: return o != Vector2.ZERO), "普通の揺れではずれる")
	var half := Fx.new()
	half.shake_scale = float(B.SHAKE_LEVELS["half"])
	var rh := feed(half)
	var max_full := 0.0
	var max_half := 0.0
	for o: Vector2 in rf["offsets"]:
		max_full = maxf(max_full, o.length())
	for o: Vector2 in rh["offsets"]:
		max_half = maxf(max_half, o.length())
	ok(max_half < max_full, "半分の揺れは普通より小さい")
	return true


func test_phase2_events_keep_inv7() -> bool:
	# 爆発・被弾・跳ね返しでも、揺れ 0 ならずれない・光を切ったら光らせない(INV-7)
	var evs: Array = [{"type": "explode", "id": 1, "pos": [300, 400], "radius": 150.0}, {"type": "player_hurt", "hp": 4},
		{"type": "block", "id": 2}, {"type": "room_fail", "reason": "hp"}]
	var still := Fx.new()
	still.shake_scale = 0.0
	still.flash_on = false
	var moving := Fx.new()
	for i in evs.size():
		still.on_event(evs[i], i * 10)
		moving.on_event(evs[i], i * 10)
	for ms in range(0, 400, 8):
		eq(still.offset(ms), Vector2.ZERO, "揺れ 0 の %d ms" % ms)
		eq(still.flash_ids(ms), [], "光なしの %d ms" % ms)
	ok(moving.offset(20) != Vector2.ZERO, "普通の揺れではずれる")
	eq(moving.boom_rings(20).size(), 1, "爆発の輪")
	eq(moving.boom_rings(B.BOOM_MS + 1).size(), 0, "輪は消える")
	eq(moving.fail["reason"], "hp", "失敗の表示")
	return true


func test_flash_off_never_lights() -> bool:
	var off := Fx.new()
	off.flash_on = false
	eq(feed(off)["lit"], 0, "光を切ったら光らせない(INV-7)")
	ok(feed(Fx.new())["lit"] > 0, "光を入れていれば光る")
	return true


func test_chain_popup_once_and_bump() -> bool:
	var fx := Fx.new()
	fx.on_chain_count(1, 100)
	fx.on_chain_count(2, 200)
	ok(fx.bump(210) > 1.0, "連鎖数が増えたら字が跳ねる(FR-11)")
	eq(fx.bump(200 + B.BUMP_MS + 1), 1.0, "跳ねは戻る")
	eq(fx.popup_t(300), -1.0, "連鎖の途中は大きく出さない")
	fx.on_event({"type": "chain_end", "count": 3, "score": 600}, 1000)
	ok(fx.popup_t(1001) >= 0.0, "終わった時に出す(FR-12)")
	eq(fx.popup_t(1000 + B.POPUP_MS + 1), -1.0, "1 回だけで消える")
	return true


func test_down_fades_out() -> bool:
	var fx := Fx.new()
	fx.on_event({"type": "down", "id": 3}, 500)
	eq(fx.down_t(3, 500), 0.0, "倒れた直後")
	eq(fx.down_t(3, 500 + B.DOWN_FADE_MS), 1.0, "消えた")
	eq(fx.down_t(4, 500), -1.0, "倒れていない敵")
	return true


func test_sfx_same_sound_not_doubled_in_frame() -> bool:
	var s := Sfx.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(s)
	ok(s.play("smash"), "鳴る")
	ok(not s.play("smash"), "同じフレームの同じ音は鳴らさない")
	ok(s.play("chain", 3), "別の音は鳴る")
	ok(absf(s.last_pitch - pow(2.0, 3.0 / 12.0)) < 0.0001, "音程を半音で上げる")
	ok(not s.play("no_such_sound"), "知らない音は鳴らさず続ける")
	eq(s.played, 2, "鳴らした数")
	s.free()
	return true


func test_room_arg_picks_start_room() -> bool:
	var main: Script = load("res://ui/main.gd")
	var ids := ["1-1", "1-2", "1-3", "1-4"]
	eq(main.first_room_of(["--room=1-3"], ids), 2, "--room=1-3")
	eq(main.first_room_of(["--shake=0", "--room=1-4"], ids), 3, "ほかの引数と混ざっても")
	eq(main.first_room_of(["--room=9-9"], ids), -1, "無い部屋はタイトルから")
	eq(main.first_room_of([], ids), -1, "指定なしはタイトルから")
	return true


func test_main_scene_script_loads() -> bool:
	var script := load("res://ui/main.gd") as Script
	ok(script != null and script.can_instantiate(), "ui/main.gd を読める(構文エラーが無い)")
	return true
