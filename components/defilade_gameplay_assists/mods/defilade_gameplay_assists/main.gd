extends Node

func _ready() -> void:
	if not preload("compatibility.gd").supports_current_game():
		return
	var config := ConfigFile.new()
	config.load(get_script().resource_path.get_base_dir().path_join("mod.cfg"))
	if config.get_value("mod", "tooltips", true):
		add_child(preload("tooltips.gd").new())
	if config.get_value("mod", "placement", true):
		var placement := preload("placement.gd").new()
		add_child(placement)
		var warning := placement.get("_warn_label") as Label
		var look := load("res://scripts/ui/console_look.gd") as Script
		if warning and look and look.has_method("inter"):
			warning.add_theme_font_override("font", look.call("inter", 600))
		placement.tree_exiting.connect(func():
			var mesh := placement.get("_mesh_node") as Node
			if is_instance_valid(mesh):
				mesh.queue_free(), CONNECT_ONE_SHOT)
