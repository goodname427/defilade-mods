extends CanvasLayer

const HOVER_DELAY := 0.35
const MARGIN := 12.0
const GAP := 20.0
const BODY_WIDTH := 312.0
const INSET := 12.0

var _tip: PanelContainer
var _title: Label
var _body: Label
var _card: BaseButton
var _hover_time := 0.0


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_tip = PanelContainer.new()
	_tip.name = "UnitDescription"
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: Script = load("res://scripts/ui/menu_style.gd")
	if not style or not style.has_method("heading") or not style.has_method("hint"):
		_tip.free()
		set_process(false)
		return
	# Use a local dark surface so the map cannot wash out the menu text.
	var box := StyleBoxFlat.new()
	box.set_content_margin_all(INSET)
	box.set_corner_radius_all(4)
	box.bg_color = Color("131617f5")
	box.set_border_width_all(1)
	box.border_color = Color("67665f")
	box.shadow_size = 4
	box.shadow_color = Color(0, 0, 0, 0.4)
	_tip.add_theme_stylebox_override("panel", box)
	add_child(_tip)
	_tip.hide()
	var copy := VBoxContainer.new()
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.add_theme_constant_override("separation", 6)
	_tip.add_child(copy)
	_title = style.call("heading", "")
	_body = style.call("hint", "")
	_title.add_theme_color_override("font_color", Color("f4dca8"))
	_title.add_theme_font_size_override("font_size", 19)
	_body.add_theme_color_override("font_color", Color("f8f8f5"))
	_body.add_theme_font_size_override("font_size", 17)
	_body.add_theme_constant_override("line_spacing", 3)
	for label in [_title, _body]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		copy.add_child(label)


func _process(delta: float) -> void:
	_update_hover(get_viewport().gui_get_hovered_control(), delta)


func _update_hover(hovered: Control, delta: float) -> void:
	while hovered and not hovered is BaseButton:
		hovered = hovered.get_parent_control()
	var card := hovered as BaseButton
	var game := get_tree().current_scene
	var command: Node
	if card != null and game != null and game.has_method("net_build_match"):
		command = game.get("command") as Node
		if command != null and command.has_method("tool_label") and command.get_script().has_method("tool_note"):
			var sidebar := command.get("_rts_sidebar") as CanvasLayer
			if sidebar == null or not sidebar.visible or not card.is_visible_in_tree() or card.get_parent() != sidebar.get("_grid") or not card.get("is_unit") or not card.tooltip_text.is_empty():
				command = null
		else:
			command = null
	if command == null:
		card = null

	if not is_instance_valid(_card) or card != _card:
		_card = card
		_hover_time = 0.0
		_tip.hide()
	if card == null:
		return

	_hover_time += delta
	if _hover_time < HOVER_DELAY:
		return
	if not _tip.visible:
		var tool: int = card.get("tool")
		var script := command.get_script() as Script
		var description := String(script.call("tool_note", tool, int(command.get("team")))).strip_edges()
		if description.is_empty():
			return
		_title.text = tr(String(command.call("tool_label", tool)))
		_body.text = tr(description)
		_tip.show()
	_place(card)


func _place(card: BaseButton) -> void:
	var bounds := get_viewport().get_visible_rect()
	# Anchor every column outside the grid and shrink to the wider free side.
	var grid := card.get_parent_control()
	var area := grid.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, grid.size)
	var left := area.position.x - bounds.position.x
	var right := bounds.end.x - area.end.x
	var available := maxf(left, right) - MARGIN - GAP - 2.0 * INSET
	var width := clampf(available, 1.0, BODY_WIDTH)
	if _body.custom_minimum_size.x != width:
		_title.custom_minimum_size.x = width
		_body.custom_minimum_size.x = width
		_title.size.x = width
		_body.size.x = width
	var near := card.get_global_transform_with_canvas() * Vector2.ZERO
	_tip.reset_size()
	var tip_size := _tip.size
	var x := area.position.x - tip_size.x - GAP
	if right > left:
		x = area.end.x + GAP
	_tip.position = Vector2(
		clampf(x, bounds.position.x + MARGIN, maxf(bounds.position.x + MARGIN, bounds.end.x - MARGIN - tip_size.x)),
		clampf(near.y, bounds.position.y + MARGIN, maxf(bounds.position.y + MARGIN, bounds.end.y - MARGIN - tip_size.y))
	)
