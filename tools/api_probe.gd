# このプロジェクトで使う Godot の API 名が、この版の ClassDB に実在するかを確かめて印字する(仕様書 §0「推測で書かない」)。
# 実行: python tools/gd.py run res://tools/api_probe.gd   全部あれば API_OK、無ければ MISSING の行と終了コード 1。
# 写し元: parry-duel の tools/api_probe.gd の形。調べる名前はこのゲームの物。
extends SceneTree

const METHODS := {
	"SpriteFrames": ["add_animation", "remove_animation", "has_animation", "set_animation_speed", "set_animation_loop",
		"get_animation_loop", "add_frame", "get_frame_count", "get_frame_texture"],
	"AnimatedSprite2D": ["play", "pause"],
	"FileAccess": ["get_file_as_string", "file_exists", "open", "store_string", "close"],
	"JSON": ["parse_string", "stringify", "parse"],
	"RegEx": ["create_from_string", "search_all"],
	"SceneTree": ["create_timer", "quit"],
	"OS": ["get_cmdline_user_args", "get_cmdline_args"],
	"CanvasItem": ["draw_line", "draw_rect", "draw_circle", "draw_arc", "draw_string", "draw_string_outline",
		"draw_colored_polygon", "draw_polyline", "queue_redraw", "draw_texture", "draw_texture_rect", "draw_texture_rect_region"],
	"InputMap": ["add_action", "has_action", "action_add_event", "action_set_deadzone", "action_has_event", "action_get_events"],
	"Input": ["is_action_pressed", "parse_input_event"],
	"InputEvent": ["is_action_pressed", "is_action"],
	"Control": ["add_theme_font_size_override", "add_theme_font_override", "add_theme_color_override", "add_theme_constant_override",
		"grab_focus", "has_focus", "accept_event", "set_anchors_preset", "get_global_rect", "get_combined_minimum_size"],
	"Theme": ["set_stylebox", "set_color"],
	"StyleBoxFlat": ["set_border_width_all", "set_corner_radius_all"],
	"FontFile": ["has_char"],
	"TextServer": ["name_to_tag"],
	"TextServerManager": ["get_primary_interface"],
	"Node": ["queue_free", "move_child", "get_viewport", "find_child", "find_children"],
	"Viewport": ["set_input_as_handled", "push_input", "gui_get_focus_owner", "get_visible_rect"],
	"Node2D": ["draw_set_transform"],
	"ProjectSettings": ["get_setting"],
	"Time": ["get_ticks_usec", "get_ticks_msec"],
	"AudioStreamPlayer": ["play", "stop", "is_playing"],
	"AudioStream": ["get_length"],
	"AudioServer": ["add_bus_effect", "get_bus_effect_count", "get_bus_effect"],
	"AudioEffectHardLimiter": ["set_ceiling_db", "get_ceiling_db"],
	"ResourceLoader": ["exists"],
	"DirAccess": ["get_files_at", "get_directories_at", "rename_absolute", "remove_absolute", "make_dir_recursive_absolute"],
	"Engine": ["get_process_frames"],
	"ThemeDB": ["get_fallback_font"],
	"Font": ["get_string_size"],
	"Script": ["get_script_constant_map"],
}
const PROPS := {
	"AnimatedSprite2D": ["sprite_frames", "centered", "offset", "flip_h", "frame", "animation"],
	"AtlasTexture": ["atlas", "region"],
	"Label": ["text", "horizontal_alignment"],
	"InputEventKey": ["physical_keycode"],
	"InputEventJoypadButton": ["button_index"],
	"InputEventJoypadMotion": ["axis", "axis_value"],
	"AudioStreamPlayer": ["stream", "pitch_scale", "volume_db", "playing"],
	"AudioStreamWAV": ["loop_mode", "loop_begin", "loop_end", "mix_rate"],
	"ScrollContainer": ["follow_focus", "horizontal_scroll_mode"],
	"Node2D": ["position"],
	"CanvasItem": ["modulate", "visible", "texture_repeat", "texture_filter"],
	"JSON": ["data"],
	"InputEventAction": ["action", "pressed"],
	"FontVariation": ["base_font", "variation_opentype"],
	"Theme": ["default_font", "default_font_size"],
	"StyleBoxFlat": ["bg_color", "border_color", "content_margin_left"],
	"Control": ["theme", "focus_mode", "custom_minimum_size", "size_flags_horizontal", "mouse_filter", "size"],
	"BaseButton": ["focus_mode"],
	"GridContainer": ["columns"],
	"BoxContainer": ["alignment"],
	"ColorRect": ["color"],
}
const SIGNALS := {
	"AnimatedSprite2D": ["frame_changed"],
	"BaseButton": ["pressed"],
	"Control": ["focus_entered", "gui_input"],
	"Input": ["joy_connection_changed"],
}
# @GlobalScope の定数(ClassDB に載らない)。名前を直に書く: 無ければこのスクリプトが読めず、API_OK が出ない
const GLOBALS := [KEY_A, KEY_D, KEY_W, KEY_S, KEY_SPACE, KEY_J, KEY_K, KEY_R, KEY_ESCAPE,
	JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_BACK, JOY_BUTTON_START,
	JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN,
	JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, HORIZONTAL_ALIGNMENT_CENTER, HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT,
	Node.NOTIFICATION_APPLICATION_FOCUS_OUT, Control.PRESET_FULL_RECT, Control.FOCUS_ALL, Control.SIZE_SHRINK_CENTER,
	Control.MOUSE_FILTER_IGNORE, BoxContainer.ALIGNMENT_CENTER, AudioStreamWAV.LOOP_FORWARD,
	ScrollContainer.SCROLL_MODE_DISABLED, Control.SIZE_EXPAND_FILL, CanvasItem.TEXTURE_REPEAT_ENABLED]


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
