extends CanvasLayer
## Defilade 基地与前哨建筑禁建缓冲区 MOD
## 在主基地、前线基地（FOB）和前哨基地外围划定清晰的禁建缓冲带，防止玩家贴着基地放工厂/兵营导致出兵和补给车卡死。
## 建造设施时在地面显示红色禁建圈，鼠标落入禁建区时阻止放置并提示原因；单人与多人联机均生效。

const RING_SEGMENTS := 72
const LARGE_FACILITY_GAP := 12.0   # 工厂、停机坪等重型出兵建筑额外留空（米）
const SMALL_BUILDING_GAP := 9.0    # 兵营、医疗帐篷、工事建筑等额外留空（米）
const OUTPOST_MIN_HALF := 11.0
const RING_COL := Color(1.0, 0.28, 0.22, 0.85)
const RING_WARN_COL := Color(1.0, 0.45, 0.12, 0.96)

var _fob_pad := 14.0
var _tool_facility: Variant = null
var _guarded_tools: Array[int] = []
var _large_facilities: Array[int] = []
var _compat := false
var _mesh_node: MeshInstance3D
var _mesh: ImmediateMesh
var _mat: StandardMaterial3D
var _world_id := 0
var _warn_label: Label
var _flash_t := 0.0
var _blocked_now := false


func _ready() -> void:
	layer = 96
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	set_process_input(false)
	var cmd_script := load("res://scripts/ui/command.gd") as Script
	var fob_script := load("res://scripts/logistics/fob.gd") as Script
	var fac_script := load("res://scripts/logistics/facility.gd") as Script
	if null in [cmd_script, fob_script, fac_script]:
		return
	var fob_c := fob_script.get_script_constant_map()
	if fob_c.has("PAD"):
		_fob_pad = float(fob_c["PAD"])
	var cmd_c := cmd_script.get_script_constant_map()
	var tools: Dictionary = cmd_c.get("Tool", {})
	_tool_facility = cmd_c.get("TOOL_FACILITY", null)
	for key: String in ["BUNKER_FORT", "TOWER", "BUNKER", "TANKPIT", "RADAR"]:
		if tools.has(key):
			_guarded_tools.append(int(tools[key]))
	var fac_kinds: Dictionary = fac_script.get_script_constant_map().get("Kind", {})
	for key: String in ["FACTORY", "HELIPAD"]:
		if fac_kinds.has(key):
			_large_facilities.append(int(fac_kinds[key]))
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.no_depth_test = true
	_mat.vertex_color_use_as_albedo = true
	_build_ui()
	_compat = true
	set_process(true)
	set_process_input(true)
	print("[基地禁建区] 已加载：基地与前哨外围保留出兵与补给通道。")


func _build_ui() -> void:
	_warn_label = Label.new()
	_warn_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warn_label.add_theme_font_size_override("font_size", 16)
	_warn_label.add_theme_color_override("font_color", Color("ff8066"))
	_warn_label.add_theme_constant_override("outline_size", 5)
	_warn_label.add_theme_color_override("font_outline_color", Color(0.06, 0.05, 0.05))
	_warn_label.text = "距离基地/前哨过近，请留出出兵通道"
	add_child(_warn_label)
	_warn_label.hide()


func _battle() -> Node:
	var game := get_tree().current_scene
	if game == null or not game.has_method(&"net_build_match") or game.get("command") == null:
		return null
	var cfg: Object = game.get("cfg")
	return game if cfg != null and not cfg.get("backdrop") and not game.get("match_over") else null


func _is_guarded_building(command: Node) -> bool:
	if not bool(command.get("build_mode")) or bool(command.get("spectating")) or bool(command.get("_erasing")):
		return false
	if not command.has_method(&"area_tool") or not bool(command.call(&"area_tool")):
		return false
	var tool_id: int = int(command.get("tool"))
	if tool_id in _guarded_tools:
		return true
	return _facility_kind_of(tool_id) >= 0


func _facility_kind_of(tool_id: int) -> int:
	if _tool_facility is Array and tool_id >= 0 and tool_id < (_tool_facility as Array).size():
		return int(_tool_facility[tool_id])
	if _tool_facility is PackedInt32Array and tool_id >= 0 and tool_id < (_tool_facility as PackedInt32Array).size():
		return int(_tool_facility[tool_id])
	if _tool_facility is Dictionary:
		return int((_tool_facility as Dictionary).get(tool_id, -1))
	return -1


func _extra_gap_for(command: Node) -> float:
	var fk := _facility_kind_of(int(command.get("tool")))
	return LARGE_FACILITY_GAP if fk in _large_facilities else SMALL_BUILDING_GAP


func _base_zones(game: Node, extra_gap: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var supply: Node = game.get("supply")
	if not is_instance_valid(supply):
		return out
	var fobs: Variant = supply.get("fobs")
	if not (fobs is Array):
		return out
	for fob in (fobs as Array):
		if not is_instance_valid(fob) or float(fob.get("hp")) <= 0.0:
			continue
		var center: Vector3 = (fob as Node3D).global_position
		var outpost: Variant = fob.get("outpost")
		var is_outpost := outpost != null
		if is_outpost and outpost is Object:
			var oc: Variant = outpost.get("centre")
			if oc is Vector3 and (oc as Vector3).is_finite():
				center = oc
		var base_half := maxf(_fob_pad * 0.5, OUTPOST_MIN_HALF) if is_outpost else _fob_pad * 0.5
		out.append({
			"center": center,
			"team": int(fob.get("team")),
			"ring_r": base_half + extra_gap,
		})
	return out


func _check_blocked(game: Node, command: Node) -> Dictionary:
	var at: Vector3 = command.call(&"_area_at")
	if not at.is_finite():
		return {"blocked": false, "zones": []}
	var extra_gap := _extra_gap_for(command)
	var bld_half := maxf(float(command.call(&"_area_pad")) * 0.5, 2.0)
	var zones := _base_zones(game, extra_gap)
	var hit_idx := -1
	for i in zones.size():
		var z: Dictionary = zones[i]
		var c: Vector3 = z["center"]
		var need_r: float = float(z["ring_r"]) + bld_half
		var d := Vector2(at.x - c.x, at.z - c.z).length()
		if d < need_r:
			hit_idx = i
			break
	return {"blocked": hit_idx >= 0, "hit": hit_idx, "zones": zones}


func _ensure_mesh(game: Node) -> void:
	if game.get_instance_id() == _world_id and is_instance_valid(_mesh_node):
		return
	if is_instance_valid(_mesh_node):
		_mesh_node.queue_free()
	_world_id = game.get_instance_id()
	_mesh = ImmediateMesh.new()
	_mesh_node = MeshInstance3D.new()
	_mesh_node.name = "BaseNoBuildRings"
	_mesh_node.mesh = _mesh
	_mesh_node.material_override = _mat
	_mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.add_child(_mesh_node)


func _clear_mesh() -> void:
	if is_instance_valid(_mesh_node) and _mesh != null:
		_mesh.clear_surfaces()


func _process(delta: float) -> void:
	if not _compat:
		return
	if _flash_t > 0.0:
		_flash_t = maxf(0.0, _flash_t - delta)
	var game := _battle()
	if game == null:
		_blocked_now = false
		_warn_label.hide()
		_clear_mesh()
		return
	var command: Node = game.get("command")
	if not _is_guarded_building(command):
		_blocked_now = false
		_warn_label.hide()
		_clear_mesh()
		return
	var res := _check_blocked(game, command)
	_blocked_now = bool(res["blocked"])
	var hit_idx: int = int(res.get("hit", -1))
	var zones: Array = res["zones"]
	_ensure_mesh(game)
	_mesh.clear_surfaces()
	var terrain: Object = game.get("terrain")
	var has_h := terrain != null and terrain.has_method(&"height_at")
	var my_team: int = int(command.get("team"))
	var any_ring := false
	for i in zones.size():
		var z: Dictionary = zones[i]
		if int(z["team"]) != my_team and i != hit_idx:
			continue
		if not any_ring:
			_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
			any_ring = true
		var c: Vector3 = z["center"]
		var r: float = float(z["ring_r"])
		var col := RING_WARN_COL if i == hit_idx else RING_COL
		for k in RING_SEGMENTS:
			if k % 2 == 1 and i != hit_idx:
				continue
			var a0 := TAU * float(k) / float(RING_SEGMENTS)
			var a1 := TAU * float(k + 1) / float(RING_SEGMENTS)
			var x0 := c.x + cos(a0) * r
			var z0 := c.z + sin(a0) * r
			var x1 := c.x + cos(a1) * r
			var z1 := c.z + sin(a1) * r
			var y0 := (float(terrain.call(&"height_at", x0, z0)) if has_h else c.y) + 0.35
			var y1 := (float(terrain.call(&"height_at", x1, z1)) if has_h else c.y) + 0.35
			_mesh.surface_set_color(col)
			_mesh.surface_add_vertex(Vector3(x0, y0, z0))
			_mesh.surface_set_color(col)
			_mesh.surface_add_vertex(Vector3(x1, y1, z1))
	if any_ring:
		_mesh.surface_end()
	if _blocked_now or _flash_t > 0.0:
		var mp := get_viewport().get_mouse_position()
		_warn_label.position = mp + Vector2(18.0, -34.0)
		_warn_label.modulate = Color(1.0, 0.95, 0.85) if _flash_t > 0.0 else Color(1.0, 1.0, 1.0, 0.92)
		_warn_label.show()
	else:
		_warn_label.hide()


func _input(event: InputEvent) -> void:
	if (not _compat or not event is InputEventMouseButton or not event.pressed
			or event.button_index != MOUSE_BUTTON_LEFT):
		return
	var game := _battle()
	if game == null or game.get("_noinput") or get_tree().paused:
		return
	var pause_menu: Node = game.get("pause_menu")
	if is_instance_valid(pause_menu) and pause_menu.get("is_open"):
		return
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered != null and hovered.mouse_filter == Control.MOUSE_FILTER_STOP:
		return
	var command: Node = game.get("command")
	if not _is_guarded_building(command):
		return
	var res := _check_blocked(game, command)
	if bool(res["blocked"]):
		_flash_t = 0.65
		var audio: Object = game.get("audio")
		if audio != null and audio.has_method(&"play"):
			audio.call(&"play", "ui_tick", Vector3.ZERO, 0.75, -8.0)
		get_viewport().set_input_as_handled()
