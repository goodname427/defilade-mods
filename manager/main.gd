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
var _catalog_count: Label
var _details: Label
var _remote_buttons: Array[Button] = []
var _catalog: Array[Dictionary] = []
var _catalog_repository := ""
var _catalog_pending := false
var _catalog_synced := false
var _installed := {}
var _local_loaded := false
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
	var remote := VBoxContainer.new()
	remote.name = "全部模组"
	tabs.add_child(remote)
	var criteria := HBoxContainer.new()
	remote.add_child(criteria)
	_repo = LineEdit.new()
	_repo.text = _config.repository
	_repo.custom_minimum_size.x = 245
	_repo.text_submitted.connect(func(_value: String): _refresh_catalog())
	criteria.add_child(_repo)
	_search = LineEdit.new()
	_search.placeholder_text = "筛选模组名称或说明"
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_changed.connect(func(_value: String): _render_catalog())
	criteria.add_child(_search)
	_button(criteria, "刷新目录", _refresh_catalog)
	_catalog_count = Label.new()
	remote.add_child(_catalog_count)
	_remote = ItemList.new()
	_remote.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_remote.item_selected.connect(func(_index: int): _update_catalog_details())
	remote.add_child(_remote)
	_details = Label.new()
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	remote.add_child(_details)
	var remote_actions := HBoxContainer.new()
	remote.add_child(remote_actions)
	_remote_buttons.append(_button(remote_actions, "仅下载", _remote_action.bind(true)))
	_remote_buttons.append(_button(remote_actions, "安装或更新模组", _remote_action.bind(false)))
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
	tabs.set_tab_title(0, "全部模组")
	tabs.set_tab_title(1, "本机模组")
	tabs.current_tab = 0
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


func _button(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _open() -> void:
	_panel.show()
	_refresh_local()
	_refresh_catalog()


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
				if record[0] == "remote":
					_finish_catalog_refresh()
				_status.text = "模组管理脚本未返回结果。"


func _refresh_local() -> void:
	_request("local", {"action": "list"})


func _refresh_catalog() -> void:
	if _catalog_pending:
		return
	var repository := _repo.text.strip_edges()
	if _catalog_repository != repository:
		_catalog_repository = repository
		_catalog.clear()
		_catalog_synced = false
		var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(_catalog_cache_path())) if FileAccess.file_exists(_catalog_cache_path()) else null
		if saved is Dictionary and saved.get("rows") is Array:
			for row: Variant in saved.rows:
				if row is Dictionary and row.has("id") and row.has("version"):
					_catalog.append(row)
	_catalog_pending = _request("remote", {"action": "search", "repository": repository})
	_repo.editable = not _catalog_pending
	_render_catalog()


func _catalog_cache_path() -> String:
	return "user://defilade_catalog_%s.json" % _catalog_repository.to_lower().sha256_text()


func _finish_catalog_refresh() -> void:
	_catalog_pending = false
	_repo.editable = true
	_render_catalog()


func _render_catalog() -> void:
	var selected_id: String = _selected(_remote).get("id", "")
	var filter := _search.text.strip_edges()
	_remote.clear()
	var selected_index := -1
	for row: Dictionary in _catalog:
		var id: String = row.id
		var title: String = row.get("title", id)
		if not filter.is_empty() and not (title + " " + id + " " + str(row.get("description", ""))).containsn(filter):
			continue
		var local: Dictionary = _installed.get(id, {})
		var state := "未安装" if _local_loaded else "查询本机状态…"
		if not local.is_empty():
			state = "已启用" if local.enabled else "已停用"
			if not str(local.version).is_empty() and _newer(row.version, local.version):
				state += " · 有更新"
		var index := _remote.add_item("%s  %s  ·  %s" % [title, row.version, state])
		_remote.set_item_metadata(index, row)
		if id == selected_id:
			selected_index = index
	if _remote.item_count > 0:
		_remote.select(maxi(0, selected_index))
		_remote.ensure_current_is_visible()
	var sync := "同步中…" if _catalog_pending else "已同步"
	if not _catalog_pending and not _catalog_synced:
		sync = "尚未同步" if _catalog.is_empty() else "上次同步的目录"
	_catalog_count.text = "%d / %d 个模组  ·  %s" % [_remote.item_count, _catalog.size(), sync]
	_update_catalog_details()


func _update_catalog_details() -> void:
	var item := _selected(_remote)
	var available := int(item.get("asset_id", 0)) > 0
	for button: Button in _remote_buttons:
		button.disabled = not available
	if item.is_empty():
		if not _catalog.is_empty():
			_details.text = "没有符合条件的模组。"
		elif _catalog_synced:
			_details.text = "该仓库暂无可安装的模组。"
		else:
			_details.text = "正在加载目录…" if _catalog_pending else "刷新目录以浏览模组。"
	else:
		var description: String = item.get("description", "")
		_details.text = str(item.id) if description.is_empty() else "%s  ·  %s" % [item.id, description]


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
	if int(item.get("asset_id", 0)) <= 0:
		_status.text = "请先刷新目录，再下载或安装模组。"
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


func _request(kind: String, task: Dictionary) -> bool:
	_sequence += 1
	var id := str(_sequence)
	var input := _work.path_join(id + ".request.json")
	var reply := _work.path_join(id + ".reply.json")
	if not _write_json(input, task):
		_status.text = "写入管理请求失败。"
		return false
	var pid := _launch(["-Mode", "Read", "-Request", input, "-Reply", reply])
	if pid <= 0:
		_status.text = "模组管理脚本未能启动。"
		return false
	_requests[id] = [kind, reply, input, pid]
	return true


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
		if kind == "remote":
			_finish_catalog_refresh()
		if kind != "version":
			_status.text = String(response.error).left(300)
		return
	var data: Variant = response.data
	match kind:
		"local":
			_local_loaded = true
			_local.clear()
			_installed.clear()
			for row: Dictionary in data.get("mods", []):
				_installed[row.id] = row
				var index := _local.add_item("%s  %s  ·  %s" % [row.title, row.version, "启用" if row.enabled else "停用"])
				_local.set_item_metadata(index, row)
			_render_catalog()
			var last: Variant = data.get("last")
			if _pending == 0 and last is Dictionary and not last.get("results", []).is_empty():
				var failed: Array = last.results.filter(func(row: Dictionary): return not row.ok)
				_status.text = "上次已应用 %d 项操作。" % last.results.size() if failed.is_empty() else "上次有操作未完成：%s" % str(failed[0].error).left(180)
		"remote":
			_catalog.clear()
			for row: Dictionary in data:
				if row.id == "defilade_manager":
					continue
				_catalog.append(row)
			_write_json(_catalog_cache_path(), {"rows": _catalog})
			_catalog_synced = true
			_finish_catalog_refresh()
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
