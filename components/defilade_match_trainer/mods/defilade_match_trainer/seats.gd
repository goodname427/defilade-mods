extends VBoxContainer

var _style: Script = load("res://scripts/ui/menu_style.gd")
var _grid := GridContainer.new()
var _summary: Button
var _options := {}
var _selection := []
var _mine := ""
var _human := []
var _expanded := false
var _all: Button


func _ready() -> void:
	_summary = _style.call("item", "选择席位", 260.0, true)
	_summary.pressed.connect(_expand)
	add_child(_summary)
	_grid.columns = 2
	add_child(_grid)
	_grid.hide()
	hide()


func _expand() -> void:
	_expanded = not _expanded
	_grid.visible = _expanded
	get_parent().reset_size()


func refresh(options: Dictionary, mine: String, human: Array, reset: bool) -> void:
	if not reset and options == _options and mine == _mine and _human == human:
		return
	_options = options
	_mine = mine
	_human = human
	_expanded = false
	_grid.hide()
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_all = _style.call("item", "全选", 128.0, true)
	_all.pressed.connect(_select_all)
	_grid.add_child(_all)
	var own: Button = _style.call("item", "仅自己", 128.0, true)
	own.disabled = not options.has(mine)
	own.pressed.connect(_select_self)
	_grid.add_child(own)
	for id: String in options:
		var button: Button = _style.call("item", "", 128.0, true)
		button.pressed.connect(_toggle.bind(id))
		button.set_meta("target", id)
		_grid.add_child(button)
	visible = options.size() > 1
	_selection = human.filter(func(id): return options.has(id))
	if _selection.is_empty() and not options.is_empty():
		_selection = [options.keys()[0]]
	_update()


func selected() -> Array:
	return _selection.duplicate()


func _select_self() -> void:
	_selection = [_mine]
	_update()


func _select_all() -> void:
	_selection = [] if _selection.size() == _options.size() else _options.keys()
	_update()


func _toggle(id: String) -> void:
	if id in _selection:
		_selection.erase(id)
	else:
		_selection.append(id)
	_update()


func _update() -> void:
	var summary := "%d / %d" % [_selection.size(), _options.size()]
	if _selection.size() == 1:
		summary = _options[_selection[0]] + (" · 你" if _selection[0] == _mine else "")
	_summary.text = "目标席位    " + summary
	_all.text = "清空" if _selection.size() == _options.size() else "全选"
	for button in _grid.get_children():
		if not button.has_meta("target"):
			continue
		var id: String = button.get_meta("target")
		var suffix := " 你" if id == _mine else (" 玩家" if id in _human else "")
		button.text = ("● " if id in _selection else "○ ") + _options[id] + suffix
