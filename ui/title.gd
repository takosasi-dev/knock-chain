# タイトルの画面: 題名と「はじめる(区域選択へ)・設定・おわる」。保存が壊れていて新しく始めた時は 1 行出す(§10)。
extends "res://ui/screen.gd"

const S := preload("res://core/strings.gd")


func setup(save_broken: bool) -> void:
	backdrop(Kit.C_BG)
	add_label(S.TITLE, 96, Kit.C_FOCUS, 800)
	add_label(S.SUBTITLE, 30, Kit.C_TEXT, 500)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 40)
	box.add_child(gap)
	add_button("start", S.TITLE_START)
	add_button("settings", S.TITLE_SETTINGS)
	add_button("quit", S.TITLE_QUIT)
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 30)
	box.add_child(gap2)
	if save_broken:
		add_label(S.SAVE_BROKEN, 20, Kit.C_HP)
	add_label(S.MENU_HINT, 18, Kit.C_DIM)
