extends SupplyDrops

# Native flight, chute, marker, hold progress, expiry and NetSupplyDrops replication.
# Only this round's host runs this replacement. Clients use the original receiver.
var match_run: Node
var cargo := {}
var received := 0
var next_delivery := 0.0


func install(sim: Node) -> void:
	match_run = sim
	game = sim.game
	var old := SupplyDrops.i
	if is_instance_valid(old):
		old.set_physics_process(false)
		old.queue_free()
	if is_instance_valid(BaseAirdrop.i):
		BaseAirdrop.i.set_physics_process(false)
	SupplyDrops.i = self
	name = "SurvivalSupplyDrops"
	game.add_child(self)
	rng.seed = sim.match_seed + 1063
	_next_t = INF
	next_delivery = float(sim.options.drop_interval)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(match_run) or match_run.finished or match_run.clock <= 0.0: return
	super._physics_process(delta)


func _there(at: Vector3) -> Dictionary:
	var present := super._there(at)
	present.erase(1)
	return present


func dispatch() -> void:
	var sim := match_run
	if sim.clock < next_delivery: return
	var bases := []
	for base in game.supply.fobs:
		if sim._usable_base(base): bases.append(base)
	# Continue flying to the original site after the last base falls, so rebuilding is possible.
	var focus: Vector3 = sim.defense.origin if bases.is_empty() else bases[dealt % bases.size()].global_position
	var point := Vector3.INF
	for attempt in 36:
		var offset := Vector3.RIGHT.rotated(Vector3.UP,rng.randf()*TAU) * rng.randf_range(14,30)
		var q := focus + offset
		if maxf(absf(q.x),absf(q.z)) > game.arena.half - 8: continue
		var candidate: Vector3 = HuntSpawns.open_ground(game,q)
		if not candidate.is_finite() or candidate.distance_to(focus)>32: continue
		if not _clear_of_things(candidate): continue
		if drops.any(func(d):return d.at.distance_to(candidate)<6): continue
		point = candidate
		break
	if not point.is_finite():
		next_delivery = sim.clock + 3.0
		return
	next_delivery += sim.options.drop_interval
	var progress := clampf((sim.clock - sim.options.drop_interval) / (sim._deadline() - sim.options.drop_interval),0,1)
	var factor: float = (1.0 + sim.options.drop_growth * .01 * progress) * (sim._player_count - sim._departed.size())
	var cash := roundi(sim.options.drop_supply * factor)
	var rounds := roundi(sim.options.drop_ammo * factor)
	if cash + rounds == 0: return
	_serial += 1
	dealt += 1
	cargo[_serial] = rounds
	start(_serial, point, cash, rng.randf_range(HOLD_MIN,HOLD_MAX), rng.randf()*TAU)


func _pay(d: Drop) -> void:
	if not cargo.has(d.id): return
	var rounds: int = cargo[d.id]
	cargo.erase(d.id)
	super._pay(d)
	var base: Node3D = match_run._nearest_base(d.at)
	if base != null: match_run._store_ammo(base,rounds)
	else: match_run.defense.stock += rounds
	received += 1
	match_run.defense.pickup = [d.value,rounds]
	match_run.defense.pickup_until = match_run.clock + 3.5


func _gone(d: Drop) -> void:
	cargo.erase(d.id)
	super._gone(d)
