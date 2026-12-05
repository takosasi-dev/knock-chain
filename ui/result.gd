# 結果の画面(FR-19・FR-22): 部屋を抜けた時の評価(大きく)・最大連鎖・被弾・時間と、新記録か・これまでの最高。
# 「次の部屋へ(区域の最後の部屋なら無い)・もう一度・区域選択へ」。戻る(Esc・B)は区域選択へ。
extends "res://ui/screen.gd"

const S := preload("res://core/strings.gd")


## info は room_clear の event に id を足した物 {id, grade, max_chain, hurt, ticks}。best は保存した後の最高。
func setup(info: Dictionary, best: Dictionary, new_record: bool, has_next: bool, area_opened: bool) -> void:
	backdrop(Kit.C_BG)
	add_label(S.RESULT_TITLE % info["id"], 36, Kit.C_TEXT, 700)
	var g: String = info["grade"]
	add_label(S.RESULT % g, 110, Kit.C_GRADE[g], 800)
	add_label(S.RESULT_DETAIL % [int(info["max_chain"]), int(info["hurt"]), float(info["ticks"]) / B.TICK_HZ], 30)
	if new_record:
		add_label(S.RESULT_NEW, 34, Kit.C_FOCUS, 800)
	elif not best.is_empty():
		add_label(S.BEST % [best["grade"], int(best["best_chain"]), float(best["best_ticks"]) / B.TICK_HZ], 24, Kit.C_DIM)
	if area_opened:
		add_label(S.RESULT_AREA_OPEN, 30, Kit.C_FOCUS, 700)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 24)
	box.add_child(gap)
	if has_next:
		add_button("next", S.RESULT_NEXT)
	add_button("retry", S.RESULT_RETRY)
	add_button("areas", S.RESULT_AREAS)
