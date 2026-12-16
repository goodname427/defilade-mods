extends Node
## Steam's LobbyPage recreates all of its controls on every membership/settings
## update. Bind the current native rows by lobby_key, never by translated text.
const KEY := "dpm_game"
const CONFIRM := "dpm_ready"
const BASE := "SKIRMISH RTS"
var _maps := preload("maps.gd").new()
var _games: Script
var _rts: Script
var _host: Script
var _split: Script
var _net: Script
var _modes := []
var _page: Control
var _lb: Node
var _folded: Array[Control] = []
var _settings: Control
var _scroll: ScrollContainer
var _draft_key := ""
var _draft_lobby := 0
var _start: Button
var _selection := ""
var _provider: Node
var _rules := {}
var _draft := {}
var _can_edit := false
var _description: Label
var _instructions := ""
var _running := false
var _launched := false
var _check_at := 0
var _armed_lobby := 0
var _armed_key := ""
var _armed_rules := ""
var _policy := {}
var _bot_added := ""
var _bot_lobby := 0
var _pending_code := ""
var _previous_cfg: RefCounted


func _ready() -> void:
	_games = load("res://scripts/core/lobby_games.gd")
	_rts = load("res://scripts/modes/rts_lobby.gd")
	_host = load("res://scripts/core/lobby_host.gd")
	_split = load("res://scripts/core/mp_split.gd")
	_net = load("res://scripts/core/net.gd")
	get_viewport().size_changed.connect(_fit_rows)


func refresh(providers: Dictionary) -> void:
	_modes.clear()
	for id in providers:
		var data: Dictionary = providers[id]
		var node: Node = data.host
		if not is_instance_valid(node) or not node.has_method("launch_lobby"):
			continue
		var required := ["room_version", "room_prepare", "room_close", "lobby_presets", "lobby_hint"]
		if not required.all(func(method): return node.has_method(method)):
			continue
		for i in data.titles.size():
			var key := "%s/%d/%s" % [id, i+1, node.call("room_version")]
			var presets: Array = node.call("lobby_presets", i+1)
			if not presets.is_empty():
				_modes.append({"host":node, "title":data.titles[i], "key":key, "index":i+1, "presets":presets})
	if is_instance_valid(_page):
		_page.call("rebuild")


func attach(page: Control) -> void:
	if not is_instance_valid(page) or page == _page or _modes.is_empty():
		return
	if is_instance_valid(_page):
		_page.rebuilt.disconnect(_bind_rows)
	_page = page
	_lb = page.get("lobby")
	page.rebuilt.connect(_bind_rows)
	_bind_rows()


func _row(key: String) -> Button:
	var rows: Control = _page.get("_match_rows")
	if is_instance_valid(rows):
		for b: Button in rows.find_children("*", "Button", true, false):
			if b.get_meta("lobby_key", "") == key:
				return b
	return null


func _replace(button: Button, action: Callable) -> void:
	if not is_instance_valid(button) or button.has_meta(&"dpm_bound"):
		return
	var listeners := button.pressed.get_connections()
	if listeners.size() != 1:
		return
	var original: Callable = listeners[0].callable
	button.set_meta(&"dpm_bound", true)
	button.pressed.disconnect(original)
	button.pressed.connect(action.bind(original))


func _selected() -> int:
	if _selection.is_empty():
		return -1
	for i in _modes.size():
		if _selection.get_slice(":", 0) == _modes[i].key:
			return i
	return -1


func _bind_rows() -> void:
	_description = null
	_start = null
	if _modes.is_empty() or not is_instance_valid(_lb) or not _lb.in_lobby() or _lb.state != "open":
		return
	var row := _row("set:game")
	if not row or _games.call("shown", _lb) != BASE:
		if _armed_lobby:
			_close()
		_selection = ""
		_draft_key = ""
		return
	if _lb.i_am_owner():
		_replace(row, _next_game)
	_selection = _lb.link.lobby_data(_lb.lobby, KEY)
	if _armed_lobby and (_armed_key != _selection or _armed_lobby != _lb.lobby or _armed_rules != _confirmation()):
		_close()
	if _selection.is_empty():
		return
	var index := _selected()
	var rule := _row("set:mode")
	var preset_text := _selection.get_slice(":", 1)
	var preset := preset_text.to_int()
	var packed := _selection.get_slice(":", 3)
	_rules = {}
	var well_formed := _selection.length() <= 512 and str(preset) == preset_text and _selection.get_slice(":", 2).is_valid_int()
	if well_formed and _valid(index, preset) and _selection.get_slice_count(":") == (3 if packed.is_empty() else 4):
		var choice: Dictionary = _modes[index]
		if choice.host.has_method("lobby_rules"):
			_rules = choice.host.call("lobby_rules", choice.presets[preset], packed)
		elif packed.is_empty():
			_rules = {"preset":choice.presets[preset]}
	var title: String = _modes[index].title if index >= 0 else "玩法版本不匹配"
	var head: Control = _page.get("_head")
	var labels := head.find_children("*", "Label", true, false)
	for n in labels.size()-1:
		if labels[n].text == row.get_meta("value").text:
			labels[n].text = title
			_description = labels[n+1]
			_instructions = _modes[index].host.call("lobby_hint", _modes[index].index) if index >= 0 else "请与房主安装相同的玩法及版本。"
			break
	row.get_meta("value").text = title
	if rule:
		rule.get_meta("value").text = "请更新模组" if _rules.is_empty() else (_modes[index].presets[preset] if packed.is_empty() else "自定义")
		if _lb.i_am_owner():
			_replace(rule, _next_preset)
	if not _rules.is_empty():
		_inline_settings(_modes[index].host, rule)
		_maps.read(_modes[index].host, _modes[index].index)
		_bind_maps.call_deferred()
	_start = _page.call("primary")
	_replace(_start, _primary)
	_status()


func _bind_maps() -> void:
	if is_instance_valid(_page) and is_instance_valid(_lb) and _selected() >= 0 and not _rules.is_empty():
		_maps.bind_lobby(_page, _lb)


func _valid(index: int, preset: int) -> bool:
	return index >= 0 and preset >= 0 and preset < _modes[index].presets.size()


func _inline_settings(provider: Node, mode: Button) -> void:
	var rows: VBoxContainer = _page.get("_match_rows")
	var editing: bool = _lb.i_am_owner()
	var factory := "lobby_editor" if editing else "lobby_view"
	if not (provider.has_method("match_rows") or provider.has_method(factory)) or not mode or rows.has_meta("dpm_rules"):
		return
	rows.set_meta("dpm_rules", true)
	var same_room: bool = _draft_lobby == _lb.lobby and _draft_key.get_slice(":", 0) == _selection.get_slice(":", 0)
	if not same_room or _draft_key != _selection or editing != _can_edit:
		_draft = _rules.duplicate(true)
	_draft_key = _selection
	_draft_lobby = _lb.lobby
	_can_edit = editing
	# Preserve the game's ordering, including colour, factions, fog, cap and
	# room options. Only hide rows explicitly superseded by the provider.
	var option: int = _modes[_selected()].index
	_policy = provider.call("match_policy", option) if provider.has_method("match_policy") else {}
	for key in _policy.get("lobby_hide", []):
		var unused := _row(key)
		if unused:
			unused.hide()
	for key in _policy.get("lobby_labels", {}):
		var field := _row(key)
		if field:
			field.text = _policy.lobby_labels[key]
	var teams := _row("set:teams")
	if teams and _policy.has("layout"):
		var layout: Vector2i = _policy.layout
		if _rts.call("layout", _lb) == layout:
			teams.disabled = true
			teams.focus_mode = Control.FOCUS_NONE
			teams.tooltip_text = "此玩法固定队伍规模"
		elif editing:
			teams.get_meta("value").text = "切换至 %dv%d  ›" % [layout.y, layout.y]
			_replace(teams, _use_layout.bind(layout))
	var state := {}
	if same_room and is_instance_valid(_settings) and _settings.has_method("selection"):
		state = _settings.call("selection")
	if provider.has_method("match_rows"):
		_settings = preload("settings.gd").new()
		_settings.call("build", provider.call("match_rows", option, true, _draft, editing), _policy, state)
		_settings.connect("details_changed", _details.bind(rows, mode))
	else:
		_settings = provider.call(factory, _draft)
	rows.add_child(_settings)
	var run := _row("set:runs")
	if run:
		rows.move_child(_settings, run.get_index())
	_folded.clear()
	if state.get("open", false):
		_details(true, rows, mode)
	# The native card sits above the launch bar. Preserve the original row
	# sizing and scroll only the match list if the provider needs more space.
	var offset := _scroll.scroll_vertical if same_room and is_instance_valid(_scroll) else 0
	var card := rows.get_parent()
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	card.add_child(_scroll)
	rows.reparent(_scroll, false)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fit_rows()
	_scroll.set_deferred("scroll_vertical", offset)


func _fit_rows() -> void:
	if is_instance_valid(_scroll):
		var height := get_viewport().get_visible_rect().size.y
		_scroll.custom_minimum_size.y = clampf(height * 0.41, 230.0, 396.0)


func _use_layout(_native: Callable, layout: Vector2i) -> void:
	if _lb.i_am_owner() and _lb.state == "open":
		_rts.call("set_layout", _lb, layout)
		_fill_opponent()


func _fill_opponent() -> void:
	# Never replace a player's seat or claim ownership of manually added bots.
	if _rts.call("layout", _lb) != Vector2i(2, 2) or not _lb.rts_data("sbot").is_empty():
		return
	if _lb.seats.get("e1", 0) == 0 and _lb.seats.get("e2", 0) == 0:
		_rts.call("step_bots", _lb, 1)
		_bot_added = _lb.rts_data("sbot")
		_bot_lobby = _lb.lobby


func _details(open: bool, rows: Control, mode: Button) -> void:
	if open and _folded.is_empty():
		var game := _row("set:game")
		for child: Control in rows.get_children():
			if child != _settings and child != mode and child != game and child.visible:
				_folded.append(child)
				child.hide()
	elif not open:
		for child in _folded:
			if is_instance_valid(child):
				child.show()
		_folded.clear()


func _sync_rules() -> void:
	if not _can_edit or _draft_key != _selection or _draft_lobby != _lb.lobby or _draft == _rules:
		return
	var index := _selected()
	if index < 0 or not _lb.i_am_owner() or not _modes[index].host.has_method("pack_lobby_rules"):
		return
	var result: Dictionary = _modes[index].host.call("pack_lobby_rules", _draft)
	_select(index, result.preset, result.data)


func _next_game(original: Callable) -> void:
	if not _lb.i_am_owner() or _lb.state != "open":
		return
	var index := _selected()+1
	if not _selection.is_empty() and index == 0:
		index = _modes.size()
	if index < _modes.size():
		var awaiting_seed: bool = _lb.rts_data("sgen").is_empty()
		_fill_opponent()
		_maps.enter(_lb, _modes[index].host, _modes[index].index)
		_select(index, 0)
		if awaiting_seed and _maps.is_generator(_lb) and _maps.valid_lobby(_lb):
			_settle_generator(_lb.lobby, _selection, _lb.rts_data("sgen"))
	else:
		_lb.set_rts_data(KEY, "")
		_maps.leave(_lb)
		if _bot_lobby == _lb.lobby and not _bot_added.is_empty() and _lb.rts_data("sbot") == _bot_added:
			_lb.set_rts_data("sbot", "")
		_bot_added = ""
		original.call()


# On first opening RTS the game queues a random seed after rebuilding the card.
# Keep the selected preset if that write overtakes a fast switch to a provider.
func _settle_generator(room: int, key: String, code: String) -> void:
	if code.is_empty():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(_lb) or _lb.lobby != room or not _lb.i_am_owner() or _lb.state != "open":
		return
	if key == _selection and _maps.is_generator(_lb) and not _maps.valid_lobby(_lb):
		_lb.set_rts_data("sgen", code)


func _select(index: int, preset: int, packed := "") -> void:
	# A fresh vote is required for every selection, even if the title repeats.
	var key := "%s:%d:%d" % [_modes[index].key, preset, randi()]
	_lb.set_rts_data(KEY, key if packed.is_empty() else key + ":" + packed)


func _next_preset(_native: Callable) -> void:
	var index := _selected()
	if index >= 0 and _lb.i_am_owner() and _lb.state == "open":
		var next: int = 0 if _selection.get_slice_count(":") > 3 else (_selection.get_slice(":", 1).to_int()+1) % _modes[index].presets.size()
		_select(index, next)


# Native settings are separate lobby keys. A ready vote must also cover
# the shared faction, map and fog, even when the provider preset is unchanged.
func _confirmation() -> String:
	var shared := [_selection, _lb.fog_level(), _rts.call("armies", _lb),
		_rts.call("layout", _lb), _rts.call("ground", _lb), _rts.call("size", _lb),
		_lb.rts_data("sgen"), _lb.rts_data("skcap"), _lb.seats.get("w1", 0), _lb.seats.get("w2", 0)]
	return str(shared).sha256_text()


func _blocked() -> String:
	if _rules.is_empty() or not _valid(_selected(), _selection.get_slice(":", 1).to_int()):
		return "需相同玩法版本"
	if not _maps.valid_lobby(_lb):
		return "需选择兼容地图"
	if _lb.members.size() != 2:
		return "需两名玩家"
	var layout: Vector2i = _policy.get("layout", Vector2i(2,2))
	if _rts.call("layout", _lb) != layout:
		return "队伍选择 %dv%d" % [layout.y, layout.y]
	if not _lb.seats.get("w1", 0) or not _lb.seats.get("w2", 0):
		return "两人坐左侧"
	if _rts.call("bots_on", _lb, 1) != 1:
		return "右侧设 1 个 AI"
	if _host.call("chosen", _lb) != _lb.owner_id:
		return "运行于房主"
	if not _lb.i_am_owner() and _lb.is_ready(_lb.link.my_id) and _armed_key != _selection:
		return "请取消后再准备"
	if _lb.i_am_owner():
		for peer in _lb.members:
			if peer != _lb.owner_id and (_lb.link.member_data(_lb.lobby,peer,CONFIRM) != _confirmation() or not _lb.is_ready(peer)):
				return "等待队友确认"
	return ""


func _status() -> void:
	var reason := _blocked()
	if is_instance_valid(_start):
		_start.disabled = not reason.is_empty() and (_lb.i_am_owner() or not _lb.is_ready(_lb.link.my_id))
		_start.tooltip_text = reason
	if is_instance_valid(_description):
		_description.text = _instructions if reason.is_empty() else _instructions + "   ·   " + reason


func _primary(native: Callable) -> void:
	if _lb.state != "open" or _lb.link.lobby_data(_lb.lobby, KEY) != _selection:
		return
	if _lb.i_am_owner() and _draft_key == _selection and _draft != _rules:
		_sync_rules()
		return
	if not _lb.i_am_owner() and _lb.is_ready(_lb.link.my_id):
		_lb.link.set_member_data(_lb.lobby,CONFIRM,"")
		_close()
		native.call()
		return
	if not _blocked().is_empty():
		_status()
		return
	var index := _selected()
	var choice: Dictionary = _modes[index]
	_close()
	var session: Node = _net.get("session")
	if not is_instance_valid(session) or not choice.host.call("room_prepare", session):
		_start.tooltip_text = "玩法初始化失败，请重新进入房间"
		return
	_provider = choice.host
	_armed_lobby = _lb.lobby
	_armed_key = _selection
	_armed_rules = _confirmation()
	if not _lb.i_am_owner():
		_lb.link.set_member_data(_lb.lobby, CONFIRM, _confirmation())
		native.call()
		return
	# This provider lives in the game process. Let NetGame choose its
	# built-in in-process path only for the synchronous starting signal.
	_watch_map()
	var saved: bool = _split.get("on")
	_split.set("on", false)
	native.call()
	_split.set("on", saved)
	if _lb.state == "open":
		_close()


# RtsLobby installs the new config during loading. A regular _process may run
# after terrain creation. Observe this transition only for the armed owner.
func _watch_map() -> void:
	if not _provider.has_method("configure_lobby_map") or not _maps.is_generator(_lb):
		return
	_pending_code = _lb.rts_data("sgen")
	if _pending_code.is_empty():
		return
	_previous_cfg = get_tree().current_scene.get("cfg")
	get_tree().node_removed.connect(_configure_map)
	get_tree().node_added.connect(_configure_map)
	get_tree().process_frame.connect(_configure_map)


func _configure_map(_node: Node = null) -> void:
	var game := get_tree().current_scene
	if not is_instance_valid(game):
		return
	var cfg := game.get("cfg") as RefCounted
	if not cfg or cfg == _previous_cfg or cfg.get("mapgen") != _pending_code:
		return
	var code := _pending_code
	_stop_watching()
	if not is_instance_valid(_provider) or not is_instance_valid(_lb):
		return
	if _lb.lobby != _armed_lobby or not _lb.i_am_owner() or _armed_key != _selection:
		return
	if _lb.rts_data("sgen") == code:
		_provider.call("configure_lobby_map", cfg, code)


func _stop_watching() -> void:
	if _pending_code.is_empty():
		return
	_pending_code = ""
	_previous_cfg = null
	get_tree().node_removed.disconnect(_configure_map)
	get_tree().node_added.disconnect(_configure_map)
	get_tree().process_frame.disconnect(_configure_map)


func _process(_delta: float) -> void:
	if not is_instance_valid(_lb):
		_stop_watching()
		return
	if not _modes.is_empty() and _lb.in_lobby() and _lb.state == "open" and Time.get_ticks_msec() >= _check_at:
		_check_at = Time.get_ticks_msec()+350
		if _lb.link.lobby_data(_lb.lobby, KEY) != _selection and is_instance_valid(_page):
			_page.call("rebuild")
			return
		if not _selection.is_empty():
			_sync_rules()
			_status()
	if not is_instance_valid(_provider):
		_stop_watching()
		return
	if _lb.lobby != _armed_lobby or not _lb.in_lobby() or _selection != _armed_key:
		_close()
		return
	if _lb.state == "open":
		if _running or _lb.i_am_owner() or not _lb.is_ready(_lb.link.my_id) or _armed_rules != _confirmation():
			_close()
		return
	var session: Node = _net.get("session")
	if not is_instance_valid(session) or session.transport != _net.get_script_constant_map().Transport.STEAM:
		return
	var game := get_tree().current_scene
	if not is_instance_valid(game) or game.get("_menu_backdrop") or not is_instance_valid(game.get("supply")):
		if _running:
			_close()
		return
	if _launched:
		return
	var live: int = _net.get_script_constant_map().Stage.LIVE
	var host: bool = _net.call("is_host")
	if host:
		if session.clients.size() != 1 or session.clients.values()[0].stage != live or session.clients.values()[0].has("catchup_t"):
			return
	elif not _net.call("is_client") or session.stage != live:
		return
	_stop_watching()
	_launched = true
	_running = _provider.call("launch_lobby", game, session, host, _rules)
	if not _running:
		_close()


func _close() -> void:
	_stop_watching()
	if is_instance_valid(_provider) and _provider.is_inside_tree():
		_provider.call("room_close")
	_provider = null
	_running = false
	_launched = false
	_armed_lobby = 0
	_armed_key = ""
	_armed_rules = ""


func _exit_tree() -> void:
	_close()
