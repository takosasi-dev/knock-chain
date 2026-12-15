# 絵の通り道のテスト: シートの表が共通 §5.3 の形で読め、動きとコマの数・印・足元の点が合う。色の表が palette.py と同じ。
# 敵とボス(Phase 5): 全部の種類にシートがあり、core の状態 × act の全部の組が描ける動きになる・足元の点が体の円の中心・絵が当たりの円を囲む・
# 飛んでいる敵は立っている敵と違う動きで回る。区域ごとの背景と床の模様がある。
extends "res://tests/suite.gd"

const Sprites := preload("res://ui/sprites.gd")
const Actor := preload("res://ui/actor.gd")
const Kit := preload("res://ui/kit.gd")
const EnemyArt := preload("res://ui/enemy_art.gd")
const B := preload("res://core/balance.gd")
const Fx := preload("res://ui/fx.gd")


func test_player_sheet_loads() -> bool:
	var s := Sprites.load_sheet("player")
	ok(not s.is_empty(), "player のシートを読めない")
	if s.is_empty():
		return true
	var f: SpriteFrames = s["frames"]
	for anim: String in ["idle", "run", "hit"]:
		ok(f.has_animation(anim), "動き %s が無い" % anim)
		ok(f.get_frame_count(anim) >= 2, "動き %s のコマが少ない" % anim)
	eq(f.get_animation_loop("hit"), false, "殴るは繰り返さない")
	eq(f.get_animation_loop("run"), true, "走るは繰り返す")
	eq(float(s["scale"]), 0.5, "2 倍で描いて半分で出す(共通 §5.2)")
	# 跳ぶ(上がる・落ちるの 2 コマ)と避けるは自分の絵(Phase 5 前半までは走るの 1 コマで代わりだった)
	eq(f.get_frame_count("jump"), 2, "跳ぶは上がる・落ちるの 2 コマ")
	ok(f.has_animation("dodge") and f.get_frame_count("dodge") >= 2, "避けるの絵")
	eq(f.get_animation_loop("dodge"), false, "避けるは繰り返さない")
	var run0: AtlasTexture = f.get_frame_texture("run", 1)
	for anim: String in ["jump", "dodge"]:
		ok((f.get_frame_texture(anim, 0) as AtlasTexture).region != run0.region, "%s は走るのコマと別" % anim)
	return true


func test_player_jump_holds_rise_then_fall() -> bool:
	# 跳ぶの絵は上下の速さでコマを選んで止める。止めたまま上がる → 落ちるへ替わる(Actor.show_anim が同じ動きでもコマを替える)
	var RoomView: Script = load("res://ui/room_view.gd")
	eq(RoomView.jump_frame(-500.0), 0, "上がる")
	eq(RoomView.jump_frame(300.0), 1, "落ちる")
	var a: AnimatedSprite2D = Actor.new()
	a.setup(Sprites.load_sheet("player"), "idle", 1)
	a.show_anim("jump", 1, 0, true)
	eq(a.frame, 0, "上がるのコマ")
	a.show_anim("jump", 1, 1, true)
	eq(a.frame, 1, "止めたまま落ちるのコマへ")
	ok(not a.is_playing(), "止まっている")
	a.free()
	return true


func test_boss_hurt_pose_shows_without_flash() -> bool:
	# ボスの被弾は白い光の丸だけだった(光を切ると何も出ない)。0.5.1 から被弾の姿(目をつぶってのけぞる)を光の設定に関わらず出す
	var fx := Fx.new()
	fx.flash_on = false
	fx.on_event({"type": "boss_hit", "id": 7, "hp": 3}, 1000)
	eq(fx.flash_ids(1000).size(), 0, "光なしは光らない")
	ok(fx.hurt(7, 1000) and fx.hurt(7, 1000 + B.BOSS_HURT_MS - 1), "光なしでも被弾の姿")
	ok(not fx.hurt(7, 1000 + B.BOSS_HURT_MS), "長さが過ぎたら戻る")
	ok(not fx.hurt(8, 1000), "当たっていないボスは普段の姿")
	var art := EnemyArt.new()
	for kind: String in ["boss_1", "boss_2", "boss_3", "boss_4"]:
		var f: SpriteFrames = art.sheets[kind]["frames"]
		ok(f.has_animation("hurt"), "%s の被弾の絵" % kind)
		for act: String in ["", "walk", "rest", "jump", "low", "rise", "hover"]:
			eq(art.anim_of(kind, "stand", act, true), "hurt", "%s %s で被弾" % [kind, act])
		for act: String in ["attack", "drop"]:  # 突進・落下(体が痛い間)は攻撃の絵のまま(危ない間を被弾の姿で隠さない)
			eq(art.anim_of(kind, "stand", act, true), "attack", "%s %s は被弾でも攻撃の絵" % [kind, act])
		ok(art.anim_of(kind, "stand", "windup", true).begins_with("windup"), "%s の予兆は被弾で隠さない" % kind)
		eq(art.anim_of(kind, "down", "", true), "down", "%s の倒れたは被弾より先" % kind)
		ok(f.get_frame_texture("hurt", 0).region != f.get_frame_texture("idle", 0).region, "%s の被弾は待機と別のコマ" % kind)
	eq(art.anim_of("light", "stand", "walk", true), "walk", "雑魚は被弾の絵を持たない(当たると飛ぶ)")
	return true


func test_sheet_counts_match_json() -> bool:
	var names: Array = Array(DirAccess.get_files_at(Sprites.DIR)).filter(func(f: String) -> bool: return f.ends_with(".json"))
	ok(names.size() >= 13, "シートが自分・敵 6・ボス 4・背景・模様の 13 以上: %s" % [names])
	for f: String in names:
		var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Sprites.DIR.path_join(f)))
		var s := Sprites.load_sheet(f.get_basename())
		ok(not s.is_empty(), "%s を読めない" % f)
		if s.is_empty():
			continue
		for anim: String in doc["animations"]:
			eq(s["frames"].get_frame_count(anim), doc["animations"][anim]["frames"].size(), "%s/%s のコマの数" % [f, anim])
	return true


func test_every_enemy_state_has_an_animation() -> bool:
	# core の状態 × act の全部の組で、シートにある動きを選ぶ(無い動きを選ぶと書き出した exe では黙って描かれない)
	var art := EnemyArt.new()
	eq(art.sheets.size(), EnemyArt.KINDS.size(), "敵 6 種とボス 4 体のシートが全部ある")
	for kind: String in EnemyArt.KINDS:
		for state: String in EnemyArt.STATES:
			for act: String in EnemyArt.ACTS:
				var anim := art.anim_of(kind, state, act)
				ok(anim != "" and art.sheets.has(kind) and art.sheets[kind]["frames"].has_animation(anim), "%s %s %s → %s" % [kind, state, act, anim])
	for kind: String in ["light", "heavy", "bomb", "shooter"]:
		eq(art.anim_of(kind, "stand", "windup"), "windup", "%s は予兆の構えの絵を持つ" % kind)
	for kind: String in ["light", "heavy", "shield", "bomb", "floater", "shooter"]:
		eq(art.anim_of(kind, "fly", ""), "fly", "%s は飛んでいる絵を持つ" % kind)
		eq(art.anim_of(kind, "float", "walk"), "float", "%s は浮いた絵を持つ" % kind)
		eq(art.anim_of(kind, "down", "attack"), "down", "%s は倒れた絵を持つ" % kind)
	return true


func test_boss_windup_differs_by_attack() -> bool:
	# ボスの構え(予兆)は攻撃ごとに別の絵(0.5.1)。core の snapshot に次の攻撃は無いので、room_view がボスの体の attack を足す
	var art := EnemyArt.new()
	for kind: String in ["boss_1", "boss_2", "boss_3", "boss_4"]:
		var f: SpriteFrames = art.sheets[kind]["frames"]
		var pattern: Array = B.BOSS[kind]["pattern"]
		var regions := {}
		for atk: String in pattern:
			var anim := art.anim_of(kind, "stand", "windup", false, atk)
			eq(anim, "windup_" + atk, "%s の %s の構え" % [kind, atk])
			ok(f.has_animation(anim) and f.get_frame_count(anim) >= 2, "%s に %s の絵" % [kind, anim])
			regions[(f.get_frame_texture(anim, 0) as AtlasTexture).region] = true
			eq(art.anim_of(kind, "stand", "windup", true, atk), anim, "%s の構えは被弾でも隠さない" % kind)
		eq(regions.size(), pattern.size(), "%s の攻撃ごとの構えは別のコマ" % kind)
		eq(art.anim_of(kind, "stand", "windup", false, ""), "windup_" + str(pattern[0]), "%s の攻撃が分からない時は最初の攻撃の構え" % kind)
	# room_view は部屋のボスが構えた時、snapshot のボスに構えている攻撃を足す
	var RoomView: Script = load("res://ui/room_view.gd")
	var v: Node2D = RoomView.new()
	v.start("1-9")
	var seen := ""
	for i in 1200:
		v.world.step({"move": 0, "aim": 0, "jump": false, "hit": false, "dodge": false})
		if v.world.boss().act == "windup":
			var s: Dictionary = v.take_snapshot()
			for e: Dictionary in s["enemies"]:
				if int(e["id"]) == v.world.boss().id:
					seen = str(e.get("attack", ""))
			break
	ok(seen in B.BOSS["boss_1"]["pattern"], "構えたボスの攻撃が snapshot に入る: %s" % seen)
	v.free()
	return true


func test_enemy_sheets_fit_the_hit_circle() -> bool:
	# 足元の点 = 体の円の中心(core の敵の pos)。絵のコマは当たりの円をはみ出さずに囲む大きさ(INV-5: 当たりは balance、絵が合わせる)
	var art := EnemyArt.new()
	for kind: String in art.sheets:
		var s: Dictionary = art.sheets[kind]
		var r: float = float(B.BOSS[kind]["r"]) if kind.begins_with("boss_") else float(B.ENEMY_RADIUS[kind])
		var k: float = s["scale"]
		eq(k, 0.5, "%s は 2 倍で描いて半分で出す" % kind)
		for anim: String in s["pivots"]:
			var size: Vector2 = s["size"][anim][0]
			var pivot: Vector2 = s["pivots"][anim][0]
			eq(pivot, size / 2.0, "%s/%s の足元の点はコマの真ん中" % [kind, anim])
			ok(size.x * k >= 2.0 * r + 8.0 and size.y * k >= 2.0 * r + 8.0, "%s/%s のコマ %s が当たりの円(半径 %d)を囲む" % [kind, anim, size * k, r])
	return true


func test_flying_enemy_looks_different_from_standing() -> bool:
	# 飛んでいる敵は「飛ぶ」の絵で、横の速さの向きへ回る。立っている敵・浮いた敵は回らない
	var e := {"id": 1, "kind": "light", "state": "fly", "vel": [400.0, -100.0], "act": ""}
	ok(absf(EnemyArt.spin_of(e, 500)) > 0.1, "飛んでいる間は回る")
	e["vel"] = [-400.0, -100.0]
	ok(EnemyArt.spin_of(e, 500) < 0.0, "左へ飛ぶと逆に回る")
	for state: String in ["stand", "float", "down"]:
		e["state"] = state
		eq(EnemyArt.spin_of(e, 500), 0.0, "%s は回らない" % state)
	var art := EnemyArt.new()
	var f: SpriteFrames = art.sheets["light"]["frames"]
	ok(f.get_frame_texture("fly", 0).region != f.get_frame_texture("idle", 0).region, "飛ぶと待機は別のコマ")
	return true


func test_streaks_follow_flash_setting() -> bool:
	# 速さの線は白い線が出ては消えるので、白い光の設定に従う: ありで FLY_STREAKS 本、なしで 0 本(INV-7)。飛んでいない敵には引かない
	var e := {"id": 1, "kind": "light", "state": "fly", "vel": [400.0, -100.0], "act": "", "r": 22.0}
	var c := Vector2(300, 300)
	eq(EnemyArt.streak_lines(e, c, 1.0, true).size(), B.FLY_STREAKS, "光ありは線を引く")
	eq(EnemyArt.streak_lines(e, c, 1.0, false).size(), 0, "光なしは線を引かない")
	e["state"] = "stand"
	eq(EnemyArt.streak_lines(e, c, 1.0, true).size(), 0, "立っている敵には引かない")
	return true


func test_art_clock_stops_during_hitstop() -> bool:
	# ヒットストップの間(core が止めている間)は、敵の絵のコマも飛んでいる敵の回りも止める
	var RoomView: Script = load("res://ui/room_view.gd")
	var v: Node2D = RoomView.new()
	v.snap = {"hitstop_left": 6}
	v.advance_art_clock(0.1)
	eq(v.art_ms, 0.0, "止めの間は進まない")
	v.snap = {"hitstop_left": 0}
	v.advance_art_clock(0.1)
	ok(absf(v.art_ms - 100.0) < 0.001, "止めが明けたら進む")
	v.free()
	return true


func test_guard_mark_without_flash() -> bool:
	# 跳ね返した(block)・盾で受けた(boss_guard)は白い光だけだった(光を切ると合図が無い)。0.5.1 から小さな盾の印を光の設定に関わらず出す
	for type: String in ["block", "boss_guard"]:
		var fx := Fx.new()
		fx.flash_on = false
		fx.on_event({"type": type, "id": 5, "by": 9}, 2000)
		eq(fx.flash_ids(2000).size(), 0, "%s: 光なしは光らない" % type)
		ok(fx.guard_t(5, 2000) == 0.0 and fx.guard_t(5, 2000 + B.GUARD_MARK_MS - 1) > 0.9, "%s: 光なしでも印" % type)
		eq(fx.guard_t(5, 2000 + B.GUARD_MARK_MS), -1.0, "%s: 長さが過ぎたら消える" % type)
		eq(fx.guard_t(6, 2000), -1.0, "%s: ほかの敵には出ない" % type)
	# 印の色は予兆の橙(= 弾の色)と紛れない(明るさ・RGB・1 型・2 型)
	var why := _apart(Kit.C_GUARD, Kit.C_WARN, 0.1, 0.3)
	ok(why == "", "盾の印 #%s と予兆の橙 #%s: %s" % [Kit.C_GUARD.to_html(false), Kit.C_WARN.to_html(false), why])
	eq(Kit.C_BULLET, Kit.C_WARN, "弾の色は予兆の橙と同じ(上の比べで弾とも離れている)")
	return true


func test_no_frame_is_cut_at_its_edge() -> bool:
	# どのシートのどのコマも、絵がコマの縁にかからない(かかっていれば台本の絵がコマの外へはみ出して切れている)。
	# 0.5.0 は盾の敵の倒れた(盾が右の縁)と爆発する敵の構え(火花が上の縁)が切れていた。背景・床の模様・扉はコマを埋める絵なので除く
	const FILLS := ["bg", "tiles", "door"]
	var names: Array = Array(DirAccess.get_files_at(Sprites.DIR)).filter(func(f: String) -> bool: return f.ends_with(".json"))
	var checked := 0
	for f: String in names:
		var thing := f.get_basename()
		if thing in FILLS:
			continue
		var img := Image.load_from_file(ProjectSettings.globalize_path(Sprites.DIR.path_join(thing + ".png")))
		var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Sprites.DIR.path_join(f)))
		for anim: String in doc["animations"]:
			for i in doc["animations"][anim]["frames"].size():
				var fr: Dictionary = doc["animations"][anim]["frames"][i]
				var x0 := int(fr["x"])
				var y0 := int(fr["y"])
				var x1 := x0 + int(fr["w"]) - 1
				var y1 := y0 + int(fr["h"]) - 1
				var hit := 0
				for x in range(x0, x1 + 1):
					hit += int(img.get_pixel(x, y0).a > 0.0) + int(img.get_pixel(x, y1).a > 0.0)
				for y in range(y0, y1 + 1):
					hit += int(img.get_pixel(x0, y).a > 0.0) + int(img.get_pixel(x1, y).a > 0.0)
				eq(hit, 0, "%s/%s のコマ %d の縁にかかった画素" % [thing, anim, i])
				checked += 1
	ok(checked > 100, "コマを見た: %d" % checked)
	return true


func test_door_and_bullet_sheets_fit_their_hit_areas() -> bool:
	# 扉と弾は台本の絵(0.5.1)。当たりは balance のまま: 扉の絵は扉の四角をちょうど埋め、弾の絵は当たりの円を囲む
	var door := Sprites.load_sheet("door")
	var bullet := Sprites.load_sheet("bullet")
	ok(not door.is_empty() and not bullet.is_empty(), "扉と弾のシートがある")
	if door.is_empty() or bullet.is_empty():
		return true
	var f: SpriteFrames = door["frames"]
	for anim: String in ["shut", "open"]:
		ok(f.has_animation(anim), "扉の %s" % anim)
		eq(door["size"][anim][0] * float(door["scale"]), Vector2(B.DOOR_W, B.DOOR_H), "扉の %s の絵は扉の四角の大きさ" % anim)
	ok((f.get_frame_texture("shut", 0) as AtlasTexture).region != (f.get_frame_texture("open", 0) as AtlasTexture).region, "閉じた・開いたは別のコマ")
	var bs: Vector2 = bullet["size"]["fly"][0] * float(bullet["scale"])
	ok(bs.x >= 2.0 * B.BULLET_R and bs.y >= 2.0 * B.BULLET_R, "弾の絵 %s が当たりの円(半径 %d)を囲む" % [bs, B.BULLET_R])
	eq(bullet["pivots"]["fly"][0], bullet["size"]["fly"][0] / 2.0, "弾の絵の真ん中が弾の位置")
	return true


## 2 型(D)・1 型(P)の見え方(Machado ほか 2009、強さ 1.0。線形の RGB に掛ける)。parry-storm の tests/test_art.gd と同じ値
const DEUTAN := [Vector3(0.367322, 0.860646, -0.227968), Vector3(0.280085, 0.672501, 0.047413), Vector3(-0.011820, 0.042940, 0.968881)]
const PROTAN := [Vector3(0.152286, 1.052583, -0.204868), Vector3(0.114503, 0.786281, 0.099216), Vector3(-0.003882, -0.048116, 1.051998)]


static func _cvd(c: Color, m: Array) -> Color:
	var l := c.srgb_to_linear()
	var v := Vector3(l.r, l.g, l.b)
	return Color(clampf(m[0].dot(v), 0.0, 1.0), clampf(m[1].dot(v), 0.0, 1.0), clampf(m[2].dot(v), 0.0, 1.0)).linear_to_srgb()


static func _lum(c: Color) -> float:
	return c.srgb_to_linear().get_luminance()


static func _dist(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


## シートの PNG の、動きの最初のコマの不透明な所の平均の色(4 画素おき)。inner < 1 ならコマの真ん中のその割合の四角だけ(扉の板・奥、弾の玉など、
## 目が読む面の色。輪郭と枠は色の差ではなく線で分けている)。
static func _sheet_avg(thing: String, anim: String, inner: float = 1.0) -> Color:
	var img := Image.load_from_file(ProjectSettings.globalize_path(Sprites.DIR.path_join(thing + ".png")))
	var s := Sprites.load_sheet(thing)
	var r: Rect2 = (s["frames"].get_frame_texture(anim, 0) as AtlasTexture).region
	r = r.grow_individual(-r.size.x * (1.0 - inner) / 2.0, -r.size.y * (1.0 - inner) / 2.0, -r.size.x * (1.0 - inner) / 2.0, -r.size.y * (1.0 - inner) / 2.0)
	var sum := Vector3.ZERO
	var n := 0
	for y in range(int(r.position.y), int(r.end.y), 4):
		for x in range(int(r.position.x), int(r.end.x), 4):
			var c := img.get_pixel(x, y)
			if c.a > 0.8:
				sum += Vector3(c.r, c.g, c.b)
				n += 1
	return Color(sum.x / n, sum.y / n, sum.z / n)


## 2 色が明るさ(相対輝度)・RGB・1 型・2 型の見え方のどれでも離れているか。離れていない物の説明を返す(空なら良い)。
static func _apart(a: Color, b: Color, lum_min: float, dist_min: float) -> String:
	var bad := []
	if absf(_lum(a) - _lum(b)) < lum_min:
		bad.append("明るさ %.3f" % absf(_lum(a) - _lum(b)))
	if _dist(a, b) < dist_min:
		bad.append("RGB %.3f" % _dist(a, b))
	if _dist(_cvd(a, PROTAN), _cvd(b, PROTAN)) < dist_min:
		bad.append("1 型 %.3f" % _dist(_cvd(a, PROTAN), _cvd(b, PROTAN)))
	if _dist(_cvd(a, DEUTAN), _cvd(b, DEUTAN)) < dist_min:
		bad.append("2 型 %.3f" % _dist(_cvd(a, DEUTAN), _cvd(b, DEUTAN)))
	return ", ".join(bad)


func test_door_and_bullet_colors_apart() -> bool:
	# 色は数で確かめる(明るさ・RGB・1 型・2 型): 扉の開いた・閉じたは離れている。弾は 4 区域の奥の背景と床の模様のどれとも離れている
	var shut := _sheet_avg("door", "shut", 0.3)  # 板と奥(枠は同じ)
	var opened := _sheet_avg("door", "open", 0.3)
	var why := _apart(shut, opened, 0.1, 0.25)
	ok(why == "", "扉の閉じた #%s と開いた #%s: %s" % [shut.to_html(false), opened.to_html(false), why])
	var bullet := _sheet_avg("bullet", "fly", 0.5)  # 玉(輪郭ととげの外側を除く)
	for a in range(1, 5):
		for thing: String in ["bg", "tiles"]:
			var back := _sheet_avg(thing, "a%d" % a)
			why = _apart(bullet, back, 0.1, 0.3)
			ok(why == "", "弾 #%s と区域 %d の %s #%s: %s" % [bullet.to_html(false), a, thing, back.to_html(false), why])
	return true


func test_area_backgrounds_and_tiles() -> bool:
	var bg := Sprites.load_sheet("bg")
	var tiles := Sprites.load_sheet("tiles")
	for a in range(1, 5):
		ok(bg["frames"].has_animation("a%d" % a), "区域 %d の背景" % a)
		ok(tiles["frames"].has_animation("a%d" % a), "区域 %d の床の模様" % a)
		ok(Kit.C_SOLID_LIP.has("a%d" % a), "区域 %d の床の縁の色" % a)
	eq(bg["size"]["a1"][0] * float(bg["scale"]), Vector2(B.SCREEN_W, B.SCREEN_H), "背景は画面 1 枚の大きさ")
	return true


func test_hit_has_mark() -> bool:
	var s := Sprites.load_sheet("player")
	var found := 0
	for m: Array in s["marks"]["hit"]:
		if "hit" in m:
			found += 1
	eq(found, 1, "殴るの印 hit はちょうど 1 コマ")
	return true


func test_actor_stands_on_pivot() -> bool:
	var s := Sprites.load_sheet("player")
	var right: AnimatedSprite2D = Actor.new()
	var left: AnimatedSprite2D = Actor.new()
	right.setup(s, "idle", 1)
	left.setup(s, "idle", -1)
	var p: Vector2 = s["pivots"]["idle"][0]
	var w: float = s["size"]["idle"][0].x
	eq(right.offset, -p, "右向きの足元")
	eq(left.offset, Vector2(-(w - p.x), -p.y), "左向きは足元の点も左右を返す")
	right.free()
	left.free()
	return true


func test_palette_matches_art_src() -> bool:
	var text := FileAccess.get_file_as_string("res://art_src/palette.py")
	ok(not text.is_empty(), "art_src/palette.py を読めない")
	var re := RegEx.create_from_string("\"(\\w+)\":\\s*\"(#[0-9A-Fa-f]{6})\"")
	var py := {}
	for m in re.search_all(text):
		py[m.get_string(1)] = m.get_string(2).to_upper()
	eq(py, Kit.PALETTE, "palette.py と ui/kit.gd の色")
	return true
