# 窓なしで部屋の画面に全部の絵を一度ずつ描かせる: 区域ごとの部屋(奥の背景と床の模様)に、敵 6 種とボス 4 体を
# 状態(立つ・浮く・飛ぶ・倒れた)× 動き(act)の全部の組で並べ、光った・被弾・予兆・攻撃の印も重ねて描く。smoke の記録では出ない組も通す。
# 実行: python tools/gd.py run res://tools/draw_probe.gd   SCRIPT ERROR が無く、全部の部屋で描けば DRAW_OK。
extends SceneTree

const RoomView := preload("res://ui/room_view.gd")
const EnemyArt := preload("res://ui/enemy_art.gd")
const Sfx := preload("res://audio/sfx.gd")
const B := preload("res://core/balance.gd")


func _initialize() -> void:
	_run.call_deferred()


## 全部の組の敵(snapshot の形)。id は 1000 から。
static func every_combo() -> Array:
	var out: Array = []
	var id := 1000
	for kind: String in EnemyArt.KINDS:
		var r: float = float(B.BOSS[kind]["r"]) if kind.begins_with("boss_") else float(B.ENEMY_RADIUS[kind])
		for state: String in EnemyArt.STATES:
			for act: String in EnemyArt.ACTS:
				out.append({"id": id, "kind": kind, "pos": [100.0 + (id % 12) * 100.0, 100.0 + ((id / 12) % 6) * 100.0],
					"vel": [300.0 if id % 2 == 0 else -300.0, -200.0], "state": state, "facing": 1 if id % 2 == 0 else -1, "r": r,
					"act": act, "act_left": 30})
				id += 1
	return out


func _run() -> void:
	var ok := true
	var combos := every_combo()
	for id: String in ["1-1", "2-1", "3-7", "4-9"]:
		var v: Node2D = RoomView.new()
		v.sfx = Sfx.new()
		v.add_child(v.sfx)
		root.add_child(v)
		v.start(id)
		v.paused = true  # 部屋を進めない(描くのは止まらない)
		await process_frame
		var before: int = v.draws
		for k in 3:  # 何コマか進めて、繰り返しのコマも替わるように
			v.clock += 90
			v.art_ms += 90.0
			for e: Dictionary in combos:
				if e["state"] == "down":
					v.fx.downs[int(e["id"])] = v.clock - 100
				if int(e["id"]) % 3 == k:
					v.fx.flashes[int(e["id"])] = v.clock
				if int(e["id"]) % 2 == k % 2:  # ボスの被弾の姿(0.5.1)も、普段の姿と交互に描く
					v.fx.hurts[int(e["id"])] = v.clock
					v.fx.guards[int(e["id"])] = v.clock  # 跳ね返した・盾で受けた印(0.5.1)
				if B.BOSS.has(e["kind"]):  # ボスの構えは攻撃ごとの絵(0.5.1)。pattern の攻撃を順に替える
					var pattern: Array = B.BOSS[e["kind"]]["pattern"]
					e["attack"] = pattern[k % pattern.size()]
			v.snap["enemies"] = combos
			v.snap["bullets"] = [{"id": 1, "pos": [300.0, 200.0]}, {"id": 2, "pos": [700.0, 400.0]}]  # 弾の絵(0.5.1)
			v.snap["door"]["open"] = k % 2 == 0  # 扉の開いた・閉じたの絵(0.5.1)
			v.view.queue_redraw()
			v.queue_redraw()
			await process_frame
		var drawn: int = v.draws - before
		print("DRAW %s combos=%d drawn=%d bg=%s tiles=%s sheets=%d" % [id, combos.size(), drawn, not v.bg_sheet.is_empty(),
			not v.tile_sheet.is_empty(), v.art.sheets.size()])
		ok = ok and drawn >= 3 and not v.bg_sheet.is_empty() and not v.tile_sheet.is_empty() and v.art.sheets.size() == EnemyArt.KINDS.size()
		ok = ok and not v.door_sheet.is_empty() and not v.bullet_sheet.is_empty()
		v.queue_free()
		await process_frame
	if ok:
		print("DRAW_OK")
	quit(0 if ok else 1)
