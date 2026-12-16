extends "survival.gd"

func map_policy(_option: int) -> Dictionary:
	return _defense_map.policy()


func map_preview(_option: int, code: String) -> Texture2D:
	return _defense_map.preview(code)


func configure_lobby_map(cfg: RefCounted, code: String) -> void:
	if _defense_map.configure(cfg, code):
		cfg.set_meta(MODE_TAG, true)
		_arm_map()


func room_version() -> String:
	return preload("compatibility.gd").MOD_VERSION


func room_hint() -> String:
	return "合作防守  /  同队独立席位，房主设置地图与尸潮"


func room_prepare(session: Node) -> bool:
	if not _coop.open(session):
		return false
	_arm_map()
	return true


func room_close() -> void:
	_coop.close_room()


func launch_room(room: Node, seats: Dictionary) -> bool:
	_coop.begin(seats)
	return await start_coop_match(seats.size(), room)


func lobby_presets(_option: int) -> Array:
	return T.PRESETS.keys()


func lobby_hint(_option: int) -> String:
	return "双人合作，守住不断增强的尸潮。两人坐左侧，右侧留一个 AI。房主可调整对局设置，队友确认后准备。"


func lobby_rules(preset: String, packed: String) -> Dictionary:
	if not T.PRESETS.has(preset):
		return {}
	if packed.is_empty():
		return Survival.normalise_options(T.preset(preset))
	# Stable field order within this provider version. No object deserialization.
	var fields := packed.split(",")
	if fields.size() != Survival.OPTIONS.size():
		return {}
	var result := {}
	var i := 0
	for key in Survival.OPTIONS:
		var text := fields[i]
		if text.length() > 5 or not text.is_valid_int() or str(int(text)) != text:
			return {}
		result[key] = int(text)
		i += 1
	return result if Survival.normalise_options(result) == result else {}


func pack_lobby_rules(draft: Dictionary) -> Dictionary:
	var rules := Survival.normalise_options(draft)
	var names := T.PRESETS.keys()
	for i in names.size():
		if rules == Survival.normalise_options(T.preset(names[i])):
			return {"preset":i, "data":""}
	var fields := PackedStringArray()
	for key in Survival.OPTIONS:
		fields.append(str(rules[key]))
	return {"preset":0, "data":",".join(fields)}


func launch_lobby(game: Node, session: Node, hosting: bool, rules: Dictionary) -> bool:
	# Steam has already built and synchronised the original map and seats.
	# Never replace that match, initiate a second connection or change its seed.
	var cfg: Object = game.get("cfg")
	if not _defense_map.matches(cfg) or cfg.mode != _config.get_script_constant_map().Mode.RTS or cfg.infantry or rules.is_empty():
		return false
	cfg.set_meta(MODE_TAG, true)
	if not hosting:
		return true
	if session.clients.size() != 1 or is_instance_valid(_run):
		return false
	_coop.begin({1:0, session.clients.keys()[0]:1})
	_set_survival_economy()
	return _begin_survival(game, randi_range(1, 999999), 2, rules)
