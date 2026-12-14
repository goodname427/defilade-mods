extends Node

const ACCENT := Color("73d4c2")
var _root: Control
var _entry: Button
var _panel: PanelContainer
var _local: ItemList
var _remote: ItemList
var _status: Label
var _update: Label
var _search: LineEdit
var _repo: LineEdit
var _picker: FileDialog
var _config: Dictionary
var _work := ""
var _queue_dir := ""
var _queue_process := -1
var _pending := 0
var _sequence := 0
var _polled_once := false
var _requests := {}
var _poll := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var folder: String = get_script().resource_path.get_base_dir()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("version.json")))
	if not data is Dictionary:
		return
	_config = data
	_work = ProjectSettings.globalize_path("user://defilade_manager_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	_queue_dir = _work.path_join("queue")
	if DirAccess.make_dir_recursive_absolute(_queue_dir) != OK:
		return
	_build_ui()


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 115
	add_child(layer)
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_entry = Button.new()
	_entry.name = "ModManagerEntry"
	_entry.text = "模组管理"
	_entry.add_theme_color_override("font_color", ACCENT)
	_entry.custom_minimum_size = Vector2(125, 36)
	_root.add_child(_entry)
	_entry.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_entry.offset_left = -150
	_entry.offset_right = -22
	_entry.offset_top = -59
	_entry.offset_bottom = -22
	_entry.pressed.connect(_open)
	_panel = PanelContainer.new()
	_panel.name = "ModManagerPanel"
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color("121d28")
	skin.border_color = Color("397465")
	skin.set_border_width_all(1)
	skin.set_corner_radius_all(8)
	for side: int in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		skin.set_content_margin(side, 16)
	_panel.add_theme_stylebox_override("panel", skin)
	_root.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.offset_left = -380
	_panel.offset_right = 380
	_panel.offset_top = -240
	_panel.offset_bottom = 240
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 9)
	_panel.add_child(body)
	var heading := HBoxContainer.new()
	body.add_child(heading)
	var title := Label.new()
	title.text = "模组管理"
	title.add_theme_font_size_override("font_size", 25)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	_button(heading, "关闭", _panel.hide)
	_update = Label.new()
	_update.add_theme_color_override("font_color", ACCENT)
	_update.text = "管理器 %s" % _config.version
	body.add_child(_update)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(tabs)
	var local := VBoxContainer.new()
	local.name = "本机模组"
	tabs.add_child(local)
	_local = ItemList.new()
	_local.size_flags_vertical = Control.SIZE_EXPAND_FILL
	local.add_child(_local)
	var local_actions := HBoxContainer.new()
	local.add_child(local_actions)
	_button(local_actions, "刷新", _refresh_local)
	_button(local_actions, "启用", _local_action.bind("enable"))
	_button(local_actions, "停用", _local_action.bind("disable"))
	_button(local_actions, "卸载", _local_action.bind("remove"))
	_button(local_actions, "安装 ZIP", _choose_archive)
	_button(local_actions, "安装离线合集", _queue_job.bind({"action": "library", "label": "安装离线合集"}))
	var remote := VBoxContainer.new()
	remote.name = "GitHub"
	tabs.add_child(remote)
	var criteria := HBoxContainer.new()
	remote.add_child(criteria)
	_repo = LineEdit.new()
	_repo.text = _config.repository
	_repo.custom_minimum_size.x = 245
	criteria.add_child(_repo)
	_search = LineEdit.new()
	_search.placeholder_text = "模组名或关键词"
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_submitted.connect(func(_value: String): _search_online())
	criteria.add_child(_search)
	_button(criteria, "搜索", _search_online)
	_remote = ItemList.new()
	_remote.size_flags_vertical = Control.SIZE_EXPAND_FILL
	remote.add_child(_remote)
	var remote_actions := HBoxContainer.new()
	remote.add_child(remote_actions)
	_button(remote_actions, "仅下载", _remote_action.bind(true))
	_button(remote_actions, "安装或更新模组", _remote_action.bind(false))
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.text = "安装、启停和卸载会在退出游戏后应用。"
	body.add_child(_status)
	_picker = FileDialog.new()
	_picker.access = FileDialog.ACCESS_FILESYSTEM
	_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_picker.add_filter("*.zip", "Defilade 模组包")
	_picker.file_selected.connect(func(path: String): _queue_job({"action": "archive", "path": path, "label": path.get_file()}))
	add_child(_picker)
	_panel.hide()
	_entry.hide()


func _button(parent: Control, title: String, action: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	parent.add_child(button)


func _open() -> void:
	_panel.show()
	_refresh_local()


func _process(delta: float) -> void:
	if not is_instance_valid(_entry):
		return
	_poll += delta
	if _poll < 0.25:
		return
	_poll = 0.0
	var game := get_tree().current_scene
	var menu := is_instance_valid(game) and game.has_method("net_build_match") and is_instance_valid(game.get("tester_menu"))
	_entry.visible = menu
	if not menu:
		_panel.hide()
	elif not _polled_once:
		_polled_once = true
		_request("version", {"action": "search", "query": "defilade_manager"})
	for id: String in _requests.keys():
		var record: Array = _requests[id]
		if FileAccess.file_exists(record[1]):
			var response: Variant = JSON.parse_string(FileAccess.get_file_as_string(record[1]))
			if response is Dictionary:
				_complete(record[0], response)
			DirAccess.remove_absolute(record[1])
			DirAccess.remove_absolute(record[2])
			_requests.erase(id)
		elif not OS.is_process_running(record[3]):
			DirAccess.remove_absolute(record[2])
			_requests.erase(id)
			if record[0] != "version":
				_status.text = "模组管理脚本未返回结果。"


func _refresh_local() -> void:
	_request("local", {"action": "list"})


func _search_online() -> void:
	_status.text = "正在查找发行包…"
	_request("remote", {"action": "search", "query": _search.text.strip_edges(), "repository": _repo.text.strip_edges()})


func _selected(list: ItemList) -> Dictionary:
	var selected := list.get_selected_items()
	return {} if selected.is_empty() else list.get_item_metadata(selected[0])


func _local_action(action: String) -> void:
	var item := _selected(_local)
	if item.is_empty():
		_status.text = "先选一个本机模组。"
		return
	_queue_job({"action": action, "id": item.id, "label": item.title})


func _remote_action(download: bool) -> void:
	var item := _selected(_remote)
	if item.is_empty():
		_status.text = "先选一个发行包。"
		return
	if item.id == "defilade_manager" and not download:
		_status.text = "更新管理器请先退出游戏，再运行 Update Manager.cmd。"
		return
	var job := {"action": "download" if download else "release", "id": item.id, "version": item.version,
		"repository": item.repository, "query": item.id, "label": "%s %s" % [item.id, item.version]}
	if download:
		_status.text = "正在下载并校验…"
		_request("download", job)
	else:
		_queue_job(job)


func _choose_archive() -> void:
	_picker.popup_centered_ratio(0.7)


func _request(kind: String, task: Dictionary) -> void:
	_sequence += 1
	var id := str(_sequence)
	var input := _work.path_join(id + ".request.json")
	var reply := _work.path_join(id + ".reply.json")
	if not _write_json(input, task):
		_status.text = "写入管理请求失败。"
		return
	var pid := _launch(["-Mode", "Read", "-Request", input, "-Reply", reply])
	if pid <= 0:
		_status.text = "模组管理脚本未能启动。"
		return
	_requests[id] = [kind, reply, input, pid]


func _queue_job(task: Dictionary) -> void:
	var network := load("res://scripts/core/net.gd") as Script
	if network != null and int(network.get("role")) != int(network.get_script_constant_map().Role.OFF):
		_status.text = "退出联机房间后再修改模组。"
		return
	_sequence += 1
	var path := _queue_dir.path_join("job-%010d.json" % _sequence)
	if not _write_json(path, task):
		_status.text = "无法保存模组操作。"
		return
	if _queue_process <= 0 or not OS.is_process_running(_queue_process):
		_queue_process = _launch(["-Mode", "Queue", "-Queue", _queue_dir, "-GamePid", str(OS.get_process_id())])
	if _queue_process <= 0:
		DirAccess.remove_absolute(path)
		_status.text = "模组管理脚本未能启动。"
		return
	_pending += 1
	_status.text = "已排队 %d 项。退出游戏后应用，重开可查看结果。" % _pending


func _launch(extra: Array) -> int:
	var shell := OS.get_environment("SystemRoot").path_join("System32/WindowsPowerShell/v1.0/powershell.exe")
	var folder: String = get_script().resource_path.get_base_dir()
	var arguments := PackedStringArray(["-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden", "-ExecutionPolicy", "Bypass",
		"-File", folder.path_join("GameBridge.ps1"), "-GamePath", OS.get_executable_path().get_base_dir()])
	arguments.append_array(PackedStringArray(extra))
	return OS.create_process(shell, arguments, false)


func _write_json(path: String, value: Dictionary) -> bool:
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(value))
	file.close()
	return DirAccess.rename_absolute(path + ".tmp", path) == OK


func _complete(kind: String, response: Dictionary) -> void:
	if not response.ok:
		if kind != "version":
			_status.text = String(response.error).left(300)
		return
	var data: Variant = response.data
	match kind:
		"local":
			_local.clear()
			for row: Dictionary in data.get("mods", []):
				var index := _local.add_item("%s  %s  ·  %s" % [row.title, row.version, "启用" if row.enabled else "停用"])
				_local.set_item_metadata(index, row)
			var last: Variant = data.get("last")
			if _pending == 0 and last is Dictionary and not last.get("results", []).is_empty():
				var failed: Array = last.results.filter(func(row: Dictionary): return not row.ok)
				_status.text = "上次已应用 %d 项操作。" % last.results.size() if failed.is_empty() else "上次有操作未完成：%s" % str(failed[0].error).left(180)
		"remote":
			_remote.clear()
			for row: Dictionary in data:
				var index := _remote.add_item("%s  %s" % [row.id, row.version])
				_remote.set_item_metadata(index, row)
			_status.text = "从 GitHub 找到 %d 个发行包。" % _remote.item_count
		"version":
			for row: Dictionary in data:
				if row.id == "defilade_manager" and _newer(row.version, _config.version):
					_update.text = "管理器 %s 可用。退出游戏后运行 Update Manager.cmd。" % row.version
					_entry.text = "模组管理 · 有更新"
		"download":
			_status.text = "已下载并校验：%s" % data


func _newer(candidate: String, installed: String) -> bool:
	var a := candidate.split(".")
	var b := installed.split(".")
	for i in mini(a.size(), b.size()):
		if int(a[i]) != int(b[i]):
			return int(a[i]) > int(b[i])
	return false
