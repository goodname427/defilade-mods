extends Node
# In an isolated Defilade EA copy, load this as mods/zz_garrison_test/main.gd.
# Run --headless -- --noprefetch --nobootmatch with DEFI_SCENE=garrison and a fresh APPDATA.

func _ready() -> void:
	if OS.get_environment("DEFI_SCENE") == "garrison":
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
	var defense = sim.defense
	var tower = game.call("build_tower", Vector3(-1, 0, -153), 0)
	if not is_instance_valid(tower):
		_fail("tower placement")
		return
	tower.finish_now()
	var man = sim.people[0].body
	var pos: Vector3 = tower.centre + Vector3.UP * tower.upper_y
	man.global_position = pos
	man.brain.hold_building(tower, pos)
	defense.update(sim)
	var id: int = tower.get_instance_id()
	if not defense.occupied.has(id) or defense.occupied[id].parts != [tower.rect]:
		_fail("tower footprint")
		return
	var at := Vector3(-9.29, 0, -114.35)
	sim._spawn_zombie(at, 1, Vector3.INF, false, 0)
	var z: Dictionary = sim._zombies.back()
	sim._update_zombies()
	for i in 10000: defense.structure_target(sim, z, at, 19.0)
	var goal: Vector3 = defense.structure_target(sim, z, tower.centre + Vector3.BACK * 10, 19.0)
	if not goal.is_finite() or goal == Vector3.ZERO:
		_fail("approach")
		return
	var houses := 0
	for h in game.arena.buildings:
		if h.fallen: continue
		var rect: Rect2 = h.rect if h.wings.is_empty() else h.wings[0]
		var mid := rect.get_center()
		var inside := Vector3(mid.x, 0, mid.y)
		if not h.contains(inside): continue
		defense._register_garrison(sim, h, inside)
		var site: Dictionary = defense.occupied.get(h.get_instance_id(), {})
		if site.is_empty() or site.tower or (not h.wings.is_empty() and site.parts != h.wings):
			_fail("house footprint")
			return
		defense.structure_target(sim, z, inside + Vector3.RIGHT * 12, 19.0)
		houses += 1
	if houses == 0:
		_fail("no houses checked")
		return
	defense.update(sim)
	var contact: Vector3 = tower.centre + Vector3.BACK * 3.4
	z.body.global_position = contact
	z.bite = 0
	defense.structure_target(sim, z, contact, 19.0)
	if not defense.house_wear.has(id):
		_fail("first contact")
		return
	var stages := {}
	for i in 18:
		get_tree().paused = false
		defense._hit_tower(sim, tower, 10.0)
		stages[tower.stage] = true
		if tower.fallen: break
		await get_tree().create_timer(.56, true, false, true).timeout
	if not tower.fallen or not stages.has(1) or not stages.has(2) or defense.house_wear.has(id):
		_fail("native damage stages or collapse")
		return
	defense.structure_target(sim, z, at, 19.0)
	defense.update(sim)
	if defense.occupied.has(id):
		_fail("stale tower")
		return
	print("SCENE PASS 10000 target scans, ", houses, " houses, tower stages and collapse")
	get_tree().quit()


func _fail(reason: String) -> void:
	print("SCENE FAIL ", reason)
	get_tree().quit(2)
