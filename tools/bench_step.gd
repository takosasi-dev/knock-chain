# §8.2 の材料: 敵 20 体・飛んでいる物 20 個の時の world.step() 1 回の時間(中央値・最大)を測って印字する(窓なし)。
# python tools/gd.py run res://tools/bench_step.gd [tick の数]
# 止まった敵はすぐ飛ばし直し、毎 tick 20 体とも飛んでいる状態で測る。ヒットストップは毎 tick 0 に戻す(止めの tick は何もしないので測らない)。
# python tools/gd.py run res://tools/bench_step.gd rooms   全部屋の通しの記録を流して、部屋ごとの step() の時間(中央値・99%・最大)と一番重い部屋を印字する。
extends SceneTree

const B := preload("res://core/balance.gd")
const Rng := preload("res://core/rng.gd")
const World := preload("res://core/world.gd")
const TestFlight := preload("res://tests/test_flight.gd")
const RoomStore := preload("res://core/room_store.gd")
const Replay := preload("res://core/replay.gd")

const IDLE := {"move": 0, "aim": 0, "jump": false, "hit": false, "dodge": false}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0] == "rooms":
		_rooms()
		quit(0)
		return
	var n := args[0].to_int() if args.size() > 0 else 3000
	var rng := Rng.new(8)
	var pos: Array = []
	for i in 20:
		pos.append([80.0 + 56.0 * i, 120.0 + rng.unit() * 400.0])
	var w := World.new(TestFlight.box_room(pos), 1)
	var times: Array = []
	var flying_min := 99
	for t in n:
		for b in w.enemies:
			if b.state != "fly":
				var ang := rng.unit() * TAU
				w.launch(b.id, Vector2(cos(ang), sin(ang)) * (600.0 + rng.unit() * 1200.0))
				if b.state == "down":
					b.state = "fly"
		w.events()
		w.hitstop_left = 0
		var fly := w.enemies.filter(func(b: Variant) -> bool: return b.state == "fly").size()
		flying_min = mini(flying_min, fly)
		var t0 := Time.get_ticks_usec()
		w.step(IDLE)
		times.append(Time.get_ticks_usec() - t0)
	times.sort()
	var total := 0
	for x: int in times:
		total += x
	print("BENCH ticks=%d enemies=20 flying_min=%d median=%dus p99=%dus max=%dus mean=%dus (1 tick = %dus)" % [n, flying_min,
		times[n / 2], times[int(n * 0.99)], times[-1], total / n, 1000000 / B.TICK_HZ])
	quit(0)


## 全部屋の記録を流して step() を測る(失敗したら部屋の最初から、記録の続きを流す。テストと同じ)。
func _rooms() -> void:
	var worst := ["", 0.0]
	for id: String in RoomStore.list_ids():
		var rec := Replay.load_replay(id)
		var room: Dictionary = RoomStore.load_room(id)["room"]
		var w := World.new(room, int(rec["seed"]))
		var times: Array = []
		var most := 0
		for inp: Dictionary in Replay.expand(rec["inputs"]):
			if w.state() == "failed":
				w = World.new(room, int(rec["seed"]))
			var t0 := Time.get_ticks_usec()
			w.step(inp)
			times.append(Time.get_ticks_usec() - t0)
			w.events()
			most = maxi(most, w.enemies.size())
		times.sort()
		var p99: int = times[int(times.size() * 0.99)]
		print("ROOM %s ticks=%d bodies_max=%d median=%dus p99=%dus max=%dus" % [id, times.size(), most, times[times.size() / 2], p99, times[-1]])
		if p99 > worst[1]:
			worst = [id, p99]
	print("BENCH_ROOMS heaviest(p99)=%s %dus (1 tick = %dus)" % [worst[0], worst[1], 1000000 / B.TICK_HZ])
