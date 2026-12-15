extends Node

func _ready() -> void:
	var build: Dictionary = load("res://scripts/core/build_stamp.gd").get_script_constant_map()
	if build.get("VERSION") != "0.1.238" or build.get("STAMP") != "15 Dec 13:13":
		return
	var config := ConfigFile.new()
	config.load(get_script().resource_path.get_base_dir().path_join("mod.cfg"))
	if config.get_value("mod", "tooltips", true):
		add_child(preload("tooltips.gd").new())
	if config.get_value("mod", "placement", true):
		var placement := preload("placement.gd").new()
		add_child(placement)
		var warning := placement.get("_warn_label") as Label
		if warning:
			warning.add_theme_font_override("font", load("res://scripts/ui/console_look.gd").call("inter", 600))
		placement.tree_exiting.connect(func():
			var mesh := placement.get("_mesh_node") as Node
			if is_instance_valid(mesh):
				mesh.queue_free(), CONNECT_ONE_SHOT)
