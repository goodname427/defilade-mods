extends Node

var _root: Control
var _entry: Button
var _panel: PanelContainer
var _menu: CanvasLayer
var _menu_style: Script
var _local: ItemList
var _remote: ItemList
var _status: Label
var _update: Label
var _manager_update_button: Button
var _manager_available_version := ""
var _manager_written_version := ""
var _version_pending := false
var _search: LineEdit
var _repo: LineEdit
var _catalog_count: Label
var _build_hash := ""
var _versions: OptionButton
var _archive_ids: CheckButton
var _releases := {}
var _picks := {}
var _unlisted := {}
var _show_unlisted: CheckButton
var _toggle_listing: Button
var _details: RichTextLabel
var _remote_buttons: Array[Button] = []
var _local_buttons: Array[Button] = []
var _catalog: Array[Dictionary] = []
var _catalog_repository := ""
var _catalog_pending := false
var _catalog_synced := false
var _startup_rows: Array = []
var _startup_time := -1
var _waiting_for_version := false
var _snapshot := false
var _installed := {}
var _local_loaded := false
var _picker: FileDialog
var _config: Dictionary
var _work := ""
var _operation: AcceptDialog
var _operation_title: Label
var _operation_bar: ProgressBar
var _operation_status: Label
var _progress_data := {}
var _progress_raw := ""
var _progress_updated_at := 0
var _busy := false
var _quit_enabled := true
var _restart_required := {}
var _descriptions := {}
var _info_requests := {}
var _info_failed := {}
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
	if DirAccess.make_dir_recursive_absolute(_work) != OK:
		return
	_menu_style = load("res://scripts/ui/menu_style.gd") as Script
	_build_ui()


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 115
	add_child(layer)
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = PanelContainer.new()
	_panel.name = "ModManagerPanel"
	if _menu_style != null:
		_menu_style.call("pane_panel", _panel, 16.0)
	_root.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.resized.connect(_layout_page)
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	_panel.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 9)
	scroll.add_child(body)
	var heading := HBoxContainer.new()
	body.add_child(heading)
	var title: Label = _menu_style.call("heading", "模组管理") if _menu_style != null else Label.new()
	title.text = "模组管理"
	title.add_theme_font_size_override("font_size", 25)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	_button(heading, "返回", _close)
	var updates := HBoxContainer.new()
	body.add_child(updates)
	_update = Label.new()
	if _menu_style != null:
		_update.add_theme_color_override("font_color", _menu_style.get_script_constant_map().get("ACCENT", Color.WHITE))
	_update.text = "管理器 %s" % _config.version
	_update.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	updates.add_child(_update)
	_manager_update_button = _button(updates, "检查管理器更新", _manager_update_pressed)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(tabs)
	var remote := VBoxContainer.new()
	remote.name = "全部模组"
	tabs.add_child(remote)
	var criteria := HFlowContainer.new()
	remote.add_child(criteria)
	_repo = _menu_style.call("field", "发布仓库", 245.0) as LineEdit if _menu_style != null else LineEdit.new()
	_repo.text = _config.repository
	_repo.custom_minimum_size.x = 245
	_repo.text_submitted.connect(func(_value: String): _refresh_catalog())
	criteria.add_child(_repo)
	_search = _menu_style.call("field", "筛选模组名称或说明", 0.0) as LineEdit if _menu_style != null else LineEdit.new()
	_search.placeholder_text = "筛选模组名称或说明"
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_changed.connect(func(_value: String): _render_catalog())
	criteria.add_child(_search)
	_button(criteria, "刷新目录", _refresh_catalog)
	_show_unlisted = CheckButton.new()
	_show_unlisted.text = "本机已下架"
	_show_unlisted.toggled.connect(func(_on: bool): _render_catalog())
	criteria.add_child(_show_unlisted)
	_archive_ids = CheckButton.new()
	_archive_ids.text = "已合并旧包"
	_archive_ids.toggled.connect(func(_on: bool): _render_catalog())
	criteria.add_child(_archive_ids)
	_catalog_count = Label.new()
	remote.add_child(_catalog_count)
	_remote = ItemList.new()
	_remote.select_mode = ItemList.SELECT_MULTI
	_remote.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_remote.custom_minimum_size.y = 135.0
	_remote.multi_selected.connect(func(_index: int, _selected_now: bool): _update_catalog_details())
	remote.add_child(_remote)
	_versions = OptionButton.new()
	_versions.fit_to_longest_item = false
	_versions.hide()
	_versions.item_selected.connect(_pick_version)
	remote.add_child(_versions)
	_details = RichTextLabel.new()
	_details.custom_minimum_size.y = 90
	remote.add_child(_details)
	var remote_actions := HFlowContainer.new()
	remote.add_child(remote_actions)
	_button(remote_actions, "全选结果", _select_all.bind(_remote))
	_toggle_listing = _button(remote_actions, "本机下架", _change_listing)
	_toggle_listing.tooltip_text = "只改变本机目录。可在「本机已下架」中恢复，已安装的模组保持原状。"
	_remote_buttons.append(_button(remote_actions, "仅下载", _remote_action.bind(true)))
	_remote_buttons.append(_button(remote_actions, "安装或更新模组", _remote_action.bind(false)))
	var local := VBoxContainer.new()
	local.name = "本机模组"
	tabs.add_child(local)
	_local = ItemList.new()
	_local.select_mode = ItemList.SELECT_MULTI
	_local.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_local.custom_minimum_size.y = 135.0
	_local.multi_selected.connect(func(_index: int, _selected_now: bool): _update_local_buttons())
	local.add_child(_local)
	var local_actions := HFlowContainer.new()
	local.add_child(local_actions)
	_button(local_actions, "刷新", _refresh_local)
	_button(local_actions, "全选", _select_all.bind(_local))
	_local_buttons.append(_button(local_actions, "启用", _local_action.bind("enable")))
	_local_buttons.append(_button(local_actions, "停用", _local_action.bind("disable")))
	_local_buttons.append(_button(local_actions, "卸载", _local_action.bind("remove")))
	_button(local_actions, "安装 ZIP", _choose_archive)
	tabs.set_tab_title(0, "全部模组")
	tabs.set_tab_title(1, "本机模组")
	tabs.current_tab = 0
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.text = "Ctrl 多选，Shift 连选。操作完成后会提示生效状态。"
	body.add_child(_status)
	_picker = FileDialog.new()
	_picker.access = FileDialog.ACCESS_FILESYSTEM
	_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	_picker.add_filter("*.zip", "Defilade 模组包")
	_picker.files_selected.connect(func(paths: PackedStringArray): _start_operation({"action": "archive", "paths": Array(paths)}))
	add_child(_picker)
	_operation = AcceptDialog.new()
	_operation.title = "正在处理模组"
	_operation.dialog_close_on_escape = false
	_operation.exclusive = true
	_operation.transient = true
	_operation.borderless = true
	add_child(_operation)
	_operation.get_ok_button().hide()
	_operation.get_label().hide()
	var progress_box := VBoxContainer.new()
	progress_box.add_theme_constant_override("separation", 10)
	progress_box.custom_minimum_size.x = 400
	_operation.add_child(progress_box)
	_operation_title = Label.new()
	_operation_title.add_theme_font_size_override("font_size", 18)
	_operation_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	progress_box.add_child(_operation_title)
	_operation_bar = ProgressBar.new()
	_operation_bar.show_percentage = false
	_operation_bar.custom_minimum_size.y = 18
	progress_box.add_child(_operation_bar)
	_operation_status = Label.new()
	_operation_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	progress_box.add_child(_operation_status)
	_update_local_buttons()
	_panel.hide()


func _button(parent: Control, title: String, action: Callable) -> Button:
	var button: Button = _menu_style.call("item", title, 0.0, true) if _menu_style != null else Button.new()
	button.text = title
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _open() -> void:
	if not is_instance_valid(_menu):
		return
	_menu.get("_main_page").hide()
	_layout_page()
	_panel.show()
	if _manager_written_version.is_empty():
		_refresh_local()
		_refresh_catalog(true)


func _close() -> void:
	_panel.hide()
	if is_instance_valid(_menu):
		_menu.call("_show_page", false)
	if is_instance_valid(_entry):
		_entry.grab_focus()


func _layout_page() -> void:
	var home := _menu.get("_main_page") as Control if is_instance_valid(_menu) else null
	var origin := home.get_global_rect().position if is_instance_valid(home) else Vector2(32.0, 120.0)
	origin.y = minf(origin.y, _root.size.y * 0.36)
	_panel.offset_left = origin.x
	_panel.offset_top = origin.y
	_panel.offset_right = -maxf(24.0, _root.size.x - origin.x - 940.0)
	_panel.offset_bottom = -32.0


func _input(event: InputEvent) -> void:
	if is_instance_valid(_panel) and _panel.visible and not _busy and event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not is_instance_valid(_root):
		return
	_poll += delta
	if _poll < 0.25:
		return
	_poll = 0.0
	var game := get_tree().current_scene
	var menu := game.get("tester_menu") as CanvasLayer if is_instance_valid(game) and game.has_method("net_build_match") else null
	if not is_instance_valid(menu):
		_panel.hide()
	else:
		if menu != _menu:
			_menu = menu
			var home := menu.get("_main_page") as VBoxContainer
			menu.call("_make_button", home, "模组管理", _open)
			_entry = home.get_child(-1) as Button
			_entry.name = "ModManagerEntry"
			_refresh_entry()
			for item in home.get_children():
				if item is Button and item.pressed.is_connected(Callable(menu, "_open_options")):
					home.move_child(_entry, item.get_index() + 1)
					break
			_layout_page()
		if not _polled_once:
			_polled_once = true
			_request("build", {"action": "build"})
			_check_manager_version()
	for id: String in _requests.keys():
		var record: Array = _requests[id]
		var running := OS.is_process_running(record[3])
		var progress_path: String = record[1] + ".progress.json"
		if FileAccess.file_exists(record[1]):
			var response: Variant = JSON.parse_string(FileAccess.get_file_as_string(record[1]))
			if response is Dictionary:
				_complete(record[0], response, record[4])
			else:
				_complete(record[0], {"ok": false, "error": "管理脚本返回了无效结果。"}, record[4])
			DirAccess.remove_absolute(record[1])
			DirAccess.remove_absolute(record[2])
			if FileAccess.file_exists(progress_path):
				DirAccess.remove_absolute(progress_path)
			_requests.erase(id)
		elif not running:
			DirAccess.remove_absolute(record[2])
			if FileAccess.file_exists(progress_path):
				DirAccess.remove_absolute(progress_path)
			_requests.erase(id)
			_complete(record[0], {"ok": false, "error": "模组管理脚本未返回结果。"}, record[4])
		elif record[0] in ["apply", "download", "manager-update"]:
			_update_operation_progress(progress_path)


func _manager_update_pressed() -> void:
	if _busy or _version_pending or not _manager_written_version.is_empty():
		return
	if _manager_available_version.is_empty():
		_check_manager_version(true)
	else:
		_start_operation({"action": "update-manager", "version": _manager_available_version})


func _check_manager_version(manual := false) -> void:
	if _version_pending or not _manager_written_version.is_empty():
		return
	_version_pending = _request("version", {"action": "search"}, "manual" if manual else "")
	_update_manager_button()


func _update_manager_button() -> void:
	_manager_update_button.disabled = _busy or _version_pending or not _manager_written_version.is_empty()
	if not _manager_written_version.is_empty():
		_manager_update_button.text = "重启后生效"
	elif _version_pending:
		_manager_update_button.text = "正在检查…"
	elif not _manager_available_version.is_empty():
		_manager_update_button.text = "更新管理器"
	else:
		_manager_update_button.text = "检查管理器更新"


func _refresh_local() -> void:
	_request("local", {"action": "list"})


func _refresh_catalog(reuse_startup := false) -> void:
	if _catalog_pending or not _manager_written_version.is_empty():
		return
	var repository := _repo.text.strip_edges()
	if _catalog_repository != repository:
		_picks.clear()
		_catalog_repository = repository
		_catalog.clear()
		_catalog_synced = false
		_show_unlisted.set_pressed_no_signal(false)
		_unlisted.clear()
		if FileAccess.file_exists(_listing_path()):
			var hidden: Variant = JSON.parse_string(FileAccess.get_file_as_string(_listing_path()))
			if hidden is Dictionary:
				_unlisted = hidden
		var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(_catalog_cache_path())) if FileAccess.file_exists(_catalog_cache_path()) else null
		if saved is Dictionary and saved.get("rows") is Array:
			for row: Variant in saved.rows:
				if row is Dictionary and row.has("id") and row.has("version"):
					_catalog.append(row)
		if _catalog.is_empty() and repository.to_lower() == str(_config.repository).to_lower():
			for row: Dictionary in _config.get("offline", []):
				_catalog.append(row)
	# The version check already reads every release. Share it when opening the default list.
	if reuse_startup and repository.to_lower() == str(_config.repository).to_lower():
		if _version_pending:
			_waiting_for_version = true
			_catalog_pending = true
			_repo.editable = false
			_render_catalog()
			return
		if _startup_time >= 0 and Time.get_ticks_msec() - _startup_time < 120000:
			_complete("remote", {"ok": true, "data": _startup_rows})
			return
	_catalog_pending = _request("remote", {"action": "search", "repository": repository})
	_repo.editable = not _catalog_pending
	_render_catalog()


func _catalog_cache_path() -> String:
	return "user://defilade_versions_%s.json" % _catalog_repository.to_lower().sha256_text()


func _listing_path() -> String:
	return "user://defilade_unlisted_%s.json" % _catalog_repository.to_lower().sha256_text()


func _change_listing() -> void:
	if _busy or _catalog_repository.is_empty() or _catalog_pending:
		return
	var updated := _unlisted.duplicate()
	var restore := _show_unlisted.button_pressed
	var selected := _selected_ids(_remote)
	if selected.is_empty():
		return
	for id in selected:
		if restore:
			updated.erase(id)
		else:
			updated[id] = true
	if not _write_json(_listing_path(), updated):
		_status.text = "保存本机目录设置失败。"
		return
	_unlisted = updated
	_render_catalog()
	_status.text = "已恢复 %d 个模组。" % selected.size() if restore else "已在本机下架 %d 个模组。已安装的模组不受影响。" % selected.size()


func _finish_catalog_refresh() -> void:
	_catalog_pending = false
	_repo.editable = true
	_render_catalog()


func _build_name(hash_text: String) -> String:
	if hash_text.is_empty():
		return "正在核对游戏版本…"
	return _config.builds.get(hash_text, "SHA-256 " + hash_text.left(12))


func _supports(row: Dictionary) -> String:
	var names := PackedStringArray()
	for hash_text: String in row.get("builds", []):
		names.append(_build_name(hash_text))
	return "未标明适配版本" if names.is_empty() else "适配 " + " / ".join(names)


func _compatible(row: Dictionary) -> bool:
	return not _build_hash.is_empty() and _build_hash in row.get("builds", [])


func _retired(id: String) -> bool:
	return _catalog_repository.to_lower() == str(_config.repository).to_lower() and _config.get("merged", {}).has(id)


func _pick_version(index: int) -> void:
	var choice: Dictionary = _versions.get_item_metadata(index)
	_picks[choice.id] = choice.asset_id
	_render_catalog()


func _render_catalog() -> void:
	var selected_ids := _selected_ids(_remote)
	var filter := _search.text.strip_edges()
	_remote.clear()
	var hidden := 0
	var installable := 0
	var total := 0
	_releases.clear()
	for release: Dictionary in _catalog:
		if _retired(release.id) != _archive_ids.button_pressed:
			continue
		if not _releases.has(release.id):
			_releases[release.id] = []
		_releases[release.id].append(release)
	for id: String in _releases:
		var versions: Array = _releases[id]
		var row: Dictionary = versions[0]
		for candidate: Dictionary in versions:
			if _picks.get(id) == candidate.asset_id:
				row = candidate
				break
			if not _compatible(row) and _compatible(candidate):
				row = candidate
		var unlisted := _unlisted.has(id)
		hidden += int(unlisted)
		if unlisted != _show_unlisted.button_pressed:
			continue
		total += 1
		var info: Dictionary = _descriptions.get(row.get("info_digest", ""), {})
		var title: String = info.get("title", row.get("title", id))
		var terms := "%s %s %s %s" % [title, id, info.get("description", row.get("description", "")), " ".join(info.get("authors", []))]
		if not filter.is_empty() and not terms.containsn(filter):
			continue
		var local: Dictionary = _installed.get(id, {})
		var state := "未安装" if _local_loaded else "查询本机状态…"
		if not local.is_empty():
			state = "已启用" if local.enabled else "已停用"
			if not str(local.version).is_empty() and _newer(row.version, local.version):
				state += " · 有更新"
		if _restart_required.has(id):
			state += " · 待重启"
		if _retired(id) or not _compatible(row):
			state = "仅下载"
		else:
			installable += 1
			if not local.is_empty() and _newer(str(local.version), row.version) and _picks.has(id):
				state = "将回退至所选版本"
		var index := _remote.add_item("%s  %s  ·  %s  ·  %s" % [title, row.version, _supports(row), state])
		_remote.set_item_metadata(index, row)
		if selected_ids.has(id):
			_remote.select(index, false)
	var sync := "同步中…" if _catalog_pending else "已同步"
	if _catalog_synced and _snapshot and not _catalog_pending:
		sync = "备用目录"
	if not _catalog_pending and not _catalog_synced:
		sync = "尚未同步" if _catalog.is_empty() else "本机目录"
	_show_unlisted.text = "本机已下架 (%d)" % hidden
	_catalog_count.text = "当前游戏 %s  ·  显示 %d / %d  ·  可安装 %d  ·  %s" % [_build_name(_build_hash), _remote.item_count, total, installable, sync]
	_update_catalog_details()


func _update_catalog_details() -> void:
	var items := _selected(_remote)
	_toggle_listing.text = "恢复上架" if _show_unlisted.button_pressed else "本机下架"
	_toggle_listing.disabled = items.is_empty() or _busy or _catalog_pending or not _manager_written_version.is_empty()
	var available := not items.is_empty() and not _show_unlisted.button_pressed
	for item: Dictionary in items:
		available = available and int(item.get("asset_id", 0)) > 0
	for button: Button in _remote_buttons:
		button.disabled = _busy or not available or not _manager_written_version.is_empty()
	var can_install := available
	for item: Dictionary in items:
		if not _compatible(item) or _retired(item.id):
			can_install = false
	_remote_buttons[1].disabled = _remote_buttons[1].disabled or not can_install
	_remote_buttons[1].tooltip_text = "" if can_install else "未适配当前游戏或已合并的包只能下载"
	_versions.clear()
	_versions.visible = items.size() == 1
	if _versions.visible:
		for choice: Dictionary in _releases[items[0].id]:
			var text := "版本 %s  ·  %s  ·  %s" % [choice.version, _supports(choice), choice.tag]
			if not _compatible(choice) or _retired(choice.id):
				text += "  ·  仅下载"
			_versions.add_item(text)
			var index := _versions.item_count - 1
			_versions.set_item_metadata(index, choice)
			if choice.asset_id == items[0].asset_id:
				_versions.select(index)
		_versions.disabled = _busy
	if items.size() > 1:
		_details.text = "已选 %d 个模组。单选可查看作者、版本和说明。" % items.size()
	elif items.is_empty():
		if _remote.item_count > 0:
			_details.text = "单选模组可切换历史版本。仅下载的版本不适配当前游戏或已被合并。"
		elif _show_unlisted.button_pressed:
			_details.text = "没有符合条件的已下架模组。关闭「本机已下架」可返回目录。"
		elif not _catalog.is_empty():
			_details.text = "没有符合条件的模组。"
		elif _catalog_synced:
			_details.text = "该仓库暂无可安装的模组。"
		else:
			_details.text = "正在加载目录…" if _catalog_pending else "刷新目录以浏览模组。"
	else:
		var item := items[0]
		var key: String = str(item.get("info_digest", "") if item.get("info_digest") else "")
		var info: Dictionary = _descriptions.get(key, {})
		var author := "、".join(info.get("authors", []))
		var title: String = info.get("title", item.get("title", item.id))
		var description: String = info.get("description", item.get("description", ""))
		if not key.is_empty() and not _descriptions.has(key):
			if _manager_written_version.is_empty() and not _info_requests.has(key) and not _info_failed.has(key):
				if _request("info", {"action": "info", "asset": item}, key):
					_info_requests[key] = true
				else:
					_info_failed[key] = true
			if description.is_empty():
				description = "说明加载失败，可刷新重试。" if _info_failed.has(key) else "正在读取发布说明…"
		var version := "%s  %s" % [title, item.version]
		if not author.is_empty():
			version += "  ·  作者 %s" % author
		elif not str(info.get("maintainer", "")).is_empty():
			version += "  ·  维护者 %s" % info.maintainer
		if info.get("hot_reload", false):
			version += "  ·  支持热重载"
		_details.text = "%s\n%s" % [version, description if not description.is_empty() else "发布者未提供说明。"]


func _selected(list: ItemList) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for index: int in list.get_selected_items():
		rows.append(list.get_item_metadata(index))
	return rows


func _selected_ids(list: ItemList) -> Dictionary:
	var ids := {}
	for row: Dictionary in _selected(list):
		ids[row.id] = true
	return ids


func _select_all(list: ItemList) -> void:
	for index: int in list.item_count:
		list.select(index, false)
	_update_catalog_details()
	_update_local_buttons()


func _update_local_buttons() -> void:
	var disabled := _busy or _local.get_selected_items().is_empty() or not _manager_written_version.is_empty()
	for button: Button in _local_buttons:
		button.disabled = disabled
	for item: Dictionary in _selected(_local):
		if not _compatible(item):
			_local_buttons[0].disabled = true


func _local_action(action: String) -> void:
	var ids := _selected_ids(_local).keys()
	if not ids.is_empty():
		_start_operation({"action": action, "ids": ids})


func _remote_action(download: bool) -> void:
	if _show_unlisted.button_pressed:
		return
	var items := _selected(_remote).duplicate(true)
	for item: Dictionary in items:
		if not download and (not _compatible(item) or _retired(item.id)):
			_status.text = "选中的模组包含仅可下载的版本。"
			return
		item["explicit_version"] = _picks.get(item.id) == item.asset_id
	if not items.is_empty():
		_start_operation({"action": "download" if download else "release", "assets": items})


func _choose_archive() -> void:
	if _manager_written_version.is_empty():
		_picker.popup_centered_ratio(0.7)


func _request(kind: String, task: Dictionary, context := "") -> bool:
	if not _manager_written_version.is_empty():
		return false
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
	_requests[id] = [kind, reply, input, pid, context]
	return true


func _start_operation(task: Dictionary) -> void:
	if _busy:
		return
	if not _manager_written_version.is_empty():
		_status.text = "新版管理器已安装。重新启动游戏后继续管理模组。"
		return
	var network := load("res://scripts/core/net.gd") as Script
	if task.action != "download":
		var game := get_tree().current_scene
		if not is_instance_valid(game) or not game.has_method("net_build_match") or not is_instance_valid(game.get("tester_menu")):
			_status.text = "返回主菜单后再修改模组。"
			return
		if network != null and int(network.get("role")) != int(network.get_script_constant_map().Role.OFF):
			_status.text = "退出联机房间后再修改模组。"
			return
	var kind := "apply"
	match task.action:
		"download": kind = "download"
		"update-manager": kind = "manager-update"
	if not _request(kind, task):
		return
	_busy = true
	_quit_enabled = get_tree().auto_accept_quit
	get_tree().auto_accept_quit = false
	_progress_data.clear()
	_progress_raw = ""
	_progress_updated_at = Time.get_ticks_msec()
	_operation_title.text = "正在处理模组"
	if kind == "manager-update":
		_operation_title.text = "正在更新管理器"
	elif task.action in ["download", "release"] and task.assets.size() == 1:
		var item: Dictionary = task.assets[0]
		_operation_title.text = item.get("title", item.id)
	_operation_bar.indeterminate = true
	_operation_bar.value = 0
	_operation_status.text = "正在确认 GitHub 版本…" if kind == "manager-update" else "正在准备操作…"
	_operation.popup_centered(Vector2i(450, 126))
	_update_manager_button()
	_update_local_buttons()
	_update_catalog_details()


func _update_operation_progress(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	var raw := ""
	if file != null:
		raw = file.get_as_text()
		file.close()
	if not raw.is_empty() and raw != _progress_raw:
		var sample: Variant = JSON.parse_string(raw)
		if sample is Dictionary:
			_progress_raw = raw
			_progress_data = sample
			_progress_updated_at = Time.get_ticks_msec()
	if _progress_data.is_empty():
		return
	var phase: String = _progress_data.get("phase", "")
	var title := str(_progress_data.get("title", "")) if _progress_data.get("title") else "正在处理模组"
	var count := int(_progress_data.get("count", 0))
	if count > 1:
		title = "%d / %d  ·  %s" % [int(_progress_data.index), count, title]
	_operation_title.text = title
	var received := int(_progress_data.get("received", 0))
	var total := int(_progress_data.get("total", 0))
	_operation_bar.indeterminate = phase != "downloading" or total <= 0
	var elapsed := Time.get_ticks_msec() - _progress_updated_at
	var attempt := int(_progress_data.get("attempt", 1))
	match phase:
		"connecting":
			_operation_status.text = "正在连接下载服务器…" if attempt == 1 else "正在重连 · 第 %d / 3 次尝试" % attempt
		"retrying":
			_operation_status.text = "下载中断，正在重试 · 第 %d / 3 次尝试" % attempt
		"downloading":
			var size := String.humanize_size(received)
			if total > 0:
				_operation_bar.value = clampf(100.0 * float(received) / float(total), 0.0, 100.0)
				size += " / %s  ·  %d%%" % [String.humanize_size(total), int(_operation_bar.value)]
			_operation_status.text = ("等待服务器继续发送数据…  " if elapsed > 3500 else "正在下载  ") + size
		"verifying":
			_operation_status.text = "下载完成，正在校验文件…"
		"unpacking":
			_operation_status.text = "正在解包并检查模组文件…"
		"preparing":
			_operation_status.text = "正在检查依赖和安装顺序…"
		"installing":
			_operation_status.text = "正在写入游戏目录…"
		"saving":
			_operation_status.text = "校验通过，正在保存模组包…"


func _launch(extra: Array) -> int:
	var shell := OS.get_environment("SystemRoot").path_join("System32/WindowsPowerShell/v1.0/powershell.exe")
	var folder: String = get_script().resource_path.get_base_dir()
	var arguments := PackedStringArray(["-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden", "-ExecutionPolicy", "Bypass",
		"-File", folder.path_join("GameBridge.ps1"), "-GamePath", OS.get_executable_path().get_base_dir(), "-GamePid", str(OS.get_process_id())])
	arguments.append_array(PackedStringArray(extra))
	return OS.create_process(shell, arguments, false)


func _write_json(path: String, value: Dictionary) -> bool:
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(value))
	file.close()
	return DirAccess.rename_absolute(path + ".tmp", path) == OK


func _refresh_entry() -> void:
	if not is_instance_valid(_entry):
		return
	_entry.text = "模组管理"
	if not _manager_written_version.is_empty():
		_entry.text += " · 待重启"
	elif not _manager_available_version.is_empty():
		_entry.text += " · 有更新"


func _complete(kind: String, response: Dictionary, context := "") -> void:
	if not _manager_written_version.is_empty():
		return
	if kind in ["apply", "download", "manager-update"]:
		_busy = false
		_operation.hide()
		get_tree().auto_accept_quit = _quit_enabled
		if kind == "manager-update":
			_manager_available_version = ""
			_update.text = "管理器 %s" % _config.version
			if response.ok:
				_manager_written_version = str(response.data.version)
				_update.text = "管理器 %s 已安装" % _manager_written_version
			_refresh_entry()
		_update_manager_button()
		_update_local_buttons()
		_update_catalog_details()
	if kind == "version":
		_version_pending = false
		if _waiting_for_version:
			_waiting_for_version = false
			_complete("remote", response)
		if response.ok:
			_startup_rows = response.data
			_startup_time = Time.get_ticks_msec()
			_manager_available_version = ""
			for row: Dictionary in response.data:
				if row.id == "defilade_manager" and _newer(row.version, _config.version):
					_manager_available_version = str(row.version)
					break
			_update.text = "管理器 %s" % _config.version
			if not _manager_available_version.is_empty():
				_update.text += " · 可更新至 %s" % _manager_available_version
			elif context == "manual":
				_status.text = "备用目录中没有更新版本。" if not response.data.is_empty() and response.data[0].get("snapshot", false) else "管理器已是最新版。"
			_refresh_entry()
		elif context == "manual":
			_status.text = "暂时无法检查管理器更新，请稍后重试。" if str(response.error).contains("backup catalog unavailable") else "检查管理器更新失败：%s" % str(response.error).left(230)
		_update_manager_button()
		return
	if kind == "info":
		_info_requests.erase(context)
		if response.ok:
			_descriptions[context] = response.data
		else:
			_info_failed[context] = true
		_update_catalog_details()
		return
	if not response.ok:
		if kind == "build":
			_catalog_count.text = "无法核对当前游戏版本，请重启游戏。"
			return
		if kind == "remote":
			_catalog_synced = false
			_finish_catalog_refresh()
			if str(response.error).contains("backup catalog unavailable"):
				_status.text = "GitHub 暂时无法连接，正在使用上次的目录。" if not _catalog.is_empty() else "暂时无法获取 GitHub 目录，请稍后刷新。"
				return
		if str(response.error).begins_with("Incompatible or unspecified game build:"):
			_status.text = "模组未声明支持当前游戏版本，已取消安装或启用。请在目录中选择与游戏匹配的版本。"
			return
		_status.text = String(response.error).left(300)
		return
	var data: Variant = response.data
	match kind:
		"build":
			_build_hash = data.hash
			_render_catalog()
			_update_local_buttons()
		"local":
			_local_loaded = true
			var selected_ids := _selected_ids(_local)
			_local.clear()
			_installed.clear()
			for row: Dictionary in data.get("mods", []):
				_installed[row.id] = row
				var state := "启用" if row.enabled else "停用"
				var migration: Dictionary = _config.get("merged", {}).get(row.id, {})
				if not migration.is_empty():
					state += " · 已合并至 " + str(migration.into)
				if _restart_required.has(row.id):
					state += " · 待重启"
				var index := _local.add_item("%s  %s  ·  %s  ·  %s" % [row.title, row.version, _supports(row), state])
				_local.set_item_metadata(index, row)
				if selected_ids.has(row.id):
					_local.select(index, false)
			_update_local_buttons()
			_render_catalog()
		"remote":
			if _catalog_repository.to_lower() == str(_config.repository).to_lower():
				_startup_rows = data
				_startup_time = Time.get_ticks_msec()
			_snapshot = not data.is_empty() and data[0].get("snapshot", false)
			if _snapshot and not data[0].has("builds") and not _catalog.is_empty():
				_catalog_synced = false
				_finish_catalog_refresh()
				_status.text = "备用目录缺少版本信息，已保留本机版本目录。"
				return
			_catalog.clear()
			_info_failed.clear()
			for row: Dictionary in data:
				if row.id == "defilade_manager":
					continue
				_catalog.append(row)
			_write_json(_catalog_cache_path(), {"rows": _catalog})
			_catalog_synced = true
			_finish_catalog_refresh()
		"manager-update":
			_status.text = "管理器 %s 已安装。退出并重新启动游戏后生效。" % _manager_written_version
		"download":
			var failed: Array = data.filter(func(row: Dictionary): return not row.ok)
			_status.text = "已下载并校验 %d 个模组。" % (data.size() - failed.size())
			for row: Dictionary in data:
				if row.ok:
					_status.text += "  " + str(row.path).get_base_dir()
					break
			if not failed.is_empty():
				_status.text += " %s 下载失败：%s" % [failed[0].id, str(failed[0].error).left(170)]
		"apply":
			_report_changes(data.action, data.results)
			_refresh_local()


func _report_changes(action: String, results: Array) -> void:
	var live := 0
	var restart := 0
	var current := 0
	var newer := 0
	var error := ""
	for result: Dictionary in results:
		if not result.ok:
			if error.is_empty():
				error = "%s：%s" % [result.id, str(result.error).left(165)]
			continue
		match result.get("skipped", ""):
			"current":
				current += 1
				continue
			"newer":
				newer += 1
				continue
		if _apply_runtime_change(result, action):
			_restart_required.erase(result.id)
			live += 1
		else:
			_restart_required[result.id] = true
			restart += 1
	if live + restart == 0 and current + newer > 0 and error.is_empty():
		_status.text = "所选模组无需安装或更新。"
	else:
		_status.text = "已完成 %d 项。" % (live + restart)
	if live > 0:
		_status.text += " %d 项已在本次游戏生效。" % live
	if restart > 0:
		_status.text += " %d 项重启后加载。现在退出可立即重开。" % restart
	if current > 0:
		_status.text += " %d 项已是最新版，已跳过。" % current
	if newer > 0:
		_status.text += " %d 项本机版本更新，已跳过。" % newer
	if not error.is_empty():
		_status.text += " 操作失败：%s" % error


func _apply_runtime_change(result: Dictionary, action: String) -> bool:
	var old: Dictionary = result.before if result.get("before") is Dictionary else {}
	var next: Dictionary = result.after if result.get("after") is Dictionary else {}
	if old.get("startup_only", false) or next.get("startup_only", false):
		return false
	if not next.is_empty() and not next.get("hot_reload", false):
		return false
	var folder := OS.get_executable_path().get_base_dir().path_join("mods").path_join(result.id)
	var entry := folder.path_join("main.gd")
	var root := get_tree().root
	var active: Array[Node] = []
	for child: Node in root.get_children():
		var script: Script = child.get_script() as Script
		if script == null:
			continue
		var path := ProjectSettings.globalize_path(script.resource_path).get_base_dir().simplify_path()
		if path.nocasecmp_to(folder.simplify_path()) == 0:
			active.append(child)
		elif path.get_base_dir().nocasecmp_to(folder.get_base_dir().simplify_path()) == 0:
			# Never start a second copy of a retired feature during a live upgrade.
			var retired: Dictionary = _config.get("merged", {}).get(path.get_file(), {})
			if retired.get("into", "") == result.id:
				return false
	# An already-loaded legacy package can adopt hot reload if its exact entry script is unchanged.
	if old.get("enabled", false) and not old.get("hot_reload", false):
		if active.is_empty() or not next.get("hot_reload", false):
			return false
		var source := FileAccess.get_file_as_string(entry).replace("\r\n", "\n")
		for child: Node in active:
			var prior: Script = child.get_script() as Script
			if source.is_empty() or prior.source_code.replace("\r\n", "\n") != source:
				return false
	var should_run: bool = next.get("enabled", false)
	if active.is_empty() and not should_run:
		return not _restart_required.has(result.id)
	if not active.is_empty() and not old.get("hot_reload", false) and not old.get("enabled", false):
		return false
	if action == "enable" and not active.is_empty():
		return not _restart_required.has(result.id)
	var replacement: Node
	if should_run:
		var script := ResourceLoader.load(entry, "GDScript", ResourceLoader.CACHE_MODE_IGNORE) as Script
		if script == null or not script.can_instantiate() or not ClassDB.is_parent_class(script.get_instance_base_type(), &"Node"):
			return false
		replacement = script.new() as Node
		if replacement == null:
			return false
	for node: Node in active:
		root.remove_child(node)
		node.queue_free()
	if replacement != null:
		replacement.name = "ModManagerLive_" + str(result.id)
		root.add_child(replacement)
	return true


func _newer(candidate: String, installed: String) -> bool:
	var a := candidate.split(".")
	var b := installed.split(".")
	for i in mini(a.size(), b.size()):
		if int(a[i]) != int(b[i]):
			return int(a[i]) > int(b[i])
	return false
