# 画面のテスト(窓なし): ゲームパッドの A でフォーカス中のボタンが押される・B で戻る・窓のフォーカスが外れた/パッドが抜けたら一時停止(FR-24)・
# 一時停止の間は部屋の時計が止まる・読めない部屋は区域選択へ戻る(INV-8)・設定はすぐ効いて保存される(FR-25)・設定から演出の値(INV-7 の入口)。
# main.gd を木に入れて動かす。保存は user://test_main/ を使う(本物の保存を触らない)。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const Main := preload("res://ui/main.gd")
const SaveStore := preload("res://save/save_store.gd")
const S := preload("res://core/strings.gd")
const DIR := "user://test_main"


static func make_main() -> Main:
	DirAccess.make_dir_recursive_absolute(DIR)
	for f: String in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(f))
	var m := Main.new()
	m.save_path = DIR.path_join("save.json")
	(Engine.get_main_loop() as SceneTree).root.add_child(m)
	return m


static func press(m: Main, ev: InputEvent) -> void:
	for pressed: bool in [true, false]:
		var e: InputEvent = ev.duplicate()
		e.set("pressed", pressed)
		m.get_viewport().push_input(e)


static func pad(button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	return e


func test_pad_a_presses_focused_button_and_b_goes_back() -> bool:
	var m := make_main()
	eq(m.screen, "title", "タイトルから始まる")
	press(m, pad(JOY_BUTTON_A))
	eq(m.screen, "areas", "A ボタンで「はじめる」が押される")
	# 上下左右のフォーカスの移動は Godot が並びの位置で決める(窓なしのテストではフレームが進まず並びが決まらないので、--smoke で通す)
	press(m, pad(JOY_BUTTON_A))
	eq(m.screen, "room", "区域選択で A")
	eq(m.room.room_id, "1-1", "最初に選んでいる部屋")
	m.free()
	m = make_main()
	press(m, pad(JOY_BUTTON_A))
	press(m, pad(JOY_BUTTON_B))
	eq(m.screen, "title", "B ボタンで戻る")
	m.free()
	return true


func test_auto_pause_on_focus_out_and_pad_unplug() -> bool:
	var m := make_main()
	m.play("1-1")
	m.room._process(0.1)
	var t0: int = m.room.world.tick
	m.get_tree().root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)  # 本物の窓と同じ届き方(木の上から順に。直に notification を呼ぶと見逃す)
	eq(m.screen, "pause", "窓のフォーカスが外れたら止まる")
	ok(m.current != null and m.current.is_inside_tree(), "一時停止の画面が木に入っている(通知の途中で add_child が失敗しない)")
	ok(m.room.paused, "部屋が止まる")
	var c0: int = m.room.clock
	m.room._process(0.5)
	eq(m.room.world.tick, t0, "止めている間は進まない")
	eq(m.room.clock, c0, "部屋の時計も止まる(失敗の待ち・演出・長押し)")
	m._on_pause("resume")
	eq(m.screen, "room", "つづける")
	m.room._process(0.1)
	ok(m.room.world.tick > t0, "また進む")
	m._on_joy_connection(0, false)
	eq(m.screen, "pause", "ゲームパッドが抜けたら止まる")
	m._on_pause("resume")
	m._on_joy_connection(0, true)
	eq(m.screen, "room", "つながった時は止めない")
	# Esc(pause)で止めて、同じ Esc で開いてすぐ閉じない
	var esc := InputEventAction.new()
	esc.action = "pause"
	esc.pressed = true
	m.get_viewport().push_input(esc)
	eq(m.screen, "pause", "Esc で止まる")
	m.get_viewport().push_input(esc)
	eq(m.screen, "room", "もう一度 Esc でつづける")
	m.show_title()
	m.get_tree().root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)  # 本物の窓と同じ届き方(木の上から順に。直に notification を呼ぶと見逃す)
	eq(m.screen, "title", "部屋の外では止めない")
	m.free()
	return true


func test_room_clock_keeps_fractions() -> bool:
	# 1 フレームが 1 ms より短くても(垂直同期なしの速い PC)部屋の時計は進む
	var m := make_main()
	m.play("1-1")
	var c0: int = m.room.clock
	for i in 5000:
		m.room._process(0.0004)
	ok(absi(m.room.clock - c0 - 2000) <= 1, "0.4 ms × 5000 で約 2000 ms: %d" % (m.room.clock - c0))
	m.free()
	return true


func test_inv8_bad_room_goes_back_to_area_select() -> bool:
	var m := make_main()
	m.play("7-7")
	ok(m.room.world == null and m.room.room_error != "", "読み込まずに理由を出す")
	m.room._process(float(B.ERROR_MS) / 1000.0 + 0.1)
	eq(m.screen, "areas", "区域選択へ戻る")
	m.free()
	return true


func test_settings_apply_now_and_save() -> bool:
	var m := make_main()
	m.show_settings("title")
	var s: Control = m.current
	s.step("shake", 1)  # 普通 → なし
	s.step("flash", 1)
	s.step("sfx", -1)
	eq(m.room.fx.shake_scale, 0.0, "揺れ 0 がすぐ効く")
	eq(m.room.fx.flash_on, false, "光なしがすぐ効く")
	ok(absf(m.sfx.volume - 0.7) < 0.001, "音量がすぐ効く")
	var again := SaveStore.new(m.save_path)
	again.load_or_new()
	eq(again.setting("shake"), "0", "揺れが保存される")
	eq(again.setting("flash"), false, "光が保存される")
	m.free()
	eq(Main.effects_of({"shake": "half", "flash": true}), {"shake": 0.5, "flash": true}, "半分")
	eq(Main.effects_of({"shake": "full", "flash": false}), {"shake": 1.0, "flash": false}, "普通・光なし")
	return true


func test_bgm_volume_row_applies_and_zero_is_silent() -> bool:
	var m := make_main()
	m.show_settings("title")
	var s: Control = m.current
	ok(s.find_child("set_bgm", true, false) != null, "曲の音量の行がある")
	var before: float = m.bgm.volume_db()
	s.step("bgm", -1)
	ok(absf(m.bgm.volume - 0.7) < 0.001, "曲の音量がすぐ効く")
	ok(m.bgm.volume_db() < before, "曲が小さくなる")
	ok(absf(m.sfx.volume - 0.8) < 0.001, "効果音の音量は変わらない")
	for i in 10:
		s.step("bgm", -1)
	eq(m.bgm.volume, 0.0, "0 で止まる")
	ok(m.bgm.volume_db() <= -80.0, "曲の音量 0 で曲のプレイヤーが無音(%.1f dB)" % m.bgm.volume_db())
	var again := SaveStore.new(m.save_path)
	again.load_or_new()
	eq(float(again.setting("bgm")), 0.0, "曲の音量が保存される")
	m.free()
	return true


func test_old_save_boots_with_default_bgm_volume() -> bool:
	# 0.4.0 の形の save.json(曲の音量が無い)で起動すると、既定で埋まって曲の音量が効く
	DirAccess.make_dir_recursive_absolute(DIR)
	for f: String in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(f))
	var f := FileAccess.open(DIR.path_join("save.json"), FileAccess.WRITE)
	f.store_string('{"version": 1, "areas_open": 3, "rooms": {}, "settings": {"sfx": 0.5, "shake": "half", "flash": true}, "keymap": {}}')
	f.close()
	var m := Main.new()
	m.save_path = DIR.path_join("save.json")
	(Engine.get_main_loop() as SceneTree).root.add_child(m)
	ok(not m.store.broken, "壊れた扱いにしない")
	eq(m.store.areas_open(), 3, "記録が残る")
	var want := float(SaveStore.fresh()["settings"]["bgm"])
	ok(absf(m.bgm.volume - want) < 0.001, "曲の音量は既定 %.1f" % want)
	ok(absf(m.sfx.volume - 0.5) < 0.001, "効果音の音量は保存の値")
	m.free()
	return true


func test_settings_screen_fits() -> bool:
	# 設定の画面(4 行・案内・戻る)が 720 px の高さと 1280 px の幅に収まる
	var m := make_main()
	m.show_settings("title")
	var need: Vector2 = m.current.box.get_combined_minimum_size()
	ok(need.y <= B.SCREEN_H and need.x <= B.SCREEN_W, "設定の並びの大きさ %s が画面に収まる" % need)
	m.free()
	return true


func test_clear_shows_result_and_records() -> bool:
	var m := make_main()
	m.play("1-1")
	m._on_cleared({"id": "1-1", "grade": "A", "max_chain": 2, "hurt": 0, "ticks": 900})
	eq(m.screen, "result", "結果の画面")
	eq(m.store.room_best("1-1")["grade"], "A", "記録した")
	var w: Object = m.room.world
	Input.action_press("restart")
	m.room._process(0.6)
	Input.action_release("restart")
	ok(m.room.world == w, "結果の画面の間は長押しのやり直しが効かない(部屋が止まっている)")
	m._on_result("next", "1-1")
	eq(m.room.room_id, "1-2", "次の部屋へ")
	m.free()
	return true


func test_area_select_fits_with_all_areas_open() -> bool:
	# 区域が 4 つとも開いても、区域選択の画面の並びが 720 px の高さに収まる(はみ出した部屋は選べても見えない)
	var m := make_main()
	m.store.data["areas_open"] = 4
	m.show_areas("4-9")
	var need: float = m.current.box.get_combined_minimum_size().y
	ok(need <= B.SCREEN_H, "区域選択の並びの高さ %d が %d 以下" % [need, B.SCREEN_H])
	for id: String in ["1-1", "2-1", "3-9", "4-9"]:
		ok(m.current.find_child("room_" + id, true, false) != null, "%s のボタンがある" % id)
	m.free()
	return true


func test_last_boss_does_not_open_a_missing_area() -> bool:
	# 区域 4 のボスを倒しても、無い区域 5 は開かない(結果の画面に「次の区域が開いた」を出さない)
	var m := make_main()
	m.store.data["areas_open"] = 4
	m.play("4-9")
	m._on_cleared({"id": "4-9", "grade": "A", "max_chain": 2, "hurt": 0, "ticks": 3000})
	eq(m.store.areas_open(), 4, "区域は 4 まで")
	ok(m.current.find_child("*", true, false) != null, "結果の画面")
	var texts: Array = m.current.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	ok(not S.RESULT_AREA_OPEN in texts, "「次の区域が開いた」を出さない: %s" % [texts])
	m.play("3-9")
	m._on_cleared({"id": "3-9", "grade": "A", "max_chain": 2, "hurt": 0, "ticks": 3000})
	var t3: Array = m.current.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	ok(S.RESULT_AREA_OPEN in t3 or m.store.areas_open() == 4, "区域 3 のボスで区域 4(開いていれば出さない)")
	m.free()
	return true


func test_master_has_one_limiter() -> bool:
	# 効果音が重なっても割れない: Master に上限 -1 dB の limiter が 1 つだけ(0.5.2。窓で録った音が 0 dBFS に張り付いた)
	var m := make_main()
	m.free()
	m = make_main()  # 2 回作っても 1 つ
	var n := 0
	for i in AudioServer.get_bus_effect_count(0):
		var e := AudioServer.get_bus_effect(0, i)
		if e is AudioEffectHardLimiter:
			n += 1
			ok((e as AudioEffectHardLimiter).ceiling_db <= -0.5, "上限 %.1f dB" % (e as AudioEffectHardLimiter).ceiling_db)
	eq(n, 1, "limiter は 1 つ")
	m.free()
	return true
