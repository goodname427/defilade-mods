extends VBoxContainer
## Providers own the rows. Plain rows go on the match page by default.
## Named sections and item pickers are opt-in, with local navigation per peer.
signal details_changed(open: bool)
var entry: Button
var details: VBoxContainer
var _tabs: Button
var _inline: VBoxContainer
var _front: Control
var _groups := {}
var _style := load("res://scripts/ui/menu_style.gd") as Script
var _variant_buttons := {}
var _variants := {}


func build(rows: Dictionary, policy: Dictionary, state := {}, solo_page := false) -> void:
	add_theme_constant_override("separation", 2)
	rows = rows.duplicate()
	if rows.has("presets"):
		add_child(rows.presets)
		rows.erase("presets")
	_inline = _box()
	add_child(_inline)
	_place(_inline, rows, policy.get("inline", []))
	var groups: Dictionary = policy.get("sections", {})
	for title in groups:
		var section := _box()
		var fields: Variant = groups[title]
		if fields is Array:
			_place(section, rows, fields)
		elif fields is Dictionary:
			_variants[title] = {}
			for key in fields:
				var pair := _box()
				_place(pair, rows, fields[key])
				if pair.get_child_count():
					_variants[title][key] = pair
				else:
					pair.free()
			if not _variants[title].is_empty():
				_variant_buttons[title] = _selector(section, "种类", title)
				for pair in _variants[title].values():
					section.add_child(pair)
				_select(state.get("indices", {}).get(title, 0), title)
		if section.get_child_count():
			_groups[title] = section
		else:
			section.free()
	# A newly registered setting should never disappear just because the
	# author did not explicitly place it, or removed its former section.
	_place(_inline, rows, rows.keys())
	_front = _inline
	# The solo page is not scrollable. Bound long flat declarations without
	# moving any of their fields behind an extra click.
	if solo_page:
		var skip: Array = policy.get("solo_hide", [])
		var slots := 1 + int("enemy" in skip) + int("ai" in skip) + 2 * int("spectate" in skip)
		_front = _bound(_inline, maxi(1, slots - int(not _groups.is_empty())))
		for key in _groups:
			_groups[key] = _bound(_groups[key], 8)
	if _groups.is_empty():
		return
	entry = _style.call("option_row", policy.get("more", "更多设置"), "›", 360.0)
	_attach(self, entry, "settings", show_details.bind(true))
	details = _box()
	add_child(details)
	_tabs = _selector(details, "分类", "")
	details.add_child(_style.call("rule"))
	for section in _groups.values():
		details.add_child(section)
	_select(state.get("indices", {}).get("", 0), "")
	var back: Button = _style.call("option_row", "返回对局设置", "‹", 360.0)
	_attach(details, back, "back", show_details.bind(false))
	details.visible = state.get("open", false)
	entry.visible = not details.visible
	_front.visible = entry.visible


func _bound(box: VBoxContainer, count: int) -> Control:
	if box.get_child_count() <= count:
		return box
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.custom_minimum_size.y = count * 33.0
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if box.get_parent():
		box.get_parent().remove_child(box)
		add_child(scroll)
	scroll.add_child(box)
	return scroll


func _box() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	return box


func _place(parent: Control, rows: Dictionary, keys: Array) -> void:
	for key in keys:
		if rows.has(key):
			parent.add_child(rows[key])
			rows.erase(key)


func _selector(parent: Control, label: String, key: String) -> Button:
	var button: Button = _style.call("stepper_row", label, "", _select.bind(key), 360.0)
	_attach(parent, button, "category/" + key, _select.bind(1, key))
	button.gui_input.connect(func(event: InputEvent):
		if event.is_action_pressed("ui_left", true) or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
			_select(-1, key)
			button.accept_event()
		elif event.is_action_pressed("ui_right", true):
			_select(1, key)
			button.accept_event())
	return button


func _attach(parent: Control, button: Button, key: String, action: Callable) -> void:
	button.custom_minimum_size.x = 0
	button.set_meta("lobby_key", "dpm:" + key)
	button.pressed.connect(action)
	button.mouse_entered.connect(button.grab_focus)
	parent.add_child(button)


func _select(direction: int, key: String) -> void:
	var pages: Dictionary = _groups if key.is_empty() else _variants[key]
	var button: Button = _tabs if key.is_empty() else _variant_buttons[key]
	var target := wrapi(int(button.get_meta("index", 0)) + direction, 0, pages.size())
	button.set_meta("index", target)
	var title: String = pages.keys()[target]
	_style.call("set_value", button, title)
	for item in pages:
		pages[item].visible = item == title
	if is_inside_tree():
		details_changed.emit(details.visible)


func selection() -> Dictionary:
	if not details:
		return {}
	var state := {"open":details.visible, "indices":{"":_tabs.get_meta("index")}}
	for key in _variant_buttons:
		state.indices[key] = _variant_buttons[key].get_meta("index")
	return state


func show_details(open: bool) -> void:
	entry.visible = not open
	_front.visible = not open
	details.visible = open
	details_changed.emit(open)
	(_tabs if open else entry).grab_focus()


func _input(event: InputEvent) -> void:
	if details and is_visible_in_tree() and details.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		show_details(false)
