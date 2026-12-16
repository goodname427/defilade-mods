extends Node
# Isolated EA test with the packaged framework, loaded as mods/zz_lobby_test/main.gd.
# Set DEFI_SCENE=maps and run --headless -- --noprefetch --nobootmatch.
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
	if OS.get_environment("DEFI_SCENE") == "maps":
		process_mode = Node.PROCESS_MODE_ALWAYS
		_run.call_deferred()


func _run() -> void:
	for i in 400:
		var game := get_tree().current_scene
		if is_instance_valid(game) and is_instance_valid(game.get("tester_menu")) and Engine.has_meta("defilade_play_modes"):
			await get_tree().create_timer(1.0).timeout
			var passed := await _check(game.get("tester_menu"), Engine.get_meta("defilade_play_modes")._lobby)
			print("PASS Mode maps" if passed else "FAIL Mode maps")
			get_tree().quit(0 if passed else 1)
			return
		await get_tree().create_timer(0.1).timeout
	get_tree().quit(1)



const CODES := ["W1-0C1T-R0H0W0-F-YA", "W1-0C1T-R0H0W0-F-YB"]
var launched := false

func map_policy(_option: int) -> Dictionary:
	return {"allow":[9, 11, 15], "deny":[9], "sizes":{15:[1, 3]},
		"default_map":15, "default_size":3, "gen_codes":CODES, "gen_labels":{CODES[0]:"First", CODES[1]:"Second"}}


func launch_solo(_option, _id, _menu):
	launched = true


func launch_lobby(_game, _session, _host, _rules): return false
func room_prepare(_session): return true
func room_version(): return "test"
func room_close(): pass
func lobby_presets(_option): return ["test"]
func lobby_hint(_option): return "test"


func _button(page, key: String):
	for b in page.find_children("*", "Button", true, false):
		if b.get_meta("lobby_key", "") == key:
			return b
	return null


func _check(menu, adapter) -> bool:
	var modes = Engine.get_meta("defilade_play_modes")
	for id in modes._providers.keys():
		modes.unregister(id, modes._providers[id].host)
	var titles: Array[String] = ["test"]
	modes.register(&"map_test", self, titles)
	await get_tree().process_frame
	var prior = [menu.map_idx, menu.map_size, menu.gen_code]
	menu._open_single()
	modes._choose(self, 1, "test")
	await get_tree().process_frame
	print("[probe] solo map ", menu.map_idx, " ", menu.map_size, " ", menu._buttons)
	for i in menu._map_buttons.size():
		if menu._map_buttons[i].is_visible_in_tree() != (i in [11, 15]):
			print("[probe] unexpected visibility ", i)
			return false
	if menu.map_idx != 15 or menu._map_buttons[9] in menu._buttons:
		return false
	menu._map_buttons[15].pressed.emit()
	if menu.map_size != 3:
		return false
	menu._size_btn.pressed.emit()
	print("[probe] size ", menu.map_size)
	if menu.map_size != 1:
		return false
	menu.map_size = 2
	await modes._start()
	menu.map_idx = 9
	await modes._start()
	if launched:
		return false
	menu._open_single()
	if [menu.map_idx, menu.map_size, menu.gen_code] != prior:
		print("[probe] original map not restored ", menu.map_idx, " ",menu.map_size, " ",menu.gen_code)
		return false
	modes._choose(self, 1, "test", true)
	menu._map_buttons[11].pressed.emit()
	var gen = menu._gen_page
	var code = gen.local.data.sgen
	print("[probe] gen ", code)
	if _button(gen, "map:Map").get_meta("value").text not in ["First", "Second"]:
		return false
	if code not in CODES or not _button(gen, "map:Size").disabled:
		return false
	_button(gen, "map:new").pressed.emit()
	gen._play()
	if menu.gen_code not in CODES or menu.gen_code == code:
		return false
	menu._open_single()
	menu._play_btn.pressed.emit()
	if not menu._map_buttons[9].is_visible_in_tree():
		return false
	menu._open_single()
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
	for frame in 4:
		await get_tree().process_frame
	if adapter._page != page:
		return false

	adapter._row("set:game").pressed.emit()
	var rts = load("res://scripts/modes/rts_lobby.gd")
	var saved = [rts.ground(lb), rts.size(lb), lb.rts_data("sgen")]
	adapter._row("set:game").pressed.emit()
	for frame in 4:
		await get_tree().process_frame
	print("[probe] enter ", link.data)
	if rts.ground(lb) != 11 or rts.size(lb) != 3:
		return false
	var proof = adapter._confirmation()
	_button(page, "map:Size").pressed.emit()
	for frame in 4:
		await get_tree().process_frame
	print("[probe] cycle ",link.data)
	if rts.size(lb) != 1 or proof == adapter._confirmation():
		return false
	_button(page, "map:Map").pressed.emit()
	for frame in 4:
		await get_tree().process_frame
	print("[probe] generated ",link.data)
	code = lb.rts_data("sgen")
	if rts.ground(lb) != 8 or code not in CODES or not _button(page,"map:Size").disabled:
		return false
	proof = adapter._confirmation()
	_button(page, "map:new").pressed.emit()
	for frame in 4:
		await get_tree().process_frame
	print("[probe] new ",link.data)
	var cfg = rts.lobby_config(get_tree().current_scene, lb, true)
	if cfg.mapgen not in CODES or cfg.mapgen == code or proof == adapter._confirmation():
		return false
	lb.set_rts_data("sgen", "invalid")
	if adapter._blocked() != "需选择兼容地图":
		return false
	adapter._row("set:game").pressed.emit()
	for frame in 4:
		await get_tree().process_frame
	print("[probe] restored ", link.data)
	return [rts.ground(lb), rts.size(lb), lb.rts_data("sgen")] == saved
