# 曲(FR-30)のテスト: タイトルの曲と区域 1〜4 の WAV があり、取り込んだ曲が頭から尻まで繰り返す設定になっている(WAV の smpl を Godot が読む)・
# 長さ・繰り返しの継ぎ目(頭と尻の振幅が 0 近く)・部屋に入ると区域の曲、タイトル・区域選択・設定ではタイトルの曲(画面を移っても頭から鳴り直さない)。
# WAV は tools/gen_bgm.py が作る(gd.py test が先に作る)。
extends "res://tests/suite.gd"

const Bgm := preload("res://audio/bgm.gd")
const TestScreens := preload("res://tests/test_screens.gd")


## WAV の data の塊を 16bit の列で返す(無ければ空)。
static func samples(path: String) -> PackedInt32Array:
	var b := FileAccess.get_file_as_bytes(path)
	var out := PackedInt32Array()
	var i := 12
	while i + 8 <= b.size():
		var id := b.slice(i, i + 4).get_string_from_ascii()
		var size := b.decode_u32(i + 4)
		if id == "data":
			for k in size / 2:
				out.append(b.decode_s16(i + 8 + k * 2))
			return out
		i += 8 + size + (size & 1)
	return out


func test_tracks_loop_from_head_to_tail() -> bool:
	for a: String in Bgm.TRACKS:
		var path := Bgm.path_of(a)
		ok(ResourceLoader.exists(path), "曲 %s がある(python tools/gen_bgm.py)" % a)
		var s := load(path) as AudioStreamWAV
		if s == null:
			continue
		var pcm := samples(path)
		var n := pcm.size()
		ok(s.get_length() >= 20.0 and s.get_length() <= 40.0, "曲 %s の長さ %.1f 秒(20〜40)" % [a, s.get_length()])
		eq(s.loop_mode, AudioStreamWAV.LOOP_FORWARD, "曲 %s は繰り返す" % a)
		eq(s.loop_begin, 0, "曲 %s の繰り返しの頭" % a)
		ok(absi(s.loop_end - n) <= 1, "曲 %s の繰り返しの終わり %d が尻(%d)" % [a, s.loop_end, n])
		# 継ぎ目: 頭と尻の数サンプルの振幅が 0 近く(最大の 1% 未満)、尻 → 頭の段差もふつうの隣どうしの差より小さい
		var head := 0
		var tail := 0
		for k in 4:
			head = maxi(head, absi(pcm[k]))
			tail = maxi(tail, absi(pcm[n - 1 - k]))
		ok(head < 328 and tail < 328, "曲 %s の頭 %d・尻 %d の振幅が 0 近く" % [a, head, tail])
		var big := 0
		for k in range(1, n, 97):
			big = maxi(big, absi(pcm[k] - pcm[k - 1]))
		ok(absi(pcm[0] - pcm[n - 1]) <= big, "曲 %s の尻 → 頭の段差" % a)
	return true


func test_room_plays_its_area_track() -> bool:
	var m := TestScreens.make_main()
	eq(m.bgm.loaded(), Bgm.TRACKS.size(), "5 曲とも読めた")
	m.play("1-2")
	eq(m.bgm.area, 1, "区域 1 の部屋で区域 1 の曲")
	ok(m.bgm.playing(), "鳴っている")
	var n: int = m.bgm.starts
	m.play("1-3")
	eq(m.bgm.starts, n, "同じ区域の部屋へ移っても鳴り直さない")
	m.play("2-1")
	eq(m.bgm.area, 2, "区域 2 の部屋で区域 2 の曲")
	m.pause("key")
	eq(m.bgm.track, "area2", "一時停止の間も区域の曲")
	m.show_areas("2-1")
	eq(m.bgm.track, Bgm.MENU, "区域選択ではタイトルの曲")
	ok(m.bgm.playing(), "鳴っている")
	m.free()
	return true


func test_menu_track_keeps_playing_across_menu_screens() -> bool:
	var m := TestScreens.make_main()
	eq(m.bgm.track, Bgm.MENU, "タイトルでタイトルの曲")
	ok(m.bgm.playing(), "鳴っている")
	var n: int = m.bgm.starts
	m.show_settings("title")
	m.show_title()
	m.show_areas("")
	m.show_title()
	m.show_areas("1-1")
	eq(m.bgm.starts, n, "タイトル → 設定 → タイトル → 区域選択の間、頭から鳴り直さない")
	m.play("1-1")
	eq(m.bgm.track, "area1", "部屋に入ると区域の曲")
	m._on_cleared({"id": "1-1", "grade": "A", "max_chain": 2, "hurt": 0, "ticks": 900})
	eq(m.bgm.track, "area1", "結果の画面の間も区域の曲")
	m._on_result("areas", "1-1")
	eq(m.bgm.track, Bgm.MENU, "区域選択へ戻るとタイトルの曲")
	eq(m.bgm.starts, n + 2, "曲が替わった時だけ頭から(区域 1・タイトル)")
	m.free()
	return true
