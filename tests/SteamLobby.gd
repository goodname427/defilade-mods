extends Node
# Isolated EA test with the two packaged mods, loaded as mods/zz_lobby_test/main.gd.
# Set DEFI_SCENE=lobby and run --headless -- --noprefetch --nobootmatch.
# Only the Steam service is simulated. No room is created or joined.

class MockLink extends "res://scripts/core/steam_link.gd":
	var data = {}
	var own = {}
	func lobby_data(_id: int, key: String) -> String: return data.get(key, "")
	func member_data(_id: int, member: int, key: String) -> String: return own.get(member, {}).get(key, "")
	func members_of(_id: int) -> Array: return [11, 22]
	func name_of(sid: int) -> String: return "Seat " + str(sid)
	func owner_of(_id: int) -> int: return 11
	func ping_between(_a: String, _b: String) -> int: return 20
	func ping_place() -> String: return ""
	func say_in_lobby(_id: int, _txt: String) -> bool:
		return true
	func set_joinable(_id: int, _joinable: bool) -> void: pass
	func set_lobby_data(_id: int, key: String, val: String) -> void: data[key] = val
	func set_member_data(_id: int, key: String, val: String) -> void:
		if not own.has(my_id): own[my_id] = {}
		own[my_id][key] = val
	func set_member_limit(_id: int, _n: int) -> void: pass


func _ready() -> void:
	if OS.get_environment("DEFI_SCENE") == "lobby":
		process_mode = Node.PROCESS_MODE_ALWAYS
		_run.call_deferred()


func _run() -> void:
	for i in 400:
		var game := get_tree().current_scene
		if is_instance_valid(game) and is_instance_valid(game.get("tester_menu")) and Engine.has_meta("defilade_play_modes"):
			await get_tree().create_timer(1.0).timeout
			var passed := await _check(game.get("tester_menu"), Engine.get_meta("defilade_play_modes")._lobby)
			print("PASS Steam lobby" if passed else "FAIL Steam lobby")
			get_tree().quit(0 if passed else 1)
			return
		await get_tree().create_timer(0.1).timeout
	get_tree().quit(1)


func _check(menu, adapter) -> bool:
	var link := MockLink.new()
	link.my_id = 11
	link.on = true
	var lb = load("res://scripts/core/net_lobby.gd").new()
	lb.link = link
	lb.lobby = 31
	lb.owner_id = 11
	lb.seats.w1 = 11
	lb.seats.w2 = 22
	lb.members = {11:{"name":"A"}, 22:{"name":"B"}}
	var page = load("res://scripts/ui/lobby_page.gd").new(lb, Callable(menu, "_make_button"))
	page.make_option = Callable(menu, "_option")
	menu.set("_lobby_page", page)
	add_child(page)
	page.set_open(true)
	page.rebuild()
	await get_tree().process_frame
	await get_tree().process_frame
	if adapter._page != page:
		return false
	# Frontlines, Skirmish RTS, then the registered provider.
	for i in 2:
		adapter._row("set:game").pressed.emit()
	if adapter._row("set:game").get_meta("value").text != "僵尸求生" or not page.primary().disabled:
		return false
	adapter._row("set:mode").pressed.emit()
	adapter._hint.pressed.emit()
	adjust(adapter, "prep", "ui_left", 18)
	adapter._dismiss_editor()
	if adapter._rules.prep != 105:
		return false
	adapter._hint.pressed.emit()
	adjust(adapter, "prep", "ui_left", 18)
	adjust(adapter, "starting_supply", "ui_right", 21)
	adapter._dialog.find_child("ApplySettings", true, false).pressed.emit()
	if adapter._rules.prep != 15 or adapter._rules.starting_supply != 910:
		return false
	link.my_id = 22
	page.rebuild()
	adapter._hint.pressed.emit()
	var field = adapter._dialog.find_child("prep", true, false)
	if not field.get_meta("value").text.begins_with("15 ") or field.focus_mode != Control.FOCUS_NONE or adapter._dialog.find_child("ApplySettings", true, false):
		return false
	adapter._dismiss_editor()
	page.primary().pressed.emit()
	if not lb.is_ready(22) or not adapter._armed_lobby:
		return false
	var key: String = link.data.dpm_game
	link.data.dpm_game = key.get_slice(":", 0) + ":0:123"
	page.rebuild()
	if adapter._armed_lobby:
		return false
	link.my_id = 11
	page.rebuild()
	if not page.primary().disabled:
		return false
	adapter._row("set:game").pressed.emit()
	var restored: bool = link.data.dpm_game.is_empty() and lb.rts_data("sbot").is_empty()
	page.free()
	lb.free()
	link.free()
	return restored

func adjust(adapter, key: String, action: String, count: int) -> void:
	var row: Button = adapter._dialog.find_child(key, true, false)
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	for i in count:
		row.gui_input.emit(event)
