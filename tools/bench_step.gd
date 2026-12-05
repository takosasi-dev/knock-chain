# §8.2 の材料: 敵 20 体・飛んでいる物 20 個の時の world.step() 1 回の時間(中央値・最大)を測って印字する(窓なし)。
# python tools/gd.py run res://tools/bench_step.gd [tick の数]
# 止まった敵はすぐ飛ばし直し、毎 tick 20 体とも飛んでいる状態で測る。ヒットストップは毎 tick 0 に戻す(止めの tick は何もしないので測らない)。
extends SceneTree

const B := preload("res://core/balance.gd")
const Rng := preload("res://core/rng.gd")
const World := preload("res://core/world.gd")
const TestFlight := preload("res://tests/test_flight.gd")

const IDLE := {"move": 0, "aim": 0, "jump": false, "hit": false, "dodge": false}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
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
