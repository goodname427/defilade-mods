extends CanvasLayer

const Survival := preload("match.gd")
const Coop := preload("coop.gd")
const ZombieVisual := preload("zombie_visual.gd")
const MODE_TAG := &"defilade_zombie_survival"
const PLAY_MODES := &"defilade_play_modes"
const MODE_TITLES: Array[String] = ["僵尸求生"]

var _defense_map := preload("defense_map.gd").new()
var _net: Script
var _battle_type: Script
var _grounds: Script
var _config: Script
const TRAINER_API := &"defilade_match_trainer_v1"
var _trainer: RefCounted
var _catalog: Node
var _game: Node
var _run: Node
var _coop: Node
var _view: Dictionary = {}
var _field: Control
var _building := false
var _economy: RefCounted
var _previous_economy := {}
var _balance_script: Script
var _previous_balance_economy := true
var _supply_script: Script
var _previous_lorry_refunds := true
var _night_tint: ColorRect
var _original_help: Node
var _help: Node
var _banner: Control
var _result: CanvasLayer
var _sight: Script
var _original_dark:=0.0
var _end_type:Script
var _show_native_end:=true
var _point_script: Script
var _worth_script: Script
var _surrender_script: Script
var _previous_surrender := true
var _aura_script: Script
var _previous_aura := true
var _previous_points := -1
var _fob_script: Script
var _capture_reach := 0.0
var _ammo_truck: Script
var _previous_truck := true
var _previous_main_lorry := true
var _coming: Script
var _previous_coming := true
var _previous_worth := true
var _before_offer := {}
var _match_options := Survival.defaults()
var _next_ui := 0.0


func mode_description(_option: int) -> String:
	return "修筑工事，生产载具，守住逐波增强的尸潮。"


func _ready() -> void:
	layer = 102
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not preload("compatibility.gd").supports_current_game():
		set_process(false)
		set_physics_process(false)
		return
	_net = load("res://scripts/core/net.gd")
	_battle_type = load("res://scripts/core/auto_battle.gd")
	_grounds = load("res://scripts/modes/sandbox_ground.gd")
	_config = load("res://scripts/core/match_config.gd")
	_night_tint = ColorRect.new()
	_night_tint.color = Color(0.035, 0.08, 0.16, 0.25)
	_night_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_night_tint)
	_night_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_night_tint.hide()
	_coop = Coop.new()
	add_child(_coop)
	_coop.attach(self, _net)


func _process(delta: float) -> void:
	var current := get_tree().current_scene
	if not is_instance_valid(current) or not current.has_method("net_build_match"):
		return
	if not is_instance_valid(_catalog) and Engine.has_meta(PLAY_MODES):
		_catalog = Engine.get_meta(PLAY_MODES) as Node
		_catalog.call("register", MODE_TAG, self, MODE_TITLES)
	var api: RefCounted = Engine.get_meta(TRAINER_API) if Engine.has_meta(TRAINER_API) else null
	if api != _trainer:
		if _trainer:
			_trainer.call("unregister", MODE_TAG, self)
		_trainer = api
		if _trainer:
			_trainer.call("register", MODE_TAG, self, "mode")
	var config: Object = current.get("cfg")
	if is_instance_valid(_game) and (current != _game or current.get("_menu_backdrop")
			or config == null or not config.has_meta(MODE_TAG) and (_coop == null or not _coop.is_survival_config(config))):
		_clear_match()
	if is_instance_valid(_game):
		_keep_neutrals_unselected()
		_hide_lorries()
	if not is_instance_valid(_run):
		if _coop != null and _coop.has_remote_view(current):
			_show_remote(current, delta)
		return
	_next_ui -= delta
	if _next_ui <= 0.0:
		_next_ui = 0.2
		_view = _run.snapshot()
		_render(_view)


func _physics_process(delta: float) -> void:
	if is_instance_valid(_run) and (_offline() or _coop != null and _net.call("is_host") and _coop.ready_to_play()):
		_run.tick(delta)


func _offline() -> bool:
	return _net != null and int(_net.get("role")) == 0


func _exit_tree() -> void:
	_disarm_map()
	if _trainer:
		_trainer.call("unregister", MODE_TAG, self)
	_restore_banner()
	_restore_help()
	_restore_economy()
	if is_instance_valid(_catalog):
		_catalog.call("unregister", MODE_TAG, self)


# The trainer is optional. Only survivors own seats in this scenario.
func trainer_seats(_current: Node) -> Array:
	var result := []
	if is_instance_valid(_run):
		for seat in _run._player_count:
			if not _run._departed.has(seat):
				result.append(Vector2i(0, seat))
	return result


func trainer_actions(game: Node) -> Dictionary:
	if not is_instance_valid(_coop) or not _coop.is_survival_config(game.get("cfg")):
		return {}
	if not _net.call("is_client") and (not is_instance_valid(_run) or _run.finished or _game != game):
		return {}
	return {
		"small": ["补给 +250", "seat"],
		"large": ["补给 +1000", "seat"],
		"men": ["人力 +5", "seat"],
		"ammo": ["基地弹药 +10（全队）", "team"]
	}


func trainer_apply(game: Node, key: String, team: int, seat: int) -> String:
	if not trainer_actions(game).has(key) or not trainer_seats(game).has(Vector2i(team, seat)) or not (_offline() or _coop.ready_to_play()):
		return "等待防守队员就绪"
	var supply: Node = game.get("supply")
	match key:
		"small", "large":
			supply.credit(team, 250.0 if key == "small" else 1000.0, seat)
		"men":
			supply.credit_men(team, 5.0, seat)
		"ammo":
			var base := _run._nearest_base(_run.defense.origin) as Node3D
			if not is_instance_valid(base):
				return "没有可用的基地"
			_run._store_ammo(base, 10)
	return trainer_actions(game)[key][0]


# Arm only for a survival launch. The guest receives a serialized config
# without metadata, so also verify the layout and seed before binding.
func _arm_map() -> void:
	if not get_tree().node_added.is_connected(_prepare_terrain):
		get_tree().node_added.connect(_prepare_terrain)


func _disarm_map() -> void:
	if not is_inside_tree():
		return
	if get_tree().node_added.is_connected(_prepare_terrain):
		get_tree().node_added.disconnect(_prepare_terrain)


func _prepare_terrain(node: Node) -> void:
	if node.name != &"Arena" and node.name != &"Supply":
		return
	var game := get_tree().current_scene
	if not game or not _defense_map.matches(game.get("cfg")):
		return
	if node == game.get("arena"):
		node.set("bare_country", true)
	elif node == game.get("supply") and node.get("game") == null:
		_disarm_map()
		var ext := load(get_script().resource_path.get_base_dir().path_join("defense_supply.gd")) as Script
		if ext and ext.can_instantiate():
			node.set_script(ext)
			game.get("arena").get("spawns")[0] = Vector3(0, 0, -24)


func launch_solo(option: int, map: int, menu: CanvasLayer) -> bool:
	if not _offline() or _building or option != 1:
		return false
	return await _start_match(-1, 1, {"id": map, "size": int(menu.get("map_size")), "code": str(menu.get("gen_code"))})


func start_coop_match(players: int, lobby: Node = null) -> bool:
	if not _net.call("is_host") or _building or is_instance_valid(_run):
		return false
	if players < 2 or players > Coop.MAX_PLAYERS:
		return false
	return await _start_match(-1, players, {}, lobby)


func _start_match(seed_value: int, players: int, map := {}, lobby: Node = null) -> bool:
	var game := get_tree().current_scene
	if game == null or game.get("tester_menu") == null:
		return false
	_building = true
	var builder: RefCounted = _battle_type.new()
	builder.call("clear", 0)
	builder.call("clear", 1)
	builder.call("set_ground", int(_grounds.get_script_constant_map().Ground.TOWNS), 0)
	var cfg: RefCounted = builder.call("config", false)
	var constants := _config.get_script_constant_map()
	cfg.set("mode", constants.Mode.RTS)
	cfg.set("sandbox_ground", -1)
	var code := ""
	if not map.is_empty() and int(map.id) == 11:
		code = str(map.code)
	elif is_instance_valid(lobby) and lobby.call("configure_match_map", cfg, 2):
		code = str(cfg.get("mapgen"))
	if not _defense_map.configure(cfg, code):
		_building = false
		return false
	cfg.set("auto_battle", false)
	# Use the native side-page values for both solo and direct co-op.
	# Steam already applies West's army and fog via RTSLobby.lobby_config.
	var menu: CanvasLayer = game.get("tester_menu")
	var faction := int(menu.get("faction_idx"))
	var fog := int(menu.get("fog_idx"))
	cfg.call("set_factions", faction, 0 if faction == 1 else 1)
	cfg.set("rts_fog", fog != 0)
	cfg.set("black_fog", fog == 2)
	cfg.set("versus", true)
	cfg.set("rts_tickets", Coop.MODE_TICKETS)
	var rules := Survival.normalise_options(_match_options)
	cfg.set("rts_supply", int(rules.starting_supply) * players)
	if players > 1:
		cfg.call("set_seats", 2, players)
	var seed_used := seed_value if seed_value >= 0 else randi_range(1, 999999)
	cfg.set_meta(MODE_TAG, true)
	cfg.set_meta(&"defilade_local_simulation", true)
	_set_survival_economy()
	_arm_map()
	await game.call("net_build_match", cfg)
	_disarm_map()
	_building = false
	if not is_instance_valid(game) or game.get("supply") == null:
		_restore_economy()
		return false
	return _begin_survival(game, seed_used, players, rules)


func _begin_survival(game: Node, seed_used: int, players: int, rules: Dictionary) -> bool:
	var net_game := game.get_node_or_null("NetGame")
	# Fingerprint the generated map before applying survival-only changes.
	var map_fingerprint: Dictionary = net_game.call("fingerprint") if players > 1 and is_instance_valid(net_game) else {}
	# This scenario owns enemy orders and victory rules, while the RTS economy keeps running.
	var commander: Node = game.get("rts_commander")
	if is_instance_valid(commander):
		commander.process_mode = Node.PROCESS_MODE_DISABLED
	_remove_capture_rules(game)
	var match_run := Survival.new()
	match_run.name = "ZombieSurvival"
	game.add_child(match_run)
	if not match_run.begin(game, seed_used, players, rules):
		match_run.queue_free()
		_restore_economy()
		game.call_deferred("_quit_to_tester_menu")
		return false
	# Clients check the original map before replaying the host's deployment and world changes.
	if not map_fingerprint.is_empty():
		net_game.set("_fp_cache", map_fingerprint)
	_game = game
	_run = match_run
	_view = _run.snapshot()
	_render(_view)
	return true


# The network offer applies the host's RTS settings before building the guest world.
# Remember the guest's original values while still in the lobby.
const ECONOMY_FIELDS := ["mp_start", "mp_refill", "mp_point_bonus", "town_bonus", "truck_cost", "trucks_per_fob", "fob_ammo_max"]


func remember_lobby_settings() -> void:
	if not _before_offer.is_empty() or not _previous_economy.is_empty():
		return
	var settings: Object = load("res://scripts/core/rts_settings.gd").call("i")
	for field in ECONOMY_FIELDS:
		_before_offer[field] = settings.get(field)
	_before_offer.points = load("res://scripts/logistics/capture_points.gd").get("_off")


func forget_lobby_settings() -> void:
	_before_offer.clear()


func _remove_capture_rules(world: Node) -> void:
	# Keep the terrain, remove the RTS ownership records.
	var supply: Node = world.get("supply")
	for town in supply.get("towns"):
		for item in [town.label, town.flag]:
			if is_instance_valid(item):
				item.queue_free()
	supply.get("towns").clear()
	supply.get("town_seconds").clear()


func _set_survival_economy() -> void:
	if not _previous_economy.is_empty():
		return
	var settings: Script
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if entry.get("class") == &"CapturePoints":
			_point_script = load(entry.path) as Script
		elif entry.get("class") == &"Fob":
			_fob_script = load(entry.path) as Script
		elif entry.get("class") == &"BaseComing":
			_coming = load(entry.path) as Script
		elif entry.get("class") == &"AmmoTruck":
			_ammo_truck = load(entry.path) as Script
		elif entry.get("class") == &"Surrender":
			_surrender_script = load(entry.path) as Script
		elif entry.get("class") == &"MatchEndScreen":
			_end_type=load(entry.path) as Script
			_show_native_end=_end_type.get("enabled")
			_end_type.set("enabled",false)
		elif entry.get("class") == &"MenuMusic":
			ZombieVisual.sfx_bus=load(entry.path).call("sfx_bus")
		elif entry.get("class") == &"AmmoAura":
			_aura_script = load(entry.path) as Script
		elif entry.get("class") == &"BaseWorth":
			_worth_script = load(entry.path) as Script
		elif entry.get("class") == &"RtsSettings":
			settings = load(entry.path) as Script
		elif entry.get("class") == &"SkirmishBalance":
			_balance_script = load(entry.path) as Script
		elif entry.get("class") == &"SupplyNet":
			_supply_script = load(entry.path) as Script
	if settings == null:
		return
	_economy = settings.call("i")
	if _fob_script != null:
		_capture_reach = _fob_script.get("CAPTURE_REACH")
		_fob_script.set("CAPTURE_REACH", -1.0)
	if _ammo_truck != null:
		_previous_truck = _ammo_truck.get("enabled")
		_ammo_truck.set("enabled", false)
	# A horde has no prison or faction economy to take surrendering survivors.
	if _surrender_script != null:
		_previous_surrender = _surrender_script.get("enabled")
		_surrender_script.set("enabled", false)
	# CapturePoints.enabled() gates post construction, radar markers and point income.
	# NetGame includes this switch in its world-generation settings.
	if _point_script != null:
		_previous_points = _before_offer.get("points", _point_script.get("_off"))
		_point_script.set("_off", 1)
	if _worth_script != null:
		_previous_worth = _worth_script.get("on")
		_worth_script.set("on", false)
	# Survival already issues stock to depleted squads. The native aura would
	# also open a crate on spawn to top up everyone's initial loadout.
	if _aura_script != null:
		_previous_aura = _aura_script.get("on")
		_aura_script.set("on", false)
	for property in ECONOMY_FIELDS:
		_previous_economy[property] = _before_offer.get(property, _economy.get(property))
	_economy.set("mp_start", 0.0)
	_economy.set("mp_refill", 0.0)
	_economy.set("mp_point_bonus", 0.0)
	_economy.set("town_bonus", 0.0)
	if _supply_script != null:
		_previous_main_lorry = bool(_supply_script.get("main_lorry_on"))
		_supply_script.set("main_lorry_on", false)
		_previous_lorry_refunds = bool(_supply_script.get("refund_on"))
		_supply_script.set("refund_on", false)
	if _balance_script != null:
		_previous_balance_economy = bool(_balance_script.get("economy"))
		_balance_script.set("economy", false)
	if _coming != null:
		_previous_coming = bool(_coming.get("on"))
		_coming.set("on", false)
	# No free delivery loop. Player-built vehicles use native prices, queues and controls.
	_economy.set("trucks_per_fob", 0)
	_economy.set("truck_cost", 100000000.0)
	_before_offer.clear()


func _restore_economy() -> void:
	if _end_type!=null:
		_end_type.set("enabled",_show_native_end)
		_end_type=null
	if _coming != null:
		_coming.set("on", _previous_coming)
		_coming = null
	if _fob_script != null:
		_fob_script.set("CAPTURE_REACH", _capture_reach)
		_fob_script = null
	if _ammo_truck != null:
		_ammo_truck.set("enabled", _previous_truck)
		_ammo_truck = null
	if _surrender_script != null:
		_surrender_script.set("enabled", _previous_surrender)
		_surrender_script = null
	if _point_script != null:
		_point_script.set("_off", _previous_points)
		_point_script = null
	if _worth_script != null:
		_worth_script.set("on", _previous_worth)
		_worth_script = null
	if _aura_script != null:
		_aura_script.set("on", _previous_aura)
		_aura_script = null
	_before_offer.clear()
	if is_instance_valid(_economy):
		for property in _previous_economy:
			_economy.set(property, _previous_economy[property])
	_previous_economy.clear()
	_economy = null
	if _balance_script != null:
		_balance_script.set("economy", _previous_balance_economy)
		_balance_script = null
	if _supply_script != null:
		_supply_script.set("main_lorry_on", _previous_main_lorry)
		_supply_script.set("refund_on", _previous_lorry_refunds)
		_supply_script = null


func _show_remote(game: Node, delta: float) -> void:
	var snapshot: Dictionary = _coop.remote_view
	if not is_instance_valid(_game):
		_game = game
		game.get("cfg").set_meta(MODE_TAG, true)
		_set_survival_economy()
		_remove_capture_rules(game)
		game.call("look_at_ground", snapshot.defense.origin)
	if snapshot.has("capacity"):
		_economy.set("fob_ammo_max", snapshot.capacity)
	_view = snapshot
	_next_ui -= delta
	if _next_ui <= 0.0:
		_next_ui = 0.2
		_render(_view)
		if not snapshot.finished:
			_sync_remote_markers()


func _clear_match() -> void:
	_disarm_map()
	_restore_banner()
	_restore_help()
	_restore_economy()
	if is_instance_valid(_run):
		_run.queue_free()
	_run = null
	_game = null
	_view = {}
	if is_instance_valid(_field):
		_field.call("dispose")
	_field = null
	_night_tint.hide()


const T := preload("strains.gd")


func match_policy(_option: int) -> Dictionary:
	var species := {}
	for kind in T.TYPES:
		var key: String = kind[1]
		if not key.is_empty():
			species[kind[0]] = [key, key + "_first"]
	# Undeclared native controls stay in place. Only replace rules owned by this mode.
	return {
		"solo_hide": ["enemy", "ai", "spectate"],
		"lobby_hide": ["set:east", "set:tickets", "set:fill", "set:ai supply"],
		"lobby_labels": {"set:west":"我方阵营"},
		"layout": Vector2i(2, 2),
		"inline": ["duration", "prep", "waves", "horde"],
		"more": "更多规则",
		"sections": {
			"开局资源":["starting_supply","starting_ammo","starting_manpower","starting_transports","map_transports"],
			"尸潮规则":["endless","zombie_cap","giant_every"],
			"丧尸种类":species,
			"空投与增援":["drop_interval","drop_supply","drop_ammo","drop_growth","men_rate"],
			"首波奖励":["reward_supply","reward_ammo","reward_men"],
			"战场环境":["daynight","weather","blood_moon","remains"],
			"波次成长":["hp_growth","speed_growth","damage_growth"],
			"感染与破坏":["infection","breach","vehicle_damage","building_damage"]},
	}


func match_rows(_option: int, cooperative: bool, draft: Dictionary, editable: bool) -> Dictionary:
	var values: Dictionary = _match_options if draft.is_empty() else draft
	var rows := {}
	if draft.is_empty():
		_rule_row(rows, values, "presets", "模式", editable)
	for key: String in Survival.OPTIONS:
		var label: String = Survival.OPTIONS[key][0]
		if cooperative and key in ["starting_supply","starting_ammo","starting_manpower","drop_supply","drop_ammo","men_rate","reward_supply","reward_ammo","reward_men"]:
			label += "（每席）"
		if key.ends_with("_first"):
			label = "首次出场"
		elif Survival.OPTIONS.has(key + "_first"):
			label = "出现概率" if key in ["giant","king"] else "出现权重"
		_rule_row(rows, values, key, label, editable)
	_refresh_rules(rows, values)
	return rows


func _rule_row(rows: Dictionary, values: Dictionary, key: String, label: String, editable: bool) -> void:
	var style := load("res://scripts/ui/menu_style.gd") as Script
	var numeric: bool = key != "presets" and Survival.OPTIONS[key][2] != 1
	var step := _adjust_rule.bind(key, rows, values)
	var row: Button
	if numeric and editable:
		row = style.call("stepper_row", label, "", step, 360.0)
		row.tooltip_text = "按住 Shift 加快调整"
	else:
		row = style.call("option_row", label, "", 360.0)
	row.name = key
	row.set_meta("lobby_key", "dpm:" + key)
	row.custom_minimum_size.x = 0
	rows[key] = row
	if editable:
		row.mouse_entered.connect(row.grab_focus)
		row.pressed.connect(_adjust_rule.bind(1, key, rows, values))
		row.gui_input.connect(func(event: InputEvent):
			if row.disabled:
				return
			if event.is_action_pressed("ui_left", true) or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
				step.call(-1)
				row.accept_event()
			elif event.is_action_pressed("ui_right", true):
				step.call(1)
				row.accept_event())
	else:
		row.focus_mode = Control.FOCUS_NONE
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _rule_preset(values: Dictionary) -> String:
	for title in T.PRESETS:
		if values == Survival.normalise_options(T.preset(title)):
			return title
	return "自定义"


func _adjust_rule(direction: int, key: String, rows: Dictionary, values: Dictionary) -> void:
	if key == "presets":
		var names := T.PRESETS.keys()
		var current := names.find(_rule_preset(values))
		var next := wrapi((0 if current < 0 and direction < 0 else current) + direction, 0, names.size())
		values.merge(Survival.normalise_options(T.preset(names[next])), true)
	elif key == "blood_moon" and not values.daynight:
		return
	else:
		var option: Array = Survival.OPTIONS[key]
		var stride := 10 if Input.is_key_pressed(KEY_SHIFT) else 1
		if option[2] == 1:
			values[key] = 1 - values[key]
		else:
			values[key] = clampi(values[key] + direction * stride * option[3], option[1], option[2])
	values.merge(Survival.normalise_options(values), true)
	_refresh_rules(rows, values)


func _refresh_rules(rows: Dictionary, values: Dictionary) -> void:
	var style := load("res://scripts/ui/menu_style.gd") as Script
	values.waves = mini(values.waves, floori((values.duration * 60.0 - values.prep) / 45))
	rows.duration.text = "初始周期时长" if values.endless else "坚守时长"
	rows.waves.text = "初始周期波数" if values.endless else "尸潮波数"
	rows.blood_moon.disabled = not values.daynight
	if rows.has("presets"):
		style.call("set_value", rows.presets, _rule_preset(values))
	for key in Survival.OPTIONS:
		var option: Array = Survival.OPTIONS[key]
		var text := str(values[key]) + str(option[5])
		if option[2] == 1:
			text = "开启" if values[key] else "关闭"
		if key == "blood_moon" and not values.daynight:
			text = "关闭"
		style.call("set_value", rows[key], text)


func match_options() -> Dictionary:
	return _match_options.duplicate()


func set_match_options(options: Dictionary) -> void:
	_match_options = Survival.normalise_options(options)


func _hide_lorries() -> void:
	var command: Node = _game.get("command")
	if not is_instance_valid(command): return
	var menu: Node = command.get("_fob_menu")
	if is_instance_valid(menu) and menu.call("is_open"):
		for key in ["_buy","_buy_ammo","_pips"]:
			var control := menu.get(key) as CanvasItem
			if is_instance_valid(control): control.hide()
		var lorries: Array = menu.get("_lorries")
		if not lorries.is_empty(): lorries[0].get_parent().hide()
	var sidebar: Node = command.get("_rts_sidebar")
	if is_instance_valid(sidebar):
		var cards: Dictionary = sidebar.get("_cards")
		var tools: Dictionary = command.get_script().get_script_constant_map().Tool
		for id in [tools.TRUCK,tools.AMMO_TRUCK]:
			if is_instance_valid(cards.get(id)): cards[id].hide()


func _keep_neutrals_unselected() -> void:
	var command: Node = _game.get("command")
	if not is_instance_valid(command):
		return
	var men: Array = command.get("selected_men")
	var controllable := men.filter(func(brain: Node) -> bool:
		var body: Node = brain.get("body") if is_instance_valid(brain) else null
		return is_instance_valid(body) and not body.get_meta(&"survival_neutral", false))
	var hulls: Array = command.get("selected_vehicles")
	var available := hulls.filter(func(hull: Node) -> bool:
		return is_instance_valid(hull) and not hull.get_meta(&"survival_neutral", false))
	if controllable.size() != men.size() or available.size() != hulls.size():
		command.call("select_units", controllable, available, false)


func _update_help(snapshot: Dictionary) -> void:
	if not is_instance_valid(_help):
		var command: Node = _game.get("command")
		if not is_instance_valid(command):
			return
		var native := command.get("_help_panel") as Node
		if not is_instance_valid(native):
			return
		if _net.call("is_host") and bool(_net.get("session").get("watching")):
			return
		# Resolving the native help base at startup loads vehicle scripts before other mods mount.
		var guide := load(get_script().resource_path.get_base_dir().path_join("guide.gd")) as Script
		if guide == null or not guide.can_instantiate():
			return
		var was_open: bool = native.is_open()
		native.disarm()
		if was_open:
			native.get("_root").hide()
		native.hide()
		_original_help = native
		_help = guide.new()
		_help.rules = snapshot.options
		_help.name = "SurvivalHelp"
		command.add_child(_help)
		command.move_child(_help, native.get_index() + 1)
		command.set("_help_panel", _help)
		if was_open:
			_help.open()
	if _help.opened_once or snapshot.finished or get_tree().paused:
		return
	# In a co-op match the clock starts after both the world and the players are ready.
	if _offline() or float(snapshot.clock) > 0.0:
		_help.open()


func _restore_help() -> void:
	if is_instance_valid(_help):
		var command := _help.get_parent()
		if is_instance_valid(command) and command.get("_help_panel") == _help and is_instance_valid(_original_help):
			command.set("_help_panel", _original_help)
			_original_help.show()
		_help.hide()
		_help.queue_free()
	_help = null
	_original_help = null


func _restore_banner() -> void:
	if _sight!=null:
		_sight.call("set_dark",_original_dark)
		_sight=null
	if is_instance_valid(_result):
		_result.queue_free()
	_result=null
	if is_instance_valid(_banner):
		var hud := _banner.get_parent()
		if is_instance_valid(hud) and hud.get("_town") == null:
			_banner.hide()
			_banner.set("_refresh_t", 0.0)
			_banner.set("_clock_s", -1)
			hud.set("_town", _banner)
	_banner = null


func _present_result(snapshot: Dictionary) -> void:
	if is_instance_valid(_result):
		return
	if is_instance_valid(_help):
		_help.call("close")
	if is_instance_valid(_field):
		_field.call("dispose")
		_field = null
	_night_tint.hide()
	var script := load(get_script().resource_path.get_base_dir().path_join("debrief.gd")) as Script
	if not script or not script.can_instantiate():
		return
	_result = script.new()
	_result.set("game", _game)
	add_child(_result)
	_result.layer = layer + 1
	_result.connect("menu_pressed", _return_to_menu)
	_result.call("present", snapshot)
	if is_instance_valid(_banner):
		_banner.hide()


func _render(snapshot: Dictionary) -> void:
	# Results do not depend on the in-match town counter or map HUD.
	if snapshot.finished:
		_present_result(snapshot)
		return
	_update_help(snapshot)
	if not is_instance_valid(_field):
		_field = preload("field_hud.gd").new()
		add_child(_field)
		_field.call("setup", _game, self)
	_field.call("sync",snapshot,not is_instance_valid(_run))
	if _sight==null:
		_sight=load("res://scripts/ai/night_sight.gd")
		_original_dark=float(_sight.get("dark"))
	var dark:=.68 if snapshot.night else 0.0
	if snapshot.weather==1:dark=minf(1.0,dark+.52)
	_sight.call("set_dark",dark)
	_night_tint.color=Color(.05,.10,.23,.22) if snapshot.night else Color(0,0,0,0)
	if snapshot.blood:_night_tint.color=Color(.35,.05,.035,.22)
	if snapshot.weather==1:_night_tint.color=_night_tint.color.blend(Color(.68,.74,.75,.22))
	elif snapshot.weather==2:_night_tint.color=_night_tint.color.blend(Color(.12,.21,.28,.11))
	_night_tint.visible = not snapshot.finished and _night_tint.color.a>0
	if not is_instance_valid(_banner):
		var hud: Node = _game.get("hud")
		if not is_instance_valid(hud):
			return
		_banner = hud.get("_town") as Control
		if not is_instance_valid(_banner):
			return
		# Use the actual TownBanner. Suspend its town-count writer until this round ends.
		hud.set("_town", null)
		_banner.set("_flash", 0.0)
		_banner.set("_right", "")
		_banner.set("_filled", true)
		_banner.show()
	var d: Dictionary = snapshot.defense
	var wave:=str(d.wave if d.active else d.wave+1)+("" if d.endless else "/%d"%d.total)
	var title := "准备布防  ·  %d 秒" % d.seconds
	if not d.pickup.is_empty():
		title = "空投已收取   补给 +%d   弹药 +%d" % [d.pickup[0],d.pickup[1]]
	elif d.active:
		title = "第 %s 波 · %s · 余 %d" % [wave,d.theme,d.count]
	elif not d.bonus.is_empty():
		title = "守住第 %d 波   补给 +%d   弹药 +%d   人力 +%d" % [d.paid,d.bonus[0],d.bonus[1],d.bonus[2]]
	elif not d.endless and d.wave == d.total:
		title = "最后坚守"
	elif d.wave > 0 or d.seconds<=15:
		title = "第 %s 波 · %s · %d 秒后" % [wave,d.theme,d.seconds]
	var seconds := int(snapshot.clock if d.endless else snapshot.remaining)
	var countdown := "%02d:%02d" % [int(seconds / 60.0), seconds % 60]
	if _banner.get("_title") != title or _banner.get("_clock") != countdown:
		_banner.set("_title", title)
		_banner.set("_clock", countdown)
		_banner.call("_fit", _banner.call("_width"))
		_banner.queue_redraw()


func _remote_unit(id: int) -> Node3D:
	var native_net := _game.get_node_or_null("NetGame")
	if id <= 0 or not is_instance_valid(native_net):
		return null
	return native_net.call("obj", id) as Node3D


func _sync_remote_markers() -> void:
	for entry in _view.vehicles:
		var hull := _remote_unit(int(entry.net_id))
		if is_instance_valid(hull):
			hull.set_meta(&"survival_neutral", bool(entry.get("abandoned", false)))
	for person in _view.members:
		var id := int(person.net_id)
		var body := _remote_unit(id)
		if not is_instance_valid(body) or body.get("dead"):
			continue
		body.set_meta(&"survival_neutral", bool(person.get("neutral", false)))
	var motion: PackedInt32Array = _view.zombie_visuals
	for index in range(0, motion.size() - 3, 4):
		var body := _remote_unit(motion[index])
		if is_instance_valid(body) and not body.get("dead"):
			var visual := body.get_node_or_null("ZombieVisual")
			if not is_instance_valid(visual):
				visual = ZombieVisual.new()
				visual.call("attach", body, motion[index + 1])
			visual.call("play", motion[index + 2], motion[index + 3])


func _return_to_menu() -> void:
	if is_instance_valid(_game):
		_game.call_deferred("_quit_to_tester_menu")
