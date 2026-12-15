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
	"eye_white": "#F6F1E7",
	"warn": "#FF6A3D",
	"fuse": "#F4D23C",
	"light": "#7FC8A9",
	"heavy": "#A0674B",
	"shield": "#6F8FD8",
	"bomb": "#4A4458",
	"floater": "#C9A7E8",
	"shooter": "#E89A4C",
	"horn": "#F6F1E7",
	"plate": "#D8E2F4",
	"metal": "#9AA3B5",
	"wing": "#E8E0F4",
	"crown": "#F4D23C",
	"boss_1": "#B8475A",
	"boss_2": "#3F8F8A",
	"boss_3": "#5B5FA8",
	"boss_4": "#8E4FA0",
}

const C_SOLID := Color("#3B3447")
const C_SOLID_TOP := Color("#6A5E7E")
const C_SOLID_LIP := {"a1": Color("#6E5846"), "a2": Color("#64708C"), "a3": Color("#78523F"), "a4": Color("#68588C")}  # 区域ごとの床・段の上の縁
const C_DOOR_SHUT := Color("#4A4258")
const C_DOOR_OPEN := Color("#F4D23C")
# 敵の体の色(シートが読めない時の丸と、ボスの体力の帯)
const C_ENEMY := {
	"light": Color("#7FC8A9"),
	"heavy": Color("#A0674B"),
	"shield": Color("#6F8FD8"),
	"bomb": Color("#4A4458"),
	"floater": Color("#C9A7E8"),
	"shooter": Color("#E89A4C"),
}
const C_WARN := Color("#FF6A3D")  # 予兆(構え・点滅)と攻撃の当たり
const C_BULLET := Color("#FF6A3D")
const C_BOOM := Color("#FFB347")
const C_HP := Color("#E8553D")
const C_HP_EMPTY := Color("#4A4258")
const C_GRADE := {"S": Color("#F4D23C"), "A": Color("#F29A3C"), "B": Color("#7FC8A9"), "C": Color("#9A93A8")}
const C_LINE := Color("#1A1420")
const C_TEXT := Color("#F6F1E7")
const C_AIM := [Color("#F6F1E7"), Color("#F4D23C"), Color("#F29A3C"), Color("#E8553D")]  # 弱打・溜め 1・2・3
const C_BOSS := {"boss_1": Color("#B8475A"), "boss_2": Color("#3F8F8A"), "boss_3": Color("#5B5FA8"), "boss_4": Color("#8E4FA0")}
const C_SPAWN := Color("#7FC8A9")
const C_GUARD := Color("#A8DCFF")  # 跳ね返した・盾で受けた印(予兆の橙・弾と紛れない薄い空色。tests/test_art.gd が色の差を見る)
# 画面(タイトル・区域選択・結果・設定・一時停止)
const C_BG := Color("#1B1820")
const C_SHADE := Color(0.06, 0.05, 0.08, 0.78)  # 一時停止で部屋の上に重ねる
const C_PANEL := Color("#2E2838")
const C_PANEL_FOCUS := Color("#453B55")
const C_FOCUS := Color("#F4D23C")
const C_DIM := Color("#9A93A8")

# 字体: Noto Sans JP を strings.gd の字だけに絞った物(tools/subset_font.py)。太さは可変字体の wght で変える
const FONT_PATH := "res://assets/fonts/NotoSansJP-Subset.ttf"
static var _fonts := {}
static var _theme: Theme


static func color(key: String) -> Color:
	return Color(PALETTE[key])


static func font(weight: int = 500) -> Font:
	if not _fonts.has(weight):
		var fv := FontVariation.new()
		fv.base_font = load(FONT_PATH)
		fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_fonts[weight] = fv
	return _fonts[weight]


static func _box(bg: Color, border: Color, width: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(10)
	s.content_margin_left = 24
	s.content_margin_right = 24
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


## 画面の Control に掛ける見た目(字体・ボタンの 4 つの状態)。選んでいるボタンは黄色の枠(キーボードとゲームパッドで今どこかが分かる)。
static func theme() -> Theme:
	if _theme == null:
		_theme = Theme.new()
		_theme.default_font = font(500)
		_theme.default_font_size = 28
		_theme.set_stylebox("normal", "Button", _box(C_PANEL, C_PANEL, 0))
		_theme.set_stylebox("hover", "Button", _box(C_PANEL_FOCUS, C_FOCUS, 4))
		_theme.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), C_FOCUS, 4))
		_theme.set_stylebox("pressed", "Button", _box(C_FOCUS, C_FOCUS, 4))
		_theme.set_stylebox("disabled", "Button", _box(C_PANEL, C_PANEL, 0))
		_theme.set_color("font_color", "Button", C_TEXT)
		_theme.set_color("font_hover_color", "Button", C_FOCUS)
		_theme.set_color("font_focus_color", "Button", C_FOCUS)
		_theme.set_color("font_pressed_color", "Button", C_LINE)
		_theme.set_color("font_disabled_color", "Button", C_DIM)
		_theme.set_color("font_color", "Label", C_TEXT)
	return _theme


static func label(text: String, size: int, color: Color = C_TEXT, weight: int = 500) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## ボタン。node_name は --smoke とテストが目印にする名前。
static func button(node_name: String, text: String, size: int = 30, min_w: float = 420.0) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(min_w, 0)
	b.add_theme_font_size_override("font_size", size)
	return b
