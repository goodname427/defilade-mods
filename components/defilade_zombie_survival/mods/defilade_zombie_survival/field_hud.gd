extends Control

# Transient world cues only. All timers and credits use the native TownBanner.
const AMBER := Color("#ffb562")
var owner_mod: CanvasLayer
var state := {}
var remote := false
var chorus:=preload("horde_audio.gd").new()
var rain: AudioStreamPlayer
var traces := {}
var terrain: Node3D
var last_dust := 0
const Sculpt := preload("sculpt.gd")
var fx:=preload("outbreak_fx.gd").new()


func setup(_world: Node, mod: CanvasLayer) -> void:
	owner_mod = mod
	terrain=Node3D.new()
	_world.add_child(terrain)
	fx.setup(terrain)
	rain=AudioStreamPlayer.new()
	rain.process_mode=Node.PROCESS_MODE_PAUSABLE
	rain.bus=preload("zombie_visual.gd").sfx_bus
	add_child(rain)
	var dir:String=get_script().resource_path.get_base_dir()
	add_child(chorus)
	var sound:=AudioStreamWAV.load_from_file(dir.path_join("audio/rain.wav"))
	if sound!=null:
		sound.loop_mode=AudioStreamWAV.LOOP_FORWARD
		sound.loop_end=int(sound.get_length()*sound.mix_rate)
		rain.stream=sound
		rain.volume_db=-19
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func dispose() -> void:
	if is_instance_valid(terrain):terrain.queue_free()
	queue_free()


func sync(snapshot: Dictionary, client: bool) -> void:
	remote = client
	state = snapshot
	_elapsed=0.0
	var d: Dictionary = snapshot.defense
	chorus.sync(snapshot)
	for event in d.get("dust",[]):
		if event.id<=last_dust: continue
		last_dust=event.id
		if snapshot.clock<event.until and not snapshot.finished:
			_wall_dust(event)
	var pouring:bool=snapshot.weather==2 and not snapshot.finished
	if pouring and not rain.playing:rain.play()
	if not pouring and rain.playing:rain.stop()
	_debris(snapshot.remains)
	fx.sync(snapshot)
	visible = not snapshot.finished and not (not pouring and snapshot.spores.is_empty() and snapshot.pools.is_empty() and d.directions.is_empty() and d.walls.is_empty() and snapshot.calls.is_empty() and snapshot.infected.is_empty())


# Presentation only. WallNet synchronizes the geometry independently.
func _wall_dust(event: Dictionary) -> void:
	if not is_instance_valid(terrain): return
	var world := terrain.get_parent()
	var at: Vector3 = event.at
	var face: Vector3 = event.normal
	if event.broken and is_instance_valid(world.get("_collapse_dust_fx")):
		var extent := Vector2(.4,3.6) if absf(face.x)>absf(face.z) else Vector2(3.6,.4)
		var cut := Rect2(Vector2(at.x,at.z)-extent*.5,extent)
		world.call("_breach_dust",at+face*.28,[cut],1.8)
	else:
		world.call("spawn_dust",at,face,5, .78, .72, Color(.63,.6,.54,0))


func _debris(marks:Array) -> void:
	if not is_instance_valid(terrain):return
	var keep:={}
	for item in marks:
		keep[item.id]=true
		var lift: float=item.get("lift",0.0)
		var packed: bool=item.get("dug",false) or lift>0
		if traces.has(item.id):
			if traces[item.id].get_meta("packed")==packed and traces[item.id].get_meta("grounded")==(lift<=0):
				traces[item.id].global_position.y=item.at.y+.024+lift
				continue
			traces[item.id].queue_free()
		var rem:=Node3D.new()
		terrain.add_child(rem)
		rem.global_position=item.at+Vector3.UP*(.024+lift)
		rem.rotation.y=item.id*2.4
		rem.scale=Vector3.ONE*(1.6 if item.role in [11,12] else .9)
		rem.set_meta("packed",packed)
		rem.set_meta("grounded",lift<=0)
		if lift<=0:
			fx.sheet(rem,Vector3.ZERO,item.id,true)
		if packed:
			var builder:=Sculpt.new()
			if builder.begin(rem,"mound"+str(item.id%4)):
				_fallen_mesh(builder,item.id%4)
				builder.finish()
		traces[item.id]=rem
	for id in traces.keys():
		if not keep.has(id):
			if is_instance_valid(traces[id]):traces[id].queue_free()
			traces.erase(id)


# Cached, single-surface silhouettes keep a pile readable even after the
# engine retires its individual ragdolls.
func _fallen_mesh(b: RefCounted, k: int) -> void:
	var coat: Color=[Color("#494a43"),Color("#413a35"),Color("#574138"),Color("#384140")][k]
	var skin:=Color("#978576")
	var pants:=Color("#292b2c")
	b.oval(Vector3(0,.15,.19),Vector3(.236,.146,.347),coat,Vector3(.05,0,.17*k))
	b.oval(Vector3(.036,.135,.64),Vector3(.116,.121,.146),skin)
	b.oval(Vector3(.07,.154,.689),Vector3(.098,.112,.124),pants)
	b.box(Vector3(0,.125,-.159),Vector3(.35,.22,.21),pants)
	for i in 2:
		var side:=float(2*i-1)
		var knee:=Vector3(side*.151,.113+.033*((k+i)%3),-.53)
		var ankle:=Vector3(side*(.18+.06*((k+i)%3)),.081,-.89)
		var elbow:=Vector3(side*.36,.088,.194)
		var wrist:=Vector3(side*.42,.09,.47 if (i+k)%2 else -.087)
		b.rod(Vector3(side*.097,.136,-.17),knee,.156,pants)
		b.rod(knee,ankle,.115,pants)
		b.box(ankle,Vector3(.148,.145,.216),pants.darkened(.23))
		b.rod(Vector3(side*.165,.161,.35),elbow,.12,coat)
		b.rod(elbow,wrist,.091,skin)
		b.oval(wrist,Vector3(.064,.05,.077),skin)


func _process(delta: float) -> void:
	if not visible:return
	if not get_tree().paused and not state.is_empty():
		_elapsed=minf(.28,_elapsed+delta)
	if not state.is_empty() and (not state.pools.is_empty() or not state.spores.is_empty()):
		fx.animate(state,state.clock+_elapsed)
	queue_redraw()

var _elapsed:=0.0


func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(camera) or state.is_empty(): return
	var scale_ui := clampf(size.y/960, .85, 2.4)
	var d: Dictionary = state.defense
	var now:float=state.clock+_elapsed
	if state.weather==2:
		for i in 185:
			var layer:=float(i%7)/6.0
			var speed:=lerpf(490,1070,layer)*scale_ui
			var wind:=.21+.044*sin(now*1.7+i%3)
			var pt:=Vector2(fposmod(i*163.76-now*speed*.21+17*cos(now*1.7+i%3),size.x),fposmod(i*391.71+now*speed,size.y))
			draw_line(pt,pt+Vector2(-wind,1)*speed*.016,Color(.79,.85,.91,.08+.17*layer),(.7+.42*layer)*scale_ui,true)
	for spore in state.spores:
		if now>=spore.end or camera.is_position_behind(spore.at):continue
		var target:=camera.unproject_position(spore.at)
		var radius:=maxf(12*scale_ui,target.distance_to(camera.unproject_position(spore.at+camera.global_basis.x*spore.radius)))
		var u:=clampf((now-spore.start)/(spore.end-spore.start),0,1)
		for j in 4:
			var angle:=PI*j/2
			draw_arc(target,radius,angle-.59,angle+.59,18,Color(.11,.05,.08,.77),3*scale_ui,true)
			draw_arc(target,radius,angle-.58,angle+.58,18,Color("#ee9eae"),1.4*scale_ui,true)
		draw_arc(target,radius+3*scale_ui,-PI*.5,TAU*(.75-u),48,Color(AMBER,.8),1.4*scale_ui,true)
	var labels:Array[Rect2]=[]
	for entry in state.infected:
		if int(entry.net_id)<=0:continue
		var unit: Node3D = owner_mod.call("_remote_unit",entry.net_id) if remote else instance_from_id(entry.net_id)
		if not is_instance_valid(unit) or not unit.is_visible_in_tree() or camera.is_position_behind(unit.global_position):continue
		var at:=camera.unproject_position(unit.global_position+Vector3.UP*2.45)
		var tint:=Color("#ff9374") if entry.seconds>10 else Color("#ff674e").lerp(AMBER,.35+.35*sin(now*6))
		var label:="感染 %ds"%entry.seconds
		var font:=get_theme_default_font()
		var pixels:=roundi(13*scale_ui)
		var width:=font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
		var bg:=Rect2((at-Vector2(width*.5+6*scale_ui,11*scale_ui)).round(),Vector2(width+12*scale_ui,21*scale_ui))
		if not bg.intersects(Rect2(Vector2.ZERO,size)):continue
		var initial:=bg.position.y
		for occupied in labels:
			if bg.intersects(occupied):
				bg.position.y=occupied.position.y-bg.size.y-2*scale_ui
		labels.append(bg)
		labels.sort_custom(func(a,b):return a.position.y>b.position.y)
		if initial!=bg.position.y:
			draw_line(bg.get_center(),at,Color(tint,.62),scale_ui,true)
			at.y+=bg.position.y-initial
		draw_rect(bg,Color(.046,.037,.03,.87))
		draw_rect(Rect2(bg.position,Vector2(2*scale_ui,bg.size.y)),tint)
		draw_string(font,(at+Vector2(-width*.5,4*scale_ui)).round(),label,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels,tint)
	for source in d.directions:
		var delta: Vector3 = source - d.origin
		var dir := Vector2(camera.global_basis.x.dot(delta), -camera.global_basis.y.dot(delta)).normalized()
		var normal := dir.orthogonal()
		var center := size*.5
		var edge := minf((center.x-50*scale_ui)/maxf(.01,absf(dir.x)),(center.y-100*scale_ui)/maxf(.01,absf(dir.y)))
		var tip := center + dir*edge
		for j in 2:
			var pos := tip + dir*(12*j + 3.0*sin(state.clock*4.0))*scale_ui
			var arrow := PackedVector2Array([pos+(dir+normal)*9*scale_ui,pos,pos+(dir-normal)*9*scale_ui])
			draw_polyline(arrow,Color(0.06,.04,.03,.83),5*scale_ui,true)
			draw_polyline(arrow,Color(AMBER,1.0-.4*j),2.5*scale_ui,true)
	for wall in d.walls:
		if camera.is_position_behind(wall.at): continue
		var pos := camera.unproject_position(wall.at + Vector3.UP*2.5)
		var bar := Rect2(pos-Vector2(15,2)*scale_ui, Vector2(30,4)*scale_ui)
		draw_rect(bar.grow(scale_ui),Color(.08,.06,.05,.85))
		bar.size.x *= wall.left
		draw_rect(bar,Color("#e9744d").lerp(AMBER,wall.left))
	for warning in state.calls:
		var unit: Node3D = owner_mod.call("_remote_unit",warning.id) if remote else instance_from_id(warning.id)
		if not is_instance_valid(unit) or not unit.is_visible_in_tree() or camera.is_position_behind(unit.global_position):continue
		var at := camera.unproject_position(unit.global_position+Vector3.UP*2.25)
		var fraction := clampf(1.0-warning.remaining/1.35,0,1)
		for side in [0.0,PI]:
			draw_arc(at,scale_ui*(6+9*fraction),side-.8,side+.8,12,AMBER,2*scale_ui,true)
