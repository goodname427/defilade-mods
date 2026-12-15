extends CanvasLayer

const HOVER_DELAY := 0.35
const MARGIN := 12.0
const GAP := 9.0
const BODY_WIDTH := 284.0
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
	if not style or not style.has_method("pane_panel") or not style.has_method("heading") or not style.has_method("hint"):
		_tip.free()
		set_process(false)
		return
	style.call("pane_panel", _tip, INSET)
	add_child(_tip)
	_tip.hide()
	var copy := VBoxContainer.new()
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.add_theme_constant_override("separation", 6)
	_tip.add_child(copy)
	_title = style.call("heading", "")
	_body = style.call("hint", "")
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
	var width := minf(BODY_WIDTH, maxf(1.0, bounds.size.x - 2.0 * (MARGIN + INSET)))
	if _body.custom_minimum_size.x != width:
		_title.custom_minimum_size.x = width
		_body.custom_minimum_size.x = width
		_title.size.x = width
		_body.size.x = width
	var transform := card.get_global_transform_with_canvas()
	var near := transform * Vector2.ZERO
	var far := transform * card.size
	_tip.reset_size()
	var tip_size := _tip.size
	var x := near.x - tip_size.x - GAP
	if x < bounds.position.x + MARGIN:
		x = far.x + GAP
	_tip.position = Vector2(
		clampf(x, bounds.position.x + MARGIN, maxf(bounds.position.x + MARGIN, bounds.end.x - MARGIN - tip_size.x)),
		clampf(near.y, bounds.position.y + MARGIN, maxf(bounds.position.y + MARGIN, bounds.end.y - MARGIN - tip_size.y))
	)
