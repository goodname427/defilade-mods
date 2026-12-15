extends RefCounted

# Host only. Positions come from the last fixed simulation step. Render marks
# are a snapshot of the same bounded set of bodies used for collision decisions.
const T := preload("strains.gd")
const V := preload("zombie_visual.gd")
const TRIP := 1.85
const LIFE := 85.0
var piles: Array[Dictionary] = []
var bins := {}
var pushes: Array[Dictionary] = []
var fallen := {}
var rng := RandomNumberGenerator.new()
var trench: Node


func setup(sim) -> void:
	trench = sim.game.get("trench")
	rng.seed = sim.match_seed + 95631


func cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / 2), floori(at.z / 2))


func collect(sim, z: Dictionary) -> void:
	if z.role == T.LARVA or not z.pos.is_finite(): return
	var at: Vector3 = z.pos
	var dug: bool = is_instance_valid(trench) and trench.call("near_dug",at,.48)
	if dug and trench.call("contains_point",at):
		at.y = trench.call("floor_y",at)
	var seen: bool = is_instance_valid(z.body) and z.body.is_visible_in_tree()
	var item := {"visible":seen,"at":at,"id":z.uid,"role":z.role,"dug":dug,"expires":sim.clock+LIFE,"lift":0.0}
	piles.append(item)
	if piles.size() > 64: piles.pop_front()


func nearby(at: Vector3, radius: float, dug_only := false) -> Array:
	var result := []
	var key := cell(at)
	for x in range(-1,2):
		for y in range(-1,2):
			for item in bins.get(key + Vector2i(x,y),[]):
				if dug_only and not item.dug: continue
				var off: Vector3 = item.at - at
				if absf(off.y)<2.1 and off.x*off.x + off.z*off.z < radius*radius:
					result.append(item)
	return result


func refresh(sim) -> void:
	pushes.clear()
	bins.clear()
	while not piles.is_empty() and piles[0].expires <= sim.clock:
		piles.pop_front()
	for item in piles:
		var key := cell(item.at)
		if not bins.has(key): bins[key] = []
		var depth := nearby(item.at,1.16).size()
		item.lift = minf(1.04 if item.dug else .51, depth*.17)
		bins[key].append(item)
	for uid in fallen.keys():
		var z: Dictionary = fallen[uid]
		if not sim._active(z.body):
			fallen.erase(uid)
		elif sim.clock >= z.down_until:
			z.body.call("set_prone_capsule",false)
			z.next = sim.clock
			fallen.erase(uid)


func marks(enabled: bool) -> Array:
	var out := []
	for item in piles:
		if item.visible and (enabled or item.dug or item.lift > 0):
			out.append({"at":item.at,"id":item.id,"role":item.role,"lift":item.lift,"dug":item.dug})
	return out


func trip(sim, z: Dictionary) -> void:
	z.body.call("halt")
	z.body.call("set_prone_capsule",true)
	z.down_until = sim.clock + TRIP
	z.next = z.down_until
	z.trip_ready = sim.clock + 11
	z.destination = Vector3.INF
	fallen[z.uid] = z
	sim._zombie_action(z,V.Action.STUMBLE,TRIP)


# Only bodies behind the front rank contribute forward force. Use native
# swept collision, in short increments, so pressure cannot bypass a wall.
func press(sim, z: Dictionary, axis: Vector3, force: float) -> void:
	if force < .24 or z.crowd < 3 or z.role in [T.GIANT,T.KING,T.CRAWLER,T.LARVA]: return
	if z.body.call("is_moving"):
		pushes.append({"z":z,"v":axis*minf(.92,force*.4),"until":sim.clock+.31})


func move(sim, delta: float) -> void:
	for entry in pushes:
		var z: Dictionary = entry.z
		if sim.clock > entry.until or not sim._active(z.body) or sim.threats.flights.has(z.uid): continue
		if z.down_until > sim.clock or z.body.get("in_melee") or not z.body.call("is_moving"): continue
		z.body.move_and_collide(entry.v * minf(delta,.05))


# A continuous pile can carry walkers across a trench. Check both banks
# and the whole crossing at ground level to reject walls and second ditches.
func crossing(sim, z: Dictionary, axis: Vector3, ahead: Vector3) -> bool:
	if not is_instance_valid(trench) or not trench.call("near_dug",ahead,1.25) or trench.call("contains_point",z.pos): return false
	var bodies := nearby(ahead,1.95,true)
	if bodies.size() < 4 or not bodies.any(func(it):return it.lift>=.34 and trench.call("contains_point",it.at)): return false
	var from: Vector3 = z.pos
	var inside := false
	for i in range(1,13):
		var probe := from + axis * (.45*i)
		if trench.call("contains_point",probe):
			inside = true
			if nearby(probe,1.95,true).is_empty(): return false
		elif inside:
			var aim := probe + axis*.55
			var land: Vector3 = sim._ground(aim)
			if land.distance_to(aim)>1.05 or absf(land.y-from.y)>.85 or trench.call("near_dug",land,.19): return false
			if not sim.threats.clear(sim,z,land): return false
			z.step_ready = sim.clock + 3
			sim.threats.leap(sim,z,land,.19,1.17,V.Action.TRAMPLE)
			return true
	return false


func footing(sim, z: Dictionary, goal: Vector3) -> bool:
	if z.role not in [T.WALKER,T.RUNNER,T.TURNED,T.CLIMBER,T.HUNTER,T.CALLER]: return false
	if z.step_ready > sim.clock: return false
	var flat := Vector3(goal.x-z.pos.x,0,goal.z-z.pos.z)
	if flat.length_squared() < 1.2: return false
	var axis := flat.normalized()
	var ahead: Vector3 = z.pos + axis*1.1
	var bodies := nearby(ahead,1.29) if not bins.is_empty() else []
	if not bins.is_empty() and crossing(sim,z,axis,ahead): return true
	if z.trip_ready<=sim.clock and z.body.is_moving() and z.body.velocity.length_squared()>5.0:
		var chance := .006 + minf(.08,z.crowd*.004) + minf(.23,bodies.size()*.085)
		if rng.randf() < chance:
			trip(sim,z)
			return true
	if bodies.is_empty(): return false
	var land: Vector3 = sim._ground(z.pos + axis*minf(2.15,flat.length()))
	if (land-z.pos).dot(axis)<1.1 or land.distance_to(z.pos)>2.98 or absf(land.y-z.pos.y)>.55: return false
	if is_instance_valid(trench) and trench.call("near_dug",ahead,.48): return false
	if not sim.threats.clear(sim,z,land): return false
	z.step_ready = sim.clock+1.65
	sim.threats.leap(sim,z,land,minf(.62,.19+.08*bodies.size()),.68,V.Action.TRAMPLE)
	return true


# Pressure grows only while a live group is pinned against this segment.
# Several walkers crouch beneath a climber, and each crossing consumes support.
func stack(sim, z: Dictionary, edge: Vector3, d: Dictionary) -> bool:
	if z.role not in [T.WALKER,T.RUNNER,T.TURNED] or z.crowd<3: return false
	var now: float = sim.clock
	var elapsed := clampf(now-d.press_time,0,1.2)
	if now-d.press_time>2.8:
		d.stack=0.0
		elapsed=0.0
	d.press_time=now
	var weight := minf(2.0,(z.crowd-2)*.19+nearby(edge,1.8).size()*.32)
	d.stack=minf(4,d.stack+elapsed*weight)
	if d.stack>=2.2 and now>=d.vault and z.skill<=now:
		return true
	if d.stack>.38 and z.uid%3!=1 and now>=z.action_until and z.action!=V.Action.BRACE:
		z.body.call("halt")
		z.destination=Vector3.INF
		z.next=now+1.06
		sim._zombie_action(z,V.Action.BRACE,1.06)
	return false


# A local break opens a short window for a player-ordered withdrawal.
# No automatic orders, new resources, damage immunity or global slow motion.
func breach(sim, at: Vector3) -> void:
	for p in sim.people:
		if not sim._active(p.body) or p.body.get("carrier")!=null or sim.clock<p.recover: continue
		if sim._distance(p.body.global_position,at)>13: continue
		p.danger=at
		p.escape=sim.clock+7.0
		p.recover=sim.clock+32.0


func regroup(sim, p: Dictionary) -> float:
	var man: Node3D = p.body
	if man.get("carrier")!=null or man.get("in_melee") or man.call("is_prone"): return 1.0
	var at := man.global_position
	if sim.clock>=p.recover:
		var total := Vector3.ZERO
		var count := 0
		var key := Vector2i(floori(at.x/4),floori(at.z/4))
		for x in range(-1,2):
			for y in range(-1,2):
				for other: Vector3 in sim.threats.grid.get(key+Vector2i(x,y),[]):
					if other.distance_squared_to(at)<16:
						count+=1
						total+=other
		if count>=4: breach(sim,total/count)
	if sim.clock>=p.escape: return 1.0
	var brain: Node = man.get("brain")
	if not is_instance_valid(brain) or not brain.call("has_order"): return 1.0
	var dest: Vector3 = brain.get("order_at")
	var away: Vector3 = at-p.danger
	away.y=0
	var course := dest-at
	course.y=0
	var motion: Vector3 = man.get("velocity")
	motion.y=0
	if not dest.is_finite() or course.length_squared()<4 or motion.length_squared()<.04: return 1.0
	if course.normalized().dot(away.normalized())<.32 or motion.dot(away)<=0: return 1.0
	return 1.36
