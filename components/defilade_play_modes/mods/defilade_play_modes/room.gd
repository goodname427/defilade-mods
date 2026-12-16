extends Node
## The game owns Host, Join, map selection and the connection. Add one gameplay
## setting to the native cooperative host page, only while providers exist.
const HOST := 1
const REQUEST := "选择玩法 "
const ACCEPT := "确认玩法 "
var _net: Script
var _menu: CanvasLayer
var _choose: Callable
var _session: Node
var _modes := []
var _setting: Button
var _play: Button
var _accept: Button
var _start: Button
var _index := 0
var _peer := 0
var _approved := false
var _request := ""
var _provider: Node
var _map := {}
var _maps := preload("maps.gd").new()
var _loading := false
var _playing := false
var _old := {}
var _waiting: int
var _direct: int


func _ready() -> void:
	_net = load("res://scripts/core/net.gd")
	_waiting = _net.get_script_constant_map().Stage.WAITING
	_direct = _net.get_script_constant_map().Transport.ENET


func attach(menu: CanvasLayer, choose: Callable) -> void:
	_menu = menu
	_choose = choose
	_setting = null
	_accept = null
	_play = null
	_start = null


func refresh(providers: Dictionary) -> void:
	_modes.clear()
	for id in providers:
		var data: Dictionary = providers[id]
		var host: Node = data.host
		if not is_instance_valid(host) or not host.has_method("launch_room"):
			continue
		for i in data.titles.size():
			_modes.append({"host": host, "title": data.titles[i], "index": i+1,
				"key": str(id) + "/" + str(i+1) + "/" + str(host.call("room_version"))})
	if _modes.is_empty():
		_detach()
		return
	if is_instance_valid(_setting):
		_reset()
		return
	var page: Control = _menu.get("_host_page")
	var join: Control = _menu.get("_join_page")
	var mode: Button = _menu.get("_mode_btn")
	if not page or not join or not mode:
		return
	var original := Callable(_menu, "_on_play")
	for child in page.get_children():
		if child is Button and child.pressed.is_connected(original):
			_play = child
			break
	if not _play:
		return
	_menu.call("_option", page, "玩法", "RTS 遭遇战", _cycle)
	_setting = page.get_child(-1)
	_menu.get("_buttons").erase(_setting)
	page.move_child(_setting, mode.get_index()+1)
	_menu.call("_make_button", join, "确认玩法", _confirm, true)
	_accept = join.get_child(-1)
	_menu.get("_buttons").erase(_accept)
	join.move_child(_accept, join.get_child_count()-2)
	_accept.hide()
	_play.pressed.disconnect(original)
	_play.pressed.connect(_on_play)
	_reset()


func _detach() -> void:
	if is_instance_valid(_play) and _play.pressed.is_connected(_on_play):
		_play.pressed.disconnect(_on_play)
		_play.pressed.connect(Callable(_menu, "_on_play"))
	for row in [_setting, _accept]:
		if is_instance_valid(row):
			row.hide()
			row.queue_free()
	_setting = null
	_accept = null
	_reset()


func _exit_tree() -> void:
	_detach()
	_disconnect()


func _cycle() -> void:
	if not _host_page():
		return
	_index = (_index+1) % (_modes.size()+1)
	_update_setting()
	_advertise()


func _host_page() -> bool:
	return is_instance_valid(_session) and _session.transport == _direct and _net.call("is_host") and not _session.host_versus


func _update_setting() -> void:
	if not is_instance_valid(_setting):
		return
	_setting.get_meta("value").text = "RTS 遭遇战" if _index == 0 else _modes[_index-1].title
	_setting.tooltip_text = "" if _index == 0 else _modes[_index-1].host.call("room_hint")


func _on_play() -> void:
	if _index == 0 or not _host_page():
		_menu.call("_on_play")
		return
	var mode: Dictionary = _modes[_index-1]
	_choose.call(mode.host, mode.index, mode.title, true)


func _process(_delta: float) -> void:
	if _modes.is_empty():
		return
	var session: Node = _net.get("session")
	if _session != session:
		_disconnect()
		_session = session
		if is_instance_valid(_session):
			_session.chat.connect(_chat)
			_session.closed.connect(_ended)
			_session.match_ended.connect(_ended)
	if not is_instance_valid(_session) or _loading:
		return
	if _playing:
		var game := get_tree().current_scene
		if not is_instance_valid(game) or game.get("_menu_backdrop") or int(_net.get("role")) == 0:
			_reset()
		elif _net.call("is_host") and (_peer == 0 or not _session.clients.has(_peer)):
			# A two-seat provider cannot transfer its authoritative simulation.
			_reset()
			if game.has_method("_quit_to_tester_menu"):
				game.call_deferred("_quit_to_tester_menu")
		return
	if not is_instance_valid(_setting):
		return
	_setting.visible = _host_page()
	if _host_page():
		var clients: Dictionary = _session.clients
		var peer := int(clients.keys()[0]) if clients.size() == 1 and clients.values()[0].stage == _waiting else 0
		if peer != _peer:
			_peer = peer
			_advertise()
		if is_instance_valid(_start) and _index != 0:
			_start.disabled = not (_approved and _peer != 0)
			_start.text = "开始对局" if _approved else ("等待队友确认玩法" if _peer else "需要一位队友")
	elif _net.call("is_client") and _session.stage == _waiting and _session.transport == _direct:
		return
	elif _approved and _net.call("is_client") and _session.stage >= _net.get_script_constant_map().Stage.BUILDING:
		_playing = true
		_accept.hide()
	elif _index or _peer or not _request.is_empty():
		_reset()


func _disconnect() -> void:
	if is_instance_valid(_session):
		_session.chat.disconnect(_chat)
		_session.closed.disconnect(_ended)
		_session.match_ended.disconnect(_ended)
	_session = null


# Share only a fixed provider key, a version and a one-use confirmation on
# the native pre-match chat signal. Network input never becomes a callable.
func _advertise() -> void:
	_approved = false
	if _peer:
		if _index:
			_request = _modes[_index-1].key + "/" + str(randi())
			_session.send_chat(REQUEST + _request)
		elif not _request.is_empty():
			_session.send_chat(REQUEST + "RTS")
	if not _index or not _peer:
		_request = ""


func _chat(from: int, _who: String, _team: int, text: String) -> void:
	if _loading or _playing or _session.transport != _direct or not is_instance_valid(_accept):
		return
	if _host_page():
		if from == _peer and _index > 0 and text == ACCEPT + _request:
			_approved = true
	elif from == HOST and _net.call("is_client") and _session.stage == _waiting and text.begins_with(REQUEST):
		_reset()
		_request = text.trim_prefix(REQUEST)
		if _request == "RTS":
			return
		_accept.show()
		_accept.disabled = true
		_accept.text = "双方玩法版本不一致"
		for i in _modes.size():
			var prefix: String = _modes[i].key + "/"
			if _request.begins_with(prefix) and _request.trim_prefix(prefix).is_valid_int():
				_index = i+1
				_accept.text = "确认玩法  /  " + _modes[i].title
				_accept.disabled = false
				break


func _confirm() -> void:
	if _index == 0 or _approved or not _net.call("is_client") or _session.stage != _waiting:
		return
	var provider: Node = _modes[_index-1].host
	if not provider.call("room_prepare", _session):
		return
	_provider = provider
	_approved = true
	_session.send_chat(ACCEPT + _request)
	_accept.text = "已确认  /  " + _modes[_index-1].title
	_accept.disabled = true


func untrack_start() -> void:
	_start = null


func track_start(button: Button) -> void:
	_start = button
	_start.disabled = true


func configure_match_map(cfg: RefCounted, _teams: int) -> bool:
	if _map.is_empty() or not _maps.accepts(_map.id, _map.size, _map.code):
		return false
	load("res://scripts/ui/map_pick.gd").call("configure", cfg, _map.id, _map.size, _map.code)
	return true


func launch(provider: Node, option: int, map: int) -> void:
	if _loading or _playing or not _host_page() or not _approved or _index == 0:
		return
	var mode: Dictionary = _modes[_index-1]
	var clients: Dictionary = _session.clients
	if mode.host != provider or mode.index != option or clients.size() != 1 or clients.get(_peer, {}).get("stage") != _waiting:
		return
	_maps.read(provider, option)
	if not _maps.accepts(map, int(_menu.get("map_size")), str(_menu.get("gen_code"))):
		return
	if not provider.call("room_prepare", _session):
		_start.text = "玩法初始化失败"
		return
	_map = {"id":map, "size":int(_menu.get("map_size")), "code":str(_menu.get("gen_code"))}
	_provider = provider
	_loading = true
	_start.disabled = true
	# Preserve the host's original session. Give the two allies independent
	# forces and wait for the provider to finish building before offering it.
	for key in ["my_team", "my_force", "watching", "host_versus", "human_sides", "side_forces", "ai_forces"]:
		_old[key] = _session.get(key)
	_session.my_team = 0
	_session.my_force = 0
	_session.watching = false
	_session.host_versus = true
	_session.human_sides = [true,true]
	_session.side_forces = [2,1]
	_session.ai_forces = [0,0]
	_session.get("_peer").refuse_new_connections = true
	clients[_peer].team = 0
	clients[_peer].force = 1
	clients[_peer].seat = ""
	clients[_peer].stage = _net.get_script_constant_map().Stage.CONNECTING
	var ok: bool = await provider.call("launch_room", self, {HOST:0,_peer:1})
	_loading = false
	if not ok or not is_instance_valid(_session) or not clients.has(_peer):
		_reset()
		return
	_playing = true
	clients[_peer].stage = _waiting
	_session.offer_match()


func _ended(_why: String) -> void:
	_reset()


func _reset() -> void:
	if is_instance_valid(_provider):
		_provider.call("room_close")
	_provider = null
	if is_instance_valid(_session) and not _old.is_empty() and _net.call("is_host"):
		for key in _old:
			_session.set(key, _old[key])
		if is_instance_valid(_session.get("_peer")):
			_session.get("_peer").refuse_new_connections = false
		if _session.clients.has(_peer) and _session.clients[_peer].stage == _net.get_script_constant_map().Stage.CONNECTING:
			_session.clients[_peer].stage = _waiting
	_old.clear()
	_map.clear()
	_index = 0
	_peer = 0
	_approved = false
	_playing = false
	_request = ""
	if is_instance_valid(_accept):
		_accept.hide()
	_update_setting()
