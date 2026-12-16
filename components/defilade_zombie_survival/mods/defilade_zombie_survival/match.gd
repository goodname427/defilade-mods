extends Node

const ZombieVisual := preload("zombie_visual.gd")

const T := preload("strains.gd")
var pressure := preload("pressure.gd").new()
var avoidance := preload("avoidance.gd").new()
var threats := preload("threats.gd").new()
var defense := preload("waves.gd").new()
var _departed := {}
var relief: Node

const DAY_SECONDS := 720.0
const NIGHT_START := 440.0
const ZONE_RADIUS := 10.0
const STEP := 0.30
const ROUTES_PER_STEP := 12
const BRAWL_BITE_CHANCE := 0.20
const BITE_WINDUP := 0.55
const BITE_REACH := 1.65
const OPTIONS := {
	"duration": ["坚守时长", 5, 60, 1, 20, " 分钟"],
	"prep": ["开局准备", 15, 180, 5, 90, " 秒"],
	"waves": ["尸潮波数", 2, 24, 1, 10, " 波"],
	"horde": ["尸潮规模", 25, 400, 25, 100, "%"],
	"zombie_cap": ["同时在场上限", 48, 288, 8, 192, ""],
	"endless": ["无尽模式",0,1,1,0,""],
	"daynight": ["昼夜与夜间视距",0,1,1,1,""],
	"weather": ["浓雾与暴雨",0,1,1,1,""],
	"blood_moon": ["血月",0,1,1,1,""],
	"remains": ["战场残迹",0,1,1,1,""],
	"hp_growth": ["每波生命增长",0,20,1,3,"%"],
	"speed_growth": ["每波移速增长",0,10,1,2,"%"],
	"damage_growth": ["每波伤害增长",0,20,1,4,"%"],
	"giant_every": ["巨尸间隔",1,12,1,5," 波"],
	"walker": ["行尸",0,100,1,70,""],
	"walker_first": ["首次出现",1,24,1,1," 波"],
	"runner": ["奔跑者",0,100,1,15,""],
	"runner_first": ["首次出现",1,24,1,2," 波"],
	"caller": ["尖啸者",0,100,1,4,""],
	"caller_first": ["首次出现",1,24,1,3," 波"],
	"crawler": ["爬行者",0,100,1,9,""],
	"crawler_first": ["首次出现",1,24,1,2," 波"],
	"climber": ["攀爬者",0,100,1,8,""],
	"climber_first": ["首次出现",1,24,1,3," 波"],
	"breaker": ["破坏者",0,100,1,6,""],
	"breaker_first": ["首次出现",1,24,1,4," 波"],
	"armor": ["重甲者",0,100,1,5,""],
	"armor_first": ["首次出现",1,24,1,4," 波"],
	"hunter": ["扑击者",0,100,1,5,""],
	"hunter_first": ["首次出现",1,24,1,4," 波"],
	"spitter": ["喷吐者",0,100,1,4,""],
	"spitter_first": ["首次出现",1,24,1,5," 波"],
	"brood": ["寄生体",0,100,1,5,""],
	"brood_first": ["首次出现",1,24,1,6," 波"],
	"sky": ["猎空者",0,100,1,4,""],
	"sky_first": ["首次出现",1,24,1,4," 波"],
	"giant": ["巨尸",0,5,1,1,"%"],
	"giant_first": ["首次出现",1,24,1,5," 波"],
	"king": ["尸王",0,5,1,1,"%"],
	"king_first": ["首次出现",1,24,1,10," 波"],
	"infection": ["感染后尸变时间", 30, 240, 5, 90, " 秒"],
	"breach": ["破墙速度", 25, 300, 25, 100, "%"],
	"building_damage": ["丧尸对建筑伤害", 25, 300, 25, 100, "%"],
	"vehicle_damage": ["丧尸对载具伤害", 25, 300, 25, 100, "%"],
	"starting_supply": ["开局补给", 0, 5000, 10, 700, " 点"],
	"starting_ammo": ["开局弹药", 0, 80, 1, 10, " 单位"],
	"starting_manpower": ["开局人力", 0, 50, 1, 6, " 人"],
	"starting_transports": ["开局运输车", 0, 2, 1, 1, " 辆"],
	"map_transports": ["地图可接管运输车", 0, 8, 1, 3, " 辆"],
	"drop_interval": ["空投间隔", 20, 180, 5, 45, " 秒"],
	"drop_supply": ["基础补给", 0, 1000, 5, 100, " 点"],
	"drop_ammo": ["基础弹药", 0, 60, 1, 6, " 单位"],
	"drop_growth": ["终局空投增幅", 0, 300, 10, 100, "%"],
	"men_rate": ["每分钟人力", 0, 20, 1, 2, " 人"],
	"reward_supply": ["补给", 0, 2000, 10, 350, " 点"],
	"reward_ammo": ["弹药", 0, 60, 1, 12, " 单位"],
	"reward_men": ["人力", 0, 20, 1, 3, " 人"],
}


static func defaults() -> Dictionary:
	var result := {}
	for key in OPTIONS:
		result[key] = OPTIONS[key][4]
	return result


static func normalise_options(input: Dictionary) -> Dictionary:
	var result := defaults()
	for key in OPTIONS:
		var value: Variant = input.get(key)
		if value is int:
			result[key] = clampi(value, OPTIONS[key][1], OPTIONS[key][2])
	result.waves = mini(result.waves, maxi(2, floori((60.0 * result.duration - result.prep) / 45.0)))
	# Bosses have gaps between appearances. Keep one regular species for those waves.
	var has_opener := false
	var first := ""
	for info in T.TYPES:
		var key: String = info[1]
		if key in ["","king","giant"] or result[key]==0:continue
		if first=="": first=key
		if result[key+"_first"]==1: has_opener=true
	if first=="":
		result.walker=70
		first="walker"
	if not has_opener: result[first+"_first"]=1
	return result


var options := defaults()

var game: Node
var match_seed := 0
var clock := 0.0
# Read-only total for AI and co-op diagnostics. The native bases own all stock.
var ammo: int:
	get:
		var total := 0
		if is_instance_valid(_supply):
			for base in _supply.get("fobs"):
				if _usable_base(base):
					total += int(base.call("crates"))
		return total
var _settings: Object
var _supply: Node
var people: Array[Dictionary] = []
var _people_by_body: Dictionary = {}
var vehicles: Array[Dictionary] = []
var finished := false
var _summary := {}
var won := false
var status := ""
var _rng := RandomNumberGenerator.new()
var _soldier: Script
var _vehicle: Script
var _kinds: Dictionary
var _forward := Vector3.FORWARD
var _side := Vector3.RIGHT
var _half := 0.0
var _player_count := 1
var _spawn_queue: Array[Dictionary] = []
var _zombies: Array[Dictionary] = []
var _enemy_group: Node
var _next_rearm := 0.0
var _next_id := 1
var _debt := 0.0
var _noise: Array[Dictionary] = []
var _zombie_cursor := 0
var _routes_left := ROUTES_PER_STEP
var _world_mask := 1


func begin(world: Node, seed_value: int, players := 1, match_options := {}) -> bool:
	game = world
	options = normalise_options(match_options)
	_player_count = clampi(players, 1, 4)
	_settings = load("res://scripts/core/rts_settings.gd").call("i")
	match_seed = seed_value
	pressure.setup(self)
	_rng.seed = match_seed
	_soldier = load("res://scripts/units/soldier_class.gd") as Script
	_vehicle = load("res://scripts/vehicles/vehicle.gd") as Script
	var arena: Node = game.get("arena")
	if _soldier == null or _vehicle == null or arena == null or game.get("command") == null:
		return false
	_kinds = _soldier.get_script_constant_map().Kind
	_half = float(arena.get("half"))
	var spawn: Vector3 = arena.get("spawns")[0]
	_forward = Vector3(-spawn.x, 0.0, -spawn.z).normalized()
	_side = _forward.cross(Vector3.UP).normalized()
	_supply = game.get("supply")
	var headquarters := _nearest_base(spawn)
	if not is_instance_valid(headquarters):
		return false
	var home := _ground(-_forward * 20.0)
	for base in _supply.get("fobs"):
		if _usable_base(base):
			base.set("ammo", 0.0)
	_store_ammo(headquarters, int(options.starting_ammo) * _player_count)
	_disable_convoys()
	_supply.connect("fob_built", _remove_fob_convoy)
	_supply.connect("fob_captured", _on_fob_captured)
	for force in _player_count:
		var balance: float = _supply.call("balance", 0, force)
		_supply.call("credit", 0, float(options.starting_supply) - balance, force)
		_supply.call("credit_men", 0, int(options.starting_manpower), force)
	var parking: Array[Vector3] = []
	var plan: RefCounted = arena.get("plan")
	if is_instance_valid(plan):
		for point in plan.get("towns"):
			if point is Vector3: parking.append(point)
	# The survival clock owns victory. Losing the last base must not end a live run.
	_supply.get("_had_base").erase(0)
	for hull in game.get("vehicles").duplicate():
		if _active(hull) and hull.get("team") == 1 and hull.get("player"):
			game.get("vehicles").erase(hull)
			hull.queue_free()
	var existing: Array = game.get("soldiers").duplicate()
	for body: Node3D in existing:
		if not _active(body):
			continue
		if int(body.get("team")) == 0:
			_register_person(body)
		elif int(body.get("team")) == 1:
			game.call("unhook_soldier", body)
			body.queue_free()
	if _player_count == 1:
		_spawn_people(home + _side * 4.0, 4)
	else:
		for force in _player_count:
			var lane := home + _side * (float(force) - (_player_count - 1) * 0.5) * 6.0
			var armed_slots := int(4.0 / _player_count) + int(force < 4 % _player_count)
			_spawn_people(lane + _forward * 3.0, armed_slots, force)
	if options.starting_transports >= 1:
		_spawn_vehicle(home + _side * 13.0, "JEEP", "吉普")
	if options.starting_transports == 2:
		_spawn_vehicle(home - _side * 13.0, "TRUCK", "运输卡车", mini(1, _player_count - 1))
	_scatter_transports(home, parking)
	if people.size() < 4:
		return false
	_update_vehicles()
	defense.setup(self, Vector3.ZERO)
	threats.survey(self)
	var relief_type := load(get_script().resource_path.get_base_dir().path_join("relief.gd")) as Script
	if relief_type == null or not relief_type.can_instantiate(): return false
	relief = relief_type.new()
	relief.call("install", self)
	game.call("look_at_ground", defense.origin)
	return true


func _disable_convoys() -> void:
	var runs: Dictionary = _supply.get("_runs")
	for base_id in runs.keys():
		_remove_convoy_runs(int(base_id))
	_supply.get("_main_lorry_due").clear()


func _remove_fob_convoy(base: Node) -> void:
	_supply.get("_had_base").erase(0)
	_remove_convoy_runs(base.get_instance_id())


func _on_fob_captured(base: Node, _old_team: int) -> void:
	_remove_fob_convoy(base)


func _remove_convoy_runs(base_id: int) -> void:
	var runs: Dictionary = _supply.get("_runs")
	for run in runs.get(base_id, []):
		var truck: Variant = run.get("truck")
		if is_instance_valid(truck):
			_supply.call("_despawn", truck)
	runs.erase(base_id)


func _ground(point: Vector3) -> Vector3:
	point.x = clampf(point.x, 10.0 - _half, _half - 10.0)
	point.z = clampf(point.z, 10.0 - _half, _half - 10.0)
	return game.call("_free_spot", point)


func _spawn_people(at: Vector3, count: int, force := 0) -> void:
	var roster: Array[int] = []
	for i in count: roster.append(int(_kinds.RIFLEMAN))
	var group: Dictionary = game.call("_spawn_squad_begin", 0, game.get("squads").size(), at, roster)
	var squad: Node = group.sq
	squad.set("player", true)
	squad.set("objective", at)
	for i in count:
		var spot := _ground(at + _side * ((i % 4) - 1.5) * 1.7 + _forward * (i / 4.0) * 1.4)
		var cls: RefCounted = _soldier.call("make", roster[i])
		cls.set("mags", 1)
		var body: Node3D = game.call("_make_soldier", 0, "Survivor_%d" % _next_id, spot, _forward, cls, i == 0)
		body.set("force", force)
		var brain: Node = game.call("_attach_brain", body, squad)
		_world_mask = int(body.get_script().get_script_constant_map().get("LAYER_WORLD", 1))
		if i == 0: squad.set("leader", brain)
		body.set("spare_mags", 1)
		body.set("player", true)
		_register_person(body)
	game.call("_spawn_squad_end", group)
	squad.set("player", true)
	squad.call("order_move", at)


func _register_person(body: Node3D) -> void:
	body.set_meta("zombie_survival_person", true)
	var person := {"id": _next_id, "body": body,
		"has_launcher": int(body.get("rockets")) > 0, "has_grenades": int(body.get("grenades")) > 0,
		"turn_at": 0.0, "infection_at": body.global_position, "next_step_noise": 0.0,
		"danger":Vector3.ZERO,"escape":0.0,"recover":0.0,
		"pinned_by":null, "pin_until":-2.0, "fighter": null, "melee_stamina": 0.0, "brawl_bite_checked": false,
		"pace": float(body.get("cls").get("move_scale")), "fired_ms": body.get("fired_ms")}
	people.append(person)
	_people_by_body[body.get_instance_id()] = person
	_next_id += 1


func _spawn_vehicle(point: Vector3, kind: String, title: String, force := 0, abandoned := false) -> void:
	var hull: Node3D = _vehicle.new()
	var id := int(_vehicle.get_script_constant_map().Kind[kind])
	hull.name = "SurvivalVehicle_%d" % _next_id
	game.add_child(hull)
	hull.call("setup", game, id, 0, _ground(point), _forward)
	hull.set("force", force)
	hull.set("player", not abandoned)
	game.get("vehicles").append(hull)
	_register_vehicle(hull, title, abandoned)


func _register_vehicle(hull: Node3D, title: String, abandoned: bool) -> void:
	hull.set_meta("zombie_survival_vehicle", true)
	hull.set_meta(&"survival_neutral", abandoned)
	vehicles.append({"id": _next_id, "body": hull, "title": title, "glass": [100.0, 100.0], "abandoned": abandoned})
	_next_id += 1


func _scatter_transports(home: Vector3, parking: Array[Vector3]) -> void:
	var locations: Array[Vector3] = []
	for point in parking:
		for offset in [Vector2(-26, -16), Vector2(26, -16), Vector2(-26, 16), Vector2(26, 16),
				Vector2(-48, -30), Vector2(48, -30), Vector2(-48, 30), Vector2(48, 30)]:
			var at := _ground(point + _side * (offset.x + _rng.randf_range(-6.0, 6.0))
				+ _forward * (offset.y + _rng.randf_range(-6.0, 6.0)))
			if _distance(home, at) > 35.0:
				locations.append(at)
	for index in int(options.map_transports):
		if locations.is_empty():
			break
		var at: Vector3 = locations[_rng.randi_range(0, locations.size() - 1)]
		locations = locations.filter(func(other: Vector3) -> bool: return _distance(at, other) > 15.0)
		var truck := _rng.randf() < 0.4
		_spawn_vehicle(at, "TRUCK" if truck else "JEEP", "运输卡车" if truck else "吉普", 0, true)


func take_over_force(force: int, owner_force := 0) -> void:
	if force < 0 or owner_force < 0 or force == owner_force:
		return
	_departed[force] = true
	for person in people:
		var body: Node3D = person.body
		if not is_instance_valid(body) or int(body.get("force")) != force:
			continue
		body.set("force", owner_force)
	for entry in vehicles:
		if is_instance_valid(entry.body) and int(entry.body.get("force")) == force:
			entry.body.set("force", owner_force)
	status = "一名玩家离开，房主接管了他的幸存者和载具。"


func _disarm(body: Node3D) -> void:
	body.set("ammo", 0)
	body.set("spare_mags", 0)
	body.set("smokes", 0)
	body.call("_show_weapon", false)


func _spawn_zombie(at: Vector3, wave_id := 0, rally := Vector3.INF, rising := false, role := -1) -> void:
	var cls: RefCounted = _soldier.call("make", int(_kinds.PORTER))
	cls.set("plain_kit", true)
	var body: Node3D = game.call("_make_soldier", 1, "Infected_%d" % _next_id, at, -_forward, cls, false)
	if not is_instance_valid(_enemy_group):
		var roster: Array[int] = [int(_kinds.PORTER)]
		var group: Dictionary = game.call("_spawn_squad_begin", 1, game.get("squads").size(), at, roster)
		_enemy_group = group.sq
		var leader: Node = game.call("_attach_brain", body, _enemy_group)
		_enemy_group.set("leader", leader)
		game.call("_spawn_squad_end", group)
	else:
		game.call("_attach_brain", body, _enemy_group)
	_register_zombie(body, wave_id, rally, rising, role)


func _register_zombie(body: Node3D, wave_id := 0, rally := Vector3.INF, rising := false, role := -1) -> void:
	var brain: Node = body.get("brain")
	if not is_instance_valid(brain):
		return
	brain.set("suspended", true)
	body.set("player", false)
	_disarm(body)
	body.set_meta(&"survival_zombie", true)
	var visual := ZombieVisual.new()
	if role<0: role=T.WALKER
	var variant := _next_id % 20+role*20
	var level:=maxi(0,maxi(wave_id,defense.index)-1)
	var health:=float(T.TYPES[role][2])*(1.0+minf(5,level*options.hp_growth*.01))
	var power:=1.0+minf(4,level*options.damage_growth*.01)
	body.set("hp",health)
	if role in [T.CRAWLER,T.LARVA]: body.call("set_prone_capsule",true)
	visual.attach(body, variant)
	var record := {"body": body, "next": 0.0, "bite": 0.0, "roam": clock + _rng.randf_range(2.0, 9.0),
		"trip_ready":clock+1.5,"down_until":0.0,"step_ready":0.0,
		"uid":_next_id,"pos":body.global_position,"health":health,"power":power,"crowd":0,"fury":0.0,"charge_until":0.0,"run_up":Vector3.INF,
		"force":float(T.TYPES[role][4])*power,"skill":0.0,"wave_id": wave_id, "rally": rally, "role":role,"cry":0.0,"shout":0.0,"burst":0.0,
		"last_at":body.global_position,"memory":Vector3.INF,"listen":0.0,
		"destination": Vector3.INF, "bite_at": 0.0, "bite_target": {}, "bite_direction": Vector3.ZERO, "visual": visual, "variant": variant, "action": 0, "action_until": 0.0, "serial": 0}
	if rising:
		_zombie_action(record, ZombieVisual.Action.RISE, 1.1)
		record.next = clock + 1.1
	_zombies.append(record)
	_next_id += 1


func _zombie_action(record: Dictionary, action: int, duration: float) -> void:
	record.serial += 1
	record.action = action
	record.action_until = clock + duration
	record.visual.play(action, record.serial)


func tick(delta: float) -> void:
	if finished or not is_instance_valid(game) or get_tree().paused:
		return
	_supply.get("_had_base").erase(0)
	clock += delta
	avoidance.resume(self)
	defense.resolve_strikes(self)
	pressure.move(self,delta)
	threats.animate(self)
	threats.update_spores(self)
	_check_goal()
	if finished: return
	_debt += delta
	if _debt < STEP:
		return
	_debt = 0.0
	for body: Node3D in game.get("soldiers"):
		if _active(body) and int(body.get("team")) == 0 and not body.has_meta("zombie_survival_person"):
			_register_person(body)
	_disable_convoys()
	threats.reap(self)
	threats.survey(self)
	threats.pools(self)
	_update_melee_injuries()
	_resolve_bites()
	_update_infections()
	_update_people()
	_update_vehicles()
	defense.update(self)
	relief.call("dispatch")
	for i in mini(_spawn_queue.size(), 6):
		if _zombies.size() >= int(options.zombie_cap):
			break
		var arrival: Dictionary = _spawn_queue.pop_front()
		if arrival.get("turned", false):
			_spawn_zombie(arrival.at, 0, Vector3.INF, true, 4)
		else:
			_spawn_zombie(arrival.at, arrival.wave_id, arrival.rally,arrival.get("rise",false),arrival.get("role",0))
	_update_zombies()
	avoidance.update(self)
	_check_goal()


func _infect(person: Dictionary) -> void:
	if person.turn_at > 0.0:
		return
	person.turn_at = clock + float(options.infection)
	person.infection_at = _position(person.body)
	status = "一名幸存者被咬伤，%d 秒后尸变。" % int(options.infection)


func _update_infections() -> void:
	for person: Dictionary in people:
		if person.turn_at <= 0.0:
			continue
		var body: Variant = person.body
		var present := is_instance_valid(body)
		if present:
			person.infection_at = _position(body)
		var turns: bool = not present or bool(body.get("dead")) or clock >= float(person.turn_at)
		if not turns:
			continue
		person.turn_at = 0.0
		if present and not body.get("dead"):
			body.call("_die")
		# Reserve the next free slot for a turned survivor even at the population cap.
		var at := _ground(person.infection_at)
		if _zombies.size() >= int(options.zombie_cap):
			_spawn_queue.push_front({"at": at, "wave_id": 0, "rally": Vector3.INF, "turned": true})
		else:
			_spawn_zombie(at, 0, Vector3.INF, true, 4)
		status = "一名幸存者已经尸变，附近小队有危险。"


func _update_people() -> void:
	var rearm := clock >= _next_rearm
	if rearm:
		_next_rearm = clock + 3.0
	for person in people:
		if not _active(person.body):
			continue
		var body: Node3D = person.body
		var slowdown := 1.0
		if person.turn_at > 0.0:
			slowdown = lerpf(0.60, 1.0, clampf((float(person.turn_at) - clock) / float(options.infection), 0.0, 1.0))
		if person.pin_until>clock and _active(person.pinned_by) and _distance(body.global_position,person.pinned_by.global_position)<2.5 and body.get("carrier")==null:
			slowdown=.02
			body.call("halt")
		body.get("cls").set("move_scale", float(person.pace) * slowdown * pressure.regroup(self,person))
		if rearm and person.turn_at <= 0.0:
			_rearm(person)
		var stamp: int = body.get("fired_ms")
		if stamp != person.fired_ms:
			person.fired_ms = stamp
			_report_noise(body.global_position, 130.0)
		var velocity: Vector3 = body.get("velocity")
		if Vector2(velocity.x, velocity.z).length() > 2.65 and clock >= person.next_step_noise and not body.call("is_prone"):
			_report_noise(body.global_position, 32.0)
			person.next_step_noise = clock + 2.0


func _store_ammo(base: Node3D, amount: int) -> void:
	if amount <= 0:
		return
	# Custom starts and wave rewards can exceed the standard 12-crate depot.
	var needed := float(base.get("ammo")) + amount
	if needed > float(_settings.get("fob_ammo_max")):
		_settings.set("fob_ammo_max", ceilf(needed))
	base.call("deliver", float(amount))


func _rearm(person: Dictionary) -> void:
	var body: Node3D = person.body
	var base := _nearest_base(_position(body), true)
	if base == null:
		return
	if int(body.get("spare_mags")) == 0 and base.call("issue"):
		body.set("spare_mags", 1)
	if person.has_launcher and int(body.get("rockets")) == 0 and int(base.call("crates")) >= 2:
		base.call("issue")
		base.call("issue")
		body.set("rockets", 1)
	if person.has_grenades and int(body.get("grenades")) == 0 and base.call("issue"):
		body.set("grenades", 1)


func _can_notice(observer: Node3D, subject: Node3D, radius: float) -> bool:
	var from := _position(observer)
	var to := _position(subject)
	if _distance(from, to) > radius:
		return false
	var inside: Node = observer.get("carrier")
	if is_instance_valid(inside) and inside == subject.get("carrier"):
		return true
	if absf(from.y - to.y) > 2.5:
		return false
	var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 1.25, to + Vector3.UP * 1.25, _world_mask)
	query.collide_with_areas = false
	return observer.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _update_melee_injuries() -> void:
	var melee: Object = game.get("melee")
	if melee == null:
		return
	for bout in melee.get("brawls"):
		if not bout.men.any(func(fighter) -> bool:
				return is_instance_valid(fighter.man) and fighter.man.has_meta(&"survival_zombie")):
			continue
		for fighter in bout.men:
			var body: Node3D = fighter.man
			if not is_instance_valid(body):
				continue
			var person: Dictionary = _people_by_body.get(body.get_instance_id(), {})
			if person.is_empty() or person.turn_at > 0.0:
				continue
			if person.fighter != fighter:
				person.fighter = fighter
				person.melee_stamina = float(melee.get_script().get_script_constant_map().STAMINA)
				person.brawl_bite_checked = false
			if not person.brawl_bite_checked and float(fighter.stamina) < float(person.melee_stamina) and not body.get("dead"):
				person.brawl_bite_checked = true
				if _rng.randf() < BRAWL_BITE_CHANCE:
					_infect(person)
			person.melee_stamina = float(fighter.stamina)
	for person in people:
		if person.fighter != null and (not is_instance_valid(person.body) or not person.body.get("in_melee")):
			person.fighter = null


static func _usable_base(base: Node3D) -> bool:
	return is_instance_valid(base) and base.get("team") == 0 and base.get("hp") > 0 and base.get("built")


func _nearest_base(at: Vector3, in_range := false) -> Node3D:
	var nearest: Node3D
	var best := INF
	for base: Node3D in _supply.get("fobs"):
		if not _usable_base(base):
			continue
		var center := _distance(at, base.global_position)
		var gate := _distance(at, base.call("delivery_point"))
		if in_range and center > 14.0 and gate > ZONE_RADIUS:
			continue
		if minf(center, gate) < best:
			nearest = base
			best = minf(center, gate)
	return nearest


func _update_vehicles() -> void:
	# Also track vehicles built by the native production queue after match start.
	threats.report.vehicles+=vehicles.filter(func(v):return not v.abandoned and not _active(v.body)).size()
	vehicles = vehicles.filter(func(entry: Dictionary) -> bool: return _active(entry.body))
	for hull in game.get("vehicles"):
		if _active(hull) and not hull.get("dressing") and int(hull.get("team")) == 0 and not hull.has_meta("zombie_survival_vehicle"):
			_register_vehicle(hull, "载具", false)
	for vehicle in vehicles:
		var hull: Node3D = vehicle.body
		if not _active(hull):
			continue
		if vehicle.abandoned:
			for person in people:
				if (_active(person.body)
						and _distance(_position(person.body), hull.global_position) <= 7.0):
					vehicle.abandoned = false
					hull.set("force", person.body.get("force"))
					hull.set("player", true)
					hull.set_meta(&"survival_neutral", false)
					break
			if vehicle.abandoned:
				continue
		if absf(float(hull.get("_speed"))) > 0.7:
			_report_noise(hull.global_position, 75.0)


func _report_noise(at: Vector3, radius: float) -> void:
	if defense.weather()==2 and radius<175: radius*=.60
	for i in range(_noise.size() - 1, -1, -1):
		var prior := _noise[i]
		if float(prior.radius) == radius and _distance(prior.at, at) < 10.0:
			_noise.remove_at(i)
			break
	if _noise.size() == 20:
		_noise.pop_front()
	_noise.append({"at": at, "radius": radius, "until": clock + 9.0})


func _update_zombies() -> void:
	if _zombies.is_empty():
		return
	_noise = _noise.filter(func(event: Dictionary) -> bool: return float(event.until) > clock)
	_routes_left = ROUTES_PER_STEP
	# Rotate first access to the limited path budget, including at the default cap of 192.
	if _zombies.size() <= 47:
		_zombie_cursor += 1
	for i in mini(47, _zombies.size()):
		_zombie_cursor = posmod(_zombie_cursor + 1, _zombies.size())
		var record := _zombies[_zombie_cursor]
		if _active(record.body) and clock >= record.next and not threats.flights.has(record.uid) and not pressure.fallen.has(record.uid):
			_chase(record)


func _chase(record: Dictionary) -> void:
	var z: Node3D = record.body
	if z.get("in_melee") or float(record.bite_at) > 0.0:
		return
	if threats.launch_spores(self,record):return
	var at := z.global_position
	var victim: Node3D
	var victim_record: Dictionary = {}
	var target := Vector3.INF
	var nearest := 30.0 if defense.weather()==1 else 46.0
	for person in people:
		if not _active(person.body):
			continue
		var pos := _position(person.body)
		var distance := _distance(at, pos)
		if is_instance_valid(person.body.get("carrier")) and absf(pos.y-at.y) > 2.8: continue
		var low_profile: bool = person.body.get("carrier") == null and person.body.call("is_prone")
		if distance < nearest and (not low_profile or distance < 18.0) and _can_notice(z, person.body, nearest):
			nearest = distance
			target = pos
			victim = person.body
			victim_record = person
	if is_instance_valid(victim):
		record.memory=target
		record.listen=clock+7.0
		if record.role==2 and clock>=record.cry and nearest>3.0:
			record.shout=clock+1.35
			record.cry=clock+22.0
			z.call("halt")
			_zombie_action(record,ZombieVisual.Action.CRY,1.35)
			return
		if record.role in [1,4] and (record.burst==0 or clock>=record.burst+5.0):
			record.burst=clock+3.6
			record.destination=Vector3.INF
	if record.shout>0 or threats.ability(self,record,victim_record,nearest,target):return
	var vehicle: Dictionary = {}
	var best := 19.0 if record.role==T.GIANT else minf(nearest, 19.0)
	for entry in vehicles:
		if not _active(entry.body): continue
		var hull: Node3D = entry.body
		if entry.abandoned or absf(hull.global_position.y - at.y) > 2.8:
			continue
		var distance := _distance(at, hull.global_position)
		if distance < best or (is_instance_valid(victim) and victim.get("carrier") == hull):
			vehicle = entry
			best = distance
	if not vehicle.is_empty():
		target = vehicle.body.global_position
		if best <= 4.4 and _vehicle_contact(z, vehicle.body):
			if clock >= record.bite:
				_zombie_action(record, ZombieVisual.Action.POUND, .8)
				_bite_vehicle(z, vehicle,threats.impact(self,record))
				record.bite = clock + 1.05
			z.call("halt")
			record.destination = Vector3.INF
			record.next = clock + .32
			return
	elif not victim_record.is_empty() and nearest <= BITE_REACH and victim.get("carrier") == null:
		if clock >= record.bite:
			record.bite_target = victim_record
			record.bite_direction = Vector3(target.x - at.x, 0.0, target.z - at.z).normalized()
			record.bite_at = clock + BITE_WINDUP
			_zombie_action(record, ZombieVisual.Action.BITE, 0.80)
			z.call("halt")
		record.next = clock + 0.25
		return
	if record.role==T.BREAKER or (best > 3.5 and nearest > 3.5 and not (record.role==T.GIANT and not vehicle.is_empty())):
		var structure := defense.structure_target(self, record, at, 16.0 if record.role==T.BREAKER else best)
		if not structure.is_finite(): return
		if structure != Vector3.ZERO: target = structure
	if not target.is_finite():
		target = defense.target(self,record,at)
	target = threats.crowd(self,record,at,target)
	if record.role==T.GIANT and clock>=record.skill and _distance(at,target)>4.5 and _distance(at,target)<18:
		record.run_up=at
		record.skill=clock+10.0
		record.charge_until=clock+4.6
		record.next=clock+.87
		record.destination=Vector3.INF
		z.call("halt")
		z.set("desired_facing",(target-at).normalized())
		_zombie_action(record,ZombieVisual.Action.CHARGE,.91)
		return
	if threats.slip(self,record,at,target):return
	target = defense.obstruction(self,record,at,target)
	if not target.is_finite(): return
	if pressure.footing(self,record,target): return
	if _routes_left > 0 and _distance(at, target) > 1.0:
		if not Vector3(record.destination).is_finite() or _distance(record.destination, target) > 3.5 or not z.call("is_moving"):
			_routes_left -= 1
			var pace := float(T.TYPES[record.role][3])
			if record.role in [T.RUNNER,T.TURNED] and record.burst>clock: pace=5.1
			if record.charge_until>clock: pace=6.25
			if record.role==T.KING and z.get("hp")<record.health*.5: pace*=1.4
			pace *= 1.0 + minf(.85,maxi(0,defense.index-1)*options.speed_growth*.01)
			if record.fury>clock or defense.blood():pace*=1.22
			# Scheduled AI routes ignore suspended brains. Errand routes still honor map geometry.
			z.get("brain").call("errand_path", _ground(target), pace)
			record.destination = target
			if record.charge_until>clock: record.destination=Vector3.INF
	record.next = clock + (.2 if record.charge_until>clock else .70 + _rng.randf_range(0.0, 0.20))


func _resolve_bites() -> void:
	for zombie in _zombies:
		if zombie.shout>0 and clock>=zombie.shout:
			zombie.shout=0.0
			if _active(zombie.body) and not zombie.body.get("in_melee"):
				_report_noise(zombie.body.global_position,180.0)
				threats.enrage(self,zombie)
				_zombie_action(zombie,ZombieVisual.Action.CALL,1.0)
		var impact := float(zombie.bite_at)
		if impact <= 0.0 or clock < impact:
			continue
		var person: Dictionary = zombie.bite_target
		zombie.bite_target = {}
		zombie.bite_at = 0.0
		zombie.bite = clock + 1.10
		var attacker: Node3D = zombie.body
		var target := person.body as Node3D
		if not _active(attacker) or attacker.get("in_melee") or not _active(target) or target.get("carrier") != null:
			continue
		var offset := target.global_position - attacker.global_position
		var heading := Vector3(offset.x, 0.0, offset.z).normalized()
		if (heading.is_zero_approx() or heading.dot(zombie.bite_direction) >= 0.5) and _can_notice(attacker, target, BITE_REACH):
			var hp := float(target.get("hp"))
			target.call("take_damage", 6.0*zombie.power*(2.4 if zombie.role in [T.GIANT,T.KING] else 1.0), attacker)
			if float(target.get("hp")) < hp or target.get("dead"):
				_infect(person)


func _vehicle_contact(z: Node3D, hull: Node3D) -> bool:
	# Count only real contact. Cars behind a barricade or above the street are out of reach.
	var from := z.global_position + Vector3.UP * .85
	var to := hull.global_position + Vector3.UP * .85
	var ray := PhysicsRayQueryParameters3D.create(from, to, _world_mask)
	var hit := z.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		return (hit.collider == hull or hull.is_ancestor_of(hit.collider)) and from.distance_to(hit.position) <= 1.9
	var local := hull.to_local(z.global_position)
	return absf(local.x) <= 2.85 and absf(local.z) <= 4.25


func _bite_vehicle(zombie: Node3D, entry: Dictionary,force:=1.0) -> void:
	var hull: Node3D = entry.body
	var hit := (1.65 + float(hull.call("max_hp")) * .011) * float(options.vehicle_damage) * .01
	hull.call("take_blast", hit*force)
	if not _active(hull): return
	var side := 0 if hull.to_local(zombie.global_position).x < 0.0 else 1
	if float(entry.glass[side]) > 0:
		entry.glass[side] = maxf(0, float(entry.glass[side]) - 13.0)
		return
	for person in people:
		if _active(person.body) and person.body.get("carrier") == hull:
			_infect(person)
			person.body.call("take_damage", 8.0, zombie)
			return


func _surviving(body: Variant) -> bool:
	return is_instance_valid(body) and body.is_inside_tree() and not body.is_queued_for_deletion() \
		and body.get("team")==0 and not body.get_meta(&"survival_neutral",false) \
		and not body.get("dead") and not body.get("downed") and not body.get("retired") \
		and not body.get("surrendered") and not body.get("cuffed") and float(body.get("hp"))>0


func _check_goal() -> void:
	if finished: return
	# Match the live roster, not cached people that can outlive their bodies.
	if not game.get("soldiers").any(_surviving):
		_finish(false, "已无可行动的己方队员")
	elif not options.endless and clock >= _deadline():
		defense.update(self)
		_finish(true, "撑到了最后")


func _exit_tree() -> void:
	avoidance.resume(self,true)


func _finish(success: bool, reason: String) -> void:
	threats.reap(self)
	threats.next_scan=0
	threats.survey(self)
	avoidance.resume(self,true)
	won = success
	finished = true
	status = reason
	# Freeze the report at the verdict. The world can keep moving while the
	# camera settles, and a full late-game snapshot may exceed the packet cap.
	_summary = {
		"seed": int(game.get("cfg").get("map_seed")), "party": _player_count,
		"clock": clock, "defense": {"origin": defense.origin},
		"options": {"endless": options.endless}, "report": threats.stats(self),
		"finished": true, "won": won, "status": status
	}
	for zombie in _zombies:
		if _active(zombie.body):
			zombie.body.call("halt")
	for person in people:
		if is_instance_valid(person.body):
			var brain: Node = person.body.get("brain")
			if is_instance_valid(brain): brain.set("suspended", true)
	for vehicle in vehicles:
		if _active(vehicle.body):
			vehicle.body.call("stop")


func _deadline() -> float:
	return 60.0 * int(options.duration)


func _day_length() -> float:
	return minf(DAY_SECONDS, _deadline() / 3.0)


func _night_start(cycle: float) -> float:
	return NIGHT_START / DAY_SECONDS * cycle


func day_number() -> int:
	return int(clock / _day_length()) + 1


func is_night() -> bool:
	if not options.daynight:return false
	if defense.blood() or defense.is_raid():return true
	var cycle := _day_length()
	return fmod(clock, cycle) >= _night_start(cycle)


# Public state uses stable IDs and value data. Native unit orders and presentation can be bridged by the match host.
static func _unit_ref(net_game: Node, body: Node3D) -> int:
	return _net_id(net_game, body) if is_instance_valid(net_game) else body.get_instance_id()


func snapshot(networked := false) -> Dictionary:
	if finished:
		return _summary
	var transports: Array[Dictionary] = []
	var members: Array[Dictionary] = []
	var zombie_visuals := PackedInt32Array()
	var net_game := game.get_node_or_null("NetGame") if networked else null
	var alive := 0
	var infected: Array[Dictionary] = []
	var calls: Array[Dictionary] = []
	for entry in vehicles:
		transports.append({"id": entry.id, "title": entry.title, "abandoned": entry.abandoned,
			"alive": _active(entry.body), "force": int(entry.body.get("force")) if is_instance_valid(entry.body) else -1,
			"net_id": _net_id(net_game, entry.body)})
	for person in people:
		members.append({"net_id": _net_id(net_game, person.body)})
		if person.turn_at > 0.0:
			infected.append({"id": person.id, "seconds": maxi(0, ceili(float(person.turn_at) - clock)),
				"net_id": _unit_ref(net_game,person.body) if is_instance_valid(person.body) else 0})
		if _active(person.body): alive += 1
	for zombie in _zombies:
		if zombie.shout>clock and _active(zombie.body):
			calls.append({"id":_unit_ref(net_game,zombie.body),"remaining":zombie.shout-clock})
	if is_instance_valid(net_game):
		for zombie in _zombies:
			var id := _net_id(net_game, zombie.body)
			if id > 0:
				var animation: int = zombie.action if clock < zombie.action_until else 0
				zombie_visuals.push_back(id)
				zombie_visuals.push_back(zombie.variant)
				zombie_visuals.push_back(animation)
				zombie_visuals.push_back(zombie.serial)
	return {"seed": int(game.get("cfg").get("map_seed")), "clock": clock, "remaining": maxi(0, ceili(_deadline() - clock)), "day": day_number(), "night": is_night(), "ammo": ammo, "capacity": _settings.get("fob_ammo_max"),
		"weather":defense.weather(),"blood":defense.blood(),"pools":threats.hazards(),"spores":threats.sky_view(),"remains":pressure.marks(options.remains!=0),
		"party":_player_count,
		"defense": defense.view(self), "vehicles": transports, "members": members, "zombie_visuals": zombie_visuals,
		"alive": alive, "infected": infected, "calls":calls, "options": options.duplicate(),
		"finished": finished, "won": won, "status": status}


static func _net_id(net_game: Node, unit: Variant) -> int:
	return int(net_game.call("id_of", unit)) if is_instance_valid(net_game) and is_instance_valid(unit) else 0


static func _active(body: Variant) -> bool:
	return is_instance_valid(body) and not body.get("dead") and (not body.has_method("take_damage") or not body.get("downed"))


static func _position(body: Node3D) -> Vector3:
	var hull: Node3D = body.get("carrier")
	return hull.global_position if is_instance_valid(hull) else body.global_position


static func _distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
