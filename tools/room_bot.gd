# 部屋の通しの記録(data/replays/<部屋>.json)を作る bot: 先読みで「どの敵を・どちら側から・どの向きと溜めで殴るか」を全部試し、
# 一番よく倒せた(ボスを削れた・痛くなかった)手を選んでくり返す。world を写して試すので、選んだ手は本物でも同じに起きる(INV-1)。
# python tools/gd.py run res://tools/room_bot.gd 2-1 [--write] [--seed=1]   --write で記録を書く。最後の行の REPLAY は記録の inputs。
extends SceneTree

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const RoomStore := preload("res://core/room_store.gd")
const Replay := preload("res://core/replay.gd")
const Flight := preload("res://core/flight.gd")
const Player := preload("res://core/player.gd")
const Chain := preload("res://core/chain.gd")
const Rng := preload("res://core/rng.gd")
const Grade := preload("res://core/grade.gd")

const RELEASE_BUDGET := 360  # 殴るまでにかけてよい tick(超えたらその手はあきらめる)
const SETTLE_MAX := 420  # 殴った後、連鎖が終わるのを待つ上限
const TOTAL_MAX := 30000
const AIR_LEAD := 70.0  # 跳んで前斜め下で殴る時、跳ぶ前に手前に立つ距離
const AIMS := ["front", "up_front", "up", "down_front"]


## 試す手。kind: "hit"(id の敵を face 向きで aim・level で殴る)か "wait"(dir へ歩くか止まって n tick)。
class Plan:
	var kind := "hit"
	var id := -1
	var face := 1
	var aim := "front"
	var level := 1
	var dir := 0
	var n := 0

	func _to_string() -> String:
		return "wait(%d,%d)" % [dir, n] if kind == "wait" else "hit(#%d %s %s L%d)" % [id, "R" if face > 0 else "L", aim, level]


## 走らせている間の bot の覚え(跳び続ける tick)。手ごとに写す。
var _tries := 1  # やり直した回数(_score が使う)


class Ctl:
	var jump_hold := 0
	var t := 0
	var released := false
	var settle := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var id: String = args[0]
	var seed_value := 1
	for a: String in args:
		if a.begins_with("--seed="):
			seed_value = a.trim_prefix("--seed=").to_int()
	var loaded := RoomStore.load_room(id)
	if not loaded["errors"].is_empty():
		print(loaded["errors"])
		quit(1)
		return
	var room: Dictionary = loaded["room"]
	var w := World.new(room, seed_value)
	var keys: Array = []
	var tries := 1
	var t0 := Time.get_ticks_msec()
	var log: Array = []
	var best_chain := 0
	var ev_all: Array = []
	while keys.size() < TOTAL_MAX and w.state() != "cleared":
		if w.state() == "failed":  # 記録の再生と同じく、部屋の最初からやり直して続ける
			w = World.new(room, seed_value)
			tries += 1
			_tries = tries
		if w.door_open:
			var k := _to_door(w)
			keys.append(k)
			w.step(Replay.input_of(k))
			ev_all.append_array(w.events())
			continue
		var plans := _plans(w)
		var before := keys.size()
		if not plans.any(func(pl: Plan) -> bool: return pl.kind == "hit") and _targets(w).size() > 0:
			var nav := _nav_step(w)  # 届く敵がいない: 段を登るか降りる
			if not nav.is_empty():
				var nres := _run_nav(w, nav, keys)
				ev_all.append_array(nres["events"])
				log.append("%5d nav(%s x=%d) ok=%s ticks=%d" % [before, nav["kind"], int(nav["x"]), nres["ok"], keys.size() - before])
				continue
		var best := _choose(w, plans)
		var res := _run(w, best[0], keys)  # 本物の world で同じ手を流す
		ev_all.append_array(res["events"])
		log.append("%5d %s score=%.0f downs=%d boss=%d hurt=%d ticks=%d" % [before, best[0], best[1], res["downs"], res["boss"], res["hurt"], keys.size() - before])
	for e: Dictionary in ev_all:
		if e["type"] == "chain_end":
			best_chain = maxi(best_chain, int(e["count"]))
	for line: String in log:
		print(line)
	var segs: Array = []
	for k: String in keys:
		if not segs.is_empty() and segs[-1][1] == k:
			segs[-1][0] += 1
		else:
			segs.append([1, k])
	var clear: Array = ev_all.filter(func(e: Dictionary) -> bool: return e["type"] == "room_clear")
	print("STATE %s tries=%d ticks=%d hp=%d max_chain=%d best_chain_end=%d grade=%s segments=%d time=%dms" % [w.state(), tries, keys.size(),
		w.player.hp, w.max_chain, best_chain, clear[-1]["grade"] if not clear.is_empty() else "-", segs.size(), Time.get_ticks_msec() - t0])
	if "--write" in args and w.state() == "cleared":
		var doc := {"version": 1, "room": id, "seed": seed_value,
			"note": "tools/room_bot.gd が遊んだ記録(先読みで一番よく倒せる手を選ぶ)。部屋か値を変えたら回し直す", "inputs": segs}
		var f := FileAccess.open(ProjectSettings.globalize_path(Replay.DIR.path_join(id + ".json")), FileAccess.WRITE)
		f.store_string(JSON.stringify(doc) + "\n")
		f.close()
		print("WROTE ", id)
	print("REPLAY ", JSON.stringify(segs))
	quit(0 if w.state() == "cleared" else 1)


# --- 手を選ぶ -----------------------------------------------------------------------------------

## [一番よい手, 点]。
func _choose(w: World, plans: Array) -> Array:
	var best: Plan = null
	var best_score := -INF
	for plan: Plan in plans:
		var c := clone(w)
		var res := _run(c, plan, [])
		var s := _score(res, c)
		if s > best_score:
			best_score = s
			best = plan
	return [best, best_score]


func _score(res: Dictionary, c: World) -> float:
	# 痛いのは、体力が減っているほど・やり直した回数が多いほど重く見る(同じ負け方をくり返さない)
	var care := float(B.PLAYER_HP - c.player.hp + res["hurt"]) * float(_tries)
	var s: float = 100.0 * res["downs"] + 500.0 * res["boss"] - 160.0 * res["hurt"] * maxf(1.0, care) - 0.15 * res["ticks"]
	s += 40.0 * res["best_chain"]  # 同じ数を倒すなら、長い連鎖で
	if c.door_open:
		s += 2000.0
	if c.state() == "failed":
		s -= 100000.0
	if not res["released"] and res["kind"] == "hit":
		s -= 300.0
	return s


func _plans(w: World) -> Array:
	var out: Array = []
	var p := w.player
	for t: Flight.Body in w.enemies:
		if t.id == w.boss_id or (t.state != "stand" and t.state != "float"):
			continue
		for face: int in [1, -1]:
			for aim: String in AIMS:
				if not _reachable(w, t, face, aim):
					continue
				for level in [1, 2, 3]:
					if t.kind == "heavy" and level < 2:
						continue
					if aim == "down_front" and level == 3:
						continue
					var pl := Plan.new()
					pl.id = t.id
					pl.face = face
					pl.aim = aim
					pl.level = level
					out.append(pl)
	for d: int in [0, -1, 1]:  # 待つ・下がる(雑魚が湧くのを待つ・攻撃をよける)
		var pl := Plan.new()
		pl.kind = "wait"
		pl.dir = d
		pl.n = 60
		out.append(pl)
	return out


func _targets(w: World) -> Array:
	return w.enemies.filter(func(t: Flight.Body) -> bool: return t.id != w.boss_id and (t.state == "stand" or t.state == "float"))


## 地面に立って(down_front は跳んで)その向きで殴りの円が届きそうか。立つ所が画面と壁の中にあるか。
## on を渡すと、その段の上に立った時で見る(段の外なら偽)。
func _reachable(w: World, t: Flight.Body, face: int, aim: String, on: Rect2 = Rect2()) -> bool:
	var a: Array = B.HIT_AREA[aim]
	var x := t.pos.x - face * float(a[0]) - (face * AIR_LEAD if aim == "down_front" else 0.0)
	if x < 30.0 or x > B.SCREEN_W - 30.0:
		return false
	var feet := _floor_at(w, x) if on.size.x == 0.0 else on.position.y
	if on.size.x > 0.0 and (x < on.position.x + 16.0 or x > on.end.x - 16.0):
		return false
	if feet < 0.0:
		return false
	var box := Rect2(x - B.PLAYER_W / 2.0, feet - B.PLAYER_H, B.PLAYER_W, B.PLAYER_H)
	if w.solids.any(func(s: Rect2) -> bool: return s.intersects(box)):
		return false
	var reach := float(a[2]) + t.r
	var lo := feet - float(a[1])  # 殴りの円の真ん中の高さ(立っている時)
	if aim == "down_front":  # 跳んでいる間の高さのどこか(跳ぶ高さは約 120 px)
		return t.pos.y > lo - 130.0 - reach and t.pos.y < lo + reach and t.pos.y > feet - 200.0
	return absf(t.pos.y - lo) < reach - 4.0


## x に立った時の足元の高さ(上から一番近い床の上面。自分の今の床より上の段には乗らない)。無ければ -1。
func _floor_at(w: World, x: float) -> float:
	var best := INF
	var cur := w.player.pos.y
	for s: Rect2 in w.solids:
		if x >= s.position.x and x <= s.end.x and s.position.y >= cur - 1.0 and s.position.y < best and s.position.y <= B.SCREEN_H - 1.0:
			best = s.position.y
	return best if best < INF else -1.0


# --- 段の行き来 ---------------------------------------------------------------------------------

## 段(立てる上面)の一覧。壁(上面が画面の上の方の物)と画面の外の見えない壁は除く。
func _surfaces(w: World) -> Array:
	return w.solids.filter(func(s: Rect2) -> bool:
		return s.size.x >= 40.0 and s.position.y >= 120.0 and s.position.y < B.SCREEN_H and s.position.x < B.SCREEN_W and s.end.x > 0.0)


func _box_free(w: World, x: float, feet: float) -> bool:
	var box := Rect2(x - B.PLAYER_W / 2.0, feet - B.PLAYER_H, B.PLAYER_W, B.PLAYER_H)
	return not w.solids.any(func(s: Rect2) -> bool: return s.intersects(box))


## 段 s1 から 1 回で行ける段: 跳んで登る(上面が 112 px 以内に高く、縁の外の足場から)か、縁から歩いて降りる。
## [{to: 段, kind: "up"|"down", x: 踏み切る所, dir: 進む向き}]
func _moves(w: World, s1: Rect2, surfs: Array) -> Array:
	var out: Array = []
	for s2: Rect2 in surfs:
		if s2 == s1 or s2.position.y >= s1.position.y or s1.position.y - s2.position.y > 112.0:
			continue
		for side: int in [-1, 1]:  # 左の縁の外から右へ、右の縁の外から左へ
			var x := s2.position.x - 34.0 if side < 0 else s2.end.x + 34.0
			x = clampf(x, s1.position.x + 16.0, s1.end.x - 16.0)  # 縁の外の足場が狭ければ、乗っている段の端から
			var outside := s2.position.x - x >= 22.0 if side < 0 else x - s2.end.x >= 22.0  # 跳んで段の裏に頭をぶつけない
			if outside and _box_free(w, x, s1.position.y):
				out.append({"to": s2, "kind": "up", "x": x, "dir": -side})
	for side: int in [-1, 1]:
		var x := s1.position.x - 26.0 if side < 0 else s1.end.x + 26.0
		var land := Rect2()
		for s: Rect2 in surfs:
			if s.position.y > s1.position.y and x >= s.position.x and x <= s.end.x and (land.size.x == 0.0 or s.position.y < land.position.y):
				land = s
		if land.size.x > 0.0 and _box_free(w, x, land.position.y):
			out.append({"to": land, "kind": "down", "x": x, "dir": side})
	return out


## 届く敵がいる段まで、段を幅優先でたどり、最初の 1 回の動きを返す(無ければ空)。
func _nav_step(w: World) -> Dictionary:
	var surfs := _surfaces(w)
	var p := w.player
	var cur := Rect2()
	for s: Rect2 in surfs:
		if absf(s.position.y - p.pos.y) < 1.0 and p.pos.x >= s.position.x - 10.0 and p.pos.x <= s.end.x + 10.0:
			cur = s
	if cur.size.x == 0.0:
		return {}
	var targets := _targets(w)
	var first := {cur: {}}
	var queue: Array = [cur]
	while not queue.is_empty():
		var s: Rect2 = queue.pop_front()
		if s != cur and _goal(w, s, targets):
			return first[s]
		for mv: Dictionary in _moves(w, s, surfs):
			if not first.has(mv["to"]):
				first[mv["to"]] = mv if s == cur else first[s]
				queue.append(mv["to"])
	return {}


func _goal(w: World, s: Rect2, targets: Array) -> bool:
	for t: Flight.Body in targets:
		for face: int in [1, -1]:
			for aim: String in AIMS:
				if _reachable(w, t, face, aim, s):
					return true
	return false


## 段の動きを流す: 踏み切る所へ歩く → 登るなら跳んで、足が上面より高くなったら段の方へ。降りるなら縁の外へ歩く。着いたら終わり。
func _run_nav(w: World, mv: Dictionary, keys: Array) -> Dictionary:
	var ctl := Ctl.new()
	var to: Rect2 = mv["to"]
	var dir: int = mv["dir"]
	var res := {"ok": false, "events": []}
	var started := false
	for i in 400:
		if w.state() != "playing":
			break
		var p := w.player
		if started and p.on_ground and absf(p.pos.y - to.position.y) < 1.0:
			res["ok"] = true
			break
		var k := ""
		var dx: float = mv["x"] - p.pos.x
		if not started:
			if absf(dx) > 3.0:
				k = "R" if dx > 0 else "L"
			elif p.on_ground:
				started = true
		if started:
			if mv["kind"] == "down":
				k = _face_key(dir)
			else:
				if p.on_ground and p.pos.y > to.position.y + 1.0:
					ctl.jump_hold = 36
				if p.pos.y < to.position.y - 2.0:
					k = _face_key(dir)
		k = _reflex(w, k, ctl)
		keys.append(k)
		w.step(Replay.input_of(k))
		res["events"].append_array(w.events())
	return res


# --- 手を流す -----------------------------------------------------------------------------------

## 手を world に流す(keys に入力を足す)。殴るまで(か待ちの長さ)+ 連鎖が終わるまで。
## {kind, released, downs, boss, hurt, ticks, best_chain, events}
func _run(w: World, plan: Plan, keys: Array) -> Dictionary:
	var ctl := Ctl.new()
	var res := {"kind": plan.kind, "released": false, "downs": 0, "boss": 0, "hurt": 0, "ticks": 0, "best_chain": 0, "events": []}
	var limit := RELEASE_BUDGET + SETTLE_MAX
	for i in limit:
		if w.state() != "playing":
			break
		var k := ""
		if plan.kind == "wait":
			if ctl.t >= plan.n:
				break
			k = ("R" if plan.dir > 0 else ("L" if plan.dir < 0 else ""))
		elif not ctl.released:
			if ctl.t >= RELEASE_BUDGET or w.enemies[plan.id].state not in ["stand", "float"]:
				break
			k = _hit_keys(w, plan, ctl)
		else:
			ctl.settle += 1
			var busy := w.chain.active or w.hitstop_left > 0 or w.enemies.any(func(b: Flight.Body) -> bool: return b.state == "fly")
			if not busy or ctl.settle > SETTLE_MAX:
				break
		k = _reflex(w, k, ctl)
		var was_charging := w.player.charging
		keys.append(k)
		w.step(Replay.input_of(k))
		ctl.t += 1
		res["ticks"] += 1
		if was_charging and not w.player.charging and plan.kind == "hit" and not "K" in k:
			ctl.released = true
			res["released"] = true
		for e: Dictionary in w.events():
			res["events"].append(e)
			match e["type"]:
				"down":
					if int(e["id"]) != w.boss_id:
						res["downs"] += 1
				"boss_hit":
					res["boss"] += 1
				"player_hurt":
					res["hurt"] += 1
				"chain_end":
					res["best_chain"] = maxi(res["best_chain"], int(e["count"]))
	return res


func _face_key(face: int) -> String:
	return "R" if face > 0 else "L"


## 殴る手の 1 tick の入力: 立つ所へ歩く → 近くで溜め始める → 向きを合わせる →(前斜め下は跳ぶ)→ 届いたら離す。
func _hit_keys(w: World, plan: Plan, ctl: Ctl) -> String:
	var p := w.player
	var t: Flight.Body = w.enemies[plan.id]
	var a: Array = B.HIT_AREA[plan.aim]
	var air := plan.aim == "down_front"
	var want := t.pos.x - plan.face * float(a[0]) - (plan.face * AIR_LEAD if air else 0.0)
	var dx := want - p.pos.x
	var k := ""
	var need: int = B.CHARGE_TICKS[plan.level]
	if p.charging:
		if p.charge >= need and p.facing == plan.face and _in_reach(w, plan, t):
			return _release_keys(plan)  # 離す(H を外す)
		k += "H"
	elif p.recover == 0 and absf(dx) < 40.0 and (not air or p.on_ground):
		k += "H"
	if air:
		if p.on_ground and p.charging and p.charge >= need - 24 and absf(dx) < 10.0 and p.facing == plan.face:
			ctl.jump_hold = 34
		if not p.on_ground or ctl.jump_hold > 0:
			return k + "J" + _face_key(plan.face) if ctl.jump_hold > 0 else k + _face_key(plan.face)
	if absf(dx) > 3.0:
		k += "R" if dx > 0 else "L"
	elif p.facing != plan.face:
		k += _face_key(plan.face)
	if plan.aim == "up" or plan.aim == "up_front":
		k += "U"
	return k


func _release_keys(plan: Plan) -> String:
	match plan.aim:
		"up":
			return "U"
		"up_front":
			return "U" + _face_key(plan.face)
		"down_front":
			return "D" + _face_key(plan.face)
	return ""


## 離したら、その向きの殴りの円の一番近い敵が plan の敵か(world._strike と同じ選び方)。
func _in_reach(w: World, plan: Plan, t: Flight.Body) -> bool:
	var p := w.player
	var a: Array = B.HIT_AREA[plan.aim]
	if plan.aim == "down_front" and p.on_ground:
		return false
	var center := p.pos + Vector2(float(a[0]) * plan.face, -float(a[1]))
	var best: Flight.Body = null
	var best_d := INF
	for b: Flight.Body in w.enemies:
		if b.state != "stand" and b.state != "float" or b.id == w.boss_id:
			continue
		var d := center.distance_to(b.pos)
		if d < float(a[2]) + b.r - 4.0 and d < best_d:
			best = b
			best_d = d
	return best == t


## よける: 弾が当たりそう・地響きが落ちてくる・突進してくる・真上から落ちてくる時に跳ぶか避ける。k は手の入力。
func _reflex(w: World, k: String, ctl: Ctl) -> String:
	var p := w.player
	if ctl.jump_hold > 0:
		ctl.jump_hold -= 1
		return k if "J" in k else k + "J"
	var box := p.box().grow(6.0)
	for bl: Dictionary in w.bullets:
		var bp: Vector2 = bl["pos"]
		var bv: Vector2 = bl["vel"]
		for s in range(1, 16):
			if Flight.circle_box(bp + bv * B.DT * s, B.BULLET_R, box):
				if p.dodge_cool == 0 and p.dodge_left == 0 and s <= 8:
					return "K" + ("R" if bv.x < 0.0 else "L")  # 弾の来る方へ踏み込んですり抜ける(踏み込みの間は無敵)
				if p.on_ground and s >= 6:
					ctl.jump_hold = 30
					return k.replace("H", "") + "J" if not p.charging else k + "J"
				break
	var bs := w.boss()
	if bs != null and bs.state == "stand":
		var dx := absf(bs.pos.x - p.pos.x)
		var pr: Dictionary = B.BOSS[bs.kind]
		if bs.act == "jump" and bs.vel.y > 560.0 and p.on_ground and dx <= float(pr.get("stomp_range", 0.0)) + 60.0:
			ctl.jump_hold = 40
			return k + "J"
		if bs.act == "drop" and p.on_ground:
			if dx < bs.r + 50.0:
				return "K" + ("L" if p.pos.x < bs.pos.x else "R") if p.dodge_cool == 0 else ("L" if p.pos.x < bs.pos.x else "R")
			if bs.pos.y > bs.origin.y + 120.0 and dx <= float(pr["stomp_range"]) + 60.0:
				ctl.jump_hold = 40
				return k + "J"
		if bs.act == "windup" and bs.attack == "drop" and dx < bs.r + 60.0 and bs.act_t < 30:
			return ("L" if p.pos.x < bs.pos.x else "R") + ("H" if p.charging else "")
		var coming := bs.act == "attack" and signf(p.pos.x - bs.pos.x) == float(bs.facing) and dx < bs.r + 90.0
		if coming and p.dodge_cool == 0 and p.dodge_left == 0:
			return "K" + ("R" if bs.pos.x > p.pos.x else "L")
	return k


## 扉へ歩く(止まったら跳ぶ)。
## 扉より高い段にいる時は、扉に近い方の縁から降りる。
func _to_door(w: World) -> String:
	var p := w.player
	var gx := float(w.room["door"][0])
	if p.on_ground and p.pos.y < float(w.room["door"][1]) - 1.0:
		for s: Rect2 in _surfaces(w):
			if absf(s.position.y - p.pos.y) < 1.0 and p.pos.x >= s.position.x - B.PLAYER_W / 2.0 - 1.0 and p.pos.x <= s.end.x + B.PLAYER_W / 2.0 + 1.0:
				var left := s.position.x - B.PLAYER_W
				var right := s.end.x + B.PLAYER_W
				gx = left if absf(gx - left) < absf(gx - right) and left > 40.0 or right > B.SCREEN_W - 40.0 else right
	var dx := gx - p.pos.x
	var k := "R" if dx > 0 else "L"
	if p.on_ground and absf(dx) > 4.0 and w.tick % 20 == 0 and not _box_free(w, p.pos.x + signf(dx) * 4.0, p.pos.y):
		k += "J"  # 前がふさがっていたら跳ぶ
	return k


# --- world を写す -------------------------------------------------------------------------------

## world を深く写す(部屋の json は共有。読むだけなので)。
static func clone(w: World) -> World:
	var c := World.new(w.room, 1)
	_copy(w, c)
	return c


static func _copy(src: Object, dst: Object) -> void:
	for prop: Dictionary in src.get_property_list():
		if not (int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var name: String = prop["name"]
		if name == "room":
			dst.set(name, src.get(name))
		else:
			dst.set(name, _dup(src.get(name)))


static func _dup(v: Variant) -> Variant:
	match typeof(v):
		TYPE_OBJECT:
			if v == null:
				return null
			var o: Object
			if v is Player:
				o = Player.new(Vector2.ZERO)
			elif v is Rng:
				o = Rng.new(1)
			else:
				o = (v as Object).get_script().new()
			_copy(v, o)
			return o
		TYPE_ARRAY:
			var arr: Array = (v as Array).duplicate(false)
			for i in arr.size():
				arr[i] = _dup(arr[i])
			return arr
		TYPE_DICTIONARY:
			return (v as Dictionary).duplicate(true)
	return v
