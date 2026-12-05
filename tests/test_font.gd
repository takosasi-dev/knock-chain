# 字体のテスト: strings.gd の全部の文言の全部の字が、同梱の字体(Noto Sans JP を絞った物)にある。
# 画面の Control の既定の字体(project.godot)と、部屋の字を描く Kit.font() がその字体を使う。
extends "res://tests/suite.gd"

const S := preload("res://core/strings.gd")
const Kit := preload("res://ui/kit.gd")


## 定数の値から文字列を全部集める(辞書の値と鍵・配列の中も)。
static func texts_of(v: Variant, out: Array) -> void:
	match typeof(v):
		TYPE_STRING:
			out.append(v)
		TYPE_ARRAY:
			for x: Variant in v:
				texts_of(x, out)
		TYPE_DICTIONARY:
			for k: Variant in v:
				texts_of(k, out)
				texts_of(v[k], out)


func test_every_string_char_in_font() -> bool:
	var font := load(Kit.FONT_PATH) as FontFile
	ok(font != null, "字体を読める")
	var texts: Array = []
	texts_of((S as Script).get_script_constant_map().values(), texts)
	ok(texts.size() > 40, "文言を集めた: %d" % texts.size())
	var missing := {}
	for t: String in texts:
		for ch in t:
			var code := ch.unicode_at(0)
			if code >= 0x20 and not font.has_char(code):
				missing[ch] = true
	eq("".join(missing.keys()), "", "字体に無い字(python tools/subset_font.py を回し直す)")
	return true


func test_fonts_wired() -> bool:
	eq(ProjectSettings.get_setting("gui/theme/custom_font"), Kit.FONT_PATH, "画面の既定の字体")
	var fv := Kit.font(700) as FontVariation
	ok(fv != null and fv.base_font.resource_path == Kit.FONT_PATH, "部屋の字の字体")
	eq(Kit.theme().default_font, Kit.font(500), "画面の見た目の字体")
	return true
