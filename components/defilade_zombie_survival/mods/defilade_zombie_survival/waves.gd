extends RefCounted

# One authoritative timeline. Times are measured in unpaused simulation seconds.
const HordeAudio := preload("horde_audio.gd")
const T := preload("strains.gd")
var endless:=false
var pattern: Dictionary={}
var roster:=PackedByteArray()

func blood()->bool:
	return index>paid and pattern.blood

func is_raid()->bool:
	return index>paid and pattern.theme==8

func weather()->int:
	return pattern.weather if index>paid else 0

var origin := Vector3.ZERO
var index := 0
var paid := 0
var total := 0
var period := 0.0
var launch := 0.0
var close := 0.0
var next_batch := 0.0
var first := 0
var rear := 0
var main_at := 0.0
var rear_at := 0.0
var phase := 0
var packet := 0
var income := 0
var pickup := []
var pickup_until := 0.0
var bonus := [0, 0, 0]
var bonus_until := 0.0
var stock := 0
var size := 0
var issued := 0
var approaches: Array[Vector3] = []
var last_side := -1
var walls: Node
var damage := {}
var wall_rules := {}
var strikes: Array[Dictionary] = []
var dust: Array[Dictionary] = []
var dust_id := 0
var gap := Vector3.INF
var gap_until := 0.0
var breached := 0
var occupied := {}
var house_wear := {}


func setup(sim, home: Vector3) -> void:
	origin = home
	walls = sim.game.get("walls")
	if is_instance_valid(walls): wall_rules = walls.get_script().get_script_constant_map()
	launch = float(sim.options.prep)
	total = int(sim.options.waves)
	endless=bool(sim.options.endless)
	period = (sim._deadline() - launch) / total
	_plan(sim, 1)


func _plan(sim, wave: int) -> void:
	# Choose the least guarded of several approaches, varying sides between waves.
	pattern=T.plan(sim,wave)
	approaches.clear()
	var candidates := {}
	for i in 12:
		var direction: Vector3 = sim._forward.rotated(Vector3.UP, TAU * i / 12.0)
		var start: Vector3 = sim._ground(origin + direction * 89.0)
		var distance := origin.distance_to(start)
		if distance < 62.0:
			continue
		var score: float = sim._rng.randf_range(0.0, 2.8)
		if last_side >= 0 and posmod(i - last_side, 12) in [0, 1, 11]:
			score += 4.0
		for p in sim.people:
			if not sim._active(p.body):
				continue
			var offset: Vector3 = sim._position(p.body) - origin
			if offset.length() > 9 and offset.normalized().dot(direction) > .75:
				score += .36
		candidates[i] = {"point":start, "score":score}
	if candidates.is_empty():
		approaches.append(sim._ground(origin + sim._forward * 80.0))
		return
	# Start at a weak sector, then spread the remaining approaches around
	# the base. Preserve wave size, cadence and the directional warning.
	var lanes := 1 if wave < 3 else (2 if wave < 6 else 3)
	if (not endless and wave == total) or pattern.theme == 3:
		lanes = 4
	for lane in lanes:
		if candidates.is_empty():
			break
		var best := -1
		var best_score := INF
		var target := last_side + roundi(12.0 * lane / lanes)
		for side: int in candidates:
			var error := absi(posmod(side - target + 6, 12) - 6) if lane else 0
			var score: float = candidates[side].score + error * 8.0
			if score < best_score:
				best = side
				best_score = score
		if lane == 0:
			last_side = best
		approaches.append(candidates[best].point)
		for nearby in [best - 1, best, best + 1]:
			candidates.erase(posmod(nearby, 12))


func _give(sim, supply: int, ammo: int, men: int) -> void:
	for seat in sim._player_count:
		if sim._departed.has(seat): continue
		if supply > 0: sim._supply.call("credit", 0, float(supply), seat)
		if men > 0: sim._supply.call("credit_men", 0, float(men), seat)
		stock += ammo
	if stock > 0:
		var base: Node3D = sim._nearest_base(origin)
		if base != null:
			sim._store_ammo(base, stock)
			stock = 0


func _income(sim, now: float) -> void:
	var due := floori(now * float(sim.options.men_rate) / 60.0 + .00001)
	if due > income or stock > 0:
		_give(sim, 0, 0, maxi(0,due - income))
		income = due


func _pay(sim) -> void:
	if paid == index: return
	paid = index
	var scale := 1.0 + .1 * (index - 1)
	bonus = [roundi(sim.options.reward_supply * scale), roundi(sim.options.reward_ammo * scale), int(sim.options.reward_men)]
	_give(sim, bonus[0], bonus[1], bonus[2])
	bonus_until = sim.clock + 5.0
	if (endless or index < total): _plan(sim, index + 1)


func _start(sim) -> void:
	index += 1
	var n := mini(30,index - 1)
	var base := 22 + 9 * n + n * n * .48
	var seats: int = sim._player_count - sim._departed.size()
	size = maxi(1, roundi(base * sim.options.horde * .01 * (1.0 + .52 * (seats - 1)) * (1.25 if not endless and index == total else 1.0)))
	roster=T.roster(sim,index,pattern,mini(1200,size))
	size=roster.size()
	issued = 0
	next_batch = launch
	close = launch + period * (.98 if not endless and index == total else .74)
	_schedule(sim)
	launch += period


func _schedule(sim) -> void:
	# Reorder only the existing roster. Never unlock a runner early or
	# move a guaranteed boss beyond the first main batch under a tight cap.
	phase=0
	packet=0
	first=clampi(roundi(size*.095),1,8) if size>=5 else 0
	rear=size-(clampi(roundi(size*.14),1,36) if size>=6 else 0)
	var pace:=RandomNumberGenerator.new()
	pace.seed=sim.match_seed+index*10391
	var lead:=PackedByteArray()
	var rest:=PackedByteArray()
	for id in roster:
		if lead.size()<first and id in [T.RUNNER,T.HUNTER,T.CLIMBER]:
			lead.append(id)
		else: rest.append(id)
	for i in range(rest.size()-1,-1,-1):
		if lead.size()>=first: break
		if rest[i] in [T.WALKER,T.CRAWLER,T.TURNED]:
			lead.append(rest[i])
			rest.remove_at(i)
	lead.append_array(rest)
	roster=lead
	var span:=minf(period,150.0)
	main_at=launch+minf(11,span*pace.randf_range(.076,.119)) if first>0 else launch
	rear_at=launch+span*pace.randf_range(.32,.426)
	if period<75: rear_at=minf(rear_at,launch+period*.29)


func _send(sim) -> void:
	if issued >= size or sim.clock < next_batch: return
	# Gate each phase by both time and head count. A full map delays the
	# next packet without releasing an entire backlog on a single tick.
	var limit: int = sim.options.zombie_cap - sim._zombies.size() - sim._spawn_queue.size()
	if limit <= 0: return
	if issued>=first and sim.clock<main_at: return
	if issued>=rear and sim.clock<rear_at: return
	phase=1 if issued<first else (2 if issued<rear else 3)
	var stop := first if phase==1 else (rear if phase==2 else size)
	var batch := mini(limit,mini(stop-issued,clampi(ceili(size/7.0),4,20)))
	var lane := packet % approaches.size()
	packet+=1
	var from := approaches[lane]
	for j in batch:
		var at := from
		for attempt in 5:
			var offset := Vector3(sim._rng.randf_range(-11,11), 0, sim._rng.randf_range(-11,11))
			at = sim._ground(from + offset)
			if at.distance_to(origin) >= 52 and not sim.people.any(func(p):return sim._active(p.body) and sim._position(p.body).distance_to(at)<26): break
			from = approaches[(lane + attempt + 1) % approaches.size()].move_toward(origin,-10.0 * (attempt+1))
		var rally: Vector3 = origin + sim._side * sim._rng.randf_range(-7,7)
		sim._spawn_queue.append({"at":at, "wave_id":index, "rally":rally,"role":roster[issued]})
		issued += 1
	var beat := minf(3.25, (rear_at-main_at)*.102)
	next_batch = sim.clock + (beat if phase==2 else .57)


# order_house can point to a map building or a built watchtower. Only
# the former has wings. Resolve the footprint once per occupied site per tick.
func _register_garrison(sim, site: Object, position: Vector3) -> void:
	if not is_instance_valid(site): return
	var id := site.get_instance_id()
	if occupied.has(id): return
	var tower := site is Node
	if tower:
		if not sim.game.get("towers").has(site) or site.is_queued_for_deletion() or not site.get("built"): return
	elif not sim.game.get("arena").get("buildings").has(site):
		return
	if site.get("fallen") or not site.call("contains", position): return
	var parts: Array = []
	if not tower:
		var wings = site.get("wings")
		if wings is Array:
			for wing in wings:
				if wing is Rect2 and wing.has_area(): parts.append(wing)
	if parts.is_empty():
		var rect = site.get("rect")
		if not (rect is Rect2) or not rect.has_area(): return
		parts.append(rect)
	occupied[id] = {"site":site, "parts":parts, "tower":tower}


func update(sim) -> void:
	occupied.clear()
	for p in sim.people:
		if not sim._active(p.body): continue
		var brain: Node = p.body.get("brain")
		if not is_instance_valid(brain): continue
		_register_garrison(sim, brain.get("order_house"), p.body.global_position)
	_income(sim, sim.clock if endless else minf(sim.clock, sim._deadline()))
	while not dust.is_empty() and sim.clock>=dust[0].until: dust.pop_front()
	for c in damage.keys():
		var d: Dictionary = damage[c]
		if not is_same(walls.get("segs").get(c),d.segment):
			damage.erase(c)
		elif d.pending>=.999999:
			_advance_wall(sim,c,d)
	if index > paid:
		if sim.clock<close: _send(sim)
		# A wave is survived by holding through its assault. Stragglers stay on the field.
		if sim.clock >= close or (issued == size and sim._spawn_queue.is_empty() and sim._zombies.is_empty()):
			_pay(sim)
	if (endless or index < total) and sim.clock >= launch:
		_start(sim)
		_send(sim)


func view(sim) -> Dictionary:
	var active := index > paid
	var theme: String=T.THEMES[pattern.theme]
	if pattern.blood: theme="血月·"+theme
	elif pattern.weather: theme=["","浓雾","暴雨"][pattern.weather]+"·"+theme
	var queued := maxi(0, size - issued) if active else 0
	var timer: float = sim._deadline() if not endless and index == total and not active else (close if active else launch)
	var show_bonus: bool = sim.clock < bonus_until and not active and bonus != [0, 0, 0]
	var marks: Array[Dictionary] = []
	for c in damage:
		var d: Dictionary = damage[c]
		if sim.clock - d.last < 2.0 and is_same(walls.get("segs").get(c),d.segment):
			var spent: float = walls.call("hits_on",c)+d.pending
			marks.append({"at":walls.call("_centre",c),"left":maxf(0,1.0-spent/wall_rules.HITS)})
	return {"phase":phase if active else 0,"theme":theme,"endless":endless,"wave":index,"paid":paid,"total":total,"active":active,"seconds":maxi(0,ceili(timer-sim.clock)),
		"pickup":pickup if sim.clock < pickup_until else [],
		"count":sim._zombies.size()+sim._spawn_queue.size()+queued,"bonus":bonus if show_bonus else [],
		"directions":approaches.duplicate() if (not active and (endless or index<total) and sim.clock>=launch-15.0) or (active and sim.clock<launch-period+9.0) else [],
		"origin":origin,"walls":marks,"dust":dust.duplicate(),"sound_cells":HordeAudio.measure(sim),"breaches":breached,"gap":gap if breached>0 else origin}


func target(sim, z: Dictionary, at: Vector3) -> Vector3:
	if gap_until > sim.clock and at.distance_to(gap) > 2.0 and at.distance_to(gap) < 32.0 and (origin-at).dot(gap-at)>0:
		return gap
	if z.listen > sim.clock and z.memory.distance_to(at)>2: return z.memory
	if not sim._noise.is_empty() and at.distance_to(origin)>20.0:
		for i in range(sim._noise.size()-1,-1,-1):
			var event: Dictionary = sim._noise[i]
			if event.radius>=45 and event.at.distance_to(at)<event.radius and event.at.distance_to(at)>5:
				return event.at
	if at.distance_to(origin) > 32.0 and z.rally.is_finite(): return z.rally
	var result := origin
	var nearest := INF
	for p in sim.people:
		if not sim._active(p.body):continue
		var pos: Vector3 = sim._position(p.body)
		if absf(pos.y-at.y)>2.8: continue
		var distance := at.distance_squared_to(pos)
		if distance < nearest:
			result = pos
			nearest = distance
	return result


# A short horizontal segment tests actual colliders, including the ends of wall runs.
func obstruction(sim, z: Dictionary, at: Vector3, goal: Vector3) -> Vector3:
	if not is_instance_valid(walls) or walls.get("segs").is_empty(): return goal
	var axis := Vector3(goal.x-at.x,0,goal.z-at.z)
	if axis.length_squared() < .01: return goal
	var from := at + Vector3.UP * .85
	var ray := PhysicsRayQueryParameters3D.create(from, from + axis.limit_length(16.0), sim._world_mask)
	var hit: Dictionary = z.body.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty(): return goal
	var c: Vector2i = walls.call("cell_of_body",hit.collider)
	if not walls.call("has",c): return goal
	var edge: Vector3 = hit.position - Vector3.UP * .85
	# Runners keep the native detour when there is a short way around a wall.
	if z.role == 1 and not damage.has(c) and at.distance_to(z.last_at)>1.0:
		z.last_at = at
		return goal
	if at.distance_to(edge)>1.85: return edge-axis.normalized()*.75
	var segment: Dictionary = walls.get("segs")[c]
	if not damage.has(c) or not is_same(damage[c].segment,segment):
		damage[c] = {"pending":0.0,"last":-INF,"retry":0.0,"segment":segment,"stack":0.0,"press_time":sim.clock,"vault":0.0}
	var d: Dictionary = damage[c]
	var supported: bool = sim.pressure.stack(sim,z,edge,d)
	z.body.set("desired_facing",-hit.normal)
	if sim.threats.climb(sim,z,hit,edge,supported):
		if supported:
			d.vault=sim.clock+1.35
			d.stack-=1.85
		return Vector3.INF
	z.body.call("halt")
	z.destination = Vector3.INF
	if z.action==sim.ZombieVisual.Action.BRACE and sim.clock<z.action_until: return Vector3.INF
	z.next = sim.clock + .3
	if sim.clock < z.bite: return Vector3.INF
	z.bite = sim.clock + .92
	sim._zombie_action(z,sim.ZombieVisual.Action.POUND,.8)
	# Resolve at the contact frame of POUND, not when the arm starts to rise.
	var amount := (1.0 + minf(.7,index*.05)) * float(sim.options.breach) * float(sim.threats.impact(sim,z)) * .01 / 24.0
	strikes.append({"due":sim.clock+.40, "unit":z, "serial":z.serial, "cell":c,
		"segment":segment, "edge":edge, "normal":hit.normal, "amount":amount})
	z.next = maxf(z.next,sim.clock+.45)
	return Vector3.INF


func resolve_strikes(sim) -> void:
	while not strikes.is_empty() and sim.clock>=strikes[0].due:
		var strike: Dictionary = strikes.pop_front()
		var z: Dictionary = strike.unit
		var c: Vector2i = strike.cell
		if not damage.has(c) or not is_same(walls.get("segs").get(c),strike.segment): continue
		if not sim._active(z.body) or z.serial!=strike.serial or z.body.get("in_melee"): continue
		if z.body.global_position.distance_to(strike.edge)>2.45: continue
		var d: Dictionary = damage[c]
		d.last = sim.clock
		d.edge = strike.edge
		d.normal = strike.normal
		d.pending += strike.amount*wall_rules.HITS
		if d.pending>=.999999: _advance_wall(sim,c,d)


# WallNet owns the damage stage, model, colliders, rubble and WALL_HIT
# replication. Only carry fractional work on the same logical segment.
func _advance_wall(sim, c: Vector2i, d: Dictionary) -> void:
	if sim.clock<d.retry: return
	var mid: Vector3 = walls.call("_centre",c)
	# A centred contact smaller than half a cell cannot hit its neighbours.
	# Never call the global explosion handler for a melee strike.
	var dirty: Rect2 = walls.call("take_blast",mid,wall_rules.CELL*.18,wall_rules.HIT_MIN)
	if not dirty.has_area():
		# A recent native hit can still be inside WallNet's hit cooldown.
		d.retry = sim.clock+.12
		return
	d.pending = maxf(0,d.pending-1.0)
	d.retry = sim.clock+wall_rules.HIT_GAP
	sim.game.call("rebuild_terrain_near",dirty,false)
	var broken: bool = not walls.call("has",c)
	_dust(sim,d.edge+Vector3.UP*.91,d.normal,broken)
	if not broken: return
	damage.erase(c)
	gap = d.edge
	gap_until = sim.clock + 16.0
	breached += 1
	sim.pressure.breach(sim,gap)
	for other in sim._zombies:
		if sim._active(other.body) and other.body.global_position.distance_to(gap) < 30.0:
			other.destination = Vector3.INF
			other.next = sim.clock


func _dust(sim, at: Vector3, normal: Vector3, broken: bool) -> void:
	dust_id+=1
	dust.append({"id":dust_id,"at":at,"normal":normal,"broken":broken,"until":sim.clock+.95})
	if dust.size()>16: dust.pop_front()



# Use native building footprints and destruction events. A real wall takes priority.
func structure_target(sim, z: Dictionary, at: Vector3, best: float) -> Vector3:
	var goal := Vector3.ZERO
	var building: Node3D
	var house = null
	var limit := minf(best, 16.0)
	for list in [sim._supply.fobs, sim._supply.facilities]:
		for b in list:
			if not is_instance_valid(b) or b.team != 0 or b.hp <= 0: continue
			if at.distance_squared_to(b.global_position)>900: continue
			var rect: Rect2
			if b.has_method("traffic_rect"):
				rect = b.traffic_rect()
			else:
				rect = b.get_script().call("shed_ground", b.global_position, b.kind)
			var p := Vector2(at.x,at.z).clamp(rect.position,rect.end)
			var point := Vector3(p.x,at.y,p.y)
			var distance := at.distance_to(point)
			if distance >= limit: continue
			limit = distance
			goal = point
			building = b
	var tower := false
	for site in occupied.values():
		var b = site.site
		if not is_instance_valid(b) or b.fallen or b.is_queued_for_deletion(): continue
		if at.distance_squared_to(b.centre) > 1600: continue
		for rect: Rect2 in site.parts:
			var p := Vector2(at.x,at.z).clamp(rect.position,rect.end)
			var point := Vector3(p.x,at.y,p.y)
			var distance := at.distance_to(point)
			if distance >= limit: continue
			limit = distance
			goal = point
			house = b
			tower = site.tower
	if house == null and not is_instance_valid(building): return Vector3.ZERO
	if limit > 2.05: return goal.move_toward(at, .75)
	var center: Vector3 = building.global_position if house == null else house.centre
	var direct := obstruction(sim,z,at,center)
	if direct != center: return direct
	z.body.call("halt")
	z.destination = Vector3.INF
	z.next = sim.clock + .32
	if z.bite > sim.clock: return Vector3.INF
	z.bite = sim.clock + 1.15
	sim._zombie_action(z,sim.ZombieVisual.Action.POUND,.8)
	# Give the player time to respond to the first breach. Close assaults grow stronger each wave.
	var ramp := clampf(float(index - 1) / maxi(1,total - 1), 0, 1)
	var strength := float(sim.options.building_damage) * float(sim.threats.impact(sim,z)) * .01 * lerpf(.36, 1.2, ramp)
	if tower:
		_hit_tower(sim, house, strength)
		return Vector3.INF
	if house == null and building.has_method("traffic_rect") and building.get("house") != null:
		house = building.get("house").b
	if house != null:
		var id: int = house.get_instance_id()
		var wear := float(house_wear.get(id,0.0))
		if wear >= 1.0:
			var idx: int = sim.game.get("arena").get("buildings").find(house)
			if idx < 0 or sim.game.get("_failing").any(func(entry): return entry.i == idx):
				return Vector3.INF
			wear = 0.0
		house_wear[id] = wear + strength / 72.0
		if house_wear[id]<1.0 and floori(house_wear[id]*3)>floori(wear*3):
			_dust(sim,goal+Vector3.UP,(at-goal).normalized(),false)
		if house_wear[id] >= 1.0:
			var idx: int = sim.game.get("arena").get("buildings").find(house)
			if idx >= 0 and not house.fallen and not sim.game.get("_failing").any(func(entry): return entry.i == idx):
				var frames: Array = sim.game.get("arena").get("frames")
				if idx < frames.size() and is_instance_valid(frames[idx]):
					frames[idx].call("condemn")
					frames[idx].call("hasten", 2.5)
					sim.game.call("_condemn_building", idx)
		return Vector3.INF
	var loss := maxf(1.0, float(building.get_script().call("max_hp")) / (90.0 if building.has_method("traffic_rect") else 48.0))
	building.call("take_blast",loss*strength,at)
	return Vector3.INF


func _hit_tower(sim, tower: Node, strength: float) -> void:
	# Accumulate the same wear as a house. Let the native tower own damage
	# stages, cooldown, garrison release and collapse. Never blast the area.
	var id := tower.get_instance_id()
	var rules: Dictionary = tower.get_script().get_script_constant_map()
	var pending := float(house_wear.get(id, 0.0)) + strength * float(rules.HP) / 72.0
	house_wear[id] = pending
	if pending < float(rules.DAMAGE_MIN): return
	var before := float(tower.get("hp"))
	var dirty: Rect2 = tower.call("take_blast", tower.get("centre"), 1.0, pending)
	if dirty.has_area(): sim.game.call("rebuild_terrain_near", dirty, false)
	if not is_instance_valid(tower) or tower.get("fallen") or float(tower.get("hp")) < before:
		house_wear.erase(id)
