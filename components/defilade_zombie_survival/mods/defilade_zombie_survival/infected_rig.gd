extends RefCounted

# A presentation-only skeleton. Never edit the soldier's mesh, animation player,
# ragdoll or skin. The mesh, texture, skin and clips are shared read-only.
var _rig: Skeleton3D
var _pending:=0.0
var _started:=false
var _spine:int
const T := preload("strains.gd")
const FLIP := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
const IDLE := &"robot/limp_idle"
const LIMP := &"robot/limp_walk"
const WALK := &"robot/walking_nogun"
const RUN := &"robot/running_nogun"
const PRONE := &"robot/prone_idle"
const CRAWL := &"robot/prone_crawl"
var _player: AnimationPlayer
var _clip: StringName
var _walk: StringName
var _seed: float
var _crawling: bool
var _hips: int
var _chest: int
var _head: int
var _limbs: Array[int] = []
var _bases: Array[Basis] = []
static var _materials := {}
static var _fabric: Shader
static var _noise: NoiseTexture2D


static func grain() -> NoiseTexture2D:
	if not _noise:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = .044
		noise.fractal_octaves = 5
		_noise = NoiseTexture2D.new()
		_noise.width = 256
		_noise.height = 256
		_noise.seamless = true
		_noise.noise = noise
	return _noise


static func _weathered(atlas: Texture2D, tint: Color, pattern: int) -> ShaderMaterial:
	var key := [atlas, tint, pattern]
	if _materials.has(key):
		return _materials[key]
	if not _fabric:
		_fabric = Shader.new()
		_fabric.code = """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D uniform_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D wear : repeat_enable, filter_linear_mipmap;
uniform vec3 dye : source_color;
uniform vec2 offset;
void fragment() {
	vec3 cloth = texture(uniform_map, UV).rgb;
	float value = dot(cloth,vec3(.27,.62,.11));
	float folds = texture(wear, UV * 4.0 + offset).r;
	float flecks = texture(wear, UV * 25.0).r;
	float stain = smoothstep(.64,.83,folds*.74 + flecks*.32);
	float tape = smoothstep(.035,.14,max(cloth.b-max(cloth.r,cloth.g),cloth.r-max(cloth.g,cloth.b)*2.0));
	vec3 washed = mix(cloth,vec3(value),.53+.47*tape);
	vec3 faded = washed * mix(vec3(1.26),dye*4.2,.47) * (.74+.53*flecks);
	ALBEDO = mix(faded, vec3(.15,.026,.015)*(.14+value), stain*.86);
	ROUGHNESS = .94-.28*stain;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _fabric
	m.set_shader_parameter("uniform_map", atlas)
	m.set_shader_parameter("wear", grain())
	m.set_shader_parameter("dye", tint)
	m.set_shader_parameter("offset", Vector2(pattern*.22,pattern*.37))
	_materials[key] = m
	return m


# Only borrow uniforms that are already in this scene. The pool holds weak
# references and never changes the identity, team or kit of a simulation unit.
static var _pool: Array[WeakRef]=[]
static var _scene_id:=0


static func appearance(view:Node3D,source:Node3D,variant:int)->Node3D:
	if not source or variant%4==0:return source
	var scene:=view.get_tree().current_scene
	if not scene:return source
	if _scene_id!=scene.get_instance_id() or (not _pool.is_empty() and not _pool[0].get_ref()):
		_pool.clear()
		_scene_id=scene.get_instance_id()
		var seen:={}
		for unit in scene.find_children("*","CharacterBody3D",true,false):
			var model:=unit.get("_model") as Node3D
			if not model or seen.has(model.name) or unit.has_meta(&"survival_zombie"):continue
			if model.has_node("AnimationPlayer") and not model.is_queued_for_deletion():
				_pool.append(weakref(model))
				seen[model.name]=true
				if seen.size()>=6:break
	if not _pool.is_empty():
		var candidate:=_pool[variant%_pool.size()].get_ref() as Node3D
		if is_instance_valid(candidate):return candidate
	return source


func bind(view: Node3D, source: Node3D, tint: Color, pattern: int) -> bool:
	if not is_instance_valid(source):
		return false
	var bones := source.find_child("GeneralSkeleton", true, false) as Skeleton3D
	var player := source.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if not bones or not player or not player.has_animation_library("robot"):
		return false
	var garment := bones.get_node_or_null("Body") as MeshInstance3D
	if not garment or not garment.mesh or garment.mesh.get_surface_count()!=1 or not garment.skin:
		return false
	var base := garment.get_active_material(0) as StandardMaterial3D
	if not base or not base.albedo_texture:
		return false
	for label in ["Hips","Spine","Chest","UpperChest","Neck","Head"]:
		if bones.find_bone(label)<0:
			return false
	for prefix in ["Left","Right"]:
		for part in ["UpperArm","LowerArm","Hand","UpperLeg","LowerLeg","Foot"]:
			if bones.find_bone(prefix+part)<0:
				return false
	for clip in [IDLE,WALK,LIMP,RUN,PRONE,CRAWL]:
		if not player.has_animation(clip):
			return false
		var motion := player.get_animation(clip)
		if motion.length<=0 or motion.get_track_count()==0:
			return false
		for j in motion.get_track_count():
			var path := motion.track_get_path(j)
			if path.get_name_count()!=1 or path.get_name(0)!=&"%GeneralSkeleton" or path.get_subname_count()!=1 or bones.find_bone(path.get_subname(0))<0:
				return false
	_rig=Skeleton3D.new()
	_rig.name="GeneralSkeleton"
	view.add_child(_rig)
	_rig.owner=view
	_rig.unique_name_in_owner=true
	_rig.rotation.y=PI
	for i in bones.get_bone_count():
		_rig.add_bone(bones.get_bone_name(i))
		_rig.set_bone_parent(i,bones.get_bone_parent(i))
		_rig.set_bone_rest(i,bones.get_bone_rest(i))
	_rig.reset_bone_poses()
	var mesh := MeshInstance3D.new()
	mesh.mesh = garment.mesh
	mesh.skin = garment.skin
	mesh.skeleton = NodePath("..")
	mesh.material_override = _weathered(base.albedo_texture,tint,pattern)
	mesh.custom_aabb = AABB(Vector3(-1.4,-.5,-1.6),Vector3(2.8,3,3.2))
	_rig.add_child(mesh)
	_player=AnimationPlayer.new()
	view.add_child(_player)
	_player.owner=view
	_player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_player.add_animation_library("robot",player.get_animation_library("robot"))
	_spine=_rig.find_bone("Spine")
	_hips=_rig.find_bone("Hips")
	_chest=_rig.find_bone("UpperChest")
	_head=_rig.find_bone("Head")
	# The source T-pose faces +Z with arms along X. Our overlays face -Z with arms down.
	for i in 2:
		var prefix: String = "Left" if i==0 else "Right"
		for part in ["UpperArm","LowerArm","Hand","UpperLeg","LowerLeg","Foot"]:
			var bone:=_rig.find_bone(prefix+part)
			_limbs.append(bone)
			var rest:=_rig.get_bone_global_rest(bone).basis
			if part.ends_with("Arm") or part=="Hand":
				rest=Basis(Vector3.BACK,-PI*.5 if i==0 else PI*.5)*rest
			_bases.append(rest)
	_crawling=view._role in [T.CRAWLER,T.LARVA]
	_walk=LIMP if view._variant%3==0 or view._role in [T.TURNED,T.CALLER,T.BROOD] else WALK
	_seed=fposmod(view._variant*.618034,1.0)
	_select(PRONE if _crawling else IDLE,0.0)
	_player.advance(0)
	return true


func _select(clip: StringName, blend: float) -> void:
	_clip=clip
	_player.play(clip,blend)
	_player.seek(_player.current_animation_length*_seed,true)


func _motion(speed:float,delta:float) -> void:
	var moving:=speed>(.12 if _clip!=IDLE and _clip!=PRONE else .32)
	var running:=speed>(2.55 if _clip==RUN else 2.95)
	var clip:=RUN if running else (_walk if moving else IDLE)
	if _crawling:
		clip=CRAWL if moving else PRONE
	if clip!=_clip:
		_select(clip,.21)
	# Loops belong to the player. Do not change flags on shared animations.
	var rate:=1.0
	if moving:
		var cycle:=2.72 if running else (1.42 if clip==LIMP else 1.67)
		if _crawling:cycle=2.24
		rate=clampf(speed*_player.current_animation_length/cycle,.52,2.45)
	var advance:=delta*rate
	var length:=_player.current_animation_length
	if _player.current_animation_position+advance>=length:
		_player.seek(fposmod(_player.current_animation_position+advance,length),true)
	else:
		_player.advance(advance)


func _rotate(bone:int,rotation:Basis,weight:float) -> void:
	if weight<=0.001:return
	var native:=_rig.get_bone_global_pose(bone)
	native.basis=native.basis.slerp(rotation.orthonormalized(),minf(1,weight))
	_rig.set_bone_global_pose(bone,native)


func update(view: Node3D,delta:float) -> void:
	# Stagger distant skeletons. Keep action events and sound on the original
	# per-frame clock. Always draw the first and final pose.
	_pending+=delta
	var camera:=view.get_viewport().get_camera_3d()
	if _started and camera and view._fallen<1.0:
		var distance:=camera.global_position.distance_squared_to(view.global_position)
		var period:=6 if distance>10000 else (3 if distance>2500 else (2 if distance>900 else 1))
		if period>1 and _pending<.11 and (Engine.get_process_frames()+view.get_instance_id())%period!=0:return
	_started=true
	_motion(view._speed/view.scale.y,_pending)
	_pending=0.0
	var down:float=view._fallen
	var pose:Vector4=view._gesture
	var force:=clampf(maxf(absf(pose.x),maxf(absf(pose.y),absf(pose.z)))*1.7,0,1)
	var prone:=1.0 if _crawling else 0.0
	var collapse:float=maxf(down,view._floor_weight)
	var hips:Transform3D=view._hips.transform
	var chest:Transform3D=hips*view._chest.transform
	var head:Transform3D=chest*view._head.transform
	var root:=_rig.get_bone_pose(_hips)
	# Native motion is retargeted from rigs with slightly different leg lengths.
	# Lower the supporting sole but retain the airborne portion of a run.
	if not _crawling:
		var support:=minf(_rig.get_bone_global_pose(_limbs[5]).origin.y,_rig.get_bone_global_pose(_limbs[11]).origin.y)
		root.origin.y-=clampf(support-.087,0,.088)
	root.origin.y-=minf(pose.w,.055)*(1-prone)*(1-collapse)
	root.origin.z+=.12*force
	root=root.interpolate_with(FLIP*hips*FLIP,collapse)
	_rig.set_bone_pose(_hips,root)
	var breath:=float(view._breathing)
	var curl:=(.16+.05*breath-.2*sin(float(view._hit)*PI/.34))*(1-collapse)
	_rig.set_bone_pose_rotation(_spine,Quaternion(Vector3.RIGHT,curl*(1-prone))*_rig.get_bone_pose_rotation(_spine))
	_rotate(_chest,FLIP.basis*chest.basis*FLIP.basis,maxf(collapse,lerpf(.28,.94,force)))
	_rotate(_head,FLIP.basis*head.basis*FLIP.basis,maxf(collapse,maxf(.72,force)))
	for i in 2:
		var reach:=.93 if i==view._variant%2 else .68
		if _clip==RUN:reach*=.74
		var w:=maxf(collapse,lerpf(reach*(1-prone),1.0,force))
		var arm:Transform3D=chest*view._arms[i].transform
		if not _crawling:
			# The base pose is hunched. Recover the forward reach lost to the spine.
			var extension:=clampf(-pose.x,0,.8)*force
			arm.basis=Basis(Vector3.RIGHT,(.21+.9*extension)*(1-collapse))*arm.basis
		var fore:Transform3D=arm*view._forearms[i].transform
		var j:=6*i
		_rotate(_limbs[j],FLIP.basis*arm.basis*FLIP.basis*_bases[j],w)
		_rotate(_limbs[j+1],FLIP.basis*fore.basis*FLIP.basis*_bases[j+1],w)
		var wrist:=fore.basis*Basis.from_euler(Vector3(-.32+.13*breath,.11,.19 if i==0 else -.19))
		_rotate(_limbs[j+2],FLIP.basis*wrist*FLIP.basis*_bases[j+2],w)
		var leg_weight:float=maxf(collapse,view._leg_weight)
		if leg_weight>.001:
			var leg:Transform3D=hips*view._legs[i].transform
			var shin:Transform3D=leg*view._shins[i].transform
			_rotate(_limbs[j+3],FLIP.basis*leg.basis*FLIP.basis*_bases[j+3],leg_weight)
			_rotate(_limbs[j+4],FLIP.basis*shin.basis*FLIP.basis*_bases[j+4],leg_weight)
			_rotate(_limbs[j+5],FLIP.basis*shin.basis*FLIP.basis*_bases[j+5],leg_weight)
	# Infection details follow the final mixed pose, including native head motion.
	var top:=FLIP*_rig.get_bone_global_pose(_chest)*FLIP
	top.origin+=top.basis*Vector3(0,-.194,0)
	view._torso_detail.transform=top.scaled_local(view._chest.scale)
	view._face_detail.transform=FLIP*_rig.get_bone_global_pose(_head)*FLIP
