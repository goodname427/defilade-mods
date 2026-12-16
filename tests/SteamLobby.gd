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


func _map_button(page: Node, key: String) -> Button:
	for b: Button in page.find_children("*", "Button", true, false):
		if b.get_meta("lobby_key", "") == key:
			return b
	return null


func _settle() -> void:
	# Native map cards attach listeners after the room has been rebuilt.
	for frame in 4:
		await get_tree().process_frame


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
	# Enter from a non-cooperative RTS layout. Offer one explicit correction.
	adapter._row("set:game").pressed.emit()
	var rts = load("res://scripts/modes/rts_lobby.gd")
	rts.set_layout(lb, Vector2i(3, 1))
	adapter._row("set:game").pressed.emit()
	adapter._row("set:teams").pressed.emit()
	if rts.layout(lb) != Vector2i(2, 2):
		return false
	lb.seats.w1 = 11
	lb.seats.w2 = 22
	lb.seats.e1 = 0
	lb.seats.e2 = 0
	link.data.seats = lb._seats_text()
	# Restore the test players to the same side after native reseating.
	adapter._fill_opponent()
	if rts.bots_on(lb, 1) != 1:
		return false
	page.rebuild()
	if adapter._row("set:game").get_meta("value").text != "僵尸求生" or not page.primary().disabled:
		return false
	await _settle()
	var provider = adapter._modes[adapter._selected()].host
	var policy = provider.map_policy(1)
	var start_code = lb.rts_data("sgen")
	if start_code not in policy.gen_codes or _map_button(page, "map:Map").get_meta("value").text != policy.gen_labels[start_code]:
		return false
	if not _layouts(adapter._settings.get_script()):
		return false
	for key in ["set:west", "colour", "set:fog of war", "set:armycap", "set:password"]:
		if not adapter._row(key).is_visible_in_tree():
			return false
	for key in ["set:east", "set:tickets", "set:ai supply"]:
		if adapter._row(key) and adapter._row(key).is_visible_in_tree():
			return false
	for faction in [1, 2, 0]:
		adapter._row("set:west").pressed.emit()
		adapter._row("set:fog of war").pressed.emit()
		var cfg = rts.lobby_config(get_tree().current_scene, lb, true)
		if cfg.faction_of(0) != faction or cfg.rts_fog != (lb.fog_level() != 0) or cfg.black_fog != (lb.fog_level() == 2):
			return false
	if not adapter._row("set:teams").disabled:
		return false
	adapter._row("set:mode").pressed.emit()
	var rows = page.get("_match_rows")
	if not rows.is_ancestor_of(adapter._settings):
		return false
	if not adapter._settings.find_child("prep", true, false).is_visible_in_tree():
		return false
	adjust(adapter, "prep", "ui_left", 18)
	adapter._settings.entry.pressed.emit()
	if not adapter._settings.find_child("starting_supply", true, false).is_visible_in_tree():
		return false
	adjust(adapter, "starting_supply", "ui_right", 21)
	await get_tree().create_timer(0.6).timeout
	if adapter._rules.prep != 15 or adapter._rules.starting_supply != 910:
		return false
	if not adapter._settings.details.visible:
		return false
	link.my_id = 22
	page.rebuild()
	adapter._settings.show_details(false)
	var field = adapter._settings.find_child("prep", true, false)
	if not field.get_meta("value").text.begins_with("15 ") or field.focus_mode != Control.FOCUS_NONE:
		return false
	page.primary().pressed.emit()
	if not lb.is_ready(22) or not adapter._armed_lobby or adapter._provider != provider:
		return false
	var session = load("res://scripts/core/net.gd").get("session")
	if provider._coop._session != session or not session.handlers.has(provider._coop.STATE_PACKET):
		return false
	var old_proof = adapter._confirmation()
	link.my_id = 11
	page.rebuild()
	await _settle()
	_map_button(page, "map:new").pressed.emit()
	await _settle()
	if lb.rts_data("sgen") == start_code or adapter._confirmation() == old_proof or not page.primary().disabled:
		return false
	if adapter._armed_lobby or provider._coop._session != null:
		return false
	link.my_id = 22
	page.rebuild()
	if lb.is_ready(22):
		page.primary().pressed.emit()
	page.primary().pressed.emit()
	if not adapter._armed_lobby or provider._coop._session != session:
		return false
	link.my_id = 11
	page.rebuild()
	if page.primary().disabled:
		return false
	adapter._settings.show_details(false)
	adapter._row("set:west").pressed.emit()
	if not page.primary().disabled:
		return false
	link.my_id = 22
	page.rebuild()
	if lb.is_ready(22):
		page.primary().pressed.emit()
	page.primary().pressed.emit()
	if not adapter._armed_lobby:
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
	if not restored:
		return false
	var modes = Engine.get_meta("defilade_play_modes")
	menu._open_single()
	modes._cards[0].get_child(0).pressed.emit()
	await _settle()
	for i in menu._map_buttons.size():
		if menu._map_buttons[i].is_visible_in_tree() != (i in policy.allow):
			return false
	menu._map_buttons[11].pressed.emit()
	var gen = menu._gen_page
	if gen.local.data.sgen not in policy.gen_codes:
		return false
	_map_button(gen, "map:new").pressed.emit()
	gen._play()
	await _settle()
	if menu.gen_code not in policy.gen_codes:
		return false
	if menu._size_btn.get_meta("value").text != policy.gen_labels[menu.gen_code]:
		return false
	for button in menu._side_buttons:
		if not button.is_visible_in_tree():
			return false
		button.pressed.emit()
	if menu.faction_idx != 2 or menu._enemy_btn.is_visible_in_tree() or not menu._fog_btn.is_visible_in_tree():
		return false
	modes._custom.entry.pressed.emit()
	modes._custom._select(2, "")
	modes._custom._select(3, "丧尸种类")
	if not modes._custom.find_child("crawler", true, false).is_visible_in_tree():
		return false
	modes._custom.show_details(false)
	menu._close_side()
	menu._close_maps()
	await get_tree().process_frame
	menu._play_btn.pressed.emit()
	menu._map_buttons[15].pressed.emit()
	await get_tree().process_frame
	if not menu._enemy_btn.is_visible_in_tree() or not menu._rules_btn.is_visible_in_tree() or not menu._start_btn.pressed.is_connected(Callable(menu, "_start_match")):
		return false
	menu._open_single()
	return await _check_launch(menu, adapter, provider, policy)


# Simulate only the Steam transport and invoke the original local map builder.
func _check_launch(menu, adapter, provider, policy) -> bool:
	var link := MockLink.new()
	link.my_id = 11
	link.on = true
	var lb = load("res://scripts/core/net_lobby.gd").new()
	lb.link = link
	lb.lobby = 32
	lb.owner_id = 11
	lb.members = {11:{"name":"A"}, 22:{"name":"B"}}
	var page = load("res://scripts/ui/lobby_page.gd").new(lb, Callable(menu, "_make_button"))
	page.make_option = Callable(menu, "_option")
	menu.set("_lobby_page", page)
	add_child(page)
	page.set_open(true)
	page.rebuild()
	await _settle()
	adapter._row("set:game").pressed.emit()
	await _settle()
	adapter._row("set:game").pressed.emit()
	var rts = load("res://scripts/modes/rts_lobby.gd")
	rts.set_layout(lb, Vector2i(2, 2))
	lb.seats.w1 = 11
	lb.seats.w2 = 22
	lb.seats.e1 = 0
	lb.seats.e2 = 0
	link.data.seats = lb._seats_text()
	adapter._fill_opponent()
	await _settle()
	link.my_id = 22
	page.rebuild()
	page.primary().pressed.emit()
	if not lb.is_ready(22) or adapter._provider != provider:
		print("[map] guest not armed ", adapter._blocked(), " ", page.primary().tooltip_text)
		return false
	link.my_id = 11
	page.rebuild()
	var game = get_tree().current_scene
	game.reports_asked = true
	var code = lb.rts_data("sgen")
	if code not in policy.gen_codes or page.primary().disabled:
		return false
	var expected = rts.lobby_config(game, lb, true)
	if expected.mapgen != code:
		return false
	if not provider._defense_map.configure(expected, code):
		return false
	adapter._primary(func():
		lb.state = "starting"
		rts.begin_lobby(game, lb, true))
	for i in 1000:
		await get_tree().process_frame
		if is_instance_valid(game.supply) and not game.supply.fobs.is_empty():
			var cfg = game.cfg
			print("[map] ", code, " seed=", cfg.map_seed, " style=", cfg.style, " supply=", game.supply.get_script().resource_path)
			if not game.supply.get_script().resource_path.ends_with("/defense_supply.gd"):
				return false
			return cfg.mapgen == "" and cfg.map_seed == expected.map_seed and cfg.style == expected.style and cfg.layout == expected.layout and adapter._pending_code.is_empty()
	return false


# Exercise a second provider shape without requiring another installed mod.
func _layouts(script) -> bool:
	for policy in [{}, {"sections":{"全部":["a","b","c"]}}, {"inline":["b"],"sections":{"进阶":["a","b"]}}]:
		var view = script.new()
		var fields = {"a":Button.new(), "b":Button.new(), "c":Button.new()}
		view.build(fields, policy, {}, true)
		add_child(view)
		var flat = not policy.has("sections")
		var all_nested = not flat and not policy.has("inline")
		var ok = (view.entry == null) == flat
		ok = ok and fields.a.is_visible_in_tree() == flat
		ok = ok and fields.b.is_visible_in_tree() == (not all_nested)
		ok = ok and fields.c.is_visible_in_tree() == (not all_nested)
		if not flat:
			view.entry.pressed.emit()
			ok = ok and fields.a.is_visible_in_tree() and fields.b.is_visible_in_tree() == all_nested
			view.show_details(false)
		view.free()
		if not ok:
			return false
	return true


func adjust(adapter, key: String, action: String, count: int) -> void:
	var row: Button = adapter._settings.find_child(key, true, false)
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	for i in count:
		row.gui_input.emit(event)
