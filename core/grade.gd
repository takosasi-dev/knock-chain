# 部屋の評価(§9.8・FR-22・D-9): S・A・B・C を最大連鎖と被弾で決める。詰め部屋は成功で S(失敗は記録しない)。
# 時間は同じ評価どうしの比べに使う。部屋ごとの最高の残し方(merge_best)もここ(保存は save/save_store.gd)。
extends RefCounted

const B := preload("res://core/balance.gd")
const RANK := {"S": 4, "A": 3, "B": 2, "C": 1}


## 部屋の最高 {grade, best_chain, best_ticks} に今回の結果を混ぜた物を返す。
## grade は良い方、best_ticks はその評価を取った中で一番速い時間(§9.8: 時間は同じ評価どうしの比べ)、best_chain は一番長い連鎖。
## old が空なら今回がそのまま最高。
static func merge_best(old: Dictionary, grade: String, max_chain: int, ticks: int) -> Dictionary:
	if old.is_empty():
		return {"grade": grade, "best_chain": max_chain, "best_ticks": ticks}
	var out := old.duplicate()
	var r_new: int = RANK[grade]
	var r_old: int = RANK.get(old.get("grade"), 0)
	if r_new > r_old:
		out["grade"] = grade
		out["best_ticks"] = ticks
	elif r_new == r_old:
		out["best_ticks"] = mini(int(old.get("best_ticks", ticks)), ticks)
	out["best_chain"] = maxi(int(old.get("best_chain", 0)), max_chain)
	return out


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
