# 記録と設定の保存(§9.10・共通 §3): user://save.json。先頭に version。読めない・形が違う時は save.broken.json に退避して新しく始める(AC-9)。
# 部屋の最高(core/grade.gd の merge_best)・区域の解放(ボスを倒すと次の区域。FR-23)・設定(FR-25)を持つ。書く時は .tmp に書いてから置き換える。
# 場所は引数で変えられる(テストと --smoke は別のフォルダを使い、本物の保存を触らない)。
extends RefCounted

const Grade := preload("res://core/grade.gd")
const VERSION := 1
const SHAKES := ["0", "half", "full"]

var path: String
var data: Dictionary = {}
var broken := false  # 読めなかったので退避して新しく始めた(タイトルに 1 行出す。§10)


func _init(save_path: String = "user://save.json") -> void:
	path = save_path


static func fresh() -> Dictionary:
	return {"version": VERSION, "areas_open": 1, "rooms": {}, "settings": {"sfx": 0.8, "bgm": 0.8, "shake": "full", "flash": true}, "keymap": {}}


func broken_path() -> String:
	return path.get_base_dir().path_join("save.broken.json")


## 読む。無ければ新しく、読めなければ退避して新しく始めて書く。
func load_or_new() -> void:
	broken = false
	if not FileAccess.file_exists(path):
		data = fresh()
		return
	var json := JSON.new()  # parse_string と違い、読めない時にエラーを印字しない
	var doc: Variant = json.data if json.parse(FileAccess.get_file_as_string(path)) == OK else null
	if not valid(doc):
		var dst := broken_path()
		if FileAccess.file_exists(dst):
			DirAccess.remove_absolute(dst)
		DirAccess.rename_absolute(path, dst)
		broken = true
		data = fresh()
		save()
		return
	data = doc
	var s: Dictionary = data["settings"]  # 足りない設定は既定で埋める(版を上げずに設定を足した時のため)
	for k: String in fresh()["settings"]:
		if not s.has(k):
			s[k] = fresh()["settings"][k]
	if not data.has("keymap"):
		data["keymap"] = {}


## 形を見る(版・区域の数・部屋の記録・設定の型)。
static func valid(doc: Variant) -> bool:
	if typeof(doc) != TYPE_DICTIONARY or int(doc.get("version", -1)) != VERSION:
		return false
	if not (typeof(doc.get("areas_open")) in [TYPE_INT, TYPE_FLOAT]) or int(doc["areas_open"]) < 1:
		return false
	if typeof(doc.get("rooms")) != TYPE_DICTIONARY or typeof(doc.get("settings")) != TYPE_DICTIONARY:
		return false
	for id: String in doc["rooms"]:
		var r: Variant = doc["rooms"][id]
		if typeof(r) != TYPE_DICTIONARY or not Grade.RANK.has(r.get("grade")) \
				or not (typeof(r.get("best_chain")) in [TYPE_INT, TYPE_FLOAT]) or not (typeof(r.get("best_ticks")) in [TYPE_INT, TYPE_FLOAT]):
			return false
	var s: Dictionary = doc["settings"]
	if s.has("sfx") and not (typeof(s["sfx"]) in [TYPE_INT, TYPE_FLOAT]):
		return false
	if s.has("bgm") and not (typeof(s["bgm"]) in [TYPE_INT, TYPE_FLOAT]):  # 曲の音量は 0.5.0 で足した(無い古い保存は既定で埋める)
		return false
	if s.has("shake") and not str(s["shake"]) in SHAKES:
		return false
	if s.has("flash") and typeof(s["flash"]) != TYPE_BOOL:
		return false
	return true


## 書く。.tmp に書いてから置き換える(書いている途中で落ちても前の保存が残る)。書けたら真。
func save() -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("保存を書けない: %s" % tmp)
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	return DirAccess.rename_absolute(tmp, path) == OK


func setting(key: String) -> Variant:
	return data["settings"][key]


func set_setting(key: String, value: Variant) -> void:
	data["settings"][key] = value
	save()


func room_best(id: String) -> Dictionary:
	return data["rooms"].get(id, {})


## 部屋を抜けた結果を記録して書く。最高が変わったら真(結果の画面の「新記録」)。ボスの部屋なら次の区域を開く(FR-23)。
## last_area を渡すと、それより先の区域は開かない(最後の区域のボスを倒しても、無い区域は開かない)。
func record_clear(id: String, grade: String, max_chain: int, ticks: int, boss_room: bool, last_area: int = 0) -> bool:
	var old := room_best(id)
	var best := Grade.merge_best(old, grade, max_chain, ticks)
	data["rooms"][id] = best
	if boss_room:
		var next := int(id.split("-")[0]) + 1
		data["areas_open"] = maxi(int(data["areas_open"]), mini(next, last_area) if last_area > 0 else next)
	save()
	# json から読んだ数は float なので、int にそろえて比べる
	return old.is_empty() or best["grade"] != old["grade"] or int(best["best_chain"]) != int(old["best_chain"]) \
		or int(best["best_ticks"]) != int(old["best_ticks"])


func areas_open() -> int:
	return int(data["areas_open"])
