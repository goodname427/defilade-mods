extends Node

const SERVICE := &"defilade_play_modes"
var _providers := {}
var _menu: CanvasLayer
var _cards: Array[Control] = []
var _saved := {}
var _custom: Control
var _folded: Array[Control] = []
var _preset: Button
var _start_text: String
var _start_disabled: bool
var _selected: Node
var _option := 0
var _dirty := true
var _starting := false
var room: Node
var _lobby: Node
var _hosting := false
var _maps := preload("maps.gd").new()

func _ready() -> void:
	if not preload("compatibility.gd").supports_current_game():
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	room = preload("room.gd").new()
	add_child(room)
	_lobby = preload("steam_lobby.gd").new()
	add_child(_lobby)
	Engine.set_meta(SERVICE, self)


func _exit_tree() -> void:
	if Engine.get_meta(SERVICE, null) == self:
		Engine.remove_meta(SERVICE)


func register(id: StringName, host: Node, titles: Array[String]) -> void:
	if host.has_method("launch_solo") or host.has_method("launch_room") or host.has_method("launch_lobby"):
		_providers[id] = {"host": host, "titles": titles}
		_dirty = true


func unregister(id: StringName, host: Node) -> void:
	if _providers.get(id, {}).get("host") == host:
		_providers.erase(id)
		_dirty = true


func _process(_delta: float) -> void:
	if Engine.get_meta(SERVICE, null) != self:
		return
	var game := get_tree().current_scene
	if not is_instance_valid(game) or not game.has_method("net_build_match"):
		return
	var menu := game.get("tester_menu") as CanvasLayer
	if not is_instance_valid(menu):
		return
	if menu != _menu:
		_maps.finish()
		_menu = menu
		_cards.clear()
		_saved.clear()
		_folded.clear()
		_selected = null
		_starting = false
		_dirty = true
		var single: Control = menu.get("_single_page")
		single.visibility_changed.connect(_restore.bind(single))
		var side: Control = menu.get("_side_page")
		side.visibility_changed.connect(_sync_side, CONNECT_DEFERRED)
		var main: Control = menu.get("_main_page")
		main.visibility_changed.connect(_restore.bind(main))
		var host_page: Control = menu.get("_host_page")
		host_page.visibility_changed.connect(_restore.bind(host_page))
		room.attach(menu, _choose)
	if _dirty:
		_rebuild()
	_lobby.attach(menu.get("_lobby_page"))


func _rebuild() -> void:
	_dirty = false
	for card in _cards:
		if is_instance_valid(card):
			card.get_parent().remove_child(card)
			card.queue_free()
	_cards.clear()
	var single: VBoxContainer = _menu.get("_single_page")
	var skirmish: Button = _menu.get("_play_btn")
	var column := skirmish.get_parent().get_parent()
	var columns := [column] if column == single else column.get_parent().get_children()
	room.refresh(_providers)
	_lobby.refresh(_providers)
	for data: Dictionary in _providers.values():
		var host: Node = data.host
		if not is_instance_valid(host) or not host.has_method("launch_solo"):
			continue
		for index in data.titles.size():
			var action := _choose.bind(host, index + 1, data.titles[index])
			_menu.call("_mode_row", data.titles[index], action, 0)
			var card := single.get_child(-1) as VBoxContainer
			var button := card.get_child(0) as Button
			# _mode_row appends to the active page. Only the single-player
			# page should collect this button on its next native focus pass.
			_menu.get("_buttons").erase(button)
			button.custom_minimum_size.x = 0
			var note := card.get_child(1).get_child(0) as Label
			note.custom_minimum_size.x = 0
			note.text = host.call("mode_description", index + 1) if host.has_method("mode_description") else ""
			var shortest: Node = column
			for target: Node in columns:
				if target is VBoxContainer and target.get_child_count() < shortest.get_child_count():
					shortest = target
			if shortest == single:
				single.move_child(card, skirmish.get_parent().get_index()+1)
			else:
				card.reparent(shortest, false)
			_cards.append(card)


# Keep the game's side page and native controls. Providers only declare exceptions.
func _choose(host: Node, option: int, _title: String, hosting := false) -> void:
	if not is_instance_valid(host) or is_instance_valid(_selected):
		return
	if not hosting and int(load("res://scripts/core/net.gd").get("role")) != 0:
		return
	_selected = host
	_hosting = hosting
	_option = option
	_maps.begin(_menu, host, option)
	_menu.call("_on_play")
	_maps.filter_maps()
	var page: VBoxContainer = _menu.get("_side_page")
	var policy: Dictionary = host.call("match_policy", option) if host.has_method("match_policy") else {}
	var skip: Array = policy.get("solo_hide", [])
	# Before match_rows, providers supplied a complete, self-contained form.
	var legacy := not host.has_method("match_rows") and host.has_method("setup_options")
	if legacy:
		skip = ["enemy", "ai", "spectate"]
	var start: Button = _menu.get("_start_btn")
	var rules: Button = _menu.get("_rules_btn")
	var watch: Control = _menu.get("_watch_note")
	for child: Control in page.get_children():
		var hidden := false
		if "enemy" in skip:
			hidden = child == _menu.get("_enemy_btn") or child == _menu.get("_enemy_note").get_parent()
		if "ai" in skip and child == _menu.get("_seats_btn").get_parent():
			hidden = true
		if "spectate" in skip and (child == watch.get_parent() or (child is Button and child.pressed.is_connected(Callable(_menu, "_pick_spectate")))):
			hidden = true
		if hidden:
			_save_hide(child)
	if host.has_method("match_rows") or host.has_method("setup_options"):
		if host.has_method("match_rows"):
			_custom = preload("settings.gd").new()
			_custom.call("build", host.call("match_rows", option, hosting, {}, true), policy, {}, true)
			_custom.connect("details_changed", _details)
		else:
			var form: Control = host.call("setup_room_options") if hosting and host.has_method("setup_room_options") else host.call("setup_options")
			var scroll := ScrollContainer.new()
			scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			scroll.follow_focus = true
			scroll.custom_minimum_size.y = 165
			form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			scroll.add_child(form)
			_custom = scroll
			_save_hide(rules)
			_save_hide(_menu.get("_rules_note").get_parent())
		_custom.name = "CustomModeOptions"
		page.add_child(_custom)
		page.move_child(_custom, watch.get_parent().get_index())
		_preset = _custom.get_node_or_null("presets") if not legacy else null
		if _preset:
			_save_hide(rules)
			_save_hide(_menu.get("_rules_note").get_parent())
			_preset.reparent(page, false)
			page.move_child(_preset, rules.get_index())
	var native := Callable(_menu, "_start_match")
	if start.pressed.is_connected(native):
		start.pressed.disconnect(native)
		start.pressed.connect(_start)
	_start_text = start.text
	_start_disabled = start.disabled
	if hosting:
		room.track_start(start)
	_sync_side.call_deferred()


func _save_hide(control: Control) -> void:
	if not _saved.has(control):
		_saved[control] = control.visible
	control.hide()


func _details(open: bool) -> void:
	var page: Control = _menu.get("_side_page")
	if open and _folded.is_empty():
		_custom.custom_minimum_size.x = page.size.x
		for child: Control in page.get_children():
			if child != _custom and child != _preset and child.visible:
				_folded.append(child)
				child.hide()
	elif not open:
		_custom.custom_minimum_size.x = 0
		for child in _folded:
			child.show()
		_folded.clear()
	_sync_side()


func _sync_side() -> void:
	if not is_instance_valid(_selected):
		return
	for child in _saved:
		child.hide()
	var page: Control = _menu.get("_side_page")
	if not page.is_visible_in_tree():
		return
	_maps.summary()
	var buttons: Array = _menu.get("_buttons")
	var before := buttons.duplicate()
	buttons.clear()
	for button: Button in page.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode != Control.FOCUS_NONE and not button.get_parent() is Button:
			buttons.append(button)
	if buttons.is_empty():
		buttons.assign(before)
	else:
		var i := buttons.find(get_viewport().gui_get_focus_owner())
		_menu.set("_focus", maxi(0, i))


func _restore(single: Control) -> void:
	if not single.is_visible_in_tree() or not is_instance_valid(_selected):
		return
	var start: Button = _menu.get("_start_btn")
	if start.pressed.is_connected(_start):
		start.pressed.disconnect(_start)
		start.pressed.connect(Callable(_menu, "_start_match"))
	if _hosting:
		room.untrack_start()
		start.text = _start_text
		start.disabled = _start_disabled
	for child in _folded:
		child.show()
	_folded.clear()
	for child: Control in _saved:
		if is_instance_valid(child):
			child.visible = _saved[child]
	_saved.clear()
	for extra in [_custom, _preset]:
		if is_instance_valid(extra):
			extra.hide()
			extra.queue_free()
	_maps.finish()
	_custom = null
	_preset = null
	_selected = null


func _start() -> void:
	if _starting or not is_instance_valid(_selected):
		return
	var map := int(_menu.get("map_idx"))
	if not _maps.accepts(map, int(_menu.get("map_size")), str(_menu.get("gen_code"))):
		return
	if _menu.call("size_locked", map, int(_menu.get("map_size"))):
		return
	if _hosting:
		await room.launch(_selected, _option, map)
		return
	_starting = true
	await _selected.call("launch_solo", _option, map, _menu)
	_starting = false
