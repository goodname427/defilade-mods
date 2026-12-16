extends RefCounted
## Stable lobby codes select layouts. Terrain uses the native country builder,
## so the three settlements form a ring instead of occupying the centre.
const PRESETS := {
	"A1-0C3T-R0H0W0-F-DK": [488, 2, "环村 · 草地"],
	"W1-0C3T-R0H0W0-F-A9": [369, 3, "环村 · 雪地"],
	"D1-0C3T-R0H0W0-F-BQ": [422, 1, "环村 · 沙漠"],
}
var _previews := {}


func policy() -> Dictionary:
	var labels := {}
	var notes := {}
	for code: String in PRESETS:
		labels[code] = PRESETS[code][2]
		notes[code] = "520 米 · 3 座村庄 · 中央基地 · 四面来袭"
	return {"allow":[11], "default_map":11, "gen_codes":PRESETS.keys(),
		"gen_labels":labels, "gen_descriptions":notes}


func preview(code: String) -> Texture2D:
	if not PRESETS.has(code):
		return null
	if not _previews.has(code):
		var data: Array = PRESETS[code]
		var renderer: Script = load(get_script().resource_path.get_base_dir().path_join("defense_preview.gd"))
		_previews[code] = renderer.call("render", data[0], data[1])
	return _previews[code]


func configure(cfg: RefCounted, code: String) -> bool:
	if not PRESETS.has(code):
		return false
	var data: Array = PRESETS[code]
	load("res://scripts/ui/map_pick.gd").call("configure", cfg, 4, 0, "")
	cfg.set("mapgen", "")
	cfg.set("campaign_half", 0.0)
	for flag in ["real_east", "real_autumn", "desert_map", "desert_river", "autumn"]:
		cfg.set(flag, false)
	cfg.set("layout", cfg.get_script().get_script_constant_map().Layout.COUNTRY)
	cfg.set("style", data[1])
	cfg.set("country_size", 0)
	cfg.set("scale_index", 3)
	cfg.set("map_seed", data[0])
	cfg.set("supply_lines", false)
	return true


func matches(cfg: RefCounted) -> bool:
	if not cfg or cfg.get("backdrop") or cfg.get("mapgen") != "":
		return false
	for data: Array in PRESETS.values():
		if cfg.get("map_seed") == data[0] and cfg.get("style") == data[1]:
			return cfg.get("layout") == cfg.get_script().get_script_constant_map().Layout.COUNTRY
	return false
