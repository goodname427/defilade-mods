extends SupplyNet
## Survival uses airdrops. Keep normal building, economy and production rules
## but never add depot roads to the terrain or the placement exclusion index.
var _deploying := true


func _lay_gate_roads() -> void:
	_base_roads = game.arena.plan.roads.size()
	for i in gates.size():
		# Keep valid endpoints for native queries, outside the playable area.
		gates[i] = Vector3.RIGHT.rotated(Vector3.UP, TAU * i / gates.size()) * (game.arena.half + 120.0)


func _publish_roads(roads: Array, _owe: RaiseOwed = null) -> void:
	roads.clear()


func _road_up_error(_at: Vector3, _team: int) -> String:
	return ""


func build_fob(at: Vector3, team: int, own_rule := false) -> Fob:
	# The host re-enters build_fob when applying its own network event.
	# Count completed pads, never calls. Clients replay the host positions.
	if team != 0:
		_deploying = false
	if _deploying and not load("res://scripts/core/net.gd").call("is_client"):
		var count := clampi(game.cfg.side_seats, 1, 4)
		var seat := fobs.size()
		if seat < count:
			at = Vector3.ZERO
			if count == 2:
				at.x = -40.0 if seat == 0 else 40.0
			elif count > 2:
				at = Vector3.LEFT.rotated(Vector3.UP, TAU * seat / count) * 56.0
	return super.build_fob(at, team, own_rule)
