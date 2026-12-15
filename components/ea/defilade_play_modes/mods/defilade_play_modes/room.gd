extends CanvasLayer
## Private, two-player direct rooms. Native Steam and quick-match paths never register here.
const PORT := 28743
const HOST := 1
const WIRE := "DPM1/"
var _net: Script
var _style: Script
var _menu: CanvasLayer
var _entry: Button
var _overlay: Control
var _box: VBoxContainer
var _hint: Label
var _address: LineEdit
var _start: Button
var _pick: OptionButton
var _modes := []
var _choose: Callable
var _session: Node
var _provider: Node
var _tag := ""
var _map := {}
var _confirmed := 0
var _loading := false
var _playing := false
var _waiting: int
var _until := 0
var _old := {}
var _last_error := ""
var _focus: Control


func _ready() -> void:
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS
	_net = load("res://scripts/core/net.gd")
	_style = load("res://scripts/ui/menu_style.gd")
	_waiting = _net.get_script_constant_map().Stage.WAITING
	_overlay = ColorRect.new()
	_overlay.color = Color(0, 0, 0, 0.65)
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	_style.call("pane_panel", panel, 22.0)
	center.add_child(panel)
	_box = VBoxContainer.new()
	_box.custom_minimum_size.x = 480
	_box.add_theme_constant_override("separation", 10)
	panel.add_child(_box)
	_overlay.hide()


func attach(menu: CanvasLayer, choose: Callable) -> void:
	_menu = menu
	_choose = choose
	var page: Control = menu.get("_main_page")
	_menu.call("_make_button", page, "扩展联机", show_picker, false)
	_entry = page.get_child(-1)
	page.move_child(_entry, menu.get("_lobby_btn").get_index()+1)
	_entry.hide()


func refresh(providers: Dictionary) -> void:
	_modes.clear()
	for id in providers:
		var data: Dictionary = providers[id]
		var host: Node = data.host
		if not is_instance_valid(host) or not host.has_method("launch_room"):
			continue
		for i in data.titles.size():
			_modes.append({"host": host, "title": data.titles[i], "index": i+1, "id": str(id)})
	_entry.visible = not _modes.is_empty()


func _input(event: InputEvent) -> void:
	if is_instance_valid(_overlay) and _overlay.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_cancel()


func _page(title: String) -> void:
	if not _overlay.visible:
		_focus = get_viewport().gui_get_focus_owner()
		if is_instance_valid(_focus):
			_focus.release_focus()
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_box.add_child(_style.call("heading", title))
	_overlay.show()


func _button(text: String, cb: Callable) -> Button:
	var btn: Button = _style.call("item", text, 460.0, true)
	btn.pressed.connect(cb)
	_box.add_child(btn)
	return btn


func show_picker() -> void:
	if _modes.is_empty() or _net.get("role") != 0:
		return
	_page("扩展联机  /  双人直连")
	_pick = OptionButton.new()
	for mode in _modes:
		_pick.add_item(mode.title)
	_box.add_child(_pick)
	_hint = _style.call("hint", "")
	_box.add_child(_hint)
	_pick.item_selected.connect(_describe)
	_describe(0)
	_pick.grab_focus()
	_button("选择地图并创建房间", _host)
	_box.add_child(_style.call("rule", 460.0))
	_address = _style.call("field", "房主的局域网 IPv4 地址", 460.0)
	_box.add_child(_address)
	_button("同意所选玩法并加入", _join)
	_button("返回", _cancel)


func _describe(index: int) -> void:
	_hint.text = _modes[index].host.call("room_hint")


func _host() -> void:
	var mode: Dictionary = _modes[_pick.selected]
	_overlay.hide()
	_choose.call(mode.host, mode.index, mode.title, true)


func create(provider: Node, option: int, map: int, menu: CanvasLayer) -> void:
	for mode in _modes:
		if mode.host == provider and mode.index == option:
			_map = {"id":map, "size":int(menu.get("map_size")), "code":str(menu.get("gen_code"))}
			_open(mode, "")
			return


func configure_match_map(cfg: RefCounted, _teams: int) -> bool:
	load("res://scripts/ui/map_pick.gd").call("configure", cfg, _map.id, _map.size, _map.code)
	return true


func _join() -> void:
	var addr := _address.text.strip_edges()
	if not addr.is_valid_ip_address() or ":" in addr:
		_hint.text = "请输入房主的 IPv4 地址。"
		return
	_open(_modes[_pick.selected], addr)


func _open(mode: Dictionary, addr: String) -> void:
	if _net.get("role") != 0 or is_instance_valid(_session):
		return
	var s: Node = _net.get("session")
	if not is_instance_valid(s):
		_error("原版网络会话尚未就绪。")
		return
	var driver := get_tree().current_scene.get_node_or_null("NetGame")
	if driver:
		driver.call("_check_schema")
	_old = {"host_versus":s.host_versus, "max_peers":s.max_peers, "watching":s.watching}
	s.host_versus = false
	s.max_peers = 1
	var hosting := addr.is_empty()
	var err: int = s.host(PORT, false, false) if hosting else s.join(addr, PORT)
	if err != OK:
		s.host_versus = _old.host_versus
		s.max_peers = _old.max_peers
		_error(error_string(err))
		return
	_session = s
	_provider = mode.host
	_tag = WIRE + mode.id + "/" + str(mode.index) + "/" + str(_provider.call("room_version"))
	if hosting:
		s.call("_stop_beacon")
	_session.chat.connect(_chat)
	_session.closed.connect(_closed)
	_session.match_ended.connect(_ended)
	_session.client_left.connect(_left)
	if not _provider.call("room_prepare", s):
		_error("扩展未能初始化，请核对模组版本。")
		return
	_page(mode.title + ("  /  房主" if hosting else "  /  加入"))
	_box.add_child(_style.call("hint", _provider.call("room_hint")))
	_hint = _style.call("hint", "等待队友加入…" if hosting else "正在连接房主…")
	_box.add_child(_hint)
	if hosting:
		var ips: Label = _style.call("hint", "直连  /  " + str(s.address_line()))
		ips.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ips.custom_minimum_size.x = 460
		_box.add_child(ips)
		_start = _button("开始对局", _launch)
		_start.disabled = true
	else:
		_until = Time.get_ticks_msec() + 30000
	_button("离开房间", _cancel)


func _process(_delta: float) -> void:
	if not is_instance_valid(_session) or _loading:
		return
	if _playing:
		var game := get_tree().current_scene
		if not is_instance_valid(game) or game.get("_menu_backdrop"):
			_cancel()
		return
	if _net.call("is_client"):
		if _session.stage == _waiting and _confirmed == 0:
			_confirmed = HOST
			_session.send_chat(_tag)
			_hint.text = "正在核对玩法版本…"
		elif _session.stage >= int(_net.get_script_constant_map().Stage.BUILDING) and _confirmed == -1:
			_overlay.hide()
			_playing = true
		elif _until > 0 and Time.get_ticks_msec() > _until:
			_error("连接超时，请确认双方选择相同玩法与版本。")


func _chat(from: int, _who: String, _team: int, text: String) -> void:
	if not text.begins_with(WIRE) or _loading or _playing:
		return
	if _net.call("is_host") and _session.clients.get(from, {}).get("stage") == _waiting:
		if text != _tag:
			_hint.text = "玩法或版本不同，请队友重新选择。"
			_session.send_chat(WIRE + "mismatch")
			return
		_confirmed = from
		_session.send_chat(_tag + "/ok")
		_hint.text = "队友已准备  /  " + str(_session.clients[from].name)
		_start.disabled = false
	elif _net.call("is_client") and from == HOST:
		if text == _tag + "/ok":
			_confirmed = -1
			_until = 0
			_hint.text = "已准备  /  等待房主开始…"
		elif text == WIRE + "mismatch":
			_error.call_deferred("双方玩法或版本不同，请核对后重试。")


func _launch() -> void:
	if _loading or _playing or not is_instance_valid(_session) or not _net.call("is_host"):
		return
	var clients: Dictionary = _session.clients
	if clients.size() != 1 or clients.get(_confirmed, {}).get("stage") != _waiting:
		return
	_loading = true
	_overlay.hide()
	var guest := _confirmed
	var allied: bool = not _provider.has_method("opposed") or not _provider.call("opposed")
	_session.my_team = 0
	_session.my_force = 0
	_session.watching = false
	_session.host_versus = true
	_session.human_sides = [true,true]
	_session.side_forces = [2,1] if allied else [1,1]
	_session.ai_forces = [0,0]
	_session.get("_peer").refuse_new_connections = true
	clients[guest].team = 0 if allied else 1
	clients[guest].force = 1 if allied else 0
	clients[guest].seat = ""
	clients[guest].stage = _net.get_script_constant_map().Stage.CONNECTING
	var ok: bool = await _provider.call("launch_room", self, {HOST:0,guest:clients[guest].force})
	_loading = false
	if not ok or not is_instance_valid(_session) or not clients.has(guest):
		_error("启动失败或队友已离开。")
		return
	_playing = true
	clients[guest].stage = _waiting
	_session.offer_match()


func _left(id: int, _name: String, _live: bool) -> void:
	if id != _confirmed:
		return
	_confirmed = 0
	if _playing or _loading:
		_cancel.call_deferred()
	else:
		_start.disabled = true
		_hint.text = "队友已退出，等待重新加入…"


func _ended(_reason: String) -> void:
	_cancel.call_deferred()


func _closed(_reason: String) -> void:
	if _playing or _loading:
		_cancel.call_deferred()
	else:
		_error.call_deferred("直连已断开，请核对地址与游戏版本。")


func _error(message: String) -> void:
	_cancel()
	_last_error = message
	_page("扩展联机")
	_box.add_child(_style.call("hint", message))
	_button("返回", _cancel)


func _cancel() -> void:
	_overlay.hide()
	if is_instance_valid(_focus) and _focus.is_visible_in_tree():
		_focus.grab_focus()
	_focus = null
	if not is_instance_valid(_session):
		return
	var s := _session
	_session = null
	s.chat.disconnect(_chat)
	s.closed.disconnect(_closed)
	s.match_ended.disconnect(_ended)
	s.client_left.disconnect(_left)
	if is_instance_valid(_provider):
		_provider.call("room_close")
	_provider = null
	var hosting: bool = _net.call("is_host")
	s.stop("Room closed")
	s.host_versus = _old.host_versus
	s.max_peers = _old.max_peers
	s.watching = _old.watching
	_confirmed = 0
	_until = 0
	if _playing and hosting and _net.get("role") == 0:
		var game := get_tree().current_scene
		if is_instance_valid(game) and not game.get("_menu_backdrop") and game.get("locked"):
			game.call_deferred("_quit_to_tester_menu")
	_playing = false
