extends Node
# In an isolated Defilade EA copy, load this as mods/zz_avoidance_test/main.gd.
# Run --headless -- --noprefetch --nobootmatch with DEFI_SCENE=avoidance and a fresh APPDATA.

func _ready() -> void:
	if OS.get_environment("DEFI_SCENE") == "avoidance":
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
	get_tree().paused=true
	var tree=get_tree()
	for test in [hazards,approach,interrupt,guards]:
		if not await test.call(tree,game,sim):
			push_error("Avoidance failure "+str(test))
			tree.quit(1)
			return
	print("[probe] PASS zombie avoidance: acid, spore, approach, redirect, cancellation and garrison")
	tree.quit()


func hazards(tree,_game,sim):
	var man=sim.people[0].body
	var brain=man.brain
	sim._spawn_vehicle(Vector3(97,0,-126),"APACHE","test")
	var h=sim.vehicles.back().body
	h.order_to(Vector3(125,0,-102))
	tree.paused=false
	var t=sim.clock
	for i in 1100:
		await tree.physics_frame
		tree.paused=false
		if h.heli.state==h.heli.State.HOVER and h.heli.velocity().length()<1.4:break
	tree.paused=true
	print("[trial] ready ",sim.clock-t," ",h.heli.state," ",brain.waypoints," ",brain.state_name()," ",brain.order_at)
	var original=h.heli._hold_at
	t=sim.clock
	var at=man.global_position+Vector3.LEFT*1.15
	var hp=man.hp
	var order=brain.order_at
	var origin=h.global_position
	var danger={"at":at,"from":at-Vector3.RIGHT*15,"source":sim.people[6].body,"start":t,"next":t+1.8,"end":t+6.0,"power":1.0}
	sim.threats.acid.append(danger)
	var event={"at":origin,"from":at,"source":man,"target":h,"start":t,"release":t+1.5,"end":t+2.75,"sent":true,"done":false,"hit":false,"power":1.0}
	sim.threats.spores.append(event)
	var other=sim.people[2].body
	var override=other.global_position+Vector3.LEFT*20
	sim.avoidance.update(sim)
	var hold=other.is_moving()
	var override_ok=false
	var max_walk=0.0
	tree.paused=false
	for i in 395:
		await tree.physics_frame
		if i==17:
			hold=hold or other.is_moving()
			other.brain.take_order(override,null,11.0,true)
		if i==23:override_ok=other.brain.order_at==override and not other.brain.suspended
		max_walk=maxf(max_walk,at.distance_to(man.global_position))
	tree.paused=true
	print("[avoidance] acid travel ",max_walk," hp ",man.hp," helicopter ",event.hit," player order ",override_ok)
	return max_walk>sim.threats.ACID_RADIUS and man.hp>=hp-5.0 and brain.order_at==order and event.done and not event.hit and event.get("dodged",false) and h.heli._hold_at==original and hold and override_ok

func approach(tree,_game,sim):
	sim._spawn_people(Vector3(122,0,-176),1)
	var man=sim.people.back().body
	var brain=man.brain
	var start=man.global_position
	var order=brain.order_at
	var pos=sim._ground(start+Vector3.RIGHT*6.8)
	sim._spawn_zombie(pos,1,start,false,0)
	var seen=false
	var max_back=0.0
	tree.paused=false
	for i in 210:
		await tree.physics_frame
		seen=seen or brain.suspended
		max_back=maxf(max_back,(start-man.global_position).x)
	tree.paused=true
	print("[avoidance] back ",max_back," order kept ",brain.order_at==order)
	return seen and max_back>2.0 and brain.order_at==order

func interrupt(tree,_game,sim):
	sim._spawn_people(Vector3(136,0,-146),1)
	var a=sim.people.back().body
	var at=a.global_position
	var cell=Vector2i(floori(at.x/4),floori(at.z/4))
	sim.threats.grid={cell:[at+Vector3.RIGHT*4.4]}
	sim.avoidance.update(sim)
	var start=a.brain.suspended
	a.brain.take_order(at+Vector3.BACK*12,null,11.0,true)
	sim.avoidance.resume(sim)
	tree.paused=false
	for i in 115:await tree.physics_frame
	tree.paused=true
	print("[avoidance] manual delta ",a.global_position-at)
	return start and not a.brain.suspended and a.brain.order_at==at+Vector3.BACK*12 and a.global_position.z>at.z+1.0

func guards(_tree,game,sim):
	var man=sim.people[0].body
	var h=sim.vehicles.back().body
	var point=h.global_position
	var msg={"at":point,"from":man.global_position,"target":h,"start":sim.clock,"release":sim.clock+1.5,"end":sim.clock+2.75,"sent":true,"done":false,"hit":false,"power":1.0}
	var orig=h.heli._hold_at
	sim.threats.spores.append(msg)
	sim.avoidance.update(sim)
	var began=msg.get("dodged",false)
	sim.threats.spores.clear()
	sim.avoidance.update(sim)
	if not began or h.heli._hold_at!=orig or not sim.avoidance._hover.is_empty():return false
	var tower=game.call("build_tower",Vector3(-1,0,-153),0)
	tower.finish_now()
	var pos=tower.centre+Vector3.UP*tower.upper_y
	var sentry=sim.people[5].body
	sentry.global_position=pos
	sentry.brain.hold_building(tower,pos)
	var other=sim.people[4].body
	other.brain.take_order(other.global_position+Vector3.RIGHT*25,null,11.0,true)
	var dest=other.brain.order_at
	for person in [sentry,other,man]:
		var center=person.global_position
		sim.threats.acid.append({"at":center,"from":center+Vector3.RIGHT*15,"source":man,"start":sim.clock,"next":sim.clock+1.8,"end":sim.clock+6,"power":1.0})
	sim.avoidance.update(sim)
	sim.threats.acid.clear()
	return sentry.brain.order_house==tower and not sentry.brain.suspended and other.brain.order_direct and other.brain.order_at==dest and not other.brain.suspended


func _fail(reason:String)->void:
	push_error(reason)
	get_tree().quit(1)
