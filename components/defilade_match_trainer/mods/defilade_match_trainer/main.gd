extends CanvasLayer
const API := &"defilade_match_trainer_v1"
var _api := preload("registry.gd").new()
var _seats := preload("seats.gd").new()
var _scroll := ScrollContainer.new()
var _content := VBoxContainer.new()
var _lobby_inline := false
var _list: VBoxContainer
var _rows := {}
var _top_row: Script
var _menu_button: Button
var _consent: Button
var _mine := false
var _approved := {}
var _peers_live := []
var _room_session: Node
var _training_cfg: RefCounted
var _title: Label
var _split: Script
var _multi: Script
var _net: Script
var _replay: Script
var _child: bool
var _entry: Button
var _panel: PanelContainer
var _status: Label
var _buttons := {}
var _channel := ""
var _seq := 0
var _next := 0
var _ack := 0
var _pending := 0
var _match_id := 0


func _ready() -> void:
	set_process(false)
	if not preload("compatibility.gd").supports_current_game():
		return
	_split = load("res://scripts/core/solo_split.gd")
	_multi = load("res://scripts/core/mp_split.gd")
	_net = load("res://scripts/core/net.gd")
	_replay = load("res://scripts/core/replay_play.gd")
	_child = bool(_split.get("is_child"))
	if _multi.get("child"):
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 110
	var native := preload("native.gd").new()
	add_child(native)
	_api.register("native", native, "default")
	Engine.set_meta(API, _api)
	if not _child:
		_build_ui()
	set_process(true)


func _build_ui() -> void:
	var style: Script = load("res://scripts/ui/menu_style.gd")
	_entry = Button.new()
	_top_row = load("res://scripts/ui/top_row.gd")
	_entry.name = "SoloTrainer"
	add_child(_entry)
	_entry.tooltip_text = "修改器"
	_entry.hide()
	_panel = PanelContainer.new()
	_panel.name = "SoloTrainerPanel"
	style.call("pane_panel", _panel, 14.0)
	var surface := _panel.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	if surface:
		surface.bg_color.a = 0.94
		_panel.add_theme_stylebox_override("panel", surface)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_panel.add_child(box)
	_title = style.call("heading", "修改器  /  当前对局")
	box.add_child(_title)
	_consent = style.call("item", "同意本局使用", 260.0, true)
	_consent.pressed.connect(_toggle_consent)
	_consent.hide()
	box.add_child(_consent)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size.x = 278
	box.add_child(_scroll)
	_scroll.add_child(_content)
	_content.add_child(_seats)
	_content.resized.connect(_fit_content)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	_content.add_child(_list)
	_status = style.call("hint", "更改仅在本局生效")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 246
	_content.add_child(_status)
	var close: Button = style.call("item", "关闭", 260.0, true)
	close.pressed.connect(_panel.hide)
	box.add_child(close)
	_panel.hide()
	_panel.resized.connect(_place_panel)
	get_viewport().size_changed.connect(_place_panel)
	get_viewport().size_changed.connect(_fit_content)


func _join_toolbar(game: Node) -> bool:
	var source := game.get_node_or_null("PauseMenu/MenuButton") as Button
	if not is_instance_valid(source):
		return false
	if source != _menu_button:
		_menu_button = source
		_entry.queue_free()
		# Match the game's menu chip without copying its signals, shortcuts or scripts.
		_entry = source.duplicate(0) as Button
		_entry.name = "MatchTrainer"
		_entry.text = "修改器"
		_entry.tooltip_text = _title.text
		_entry.shortcut = null
		_entry.disabled = false
		_entry.hide()
		add_child(_entry)
		_entry.pressed.connect(func(): _panel.visible = not _panel.visible)
		_entry.item_rect_changed.connect(_place_panel)
		_top_row.call("join", _entry, int(_top_row.get_script_constant_map().PAUSE) + 1)
	if _entry.size != source.size:
		_entry.size = source.size
	return source.is_visible_in_tree() or get_tree().paused


func _fit_content() -> void:
	var room := get_viewport().get_visible_rect().size.y - _entry.get_global_rect().end.y - 170.0
	_scroll.custom_minimum_size.y = minf(_content.get_combined_minimum_size().y, maxf(100.0, room))
	_panel.reset_size()


func _place_panel() -> void:
	var rect := _entry.get_global_rect()
	var edge := get_viewport().get_visible_rect().end
	var gap := float(_top_row.get_script_constant_map().GAP)
	_panel.position = Vector2(minf(rect.position.x, edge.x - _panel.size.x - gap), rect.end.y + gap).max(Vector2.ZERO)


# Only the simulation owner executes actions. The native session carries
# consent, not network commands. A changed roster requires new consent.
func _peers(g: Node) -> Array:
	if _child or _split.call("joined") or not _in_match(g):
		return []
	var session: Node = _net.get("session")
	if not is_instance_valid(session) or session.watching:
		return []
	var live: int = _net.get_script_constant_map().Stage.LIVE
	if _net.call("is_host"):
		for client in session.clients.values():
			if client.stage != live or client.has("catchup_t"):
				return []
		var ids: Array = session.clients.keys()
		ids.sort()
		return ids
	return [1] if _net.call("is_client") and session.stage == live else []


func _listen(g: Node) -> void:
	var peers := _peers(g)
	var session: Node = null if peers.is_empty() else _net.get("session")
	var cfg: RefCounted = g.get("cfg") if session else null
	if _room_session == session and _peers_live == peers and _training_cfg == cfg:
		return
	if is_instance_valid(_room_session):
		_room_session.chat.disconnect(_consent_line)
	_room_session = session
	_training_cfg = cfg
	_peers_live = peers
	_mine = false
	_approved.clear()
	if session:
		session.chat.connect(_consent_line)
	_panel.hide()
	_refresh_consent()


func _word(yes: bool) -> String:
	return ("同意" if yes else "撤回") + "本局修改器 " + preload("compatibility.gd").MOD_VERSION + " / " + str(_training_cfg.map_seed)


func _toggle_consent() -> void:
	var g := get_tree().current_scene
	if not is_instance_valid(_room_session) or _peers(g) != _peers_live or g.get("cfg") != _training_cfg:
		return
	_mine = not _mine
	_room_session.send_chat(_word(_mine))
	_refresh_consent()


func _consent_line(from: int, _who: String, _team: int, text: String) -> void:
	if not _peers_live.has(from) or not _training_cfg or text not in [_word(true), _word(false)]:
		return
	if text == _word(true):
		_approved[from] = true
	else:
		_approved.erase(from)
	_refresh_consent()


func _refresh_consent() -> void:
	_consent.text = "撤回本局同意" if _mine else "同意本局使用"
	if not _mine:
		_status.text = "全员同意后由房主操作，可随时撤回。"
	elif not _net.call("is_host"):
		_status.text = "已同意，由房主统一操作。"
	elif _approved.size() == _peers_live.size():
		_status.text = "全员已同意，请选择目标席位。"
	else:
		_status.text = "等待其他玩家同意（%d/%d）" % [_approved.size()+1, _peers_live.size()+1]


func _training(g: Node) -> bool:
	return _mine and _net.call("is_host") and is_instance_valid(_room_session) and _room_session == _net.get("session") \
		and _training_cfg == g.get("cfg") and _approved.size() == _peers_live.size() and _peers(g) == _peers_live


func _in_match(g: Node) -> bool:
	if not is_instance_valid(g) or not g.has_method("net_build_match") or g.get("_menu_backdrop") or g.get("match_over"):
		return false
	var cfg: Object = g.get("cfg")
	return cfg != null and not cfg.spectator and not cfg.backdrop and not _multi.get("child") and not _replay.get("active")


func _allowed(g: Node) -> bool:
	if not _in_match(g):
		return false
	var split: Node = _split.get("i")
	if _child:
		return is_instance_valid(split) and _net.call("is_host") and int(split.get("_window_pid")) > 0 and not split.get("_ended")
	var cmd: Node = g.get("command")
	if is_instance_valid(cmd) and (cmd.get("spectating") or cmd.get("out_watching")):
		return false
	if _split.call("joined") or int(_net.get("role")) == 0:
		return true
	return is_instance_valid(_room_session) and _training_cfg == g.get("cfg") and _peers_live == _peers(g)


func _sync_buttons(rows: Dictionary) -> void:
	if _rows == rows:
		return
	_rows = rows
	for button in _buttons.values():
		_list.remove_child(button)
		button.queue_free()
	_buttons.clear()
	var style: Script = load("res://scripts/ui/menu_style.gd")
	for id: String in rows:
		var button: Button = style.call("item", rows[id].text, 260.0, true)
		button.pressed.connect(_request.bind(id))
		_buttons[id] = button
		_list.add_child(button)
	_panel.reset_size()


# Keep the Steam lobby owner authoritative, using the game's in-process
# hosting path only while starting a lobby. Leave solo simulation untouched.
func _lobby_hosting(game: Node) -> void:
	var menu: Node = game.get("tester_menu") if is_instance_valid(game) else null
	var page: Node = menu.get("_lobby_page") if is_instance_valid(menu) else null
	var lobby: Object = page.get("lobby") if is_instance_valid(page) else null
	var hosting: bool = is_instance_valid(lobby) and lobby.in_lobby() and lobby.i_am_owner()
	if hosting and not _lobby_inline and _multi.get("on"):
		_multi.set("on", false)
		_lobby_inline = true
	elif not hosting and _lobby_inline:
		_multi.set("on", true)
		_lobby_inline = false


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if now < _next:
		return
	_next = now + 150
	var game := get_tree().current_scene
	if not _child:
		_lobby_hosting(game)
		_listen(game)
	if not _allowed(game):
		if not _child:
			if not _in_match(game):
				_cleanup()
				_channel = ""
				_match_id = 0
				_pending = 0
			_entry.hide()
			_panel.hide()
		return
	var channel := ""
	if _child or _split.call("joined"):
		var nonce := str(_split.get("i").get("nonce"))
		if nonce.is_empty():
			return
		channel = "user://defilade_solo_" + nonce.sha256_text().left(24)
	var identity: int = game.get("cfg").get_instance_id()
	var reset := _match_id != identity or _channel != channel
	if reset:
		_cleanup()
		_channel = channel
		_match_id = identity
		_ack = 0
		_pending = 0
		if not _child:
			_panel.hide()
			_status.text = "更改仅在本局生效"
			if _room_session:
				_refresh_consent()
	if _child:
		if not FileAccess.file_exists(_channel + ".request"):
			return
		var request := _read(".request")
		var serial := int(request.get("seq", 0))
		if serial > _ack:
			_ack = serial
			var ids: Variant = request.get("targets", [])
			var result := _apply(game, str(request.get("action", "")), ids) if ids is Array else "无效席位"
			DirAccess.remove_absolute(ProjectSettings.globalize_path(_channel + ".request"))
			_write(".reply", {"seq": serial, "status": result})
		return
	_sync_buttons(_api.actions(game))
	var human := _human_seats(game)
	_seats.refresh(_options(game, _rows), human[0], human, reset)
	var cmd: Node = game.get("command")
	var help: Node = cmd.get("_help_panel") if is_instance_valid(cmd) else null
	var hud: Node = game.get("hud")
	var help_open: bool = is_instance_valid(help) and help.call("is_open")
	var paused := get_tree().paused
	var show_entry: bool = not _buttons.is_empty() and _join_toolbar(game) and not help_open \
		and (paused or (not game.get("_noinput") and (not is_instance_valid(hud) or not hud.get("panels_tucked"))))
	if _entry.visible != show_entry:
		_entry.visible = show_entry
		_top_row.call("ask")
	if not _entry.visible:
		_panel.hide()
	_consent.visible = is_instance_valid(_room_session)
	_title.text = "修改器  /  联机对局" if _consent.visible else "修改器  /  当前对局"
	_entry.tooltip_text = _title.text
	_list.visible = not _consent.visible or _training(game)
	_seats.visible = _list.visible and _seats._options.size() > 1
	_fit_content()
	if _pending > 0:
		var reply := _read(".reply")
		if int(reply.get("seq", -1)) == _seq:
			_status.text = str(reply.get("status", ""))
			_pending = 0
			DirAccess.remove_absolute(ProjectSettings.globalize_path(_channel + ".reply"))
		elif now > _pending:
			_cleanup()
			_status.text = "未收到本局模拟进程的确认"
			_pending = 0
	for button: Button in _buttons.values():
		button.disabled = _pending > 0 or _seats.selected().is_empty()


func _request(key: String) -> void:
	var g := get_tree().current_scene
	if not _allowed(g) or _pending > 0 or not _buttons.has(key) or _match_id != g.get("cfg").get_instance_id():
		return
	if not _split.call("joined"):
		_status.text = _apply(g, key, _seats.selected())
		return
	_seq += 1
	_status.text = "正在应用…"
	_pending = Time.get_ticks_msec() + 4000
	_write(".request", {"action": key, "seq": _seq, "targets": _seats.selected()})


func _seat_id(team: int, seat: int) -> String:
	return "%d.%d" % [team, seat]


func _options(game: Node, rows: Dictionary) -> Dictionary:
	var options := {}
	var cfg: Object = game.get("cfg")
	var seats: Array = []
	for row in rows.values():
		if row.node.has_method("trainer_seats"):
			var offered: Variant = row.node.call("trainer_seats", game)
			if offered is Array:
				seats = offered
				break
	if seats.is_empty():
		var supply: Node = game.get("supply")
		for team in cfg.teams:
			var count := maxi(1, int(cfg.side_seats))
			if is_instance_valid(supply) and supply.has_method("forces_of"):
				count = maxi(1, int(supply.forces_of(team)))
			for seat in count:
				seats.append(Vector2i(team, seat))
	for pair in seats:
		if not pair is Vector2i or pair.x < 0 or pair.x >= cfg.teams or pair.y < 0:
			continue
		var side: String = ["西", "东", "南"][pair.x] if pair.x < 3 else str(pair.x + 1) + "队"
		options[_seat_id(pair.x, pair.y)] = side + " " + str(pair.y + 1)
	return options


func _human_seats(game: Node) -> Array:
	var ids := [_seat_id(game.get("player_team"), game.get("player_force"))]
	if is_instance_valid(_room_session) and _net.call("is_host"):
		var driver := game.get_node_or_null("NetGame")
		if driver:
			for peer in _peers_live:
				ids.append(_seat_id(driver.call("team_of_peer", peer), driver.call("force_of_peer", peer)))
	return ids


func _apply(g: Node, key: String, selection: Array) -> String:
	if not _allowed(g):
		return "当前对局不支持修改"
	var online := not _child and int(_net.get("role")) != 0
	if online and not _training(g):
		return "需要全员同意并由房主操作"
	var rows := _api.actions(g)
	var row: Dictionary = rows.get(key, {})
	if row.is_empty():
		return "本局无此规则"
	var options := _options(g, rows)
	if selection.is_empty():
		return "请至少选择一个席位"
	var unique := {}
	for id in selection:
		if not id is String or not options.has(id):
			return "席位已变化，请重新选择"
		var target := Vector2i(int(id.get_slice(".", 0)), int(id.get_slice(".", 1)))
		var shared: bool = row.scope == "team" or (row.scope == "seat" and row.node.has_method("trainer_shared") and row.node.call("trainer_shared", g, row.key, target.x))
		var token := Vector2i(target.x, -1 if shared else target.y)
		if row.scope == "match":
			token = Vector2i(-1, -1)
		unique[token] = target
	var results := PackedStringArray()
	for target: Vector2i in unique.values():
		var response := str(row.node.call("trainer_apply", g, row.key, target.x, target.y))
		if unique.size() > 1:
			response = str(options[_seat_id(target.x, target.y)]) + "  " + response
		results.append(response)
	return "\n".join(results)



# A per-match mailbox between the local window and its own solo simulator.
# Read data only, never a callable, path or amount from the file.
func _read(suffix: String) -> Dictionary:
	var file := FileAccess.open(_channel + suffix, FileAccess.READ)
	if file == null or file.get_length() > 4096:
		return {}
	var parsed := JSON.new()
	if parsed.parse(file.get_as_text()) == OK and parsed.data is Dictionary:
		return parsed.data
	return {}


func _write(suffix: String, data: Dictionary) -> void:
	var file := FileAccess.open(_channel + suffix, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data))
		file.close()


func _cleanup() -> void:
	if _channel != "" and not _child:
		for suffix in [".request", ".reply"]:
			if FileAccess.file_exists(_channel + suffix):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(_channel + suffix))


func _exit_tree() -> void:
	if _lobby_inline:
		_multi.set("on", true)
	if Engine.has_meta(API) and Engine.get_meta(API) == _api:
		Engine.remove_meta(API)
	_cleanup()
