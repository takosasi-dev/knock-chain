# 設定の画面(FR-25): 効果音の音量・曲の音量(10% 刻み)・画面の揺れ(なし・半分・普通)・白い光(あり・なし)。
# 決定で次の値へ、左右で前後の値へ。変えたら setting_changed(名前, 値) を出す(main がすぐ効かせて保存する)。戻るで chosen("back")。
# キーの割り当ての変更(FR-26、推奨)は作っていない。
extends "res://ui/screen.gd"

const S := preload("res://core/strings.gd")
const SHAKES := ["0", "half", "full"]

signal setting_changed(key: String, value: Variant)

var values := {}
var _rows := {}  # 名前 → ボタン


func setup(settings: Dictionary, shaded: bool) -> void:
	backdrop(Kit.C_SHADE if shaded else Kit.C_BG)
	values = settings.duplicate()
	add_label(S.SETTINGS, 48, Kit.C_FOCUS, 800)
	for key: String in ["sfx", "bgm", "shake", "flash"]:
		var b := Kit.button("set_" + key, "", 30, 520.0)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(step.bind(key, 1))
		b.gui_input.connect(_on_row_input.bind(key, b))
		box.add_child(b)
		_rows[key] = b
		if first_focus == null:
			first_focus = b
	add_label(S.SETTINGS_HINT, 20, Kit.C_DIM)
	add_button("back", S.BACK).custom_minimum_size.x = 240
	_refresh()


## 左右で値を変える(フォーカスは動かさない)。
func _on_row_input(event: InputEvent, key: String, b: Button) -> void:
	if event.is_action_pressed("ui_left", true):
		step(key, -1)
		b.accept_event()
	elif event.is_action_pressed("ui_right", true):
		step(key, 1)
		b.accept_event()


## key の値を d(+1・-1)だけ動かす。音量は 0〜1 で止まり、揺れと光は回る。
func step(key: String, d: int) -> void:
	match key:
		"sfx", "bgm":
			values[key] = clampf(snappedf(float(values[key]) + 0.1 * d, 0.1), 0.0, 1.0)
		"shake":
			values["shake"] = SHAKES[posmod(SHAKES.find(str(values["shake"])) + d, SHAKES.size())]
		"flash":
			values["flash"] = not bool(values["flash"])
	_refresh()
	setting_changed.emit(key, values[key])


func _refresh() -> void:
	_rows["sfx"].text = S.SET_SFX % roundi(float(values["sfx"]) * 100.0)
	_rows["bgm"].text = S.SET_BGM % roundi(float(values["bgm"]) * 100.0)
	_rows["shake"].text = S.SET_SHAKE % S.SHAKE_NAMES[str(values["shake"])]
	_rows["flash"].text = S.SET_FLASH % S.FLASH_NAMES[int(bool(values["flash"]))]
