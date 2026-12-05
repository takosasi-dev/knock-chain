# ボスの部屋の通しの記録(data/replays/<部屋>.json)を作る道具: 簡単な決まりで遊ぶ bot を world に流し、入力を「回数:文字」にまとめて印字する。
# 決まり: 地響きが落ちてくる直前に跳ぶ・突進の直前に避けるでボスをすり抜ける・それ以外は雑魚の「ボスと反対の側」に回って、ボスの方へ溜め 1 で飛ばす。
# python tools/gd.py run res://tools/boss_bot.gd 1-9   最後の行の REPLAY の後ろを記録の inputs に貼る。失敗したら(テストと同じく)部屋の最初から続ける。
extends SceneTree

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const RoomStore := preload("res://core/room_store.gd")
const Replay := preload("res://core/replay.gd")
const Flight := preload("res://core/flight.gd")

var _jump_hold := 0


func _initialize() -> void:
	var id: String = OS.get_cmdline_user_args()[0]
	var room: Dictionary = RoomStore.load_room(id)["room"]
	var w := World.new(room, 1)
	var keys: Array = []
	var tries := 1
	for t in 30000:
		if w.state() == "failed":
			w = World.new(room, 1)
			tries += 1
		if w.state() == "cleared":
			break
		var k := decide(w)
		keys.append(k)
		w.step(Replay.input_of(k))
		for e: Dictionary in w.events():
			if OS.has_environment("KC_TRACE") and e["type"] in ["hit", "boss_hit", "player_hurt", "telegraph", "spawn", "launch", "block", "boss_stomp", "room_fail"]:
				print("%5d %s p=%s boss=%s %s" % [w.tick, e, w.player.pos.round(), w.boss().pos.round(), w.boss().act])
	var segs: Array = []
	for k: String in keys:
		if not segs.is_empty() and segs[-1][1] == k:
			segs[-1][0] += 1
		else:
			segs.append([1, k])
	print("STATE %s tries=%d ticks=%d hp=%d boss_hp=%d segments=%d" % [w.state(), tries, keys.size(), w.player.hp,
		w.boss().hp, segs.size()])
	print("REPLAY ", JSON.stringify(segs))
	quit(0)


func decide(w: World) -> String:
	var p := w.player
	var bs := w.boss()
	var toward := "R" if bs.pos.x > p.pos.x else "L"
	if _jump_hold > 0:
		_jump_hold -= 1
		return "J"
	if bs.state == "down":  # 扉へ歩く
		return "R" if float(w.room["door"][0]) > p.pos.x else "L"
	var dx := absf(bs.pos.x - p.pos.x)
	var pr: Dictionary = B.BOSS[bs.kind]
	if bs.act == "jump" and bs.vel.y > 560.0 and p.on_ground and dx <= float(pr["stomp_range"]) + 60.0:
		_jump_hold = 40
		return "J"
	var coming := bs.act == "attack" and signf(p.pos.x - bs.pos.x) == float(bs.facing) and dx < bs.r + 90.0
	if coming and p.dodge_cool == 0 and p.dodge_left == 0:
		return "K" + toward  # 突進してくるボスへ踏み込んですり抜ける(踏み込みの間は無敵)
	# 雑魚を選ぶ: 床に立っていて一番近い物
	var best: Flight.Body = null
	for e: Flight.Body in w.enemies:
		if e.id == w.boss_id or e.state != "stand" or e.pos.y < 560.0:
			continue
		if best == null or absf(e.pos.x - p.pos.x) < absf(best.pos.x - p.pos.x):
			best = e
	if best == null:
		return "L" if p.pos.x > 640.0 else "R"  # 湧くのを待つ(ボスから離れる)
	var dir := 1 if bs.pos.x > best.pos.x else -1
	var want := best.pos.x - dir * 52.0
	var face := "R" if dir > 0 else "L"
	if p.charging:
		if p.charge >= B.CHARGE_TICKS[1] + 2 and absf(p.pos.x - want) < 30.0 and p.facing == dir:
			return face  # 離して前へ溜め 1
		if absf(p.pos.x - want) > 6.0:
			return "H" + ("R" if want > p.pos.x else "L")
		return "H" if p.facing == dir else "H" + face
	if absf(p.pos.x - want) > 40.0:
		return "R" if want > p.pos.x else "L"
	return "H" + face
