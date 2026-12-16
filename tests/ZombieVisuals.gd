extends Node
# In an isolated Defilade EA copy, load this as mods/zz_visuals_test/main.gd.
# Run the graphical client with -- --noprefetch --nobootmatch with DEFI_SCENE=visuals and a fresh APPDATA.

func _ready() -> void:
	if OS.get_environment("DEFI_SCENE") == "visuals":
		process_mode = Node.PROCESS_MODE_ALWAYS
		_run.call_deferred()


func _run() -> void:
	var game: Node
	var mod: Node
	for i in 400:
		game = get_tree().current_scene
		mod = get_tree().root.find_child("Mod*_defilade_zombie_survival", false, false)
		if is_instance_valid(game) and is_instance_valid(mod) and is_instance_valid(game.get("tester_menu")):
			break
		await get_tree().create_timer(.12, true, false, true).timeout
	if not is_instance_valid(mod) or not is_instance_valid(game):
		_fail("menu")
		return
	game.set("reports_asked", true)
	for i in 45: await get_tree().process_frame
	mod.call("set_match_options", {"prep":120, "starting_transports":0, "map_transports":0})
	if not await mod.call("_start_match", 974204, 1, {"id":11, "size":0, "code":mod.map_policy(1).gen_codes[1]}):
		_fail("winter map")
		return
	var sim = mod.get("_run")
	for i in 60: await get_tree().process_frame
	if is_instance_valid(mod.get("_help")): mod.get("_help").call("close")
	get_tree().paused = false
	for i in 26: await get_tree().process_frame
	# Run after the match loads in an isolated client, with the normal soldier assets.
	get_tree().paused=true
	var fx=mod.get("_field").fx
	var sample={"finished":false,"pools":[],"spores":[]}
	for i in 12:
		sample.pools.append({"at":Vector3(i,0,0),"from":Vector3(i,0,10),"start":0.0,"end":9.0})
	for i in 8:
		sample.spores.append({"at":Vector3(i,9,0),"from":Vector3(i,2,10),"start":0.0,"release":.9,"end":1.8,"hit":i%2==0,"radius":4.0})
	fx.sync(sample)
	for t in [.1,1.4,1.96,3.0,8.9]:
		fx.animate(sample,t)
		if fx._puddles.size()!=12 or fx._n>384 or fx._m>120 or (t>1.0 and (fx._n==0 or fx._m==0)):
			_fail("particle counts at "+str(t))
			return
		for i in fx._n:
			if not fx._drops.get_instance_transform(i).is_finite():
				_fail("invalid particle transform")
				return
	sample.finished=true
	fx.sync(sample)
	if not fx._puddles.is_empty() or fx._drops.visible_instance_count!=0 or fx._mist.visible_instance_count!=0:
		_fail("stale effects")
		return
	print("[probe] PASS acid and airborne spore phases, budget and cleanup")
	var group:=[]
	for role in 15:
		sim._spawn_zombie(Vector3(role,0,-101),1,Vector3.INF,false,role)
		var record=sim._zombies.back()
		var visual=record.visual
		if not visual._uniform:
			_fail("missing native rig for role %d"%role)
			return
		group.append(record)
	var player=group[0].body.get("_model").find_child("AnimationPlayer",true,false)
	var clip=player.get_animation("robot/limp_idle")
	var loop=clip.loop_mode
	var motions:={}
	for i in 360:
		for rec in group:
			var visual=rec.visual
			if i%18==0:visual.play(int(i/18.0)%18,i)
			rec.body.global_position.z-=(0.0 if i<40 else (1.8 if i<120 else 4.6))/30.0
			visual._process(1.0/30)
			var rig=visual._uniform
			motions[rig._clip]=true
			if not visual._face_detail.transform.is_finite() or not visual._torso_detail.transform.is_finite():
				_fail("invalid pose")
				return
	for name in ["limp_idle","walking_nogun","limp_walk","running_nogun","prone_idle","prone_crawl"]:
		if not motions.has("robot/"+name):
			_fail("missing motion "+name)
			return
	if clip.loop_mode!=loop:
		_fail("shared clip changed")
		return
	print("[probe] PASS 15 roles, 18 actions, six native clips")
	get_tree().quit()


func _fail(what:String)->void:
	push_error(what)
	get_tree().quit(1)
