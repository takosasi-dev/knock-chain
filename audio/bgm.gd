# 曲(FR-30): 区域ごとに 1 曲。assets/bgm/area<N>.wav(tools/gen_bgm.py が作る。WAV の smpl で繰り返す)を 1 つのプレイヤーで鳴らす。
# 同じ区域の部屋へ移る間は鳴らし続け、区域が変わったら替える。タイトルと区域選択では止める。読めない曲は音なしで続ける。
# 大きさは balance の BGM_VOLUME_DB(設定の画面に曲の音量は無い。仕様書 FR-25 は効果音の音量だけ)。
extends Node

const B := preload("res://core/balance.gd")
const AREAS := 4

var area := 0  # 今鳴らしている区域(0 は止めている)
var _streams := {}  # 区域 → AudioStream
var _player := AudioStreamPlayer.new()


func _ready() -> void:
	for a in range(1, AREAS + 1):
		var path := path_of(a)
		if ResourceLoader.exists(path):
			var stream := load(path) as AudioStream
			if stream != null:
				_streams[a] = stream
	_player.volume_db = B.BGM_VOLUME_DB
	add_child(_player)


static func path_of(a: int) -> String:
	return "res://assets/bgm/area%d.wav" % a


## 読めた曲の数(--smoke が 4 を求める。書き出しに曲が入っていないのを見落とさないように)。
func loaded() -> int:
	return _streams.size()


## 区域 a の曲にする。同じ区域なら鳴らし続ける。
func play_area(a: int) -> void:
	if a == area and _player.playing:
		return
	area = a
	_player.stop()
	if _streams.has(a):
		_player.stream = _streams[a]
		_player.play()


func stop() -> void:
	area = 0
	_player.stop()


func playing() -> bool:
	return _player.playing
