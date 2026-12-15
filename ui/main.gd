# 画面の切り替え: タイトル → 区域選択 → 部屋 → 結果、設定・一時停止(§2・FR-23〜FR-25)。部屋は ui/room_view.gd、画面は ui/<名前>.gd。
# 保存(save/save_store.gd)を読み、設定をすぐ効かせて書く。窓のフォーカスが外れた・ゲームパッドが抜けたら一時停止(FR-24)。
# --smoke: タイトルから設定を 1 つ変え、区域選択 → 区域 1 の全部屋と、区域 2〜4 の最初の部屋とボスを記録のとおり自動で遊び(結果の画面を通る)、
# 保存を読み直して見る(区域 4 まで開いた・遊んだ部屋の記録)。区域選択で選んだ部屋のボタンが画面の中に見えていることも見る。
extends Node2D

const B := preload("res://core/balance.gd")
const S := preload("res://core/strings.gd")
const RoomStore := preload("res://core/room_store.gd")
const SaveStore := preload("res://save/save_store.gd")
const RoomView := preload("res://ui/room_view.gd")
const Sfx := preload("res://audio/sfx.gd")
const Bgm := preload("res://audio/bgm.gd")
const EnemyArt := preload("res://ui/enemy_art.gd")
const Title := preload("res://ui/title.gd")
const AreaSelect := preload("res://ui/area_select.gd")
const Result := preload("res://ui/result.gd")
const Settings := preload("res://ui/settings.gd")
const Pause := preload("res://ui/pause.gd")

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
	"pause": [KEY_ESCAPE, JOY_BUTTON_START, -1, 0.0],
}
# 画面の操作に足す物(Godot の既定は矢印・Enter・Space・Esc・十字キー・左スティック。A と B ボタンが無い)
const UI_EXTRA := {
	"ui_accept": [KEY_J, JOY_BUTTON_A],
	"ui_cancel": [KEY_K, JOY_BUTTON_B],
	"ui_up": [KEY_W, -1],
	"ui_down": [KEY_S, -1],
	"ui_left": [KEY_A, -1],
	"ui_right": [KEY_D, -1],
}

var save_path := "user://save.json"  # テストと --smoke は別の場所にする(本物の保存を触らない)
var store: SaveStore
var sfx: Sfx
var bgm: Bgm
var room: RoomView
var menus := CanvasLayer.new()
var screen := ""  # "title" | "areas" | "room" | "result" | "settings" | "pause"
var current: Control  # 今の画面(部屋の間は null か一時停止)
var room_ids: Array = []
var kinds := {}  # 部屋の id → 種類(区域選択のボタンに出す)
var _settings_from := ""  # 設定をどこから開いたか(戻る先)
var _pause_why := ""
# --smoke
var smoke := false
var _smoke_plan: Array = []  # [画面, 送る動作] の列。その画面が出て数フレーム後に動作を送る
var _smoke_wait := 0
var _smoke_seen := {"launch": 0, "collide": 0, "down": 0, "door_open": 0, "room_clear": 0, "telegraph": 0, "player_hurt": 0,
	"block": 0, "explode": 0, "shot": 0, "bullet_break": 0, "room_fail": 0, "boss_hit": 0, "boss_down": 0, "spawn": 0, "boss_stomp": 0}
var _smoke_screens := {}
var _smoke_best_chain := 0
var _smoke_grades: Array = []
var _smoke_bad: Array = []  # 見つからなかった部屋のボタン・画面の外にあった部屋のボタン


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
	for action: String in UI_EXTRA:
		var e: Array = UI_EXTRA[action]
		var key := InputEventKey.new()
		key.physical_keycode = e[0]
		if not InputMap.action_has_event(action, key):
			InputMap.action_add_event(action, key)
		if int(e[1]) >= 0:
			var pad := InputEventJoypadButton.new()
			pad.button_index = e[1]
			if not InputMap.action_has_event(action, pad):
				InputMap.action_add_event(action, pad)


## 混ぜた音の出口(Master)に、上限 MASTER_CEILING_DB の limiter を 1 つだけ置く(効果音が重なっても割れない)。
static func add_master_limiter() -> void:
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) is AudioEffectHardLimiter:
			return
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = B.MASTER_CEILING_DB
	AudioServer.add_bus_effect(0, lim)


## --room=1-5: その部屋から始める(確かめる時用)。無い部屋・指定なしは -1(タイトルから)。
static func first_room_of(args: Array, ids: Array) -> int:
	for a: String in args:
		if a.begins_with("--room=") and a.trim_prefix("--room=") in ids:
			return ids.find(a.trim_prefix("--room="))
	return -1


## 設定から演出の値へ(揺れ 0・半分・普通 → 0・0.5・1、白い光)。
static func effects_of(settings: Dictionary) -> Dictionary:
	return {"shake": float(B.SHAKE_LEVELS.get(str(settings["shake"]), 1.0)), "flash": bool(settings["flash"])}


func _ready() -> void:
	register_inputs()
	var args := Array(OS.get_cmdline_user_args()) + Array(OS.get_cmdline_args())
	smoke = "--smoke" in args
	if smoke:  # 本物の保存を触らない。前の回の残りで通らないよう、毎回消してから始める
		save_path = "user://smoke/save.json"
		for f: String in ["save.json", "save.broken.json"]:
			DirAccess.remove_absolute("user://smoke".path_join(f))
	store = SaveStore.new(save_path)
	store.load_or_new()
	add_master_limiter()
	sfx = Sfx.new()
	add_child(sfx)
	bgm = Bgm.new()
	add_child(bgm)
	room = RoomView.new()
	room.sfx = sfx
	room.smoke = smoke
	room.visible = false
	room.cleared.connect(_on_cleared)
	room.load_failed.connect(show_areas)
	room.event_seen.connect(_smoke_count)
	add_child(room)
	add_child(menus)
	_apply_settings()
	room_ids = RoomStore.list_ids()
	for id: String in room_ids:
		var loaded := RoomStore.load_room(id)
		kinds[id] = loaded["room"].get("kind", "") if loaded["errors"].is_empty() else ""
	Input.joy_connection_changed.connect(_on_joy_connection)
	if smoke:
		_smoke_setup()
	var first := first_room_of(args, room_ids)
	if first >= 0 and not smoke:
		play(room_ids[first])
	else:
		show_title()


func _apply_settings() -> void:
	var fx := effects_of(store.data["settings"])
	room.set_effects(fx["shake"], fx["flash"])
	sfx.set_volume(float(store.setting("sfx")))
	bgm.set_volume(float(store.setting("bgm")))


func _set_screen(name: String, node: Control) -> void:
	if current != null:  # すぐ木から外す(同じフレームの入力を古い画面が受けないように)
		menus.remove_child(current)
		current.queue_free()
	current = node
	screen = name
	if node != null:
		menus.add_child(node)
		node.focus_first()
	_smoke_wait = 0


func show_title() -> void:
	bgm.play_menu()  # メニューの画面の間は同じ曲を鳴らし続ける
	room.visible = false
	room.world = null
	var t := Title.new()
	t.setup(store.broken)
	t.chosen.connect(_on_title)
	_set_screen("title", t)


func _on_title(what: String) -> void:
	match what:
		"start":
			show_areas("")
		"settings":
			show_settings("title")
		"quit":
			get_tree().quit(0)


func show_areas(focus_id: String) -> void:
	bgm.play_menu()
	room.visible = false
	room.world = null
	room.paused = true
	var a := AreaSelect.new()
	a.setup(room_ids, kinds, store.data["rooms"], store.areas_open(), focus_id)
	a.chosen.connect(_on_areas)
	_set_screen("areas", a)


func _on_areas(what: String) -> void:
	if what.begins_with("room:"):
		play(what.trim_prefix("room:"))
	elif what == "back":
		show_title()


func play(id: String) -> void:
	_set_screen("room", null)
	room.visible = true
	bgm.play_area(int(id.split("-")[0]))  # 区域ごとに 1 曲(FR-30)
	room.start(id)


func show_settings(from: String) -> void:
	_settings_from = from
	var s := Settings.new()
	s.setup(store.data["settings"], from == "pause")
	s.setting_changed.connect(_on_setting_changed)
	s.chosen.connect(_on_settings_back)
	_set_screen("settings", s)


## 設定はすぐ効いて保存される(FR-25)。
func _on_setting_changed(key: String, value: Variant) -> void:
	store.set_setting(key, value)
	_apply_settings()


func _on_settings_back(_what: String) -> void:
	if _settings_from == "pause":
		pause(_pause_why)
	else:
		show_title()


## 一時停止(FR-24)。部屋を遊んでいる時だけ効く。why: "key"(自分で)・"focus"(窓)・"pad"(ゲームパッドが抜けた)。
func pause(why: String) -> void:
	if screen != "room" and screen != "settings":
		return
	_pause_why = why
	room.paused = true
	var p := Pause.new()
	p.setup(why)
	p.chosen.connect(_on_pause)
	_set_screen("pause", p)


func _on_pause(what: String) -> void:
	match what:
		"resume":
			_set_screen("room", null)
			room.paused = false
		"restart":
			_set_screen("room", null)
			room.start(room.room_id)
		"settings":
			show_settings("pause")
		"areas":
			show_areas(room.room_id)


func _unhandled_input(event: InputEvent) -> void:
	if screen == "room" and event.is_action_pressed("pause", false):
		get_viewport().set_input_as_handled()
		pause("key")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and screen == "room" and not smoke:
		pause("focus")


func _on_joy_connection(_device: int, connected: bool) -> void:
	if not connected and screen == "room":
		pause("pad")


## 部屋を抜けた: 記録して結果の画面へ。
func _on_cleared(info: Dictionary) -> void:
	var id: String = info["id"]
	var was_open := store.areas_open()
	var is_new := store.record_clear(id, info["grade"], int(info["max_chain"]), int(info["ticks"]), kinds.get(id, "") == "boss", last_area())
	_smoke_grades.append(info["grade"])
	var r := Result.new()
	r.setup(info, store.room_best(id), is_new, _next_in_area(id) != "", store.areas_open() > was_open)
	r.chosen.connect(_on_result.bind(id))
	room.visible = false
	room.paused = true  # 結果の画面の間は部屋を止める(長押しのやり直しも効かない)。次の start() で動く
	_set_screen("result", r)


func _on_result(what: String, id: String) -> void:
	match what:
		"next":
			play(_next_in_area(id))
		"retry":
			play(id)
		"areas", "back":
			show_areas(id)


## 一番後ろの区域の番号(data/rooms の区域のフォルダ)。
func last_area() -> int:
	return int(room_ids[-1].split("-")[0]) if not room_ids.is_empty() else 0


## 同じ区域の次の部屋の id(最後なら "")。
func _next_in_area(id: String) -> String:
	var i := room_ids.find(id)
	if i < 0 or i + 1 >= room_ids.size() or room_ids[i + 1].split("-")[0] != id.split("-")[0]:
		return ""
	return room_ids[i + 1]


# --- --smoke ---------------------------------------------------------------

func _smoke_setup() -> void:
	get_tree().create_timer(B.SMOKE_TIMEOUT_SECONDS).timeout.connect(_smoke_end.bind(false))
	var area1: Array = room_ids.filter(func(id: String) -> bool: return id.begins_with("1-"))
	# タイトル → 設定で揺れを 1 つ変えて戻る(効果音・曲の音量の下) → はじめる → 区域選択の最初の部屋
	_smoke_plan = [["title", "ui_down"], ["title", "ui_accept"], ["settings", "ui_down"], ["settings", "ui_down"], ["settings", "ui_accept"], ["settings", "ui_cancel"],
		["title", "ui_accept"], ["areas", "ui_accept"]]
	# 1 つ目の部屋の途中で止めて、つづける
	_smoke_plan.append(["room", "pause"])
	_smoke_plan.append(["pause", "ui_accept"])
	for i in area1.size():  # 結果の画面の最初のボタン(次の部屋へ。最後の部屋はもう一度なので、下へ 1 つ動かして区域選択へ)
		if i + 1 < area1.size():
			_smoke_plan.append(["result", "ui_accept"])
		else:
			_smoke_plan.append(["result", "ui_down"])
			_smoke_plan.append(["result", "ui_accept"])
	# 区域 2 から後ろ: 区域選択で最初の部屋とボスの部屋を選んで遊び、結果から戻る(Esc)。部屋のボタンは区域が開いていないと無い
	for id: String in smoke_rooms().slice(area1.size()):
		_smoke_plan.append(["areas", "pick:" + id])
		_smoke_plan.append(["areas", "ui_accept"])
		_smoke_plan.append(["result", "ui_cancel"])
	_smoke_plan.append(["areas", "end"])


func _process(_delta: float) -> void:
	if not smoke or _smoke_plan.is_empty():
		return
	_smoke_screens[screen] = true
	var step: Array = _smoke_plan[0]
	if screen != step[0]:
		return
	_smoke_wait += 1
	if _smoke_wait < B.SMOKE_MENU_FRAMES:
		return
	_smoke_plan.pop_front()
	_smoke_wait = 0
	if step[1] == "end":
		_smoke_end(true)
		return
	if step[1].begins_with("pick:"):  # 区域選択でその部屋のボタンを選ぶ(区域が開いていなければボタンが無いので失敗)
		var b := current.find_child("room_" + step[1].trim_prefix("pick:"), true, false) as Control
		if b == null:
			_smoke_bad.append("no " + step[1])
			_smoke_end(false)
			return
		b.grab_focus()
		return
	if screen == "areas" and step[1] == "ui_accept":  # 選んでいる部屋のボタンが画面の中(枠の中)に見えている
		var f := get_viewport().gui_get_focus_owner()
		var view := Rect2(Vector2.ZERO, Vector2(B.SCREEN_W, B.SCREEN_H))
		var frame: Control = f.get_parent().get_parent().get_parent() if f != null else null  # ボタン → 区域の格子 → 並び → 枠
		if f == null or not view.encloses(f.get_global_rect()) or (frame is ScrollContainer and not frame.get_global_rect().grow(1.0).encloses(f.get_global_rect())):
			_smoke_bad.append("hidden " + (str(f.name) if f != null else "none"))
	for pressed: bool in [true, false]:
		var ev := InputEventAction.new()
		ev.action = step[1]
		ev.pressed = pressed
		Input.parse_input_event(ev)


func _smoke_count(e: Dictionary) -> void:
	if _smoke_seen.has(e["type"]):
		_smoke_seen[e["type"]] += 1
	if e["type"] == "chain_end":
		_smoke_best_chain = maxi(_smoke_best_chain, int(e["count"]))


## --smoke で遊ぶ部屋: 区域 1 の全部屋と、区域 2 から後ろの最初の部屋とボスの部屋。
func smoke_rooms() -> Array:
	var out: Array = room_ids.filter(func(id: String) -> bool: return id.begins_with("1-"))
	for a in range(2, last_area() + 1):
		var ids: Array = room_ids.filter(func(id: String) -> bool: return id.begins_with("%d-" % a))
		out.append(ids[0])
		out.append(ids.filter(func(id: String) -> bool: return kinds.get(id, "") == "boss")[0])
	return out


func _smoke_end(finished: bool) -> void:
	var area1: Array = smoke_rooms()
	var counts := " ".join(_smoke_seen.keys().map(func(k: String) -> String: return "%s=%d" % [k, _smoke_seen[k]]))
	var saved := SaveStore.new(save_path)  # 書いた保存を読み直して見る
	saved.load_or_new()
	print("SMOKE rooms=%d %s best_chain=%d grades=%s screens=%s saved_rooms=%d areas_open=%d shake=%s sfx=%d bgm=%d" % [area1.size(), counts,
		_smoke_best_chain, "".join(_smoke_grades), ",".join(_smoke_screens.keys()), saved.data["rooms"].size(), saved.areas_open(),
		saved.setting("shake"), sfx.played, bgm.loaded()])
	print("SMOKE areas_last=%d bad=%s" % [last_area(), _smoke_bad])
	print("SMOKE art sheets=%d bg=%s tiles=%s door=%s bullet=%s draws=%d" % [room.art.sheets.size(), not room.bg_sheet.is_empty(),
		not room.tile_sheet.is_empty(), not room.door_sheet.is_empty(), not room.bullet_sheet.is_empty(), room.draws])
	var ok: bool = finished and not saved.broken and area1.size() == 9 + 2 * (last_area() - 1) and _smoke_seen["room_clear"] == area1.size()
	ok = ok and area1.all(func(id: String) -> bool: return saved.data["rooms"].has(id)) and saved.areas_open() == last_area() and last_area() == 4
	ok = ok and _smoke_bad.is_empty() and _smoke_seen["boss_down"] == last_area()
	ok = ok and bgm.loaded() == Bgm.TRACKS.size()  # 書き出しに曲(タイトルと区域 4 つ)が入っていること(読めない曲は音なしで続くので、ここで見る)
	# 書き出しに敵とボスのシート・背景・床の模様・扉・弾が入っていること(読めないシートは丸や地の色で続くので、ここで見る)
	ok = ok and room.art.sheets.size() == EnemyArt.KINDS.size() and not room.bg_sheet.is_empty() and not room.tile_sheet.is_empty() and room.draws > 0
	ok = ok and not room.door_sheet.is_empty() and not room.bullet_sheet.is_empty()
	ok = ok and saved.setting("shake") != "full" and _smoke_best_chain >= 3 and _smoke_seen["collide"] > 0
	for k: String in ["telegraph", "player_hurt", "block", "explode", "shot", "room_fail", "boss_hit", "boss_down", "spawn", "boss_stomp"]:
		ok = ok and _smoke_seen[k] > 0
	for s: String in ["title", "settings", "areas", "room", "pause", "result"]:
		ok = ok and _smoke_screens.has(s)
	if ok:
		print("SMOKE_OK")
	get_tree().quit(0 if ok else 1)
