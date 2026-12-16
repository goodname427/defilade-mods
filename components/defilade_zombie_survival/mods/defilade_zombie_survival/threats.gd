extends RefCounted

const T := preload("strains.gd")
const V := preload("zombie_visual.gd")
const ACID_RADIUS := 3.75
var acid: Array[Dictionary] = []
var flights := {}
var grid := {}
var seen := {}
var objects := {}
var report := {"kills":0,"special":0,"lost":0,"buildings":0,"vehicles":0,"bosses":0}
var next_scan := 0.0


func survey(sim) -> void:
	if sim.clock < next_scan: return
	next_scan = sim.clock + 1.0
	var current := {}
	for set_of in [sim._supply.fobs,sim._supply.facilities]:
		for b in set_of:
			if not is_instance_valid(b) or b.team!=0 or b.hp<=0: continue
			var id: int = b.get_instance_id()
			current[id]=b
			if not objects.has(id) and sim.clock>2: sim._report_noise(b.global_position,100.0)
	for id in objects:
		if not current.has(id): report.buildings+=1
	objects=current
	var walls: Node = sim.defense.walls
	if is_instance_valid(walls):
		var next := {}
		for cell in walls.get("segs"):
			var segment: Dictionary = walls.get("segs")[cell]
			next[cell]=segment
			if not is_same(seen.get(cell),segment) and sim.clock>2: sim._report_noise(walls.call("_centre",cell),95.0)
		seen=next


func stats(sim) -> Dictionary:
	var results := report.duplicate()
	results.lost=sim.people.filter(func(p):return not sim._surviving(p.body)).size()
	results.vehicles+=sim.vehicles.filter(func(v):return not v.abandoned and not sim._active(v.body)).size()
	results.buildings+=sim.defense.breached
	results.waves=sim.defense.paid
	return results


func split(sim, z: Dictionary, count: int, type: int) -> void:
	for i in count:
		if sim._zombies.size()+sim._spawn_queue.size()>=sim.options.zombie_cap: break
		var offset := Vector3.RIGHT.rotated(Vector3.UP,TAU*i/count)*1.45
		var point: Vector3 = sim._ground(z.pos+offset)
		if point.distance_to(z.pos)>4.0: continue
		sim._spawn_queue.append({"at":point,"wave_id":z.wave_id,"rally":z.rally,"role":type,"rise":true})


func reap(sim) -> void:
	var alive: Array[Dictionary]=[]
	var dead := []
	grid.clear()
	for z in sim._zombies:
		if is_instance_valid(z.body): z.pos=z.body.global_position
		if not sim._active(z.body):
			if is_instance_valid(z.body) and z.body.get("downed") and not z.body.get("dead"): z.body.call("_die")
			if flights.has(z.uid):
				var fall: Dictionary=flights[z.uid]
				z.pos=fall.land if sim.clock-fall.start>fall.duration*.5 else fall.origin
				flights.erase(z.uid)
			report.kills+=1
			if z.role not in [T.WALKER,T.TURNED,T.LARVA]: report.special+=1
			if z.role in [T.KING,T.GIANT]: report.bosses+=1
			if z.role==T.BROOD: dead.append(z)
			sim.pressure.collect(sim,z)
			continue
		alive.append(z)
		var cell:=Vector2i(floori(z.pos.x/4),floori(z.pos.z/4))
		if not grid.has(cell): grid[cell]=[]
		grid[cell].append(z.pos)
	sim._zombies=alive
	sim.pressure.refresh(sim)
	for z in dead: split(sim,z,3,T.LARVA)


func crowd(sim, z: Dictionary, at: Vector3, goal: Vector3) -> Vector3:
	var cell:=Vector2i(floori(at.x/4),floori(at.z/4))
	var push:=Vector3.ZERO
	var neighbors:=0
	var axis:=Vector3(goal.x-at.x,0,goal.z-at.z).normalized()
	var force:=0.0
	for i in range(-1,2):
		for j in range(-1,2):
			for other: Vector3 in grid.get(cell+Vector2i(i,j),[]):
				var off:=at-other
				if off.length_squared()<10.0: neighbors+=1
				if off.length_squared()<2.6:
					push+=off.normalized()
					force+=maxf(0,off.normalized().dot(axis))*(1.65-off.length())
	z.crowd=neighbors
	sim.pressure.press(sim,z,axis,force)
	if at.distance_to(goal)<10 or neighbors<4: return goal
	var flank: Vector3 = (goal-at).normalized().cross(Vector3.UP)
	var spread := clampf(push.dot(flank)*1.4,-3.0,3.0)
	return goal+flank*spread


func enrage(sim, z: Dictionary) -> void:
	for ally in sim._zombies:
		if z.pos.distance_squared_to(ally.pos) > 1600: continue
		ally.fury=sim.clock+8
		ally.next=sim.clock
		ally.destination=Vector3.INF
		if z.memory.is_finite():
			ally.memory=z.memory
			ally.listen=sim.clock+8
	if z.role==T.KING:
		var kind := T.RUNNER if T.unlocked(sim.options,T.RUNNER,z.wave_id) else T.WALKER
		if T.unlocked(sim.options,kind,z.wave_id): split(sim,z,5,kind)


# Only tracked player helicopters qualify. Supply flights belong to SupplyDrops.
const WINDUP:=1.5
const TRAVEL:=1.25
const BLAST_RADIUS:=5.8
var spores: Array[Dictionary]=[]

static func airborne(sim,hull)->bool:
	if not sim._active(hull) or hull.get("team")!=0:return false
	var rotor=hull.get("heli")
	return is_instance_valid(rotor) and rotor.call("airborne") and rotor.get("state")!=rotor.get_script().get_script_constant_map().State.CRASHING


func launch_spores(sim,z:Dictionary)->bool:
	if z.role!=T.SKY or z.skill>sim.clock or spores.size()>=8:return false
	var closest:=132.0
	var target:Node3D
	for vehicle in sim.vehicles:
		if vehicle.abandoned or not airborne(sim,vehicle.body):continue
		var d:float=sim._distance(z.pos,vehicle.body.global_position)
		if d>=closest or spores.any(func(a):return a.target==vehicle.body and a.end>sim.clock):continue
		target=vehicle.body
		closest=d
	if not is_instance_valid(target):return false
	z.body.call("halt")
	z.next=sim.clock+WINDUP+.38
	z.skill=sim.clock+8.5
	z.destination=Vector3.INF
	var aim:=target.global_position
	var dir:=Vector3(aim.x-z.pos.x,0,aim.z-z.pos.z).normalized()
	if not dir.is_zero_approx():z.body.set("desired_facing",dir)
	sim._zombie_action(z,V.Action.SPORE,2.0)
	spores.append({"at":aim,"from":z.pos+Vector3.UP*1.72,"source":z.body,"target":target,
		"start":sim.clock,"release":sim.clock+WINDUP,"end":sim.clock+WINDUP+TRAVEL,"sent":false,"done":false,"hit":false,"power":z.power})
	return true


func update_spores(sim)->void:
	for i in range(spores.size()-1,-1,-1):
		var a:=spores[i]
		if not a.sent:
			if not sim._active(a.source) or a.source.get("in_melee") or a.source.global_position.distance_to(a.from-Vector3.UP*1.72)>2:
				spores.remove_at(i)
				continue
			a.sent=sim.clock>=a.release
		if not a.done and sim.clock>=a.end:
			a.done=true
			if airborne(sim,a.target) and a.target.global_position.distance_to(a.at)<=BLAST_RADIUS:
				var scale:=minf(.17,.11*float(a.power))*float(sim.options.vehicle_damage)*.01
				a.target.call("take_blast",float(a.target.call("max_hp"))*scale)
				a.hit=true
		if sim.clock>a.end+.52:spores.remove_at(i)


func sky_view()->Array:
	var events: Array=[]
	for a in spores:
		events.append({"from":a.from,"at":a.at,"start":a.start,"release":a.release,"end":a.end,"hit":a.hit,"radius":BLAST_RADIUS})
	return events



func ability(sim,z: Dictionary,p: Dictionary,distance: float,point: Vector3) -> bool:
	if sim.clock<z.skill or z.shout>0: return false
	if z.role==T.KING and (not p.is_empty() or z.pos.distance_to(sim.defense.origin)<48):
		z.shout=sim.clock+1.35
		z.skill=sim.clock+(11 if z.body.hp<z.health*.5 else 19)
		z.body.call("halt")
		sim._zombie_action(z,V.Action.ROAR,1.5)
		return true
	if p.is_empty() or p.body.get("carrier")!=null or distance<3: return false
	if z.role==T.SPITTER and distance<=23 and acid.size()<12:
		z.skill=sim.clock+10.0
		z.next=sim.clock+1.55
		z.body.call("halt")
		z.body.set("desired_facing",(point-z.pos).normalized())
		sim._zombie_action(z,V.Action.SPIT,1.6)
		acid.append({"at":point,"from":z.pos,"source":z.body,"start":sim.clock,"next":sim.clock+1.8,"end":sim.clock+6.0,"power":z.power})
		return true
	if z.role==T.HUNTER and distance<=9.0 and sim.clock>=p.pin_until+1.0:
		var land: Vector3 = sim._ground(point.move_toward(z.pos,.65))
		if land.distance_to(point)>1.6 or not clear(sim,z,land):return false
		z.skill=sim.clock+9
		leap(sim,z,land,1.1,.95,V.Action.POUNCE,p)
		return true
	return false


func impact(sim,z: Dictionary) -> float:
	if z.charge_until>sim.clock and z.run_up.distance_to(z.pos)>2.5:
		z.charge_until=0.0
		z.body.call("halt")
		z.next=sim.clock+1.2
		return z.force*2.25
	return z.force


func clear(sim,z: Dictionary,land: Vector3,exclude: Node=null) -> bool:
	var lift:=Vector3.UP*.79
	var ray:=PhysicsRayQueryParameters3D.create(z.pos+lift,land+lift,sim._world_mask)
	if is_instance_valid(exclude): ray.exclude=[exclude.get_rid()]
	return z.body.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func slip(sim,z: Dictionary,at: Vector3,goal: Vector3) -> bool:
	if z.role not in [T.CRAWLER,T.LARVA] or z.skill>sim.clock: return false
	var trench: Node = sim.game.get("trench")
	if not is_instance_valid(trench):return false
	var wire = trench.get("_wire_lines")
	var probe:=at.move_toward(goal,1.35)
	if not trench.get("wire").has(trench.call("cell_of",probe)) and not (wire!=null and wire.slow_at(probe)): return false
	var land: Vector3=sim._ground(at.move_toward(goal,3.85))
	if land.distance_to(at)>4.6 or not clear(sim,z,land): return false
	z.skill=sim.clock+2
	leap(sim,z,land,.04,1.35,V.Action.CRAWL)
	return true


func climb(sim,z: Dictionary,hit: Dictionary,edge: Vector3, supported:=false) -> bool:
	var adept: bool = z.role==T.CLIMBER
	if z.skill>sim.clock or not adept and not supported:return false
	var across:=Vector3(-hit.normal.x,0,-hit.normal.z).normalized()
	var aim:=edge+across*1.5
	var land: Vector3=sim._ground(aim)
	if land.distance_to(aim)>1.15 or (land-edge).dot(across)<.62 or not clear(sim,z,land,hit.collider):
		return false
	z.skill=sim.clock+5
	var rules: Dictionary = sim.defense.wall_rules
	var c: Vector2i = sim.defense.walls.call("cell_of_body",hit.collider)
	var height: float = rules.HEIGHT * rules.STAGE_H[sim.defense.walls.call("hits_on",c)]
	leap(sim,z,land,height+.32,1.45 if adept else 2.1,V.Action.CLIMB)
	return true


func leap(sim,z: Dictionary,land: Vector3,height: float,duration: float,action: int,p: Dictionary={}) -> void:
	z.body.call("halt")
	z.destination=Vector3.INF
	z.body.set("desired_facing",(land-z.pos).normalized())
	z.next=sim.clock+duration+.18
	sim._zombie_action(z,action,duration)
	flights[z.uid]={"z":z,"start":sim.clock,"duration":duration,"height":height,"origin":z.pos,"land":land,"victim":p}


func animate(sim) -> void:
	if flights.is_empty():return
	for id in flights.keys():
		var f: Dictionary=flights[id]
		var z: Dictionary=f.z
		var progress:=clampf((sim.clock-f.start)/f.duration,0,1)
		if not sim._active(z.body):
			if is_instance_valid(z.body): z.body.global_position=f.land if progress>.5 else f.origin
			flights.erase(id)
			continue
		var u:=smoothstep(.16,1,progress)
		var lift: float = 4*u*(1-u)*f.height
		if z.action==V.Action.CLIMB:
			# Rise on the near side, clear the cap, then drop down the far side.
			lift=f.height*smoothstep(.04,.44,progress)*(1-smoothstep(.69,1,progress))
			u=smoothstep(.31,.85,progress)
		elif z.action==V.Action.TRAMPLE:
			u=progress
			lift=f.height*sin(PI*u)
		z.body.global_position=f.origin.lerp(f.land,u)+Vector3.UP*lift
		if progress<1:continue
		flights.erase(id)
		z.pos=f.land
		if f.victim.is_empty():continue
		var p: Dictionary=f.victim
		if not sim._active(p.body) or p.body.get("carrier")!=null or not sim._can_notice(z.body,p.body,2.1):continue
		p.body.call("take_damage",9.0*z.power,z.body)
		if sim._active(p.body):
			p.pin_until=sim.clock+2.6
			p.pinned_by=z.body
			p.body.call("go_prone")
			z.next=p.pin_until
			sim._zombie_action(z,V.Action.PIN,2.6)


func pools(sim) -> void:
	for i in range(acid.size()-1,-1,-1):
		var a:=acid[i]
		if sim.clock>=a.end or (sim.clock<a.start+.8 and not sim._active(a.source)):
			acid.remove_at(i)
			continue
		if sim.clock<a.next:continue
		a.next=sim.clock+.85
		for p in sim.people:
			if sim._active(p.body) and p.body.get("carrier")==null and p.body.global_position.distance_to(a.at)<ACID_RADIUS:
				p.body.call("take_damage",5.0*a.power,a.source if is_instance_valid(a.source) else null)


func hazards() -> Array:
	var marks: Array=[]
	for a in acid: marks.append({"at":a.at,"from":a.from,"start":a.start,"end":a.end})
	return marks
