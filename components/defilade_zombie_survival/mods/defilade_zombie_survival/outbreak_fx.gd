extends RefCounted

# Cosmetic only. Use the same snapshot clock and event positions on both peers.
# No physics bodies, collision queries or gameplay RNG.
const Rig := preload("infected_rig.gd")
const ACID_RADIUS := 3.75
const SURFACE := """
shader_type spatial;
render_mode cull_disabled, depth_draw_never, unshaded;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
instance uniform float age = 0.0;
instance uniform float seed = 0.0;
instance uniform float fade = 1.0;
uniform bool remains = false;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	vec2 q = UV + vec2(seed,seed*.61);
	float a = texture(grain, q*.85).r;
	float b = texture(grain, q*3.3).r;
	float c = texture(grain, q*9.0).r;
	float edge = r + .42*(a-.5) + .17*(b-.5) + .09*(c-.5);
	if (remains) {
		float wet = 1.0 - smoothstep(.32,.64,edge);
		float flecks = smoothstep(.7,.83,c*.71 + b*.42) * (1.0-smoothstep(.54,.98,r));
		ALBEDO = mix(vec3(.042,.012,.009),vec3(.17,.027,.015),b);
		ALPHA = (.72*wet + .65*flecks*(1.0-wet))*fade;
	} else {
		// Keep a precise perimeter even when the liquid has a ragged outline.
		float time = max(age,0.0);
		float rim = 1.0-smoothstep(.006,.016+fwidth(r),abs(r-.96));
		float tide = texture(grain,q*1.8 + vec2(.042,-.029)*time).r;
		float crest = smoothstep(.56,.76,.46*tide+.32*b+.24*c);
		float wave = .5+.5*cos(26.0*r-6.0*time+4.0*a);
		float bloom = smoothstep(0.0,.38,time);
		float cover = (1.0-smoothstep(.63,.92,edge+.05*tide)) * (1.0-smoothstep(.82,.98,r));
		float foam = smoothstep(.14,.33,crest+.11*wave)*cover;
		vec3 sap = mix(vec3(.054,.088,.013),vec3(.34,.48,.056),tide*.83+wave*.12);
		vec3 color = mix(sap,vec3(.66,.8,.27),foam*.81);
		float spread = 1.0-smoothstep(.89*bloom,.89*bloom+.1,r);
		float ripple = (1.0-smoothstep(.009,.045,abs(r-.88*bloom)))*(1.0-bloom);
		if (age<0.0) {
			float sweep = 1.0-smoothstep(.004,.027,abs(r-clamp(-age/1.8,0.0,1.0)*.96));
			float ticks = smoothstep(-.72,-.58,cos(12.0*atan(p.y,p.x+.00001)));
			ALBEDO=vec3(.92,.56,.15);
			ALPHA=(.042*cover+.84*ticks*rim+.26*sweep)*fade;
		} else {
			ALBEDO=mix(color,vec3(.7,.84,.34),max(rim*.6,ripple));
			ALPHA=clamp((.57+.24*foam)*cover*spread+.54*rim+.56*ripple,0.0,.92)*fade;
		}
	}
}
"""
const VAPOUR := """
shader_type spatial;
render_mode cull_disabled, depth_draw_never, unshaded;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
void vertex(){
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
	MODELVIEW_MATRIX=MODELVIEW_MATRIX*mat4(vec4(length(MODEL_MATRIX[0].xyz),0.,0.,0.),vec4(0.,length(MODEL_MATRIX[1].xyz),0.,0.),vec4(0.,0.,1.,0.),vec4(0.,0.,0.,1.));
}
void fragment(){
	float d=length(UV-.5)*2.0;
	float n=texture(grain,UV*.73+vec2(COLOR.b,COLOR.g)).r;
	ALBEDO=COLOR.rgb;
	ALPHA=COLOR.a*(1.0-smoothstep(.09,1.0,d)) * smoothstep(.18,.77,n);
}
"""
var _world:Node3D
var _puddles:={}
var _acid:PlaneMesh
var _stain:PlaneMesh
var _drops:MultiMesh
var _mist:MultiMesh
var _n:=0
var _m:=0


func setup(root:Node3D)->void:
	_world=root
	var floor_material:=_shader(SURFACE)
	_acid=PlaneMesh.new()
	_acid.material=floor_material
	_stain=PlaneMesh.new()
	_stain.material=floor_material.duplicate()
	_stain.material.set_shader_parameter("remains",true)
	var bead:=SphereMesh.new()
	bead.radius=1
	bead.height=2
	bead.radial_segments=8
	bead.rings=4
	var gloss:=StandardMaterial3D.new()
	gloss.vertex_color_use_as_albedo=true
	gloss.roughness=.28
	bead.material=gloss
	var sprite:=QuadMesh.new()
	sprite.material=_shader(VAPOUR)
	_drops=_batch(bead,384)
	_mist=_batch(sprite,120)


func _shader(source:String)->ShaderMaterial:
	var mat:=ShaderMaterial.new()
	mat.shader=Shader.new()
	mat.shader.code=source
	mat.set_shader_parameter("grain",Rig.grain())
	return mat


func _batch(mesh:Mesh,limit:int)->MultiMesh:
	var node:=MultiMeshInstance3D.new()
	var data:=MultiMesh.new()
	data.transform_format=MultiMesh.TRANSFORM_3D
	data.use_colors=true
	data.mesh=mesh
	data.instance_count=limit
	data.visible_instance_count=0
	node.multimesh=data
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(node)
	return data


func sheet(parent:Node3D,at:Vector3,id:int,stain:bool)->MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=_stain if stain else _acid
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position=at
	node.scale=Vector3(.81,1,1.25) if stain else Vector3.ONE*(ACID_RADIUS/.96)
	node.set_instance_shader_parameter("seed",fposmod(id*.618034,1.0))
	parent.add_child(node)
	return node


func sync(snapshot:Dictionary)->void:
	var live:={}
	if not snapshot.finished:
		for mark in snapshot.pools:
			var key:=[mark.start,mark.from,mark.at]
			var patch:MeshInstance3D=_puddles.get(key)
			if not is_instance_valid(patch):
				patch=sheet(_world,mark.at+Vector3.UP*.038,hash(key),false)
			live[key]=patch
	for key in _puddles:
		if not live.has(key):_puddles[key].queue_free()
	_puddles=live
	if snapshot.finished or (snapshot.pools.is_empty() and snapshot.spores.is_empty()):
		_drops.visible_instance_count=0
		_mist.visible_instance_count=0


func _bead(at:Vector3,r:float,col:Color,axis:=Vector3.UP,stretch:=1.0)->void:
	if _n>=_drops.instance_count or r<=.001:return
	var basis:=Basis(Quaternion(Vector3.UP,axis.normalized())) if axis.length_squared()>.0001 else Basis.IDENTITY
	_drops.set_instance_transform(_n,Transform3D(basis.scaled_local(Vector3(r,r*stretch,r)),at))
	_drops.set_instance_color(_n,col)
	_n+=1


func _cloud(at:Vector3,r:float,col:Color)->void:
	if _m>=_mist.instance_count or col.a<=.001:return
	_mist.set_instance_transform(_m,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*r),at))
	_mist.set_instance_color(_m,col)
	_m+=1


func _flight(a:Vector3,b:Vector3,f:float,arc:float,col:Color,r:float)->void:
	for j in 9:
		var s:=f-.018*j
		if s<0:break
		var pt:=a.lerp(b,s)+Vector3.UP*arc*s*(1-s)
		var velocity:=b-a+Vector3.UP*arc*(1-2*s)
		var scatter:=Vector3(cos(j*2.4),sin(j*1.4),sin(j*2.4))*j*.023
		_bead(pt+scatter,r*(1.0 if j==0 else .52-.041*j),col.lightened(.16*sin(j*.33)),velocity,1.46)
		if j%2==0:_cloud(pt,r*(3.2+.32*j),Color(col,.42-.042*j))


func _splash(at:Vector3,u:float,col:Color,radius:float,sky:bool)->void:
	for i in 16:
		var dir:=Vector3.RIGHT.rotated(Vector3.UP,2.4*i)
		var reach:=radius*(.33+.064*(i%10))
		var h:=(1.3+.71*(i%5))*u*(1.0-u)
		if sky:h+=u*(i%4-2)*.81
		var p:=at+dir*reach*u+Vector3.UP*h
		_bead(p,(.07+.012*(i%4))*(1.0-u),col.lightened(.06*(i%3)),dir*reach+Vector3.UP*(2-4*u),1.85)
		if i%3==0:_cloud(p,1.0+2*u,Color(col,.54*(1-u)))


func animate(snapshot:Dictionary,now:float)->void:
	_n=0
	_m=0
	var acid:=Color("#b9d458").srgb_to_linear()
	for mark in snapshot.pools:
		var t:float=now-mark.start-1.8
		var at:Vector3=mark.at
		var patch:MeshInstance3D=_puddles.get([mark.start,mark.from,at])
		if not patch:continue
		var fade:=clampf(mark.end-now,0,1)
		patch.set_instance_shader_parameter("age",t)
		patch.set_instance_shader_parameter("fade",fade)
		if t<0:
			if t>=-1:_flight(mark.from+Vector3.UP*1.7,at,t+1,9,acid,.15)
			continue
		if t<.54:_splash(at,t/.54,acid,3.5,false)
		for j in 7:
			var u:=fposmod(t*(.63+.09*(j%4))+.618*j,1.0)
			var dir:=Vector3.RIGHT.rotated(Vector3.UP,j*2.4+mark.start)
			var spot:=at+dir*(.62+.31*j)
			_cloud(spot+Vector3(.39*u,.14+u*.84,0),1.2+1.3*u,Color(.51,.62,.22,.33*sin(PI*u)*fade))
			_bead(spot+Vector3.UP*.072,.12*sin(PI*u)*fade,acid)
	for mark in snapshot.spores:
		var ink:=Color("#d78296").srgb_to_linear()
		if now<mark.release:continue
		if now<mark.end:
			_flight(mark.from,mark.at,(now-mark.release)/(mark.end-mark.release),18,ink,.23)
		elif now<mark.end+.52:
			_splash(mark.at,(now-mark.end)/.52,ink,mark.radius if mark.hit else mark.radius*.55,true)
	_drops.visible_instance_count=_n
	_mist.visible_instance_count=_m
