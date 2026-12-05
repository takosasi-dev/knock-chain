# 全部屋の検査(§9.11・AC-2)。data/rooms の全部屋を room_store.validate で見て、落ちた部屋と理由を印字する。
# python tools/gd.py run res://tools/check_rooms.gd   失敗 0 なら ROOMS_OK と終了コード 0。
extends SceneTree

const RoomStore := preload("res://core/room_store.gd")


func _initialize() -> void:
	var seen := {}
	var bad := 0
	var ids := RoomStore.list_ids()
	for id: String in ids:
		var r := RoomStore.load_room(id)
		var errors: Array = r["errors"] if not r["errors"].is_empty() else RoomStore.validate(r["room"], seen)
		for e: String in errors:
			print("NG  ", e)
		bad += 1 if not errors.is_empty() else 0
	print("%d 部屋中 %d 部屋が失敗" % [ids.size(), bad])
	if bad == 0 and not ids.is_empty():
		print("ROOMS_OK")
	quit(0 if bad == 0 and not ids.is_empty() else 1)
