extends "survival.gd"

func _solo_only() -> bool:
	return true


func _supported(build: Dictionary) -> bool:
	return build.get("VERSION") == "0.1.238" and build.get("STAMP") == "15 Dec 13:13"
