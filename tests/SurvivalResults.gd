extends Node
# Install as an isolated test mod with a fresh APPDATA and -- --noprefetch --nobootmatch.
# Set DEFI_SCENE to win, loss or endless. Check the displayed controls, not the legacy labels.
var scenario := OS.get_environment("DEFI_SCENE")


func _ready() -> void:
	if scenario in ["win", "loss", "endless"] and "--nobootmatch" in OS.get_cmdline_user_args():
		process_mode = Node.PROCESS_MODE_ALWAYS
		_run.call_deferred()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _run() -> void:
	for i in 500:
		var game = get_tree().current_scene
		var mod = get_tree().root.find_child("Mod*_defilade_zombie_survival", false, false)
		if is_instance_valid(mod) and is_instance_valid(game) and is_instance_valid(game.get("tester_menu")):
			game.reports_asked = true
			await _wait(1.0)
			var passed := await _test(game, mod)
			print("PASS results " if passed else "FAIL results ", scenario)
			get_tree().quit(0 if passed else 1)
			return
		await _wait(.15)
	get_tree().quit(1)


func _test(game, mod) -> bool:
	var native = load("res://scripts/ui/match_end.gd")
	var previous = native.get("enabled")
	mod.set_match_options({"endless":int(scenario == "endless"), "duration":10})
	if not await mod._start_match(974204, 1, {"id":11, "size":0, "code":mod.map_policy(1).gen_codes[1]}):
		return false
	var sim = mod._run
	if is_instance_valid(mod._help):
		mod._help.close()
	get_tree().paused = false
	await _wait(.5)
	sim.threats.report.kills = 127
	sim.threats.report.special = 9
	sim.defense.paid = 4
	if scenario == "win":
		sim.clock = sim._deadline()
	else:
		sim.clock = 431
		for body in game.soldiers:
			if sim._surviving(body):
				body.downed = true
	sim._check_goal()
	if not sim.finished or sim.won != (scenario == "win"):
		return false
	sim.threats.report.kills += 1
	var summary = sim.snapshot(true)
	if summary.report.kills != 127 or var_to_bytes(summary).size() > 4096:
		return false
	await _wait(5)
	var panel = mod._result
	if not is_instance_valid(panel) or not panel._menu_btn.is_visible_in_tree():
		return false
	var face = panel._root
	var stats = face.get_node_or_null("Figures")
	var title = face.get_node_or_null("Verdict")
	var reason = face.get_node_or_null("Why")
	var wanted = {"win":"坚守成功", "loss":"防线失守", "endless":"无尽守城结束"}[scenario]
	if not stats or not title or not reason or not stats.is_visible_in_tree() or stats.modulate.a < .9:
		return false
	print("[results] ", title.text, " ", reason.text, " ", stats.text)
	if title.text != wanted or not "4 波" in reason.text or not "消灭 127" in stats.text or not "本地最佳" in stats.text:
		return false
	if stats.get_global_rect().end.y > panel._menu_btn.get_global_rect().position.y:
		return false
	var records := ConfigFile.new()
	var section := "solo_endless" if scenario == "endless" else "solo_timed"
	if records.load(panel.RECORDS) != OK or records.get_value(section, "kills", 0) != 127:
		return false
	panel._menu_btn.pressed.emit()
	for i in 100:
		await _wait(.15)
		if game._menu_backdrop and not is_instance_valid(mod._result):
			return native.get("enabled") == previous
	return false
