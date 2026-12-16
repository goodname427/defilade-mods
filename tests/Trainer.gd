extends Node
# Install as mods/zz_trainer_test/main.gd in an isolated game.
# Run --headless -- --noprefetch --nobootmatch with a fresh APPDATA.
# DEFI_SCENE=trainer tests the native game and a second provider.
# DEFI_SCENE=survival tests both mods, or =optional with the trainer removed.
var scenario := OS.get_environment("DEFI_SCENE")
var calls := 0


func _ready() -> void:
	if scenario in ["trainer", "survival", "optional"] and "--nobootmatch" in OS.get_cmdline_user_args():
		process_mode = PROCESS_MODE_ALWAYS
		_run.call_deferred()


func _run() -> void:
	for i in 900:
		var game := get_tree().current_scene
		if is_instance_valid(game) and is_instance_valid(game.get("tester_menu")):
			await _wait(1.0)
			game.set("reports_asked", true)
			var ok: bool = await _test(game)
			print("[trainer] ", scenario, " PASS" if ok else " FAIL")
			get_tree().quit(0 if ok else 1)
			return
		await _wait(.1)
	get_tree().quit(1)


func _test(game) -> bool:
	var trainer = get_tree().root.find_child("Mod*_defilade_match_trainer", false, false)
	var sim
	if scenario == "trainer":
		var config = load("res://scripts/core/match_config.gd")
		var cfg = config.new()
		cfg.mode = config.get_script_constant_map().Mode.RTS
		cfg.versus = false
		cfg.set_seats(2, 1)
		cfg.map_seed = 1234
		load("res://scripts/ui/map_pick.gd").call("configure", cfg, 1, 0, "")
		cfg.set_meta(&"defilade_local_simulation", true)
		await game.net_build_match(cfg)
		await _wait(2)
		var help = game.command.get("_help_panel")
		if is_instance_valid(help) and help.is_open():
			help.close()
	else:
		var mod = get_tree().root.find_child("Mod*_defilade_zombie_survival", false, false)
		if not mod or not await mod._start_match(974204, 1, {"id":11, "size":0, "code":mod.map_policy(1).gen_codes[0]}):
			return false
		sim = mod._run
		await _wait(1)
		if is_instance_valid(mod._help):
			mod._help.close()
	get_tree().paused = false
	await _wait(.6)
	if scenario == "optional":
		return not trainer and not Engine.has_meta("defilade_match_trainer_v1") and sim.clock > 0.0
	if not trainer or not trainer._entry.is_visible_in_tree():
		return false
	var api = Engine.get_meta("defilade_match_trainer_v1")
	if not api.register("example", self) or api.register("example", trainer):
		return false
	game.get_node("PauseMenu/MenuButton").pressed.emit()
	await _wait(.5)
	if not get_tree().paused or not trainer._entry.is_visible_in_tree():
		return false
	await _click(trainer._entry)
	if not trainer._panel.is_visible_in_tree():
		return false
	var supply = game.supply
	var before = supply.balance(0, 0)
	if sim:
		if trainer._buttons.has("native:small"):
			return false
		var ammo = sim.ammo
		var clock = sim.clock
		await _click(trainer._buttons["defilade_zombie_survival:small"])
		await _click(trainer._buttons["defilade_zombie_survival:ammo"])
		if sim.ammo != ammo + 10 or sim.clock != clock or supply.balance(0, 0) != before + 250:
			return false
	else:
		var enemy = supply.balance(1, 0)
		await _click(trainer._buttons["native:small"])
		if supply.balance(0, 0) != before + 250 or supply.balance(1, 0) != enemy:
			return false
		await _click(trainer._seats._summary)
		await _click(trainer._seats._all)
		await _click(trainer._buttons["native:small"])
		trainer._apply(game, "native:small", ["0.0", "999.0"])
		if supply.balance(0, 0) != before + 500 or supply.balance(1, 0) != enemy + 250:
			return false
	await _click(trainer._buttons["example:small"])
	api.unregister("example", self)
	await _wait(.4)
	game.get_node("PauseMenu").close()
	await _wait(.4)
	return calls == 1 and not trainer._buttons.has("example:small") and not get_tree().paused and trainer._entry.visible


func trainer_actions(_game) -> Dictionary:
	return {"small": ["Example", "match"]}


func trainer_apply(_game, _key, _team, _seat) -> String:
	calls += 1
	return "ok"


func _click(button) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = button.get_global_rect().get_center()
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		get_viewport().push_input(event, true)
		await get_tree().process_frame
	await _wait(.25)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout
