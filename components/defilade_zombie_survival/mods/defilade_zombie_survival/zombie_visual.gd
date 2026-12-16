extends Node3D

enum Action { NONE, BITE, WINDOW, RISE, CRY, CALL, POUND, CLIMB, POUNCE, SPIT, ROAR, PIN, CRAWL, CHARGE, SPORE, STUMBLE, TRAMPLE, BRACE }

const T := preload("strains.gd")
const CUES := ["breath","rush","call","scrape","rasp","climb","breaker","plate","pounce","spit","hatch","giant","king","scurry","spore"]
const CLIMB_KEYS := [[0,0,0,0,0],[.25,-.44,2.42,2.1,.23],[.7,-.68,1.15,1.95,.1],[1.13,-.74,.11,.52,.27],[1.49,0,0,0,0]]
const POUNCE_KEYS := [[0,0,0,0,0],[.19,-.86,-.72,-.71,.39],[.48,-1.0,1.84,1.7,.13],[.83,-.85,1.67,1.16,.35],[1.1,0,0,0,0]]
const SPIT_KEYS := [[0,0,0,0,0],[.56,.59,-.33,-.35,.12],[.87,-.76,.82,.62,.15],[1.33,-.2,.64,.34,.03],[1.6,0,0,0,0]]
const ROAR_KEYS := [[0,0,0,0,0],[.46,-.66,.56,.39,.34],[.91,.52,2.2,2.1,0],[1.25,.31,1.4,1.72,.04],[1.55,0,0,0,0]]
const PIN_KEYS := [[0,-.54,1,1,.32],[.35,-.92,1.12,1.38,.45],[1.2,-.6,.94,1.3,.38],[2.23,-.95,1.37,1.48,.44],[2.6,0,0,0,0]]
const Builder := preload("sculpt.gd")
const LEATHER := Color("#40372e")
const DARK := Color("#2b2421")
const METAL := Color("#968976")
const IVORY := Color("#dccfa5")
const BRUISE := Color("#712d27")
var _hp := 0.0
var _hit := 0.0
var _jaw: Node3D
# Time, torso pitch, leading arm reach, trailing arm reach, and drop.
const BITE_KEYS := [
	[0.0, 0.0, 0.0, 0.0, 0.0], [0.15, 0.22, -0.3, -0.18, 0.06],
	[0.32, -0.78, 1.32, 1.03, 0.14], [0.48, -0.47, 0.94, 0.72, 0.10],
	[0.68, 0.0, 0.0, 0.0, 0.0],
]
const WINDOW_KEYS := [
	[0.0, 0.0, 0.0, 0.0, 0.0], [0.24, 0.28, 2.35, 1.35, 0.0],
	[0.41, -0.54, 1.10, 0.72, 0.11], [0.54, -0.29, 1.18, 0.69, 0.07],
	[0.75, 0.0, 0.0, 0.0, 0.0],
]
const RISE_KEYS := [
	[0.0, 1.19, -0.15, 0.20, 0.70], [0.30, 0.66, 0.65, 0.45, 0.56],
	[0.58, -0.54, 0.92, 0.76, 0.32], [0.86, -0.30, 0.45, 0.2, 0.06],
	[1.10, 0.0, 0.0, 0.0, 0.0],
]
static var sfx_bus:StringName=&"Master"
static var _audio: Dictionary = {}

var _body: Node3D
var _hips: Node3D
var _chest: Node3D
var _head: Node3D
var _arms: Array[Node3D] = []
var _forearms: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _shins: Array[Node3D] = []
const Uniform := preload("infected_rig.gd")
var _uniform: RefCounted
var _face_detail: Node3D
var _torso_detail: Node3D
var _speed:=0.0
var _gesture:=Vector4.ZERO
var _leg_weight:=0.0
var _floor_weight:=0.0
var _breathing:=0.0
var _elapsed:=0.0
var _travel:=0.0
var _travel_time:=0.0
var _previous: Vector3
var _phase := 0.0
var _action: int = Action.NONE
var _serial := -1
var _time := 0.0
var _fallen := 0.0
var _voice: AudioStreamPlayer3D
var _breath := 0.0
var _ragged := 0.0
var _wail := 0
var _cadence:=RandomNumberGenerator.new()
var _last_throat:=-1
var _accent:AudioStreamPlayer3D
var _next_foot:=0.0
static var _cooldowns: Dictionary={}
const SPORE_KEYS := [[0,0,0,0,0],[.38,-.46,.65,.72,.29],[1.2,.54,1.84,1.71,.11],[1.49,.86,2.24,2.38,0],[1.65,.37,1.63,1.54,.10],[2.06,0,0,0,0]]
const CHARGE_KEYS := [[0,0,0,0,0],[.28,.32,.53,.91,.025],[.61,-.52,-.48,.76,.27],[.91,-.76,-.68,.7,.16]]
const SMASH_KEYS := [[0,0,0,0,0],[.19,.24,1.36,2.7,.15],[.34,.38,1.26,2.82,.04],[.49,-.93,.84,1.05,.33],[.68,-.64,.73,.75,.19],[.89,0,0,0,0]]
var _impact_played := false
var _variant := 0
var _role := 0
const CRY_KEYS := [
	[0.0,0.0,0.0,0.0,0.0],[.45,-.72,.66,.84,.18],
	[1.10,.15,.40,.37,.03],[1.35,.47,.23,.26,0.0]]
const CALL_KEYS := [
	[0.0,.47,.23,.26,0.0],[.24,.69,.03,.04,0.0],
	[.62,.52,-.18,.03,.03],[1.0,0.0,0.0,0.0,0.0]]


func attach(body: Node3D, variant: int) -> void:
	name = "ZombieVisual"
	# A disabled soldier brain must not freeze the visual in mid-stride.
	process_mode = Node.PROCESS_MODE_PAUSABLE
	body.add_child(self)
	_build(body, variant)


func _build(body: Node3D, variant: int) -> void:
	_body=body
	_variant=variant
	_role=int(variant/20.0)
	_hp=float(body.get("hp"))
	_previous=body.global_position
	_phase=float(variant)*1.91
	_cadence.randomize()
	_breath=_cadence.randf_range(.3,5.3)
	var k:=variant%5
	var build:float=[1.0,1.12,.92,.97,1.06][k]
	var height:=.95+.028*(variant%5)
	scale=Vector3(build,height,build)
	var coat:Color=[Color("#854336"),Color("#d08a38"),Color("#4d6472"),Color("#617568"),Color("#978877")][k]
	var skin:Color=Color("#b2aa8d").lerp(Color("#738375"),float(variant%4)*.18)
	var trouser:Color=[Color("#44494e"),Color("#3d4240"),Color("#594c42"),Color("#39434d"),Color("#514c49")][k]
	if _role==1:
		coat=Color("#b04e24")
		scale.x*=.86
	elif _role==2:
		coat=Color("#dbd4ba")
		scale.y*=1.10
	elif _role==3:coat=coat.darkened(.33)
	elif _role==4:
		coat=Color("#596448")
		skin=skin.lerp(Color("#c9947c"),.55)
	if _role>=T.CLIMBER:
		var proportions:Vector2=[Vector2(.81,1.13),Vector2(1.35,1.17),Vector2(1.21,1.1),Vector2(1.1,.96),Vector2(.91,1.08),Vector2(1.21,1),Vector2(2.1,1.82),Vector2(1.7,1.72),Vector2(.6,.55),Vector2(1.09,1.24)][_role-5]
		scale*=Vector3(proportions.x,proportions.y,proportions.x)
		coat=Color(["#738891","#d2a74d","#333f47","#833746","#849441","#896452","#593e39","#6f2424","#ada47f","#484456"][_role-5])
	var b:=Builder.new()
	var key:="walker%d_"%variant
	_hips=_joint(self,Vector3(0,.937,.037))
	_chest=_joint(_hips,Vector3(0,.082,-.019))
	_head=_joint(_chest,Vector3(0,.526,-.056))
	_face_detail=_head
	_torso_detail=_chest
	for side:float in [-1.0,1.0]:
		var arm:=_joint(_chest,Vector3(side*.209,.426,.052))
		var fore:=_joint(arm,Vector3(0,-.258,0))
		var leg:=_joint(_hips,Vector3(side*.102,-.063,-.064))
		var shin:=_joint(leg,Vector3(0,-.335,0))
		_arms.append(arm)
		_forearms.append(fore)
		_legs.append(leg)
		_shins.append(shin)
		if _role==T.CLIMBER: arm.scale.y=1.24
		if _role==T.BREAKER and side>0:arm.scale=Vector3(1.36,1.23,1.36)
	var rig:=Uniform.new()
	var source:=body.get("_model") as Node3D
	var appearance:=Uniform.appearance(self,source,variant)
	if rig.bind(self,appearance,coat,k) or (source!=appearance and rig.bind(self,source,coat,k)):
		_uniform=rig
		key="infected%d_"%variant
		scale*=1.09
		_face_detail=_joint(self,Vector3(0,1.58,0))
		_torso_detail=_joint(self,Vector3(0,1.02,0))
	else:
		_fallback(b,k,coat,skin,trouser,key)
	if (not _uniform or _role not in [T.WALKER,T.RUNNER,T.CRAWLER,T.TURNED,T.LARVA]) and b.begin(_torso_detail,key+"coat"):
		if not _uniform:
			b.form(Vector3.ZERO,[[.393,.123,.103,.026],[.47,.103,.092,.012],[.539,.075,.08,-.053],[.593,.061,.064,-.07]],skin.darkened(.28),12,.05)
		_mutation(b,skin,coat)
		if _role in [T.SPITTER,T.BROOD,T.CALLER,T.KING,T.GIANT]:
			for j in 6:
				var anchor:=Vector3(.027*sin(j*2.8),.15+.056*j,.186)
				b.oval(anchor,Vector3(.055,.044,.044),IVORY.darkened(.28))
				b.rod(anchor,anchor+Vector3(.026,.041,.09),.031,IVORY.darkened(.15))
		if _role==T.CALLER:
			for side:float in [-1,1]:
				b.oval(Vector3(.11*side,.458,-.122),Vector3(.098,.115,.103),BRUISE)
				for i in 4:
					b.rod(Vector3(.07*side,.48-.027*i,-.214),Vector3(.18*side,.5-.03*i,-.181),.015,IVORY.darkened(.22))
		if _role in [T.BROOD,T.SPITTER]:
			for j in 4:
				var v:=Vector3(.17*sin(j*3.3),.13+j*.081,.364)
				b.oval(v,Vector3(.16,.138,.129),Color("#b25a35") if _role==T.BROOD else Color("#88a540"))
				for k2 in 3:
					var a:=v+Vector3(.08*cos(k2*2.1),.067*sin(k2*2.1),.1)
					b.oval(a,Vector3(.046,.048,.05),Color("#ebbc6c") if _role==T.BROOD else Color("#cbd965"))
		if _role in [T.GIANT,T.KING]:
			for side:float in [-1,1]:
				for j in 4:
					var root:=Vector3(.16*side,.342-j*.052,-.161)
					b.rod(root,root+Vector3(-.127*side,-.044,-.056),.027,IVORY.darkened(.20))
			b.form(Vector3(0,.1,-.013),[[0,.19,.184,0],[.18,.23,.194,0],[.29,.2,.16,0]],Color("#673129"),11,.08)
		if _role==2:
			b.form(Vector3(0,.5,-.065),[[-.065,.098,.109,-.02],[.008,.091,.107,-.044],[.076,.081,.071,-.025]],BRUISE,12)
		b.finish()
	if b.begin(_face_detail,key+"face"):
		if _uniform:_infection(b,k,skin)
		else:_face(b,k if _role in [0,1,3,4] else 4,skin,coat)
		if not _uniform and _role in [T.RUNNER,T.CLIMBER,T.KING,T.GIANT,T.BROOD,T.CALLER]:
			for side:float in [-1,1]:
				var root:=Vector3(side*.079,.10,-.102)
				b.rod(root,root+Vector3(side*.009,-.092,-.081),.026,BRUISE.darkened(.17))
				for i in 3:
					var tooth:=root+Vector3(.005*side,-i*.026,-i*.021)
					b.rod(tooth,tooth+Vector3(-side*.029,-.019,-.021),.012,IVORY)
		if not _uniform and _role==T.ARMOR:
			b.form(Vector3.ZERO,[[.09,.144,.163,0],[.19,.142,.151,0],[.26,.091,.09,0]],Color("#35454b"))
			b.box(Vector3(0,.11,-.146),Vector3(.235,.084,.026),Color("#925943"))
		if not _uniform and _role==T.HUNTER:
			b.form(Vector3.ZERO,[[-.04,.162,.118,.054],[.1,.155,.133,.052],[.24,.136,.144,0],[.29,.07,.105,.02]],coat.darkened(.18))
		if _role==T.KING:
			for i in 7:
				var dir:=Vector3.FORWARD.rotated(Vector3.UP,TAU*i/7)
				var root:=dir*.112+Vector3.UP*.155
				b.rod(root,root+dir*.105+Vector3.UP*(.14+.06*(i%2)),.042,IVORY)
				b.oval(root,Vector3(.058,.08,.05),BRUISE)
		if _role==T.SPITTER:
			b.oval(Vector3(0,.014,-.112),Vector3(.12,.083,.064),Color("#b7d64d"))
		b.finish()
	_jaw=_joint(_face_detail,Vector3(0,.064,-.031))
	if _uniform:
		_jaw.position=Vector3(0,.004,-.088)
		if b.begin(_jaw,"mandible"):
			_mandible(b)
			b.finish()
	elif b.begin(_jaw,"jaw%d"%(variant%4)):
		b.form(Vector3.ZERO,[[-.068,.043,.029,-.043],[-.05,.067,.047,-.045],[-.019,.076,.065,-.033]],skin.darkened(.26))
		b.oval(Vector3(0,-.017,-.055),Vector3(.055,.019,.043),BRUISE)
		for i in 5:
			b.box(Vector3(-.032+.016*i,-.003,-.092+.004*absf(i-2)),Vector3(.012,.015,.013),IVORY)
		b.finish()
	_hide_meshes(body.get("_model") as Node3D)
	var proxy:=body.get("_body") as MeshInstance3D
	if is_instance_valid(proxy):proxy.layers=0
	_voice=AudioStreamPlayer3D.new()
	_voice.max_distance=110.0
	_voice.unit_size=23.0
	_voice.max_db=-7.0
	_voice.bus=sfx_bus
	_voice.position.y=1.4
	add_child(_voice)
	_accent=AudioStreamPlayer3D.new()
	_accent.unit_size=16.0
	_accent.max_db=-10.0
	_accent.bus=sfx_bus
	_accent.max_distance=80.0
	add_child(_accent)


func _fallback(b:RefCounted,k:int,coat:Color,skin:Color,trouser:Color,key:String)->void:
	if b.begin(_hips,"hips%d"%k):
		b.form(Vector3.ZERO,[[-.13,.16,.12,0],[-.05,.21,.14,0],[.09,.19,.135,0],[.15,.16,.11,0]],trouser,10,.035)
		b.form(Vector3.ZERO,[[.056,.204,.145,0],[.11,.198,.14,0]],LEATHER,10)
		b.box(Vector3(0,.08,-.146),Vector3(.075,.045,.015),METAL)
		b.finish()
	if b.begin(_chest,key+"civilian"):
		_coat(b,k,coat,skin)
		b.finish()
	for limb in 2:
		var side:=float(2*limb-1)
		var arm:=_arms[limb]
		var fore:=_forearms[limb]
		fore.position=Vector3(.031*side,-.293,0)
		var leg:=_legs[limb]
		var shin:=_shins[limb]
		var short_sleeve:bool=k==3 or side==(-1 if _variant%2==1 else 1)
		if b.begin(arm,key+"arm"+str(side)):
			b.form(Vector3.ZERO,[[-.31,.058,.06,0,.03*side],[-.206,.069,.071,0,.027*side],[-.10,.08,.083,0,.021*side],[.008,.096,.103,0],[.072,.062,.074,0],[.087,.032,.034,0]],skin if short_sleeve else coat.darkened(.12),9,.055)
			var hem:float=-.162 if short_sleeve else -.252
			b.form(Vector3.ZERO,[[hem,.087,.089,0,.027*side],[hem+.04,.093,.102,0,.024*side],[0,.103,.116,0],[.066,.074,.087,0],[.092,.038,.046,0]],coat,10,.10)
			if k==1 or k==3:
				b.form(Vector3(0,0,0),[[-.127,.099,.107,0,.02*side],[-.088,.10,.108,0,.02*side]],IVORY)
			if short_sleeve:
				b.oval(Vector3(.092*side,-.221,0),Vector3(.011,.046,.033),BRUISE)
			b.finish()
		if b.begin(fore,key+"hand"+str(side)):
			if _role in [T.GIANT,T.BREAKER,T.ARMOR]:
				var ink:=Color("#48525b") if _role==T.ARMOR else Color("#784839")
				b.form(Vector3.ZERO,[[-.36,.107,.13,0],[-.24,.129,.135,0],[-.08,.112,.105,0],[0,.08,.082,0]],ink,9,.09)
				b.form(Vector3.ZERO,[[-.17,.135,.145,0],[-.128,.133,.132,0]],METAL.darkened(.27))
			if _role in [T.CLIMBER,T.HUNTER,T.KING]:
				for j in 3:
					var a:=Vector3(side*.015,-.31,.017-j*.033)
					b.rod(a,a+Vector3(side*.035,-.21,-.049),.024,IVORY)
			b.form(Vector3.ZERO,[[-.255,.041,.04,-.018],[-.182,.049,.047,-.014],[-.084,.067,.063,0],[-.014,.061,.066,0],[.032,.043,.052,0]],skin if short_sleeve else coat.darkened(.16),9,.045)
			if not short_sleeve:
				b.form(Vector3.ZERO,[[-.22,.061,.06,-.016],[-.16,.069,.067,-.012]],coat.lightened(.09))
			b.oval(Vector3(0,-.286,-.022),Vector3(.037,.071,.056),skin)
			for i in 4:
				var start:=Vector3(0,-.324,.016-.022*i)
				var knuckle:=start+Vector3(-.012*side,-.051+.008*absf(i-1),-.004*i)
				b.rod(start,knuckle,.017,skin)
				b.rod(knuckle,knuckle+Vector3(-.026*side,-.016,-.006),.014,skin.darkened(.20))
			b.rod(Vector3(0,-.27,-.055),Vector3(-.04*side,-.31,-.102),.025,skin)
			b.finish()
		if b.begin(leg,"leg%d"%k+str(side)):
			b.form(Vector3.ZERO,[[-.37,.081,.09,0],[-.33,.087,.108,-.009],[-.302,.094,.101,0],[-.17,.107,.119,0],[-.035,.111,.13,0],[.05,.092,.105,0]],trouser,10,.045)
			b.box(Vector3(side*.094,-.19,0),Vector3(.049,.14,.14),trouser.lightened(.07))
			b.box(Vector3(side*.11,-.14,0),Vector3(.034,.046,.151),trouser.darkened(.18))
			if side<0:
				b.oval(Vector3(0,-.31,-.104),Vector3(.059,.043,.012),DARK)
				b.rod(Vector3(-.06,-.322,-.11),Vector3(.052,-.302,-.11),.012,IVORY.darkened(.32))
			b.finish()
		if b.begin(shin,"shin%d"%k):
			b.form(Vector3.ZERO,[[-.328,.076,.078,0],[-.286,.095,.09,0],[-.233,.078,.084,.007],[-.137,.093,.103,.021],[-.027,.085,.087,0],[.024,.075,.077,0]],trouser,9,.07)
			b.form(Vector3.ZERO,[[-.41,.077,.08,0],[-.29,.081,.088,0]],LEATHER)
			b.finish()
		if b.begin(_joint(shin,Vector3(0,-.439,0)),"boot%d"%k):
			b.form(Vector3(0,.334,0),[[-.419,.088,.161,-.064],[-.376,.091,.164,-.06],[-.335,.08,.134,-.04],[-.29,.074,.083,0],[-.247,.077,.081,0]],LEATHER,10)
			b.form(Vector3(0,.334,0),[[-.434,.092,.172,-.064],[-.407,.092,.17,-.064]],DARK)
			for i in 3:
				b.box(Vector3(0,.052-.021*i,-.083-.019*i),Vector3(.102,.012,.021),METAL.darkened(.30))
			b.finish()


func _mutation(b:RefCounted,skin:Color,coat:Color) -> void:
	for sign_x: float in [-1.0,1.0]:
		var shoulder:=Vector3(.22*sign_x,.408,.023)
		match _role:
			T.SKY:
				var violet:=Color("#794068")
				var pearl:=Color("#e1b2ca")
				for i in 3:
					var base:=Vector3(sign_x*(.105+.065*i),.34,.15)
					var axis:=Vector3(.36,0,-sign_x*(.17+i*.27))
					var h:=.61-i*.081
					b.form(base,[[-.18,.067,.084,0],[.07,.114,.11,0],[h-.2,.09,.077,0],[h-.07,.072,.081,0],[h,.098,.093,0]],violet,9,.065,axis)
					var tip:=base+Basis.from_euler(axis)*Vector3.UP*h
					b.oval(tip,Vector3(.076,.051,.075),pearl,axis)
					b.rod(shoulder,tip-Vector3.UP*.08,.021,IVORY.darkened(.14))
				b.oval(Vector3(.09*sign_x,.42,-.161),Vector3(.114,.14,.095),violet)
			T.CLIMBER,T.HUNTER:
				for j in 3:
					var a:=Vector3(.1*sign_x,.25+j*.073,.12)
					b.rod(a,a+Vector3(sign_x*.07,.105,.145),.036,IVORY.darkened(.29))
			T.ARMOR:
				var plate:=Color("#39484c")
				b.box(shoulder,Vector3(.22,.174,.32),plate,Vector3(0,0,-.22*sign_x))
				for j in 3:
					b.box(Vector3(0,.15+j*.10,.19*sign_x),Vector3(.44,.115,.067),plate.lightened(.05*j))
				b.box(Vector3(0,.31,.23*sign_x),Vector3(.39,.05,.019),Color("#c09947"))
			T.BREAKER,T.GIANT,T.KING:
				b.oval(shoulder,Vector3(.163,.172,.197),skin.darkened(.32))
				for j in 4:
					var a:=Vector3((.08+j*.044)*sign_x,.402,.10)
					b.form(a,[[0,.073,.081,0],[.14,.043,.042,.072],[.19+j*.034,.004,.012,.18]],BRUISE if _role==T.KING else IVORY.darkened(.24),6)
				if _role==T.KING and sign_x>0:
					b.form(Vector3(0,.06,.15),[[-.48,.35,.06,.17],[-.18,.285,.048,.105],[.35,.29,.075,.04]],coat,10,.37)
			T.SPITTER,T.BROOD:
				var ink:=Color("#bbd24d") if _role==T.SPITTER else Color("#dd743b")
				var size:=.121 if _role==T.SPITTER else .19
				for j in 3:
					var a:=Vector3(sign_x*(.14-.03*(j%2)),.18+.123*j,.15+size*.47)
					b.oval(a,Vector3(size,size*.95,size),ink.darkened(.16*j))
					b.oval(a+Vector3(.015,.04,size*.8),Vector3(.046,.044,.04),IVORY)
				if _role==T.SPITTER:
					b.oval(Vector3(sign_x*.085,.405,-.135),Vector3(.107,.143,.124),ink.darkened(.19))


func _coat(b:RefCounted,k:int,coat:Color,skin:Color)->void:
	var width:float=[.214,.238,.196,.203,.226][k]
	var dark:=coat.darkened(.32)
	var trim:=coat.lightened(.18)
	b.form(Vector3.ZERO,[[-.062,.195,.152,0],[.027,.204,.159,0],[.105,.182,.136,0],[.183,.189,.142,.002],[.28,width,.155,.012],[.39,width+.025,.166,.008],[.465,.204,.132,.009],[.498,.106,.097,0]],coat,14,.055)
	b.form(Vector3.ZERO,[[.44,.084,.086,-.024],[.53,.072,.07,-.067],[.59,.065,.063,-.096]],skin.darkened(.18))
	b.form(Vector3.ZERO,[[.429,.153,.14,-.016],[.505,.125,.124,-.033],[.54,.116,.117,-.046]],dark,10,.05)
	if k==1:
		for h:float in [.16,.325]:
			b.form(Vector3.ZERO,[[h,width+.015,.166,0],[h+.038,width+.024,.18,0]],IVORY.darkened(.12))
		for side:float in [-1,1]:
			b.rod(Vector3(.12*side,.45,.14),Vector3(.117*side,.17,.162),.041,IVORY.darkened(.14))
	elif k==2:
		b.oval(Vector3(0,.41,.133),Vector3(.19,.123,.117),dark)
		b.oval(Vector3(0,.429,.149),Vector3(.145,.092,.106),coat)
	elif k==4:
		b.form(Vector3.ZERO,[[-.222,.238,.168,.009],[-.076,.206,.166,.004],[.036,.211,.167,0]],coat,14,.16)
		b.rod(Vector3(-.143,.434,.128),Vector3(.116,.061,.162),.054,LEATHER)
		b.box(Vector3(.129,.012,.151),Vector3(.145,.139,.059),LEATHER)
	for side:float in [-1,1]:
		b.rod(Vector3(.127*side,.46,-.112),Vector3(0,.258,-.164),.041,trim)
		b.rod(Vector3(.083*side,.48,-.118),Vector3(.146*side,.368,-.145),.045,dark)
		if k!=1:
			b.box(Vector3(.121*side,.287,-.135),Vector3(.102,.108,.028),dark,Vector3(0,-.32*side,.04))
			b.box(Vector3(.123*side,.319,-.151),Vector3(.104,.042,.022),trim,Vector3(0,-.32*side,.075))
		for i in 3:
			var x:=side*(.03+.066*i)
			b.quad(Vector3(x-.044,.002,-.142),Vector3(x-.02,-.09-.024*((_variant+i)%4),-.164),Vector3(x+.025,-.086,-.153),Vector3(x+.029,.004,-.139),coat.darkened(.04*i))
	b.rod(Vector3(0,.27,-.16),Vector3(0,.0,-.163),.018,dark)
	for i in 4:
		b.box(Vector3(.007,.055+i*.063,-.174),Vector3(.017,.017,.012),METAL)
	for i in 8:
		var x:=.075*sin(4.3*i)
		b.oval(Vector3(-.083+x,.409-i*.017,-.154+x*.16),Vector3(.025+.02*cos(i),.035,.012),BRUISE.darkened(i*.027),Vector3(0,0,.5))
	for i in 5:
		b.rod(Vector3(-.16,.326-i*.026,.134),Vector3(.03,.401-i*.026,.18),.013,BRUISE if i%2==0 else dark)


func _infection(b:RefCounted,k:int,skin:Color)->void:
	# A split mask, asymmetric fungal fans and fine branching seams. All offsets
	# are in head space, so each growth follows turns and recoil.
	var side:=1.0 if _variant%2==0 else -1.0
	var crust:=Color(["#a15a39","#b49059","#965538","#85684b","#a17b62"][k])
	var root:=Color("#462021")
	var exposed:=Color("#884338")
	b.form(Vector3.ZERO,[[-.06,.036,.022,-.087],[-.032,.062,.032,-.098],[.001,.064,.027,-.105],[.026,.036,.018,-.109]],root,11,.12)
	b.oval(Vector3(0,-.016,-.128),Vector3(.042,.03,.012),Color("#211518"))
	for i in 7:
		var x:=(i-3)*.0103
		var h:=.011+.007*sin(i*5.1)
		b.form(Vector3(x,.004,-.139+absf(x)*.26),[[-h,.002,.003,-.003],[.002,.005,.005,0],[.009,.004,.004,.005]],IVORY.darkened(.16+.07*cos(i)),5)
	for sign_x:float in [-1,1]:
		for i in 3:
			var a:=Vector3(sign_x*(.031+i*.008),.02,-.116+i*.005)
			b.form(a,[[-.064,.004,.005,-.006,.006*sign_x],[-.031,.007,.008,-.012,.015*sign_x],[.004,.009,.008,0],[.022,.003,.004,.008]],exposed.darkened(i*.16),6,.12)
	var count:=5+k%3 if _role!=T.TURNED else 3
	for i in count:
		var f:=float(i)/count
		var a:=Vector3(side*(.052+.048*f),-.019+f*.135,-.085+f*.034)
		var radius:=(.032+.014*cos(i*2.45+k))*(1.17 if _role==T.RUNNER else 1.0)
		var tilt:=Vector3(.46*sin(i*3.7)-.66,.42*side,-side*(.55+.34*cos(i)))
		var axis:=Basis.from_euler(tilt)
		b.form(a,[[-.024,.014,.011,.009],[.003,radius,.029,0],[.027,radius*1.14,.021,-.014],[.046,radius*.88,.009,-.029]],crust.darkened(.29+.22*sin(i)),9,.17,tilt)
		b.form(a+axis*Vector3(0,.043,-.027),[[-.004,radius*.94,.011,0],[.001,radius*.91,.01,-.001],[.008,radius*.58,.004,-.006]],crust.lerp(skin,.32),9,.07,tilt)
	for i in 5:
		var start:=Vector3(side*(.053+.008*i),.033+.018*i,-.11+.011*i)
		var end:=start+Vector3(-.029*side,.014,-.014)
		b.rod(start,end,.005,root)
		b.rod(end,end+Vector3(side*-.024,.023,-.003),.003,exposed)


func _mandible(b:RefCounted)->void:
	b.form(Vector3.ZERO,[[-.061,.021,.019,-.006],[-.051,.042,.027,-.019],[-.037,.051,.029,-.023],[-.027,.042,.017,-.036]],BRUISE.darkened(.31),11,.09)
	for i in 6:
		var x:=(i-2.5)*.011
		b.form(Vector3(x,-.031,-.051+absf(x)*.39),[[0,.005,.006,0],[.008,.004,.005,0],[.016+.005*sin(i*3.6),.002,.002,-.003]],IVORY.darkened(.26),5)
	for s:float in [-1,1]:
		b.rod(Vector3(.041*s,-.036,-.028),Vector3(.051*s,.012,.025),.019,BRUISE.darkened(.35))


func _face(b:RefCounted,k:int,skin:Color,coat:Color)->void:
	var shade:=skin.darkened(.27)
	var hair:Color=[Color("#392e29"),Color("#494035"),Color("#302b27"),Color("#756455")][_variant%4]
	b.form(Vector3.ZERO,[[.024,.062,.064,-.028],[.055,.084,.09,-.028],[.101,.107,.105,-.019],[.152,.107,.12,-.006],[.195,.108,.116,.006],[.231,.092,.101,.008],[.252,.054,.073,.013],[.261,.017,.024,.018]],skin,14,.017)
	b.oval(Vector3(0,.046,-.103),Vector3(.063,.044,.027),BRUISE)
	b.oval(Vector3(0,.042,-.121),Vector3(.048,.034,.012),DARK)
	for i in 5:
		b.box(Vector3((i-2)*.015,.063,-.135),Vector3(.012,.014,.01),IVORY)
	b.form(Vector3(0,.091,-.127),[[-.01,.023,.012,0],[.008,.019,.024,0],[.055,.009,.006,.006]],shade,7)
	for side:float in [-1,1]:
		b.oval(Vector3(side*.102,.106,.002),Vector3(.022,.036,.02),shade)
		b.oval(Vector3(.046*side,.13,-.114),Vector3(.04,.027,.016),Color("#453b37"),Vector3(0,-.27*side,.18*side))
		b.oval(Vector3(.044*side,.131,-.13),Vector3(.02,.009,.008),Color("#e3daac") if side<0 or k!=0 else BRUISE)
		b.rod(Vector3(.018*side,.15,-.136),Vector3(.077*side,.163,-.108),.021,shade)
		b.oval(Vector3(.067*side,.088,-.092),Vector3(.034,.019,.021),shade,Vector3(0,-.42*side,.32*side))
	if k==1:
		b.form(Vector3.ZERO,[[.172,.149,.162,-.025],[.192,.15,.167,-.027],[.201,.125,.142,0],[.26,.108,.124,.003],[.286,.076,.079,0]],Color("#cbb45d"),13)
		b.box(Vector3(0,.267,0),Vector3(.044,.046,.168),Color("#b4933d"))
	elif k==2:
		b.oval(Vector3(0,.135,.067),Vector3(.154,.174,.137),coat)
		b.form(Vector3.ZERO,[[.18,.145,.153,-.022],[.235,.132,.138,-.02],[.296,.08,.083,.024]],coat.darkened(.10),11,.05)
		for s:float in [-1,1]:
			b.oval(Vector3(.119*s,.116,-.021),Vector3(.035,.142,.113),coat)
	elif k!=4:
		b.oval(Vector3(0,.223,.024),Vector3(.119,.063,.126),hair)
		for i in 12:
			var angle:=i*TAU/12
			var extent:=.07+.033*sin(i*3.8)+(.059 if k==0 else 0.0)
			if sin(angle)<-.43:extent=.033
			b.oval(Vector3(cos(angle)*.092,.237-extent*.78,sin(angle)*.114+.015),Vector3(.032,extent,.034),hair.lightened((i%3)*.032),Vector3(.22*sin(i),0,.17*cos(i)))
	for i in 4:
		b.oval(Vector3(.061+i*.009,.112+.036*i,-.095+.02*i),Vector3(.021,.03,.018),BRUISE)


func play(action: int, serial: int) -> void:
	if _body.get("dead") or _body.get("downed") or _serial == serial or action == Action.NONE:
		return
	_serial = serial
	_action = action
	_time = 0.0
	_impact_played = false
	if action in [Action.SPORE,Action.CHARGE,Action.CLIMB,Action.POUNCE,Action.SPIT,Action.ROAR,Action.CRAWL]:
		_sound(CUES[_role],-8.0)
	if action==Action.CALL and _role!=T.KING:_sound("call",-4.0)
	if action==Action.CRY:_sound("scream",-9.0)
	if action==Action.BITE:_sound("lunge" if serial%2==0 else "snarl",-12.0)
	if action == Action.RISE:
		_sound("rise", -14.0)


# Share a small burst budget even when a whole wave falls together.
static var _dust_frame:=-1
static var _dust_count:=0


func _impact_dust(heavy:bool)->void:
	if not is_visible_in_tree():return
	var frame:=Engine.get_process_frames()
	if frame!=_dust_frame:
		_dust_count=0
		_dust_frame=frame
	if _dust_count>=3:return
	var camera:=get_viewport().get_camera_3d()
	if not camera or not camera.is_position_in_frustum(global_position) or camera.global_position.distance_squared_to(global_position)>10000:return
	var world:=get_tree().current_scene
	if not world or not world.has_method("spawn_dust"):return
	_dust_count+=1
	var facing:=-global_basis.z.normalized()
	world.call("spawn_dust",_body.global_position+Vector3.UP*.06,facing,4 if heavy else 2,.46 if heavy else .28,.38,Color(.62,.59,.53,0))


func _process(delta: float) -> void:
	if not is_instance_valid(_body):return
	if _fallen>=1.0 and (_body.get("dead") or _body.get("downed")):
		if not global_basis.y.normalized().is_equal_approx(Vector3.UP):
			global_rotation=Vector3(0,global_rotation.y,0)
		return
	_animate(delta)
	if _uniform and (is_visible_in_tree() or _fallen>0):
		_uniform.update(self,delta)


func _animate(delta: float) -> void:
	if _body.get("dead") or _body.get("downed"):
		_action = Action.NONE
		if _fallen==0.0:
			_voice.stop()
			_sound("hatch" if _role==T.BROOD else ("death2" if _variant%2==0 else "death"),-13.5)
		_previous = _body.global_position
		var previous_fall:=_fallen
		_fallen = move_toward(_fallen,1.0,delta*(1.72+.13*(_variant%3)))
		if previous_fall<.72 and _fallen>=.72:_impact_dust(true)
		global_rotation = Vector3(0,global_rotation.y,0)
		_gesture=Vector4.ZERO
		_speed=0.0
		var turn:=1.0 if _variant%2==0 else -1.0
		var low:=_role in [T.CRAWLER,T.LARVA]
		var fold:=sin(_fallen*PI)
		var drop:=smoothstep(.04,.8,_fallen)
		var settle:=sin(PI*clampf((_fallen-.76)/.24,0,1))
		_hips.position=Vector3(.07*turn*drop,lerpf(.18 if low else .89,.158,drop)+.025*settle,0)
		_hips.rotation=Vector3(-1.53 if low else 1.55*smoothstep(.1,.82,_fallen),(.12+.16*(_variant%4))*turn*drop,.12*turn*fold)
		_chest.scale=Vector3.ONE
		_chest.rotation=Vector3(-.39*fold+.06*settle,.13*turn,.07*turn)
		_head.rotation=Vector3(-.16+.38*fold,.47*turn,-.18*turn)
		_jaw.rotation.x=.27+fold*.26
		for i in 2:
			var side:=float(i*2-1)
			var bend:=.17+.9*fold if i==_variant%2 else .08+.51*fold
			_arms[i].rotation=Vector3(.09+.48*fold,0,side*(.39+.15*(_variant%4)+.35*fold))
			_forearms[i].rotation.x=.05+.48*fold
			_legs[i].rotation=Vector3(bend,side*.27*drop,side*(.12+.083*(_variant%3)))
			_shins[i].rotation.x=-1.83*bend
		return
	if not is_visible_in_tree():
		_previous = _body.global_position
		_speed=0.0
		return
	if _fallen > 0.0:
		_legs[0].rotation.z = 0.0
		_legs[1].rotation.z = 0.0
		_fallen = move_toward(_fallen, 0.0, delta * 1.5)
	var facing: Vector3 = _body.call("sight_facing")
	if Vector2(facing.x, facing.z).length_squared() > 0.01:
		global_rotation.y = lerp_angle(global_rotation.y, atan2(-facing.x, -facing.z), minf(1.0, delta * 12.0))
	var travel:=_body.global_position-_previous
	travel.y=0
	# Accumulate render samples across physics ticks and remote snapshot gaps.
	var distance:=travel.length()
	if distance<maxf(.85,delta*12.0):_travel+=distance
	_travel_time+=delta
	if _travel_time>=.055:
		var instant:=minf(7.5,_travel/_travel_time)
		_speed=lerpf(_speed,instant,1-exp(-_travel_time*10))
		_travel=0
		_travel_time=0
	var speed:=minf(_speed,6.25)
	_elapsed+=delta
	_breathing=sin(_elapsed*2.6+_variant)
	_floor_weight=0.0
	_leg_weight=0.0
	_previous = _body.global_position
	_phase += (1.46 + .11*(_variant%5) + speed*2.93) * delta
	_time += delta
	var walk := clampf(speed / 1.8, 0.0, 1.0)
	var sway := sin(_phase)
	var stride := sway * walk * .49
	var pose := Vector4.ZERO
	match _action:
		Action.SPORE: pose=_key_pose(SPORE_KEYS)
		Action.CHARGE: pose=_key_pose(CHARGE_KEYS)
		Action.CLIMB: pose=_key_pose(CLIMB_KEYS)
		Action.POUNCE: pose=_key_pose(POUNCE_KEYS)
		Action.SPIT: pose=_key_pose(SPIT_KEYS)
		Action.ROAR: pose=_key_pose(ROAR_KEYS)
		Action.PIN: pose=_key_pose(PIN_KEYS)
		Action.BITE: pose = _key_pose(BITE_KEYS)
		Action.WINDOW, Action.POUND: pose = _key_pose(SMASH_KEYS if _role in [T.GIANT,T.KING,T.BREAKER] else WINDOW_KEYS)
		Action.RISE: pose = _key_pose(RISE_KEYS)
		Action.CRY: pose = _key_pose(CRY_KEYS)
		Action.CALL: pose = _key_pose(CALL_KEYS)
	if _role==T.GIANT and speed>3.6:
		pose.x-=.5
		pose.z+=1.13
		stride*=1.22
	if _role in [1,4] and speed>2.8:
		stride*=1.43
		pose.x-=.32
		pose.y+=.18
		pose.z+=.15
	_gesture=_gesture.lerp(pose,1-exp(-delta*32))
	pose=_gesture
	if _action==Action.RISE:_floor_weight=1.0-smoothstep(.48,1.08,_time)
	if _action==Action.CLIMB:_leg_weight=smoothstep(0,.2,_time)*(1-smoothstep(1.0,1.27,_time))
	if not _impact_played and _action in [Action.BITE, Action.WINDOW, Action.POUND] and _time >= (0.30 if _action == Action.BITE else 0.40):
		_impact_played = true
		if _action==Action.POUND and _role in [T.GIANT,T.BREAKER,T.KING]:
			_sound("smash",-8.0,true)
		else:
			_sound("bite" if _action==Action.BITE else ("thud" if _action==Action.POUND else "glass"),-12.0,true)
	var hp:=float(_body.get("hp"))
	if hp<_hp:
		_hit=.34
		if _role==T.ARMOR:_sound("plate",-12,true)
		elif not _voice.playing:_sound("hurt" if _variant%2==0 else "hurt2",-14)
	_hp=hp
	_hit=maxf(_hit-delta,0)
	_breath-=delta
	if _breath<=0.0:
		_breath=_cadence.randf_range(4.3,9.7)
		if not _voice.playing and pose.is_zero_approx():
			var cue:String=CUES[_role]
			if _role in [T.WALKER,T.TURNED]:cue=["moan","breath","rasp","snarl"][(_variant+_wail)%4]
			if _role==T.CALLER:cue="rasp"
			if _role==T.RUNNER and speed<2.0:cue="snarl"
			# Draw from three additional human performances, independent of model variants.
			if _role in [T.WALKER,T.TURNED,T.RUNNER,T.CRAWLER] and _cadence.randf()<.77:
				var low:=11 if speed>2.85 else 0
				var index:=_cadence.randi_range(low,26 if low else 10)
				if index==_last_throat:index=low if index>low else low+1
				_last_throat=index
				cue="throat%d"%index
			_wail+=1
			_sound(cue,-12.0 if _role>=T.GIANT else -16.0)
	var kick:=sin(_hit*PI/.34)
	_ragged=maxf(0.0,_ragged-delta)
	if _ragged==0.0 and cos(_phase*.33+_variant)>.97:_ragged=.44
	var jerk:=sin(_ragged*PI/.44)
	if speed>1.0 and _role in [T.GIANT,T.KING,T.ARMOR] and _phase>=_next_foot:
		_next_foot=_phase+PI
		_impact_dust(false)
		_sound("thud",-13.0,true)
	var limp:=.39+.13*(_variant%4)
	var lag:=sin(_phase-.73)
	var drift:=sin(_phase*.47+_variant)
	_chest.scale=Vector3.ONE
	var lean:=float((_variant%5)-2)*.069
	var reach:=clampf(maxf(pose.y,pose.z)*.67,0,1)
	var rise:=pose.w if _action==Action.RISE else 0.0
	var step:=maxf(0,cos(_phase))
	_hips.position=Vector3(.038*sway*walk,.88+.028*absf(sway)*walk-.058*step*limp*walk-maxf(pose.w,.71*_fallen),-.17*reach)
	_hips.rotation=Vector3(1.57*_fallen+(pose.x*.65 if _action==Action.RISE else pose.x*.22),-.11*stride,.038*lag*walk)
	_chest.rotation=Vector3(-.22-.115*walk-.09*step*walk+.046*drift+pose.x*.71+.44*kick,.31*stride+.083*drift,lean+.088*lag*walk+.20*kick)
	_head.rotation=Vector3(.11+.13*walk+.101*sin(_phase-.6)+pose.x*.3-.31*kick,.18*drift+.09*lag,-lean*1.65-.09*cos(_phase*.48))
	_jaw.rotation.x=.30+.16*sin(_phase*.67)+.53*reach+.16*kick+(.32 if _voice.playing else 0.0)
	if _action!=Action.RISE or _time>1.1:
		_head.rotation+=Vector3(-.13+jerk*.39,.37*jerk,.21*sin(_phase*.31)+.27*jerk)
		_chest.rotation.x-=.18+jerk*.16
		_chest.rotation.z+=.075*lag+.08*walk*sway
		_hips.position.y-=.06*limp*maxf(0.0,sway)*walk
		if _role==T.SKY and _action==Action.SPORE and _time<2.06:
			var inhale:=smoothstep(.05,1.48,_time)*(1-smoothstep(1.5,1.95,_time))
			_chest.scale=Vector3(1+.21*inhale,1+.1*inhale,1+.29*inhale)
			_head.rotation.x+=.87*inhale
			_jaw.rotation.x+=.55*inhale
		if _role==T.CALLER:_head.position.y=.541+.04*reach
		if _role==T.SPITTER or _role==T.BROOD:
			_chest.scale.z=1.0+.069*drift+(.27 if _action==Action.SPIT and _time<.76 else 0.0)
			_chest.rotation.x-=.16
		if _role in [T.GIANT,T.BREAKER,T.KING]:
			_chest.rotation.y+=.24*stride
			_hips.position.y-=.082*step*walk
			_chest.rotation.x+=.15*kick
		if _role==T.KING and _hp<520:_head.rotation.z+=.33*sway
		if _role==T.HUNTER:_chest.rotation.x-=.23
	if (_action==Action.CALL and _time<.86) or (_action==Action.CRY and _time>.6 and _time<1.4):
		_jaw.rotation.x=.97
		_head.rotation.x+=.35
	for i in 2:
		var side:=float(2*i-1)
		var reach_arm:=pose.y if i==0 else pose.z
		var lead:=i==_variant%2
		var stagger:=1.0 if lead else 1.0-limp
		var swing:float=side*stride*stagger
		_arms[i].rotation=Vector3((.43 if lead else .08)+swing+.07*drift+reach_arm-.37*kick,.065*side*drift,side*(.11+.045*lag+.14*reach+.24*kick))
		_forearms[i].rotation.x=.28+.14*lag+.18*reach_arm+.2*maxf(-swing,0)
		var bend:=maxf(0,-side*cos(_phase))*.65*walk*stagger
		_legs[i].rotation=Vector3(-swing+.36*bend-.5*rise,0,side*.045)
		_shins[i].rotation.x=-bend-.072-.54*rise
		if _role in [T.WALKER,T.TURNED,T.CALLER,T.CLIMBER,T.BROOD] and reach<.3:
			_arms[i].rotation.x+=(.53+.32*walk+.25*lag if lead else .15+.18*sway)
			_forearms[i].rotation.x+=.28*jerk
			_arms[i].rotation.z+=side*.15*walk
		if _role==T.RUNNER and walk>.5:
			_arms[i].rotation.x+=.56+.72*swing
			_forearms[i].rotation.x+=.42
		if _role==T.ARMOR:
			_arms[i].rotation.x+=.67+.24*walk
			_forearms[i].rotation.x+=.43
		if _role in [T.CRAWLER,T.LARVA]:
			_hips.position.y=.185+.027*absf(sway)
			_hips.rotation=Vector3(-1.46,.14*sway,.075*walk)
			_chest.rotation.x=.23+.09*lag+.17*reach
			_head.rotation.x=.92+.11*drift
			_arms[i].rotation=Vector3(2.14+side*.65*sway-.33*reach,0,.31*side)
			_forearms[i].rotation.x=.48-.31*side*sway
			_legs[i].rotation=Vector3(.06-.22*side*stride,0,side*.19)
			_shins[i].rotation.x=-.21-.29*maxf(0,side*sway)
		elif _role==T.HUNTER or _action==Action.CLIMB and _time<1.25:
			_legs[i].rotation.x+=.72+.36*swing
			_shins[i].rotation.x-=1.21
			if i==0:_hips.position.y-=.16
		elif _role in [T.GIANT,T.KING,T.ARMOR]:
			_arms[i].rotation.z+=side*.22
			if i==0:_chest.rotation.z+=.084*sway
		if _action in [Action.SPIT,Action.ROAR] and _time<1.28:_jaw.rotation.x=.92

	if _action==Action.STUMBLE and _time<1.85:
		# Hands break the fall, then one knee comes up before the torso.
		var flat:=smoothstep(.02,.42,_time)*(1-smoothstep(.81,1.82,_time))
		var plant:=smoothstep(.06,.34,_time)*(1-smoothstep(1.03,1.66,_time))
		var knee:=smoothstep(.66,1.13,_time)*(1-smoothstep(1.19,1.78,_time))
		_floor_weight=flat
		_leg_weight=maxf(knee,flat)
		if _time>=.37 and not _impact_played:
			_impact_played=true
			_sound("thud",-14.0,true)
		_hips.position.y=lerpf(_hips.position.y,.17,flat)
		_hips.position.z-=.33*flat
		_hips.rotation.x-=1.45*flat
		_chest.rotation.x=lerpf(_chest.rotation.x,.08,flat)
		_head.rotation.x+=.59*plant
		for i in 2:
			_arms[i].rotation.x=lerpf(_arms[i].rotation.x,2.37-.94*knee,plant)
			_arms[i].rotation.z+=(.38 if i else -.38)*flat
			_forearms[i].rotation.x=lerpf(_forearms[i].rotation.x,.68,plant)
			_legs[i].rotation.x+=knee*(1.82 if i==_variant%2 else .77)
			_shins[i].rotation.x-=knee*1.38
	elif _action==Action.BRACE and _time<1.06:
		var crouch:=smoothstep(0,.27,_time)*(1-smoothstep(.78,1.06,_time))
		_floor_weight=crouch
		_hips.position.y-=.37*crouch
		_chest.rotation.x-=.51*crouch
		for i in 2:
			_legs[i].rotation.x+=1.1*crouch
			_shins[i].rotation.x-=1.64*crouch
			_arms[i].rotation.x=lerpf(_arms[i].rotation.x,2.1,crouch)
	elif _action==Action.TRAMPLE and _time<1.17:
		var vault:=sin(PI*minf(1,_time/.68))
		var foot:=maxf(0,sin(PI*(_time-.48)/.69))
		_leg_weight=maxf(vault,foot)
		_arms[0].rotation.z-=.55*vault
		_arms[1].rotation.z+=.55*vault
		_legs[0].rotation.x+=1.04*vault
		_shins[0].rotation.x-=1.21*vault
		_legs[1].rotation.x+=.93*foot
		_shins[1].rotation.x-=1.09*foot
		if _time>=.53 and not _impact_played:
			_impact_played=true
			_sound("thud",-17.0,true)


func _key_pose(keys: Array) -> Vector4:
	for index in range(1, keys.size()):
		var end: Array = keys[index]
		if _time <= end[0]:
			var start: Array = keys[index - 1]
			var alpha := smoothstep(float(start[0]), float(end[0]), _time)
			return Vector4(start[1], start[2], start[3], start[4]).lerp(Vector4(end[1], end[2], end[3], end[4]), alpha)
	return Vector4.ZERO


func _sound(cue: String, volume: float,impact:=false) -> void:
	# Keep distant crowds from stealing the close-up voice budget.
	var now:=Time.get_ticks_msec()
	var throat:=cue.begins_with("throat")
	var channel:="impact" if impact else ("throat" if throat else cue)
	if now<_cooldowns.get(channel,0):return
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(camera) or camera.global_position.distance_squared_to(global_position) > 125.0 * 125.0:
		return
	_cooldowns[channel]=now+(85 if impact else (240 if throat else 460))
	if not _audio.has(cue):
		var folder := (get_script() as Script).resource_path.get_base_dir()
		var path:=folder.path_join("audio").path_join(cue)
		if throat:_audio[cue]=AudioStreamOggVorbis.load_from_file(path+".ogg")
		else:_audio[cue]=AudioStreamWAV.load_from_file(path+".wav")
	var player:=_accent if impact else _voice
	player.stream=_audio[cue]
	player.volume_db=volume
	player.pitch_scale=_cadence.randf_range(.88,1.12)
	if _role in [T.GIANT,T.KING] and impact:player.pitch_scale*=.68
	if player.stream!=null:player.play()


static func _joint(parent: Node3D, at: Vector3) -> Node3D:
	var joint := Node3D.new()
	joint.position = at
	parent.add_child(joint)
	return joint


static func _hide_meshes(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node is GeometryInstance3D:
		node.layers = 0
	for child in node.get_children():
		_hide_meshes(child)
