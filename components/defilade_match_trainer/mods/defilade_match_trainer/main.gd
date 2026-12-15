extends CanvasLayer
## Solo simulation and opt-in modifiers for two players in a native private match.
var _top_row: Script
var _menu_button: Button
const ACTIONS := {"small": "补给 +250", "large": "补给 +1000", "men": "人力补至上限", "tickets": "己方票数 +50"}
var _consent: Button
var _mine := false
var _theirs := false
var _guest := 0
var _room_session: Node
var _training_cfg: RefCounted
var _title: Label
var _split: Script
var _multi: Script
var _net: Script
var _replay: Script
var _rts: int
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
	_rts = load("res://scripts/core/match_config.gd").get_script_constant_map().Mode.RTS
	_child = bool(_split.get("is_child"))
	if _multi.get("child"):
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 62
	if not _child:
		_build_ui()
	set_process(true)


func _build_ui() -> void:
	var style: Script = load("res://scripts/ui/menu_style.gd")
	_entry = Button.new()
	_top_row = load("res://scripts/ui/top_row.gd")
	_entry.name = "SoloTrainer"
	add_child(_entry)
	_entry.tooltip_text = "单人遭遇战 · 当前玩家席位"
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
	_title = style.call("heading", "单人训练  /  当前席位")
	box.add_child(_title)
	_consent = style.call("item", "同意本局双方使用", 260.0, true)
	_consent.pressed.connect(_toggle_consent)
	_consent.hide()
	box.add_child(_consent)
	for key: String in ACTIONS:
		var button: Button = style.call("item", ACTIONS[key], 260.0, true)
		button.pressed.connect(_request.bind(key))
		_buttons[key] = button
		box.add_child(button)
	_status = style.call("hint", "更改仅在本局生效")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 246
	box.add_child(_status)
	var close: Button = style.call("item", "关闭", 260.0, true)
	close.pressed.connect(_panel.hide)
	box.add_child(close)
	_panel.hide()
	_panel.resized.connect(_place_panel)
	get_viewport().size_changed.connect(_place_panel)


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
	return source.is_visible_in_tree()


func _place_panel() -> void:
	var rect := _entry.get_global_rect()
	var edge := get_viewport().get_visible_rect().end
	var gap := float(_top_row.get_script_constant_map().GAP)
	_panel.position = Vector2(minf(rect.position.x, edge.x - _panel.size.x - gap), rect.end.y + gap).max(Vector2.ZERO)


# No separate game mode. Consent applies to the current two-person direct
# game only. Steam matches, replays and spectators never enter this path.
func _direct_match(g: Node) -> bool:
	if _child or _split.call("joined") or _multi.get("child") or _replay.get("active"):
		return false
	if not is_instance_valid(g) or not g.has_method("net_build_match") or g.get("_menu_backdrop") or g.get("match_over"):
		return false
	var cfg: Object = g.get("cfg")
	if not cfg or cfg.mode != _rts or cfg.spectator or cfg.infantry or cfg.auto_battle or cfg.backdrop or cfg.has_meta(&"defilade_zombie_survival") or not is_instance_valid(g.get("supply")):
		return false
	var session: Node = _net.get("session")
	if not is_instance_valid(session) or session.watching or session.transport != _net.get_script_constant_map().Transport.ENET:
		return false
	var live: int = _net.get_script_constant_map().Stage.LIVE
	if _net.call("is_host"):
		return session.clients.size() == 1 and session.clients.values()[0].stage == live
	return _net.call("is_client") and session.stage == live


func _listen(g: Node) -> void:
	var next_session: Node = _net.get("session") if _direct_match(g) else null
	var peer := 0
	if next_session:
		peer = int(next_session.clients.keys()[0]) if _net.call("is_host") else 1
	if _room_session == next_session and _guest == peer and (_guest == 0 or g.get("cfg") == _training_cfg):
		return
	if is_instance_valid(_room_session):
		_room_session.chat.disconnect(_consent_line)
	_room_session = next_session
	_training_cfg = g.get("cfg") if next_session else null
	_guest = peer
	_mine = false
	_theirs = false
	if next_session:
		_room_session.chat.connect(_consent_line)
	_panel.hide()


func _word(yes: bool) -> String:
	return ("同意" if yes else "取消") + "双人修改器 " + preload("compatibility.gd").MOD_VERSION + " / " + str(_training_cfg.map_seed)


func _toggle_consent() -> void:
	var g := get_tree().current_scene
	if not _direct_match(g) or g.get("cfg") != _training_cfg:
		return
	_mine = not _mine
	_room_session.send_chat(_word(_mine))
	_refresh_consent()


func _consent_line(from: int, _who: String, _team: int, text: String) -> void:
	if from != _guest or not _training_cfg or text not in [_word(true), _word(false)]:
		return
	_theirs = text == _word(true)
	_refresh_consent()


func _refresh_consent() -> void:
	_consent.text = "撤回本局同意" if _mine else "同意本局双方使用"
	_status.text = "双方同意后由房主为双方发放，随时可撤回。"
	if _mine and _theirs:
		_status.text = "双方已同意，由房主为双方发放。"
	elif _mine:
		_status.text = "等待另一位玩家同意。"
	elif _theirs:
		_status.text = "另一位玩家已同意，等待你确认。"


func _training(g: Node) -> bool:
	return _mine and _theirs and _net.call("is_host") and _direct_match(g) and _room_session == _net.get("session") \
		and _training_cfg == g.get("cfg") and _room_session.clients.has(_guest)


func _allowed(g: Node) -> bool:
	if not is_instance_valid(g) or not g.has_method("net_build_match") or g.get("_menu_backdrop") or g.get("match_over"):
		return false
	if _multi.get("child") or _replay.get("active") or not is_instance_valid(g.get("supply")):
		return false
	var cfg: Object = g.get("cfg")
	if cfg == null or cfg.mode != _rts or cfg.spectator or (cfg.versus and not _direct_match(g)) or cfg.infantry or cfg.auto_battle or cfg.backdrop or cfg.has_meta(&"defilade_zombie_survival"):
		return false
	var split: Node = _split.get("i")
	if not is_instance_valid(split):
		return false
	if _child:
		return _net.call("is_host") and int(split.get("_window_pid")) > 0 and not split.get("_ended")
	var cmd: Node = g.get("command")
	if not is_instance_valid(cmd) or cmd.get("spectating") or cmd.get("out_watching"):
		return false
	return (_direct_match(g) or bool(_split.call("single_player"))) and is_instance_valid(g.get("hud")) and g.get("hud").visible


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if now < _next:
		return
	_next = now + 150
	var game := get_tree().current_scene
	if not _child:
		_listen(game)
	if not _allowed(game):
		if not _child:
			if _channel != "" and (not is_instance_valid(game) or not is_instance_valid(game.get("supply")) or game.get("match_over") or game.get("_menu_backdrop")):
				_cleanup()
				_channel = ""
			_entry.hide()
			_panel.hide()
		return
	var split: Node = _split.get("i")
	var separate: bool = _child or _split.call("joined")
	var channel := ""
	if separate:
		var nonce := str(split.get("nonce"))
		if nonce.is_empty():
			return
		channel = "user://defilade_solo_" + nonce.sha256_text().left(24)
	if _match_id != game.get("supply").get_instance_id() or _channel != channel:
		_cleanup()
		_channel = channel
		_match_id = game.get("supply").get_instance_id()
		_ack = 0
		_pending = 0
		if not _child:
			_panel.hide()
			_title.text = "修改器  /  双方同步" if _room_session else "单人训练  /  当前席位"
			_entry.tooltip_text = _title.text
			_buttons.tickets.text = "双方票数 +50" if _room_session else ACTIONS.tickets
			_status.text = "更改仅在本局生效"
			if _room_session:
				_refresh_consent()
	if _child:
		if not FileAccess.file_exists(_channel + ".request"):
			return
		var request := _read(".request")
		var serial := int(request.get("seq", 0))
		var key := str(request.get("action", ""))
		if serial > _ack and ACTIONS.has(key):
			_ack = serial
			var result := _apply(game, key)
			DirAccess.remove_absolute(ProjectSettings.globalize_path(_channel + ".request"))
			_write(".reply", {"seq": serial, "status": result})
		return
	var help: Node = game.get("command").get("_help_panel")
	var help_open: bool = is_instance_valid(help) and help.call("is_open")
	var show_entry: bool = _join_toolbar(game) and not game.get("_noinput") and not get_tree().paused and not help_open and not game.get("hud").get("panels_tucked")
	if _entry.visible != show_entry:
		_entry.visible = show_entry
		_top_row.call("ask")
	if not _entry.visible:
		_panel.hide()
	_consent.visible = is_instance_valid(_room_session)
	var active := not _consent.visible or _training(game)
	for button: Button in _buttons.values():
		button.visible = active
	_buttons.tickets.visible = active and is_instance_valid(game.get("supply").get("rts_conquest"))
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
		button.disabled = _pending > 0


func _request(key: String) -> void:
	var g := get_tree().current_scene
	if not _allowed(g) or _pending > 0 or not ACTIONS.has(key) or _match_id != g.get("supply").get_instance_id():
		return
	if not _split.call("joined"):
		_status.text = _apply(g, key)
		return
	_seq += 1
	_status.text = "正在应用…"
	_pending = Time.get_ticks_msec() + 4000
	_write(".request", {"action": key, "seq": _seq})


func _apply(g: Node, key: String) -> String:
	if not _allowed(g) or (not _child and int(_net.get("role")) != 0 and not _training(g)):
		return "当前对局不支持修改"
	if _training(g):
		var driver := g.get_node_or_null("NetGame")
		if not driver:
			return "等待玩家席位"
		var team := int(g.get("player_team"))
		var seat := int(g.get("player_force"))
		var theirs := int(driver.call("team_of_peer", _guest))
		var force := int(driver.call("force_of_peer", _guest))
		if team < 0 or theirs < 0 or team >= g.get("cfg").teams or theirs >= g.get("cfg").teams:
			return "等待玩家席位"
		if team == theirs and (key == "tickets" or seat == force or not g.get("supply").split(team)):
			return "同队共享  " + _grant(g, key, team, seat)
		return "我方  " + _grant(g, key, team, seat) + "\n对方  " + _grant(g, key, theirs, force)
	var team := int(_split.get("seat_team") if _child else g.get("player_team"))
	var seat := int(_split.get("seat_force") if _child else g.get("player_force"))
	return _grant(g, key, team, seat)


func _grant(g: Node, key: String, team: int, seat: int) -> String:
	var supply: Node = g.get("supply")
	if team < 0 or team >= int(g.get("cfg").teams) or seat < 0 or (supply.split(team) and seat >= supply.forces_of(team)):
		return "没有可用的玩家席位"
	match key:
		"small", "large":
			var before := int(supply.balance(team, seat))
			supply.credit(team, 250.0 if key == "small" else 1000.0, seat)
			return "补给  %d → %d" % [before, int(supply.balance(team, seat))]
		"men":
			var before := float(supply.men(team, seat))
			var cap := float(supply.men_max(team, seat))
			if cap <= 0.0:
				return "当前对局未启用人力"
			if before >= cap:
				return "现有 %d，补充上限 %d，无需补充" % [int(before), int(cap)]
			supply.credit_men(team, cap - before, seat)
			return "人力  %d → %d" % [int(before), int(supply.men(team, seat))]
		"tickets":
			var conquest: Object = supply.get("rts_conquest")
			if is_instance_valid(conquest) and team < conquest.tickets.size():
				var before := float(conquest.tickets[team])
				conquest.tickets[team] = before + 50.0
				conquest.start = maxf(conquest.start, before + 50.0)
				return "己方票数  %d → %d" % [int(before), int(conquest.tickets[team])]
	return "本局无此规则"


# A per-match mailbox between the local window and its own solo simulator.
# Read data only, never a callable, path, target seat or amount from the file.
func _read(suffix: String) -> Dictionary:
	var file := FileAccess.open(_channel + suffix, FileAccess.READ)
	if file == null or file.get_length() > 512:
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
	_cleanup()
