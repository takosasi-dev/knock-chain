# 入力の記録(data/replays/<部屋>.json)を、step() 1 回ごとの入力(§9.1 の形)の列に広げる。テストと --smoke が使う。
# 記録の形: {"version": 1, "room": "1-2", "seed": 1, "inputs": [[回数, "文字"], ...]}。文字は L 左・R 右・U 上・D 下・J 跳ぶ・H 殴る・K 避ける。
# 回数は step() を呼ぶ回数(ヒットストップの間の step も 1 回に数える)。
extends RefCounted

const DIR := "res://data/replays"


static func input_of(keys: String) -> Dictionary:
	var move := (1 if "R" in keys else 0) - (1 if "L" in keys else 0)
	var aim := (1 if "D" in keys else 0) - (1 if "U" in keys else 0)
	return {"move": move, "aim": aim, "jump": "J" in keys, "hit": "H" in keys, "dodge": "K" in keys}


static func expand(segments: Array) -> Array:
	var out: Array = []
	for seg: Array in segments:
		var one := input_of(str(seg[1]))
		for i in int(seg[0]):
			out.append(one)
	return out


## 読めなければ空の辞書。
static func load_replay(room_id: String) -> Dictionary:
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join(room_id + ".json")))
	if typeof(doc) != TYPE_DICTIONARY or int(doc.get("version", 0)) != 1:
		return {}
	return doc
