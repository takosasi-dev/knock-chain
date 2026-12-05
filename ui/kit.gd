# 画面の色の表。PALETTE は art_src/palette.py と同じ値を持つ(共通 §5.2。tests/test_art.gd が食い違いを見る)。
# その下の C_ は画面だけの色(部屋・形だけの敵・字)。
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

const C_SOLID := Color("#3B3447")
const C_SOLID_TOP := Color("#6A5E7E")
const C_DOOR_SHUT := Color("#4A4258")
const C_DOOR_OPEN := Color("#F4D23C")
const C_LIGHT := Color("#7FC8A9")  # 軽い敵(形だけ。Phase 5 で絵にする)
const C_LINE := Color("#1A1420")
const C_EYE_WHITE := Color("#F6F1E7")
const C_TEXT := Color("#F6F1E7")
const C_AIM := [Color("#F6F1E7"), Color("#F4D23C"), Color("#F29A3C"), Color("#E8553D")]  # 弱打・溜め 1・2・3


static func color(key: String) -> Color:
	return Color(PALETTE[key])
