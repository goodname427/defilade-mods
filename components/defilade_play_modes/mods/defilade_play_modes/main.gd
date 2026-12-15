extends Node

const SERVICE := &"defilade_play_modes"
var _providers := {}
var _menu: CanvasLayer
var _cards: Array[Control] = []
var _saved := {}
var _custom: Control
var _selected: Node
var _option := 0
var _dirty := true
var _starting := false
var room: Node
var _lobby: Node
var _hosting := false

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
		_menu = menu
		_cards.clear()
		_saved.clear()
		_selected = null
		_starting = false
		_dirty = true
		var single: Control = menu.get("_single_page")
		single.visibility_changed.connect(_restore.bind(single))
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


# Only the custom flow replaces controls. Keep the native play signal, seat
# configuration, skirmish rules and every original mode button intact.
func _choose(host: Node, option: int, title: String, hosting := false) -> void:
	if not is_instance_valid(host) or not _saved.is_empty():
		return
	if not hosting and int(load("res://scripts/core/net.gd").get("role")) != 0:
		return
	_selected = host
	_hosting = hosting
	_option = option
	_menu.call("_on_play")
	var page: VBoxContainer = _menu.get("_side_page")
	var size_row: Control = _menu.get("_size_btn")
	var size_note: Control = _menu.get("_size_note")
	for child: Control in page.get_children():
		if child == size_row or child == size_note.get_parent():
			continue
		_saved[child] = child.visible
		child.hide()
	_custom = VBoxContainer.new()
	_custom.name = "CustomModeOptions"
	_custom.add_theme_constant_override("separation", 10)
	page.add_child(_custom)
	var style := load("res://scripts/ui/menu_style.gd") as Script
	if _hosting:
		_custom.add_child(style.call("heading", title))
		_custom.add_child(style.call("hint", host.call("room_hint")))
	if host.has_method("setup_options"):
		if not _hosting:
			_custom.add_child(style.call("heading", title))
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		scroll.follow_focus = true
		_custom.add_child(scroll)
		var settings: Control = host.call("setup_room_options") if _hosting and host.has_method("setup_room_options") else host.call("setup_options")
		settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(settings)
		style_settings(settings)
		_fit(scroll)
		scroll.resized.connect(_fit.bind(scroll))
	var actions := HBoxContainer.new()
	_custom.add_child(actions)
	var parts := load("res://scripts/ui/lobby_parts.gd") as Script
	var start: Button = parts.call("plate", "开始对局", true, _start, 252.0)
	start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(start)
	if _hosting:
		room.track_start(start)
	var back: Button = parts.call("plate", "返回", false, Callable(_menu, "_close_side"), 96.0)
	actions.add_child(back)


func style_settings(settings: Control) -> void:
	var style := load("res://scripts/ui/menu_style.gd") as Script
	# Render the scenario controls in the same type and colours as game options.
	var sample: Button = style.call("option_row", "", "", 0.0)
	for picker in settings.find_children("*", "OptionButton", true, false):
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			picker.add_theme_stylebox_override(state, sample.get_theme_stylebox(state))
		for color in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]:
			picker.add_theme_color_override(color, sample.get_theme_color(color))
		picker.add_theme_font_override("font", sample.get_theme_font("font"))
	for spin in settings.find_children("*", "SpinBox", true, false):
		var line: LineEdit = spin.get_line_edit()
		line.custom_minimum_size.x = 118.0
		line.add_theme_font_override("font", sample.get_theme_font("font"))
		line.add_theme_font_size_override("font_size", 15)
	for label in settings.find_children("*", "Label", true, false):
		if not label.has_theme_font_override("font"):
			label.add_theme_font_override("font", sample.get_theme_font("font"))
			label.add_theme_font_size_override("font_size", 15)
	sample.free()


func _fit(scroll: ScrollContainer) -> void:
	scroll.custom_minimum_size.y = clampf(get_viewport().get_visible_rect().size.y * 0.40, 156, 570)


func _restore(single: Control) -> void:
	if not single.is_visible_in_tree():
		return
	for child: Control in _saved:
		if is_instance_valid(child):
			child.visible = _saved[child]
	_saved.clear()
	if is_instance_valid(_custom):
		_custom.hide()
		_custom.queue_free()
		_custom = null
	_selected = null


func _start() -> void:
	if _starting or not is_instance_valid(_selected):
		return
	var map := int(_menu.get("map_idx"))
	if _menu.call("size_locked", map, int(_menu.get("map_size"))):
		return
	if _hosting:
		await room.launch(_selected, _option, map)
		return
	_starting = true
	await _selected.call("launch_solo", _option, map, _menu)
	_starting = false
