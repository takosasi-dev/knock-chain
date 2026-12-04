# 画面の色の表。art_src/palette.py の PALETTE と同じ値を持つ(共通 §5.2。tests/test_art.gd が食い違いを見る)。
extends RefCounted

const PALETTE := {
	"skin": "#F2C29B",
	"hair": "#3A2A3F",
	"shirt": "#E8553D",
	"pants": "#2F4E7A",
	"glove": "#F4D23C",
	"shoe": "#2A2530",
	"line": "#1A1420",
	"eye": "#1A1420",
}


static func color(key: String) -> Color:
	return Color(PALETTE[key])
