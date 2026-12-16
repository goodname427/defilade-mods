extends Node
# Isolated packaged EA run, --headless -- --noprefetch --nobootmatch.
# Repeat with DEFI_SCENE=ring0, ring1 and ring2 for the three presets.

func _ready() -> void:
	if OS.get_environment("DEFI_SCENE").begins_with("ring"):
		process_mode = Node.PROCESS_MODE_ALWAYS
		_run.call_deferred()


func _run() -> void:
	var game: Node
	var mod: Node
	for i in 500:
		game = get_tree().current_scene
		mod = get_tree().root.find_child("Mod*_defilade_zombie_survival", false, false)
		if is_instance_valid(game) and is_instance_valid(mod) and is_instance_valid(game.get("tester_menu")):
			break
		await get_tree().create_timer(.15, true, false, true).timeout
	if not mod or not game:
		return _fail("boot")
	game.set("reports_asked", true)
	await get_tree().create_timer(1.0, true, false, true).timeout
	var slot := int(OS.get_environment("DEFI_SCENE").right(1))
	var code: String = mod.map_policy(1).gen_codes[slot]
	if await mod._start_match(1, 1, {"id":0, "size":0, "code":code}):
		return _fail("unavailable map accepted")
	if not await mod._start_match(974204, 1, {"id":11, "size":0, "code":code}):
		return _fail("start")
	for i in 40: await get_tree().process_frame
	if is_instance_valid(mod._help): mod._help.close()
	get_tree().paused = false
	for i in 40: await get_tree().process_frame
	get_tree().paused = true
	var sim = mod._run
	var supply = game.supply
	var arena = game.arena
	print("[probe] map ", code, " ", game.cfg.map_seed, " ", arena.plan.towns)
	if game.cfg.map_seed != [488, 369, 422][slot] or arena.half != 260 or arena.plan.towns.size() != 3:
		return _fail("map")
	if supply.fobs[0].global_position.length() > 0.1 or sim.defense.origin != Vector3.ZERO or not supply.is_live(supply.fobs[0]):
		return _fail("base")
	if not supply._runs.is_empty() or not supply._gate_roads.is_empty() or arena.plan.roads.size() != supply._base_roads:
		return _fail("supply")
	for link in supply.links.values():
		if not link.roads.is_empty():
			return _fail("road")
	var cmd = game.command
	var tools = cmd.get_script().get_script_constant_map().Tool
	var old = cmd.tool
	for key in ["BARRACKS", "FACTORY"]:
		if not tools.has(key): return _fail(key)
		cmd.tool = tools[key]
		var accepted := 0
		for i in 12:
			var at := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 12) * 42.0
			if not supply.off_supply_road(at, 6.0):
				return _fail("road footprint")
			var reason = cmd._area_error(at)
			if reason == "": accepted += 1
			else: print("[probe] blocked ",key, " ",i," ",reason)
		print("[probe] ", key, " free ", accepted)
		if accepted < 10:
			return _fail("central building area")
	cmd.tool = old
	var built = supply.build_facility(Vector3(42, 0, 0), 0, cmd.get_script().get_script_constant_map().TOOL_FACILITY[tools.BARRACKS])
	if not is_instance_valid(built):
		return _fail("construction")
	var defense = sim.defense
	defense._plan(sim, defense.total)
	print("[probe] lanes ", defense.approaches)
	if defense.approaches.size() != 4:
		return _fail("final wave")
	for a in defense.approaches:
		for b in defense.approaches:
			if a != b and a.distance_to(b) < 95:
				return _fail("lane spacing")
	print("PASS survival map ", code)
	get_tree().quit()


func _fail(what: String) -> void:
	print("FAIL survival map ", what)
	get_tree().quit(1)
