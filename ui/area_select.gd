# 区域選択の画面(FR-23): data/rooms にある区域ごとに部屋を並べる。開いた区域の部屋は好きな順に選べる(順番の鍵は無い)。
# 区域は「前の区域のボスを倒すと開く」(保存の areas_open)。部屋のボタンには番号・種類・最高の評価、選んでいる部屋の最高を下に出す。
# 部屋を選ぶと chosen("room:<id>")、戻ると chosen("back")。
extends "res://ui/screen.gd"

const S := preload("res://core/strings.gd")
const COLUMNS := 5

var detail: Label
var _best := {}  # 部屋の id → 最高(保存の rooms)


## ids は全部屋の id(区域の順)、kinds は id → 部屋の種類、best は id → 最高、areas_open は開いている区域の数。
## focus_id の部屋のボタンを最初に選ぶ(戻ってきた時に、さっきの部屋のまま)。
func setup(ids: Array, kinds: Dictionary, best: Dictionary, areas_open: int, focus_id: String) -> void:
	_best = best
	backdrop(Kit.C_BG)
	add_label(S.AREA_SELECT, 48, Kit.C_FOCUS, 800)
	add_label(S.AREA_HINT, 22, Kit.C_DIM)
	var areas: Array = []
	for id: String in ids:
		var a := int(id.split("-")[0])
		if not a in areas:
			areas.append(a)
	for a: int in areas:
		if a > areas_open:
			add_label(S.AREA_LOCKED % a, 24, Kit.C_DIM)
			continue
		add_label(S.AREA % a, 32, Kit.C_TEXT, 700)
		var grid := GridContainer.new()
		grid.columns = COLUMNS
		grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		grid.add_theme_constant_override("h_separation", 14)
		grid.add_theme_constant_override("v_separation", 14)
		box.add_child(grid)
		for id: String in ids:
			if int(id.split("-")[0]) != a:
				continue
			var g: String = best.get(id, {}).get("grade", S.NO_GRADE)
			var b := Kit.button("room_" + id, S.ROOM_TILE % [id, S.ROOM_KINDS.get(kinds.get(id, ""), ""), g], 24, 180.0)
			b.custom_minimum_size.y = 120
			b.pressed.connect(func() -> void: chosen.emit("room:" + id))
			b.focus_entered.connect(_show_best.bind(id))
			grid.add_child(b)
			if first_focus == null or id == focus_id:
				first_focus = b
	detail = add_label("", 24, Kit.C_TEXT)
	add_button("back", S.BACK).custom_minimum_size.x = 240


func _show_best(id: String) -> void:
	var r: Dictionary = _best.get(id, {})
	detail.text = S.BEST_NONE if r.is_empty() else S.BEST % [r["grade"], int(r["best_chain"]), float(r["best_ticks"]) / B.TICK_HZ]
