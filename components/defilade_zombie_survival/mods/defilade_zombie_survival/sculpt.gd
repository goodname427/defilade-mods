extends RefCounted

# Bake all details of a rigid part into one cached vertex-coloured surface.
static var cache := {}
static var paint: ShaderMaterial
var st := SurfaceTool.new()
var key: String
var node: MeshInstance3D


func begin(parent: Node3D, id: String) -> bool:
	key = id
	node = MeshInstance3D.new()
	parent.add_child(node)
	if cache.has(key):
		node.mesh = cache[key]
		return false
	if paint == null:
		var shader:=Shader.new()
		shader.code="""
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 local_pos;
void vertex() {
	local_pos=VERTEX;
}
void fragment() {
	vec2 p=local_pos.xy+local_pos.z*vec2(.72,-.58);
	float coarse=texture(grain,p*3.8).r;
	float pores=texture(grain,p*21.0).r;
	float scar=smoothstep(.43,.73,coarse*.68+pores*.42);
	ALBEDO=COLOR.rgb*(.39+.63*pores+.78*scar)*mix(vec3(.65,.42,.36),vec3(1.0),scar);
	ROUGHNESS=mix(.52,.94,scar);
}
"""
		paint=ShaderMaterial.new()
		paint.shader=shader
		paint.set_shader_parameter("grain",preload("infected_rig.gd").grain())
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(paint)
	return true


func finish() -> void:
	st.index()
	cache[key] = st.commit()
	node.mesh = cache[key]


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, colour: Color) -> void:
	var n := (b-a).cross(c-a).normalized()
	var ink := colour.srgb_to_linear()
	st.set_normal(n)
	st.set_color(ink)
	for v: Vector3 in [a,c,b,a,d,c]:
		st.add_vertex(v)


func box(at: Vector3, size: Vector3, col: Color, rot := Vector3.ZERO) -> void:
	var axes := Basis.from_euler(rot).scaled_local(size * 0.5)
	var dirs := [axes.x, axes.y, axes.z]
	for i in 3:
		var u: Vector3 = dirs[(i+1)%3]
		var v: Vector3 = dirs[(i+2)%3]
		var w: Vector3 = dirs[i]
		quad(at+w-u-v, at+w+u-v, at+w+u+v, at+w-u+v, col)
		quad(at-w-u-v, at-w-u+v, at-w+u+v, at-w+u-v, col)


func rod(a: Vector3, b: Vector3, thickness: float, colour: Color) -> void:
	var axis := b-a
	box((a+b)*0.5, Vector3(thickness,axis.length(),thickness), colour, Quaternion(Vector3.UP,axis.normalized()).get_euler())


# Rings use local height, half width, half depth, fore/aft shift and optional side shift.
func form(at: Vector3, rows: Array, colour: Color, sides := 10, wear := 0.0, rot := Vector3.ZERO) -> void:
	var prev := PackedVector3Array()
	var axes := Basis.from_euler(rot)
	for j in rows.size():
		var row: Array = rows[j]
		var pts := PackedVector3Array()
		for i in sides:
			var angle := TAU * i / sides
			var crease := 1.0 + wear * sin(angle*3.0+j*1.7)
			var y: float = row[0] + (wear * 0.14 * sin(angle*5.0) if j==0 else 0.0)
			pts.append(at + axes * Vector3(cos(angle)*row[1]*crease + (row[4] if row.size()>4 else 0.0), y, sin(angle)*row[2]*crease+row[3]))
		if j > 0:
			for i in sides:
				var k := (i+1)%sides
				var tone := clampf(0.09 + 0.045*sin(i*5.3+j*3.0) - 0.08*j/rows.size(),0,0.18)
				quad(prev[i],pts[i],pts[k],prev[k],colour.darkened(tone))
		if j==0 or j==rows.size()-1:
			var center := (pts[0]+pts[sides/2])*0.5
			for i in sides:
				var k := (i+1)%sides
				if j==0: quad(center,pts[i],pts[k],center,colour)
				else: quad(center,pts[k],pts[i],center,colour)
		prev = pts


func oval(at: Vector3, radii: Vector3, colour: Color, rot := Vector3.ZERO, sides := 8) -> void:
	var rows := []
	for i in 6:
		var theta := -1.48 + 2.96*i/5.0
		rows.append([sin(theta)*radii.y,cos(theta)*radii.x,cos(theta)*radii.z,0.0])
	form(at,rows,colour,sides,0,rot)
