# 部屋に入力の列を流して、起きた事を印字する(部屋と記録を作る時の道具。窓なし)。
# python tools/gd.py run res://tools/try_replay.gd 1-2 "40:R,30:RH,300:"   (回数:文字 を , で区切る。文字は core/replay.gd の決まり)
# 最後の行は「RESULT 状態 倒した数/敵の数 最大連鎖 tick」。
extends SceneTree

const World := preload("res://core/world.gd")
const RoomStore := preload("res://core/room_store.gd")
const Replay := preload("res://core/replay.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var loaded := RoomStore.load_room(args[0])
	if not loaded["errors"].is_empty():
		print(loaded["errors"])
		quit(1)
		return
	var segs: Array = []
	for part: String in args[1].split(","):
		var kv := part.split(":")
		segs.append([kv[0].to_int(), kv[1] if kv.size() > 1 else ""])
	var w := World.new(loaded["room"], 1)
	for inp: Dictionary in Replay.expand(segs):
		w.step(inp)
		if OS.has_environment("KC_TRACE") and w.tick % 4 == 0:
			var t: Dictionary = w.snapshot()["enemies"][OS.get_environment("KC_TRACE").to_int()]
			if t["state"] == "fly" or t["state"] == "float":
				print("%5d trace %s %s hs=%d" % [w.tick, t["pos"], t["vel"], w.hitstop_left])
		for e: Dictionary in w.events():
			if e["type"] != "bounce" or OS.has_environment("KC_ALL"):
				print("%5d %s" % [w.tick, e])
	var s := w.snapshot()
	var down: int = s["enemies"].filter(func(e: Dictionary) -> bool: return e["state"] == "down").size()
	print("player ", s["player"]["pos"], " enemies ", s["enemies"].map(func(e: Dictionary) -> String: return "%s%s" % [e["state"][0], e["pos"]]))
	print("RESULT %s %d/%d %d %d" % [w.state(), down, s["enemies"].size(), w.max_chain, w.tick])
	quit(0)
