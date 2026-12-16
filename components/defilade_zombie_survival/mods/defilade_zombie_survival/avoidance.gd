extends RefCounted

# Only the match owner runs this. Let the native controllers move units and
# keep their orders, waypoints, speed, collisions and network replication.
const ALERT := 7.6
const STEP_BACK := 4.6
const MARGIN := .65
const TURNS := [0.0, .52, -.52, 1.05, -1.05, 1.57, -1.57, 2.2, -2.2, PI]
var _reserved: Array[Vector3] = []
var _moving: Array[Dictionary] = []
var _hover: Array[Dictionary] = []


# The ordinary combat AI may dive to the ground as soon as an enemy appears.
# Defer that decision for the first stride only. Leave the native motion and
# command handlers active, and yield on the first tick of a new order.
func resume(sim,finish:=false)->void:
	for i in range(_moving.size()-1,-1,-1):
		var move:=_moving[i]
		var brain=move.brain
		if is_instance_valid(brain):
			var man=move.person.body
			var changed:bool=brain.direct_serial!=move.serial or brain.order_at!=move.order or brain.order_direct or brain.direct_on
			if changed:
				move.person.react_after=sim.clock+1.0
				# A direct order can arrive before the controller has replanned.
				# Only discard the old evacuation path, never a replacement path.
				if sim._active(man) and move.goal!=null and brain.get("_path_goal")==move.goal and man.carrier==null:
					man.halt()
			if not finish and not changed and sim.clock<move.until and sim._active(man) \
					and not man.in_melee and man.carrier==null and man.is_moving() \
					and not man.is_prone() and move.person.pin_until<=sim.clock:
				continue
			if move.deferred:brain.suspended=false
		_moving.remove_at(i)
	if finish:_restore_hover(sim,true)


func update(sim) -> void:
	_reserved.clear()
	var ground:bool=not sim.threats.acid.is_empty() or not sim.threats.grid.is_empty()
	for person in sim.people:
		if not sim._active(person.body):continue
		var man:Node3D=person.body
		if man.get("team")!=0 or man.get("carrier")!=null or man.get("in_melee") or person.pin_until>sim.clock:continue
		var brain=man.get("brain")
		if not is_instance_valid(brain) or brain.suspended:continue
		# A new player order has priority. Do not keep reissuing a dodge.
		if person.get("serial",brain.direct_serial)!=brain.direct_serial or person.get("order",brain.order_at)!=brain.order_at:
			person.react_after=sim.clock+1.0
			person.regroup_at=0.0
		person.serial=brain.direct_serial
		person.order=brain.order_at
		if not ground or sim.clock<person.get("react_after",0.0) or brain.order_direct or brain.direct_on:continue
		if not brain.waypoints.is_empty() or brain.order_garrison or is_instance_valid(brain.order_house):continue
		if brain.build_ordered or is_instance_valid(brain.get("_order_carrier")):continue
		var states:Dictionary=brain.State
		if brain.state not in [states.ADVANCE,states.MOVE_TO_COVER,states.IN_COVER,states.PEEK,
				states.REPOSITION,states.LAST_STAND,states.MANOEUVRE,states.PRONE]:continue
		if man.vaulting() or man.blast_helpless() or is_instance_valid(brain.get("_dodge_nade")):continue
		_foot(sim,person,man,brain)
	_restore_hover(sim)
	for event in sim.threats.spores:
		if not event.done and not event.get("dodged",false):
			_air(sim,event)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x,0,v.z)


func _foot(sim,person:Dictionary,man:Node3D,brain) -> void:
	var at:=man.global_position
	var velocity:=_flat(man.get("velocity"))
	var ahead:=at+velocity.limit_length(4.5)*.72
	var repulse:=Vector3.ZERO
	var toxic:=false
	var margin:float=sim.threats.ACID_RADIUS+MARGIN
	var depth:=0.0
	var urgency:=false
	for pool in sim.threats.acid:
		var offset:=_flat(at-pool.at)
		var d:=offset.length()
		var predicted:=_flat(ahead-pool.at).length()
		if d>=margin and predicted>=margin:continue
		if d>=margin-.3 and predicted>=d:continue
		if d>=margin and pool.end-sim.clock<.35:continue
		depth=maxf(depth,margin-d)
		urgency=urgency or d<sim.threats.ACID_RADIUS
		toxic=true
		repulse+=offset.normalized() if d>.15 else _flat(at-pool.from).normalized()
	if not toxic:
		if sim.threats.grid.is_empty() or sim.clock<person.get("back_after",0.0):return
		if brain.in_trench() or brain.stance!=brain.Stance.ATTACK_MOVE:return
		# Cover-seeking often takes a unit well beyond its order point.
		# Limit repeated retreats relative to where the danger began.
		if sim.clock<person.get("regroup_at",0.0) and _flat(at-person.retreat_from).length()>8.0:return
	var key:=Vector2i(floori(at.x/4),floori(at.z/4))
	var close:Array[Vector3]=[]
	var away:=Vector3.ZERO
	for i in range(-2,3):
		for j in range(-2,3):
			for other:Vector3 in sim.threats.grid.get(key+Vector2i(i,j),[]):
				var offset:=_flat(at-other)
				var d:=offset.length_squared()
				if d>ALERT*ALERT or absf(at.y-other.y)>2.5:continue
				close.append(other)
				away+=offset/maxf(.25,d)
				if close.size()>=16:break
			if close.size()>=16:break
		if close.size()>=16:break
	if not toxic:
		if close.is_empty():return
		var nearest:=close[0]
		for other in close:
			if at.distance_squared_to(other)<at.distance_squared_to(nearest):nearest=other
		# A zombie on the other side of a solid wall is not a reason to leave cover.
		if not _clear(sim,man,nearest):return
		if velocity.dot(away.normalized())>1.6:return
	var bias:=repulse.normalized()*1.45+away.normalized()
	if bias.is_zero_approx():bias=-sim._forward
	var best:=-INF
	var goal:=Vector3.INF
	var facing:=_flat(man.get("desired_facing")).normalized()
	var length:=clampf(depth+2.0,2.8,6.4) if toxic else STEP_BACK
	for turn in TURNS:
		var dir:=bias.normalized().rotated(Vector3.UP,turn)
		var end:=at+dir*length
		if maxf(absf(end.x),absf(end.z))>sim._half-10:continue
		var score:=dir.dot(bias)*2+dir.dot(velocity)*.22
		if toxic:score+=dir.dot(facing)*1.25
		for pool in sim.threats.acid:
			var center:Vector3=pool.at
			var start:=_flat(at-center)
			var finish:=_flat(end-center)
			var near:=start+dir*clampf(-start.dot(dir),0,length)
			if near.length()<minf(start.length(),margin)-.12:score-=22
			score-=18*maxf(0,margin-finish.length())
		for other in close:
			var dist:=_flat(other-at)
			if (dist-dir*clampf(dir.dot(dist),0,length)).length()<minf(2.2,dist.length())-.1:score-=10
			score-=maxf(0,5.0-_flat(end-other).length())
		for stand in _reserved:
			if stand.distance_squared_to(end)<2.25:score-=2.8
		if score<=best:continue
		var land:Vector3=sim._ground(end)
		if land.distance_to(end)>1.0 or not _clear(sim,man,land):continue
		best=score
		goal=land
	if not goal.is_finite() or (not urgency and best< -3):return
	var delta:=_flat(goal-at)
	var path:Variant=brain.get("_path_goal")
	if velocity.dot(delta.normalized())>1.6 and path is Vector3 and path.is_finite():
		var clear:=true
		for pool in sim.threats.acid:
			if _flat(path-pool.at).length()<margin:clear=false
		if clear:return
	# evacuate walks radially out of a circle without replacing the original order.
	if man.is_prone() and man.has_method("get_up_from_prone"):man.call("get_up_from_prone",1.0,true)
	brain.evacuate(at-delta.normalized()*.25,delta.length()+.25)
	if man.call("is_moving") and not man.is_prone():
		var defer_thinking:=not close.is_empty()
		_moving.append({"brain":brain,"person":person,"order":brain.order_at,"serial":brain.direct_serial,
			"until":sim.clock+1.25,"goal":brain.get("_path_goal"),"deferred":defer_thinking})
		if defer_thinking:brain.suspended=true
	_reserved.append(goal)
	if toxic:person.react_after=sim.clock+1.26
	else:
		if sim.clock>=person.get("regroup_at",0.0):
			person.retreat_from=at
			person.regroup_at=sim.clock+9.0
		person.back_after=sim.clock+2.2


static func _clear(sim,man:Node3D,to:Vector3)->bool:
	var lift:=Vector3.UP*.9
	var ray:=PhysicsRayQueryParameters3D.create(man.global_position+lift,to+lift,sim._world_mask)
	return man.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

# Change the temporary hover point only while the helicopter still owns it.
# A cancelled launch, a new order or a switch to landing ends our involvement.
func _restore_hover(sim,finish:=false)->void:
	for i in range(_hover.size()-1,-1,-1):
		var change:=_hover[i]
		var event:Dictionary=change.event
		var hull=event.target
		if sim.threats.airborne(sim,hull):
			var rotor=hull.heli
			if rotor.state==rotor.State.HOVER and rotor.get("_hold_at")==change.temporary:
				if not finish and not event.done and sim.threats.spores.has(event):continue
				rotor.set("_hold_at",change.original)
		_hover.remove_at(i)


func _air(sim,event:Dictionary)->void:
	var hull=event.target
	if not sim.threats.airborne(sim,hull):return
	var rotor=hull.heli
	if rotor.state!=rotor.State.HOVER or rotor.get("_going_home") or rotor.get("_rope_pending") or rotor.get("_pickup"):return
	if rotor.has_method("evading") and rotor.evading()>0:return
	var original=rotor.get("_hold_at")
	if not original is Vector3:return
	var here:Vector3=hull.global_position
	var v:=_flat(rotor.velocity())
	var offset:=_flat(here-event.at)
	var safe:float=sim.threats.BLAST_RADIUS+1.2
	if offset.length()>safe or (offset+v*minf(1.2,event.end-sim.clock)).length()>safe:return
	var side:=_flat(here-event.from).cross(Vector3.UP).normalized()
	if side.is_zero_approx():side=Vector3.RIGHT
	if side.dot(v)<0:side=-side
	var best:=-INF
	var goal:=Vector3.INF
	for turn in TURNS:
		var dir:=side.rotated(Vector3.UP,turn)
		var dest:=_flat(here)+dir*16.0
		if maxf(absf(dest.x),absf(dest.z))>sim._half-12:continue
		var score:=dir.dot(v)+dir.dot(side)*.3
		for other in sim.threats.spores:
			if not other.done:score-=maxf(0,safe-_flat(dest-other.at).length())*2
		if score>best:
			best=score
			goal=dest
	if goal.is_finite():
		event.dodged=true
		_hover.append({"event":event,"original":original,"temporary":goal})
		rotor.set("_hold_at",goal)
