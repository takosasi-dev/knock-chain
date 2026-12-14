# 絵の通り道のテスト: シートの表が共通 §5.3 の形で読め、動きとコマの数・印・足元の点が合う。色の表が palette.py と同じ。
# 敵とボス(Phase 5): 全部の種類にシートがあり、core の状態 × act の全部の組が描ける動きになる・足元の点が体の円の中心・絵が当たりの円を囲む・
# 飛んでいる敵は立っている敵と違う動きで回る。区域ごとの背景と床の模様がある。
extends "res://tests/suite.gd"

const Sprites := preload("res://ui/sprites.gd")
const Actor := preload("res://ui/actor.gd")
const Kit := preload("res://ui/kit.gd")
const EnemyArt := preload("res://ui/enemy_art.gd")
const B := preload("res://core/balance.gd")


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
	for kind: String in ["light", "heavy", "bomb", "shooter", "boss_1", "boss_2", "boss_3", "boss_4"]:
		eq(art.anim_of(kind, "stand", "windup"), "windup", "%s は予兆の構えの絵を持つ" % kind)
	for kind: String in ["light", "heavy", "shield", "bomb", "floater", "shooter"]:
		eq(art.anim_of(kind, "fly", ""), "fly", "%s は飛んでいる絵を持つ" % kind)
		eq(art.anim_of(kind, "float", "walk"), "float", "%s は浮いた絵を持つ" % kind)
		eq(art.anim_of(kind, "down", "attack"), "down", "%s は倒れた絵を持つ" % kind)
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
