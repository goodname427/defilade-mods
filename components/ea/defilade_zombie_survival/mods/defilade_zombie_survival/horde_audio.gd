extends Node

# Cell totals let each listener mix the same assault from their own camera.
# No entity references, pathfinding, network messages, or simulation RNG here.
const CELL:=9.0
const Visual:=preload("zombie_visual.gd")
const FAR:=0
const CLOSE:=1
const FEET:=2
const RUSH:=3
const CONTACT:=4
const GAIN:=[.40,.57,.55,.43,.42]
var layers:Array[AudioStreamPlayer2D]=[]
var events:Array[AudioStreamPlayer2D]=[]
var levels:=[0.0,0.0,0.0,0.0,0.0]
var targets:=[0.0,0.0,0.0,0.0,0.0]
var sides:=[0.0,0.0,0.0,0.0,0.0]
var pitch:=[1.0,1.0,1.0,1.0,1.0]
var rng:=RandomNumberGenerator.new()
var samples:Dictionary={}
var previous:Dictionary={}
var jobs:Array[Dictionary]=[]
var warning:=0
var launched:=0
var sounded:=0
var breaks:=0
var next_swell:=0.0
var last_call:=-10.0
var last_clock:=-1.0
var ended:=false


static func measure(sim)->Dictionary:
	var cells:={}
	for z in sim._zombies:
		if not sim._active(z.body):continue
		var p:Vector3=z.body.global_position
		var key:=Vector2i(floori(p.x/CELL),floori(p.z/CELL))
		var tally:Vector4=cells.get(key,Vector4.ZERO)
		var v:Vector3=z.body.velocity
		var speed2:=v.x*v.x+v.z*v.z
		tally.x+=1
		if speed2>.45:tally.y+=1
		if speed2>10.0 or z.fury>sim.clock or z.charge_until>sim.clock:tally.z+=1
		if z.body.in_melee or (z.action_until>sim.clock and z.action in [Visual.Action.POUND,Visual.Action.BITE,Visual.Action.PIN]):
			tally.w+=1
		cells[key]=tally
	return cells


func _ready()->void:
	process_mode=Node.PROCESS_MODE_PAUSABLE
	rng.randomize()
	for i in 5:
		var layer:=_channel()
		var stream:=_sample("tide%d"%i)
		if stream!=null:stream.loop=true
		layer.stream=stream
		layers.append(layer)
	for i in 5:events.append(_channel())


func _sample(key:String)->AudioStreamOggVorbis:
	if not samples.has(key):
		var folder:String=get_script().resource_path.get_base_dir()
		samples[key]=AudioStreamOggVorbis.load_from_file(folder.path_join("audio/"+key+".ogg"))
	return samples[key]


func _channel()->AudioStreamPlayer2D:
	var ch:=AudioStreamPlayer2D.new()
	ch.bus=Visual.sfx_bus
	ch.max_distance=100000.0
	ch.panning_strength=1.0
	ch.volume_db=-80
	add_child(ch)
	return ch


func _place(player:AudioStreamPlayer2D,side:float)->void:
	var size:=get_viewport().get_visible_rect().size
	# AudioStreamPlayer2D uses the viewport's 2D listener, not the high RTS camera.
	var at:=Vector2(.5+.40*clampf(side,-1,1),.5)*size
	player.global_position=get_viewport().get_canvas_transform().affine_inverse()*at


func _event(kind:String,variants:int,side:float,db:float)->void:
	var channel:AudioStreamPlayer2D
	for ch in events:
		if not ch.playing:
			channel=ch
			break
	if channel==null:return
	var i:=rng.randi_range(0,variants-1)
	if previous.get(kind)==i:i=(i+1+rng.randi_range(0,variants-2))%variants
	previous[kind]=i
	channel.stream=_sample(kind+str(i))
	channel.volume_db=db
	channel.pitch_scale=rng.randf_range(.89,1.12)
	_place(channel,side)
	if channel.stream!=null:channel.play()


func _queue(at:float,kind:String,variants:int,side:float,level:float)->void:
	jobs.append({"at":at,"kind":kind,"variants":variants,"side":side,"level":level})


func sync(view:Dictionary)->void:
	if ended:return
	if view.finished:
		ended=true
		jobs.clear()
		for i in 5:targets[i]=0.0
		for ch in events:ch.stop()
		return
	var camera:=get_viewport().get_camera_3d()
	if camera==null or view.clock<=last_clock or get_tree().paused:return
	var now:float=view.clock
	var d:Dictionary=view.defense
	var eye:=camera.global_position
	var toward:=camera.global_basis.z
	var focus:Vector3=eye-toward*(eye.y/toward.y) if absf(toward.y)>.08 else d.origin
	var right:=Vector2(camera.global_basis.x.x,camera.global_basis.x.z).normalized()
	var here:=Vector2(focus.x,focus.z)
	var count:=0.0
	var near:=0.0
	var walking:=0.0
	var running:=0.0
	var fighting:=0.0
	var left:=0.0
	var rightward:=0.0
	var front:=0.0
	var mass_pan:=0.0
	var local_pan:=0.0
	var strongest:=0.0
	var lead_side:=0.0
	var cells:Dictionary=d.get("sound_cells",{})
	for tile:Vector2i in cells:
		var a:Vector4=cells[tile]
		var offset:=(Vector2(tile)+Vector2(.5,.5))*CELL-here
		var dist:=offset.length()
		var side:=clampf(offset.dot(right)/maxf(18.0,dist*.8),-1,1)
		var far_weight:=1.0-smoothstep(37.0,154.0,dist)
		var close_weight:=1.0-smoothstep(9.0,57.0,dist)
		var strength:=a.x*far_weight
		count+=strength
		near+=a.x*close_weight
		mass_pan+=strength*side
		local_pan+=a.x*close_weight*side
		walking+=a.y*(.28*far_weight+.72*close_weight)
		running+=a.z*(.33*far_weight+.67*close_weight)
		fighting+=a.w*close_weight
		if side<-.32:left+=strength
		elif side>.32:rightward+=strength
		else:front+=strength
		var priority:=(a.x+.7*a.z+1.9*a.w)*(.35*far_weight+.65*close_weight)
		if priority>strongest:
			strongest=priority
			lead_side=side
	var broad:=mass_pan/maxf(1,count)
	var local:=local_pan/maxf(1,near)
	var fraction:=clampf(running/maxf(1,walking),0,1)
	# Individual calls carry small groups. The mass ebbs as actual survivors thin out.
	var weight:=smoothstep(2.0,13.0,count)
	var fury:=1.0 if view.blood else 0.0
	var wet:float=.84 if view.weather==2 else 1.0
	var pressure:=minf(1,(fighting+.8*d.walls.size())/6.0)
	var duck:=.53 if not view.calls.is_empty() else 1.0
	targets[FAR]=weight*(.42+.58*smoothstep(9,72,count))*(1-.34*pressure)*wet*duck
	targets[CLOSE]=weight*smoothstep(.5,30,near)*duck
	targets[FEET]=weight*sqrt(smoothstep(.5,37,walking))*wet
	targets[RUSH]=weight*maxf(smoothstep(1,17,running),fury*.43)*duck
	targets[CONTACT]=weight*sqrt(pressure)*duck
	sides=[broad*.68,local*.85,lerpf(broad,local,.65),lead_side*.62,local]
	pitch=[.91+.08*weight,.95+.12*pressure,.78+.36*fraction+.09*fury,.96+.14*fraction,1.0+.07*pressure]
	if not d.active and not d.directions.is_empty() and warning<=d.wave:
		warning=d.wave+1
		var first:Vector3=d.directions[0]-d.origin
		var pan:=Vector2(first.x,first.z).normalized().dot(right)
		_event("distant",6,pan,-6)
		if d.seconds>=6:
			var reply:Vector3=d.directions.back()-d.origin
			_queue(now+d.seconds*.51,"distant",6,Vector2(reply.x,reply.z).normalized().dot(right),-4.8)
	if d.active and launched<d.wave:
		launched=d.wave
		sounded=0
	var phase:int=d.get("phase",2)
	if d.active and phase>sounded:
		sounded=phase
		var axis:Vector3=d.directions[0]-d.origin if not d.directions.is_empty() else Vector3.ZERO
		var pan:=Vector2(axis.x,axis.z).normalized().dot(right) if axis.length_squared()>.1 else lead_side
		if phase==2:
			_event("surge",8,pan,-5.0)
		elif phase==3 and count<18:
			_event("distant",6,pan,-9.0)
		next_swell=now+3.1
	if d.get("breaches",0)>breaks:
		breaks=d.breaches
		var hole:Vector3=d.gap-focus
		if hole.length()<88:
			var pan:=Vector2(hole.x,hole.z).normalized().dot(right)
			_event("collapse",3,pan,-1.7)
			_queue(now+.48,"surge",8,pan,-4.8)
	if not view.calls.is_empty() and now-last_call>4.5:
		last_call=now
		_queue(now+view.calls[0].remaining+.36,"surge",8,lead_side,-6.0)
	if count>=8 and now>=next_swell and now>last_call+2.5:
		var choice:=rng.randf()*(left+front+rightward)
		var side:float=-.74 if choice<left else (.74 if choice>=left+front else lead_side*.53)
		if near>=6:
			_event("surge",8,side,-7.2+pressure*2)
		else:
			_event("distant",6,side,-9)
		next_swell=now+rng.randf_range(2.35,4.35)+2.4*(1-smoothstep(8,52,count))
	for i in range(jobs.size()-1,-1,-1):
		var job:Dictionary=jobs[i]
		if job.at>now:continue
		if now-job.at<1.2 and (not cells.is_empty() or job.kind=="distant" and not d.active):
			_event(job.kind,job.variants,job.side,job.level)
		jobs.remove_at(i)
	last_clock=now


func _process(delta:float)->void:
	for i in layers.size():
		var layer:=layers[i]
		if layer.stream==null:continue
		var dest:float=targets[i]*GAIN[i]
		var old:float=levels[i]
		var speed:=4.1 if dest>old or ended else 1.45
		var gain:=lerpf(old,dest,1-exp(-delta*speed))
		levels[i]=gain
		if gain<.003:
			if layer.playing:layer.stop()
			continue
		_place(layer,sides[i])
		layer.volume_db=linear_to_db(gain)
		layer.pitch_scale=lerpf(layer.pitch_scale,pitch[i],minf(1.0,delta*1.6))
		if not layer.playing:
			layer.play(rng.randf()*layer.stream.get_length()*.95)
