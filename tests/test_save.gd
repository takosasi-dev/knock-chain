# 保存のテスト(§9.10・AC-9・FR-22・FR-23・FR-25): 壊れた save.json は save.broken.json に退避して新しく始まる・
# 記録と設定は読み直しても残る・部屋の最高の残し方(評価 → 同じ評価なら時間)・ボスを倒すと次の区域が開く。
# 本物の user://save.json は触らない(user://test_save/ を使って最後に消す)。
extends "res://tests/suite.gd"

const SaveStore := preload("res://save/save_store.gd")
const Grade := preload("res://core/grade.gd")
const DIR := "user://test_save"


static func clean() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for f: String in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(f))


static func store() -> SaveStore:
	DirAccess.make_dir_recursive_absolute(DIR)
	return SaveStore.new(DIR.path_join("save.json"))


static func write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func test_ac9_broken_save_is_moved_aside() -> bool:
	clean()
	var s := store()
	write(s.path, "{ これは json ではない")
	s.load_or_new()
	ok(s.broken, "壊れていたと分かる(タイトルに 1 行出す)")
	ok(FileAccess.file_exists(s.broken_path()), "save.broken.json ができる")
	eq(FileAccess.get_file_as_string(s.broken_path()), "{ これは json ではない", "壊れた中身はそのまま退避")
	var again := store()
	again.load_or_new()
	ok(not again.broken, "新しい save.json で始まる(読み直すと壊れていない)")
	ok(again.areas_open() == 1 and again.data["rooms"].is_empty() and again.setting("shake") == "full", "中身は新しい物")
	# 形の違う物(版が違う・設定の型が違う)も退避する
	for bad: String in ['{"version": 9, "areas_open": 1, "rooms": {}, "settings": {}}',
			'{"version": 1, "areas_open": 1, "rooms": {}, "settings": {"shake": "very"}}',
			'{"version": 1, "areas_open": 1, "rooms": {"1-1": {"grade": "Z"}}, "settings": {}}', "[]"]:
		clean()
		var b := store()
		write(b.path, bad)
		b.load_or_new()
		ok(b.broken and FileAccess.file_exists(b.broken_path()), "退避する: %s" % bad)
	clean()
	return true


func test_no_file_starts_fresh_without_broken() -> bool:
	clean()
	var s := store()
	s.load_or_new()
	ok(not s.broken, "無いのは壊れていない")
	eq(s.areas_open(), 1, "区域 1 だけ開いている")
	return true


func test_records_and_settings_survive_reload() -> bool:
	clean()
	var s := store()
	s.load_or_new()
	ok(s.record_clear("1-2", "A", 3, 4000, false), "初めては新記録")
	ok(not s.record_clear("1-2", "B", 2, 3000, false), "悪い評価は新記録でない")
	ok(s.record_clear("1-2", "A", 3, 3500, false), "同じ評価で速いと新記録")
	s.set_setting("shake", "0")
	s.set_setting("flash", false)
	s.set_setting("sfx", 0.3)
	var r := store()
	r.load_or_new()
	eq(r.room_best("1-2")["grade"], "A", "評価が残る")
	eq(int(r.room_best("1-2")["best_ticks"]), 3500, "時間が残る")
	eq(r.setting("shake"), "0", "揺れの設定が残る")
	eq(r.setting("flash"), false, "光の設定が残る")
	ok(absf(float(r.setting("sfx")) - 0.3) < 0.001, "音量が残る")
	ok(not r.record_clear("1-2", "A", 3, 3500, false), "読み直した後も同じ結果は新記録でない(json の数は float)")
	ok(not FileAccess.file_exists(r.path + ".tmp"), "書きかけの .tmp が残らない")
	clean()
	return true


func test_old_save_without_bgm_fills_default() -> bool:
	# 0.4.0 までの保存(settings に曲の音量 bgm が無い)は壊れた扱いにせず、曲の音量を既定で埋めて読む
	clean()
	var s := store()
	write(s.path, '{"version": 1, "areas_open": 2, "rooms": {"1-2": {"grade": "A", "best_chain": 4, "best_ticks": 4210}},'
		+ ' "settings": {"sfx": 0.3, "shake": "half", "flash": false}, "keymap": {}}')
	s.load_or_new()
	ok(not s.broken, "古い形は壊れていない")
	ok(not FileAccess.file_exists(s.broken_path()), "退避しない")
	eq(s.areas_open(), 2, "区域が残る")
	ok(absf(float(s.setting("sfx")) - 0.3) < 0.001, "効果音の音量が残る")
	ok(absf(float(s.setting("bgm")) - float(SaveStore.fresh()["settings"]["bgm"])) < 0.001, "曲の音量は既定")
	s.set_setting("bgm", 0.0)
	var r := store()
	r.load_or_new()
	eq(float(r.setting("bgm")), 0.0, "曲の音量 0 が残る")
	write(s.path, '{"version": 1, "areas_open": 1, "rooms": {}, "settings": {"bgm": "大きい"}, "keymap": {}}')
	var bad := store()
	bad.load_or_new()
	ok(bad.broken, "曲の音量が数でない保存は壊れた扱い")
	clean()
	return true


func test_boss_clear_opens_next_area() -> bool:
	clean()
	var s := store()
	s.load_or_new()
	s.record_clear("1-3", "S", 5, 1000, false)
	eq(s.areas_open(), 1, "ボスでない部屋では開かない")
	s.record_clear("1-9", "B", 1, 9000, true)
	eq(s.areas_open(), 2, "区域 1 のボスで区域 2 が開く")
	clean()
	return true


func test_merge_best_table() -> bool:
	eq(Grade.merge_best({}, "B", 2, 900), {"grade": "B", "best_chain": 2, "best_ticks": 900}, "初めて")
	var old := {"grade": "A", "best_chain": 4, "best_ticks": 1000}
	eq(Grade.merge_best(old, "S", 3, 2000), {"grade": "S", "best_chain": 4, "best_ticks": 2000}, "評価が上がれば、その時間")
	eq(Grade.merge_best(old, "A", 5, 1200), {"grade": "A", "best_chain": 5, "best_ticks": 1000}, "同じ評価なら速い方、連鎖は長い方")
	eq(Grade.merge_best(old, "C", 6, 500), {"grade": "A", "best_chain": 6, "best_ticks": 1000}, "評価が下がれば時間は残す")
	return true
