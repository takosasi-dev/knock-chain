# 効果音の再生。assets/sfx/*.wav(tools/gen_sfx.py が作る)を読み、プレイヤーを順繰りに使って重ねて鳴らす。
# 同じ音を同じフレームに重ねない(共通 §4)。よく重なる音は鳴らすたびに音程を少し揺らす(連鎖の音は段の音程なので揺らさない)。知らない名前・読めないファイルは音なしで続ける。
# 写し元: parry-duel の audio/sfx.gd(コミット df8197f)。Web 用の unlock を外し、同じフレームの重なりを止めた。
extends Node

const B := preload("res://core/balance.gd")
const NAMES: Array = ["tap", "smash", "chain", "bonk", "bounce", "pop", "chain_end", "door", "block", "guard", "boom", "hurt", "shot", "warn",
	"spawn", "clear", "fail"]
const JITTER: Array = ["tap", "bonk", "bounce", "pop", "block", "shot", "hurt", "spawn"]  # 音程を揺らす音(B.SFX_JITTER を順に足す)

var dir := "res://assets/sfx/"
var played := 0  # 再生を始めた回数(テストが読む)
var last_pitch := 1.0
var volume := 1.0  # 設定の効果音の音量(0〜1。FR-25)。0 なら鳴らさない

var _streams := {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _frame := -1
var _this_frame := {}
var _jitter_at := {}  # 名前 → 次に使う揺れの番号


func _ready() -> void:
	for sound_name: String in NAMES:
		var path := dir + sound_name + ".wav"
		if ResourceLoader.exists(path):
			var stream := load(path) as AudioStream
			if stream != null:
				_streams[sound_name] = stream
	for i in B.SFX_VOICES:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	set_volume(volume)


## 音量(0〜1)を全部の声に掛ける。すぐ効く。
func set_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	for voice in _voices:
		voice.volume_db = B.SFX_VOLUME_DB + linear_to_db(maxf(volume, 0.0001))


## 鳴らしたら真。同じフレームにもう鳴らした音は鳴らさない。
func play(sound_name: String, semitones: int = 0) -> bool:
	var f := Engine.get_process_frames()
	if f != _frame:
		_frame = f
		_this_frame.clear()
	if _this_frame.has(sound_name) or not _streams.has(sound_name) or volume <= 0.0:
		return false
	_this_frame[sound_name] = true
	var voice := _voices[_next]
	_next = (_next + 1) % _voices.size()
	var st := float(semitones)
	if sound_name in JITTER:
		var k: int = _jitter_at.get(sound_name, 0)
		st += float(B.SFX_JITTER[k % B.SFX_JITTER.size()])
		_jitter_at[sound_name] = k + 1
	last_pitch = pow(2.0, st / 12.0)
	voice.stream = _streams[sound_name]
	voice.pitch_scale = last_pitch
	voice.play()
	played += 1
	return true
