# 部屋の評価(§9.8・FR-22・D-9): S・A・B・C を最大連鎖と被弾で決める。詰め部屋は成功で S(失敗は記録しない)。
# 時間は同じ評価どうしの比べに使う(部屋ごとの最高を比べて残すのは、保存と一緒に Phase 3)。
extends RefCounted

const B := preload("res://core/balance.gd")


static func of(room: Dictionary, max_chain: int, hurt: int) -> String:
	if room["kind"] == "puzzle":
		return "S"
	var g: Dictionary = room["grade"]
	if max_chain >= int(g["s_chain"]) and hurt == 0:
		return "S"
	if max_chain >= int(g["a_chain"]):
		return "A"
	if hurt <= B.GRADE_B_MAX_HURT:
		return "B"
	return "C"
