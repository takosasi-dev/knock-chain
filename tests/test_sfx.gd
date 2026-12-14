# 効果音と曲の WAV のテスト(Phase 5): 波形の最大が割れない(-1 dBFS 未満)・効果音の長さ・画面に届く event に音がある・
# よく重なる音は鳴らすたびに音程を揺らし、連鎖の音は段の音程のまま揺らさない(FR-11)・溜め打ちは段が上がるほど低い。音は鳴らして確かめない(窓なし)。
extends "res://tests/suite.gd"

const Sfx := preload("res://audio/sfx.gd")
const Bgm := preload("res://audio/bgm.gd")
const RoomView := preload("res://ui/room_view.gd")
const TestBgm := preload("res://tests/test_bgm.gd")
const CLIP := 29204  # -1 dBFS(32767 × 10^(-1/20))
# 画面に届く event の全部(core/world.gd が _events に積む物)
const EVENTS := ["hit", "launch", "bounce", "collide", "block", "boss_guard", "down", "chain_end", "door_open", "room_fail", "room_clear",
	"shot", "telegraph", "boss_stomp", "spawn", "boss_hit", "boss_down", "explode", "player_hurt", "bullet_break"]


static func peak(path: String) -> int:
	var pcm := TestBgm.samples(path)
	var m := 0
	for s in pcm:
		m = maxi(m, absi(s))
	return m


func test_no_wav_clips() -> bool:
	var paths: Array = []
	for n: String in Sfx.NAMES:
		paths.append("res://assets/sfx/%s.wav" % n)
	for t: String in Bgm.TRACKS:
		paths.append(Bgm.path_of(t))
	for p: String in paths:
		ok(FileAccess.file_exists(p), "%s がある" % p)
		var pk := peak(p)
		ok(pk > 1000 and pk < CLIP, "%s の最大 %d が割れない(-1 dBFS 未満)" % [p, pk])
	return true


func test_sfx_lengths() -> bool:
	for n: String in Sfx.NAMES:
		var s := load("res://assets/sfx/%s.wav" % n) as AudioStreamWAV
		ok(s != null and s.get_length() > 0.05 and s.get_length() <= 1.2, "%s の長さ %.2f 秒(0.05〜1.2)" % [n, s.get_length() if s else -1.0])
	return true


func test_every_event_has_a_sound() -> bool:
	for t: String in EVENTS:
		var e := {"type": t, "level": 2, "chain_index": 3}
		var s := RoomView.sound_of(e)
		ok(not s.is_empty() and s[0] in Sfx.NAMES, "%s に音がある: %s" % [t, s])
	eq(RoomView.sound_of({"type": "launch", "chain_index": 1}), [], "最初に殴った敵の飛び出しは殴りの音だけ")
	eq(RoomView.sound_of({"type": "launch", "chain_index": 5}), ["chain", 3], "連鎖の段ごとに音程を上げる")
	eq(RoomView.sound_of({"type": "hit", "level": 0})[0], "tap", "弱打")
	var low1: int = RoomView.sound_of({"type": "hit", "level": 1})[1]
	var low3: int = RoomView.sound_of({"type": "hit", "level": 3})[1]
	ok(low3 < low1, "溜め 3 は溜め 1 より低い")
	return true


func test_jitter_varies_pitch_but_not_chain() -> bool:
	var s := Sfx.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(s)
	var pitches := {}
	for i in 4:
		s._this_frame.clear()  # 別のフレームとして鳴らす
		s.play("bounce")
		pitches[snappedf(s.last_pitch, 0.0001)] = true
	ok(pitches.size() >= 3, "跳ねる音は鳴らすたびに音程が揺れる: %s" % [pitches.keys()])
	for i in 4:
		s._this_frame.clear()
		s.play("chain", 2)
		ok(absf(s.last_pitch - pow(2.0, 2.0 / 12.0)) < 0.0001, "連鎖の音は揺らさない")
	s.free()
	return true
