# 部屋の json(data/rooms/<区域>/<番号>.json、§9.4)の一覧・読み込み・検査。検査を通らない部屋は理由を返して読み込まない(INV-8)。
# 位置の決まり: 敵の pos は当たりの円の中心、player_start と door は足元(床の上の点)。
# §9.4 に無い欄: "passive": true の部屋は敵が歩かず攻撃しない(1-1〜1-3 の教える部屋)。詰め部屋は書かなくても攻撃しない(D-10)。
# ボスの部屋(kind "boss"): enemies にボス(balance の BOSS にある種類)をちょうど 1 体、waves に湧かせる雑魚の並び
# [{kind, pos, facing}, ...](順にくり返す。形は enemies と同じ)を 1 つ以上。ほかの部屋は waves が空でボスを置かない。
extends RefCounted

const B := preload("res://core/balance.gd")
const Flight := preload("res://core/flight.gd")
const DIR := "res://data/rooms"
const KINDS := ["battle", "puzzle", "boss"]


## 全部屋の id(区域の順、番号の順)。
static func list_ids() -> Array:
	var ids: Array = []
	var areas := Array(DirAccess.get_directories_at(DIR))
	areas.sort_custom(func(a: String, b: String) -> bool: return a.to_int() < b.to_int())
	for area: String in areas:
		var nums: Array = Array(DirAccess.get_files_at(DIR.path_join(area))).filter(func(f: String) -> bool: return f.ends_with(".json"))
		nums.sort_custom(func(a: String, b: String) -> bool: return a.to_int() < b.to_int())
		for f: String in nums:
			ids.append("%s-%s" % [area, f.get_basename()])
	return ids


static func path_of(id: String) -> String:
	var parts := id.split("-")
	return DIR.path_join(parts[0]).path_join(parts[1] + ".json") if parts.size() == 2 else ""


## {room: Dictionary, errors: Array}。errors が空でなければ room は使わない。
static func load_room(id: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path_of(id))
	if text.is_empty():
		return {"room": {}, "errors": ["%s: ファイルを読めない" % id]}
	var doc: Variant = JSON.parse_string(text)
	if typeof(doc) != TYPE_DICTIONARY:
		return {"room": {}, "errors": ["%s: json として読めない" % id]}
	var errors := validate(doc)
	if errors.is_empty() and doc["id"] != id:
		errors.append("%s: 中の id が %s(ファイルの場所と違う)" % [id, doc["id"]])
	return {"room": doc, "errors": errors}


static func _num_pair(v: Variant) -> bool:
	return typeof(v) == TYPE_ARRAY and v.size() == 2 and v.all(func(x: Variant) -> bool: return typeof(x) == TYPE_FLOAT or typeof(x) == TYPE_INT)


static func solids_of(room: Dictionary) -> Array:
	var out: Array = []
	for s: Dictionary in room["solids"]:
		out.append(Rect2(float(s["x"]), float(s["y"]), float(s["w"]), float(s["h"])))
	return out


## 画面の枠の外に置く見えない壁(D-6: 部屋は 1 画面)。
static func border_solids() -> Array:
	var t := B.BORDER
	return [Rect2(-t, -t, B.SCREEN_W + 2 * t, t), Rect2(-t, B.SCREEN_H, B.SCREEN_W + 2 * t, t),
		Rect2(-t, 0, t, B.SCREEN_H), Rect2(B.SCREEN_W, 0, t, B.SCREEN_H)]


## 検査(§9.4)。理由の列を返す(空なら通った)。seen_ids を渡すと id の重複も見る。
static func validate(room: Dictionary, seen_ids: Dictionary = {}) -> Array:
	var e: Array = []
	var id := str(room.get("id", "?"))
	if int(room.get("version", 0)) != 1:
		e.append("%s: version が 1 でない" % id)
	if not room.has("id") or not RegEx.create_from_string("^\\d+-\\d+$").search(id):
		e.append("%s: id が「区域-番号」の形でない" % id)
	elif seen_ids.has(id):
		e.append("%s: id が重複している" % id)
	seen_ids[id] = true
	var kind := str(room.get("kind", ""))
	if not kind in KINDS:
		e.append("%s: kind が %s のどれでもない" % [id, KINDS])
	if kind == "puzzle" and (not (typeof(room.get("hits_limit")) in [TYPE_INT, TYPE_FLOAT]) or int(room["hits_limit"]) < 1):
		e.append("%s: 詰め部屋の hits_limit が 1 以上の整数でない" % id)
	if room.has("passive") and typeof(room["passive"]) != TYPE_BOOL:
		e.append("%s: passive が真偽値でない" % id)
	var g: Variant = room.get("grade")
	if kind != "puzzle" and (typeof(g) != TYPE_DICTIONARY or not ["s_chain", "a_chain"].all(
			func(k: String) -> bool: return typeof(g.get(k)) in [TYPE_INT, TYPE_FLOAT] and int(g[k]) >= 1)):
		e.append("%s: grade の s_chain・a_chain が 1 以上の数でない" % id)
	if typeof(room.get("solids")) != TYPE_ARRAY or typeof(room.get("enemies")) != TYPE_ARRAY:
		e.append("%s: solids か enemies が無い" % id)
		return e
	for s: Variant in room["solids"]:
		if typeof(s) != TYPE_DICTIONARY or not ["x", "y", "w", "h"].all(func(k: String) -> bool: return s.has(k)) or float(s["w"]) <= 0 or float(s["h"]) <= 0:
			e.append("%s: solids の形が違う: %s" % [id, s])
			return e
	if not _num_pair(room.get("player_start")) or not _num_pair(room.get("door")):
		e.append("%s: player_start か door が [x, y] でない" % id)
		return e
	var solids := solids_of(room)
	var enemies: Array = room["enemies"]
	if enemies.size() > B.MAX_ENEMIES:
		e.append("%s: 敵が %d 体(%d 体まで)" % [id, enemies.size(), B.MAX_ENEMIES])
	_check_bodies(e, id, "敵", enemies, solids, true)
	var bosses := enemies.filter(func(en: Variant) -> bool: return typeof(en) == TYPE_DICTIONARY and B.BOSS.has(en.get("kind"))).size()
	var waves: Variant = room.get("waves", [])
	if typeof(waves) != TYPE_ARRAY:
		e.append("%s: waves が配列でない" % id)
	elif kind == "boss":
		if bosses != 1:
			e.append("%s: ボスの部屋にボスが %d 体(1 体のはず)" % [id, bosses])
		if waves.is_empty():
			e.append("%s: ボスの部屋の waves が空(雑魚が出続ける = FR-21)" % id)
		if room.get("passive", false):
			e.append("%s: ボスの部屋が passive" % id)
		_check_bodies(e, id, "waves", waves, solids, false)
	else:
		if bosses > 0:
			e.append("%s: ボスの部屋でないのにボスがいる" % id)
		if not waves.is_empty():
			e.append("%s: ボスの部屋でないのに waves がある" % id)
	var ps := Vector2(room["player_start"][0], room["player_start"][1])
	var pbox := Rect2(ps.x - B.PLAYER_W / 2.0, ps.y - B.PLAYER_H, B.PLAYER_W, B.PLAYER_H)
	if not _inside_screen(pbox) or solids.any(func(r: Rect2) -> bool: return r.intersects(pbox)):
		e.append("%s: 自分が壁に埋まっているか画面の外" % id)
	var door := Vector2(room["door"][0], room["door"][1])
	var on_floor := solids.any(func(r: Rect2) -> bool: return is_equal_approx(r.position.y, door.y) and door.x >= r.position.x and door.x <= r.end.x)
	if not on_floor:
		e.append("%s: 扉が床の上にない" % id)
	return e


## 敵の並び(enemies か waves)の形・種類・壁に埋まっていないかを見る。boss_ok が偽ならボスの種類を落とす。
static func _check_bodies(e: Array, id: String, what: String, list: Array, solids: Array, boss_ok: bool) -> void:
	for i in list.size():
		var en: Variant = list[i]
		if typeof(en) != TYPE_DICTIONARY or not _num_pair(en.get("pos")):
			e.append("%s: %s %d の形が違う" % [id, what, i])
			continue
		if not (B.ENEMY_RADIUS.has(en.get("kind")) or (boss_ok and B.BOSS.has(en.get("kind")))):
			e.append("%s: %s %d の種類 %s はまだ無い" % [id, what, i, en.get("kind")])
			continue
		var c := Vector2(en["pos"][0], en["pos"][1])
		var r := Flight.radius_of(en["kind"])
		if not _inside_screen(Rect2(c - Vector2(r, r), Vector2(r, r) * 2)) or Flight.circle_hits(c, r, solids):
			e.append("%s: %s %d が壁に埋まっているか画面の外" % [id, what, i])


static func _inside_screen(r: Rect2) -> bool:
	return r.position.x >= 0 and r.position.y >= 0 and r.end.x <= B.SCREEN_W and r.end.y <= B.SCREEN_H

