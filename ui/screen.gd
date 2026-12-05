# 画面(タイトル・区域選択・結果・設定・一時停止)の土台: 全面の Control に見た目(Kit.theme)を掛け、ボタンを縦に並べる。
# ボタンを押すと chosen(名前) を出す。「戻る」(Esc・K・B ボタン)は chosen("back")。フォーカスの移動は Godot の ui_up/ui_down 等に任せる。
# 画面の切り替えは main.gd が chosen を受けて決める(ここは選ばれた事を知らせるだけ)。
extends Control

const Kit := preload("res://ui/kit.gd")
const B := preload("res://core/balance.gd")

signal chosen(what: String)

var first_focus: Control
var box := VBoxContainer.new()  # 真ん中の縦の並び


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = Kit.theme()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 14)
	add_child(box)


## 背景を塗る(一時停止は部屋の上に半分透ける色)。
func backdrop(c: Color) -> void:
	var r := ColorRect.new()
	r.color = c
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	move_child(r, 0)


func add_label(text: String, font_size: int, color: Color = Kit.C_TEXT, weight: int = 500) -> Label:
	var l := Kit.label(text, font_size, color, weight)
	box.add_child(l)
	return l


func add_button(id: String, text: String, parent: Control = null) -> Button:
	var b := Kit.button(id, text)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func() -> void: chosen.emit(id))
	(parent if parent != null else box).add_child(b)
	if first_focus == null:
		first_focus = b
	return b


func focus_first() -> void:
	if first_focus != null and first_focus.is_inside_tree():
		first_focus.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel", false):
		accept_event()
		chosen.emit("back")
