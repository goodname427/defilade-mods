extends RefCounted

# Stable wire ids. Turned soldiers and the brood's offspring are secondary forms.
enum { WALKER, RUNNER, CALLER, CRAWLER, TURNED, CLIMBER, BREAKER, ARMOR, HUNTER, SPITTER, BROOD, GIANT, KING, LARVA, SKY }
# label, option stem, hit points, stride, damage against structures, default weight, first wave
const TYPES := [
	["行尸","walker",43,2.8,1.0,70,1],
	["奔跑者","runner",32,3.25,.8,15,2],
	["尖啸者","caller",52,2.6,.8,4,3],
	["爬行者","crawler",26,2.5,.55,9,2],
	["尸变","",43,3.25,1.0,0,0],
	["攀爬者","climber",48,3.15,1.0,8,3],
	["破坏者","breaker",126,2.35,5.0,6,4],
	["重甲者","armor",210,1.95,1.6,5,4],
	["扑击者","hunter",61,3.75,1.0,5,4],
	["喷吐者","spitter",63,2.5,.75,4,5],
	["寄生体","brood",79,2.38,1.0,5,6],
	["巨尸","giant",590,2.1,8.0,1,5],
	["尸王","king",1040,2.35,5.0,1,10],
	["幼体","",14,4.3,.28,0,0],
	["猎空者","sky",108,2.72,.8,4,4]]
const THEMES := ["前哨","疾奔","翻越","合围","冲城","铁潮","孵化","破阵","夜袭","王潮"]
const FEATURE := [[0],[1,3],[5,3],[2,8],[11,6],[7,9],[10],[6,5],[8,2,9],[12]]
const PRESETS := {
	"经典防守":{},
	"尸海围城":{"horde":200,"zombie_cap":264,"walker":100,"runner":35,"prep":105},
	"特感突袭":{"walker":32,"special_early":1,"giant_every":4,"hp_growth":2},
	"极限坚守":{"horde":175,"prep":45,"starting_supply":450,"drop_interval":60,"hp_growth":7,"speed_growth":4,"damage_growth":8,"giant_every":3},
	"无尽尸潮":{"endless":1,"waves":10,"prep":100,"zombie_cap":224}}

static func preset(title: String) -> Dictionary:
	var values: Dictionary = PRESETS[title].duplicate()
	if values.erase("special_early"):
		for id in [2,3,5,6,7,8,9,10]:
			values[TYPES[id][1]+"_first"] = 2 if id in [6,7,9,10] else 1
			values[TYPES[id][1]] = 12
	return values


static func unlocked(o: Dictionary, id: int, wave: int) -> bool:
	var key: String = TYPES[id][1]
	return key != "" and o[key] > 0 and wave >= o[key+"_first"]


static func plan(sim, wave: int) -> Dictionary:
	var o: Dictionary = sim.options
	var cycle := (wave-1) % 10
	var rng := RandomNumberGenerator.new()
	rng.seed = sim.match_seed + wave * 7919
	var giant: bool = unlocked(o,GIANT,wave) and (wave-o.giant_first)%o.giant_every == 0
	var king: bool = unlocked(o,KING,wave) and (wave-o.king_first)%10 == 0
	var theme := cycle
	if king: theme = 9
	elif giant: theme = 4
	elif wave > 1:
		var pool := [3]
		for i in [1,2,5,6,7,8]:
			if FEATURE[i].any(func(id):return unlocked(o,id,wave)): pool.append(i)
		if not pool.has(theme) or rng.randf()<.3:
			theme = pool[rng.randi_range(0,pool.size()-1)]
	if theme==8 and not o.daynight: theme=3
	if theme==3 and wave<3:theme=0
	var weather := 0
	if o.weather and wave>1:
		weather = [0,1,2][(wave+posmod(sim.match_seed,3))%3]
	var blood: bool = o.daynight and o.blood_moon and (king or wave%5==0)
	return {"theme":theme, "giant":giant,"king":king,"weather":weather,"blood":blood}


static func roster(sim, wave: int, plan_data: Dictionary, count: int) -> PackedByteArray:
	var ids := PackedByteArray()
	var o: Dictionary = sim.options
	for id in [KING,GIANT]:
		if not (plan_data.king if id==KING else plan_data.giant): continue
		var amount := mini(count-ids.size(),maxi(1,roundi(count*o[TYPES[id][1]]*.01)))
		for j in mini(amount,2 if id==KING else 6): ids.append(id)
	var table := PackedByteArray()
	var aircraft:bool=sim.vehicles.any(func(entry):return not entry.abandoned and sim._active(entry.body) and entry.body.get("heli")!=null)
	if aircraft and unlocked(o,SKY,wave) and ids.size()<count:ids.append(SKY)
	for id in range(TYPES.size()):
		if id in [KING,GIANT]:continue
		if not unlocked(o,id,wave): continue
		var weight: int = o[TYPES[id][1]]
		if id==SKY and aircraft:weight*=2
		if plan_data.theme!=0 and FEATURE[plan_data.theme].has(id): weight *= 4
		for j in weight: table.append(id)
	if table.is_empty(): return ids
	# Stratified rolls keep each theme readable even at small wave sizes.
	var n := count-ids.size()
	var rng := RandomNumberGenerator.new()
	rng.seed=sim.match_seed+wave*2381
	var start := ids.size()
	for i in n:
		ids.append(table[mini(table.size()-1,floori((i+rng.randf())*table.size()/n))])
		var j := rng.randi_range(start,i+start)
		var tmp := ids[j]
		ids[j]=ids[i+start]
		ids[i+start]=tmp
	return ids
