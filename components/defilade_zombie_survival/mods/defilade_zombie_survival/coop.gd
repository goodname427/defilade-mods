extends Node

const HOST := 1
const MAX_PLAYERS := 4
const STATE_PACKET := 126
const MODE_TICKETS := 17400
const WIRE := 13
const MAX_STATE_BYTES := 24576
var remote_view := {}
var _survival: Node
var _net: Script
var _session: Node
var _seats := {}
var _state_sequence := 0
var _remote_sequence := 0
var _remote_seed := -1
var _rts_mode := -1
var _live := -1
var _next_update := 0.0


func attach(survival: Node, net: Script) -> void:
	_survival = survival
	_net = net
	_live = int(net.get_script_constant_map().Stage.LIVE)
	_rts_mode = int(load("res://scripts/core/match_config.gd").get_script_constant_map().Mode.RTS)


func open(session: Node) -> bool:
	if session.handlers.has(STATE_PACKET):
		return false
	_session = session
	_session.handlers[STATE_PACKET] = _receive_state
	_survival.remember_lobby_settings()
	return true


func begin(seats: Dictionary) -> void:
	_seats = seats.duplicate()


func close_room() -> void:
	if is_instance_valid(_session) and _session.handlers.get(STATE_PACKET) == _receive_state:
		_session.handlers.erase(STATE_PACKET)
	_session = null
	_seats.clear()
	_remote_seed = -1
	_state_sequence = 0
	_remote_sequence = 0
	remote_view = {}
	_survival._clear_match()
	_survival.forget_lobby_settings()


func _process(delta: float) -> void:
	if not is_instance_valid(_session) or _seats.is_empty() or not is_instance_valid(_survival.get("_run")):
		return
	_next_update -= delta
	if _next_update <= 0.0:
		_next_update = 0.35
		_send_snapshot(_survival.get("_run"))


func is_survival_config(config: Object) -> bool:
	return config != null and int(config.get("mode")) == _rts_mode and (config.has_meta(&"defilade_zombie_survival") or int(config.get("rts_tickets")) == MODE_TICKETS)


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
		if id == HOST:
			continue
		if not clients.has(id):
			return false
		var row: Dictionary = clients[id]
		if int(row.get("stage", -1)) != _live or row.has("catchup_t"):
			return false
	return true


func _send_snapshot(run: Node) -> void:
	var state: Dictionary = run.snapshot(true)
	if not state.finished and not ready_to_play():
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
