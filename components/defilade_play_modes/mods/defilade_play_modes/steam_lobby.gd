extends Node
## Steam's LobbyPage recreates all of its controls on every membership/settings
## update. Bind the current native rows by lobby_key, never by translated text.
const KEY := "dpm_game"
const CONFIRM := "dpm_ready"
const BASE := "SKIRMISH RTS"
var _games: Script
var _rts: Script
var _host: Script
var _split: Script
var _net: Script
var _modes := []
var _page: Control
var _lb: Node
var _hint: Button
var _start: Button
var _selection := ""
var _provider: Node
var _rules := {}
var _draft := {}
var _dialog: CanvasLayer
var _edit_key := ""
var _edit_lobby := 0
var _can_edit := false
var _description: Label
var _instructions := ""
var _running := false
var _launched := false
var _check_at := 0
var _armed_lobby := 0
var _armed_key := ""
var _bot_added := ""
var _bot_lobby := 0


func _ready() -> void:
	_games = load("res://scripts/core/lobby_games.gd")
	_rts = load("res://scripts/modes/rts_lobby.gd")
	_host = load("res://scripts/core/lobby_host.gd")
	_split = load("res://scripts/core/mp_split.gd")
	_net = load("res://scripts/core/net.gd")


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
	_hint = null
	_start = null
	if _modes.is_empty() or not is_instance_valid(_lb) or not _lb.in_lobby() or _lb.state != "open":
		return
	var row := _row("set:game")
	if not row or _games.call("shown", _lb) != BASE:
		if _armed_lobby:
			_close()
		_selection = ""
		return
	if _lb.i_am_owner():
		_replace(row, _next_game)
	_selection = _lb.link.lobby_data(_lb.lobby, KEY)
	if _armed_lobby and (_armed_key != _selection or _armed_lobby != _lb.lobby):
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
	_hint = _row("set:tickets")
	if _hint:
		# Survival has no tickets. Reuse the original row, including focus order.
		_hint.text = "对局设置"
		for listener in _hint.pressed.get_connections():
			_hint.pressed.disconnect(listener.callable)
		_hint.disabled = _rules.is_empty() or not _modes[index].host.has_method("lobby_editor")
		_hint.mouse_filter = Control.MOUSE_FILTER_STOP
		_hint.focus_mode = Control.FOCUS_ALL
		_hint.pressed.connect(_open_editor)
	_start = _page.call("primary")
	_replace(_start, _primary)
	_status()


func _valid(index: int, preset: int) -> bool:
	return index >= 0 and preset >= 0 and preset < _modes[index].presets.size()


func _open_editor() -> void:
	var index := _selected()
	if _dialog or index < 0 or _rules.is_empty() or _lb.state != "open":
		return
	_edit_key = _selection
	_edit_lobby = _lb.lobby
	_can_edit = _lb.i_am_owner()
	_draft = _rules.duplicate(true)
	var provider: Node = _modes[index].host
	var read_only := not _can_edit and provider.has_method("lobby_view")
	var body: Control = provider.call("lobby_view" if read_only else "lobby_editor", _draft)
	if not _can_edit and not read_only:
		# Older providers only expose an editable form.
		for field in body.find_children("*", "Control", true, false):
			if field is SpinBox:
				field.editable = false
			elif field is CheckButton or field is OptionButton:
				field.disabled = true
	var style := load("res://scripts/ui/menu_style.gd") as Script
	var parts := load("res://scripts/ui/lobby_parts.gd") as Script
	_dialog = CanvasLayer.new()
	_dialog.layer = 220
	add_child(_dialog)
	var dim := ColorRect.new()
	dim.color = Color(0.015, 0.02, 0.025, 0.91)
	_dialog.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	style.call("pane_panel", panel, 18.0)
	dim.add_child(panel)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	var extent := get_viewport().get_visible_rect().size
	var area := Vector2(minf(extent.x - 48, 680), minf(extent.y - 56, 860)) * 0.5
	panel.offset_left = -area.x
	panel.offset_right = area.x
	panel.offset_top = -area.y
	panel.offset_bottom = area.y
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	panel.add_child(stack)
	var title: Label = style.call("heading", _modes[index].title + "   /   对局设置")
	if style.get("INK") is Color:
		title.add_theme_color_override("font_color", style.get("INK"))
	stack.add_child(title)
	stack.add_child(style.call("rule"))
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(scroll)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	stack.add_child(style.call("rule"))
	stack.add_child(style.call("hint", "应用更改后，队友需要重新准备。" if _can_edit else "由房主设置，当前仅可查看。"))
	var actions := HBoxContainer.new()
	stack.add_child(actions)
	if _can_edit:
		var apply: Button = parts.call("plate", "应用", true, _apply_editor, 170.0)
		apply.name = "ApplySettings"
		actions.add_child(apply)
	var back: Button = parts.call("plate", "取消" if _can_edit else "返回", false, _dismiss_editor, 126.0)
	actions.add_child(back)
	back.grab_focus()


func _editor_current() -> bool:
	return (is_instance_valid(_page) and _page.is_visible_in_tree() and is_instance_valid(_lb)
		and _lb.lobby == _edit_lobby and _lb.state == "open" and _lb.i_am_owner() == _can_edit
		and _edit_key == _selection and _lb.link.lobby_data(_lb.lobby, KEY) == _edit_key)


func _apply_editor() -> void:
	if not _dialog or not _editor_current() or not _can_edit or _selected() < 0:
		_dismiss_editor()
		return
	var index := _selected()
	var changed := _rules != _draft
	var result: Dictionary = _modes[index].host.call("pack_lobby_rules", _draft)
	_dismiss_editor()
	if changed:
		_select(index, result.preset, result.data)


func _dismiss_editor() -> void:
	if _dialog:
		_dialog.hide()
		_dialog.queue_free()
		_dialog = null
		_draft = {}
		if is_instance_valid(_hint) and _hint.is_visible_in_tree():
			_hint.grab_focus()


func _input(event: InputEvent) -> void:
	if _dialog and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_dismiss_editor()


func _next_game(original: Callable) -> void:
	if not _lb.i_am_owner() or _lb.state != "open":
		return
	var index := _selected()+1
	if not _selection.is_empty() and index == 0:
		index = _modes.size()
	if index < _modes.size():
		# The native RTS lobby needs an occupied opposite side to permit start.
		if _rts.call("bots_on", _lb, 1) == 0 and _lb.seats.get("e1",0) == 0 and _lb.seats.get("e2",0) == 0:
			_rts.call("step_bots", _lb, 1)
			_bot_added = _lb.rts_data("sbot")
			_bot_lobby = _lb.lobby
		_select(index, 0)
	else:
		_lb.set_rts_data(KEY, "")
		if _bot_lobby == _lb.lobby and not _bot_added.is_empty() and _lb.rts_data("sbot") == _bot_added:
			_lb.set_rts_data("sbot", "")
		_bot_added = ""
		original.call()


func _select(index: int, preset: int, packed := "") -> void:
	# A fresh vote is required for every selection, even if the title repeats.
	var key := "%s:%d:%d" % [_modes[index].key, preset, randi()]
	_lb.set_rts_data(KEY, key if packed.is_empty() else key + ":" + packed)


func _next_preset(_native: Callable) -> void:
	var index := _selected()
	if index >= 0 and _lb.i_am_owner() and _lb.state == "open":
		_select(index, (_selection.get_slice(":", 1).to_int()+1) % _modes[index].presets.size())


func _blocked() -> String:
	if _rules.is_empty() or not _valid(_selected(), _selection.get_slice(":", 1).to_int()):
		return "需相同玩法版本"
	if _lb.members.size() != 2:
		return "需两名玩家"
	if _rts.call("three", _lb) or _rts.call("layout", _lb) != Vector2i(2,2):
		return "队伍选择 2v2"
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
			if peer != _lb.owner_id and (_lb.link.member_data(_lb.lobby,peer,CONFIRM) != _selection.sha256_text() or not _lb.is_ready(peer)):
				return "等待队友确认"
	return ""


func _status() -> void:
	var reason := _blocked()
	if is_instance_valid(_start):
		_start.disabled = not reason.is_empty() and (_lb.i_am_owner() or not _lb.is_ready(_lb.link.my_id))
		_start.tooltip_text = reason
	if is_instance_valid(_description):
		_description.text = _instructions if reason.is_empty() else _instructions + "   ·   " + reason
	if is_instance_valid(_hint):
		_hint.get_meta("value").text = "调整  ›" if _lb.i_am_owner() else "查看  ›"
		_hint.tooltip_text = "切换玩法或修改对局设置后请重新准备。"


func _primary(native: Callable) -> void:
	if _dialog or _lb.state != "open" or _lb.link.lobby_data(_lb.lobby, KEY) != _selection:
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
	if not _lb.i_am_owner():
		_lb.link.set_member_data(_lb.lobby, CONFIRM, _selection.sha256_text())
		native.call()
		return
	# This provider lives in the game process. Let NetGame choose its
	# built-in in-process path only for the synchronous starting signal.
	var saved: bool = _split.get("on")
	_split.set("on", false)
	native.call()
	_split.set("on", saved)
	if _lb.state == "open":
		_close()


func _process(_delta: float) -> void:
	if _dialog and not _editor_current():
		_dismiss_editor()
	if not is_instance_valid(_lb):
		return
	if not _modes.is_empty() and _lb.in_lobby() and _lb.state == "open" and Time.get_ticks_msec() >= _check_at:
		_check_at = Time.get_ticks_msec()+350
		if _lb.link.lobby_data(_lb.lobby, KEY) != _selection and is_instance_valid(_page):
			_page.call("rebuild")
			return
		if not _selection.is_empty():
			_status()
	if not is_instance_valid(_provider):
		return
	if _lb.lobby != _armed_lobby or not _lb.in_lobby() or _selection != _armed_key:
		_close()
		return
	if _lb.state == "open":
		if _running or _lb.i_am_owner() or not _lb.is_ready(_lb.link.my_id):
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
	_launched = true
	_running = _provider.call("launch_lobby", game, session, host, _rules)
	if not _running:
		_close()


func _close() -> void:
	if is_instance_valid(_provider):
		_provider.call("room_close")
	_provider = null
	_running = false
	_launched = false
	_armed_lobby = 0
	_armed_key = ""


func _exit_tree() -> void:
	_close()
