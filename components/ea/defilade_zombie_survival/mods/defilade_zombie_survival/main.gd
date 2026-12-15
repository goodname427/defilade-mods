extends "survival.gd"

func room_version() -> String:
	return "0.16.0"


func room_hint() -> String:
	return "合作防守  /  同队独立席位，房主设置地图与尸潮"


func room_prepare(session: Node) -> bool:
	return _coop.open(session)


func room_close() -> void:
	_coop.close_room()


func launch_room(room: Node, seats: Dictionary) -> bool:
	_coop.begin(seats)
	return await start_coop_match(seats.size(), room)


func _supported(build: Dictionary) -> bool:
	return build.get("VERSION") == "0.1.238" and build.get("STAMP") == "15 Dec 13:13"
