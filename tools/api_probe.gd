# このプロジェクトで使う Godot の API 名が、この版の ClassDB に実在するかを確かめて印字する(仕様書 §0「推測で書かない」)。
# 実行: python tools/gd.py run res://tools/api_probe.gd   全部あれば API_OK、無ければ MISSING の行と終了コード 1。
# 写し元: parry-duel の tools/api_probe.gd の形。調べる名前はこのゲームの物。
extends SceneTree

const METHODS := {
	"SpriteFrames": ["add_animation", "remove_animation", "has_animation", "set_animation_speed", "set_animation_loop",
		"get_animation_loop", "add_frame", "get_frame_count"],
	"AnimatedSprite2D": ["play", "pause"],
	"FileAccess": ["get_file_as_string"],
	"JSON": ["parse_string", "stringify"],
	"RegEx": ["create_from_string", "search_all"],
	"SceneTree": ["create_timer", "quit"],
	"OS": ["get_cmdline_user_args", "get_cmdline_args"],
	"CanvasItem": ["draw_line", "draw_rect", "draw_circle", "draw_arc", "draw_string", "draw_string_outline",
		"draw_colored_polygon", "draw_polyline", "queue_redraw"],
	"InputMap": ["add_action", "has_action", "action_add_event", "action_set_deadzone"],
	"Input": ["is_action_pressed"],
	"Time": ["get_ticks_usec", "get_ticks_msec"],
	"AudioStreamPlayer": ["play"],
	"ResourceLoader": ["exists"],
	"DirAccess": ["get_files_at", "get_directories_at"],
	"Engine": ["get_process_frames"],
	"ThemeDB": ["get_fallback_font"],
	"Font": ["get_string_size"],
	"Control": ["add_theme_font_size_override"],
	"Script": ["get_script_constant_map"],
}
const PROPS := {
	"AnimatedSprite2D": ["sprite_frames", "centered", "offset", "flip_h", "frame", "animation"],
	"AtlasTexture": ["atlas", "region"],
	"Label": ["text", "horizontal_alignment"],
	"InputEventKey": ["physical_keycode"],
	"InputEventJoypadButton": ["button_index"],
	"InputEventJoypadMotion": ["axis", "axis_value"],
	"AudioStreamPlayer": ["stream", "pitch_scale", "volume_db"],
	"Node2D": ["position"],
	"CanvasItem": ["modulate"],
}
const SIGNALS := {
	"AnimatedSprite2D": ["frame_changed"],
}
# @GlobalScope の定数(ClassDB に載らない)。名前を直に書く: 無ければこのスクリプトが読めず、API_OK が出ない
const GLOBALS := [KEY_A, KEY_D, KEY_W, KEY_S, KEY_SPACE, KEY_J, KEY_K, KEY_R, KEY_ESCAPE,
	JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_BACK, JOY_BUTTON_START,
	JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN,
	JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, HORIZONTAL_ALIGNMENT_CENTER, HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT]


func _initialize() -> void:
	var missing := 0
	for cls: String in METHODS:
		for m: String in METHODS[cls]:
			if not ClassDB.class_has_method(cls, m):
				print("MISSING method %s.%s" % [cls, m])
				missing += 1
	for cls: String in PROPS:
		var names := ClassDB.class_get_property_list(cls).map(func(p: Dictionary) -> String: return p["name"])
		for p: String in PROPS[cls]:
			if not p in names:
				print("MISSING property %s.%s" % [cls, p])
				missing += 1
	for cls: String in SIGNALS:
		for s: String in SIGNALS[cls]:
			if not ClassDB.class_has_signal(cls, s):
				print("MISSING signal %s.%s" % [cls, s])
				missing += 1
	print("constants %d" % GLOBALS.size())
	print("Godot %s" % Engine.get_version_info()["string"])
	if missing == 0:
		print("API_OK")
	quit(1 if missing else 0)
