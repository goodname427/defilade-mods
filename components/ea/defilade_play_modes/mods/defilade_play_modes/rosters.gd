extends Node
## Optional local presentation. Native faction IDs, seats, pricing and
## simulation remain owned by the game, including in the solo child.
var _options: Array[Dictionary] = [{"title": "原版"}]
var _index := 0
var _menu: CanvasLayer
var _button: Button
var _style: Script
var _red: int
var _rts: int
var _split: Script
var _replay: Script
var _cache := {}
var _icons := {}
var _rigs := {}
var _next := 0
var _team := -1
var _match := 0


func _ready() -> void:
	_style = load("res://scripts/ui/menu_style.gd")
	_red = load("res://scripts/core/faction.gd").get_script_constant_map().Kind.RED
	_rts = load("res://scripts/core/match_config.gd").get_script_constant_map().Mode.RTS
	_split = load("res://scripts/core/solo_split.gd")
	_replay = load("res://scripts/core/replay_play.gd")


func register(title: String, folder: String, slots: Dictionary) -> void:
	var kinds: Dictionary = load("res://scripts/vehicles/vehicle.gd").get_script_constant_map().Kind
	var tools: Dictionary = load("res://scripts/ui/command.gd").get_script_constant_map().Tool
	var cards: Array = load("res://scripts/core/auto_battle.gd").call("cards", _red, true)
	var available := {}
	for card: Dictionary in cards:
		if card.vehicle:
			available[card.tool] = true
	var entry := {"title": title, "models": {}, "cards": {}}
	for slot: String in slots:
		if not tools.has(slot) or not kinds.has(slot) or not available.has(tools[slot]):
			continue
		var key: String = slots[slot]
		var path := folder.path_join("bmpt" if key == "bmpt" else "assets/" + key)
		var icon := folder.path_join("bmpt-card.png" if key == "bmpt" else "assets/cards/" + key + ".png")
		if FileAccess.file_exists(path + ".glb") and FileAccess.file_exists(icon):
			entry.models[kinds[slot]] = {"key": key, "path": path + ".glb"}
			entry.cards[tools[slot]] = icon
	if not entry.models.is_empty():
		_options.append(entry)


func _attach(menu: CanvasLayer) -> void:
	_menu = menu
	_index = 0
	# Fit inside the existing red faction row. Adding another full-height
	# option pushes the native Start/Back controls over the bottom hints.
	var red: Button = menu.get("_side_buttons")[_red]
	_button = Button.new()
	_style.call("chip", _button, "编制外观  ·  原版  ›")
	_button.name = "RosterChoice"
	_button.tooltip_text = "仅更换本方外观，使用红军原版规则。切换其他阵营恢复原版。"
	red.add_child(_button)
	_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_button.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_button.offset_left = -81
	_button.offset_right = 81
	_button.offset_top = -15
	_button.offset_bottom = 15
	_button.pressed.connect(_cycle)
	for button: Button in menu.get("_side_buttons"):
		button.pressed.connect(_reset)
	menu.get("_single_page").visibility_changed.connect(_on_page)


func _on_page() -> void:
	if is_instance_valid(_menu) and _menu.get("_single_page").visible:
		_reset()


func _cycle() -> void:
	_index = (_index + 1) % _options.size()
	if _index > 0 and not _menu.call("_choose_side", _red):
		_index = 0
	_button.text = "编制外观  ·  %s  ›" % _options[_index].title


func _reset() -> void:
	_index = 0
	if is_instance_valid(_button):
		_button.text = "编制外观  ·  原版  ›"


func _process(delta: float) -> void:
	var game := get_tree().current_scene
	if not is_instance_valid(game) or not game.has_method("net_build_match") or _split.get("is_child"):
		return
	var menu := game.get("tester_menu") as CanvasLayer
	if is_instance_valid(menu):
		if menu != _menu and _options.size() > 1:
			_attach(menu)
		if _index and int(menu.get("faction_idx")) != _red:
			_reset()
		return
	if _index == 0:
		return
	var cfg: Object = game.get("cfg")
	if cfg == null or cfg.backdrop or cfg.spectator or cfg.versus or cfg.infantry or cfg.auto_battle or cfg.mode != _rts or not _split.call("single_player") or _replay.get("active"):
		return
	var cmd: Node = game.get("command")
	if not is_instance_valid(cmd) or cmd.get("spectating") or not is_instance_valid(game.get("supply")):
		return
	_team = int(cmd.get("team"))
	if _team < 0 or cfg.faction_of(_team) != _red:
		return
	var world: int = game.get("supply").get_instance_id()
	if _match != world:
		_match = world
		_rigs.clear()
	for rig: Dictionary in _rigs.values():
		if not is_instance_valid(rig.vehicle) or not is_instance_valid(rig.visual) or not rig.visual.is_visible_in_tree():
			continue
		if is_instance_valid(rig.pivot) and is_instance_valid(rig.native):
			rig.pivot.rotation.y = rig.offset + rig.native.rotation.y
		for wheel: Node3D in rig.wheels:
			wheel.rotate_x(float(rig.vehicle.get("_speed")) * delta / rig.radius)
	var now := Time.get_ticks_msec()
	if now < _next:
		return
	_next = now + 180
	for id in _rigs.keys():
		var rig: Dictionary = _rigs[id]
		if not is_instance_valid(rig.vehicle) or rig.vehicle.get("dead") or rig.vehicle.get("team") != _team:
			_restore(rig)
			_rigs.erase(id)
	var selected: Dictionary = _options[_index]
	for vehicle: Node3D in game.get("vehicles"):
		if not is_instance_valid(vehicle) or vehicle.get("dead") or vehicle.get("team") != _team or _rigs.has(vehicle.get_instance_id()):
			continue
		var model: Dictionary = selected.models.get(vehicle.get("kind"), {})
		if not model.is_empty():
			_fit(vehicle, model)
	var sidebar := cmd.get("_rts_sidebar") as CanvasLayer
	if not is_instance_valid(sidebar) or not sidebar.visible or not is_instance_valid(sidebar.get("_grid")):
		return
	for card in sidebar.get("_grid").get_children():
		var path: String = selected.cards.get(card.get("tool"), "")
		if path.is_empty():
			continue
		if not _icons.has(path):
			var img := Image.load_from_file(path)
			if img and not img.is_empty():
				_icons[path] = ImageTexture.create_from_image(img)
		var icon: TextureRect = card.get("_image")
		if _icons.has(path) and is_instance_valid(icon):
			icon.texture = _icons[path]
			card.set("texture", icon.texture)


func _fit(vehicle: Node3D, spec: Dictionary) -> void:
	var base := vehicle.get_node_or_null("Model") as Node3D
	if not is_instance_valid(base) or not base.is_inside_tree():
		return
	var source := _load_model(spec.path)
	if not source:
		return
	var visual := source.instantiate() as Node3D
	var box := _bounds(visual)
	var native_box := _bounds(base)
	if not box.has_volume() or not native_box.has_volume():
		visual.free()
		return
	var russian: bool = spec.key == "bmpt"
	visual.rotation.y = PI * 0.5 if russian else PI
	var rotated := visual.transform * box
	var factor := minf(native_box.size.x / rotated.size.x, native_box.size.z / rotated.size.z)
	visual.scale = Vector3.ONE * factor
	visual.position = Vector3(native_box.get_center().x, native_box.position.y, native_box.get_center().z) - visual.basis * Vector3(box.get_center().x, box.position.y, box.get_center().z)
	var hidden := []
	for mesh: MeshInstance3D in base.find_children("*", "MeshInstance3D", true, false):
		if mesh.visible:
			hidden.append(mesh)
			mesh.hide()
	visual.name = "RosterAppearance"
	base.add_child(visual)
	var pivot := visual.find_child("Tourelle_01*" if russian else "Turret", true, false) as Node3D
	var native := base.find_child("Turret", true, false) as Node3D
	if not native or native == pivot:
		native = vehicle.get("_mg") as Node3D
	var wheels := visual.find_children("Wheel*", "MeshInstance3D", true, false)
	var radius := maxf(0.1, float(wheels[0].get_aabb().size.y) * factor * absf(base.scale.y) * 0.5) if wheels else 1.0
	_rigs[vehicle.get_instance_id()] = {"vehicle":vehicle, "visual":visual, "hidden":hidden, "pivot":pivot, "native":native, "offset":pivot.rotation.y if pivot else 0.0, "wheels":wheels, "radius":radius}


func _bounds(root: Node3D) -> AABB:
	var box := AABB()
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if not mesh.visible or not mesh.mesh:
			continue
		var t := Transform3D.IDENTITY
		var node: Node3D = mesh
		while node != root:
			t = node.transform * t
			node = node.get_parent() as Node3D
		var part := t * mesh.get_aabb()
		box = box.merge(part) if box.has_volume() else part
	return box


func _load_model(path: String) -> PackedScene:
	if not _cache.has(path):
		_cache[path] = null
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(path, state) != OK:
			return null
		var root := doc.generate_scene(state)
		if root:
			var packed := PackedScene.new()
			if packed.pack(root) == OK:
				_cache[path] = packed
			root.free()
	return _cache[path]


func _restore(rig: Dictionary) -> void:
	for node in rig.hidden:
		if is_instance_valid(node):
			node.show()
	if is_instance_valid(rig.visual):
		rig.visual.queue_free()


func _exit_tree() -> void:
	for rig: Dictionary in _rigs.values():
		_restore(rig)
