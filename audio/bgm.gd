# 曲(FR-30): タイトルとメニューの曲 1 つと、区域ごとに 1 曲。assets/bgm/<曲>.wav(tools/gen_bgm.py が作る。WAV の smpl で繰り返す)を 1 つのプレイヤーで鳴らす。
# 同じ曲のままの間は鳴らし続け(メニューの画面の間・同じ区域の部屋の間を移っても頭から鳴り直さない)、曲が変わったら替える。読めない曲は音なしで続ける。
# 大きさは balance の BGM_VOLUME_DB に設定の曲の音量(0〜1。0 で無音)を掛ける。
extends Node

const B := preload("res://core/balance.gd")
const AREAS := 4
const MENU := "title"  # タイトル・区域選択・設定(タイトルから開いた時)の曲
const TRACKS := ["title", "area1", "area2", "area3", "area4"]

var track := ""  # 今鳴らしている曲の名前("" は止めている)
var area := 0  # 今鳴らしている区域(メニューの曲と止めている間は 0)
var starts := 0  # 曲を頭から鳴らし始めた回数(テストが「メニューの画面を移っても鳴り直さない」を見る)
var volume := 1.0  # 設定の曲の音量(0〜1)
var _streams := {}  # 曲の名前 → AudioStream
var _player := AudioStreamPlayer.new()


func _ready() -> void:
	for t: String in TRACKS:
		var path := path_of(t)
		if ResourceLoader.exists(path):
			var stream := load(path) as AudioStream
			if stream != null:
				_streams[t] = stream
	add_child(_player)
	set_volume(volume)


## 曲の音量(0〜1)。すぐ効く。0 なら -80 dB 以下(無音)。
func set_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	_player.volume_db = B.BGM_VOLUME_DB + linear_to_db(maxf(volume, 0.0001))


func volume_db() -> float:
	return _player.volume_db


static func path_of(t: String) -> String:
	return "res://assets/bgm/%s.wav" % t


## 読めた曲の数(--smoke が全部を求める。書き出しに曲が入っていないのを見落とさないように)。
func loaded() -> int:
	return _streams.size()


## 曲 t にする。同じ曲を鳴らしている間は何もしない(頭から鳴り直さない)。
func play_track(t: String) -> void:
	if t == track and _player.playing:
		return
	track = t
	area = int(t.trim_prefix("area")) if t.begins_with("area") else 0
	_player.stop()
	if _streams.has(t):
		_player.stream = _streams[t]
		_player.play()
		starts += 1


## 区域 a の曲にする。
func play_area(a: int) -> void:
	play_track("area%d" % a)


## タイトルとメニューの曲にする。
func play_menu() -> void:
	play_track(MENU)


func stop() -> void:
	track = ""
	area = 0
	_player.stop()


func playing() -> bool:
	return _player.playing
