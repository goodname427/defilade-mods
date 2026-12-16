extends RefCounted
## Policy keys use TesterMenu map_idx, including in Steam rooms. Never expose a
## map the game has retired. Steam ground numbers are a different enumeration.
const GENERATED := 11
const VILLAGE := 15
const GROUNDS := {8:11, 9:12, 10:13, 13:17, 5:9, 7:10, 11:15}
const WORDS := {11:"generated", 12:"soviet", 13:"industrial", 17:"realautumn",
	9:"desert", 10:"desertriver", 15:"realeast"}
var _pick: Script = load("res://scripts/ui/map_pick.gd")
var _gen: Script = load("res://scripts/world/map_gen.gd")
var _rts: Script = load("res://scripts/modes/rts_lobby.gd")
var _policy := {}
var _provider: Node
var _option: int
var _codes: Array[String] = []
var _fixed := false
var _menu: CanvasLayer
var _prior := {}
var _hidden: Array[Control] = []
var _room := 0
var _saved := {}


# Optional allow/deny/default_map refer to TesterMenu indices. sizes is keyed
# by map index. gen_code or gen_codes restrict the native generator, with
# optional gen_labels and gen_descriptions keyed by canonical generator code.
func read(provider: Node, option: int) -> void:
	_provider = provider
	_option = option
	_policy = provider.call("map_policy", option) if provider.has_method("map_policy") else {}
	_codes.clear()
	var values: Array = _policy.get("gen_codes", [])
	var single: String = _policy.get("gen_code", "")
	_fixed = not values.is_empty() or not single.is_empty()
	for code in values if not values.is_empty() else [single]:
		if not code is String or code.is_empty() or code in _codes:
			continue
		var settings = _gen.call("from_code", code)
		if settings != null and settings.code() == code and int(settings.size) in sizes(GENERATED):
			_codes.append(code)


func sizes(id: int) -> Array:
	# Native village sizes start at 1. Generator sizes belong to the settings.
	var available := [0, 1, 2] if id == GENERATED else [1, 2, 3, 4]
	var allowed: Array = _policy.get("sizes", {}).get(id, available)
	return available.filter(func(n): return n in allowed)


func allows(id: int) -> bool:
	if id < 0 or id >= _pick.call("count") or not _pick.call("offered", id):
		return false
	if id in _policy.get("deny", []) or (_policy.has("allow") and id not in _policy.allow):
		return false
	if id == GENERATED and _fixed and _codes.is_empty():
		return false
	return id not in [VILLAGE, GENERATED] or not sizes(id).is_empty()


func accepts(id: int, size: int, code: String) -> bool:
	if _policy.is_empty():
		return true
	if not allows(id):
		return false
	if is_instance_valid(_menu) and (id >= _menu.get("_map_buttons").size() or _menu.call("map_hidden", id)):
		return false
	if id == VILLAGE:
		return size in sizes(id)
	if id != GENERATED:
		return true
	if _fixed:
		return code in _codes
	if not _policy.get("sizes", {}).has(id):
		return true
	var settings = _gen.call("from_code", code)
	return settings != null and settings.code() == code and int(settings.size) in sizes(id)


func _preferred(choices: Array, key: String, previous: int) -> int:
	var value: int = _policy.get(key, previous)
	return value if value in choices else choices[0]


func _next(choices: Array, current: Variant) -> Variant:
	return choices[(choices.find(current) + 1) % choices.size()]


func _initial_code(previous: String) -> String:
	if _fixed:
		return _codes.pick_random()
	if not _policy.get("sizes", {}).has(GENERATED):
		return previous
	var settings = _gen.call("from_code", previous) if not previous.is_empty() else null
	if not settings:
		settings = _gen.call("default_settings")
	settings.size = _preferred(sizes(GENERATED), "default_size", settings.size)
	settings.fit()
	return settings.code()


func begin(menu: CanvasLayer, provider: Node, option: int) -> void:
	read(provider, option)
	if _policy.is_empty():
		return
	_menu = menu
	for key in ["map_idx", "map_size", "gen_code"]:
		_prior[key] = menu.get(key)
	var id: int = _policy.get("default_map", -1)
	if allows(id):
		menu.set("map_idx", id)
	if allows(VILLAGE):
		menu.set("map_size", _preferred(sizes(VILLAGE), "default_size", _prior.map_size))
	var maps: Control = menu.get("_maps_page")
	maps.visibility_changed.connect(filter_maps, CONNECT_DEFERRED)
	var size: Button = menu.get("_size_btn")
	size.pressed.connect(_size_changed)
	var generator: Button = menu.get("_map_buttons")[GENERATED]
	generator.pressed.connect(_open_generator)
	menu.get("_side_page").visibility_changed.connect(_open_generator, CONNECT_DEFERRED)


func filter_maps() -> void:
	if not is_instance_valid(_menu) or not _menu.get("_maps_page").is_visible_in_tree():
		return
	var cards: Array = _menu.get("_map_buttons")
	var buttons: Array = _menu.get("_buttons")
	var focus: int = _menu.get("_focus")
	var old: Button = buttons[focus] if focus >= 0 and focus < buttons.size() else null
	for i in cards.size():
		var b: Button = cards[i]
		if not is_instance_valid(b) or allows(i):
			continue
		var row := b.get_parent_control()
		if row.visible:
			if row not in _hidden:
				_hidden.append(row)
			row.hide()
		buttons.erase(b)
	if not buttons.is_empty():
		var index := maxi(0, buttons.find(old))
		_menu.set("_focus", index)
		if old != buttons[index]:
			buttons[index].grab_focus()


func _size_changed() -> void:
	if not is_instance_valid(_menu):
		return
	if _menu.get("map_idx") != VILLAGE:
		summary()
		return
	var allowed := sizes(VILLAGE)
	for i in 4:
		if _menu.get("map_size") in allowed:
			break
		_menu.call("_cycle_size")


func summary() -> void:
	if not is_instance_valid(_menu) or _menu.get("map_idx") != GENERATED:
		return
	var code: String = _menu.get("gen_code")
	if code not in _codes:
		return
	var label: String = _policy.get("gen_labels", {}).get(code, "")
	var description: String = _policy.get("gen_descriptions", {}).get(code, "")
	if not label.is_empty():
		_menu.get("_size_btn").get_meta("value").text = label
	if not description.is_empty():
		_menu.get("_size_note").text = description


func _open_generator() -> void:
	if not is_instance_valid(_menu) or not allows(GENERATED) or not _constrained():
		return
	var page: CanvasLayer = _menu.get("_gen_page")
	if not is_instance_valid(page) or not page.visible or page.has_meta("dpm_generator"):
		return
	page.set_meta("dpm_generator", true)
	var local = page.get("local")
	var current: String = local.data.get("sgen", "")
	if not _fixed or current not in _codes:
		local.data.sgen = _initial_code(current)
	page.call("_redraw")
	_bind_generator(page, local, false)


func finish() -> void:
	if is_instance_valid(_menu):
		for key in _prior:
			_menu.set(key, _prior[key])
		_menu.get("_maps_page").visibility_changed.disconnect(filter_maps)
		_menu.get("_size_btn").pressed.disconnect(_size_changed)
		_menu.get("_map_buttons")[GENERATED].pressed.disconnect(_open_generator)
		_menu.get("_side_page").visibility_changed.disconnect(_open_generator)
	for row in _hidden:
		if is_instance_valid(row):
			row.show()
	_hidden.clear()
	_prior.clear()
	_menu = null
	_policy = {}


func _constrained() -> bool:
	return _fixed or _policy.get("sizes", {}).has(GENERATED)


func _lock(button: Button) -> void:
	button.disabled = true
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = "此玩法已限定地图参数"


func _replace(button: Button, action: Callable) -> void:
	var links := button.pressed.get_connections()
	if links.size() == 1 and not button.pressed.is_connected(action):
		button.pressed.disconnect(links[0].callable)
		button.pressed.connect(action)


func _preview(row: Button, code: String) -> void:
	if code not in _codes:
		return
	var label: String = _policy.get("gen_labels", {}).get(code, "")
	var description: String = _policy.get("gen_descriptions", {}).get(code, "")
	var container := row.get_parent_control()
	var captions: Array[Label] = []
	for child in container.get_children():
		if child == row:
			break
		if child is MarginContainer:
			var item := child.find_child("*", true, false) as Label
			if item:
				captions.append(item)
		elif child is TextureRect and is_instance_valid(_provider) and _provider.has_method("map_preview"):
			var texture := _provider.call("map_preview", _option, code) as Texture2D
			if texture:
				child.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				child.texture = texture
				child.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if not label.is_empty():
		row.get_meta("value").text = label
		if not captions.is_empty():
			captions[0].text = label
	if captions.size() >= 2 and not description.is_empty():
		captions[1].text = description


func _bind_generator(page: Node, source: Object, online: bool) -> void:
	for b: Button in page.find_children("*", "Button", true, false):
		var key: String = b.get_meta("lobby_key", "")
		if key == "map:Map":
			_preview(b, source.rts_data("sgen"))
			continue
		if not key.begins_with("map:"):
			continue
		if key != "map:new" and _policy.get("gen_descriptions", {}).has(source.rts_data("sgen")):
			b.hide()
			continue
		if online and not source.i_am_owner():
			continue
		if key == "map:new" and _fixed and _codes.size() > 1:
			_replace(b, _change_code.bind(page, source, online, false))
		elif _fixed:
			_lock(b)
		elif key == "map:Size":
			if sizes(GENERATED).size() == 1:
				_lock(b)
			else:
				_replace(b, _change_code.bind(page, source, online, true))
		elif not online:
			# Changing a native field recreates all the generator controls.
			b.pressed.connect(_refresh_generator.bind(page, source), CONNECT_ONE_SHOT | CONNECT_DEFERRED)


func _refresh_generator(page: CanvasLayer, local: RefCounted) -> void:
	if is_instance_valid(_menu) and is_instance_valid(page) and page.visible:
		_bind_generator(page, local, false)


func _change_code(page: Node, source: Object, online: bool, size_only: bool) -> void:
	if online and (not source.i_am_owner() or source.state != "open"):
		return
	var code: String = source.rts_data("sgen")
	if size_only:
		var settings = _gen.call("from_code", code)
		if not settings:
			return
		settings.size = _next(sizes(GENERATED), settings.size)
		settings.fit()
		code = settings.code()
	else:
		code = _next(_codes, code)
	if online:
		_rts.call("set_gen", source, _gen.call("from_code", code))
	else:
		source.data.sgen = code
		page.call("_redraw")
		_bind_generator(page, source, false)


func _grounds() -> Array:
	var result := []
	for ground in _rts.call("grounds"):
		var id: int = GROUNDS.get(ground, -1)
		if allows(id):
			result.append(id)
	return result


func _ground(lb: Node) -> int:
	return GROUNDS.get(_rts.call("ground", lb), -1)


func _set_map(lb: Node, id: int) -> void:
	var size := 0
	if id == VILLAGE:
		size = _preferred(sizes(id), "default_size", _rts.call("size", lb))
	if id == GENERATED and _constrained():
		var code := _initial_code(lb.rts_data("sgen"))
		_rts.call("set_gen", lb, _gen.call("from_code", code))
	lb.set_rts_data("ssize", str(size))
	lb.set_rts_data("sground", WORDS[id])


func enter(lb: Node, provider: Node, option: int) -> void:
	read(provider, option)
	if _policy.is_empty():
		leave(lb)
		return
	if _room != lb.lobby:
		_room = lb.lobby
		for key in ["sground", "ssize", "sgen"]:
			_saved[key] = lb.rts_data(key)
	var choices := _grounds()
	if not choices.is_empty():
		_set_map(lb, _preferred(choices, "default_map", _ground(lb)))


func leave(lb: Node) -> void:
	_policy = {}
	if _room == lb.lobby and lb.i_am_owner():
		for key in _saved:
			lb.set_rts_data(key, _saved[key])
	_saved.clear()
	_room = 0


func is_generator(lb: Node) -> bool:
	return _ground(lb) == GENERATED


func valid_lobby(lb: Node) -> bool:
	if _policy.is_empty():
		return true
	return accepts(_ground(lb), _rts.call("size", lb), lb.rts_data("sgen"))


func bind_lobby(page: Control, lb: Node) -> void:
	if _policy.is_empty() or lb.state != "open":
		return
	var id := _ground(lb)
	if id == GENERATED and _constrained():
		_bind_generator(page, lb, true)
	if not lb.i_am_owner():
		return
	for b: Button in page.find_children("*", "Button", true, false):
		var key: String = b.get_meta("lobby_key", "")
		if key == "map:Map":
			var choices := _grounds()
			if choices.is_empty() or (choices.size() == 1 and id == choices[0]):
				_lock(b)
			else:
				_replace(b, _cycle_lobby.bind(lb, false))
		elif key == "map:Size" and id == VILLAGE:
			if sizes(id).size() == 1 and _rts.call("size", lb) in sizes(id):
				_lock(b)
			else:
				_replace(b, _cycle_lobby.bind(lb, true))


func _cycle_lobby(lb: Node, size_only: bool) -> void:
	if not lb.i_am_owner() or lb.state != "open" or _policy.is_empty():
		return
	if size_only:
		var choices := sizes(VILLAGE)
		if not choices.is_empty():
			lb.set_rts_data("ssize", str(_next(choices, _rts.call("size", lb))))
	else:
		var choices := _grounds()
		if not choices.is_empty():
			_set_map(lb, _next(choices, _ground(lb)))
