extends Node

## Extends the installed F10 room without replacing its lobby scripts or native unit replication.
const HOST := 1
const MAX_PLAYERS := 4
const WATCH := -2
const STATE_PACKET := 126
const MODE_TICKETS := 17400
const WIRE := 12
const MAX_STATE_BYTES := 24576
const ROOM_PREFIX := "DEFI_ZS12:"
const ANNOUNCE_MS := 1800
const ROOM_MODES := &"defilade_lan_modes"
const ROOM_MODE := &"defilade_zombie_survival"

var remote_view: Dictionary = {}
var _survival: Node
var _net: Script
var _lan: Node
var _mode_service: Node
var _session: Node
var _selection := 0
var _dedicated_owner := 0
var _next_update := 0.0
var _next_announcement := 0
var _next_hello := 0
var _confirmed := {}
var _remote_selection := 0
var _had_reply := false
var _seats := {}
var _orphaned: Array[int] = []
var _starting := false
var _state_sequence := 0
var _remote_sequence := 0
var _remote_seed := -1
var _rts_mode := -1
var _connecting := -1
var _waiting := -1
var _live := -1
var _chat := -1


func attach(survival: Node, net: Script) -> void:
	_survival = survival
	_net = net
	var constants := net.get_script_constant_map()
	_connecting = int(constants.Stage.CONNECTING)
	_waiting = int(constants.Stage.WAITING)
	_live = int(constants.Stage.LIVE)
	_chat = int(constants.Msg.CHAT)
	var config: Script = load("res://scripts/core/match_config.gd")
	_rts_mode = int(config.get_script_constant_map().Mode.RTS)


func _exit_tree() -> void:
	if is_instance_valid(_mode_service):
		_mode_service.call("unregister", ROOM_MODE, self)


func is_survival_config(config: Object) -> bool:
	return config != null and int(config.get("mode")) == _rts_mode and int(config.get("rts_tickets")) == MODE_TICKETS


func has_remote_view(game: Node) -> bool:
	if not _net.call("is_client") or remote_view.is_empty() or game.get("_menu_backdrop"):
		return false
	var config: Object = game.get("cfg")
	return (is_instance_valid(game.get("supply")) and is_survival_config(config)
		and int(config.get("map_seed")) == _remote_seed)


func ready_to_play() -> bool:
	if not is_instance_valid(_session) or _seats.is_empty():
		return false
	var clients: Dictionary = _session.get("clients")
	for id in _seats:
		if id == HOST or not clients.has(id):
			continue
		var row: Dictionary = clients[id]
		if int(row.get("stage", -1)) != _live or row.has("catchup_t"):
			return false
	return true


func _process(delta: float) -> void:
	_next_update -= delta
	if _next_update > 0.0:
		return
	_next_update = 0.4
	if not is_instance_valid(_mode_service) and Engine.has_meta(ROOM_MODES):
		_mode_service = Engine.get_meta(ROOM_MODES) as Node
		_mode_service.call("register", ROOM_MODE, self)
	if not is_instance_valid(_lan):
		_lan = get_tree().root.find_child("Mod*_defilade_lan", false, false)
	if not is_instance_valid(_lan):
		return
	var current: Node = _lan.get("_session")
	if current != _session:
		_detach()
		if is_instance_valid(current):
			_bind(current)
	if not is_instance_valid(_session) or not _owns_packet():
		return
	var now := Time.get_ticks_msec()
	if _net.call("is_host"):
		if _selection > 0 and now >= _next_announcement:
			_announce(true)
		if is_instance_valid(_survival.get("_run")) and not _seats.is_empty():
			_send_snapshot(_survival.get("_run"))
	elif _remote_selection > 0 and not _had_reply and now >= _next_hello and int(_session.get("stage")) == _waiting:
		_next_hello = now + ANNOUNCE_MS
		_send_chat("hello", HOST, false)


func room_option() -> int:
	return _selection if _net.call("is_host") else _remote_selection


func choose_local(option: int) -> void:
	if is_instance_valid(_lan):
		var current: Node = _lan.get("_session")
		if current != _session and is_instance_valid(current):
			_detach()
			_bind(current)
	if is_instance_valid(_session) and _net.call("is_host") and _dedicated_owner == 0 and not _starting:
		_set_goal(option)


func room_problem() -> String:
	if not is_instance_valid(_session) or not _owns_packet():
		return "合作通讯尚未就绪。"
	return _start_issue()


func start_local() -> void:
	await _start_host()


func _set_goal(index: int) -> void:
	if index not in [0, 1] or _selection == index:
		return
	_selection = index
	_lan.get("_lobby").call("reset_ready")
	_announce(false)


func set_dedicated_option(lobby: Node, owner: int, index: int) -> bool:
	if index < 0 or index > 1 or _starting or not _is_dedicated_room(lobby, owner):
		return false
	_set_goal(index)
	return true


func dedicated_lobby_status(lobby: Node, owner: int) -> Dictionary:
	if not _is_dedicated_room(lobby, owner):
		return {}
	return {"option": _selection, "problem": _start_issue() if _selection > 0 else ""}


func _is_dedicated_room(lobby: Node, owner: int) -> bool:
	if not is_instance_valid(lobby) or not _net.call("is_host") or owner <= HOST:
		return false
	var current: Node = lobby.get("_session")
	if not is_instance_valid(current) or not current.get("clients").has(owner):
		return false
	_lan = lobby
	if current != _session:
		_detach()
		_bind(current)
	_dedicated_owner = owner
	return true


func _bind(current: Node) -> void:
	_session = current
	var handlers: Dictionary = current.get("handlers")
	if not handlers.has(STATE_PACKET):
		handlers[STATE_PACKET] = _receive_state
	current.connect("chat", _receive_chat)
	current.connect("match_ended", _end_match)
	current.connect("client_left", _client_left)


func _owns_packet() -> bool:
	return _session.get("handlers").get(STATE_PACKET, Callable()) == _receive_state


func _detach() -> void:
	if is_instance_valid(_session):
		if _owns_packet():
			_session.get("handlers").erase(STATE_PACKET)
		_session.disconnect("chat", _receive_chat)
		_session.disconnect("match_ended", _end_match)
		_session.disconnect("client_left", _client_left)
	_session = null
	_confirmed.clear()
	_selection = 0
	_dedicated_owner = 0
	_remote_selection = 0
	_survival.forget_lobby_settings()
	_had_reply = false
	_next_announcement = 0
	_next_hello = 0
	_end_match("")


func _end_match(_reason: String) -> void:
	var had_coop := not _seats.is_empty() or not remote_view.is_empty()
	_seats.clear()
	_orphaned.clear()
	_starting = false
	_state_sequence = 0
	_remote_sequence = 0
	_remote_seed = -1
	remote_view = {}
	if had_coop:
		_survival._clear_match()


func _client_left(id: int, _name: String, _live_match: bool) -> void:
	_confirmed.erase(id)
	if not _seats.has(id):
		return
	var force: int = _seats[id]
	_seats.erase(id)
	var remaining_owner_force := int(_seats.get(_dedicated_owner, 0))
	if is_instance_valid(_survival.get("_run")):
		_survival.get("_run").take_over_force(force, remaining_owner_force)
	elif _starting:
		_orphaned.append(force)


func _send_chat(text: String, to: int, from_host: bool) -> void:
	var packet: StreamPeerBuffer = _net.call("packet", _chat)
	if from_host:
		packet.put_u32(HOST)
		packet.put_u8(0)
		packet.put_utf8_string("僵尸求生")
	packet.put_utf8_string(ROOM_PREFIX + text)
	_session.call("send", packet, to)


func _announce(only_unconfirmed: bool) -> void:
	_next_announcement = Time.get_ticks_msec() + ANNOUNCE_MS
	var clients: Dictionary = _session.get("clients")
	for id in clients:
		if (not only_unconfirmed or not _confirmed.has(id)) and int(clients[id].get("stage", -1)) == _waiting:
			_send_chat(str(_selection), id, true)


func _receive_chat(from: int, _who: String, _team: int, text: String) -> void:
	if not text.begins_with(ROOM_PREFIX) or not _owns_packet():
		return
	var data := text.trim_prefix(ROOM_PREFIX)
	if _net.call("is_host"):
		var clients: Dictionary = _session.get("clients")
		if _selection > 0 and data == "hello" and int(clients.get(from, {}).get("stage", -1)) == _waiting:
			_confirmed[from] = true
			_send_chat("ok", from, true)
	elif from == HOST:
		if data == "ok":
			_had_reply = true
		elif data in ["0", "1"]:
			_remote_selection = int(data)
			if _remote_selection > 0:
				_survival.remember_lobby_settings()
			else:
				_survival.forget_lobby_settings()


func _start_issue() -> String:
	var clients: Dictionary = _session.get("clients")
	var lobby: RefCounted = _lan.get("_lobby")
	var players: Dictionary = lobby.get("players")
	var total := clients.size() + int(_dedicated_owner == 0)
	if total < 2 or total > MAX_PLAYERS:
		return "合作房间需要 2–4 名玩家。"
	if players.size() != clients.size() + 1:
		return "等待玩家完成大厅同步。"
	for id in clients:
		if not _confirmed.has(id):
			return "等待队友加载同版本的僵尸求生模组。"
		if int(clients[id].stage) != _waiting:
			return "等待队友回到大厅。"
	for id in players:
		if id == HOST and _dedicated_owner != 0:
			continue
		if int(players[id].seat) == WATCH:
			return "合作局所有玩家均需入座参战。"
		if int(players[id].seat) < 0 or not lobby.call("is_ready", id):
			return "等待所有玩家入座并准备。"
	return ""


func lobby_match_options() -> Dictionary:
	return _survival.call("match_options")


func start_dedicated_match(lobby: Node, owner: int, option: int, options := {}) -> bool:
	if not _is_dedicated_room(lobby, owner) or _selection != option:
		return false
	_survival.call("set_match_options", options)
	return await _start_host()


func _start_host() -> bool:
	if _starting or _selection <= 0 or not is_instance_valid(_session) or not _net.call("is_host"):
		return false
	if not _start_issue().is_empty():
		return false
	var clients: Dictionary = _session.get("clients")
	var lobby: RefCounted = _lan.get("_lobby")
	var players: Dictionary = lobby.get("players")
	var guests := clients.keys()
	guests.sort_custom(func(a, b): return int(players[a].seat) < int(players[b].seat))
	var dedicated := _dedicated_owner != 0
	if dedicated:
		guests.erase(_dedicated_owner)
		guests.push_front(_dedicated_owner)
	_seats = {} if dedicated else {HOST: 0}
	var total := guests.size() + int(not dedicated)
	_session.set("my_team", -1 if dedicated else 0)
	_session.set("my_force", 0)
	_session.set("watching", dedicated)
	_session.set("host_versus", true)
	_session.set("human_sides", [true, true])
	_session.set("side_forces", [total, 1])
	_session.set("ai_forces", [0, 0])
	_session.set("seat_place", {})
	for index in guests.size():
		var id: int = guests[index]
		var force := index + int(not dedicated)
		_seats[id] = force
		clients[id].team = 0
		clients[id].force = force
		clients[id].seat = ""
		clients[id].name = lobby.call("display_name", id)
	var peer: MultiplayerPeer = _session.get("_peer")
	peer.refuse_new_connections = true
	_starting = true
	_lan.set("_starting", true)
	lobby.call("begin_start")
	_lan.get("_panel").hide()
	# Publish the offer after the survival units have been deployed.
	for id in guests:
		clients[id].stage = _connecting
	var started: bool = await _survival.start_coop_match(total, _lan)
	_starting = false
	_lan.set("_starting", false)
	if not started and is_instance_valid(_session):
		_session.call("stop", "僵尸求生合作局未能载入。")
	elif started:
		for force in _orphaned:
			_survival.get("_run").take_over_force(force)
		_orphaned.clear()
		if is_instance_valid(_session):
			for id in guests:
				if clients.has(id):
					clients[id].stage = _waiting
			_session.call("offer_match")
	return started


func _send_snapshot(run: Node) -> void:
	var state: Dictionary = run.snapshot(true)
	if not ready_to_play():
		state.status = "等待队友完成加载。"
	var packet := StreamPeerBuffer.new()
	packet.put_u8(STATE_PACKET)
	packet.put_u8(WIRE)
	packet.put_u32(int(state.seed))
	_state_sequence += 1
	packet.put_u32(_state_sequence)
	# Only the host advances waves and credits resources.
	var raw := var_to_bytes(state)
	packet.put_u32(raw.size())
	packet.put_data(raw.compress(FileAccess.COMPRESSION_ZSTD))
	if packet.get_size() <= MAX_STATE_BYTES:
		_session.call("send", packet)


func _receive_state(from: int, packet: StreamPeerBuffer) -> void:
	if _net.call("is_host"):
		return
	var size := packet.get_available_bytes()
	if from != HOST or not _net.call("is_client") or size < 13 or size > MAX_STATE_BYTES or packet.get_u8() != WIRE:
		return
	var seed := packet.get_u32()
	var sequence := packet.get_u32()
	var game := get_tree().current_scene
	if not is_instance_valid(game) or not game.has_method("net_build_match"):
		return
	var config: Object = game.get("cfg")
	if not is_survival_config(config) or int(config.get("map_seed")) != seed or seed == _remote_seed and sequence <= _remote_sequence:
		return
	var length := packet.get_u32()
	if length < 1 or length > 524288:
		return
	var data: PackedByteArray = packet.get_data(packet.get_available_bytes())[1]
	var raw := data.decompress(length, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != length:
		return
	var state: Variant = bytes_to_var(raw)
	if state is Dictionary and int(state.get("seed", -1)) == seed:
		_remote_seed = seed
		_remote_sequence = sequence
		remote_view = state
