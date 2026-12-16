extends Node


func trainer_actions(game: Node) -> Dictionary:
	var cfg: Object = game.get("cfg")
	var supply: Node = game.get("supply")
	var rows := {"recover": ["恢复受伤人员", "seat"]}
	if not is_instance_valid(supply):
		return rows
	if cfg.has_supply_economy() or cfg.is_rts_like():
		rows["small"] = ["补给 +250", "seat"]
		rows["large"] = ["补给 +1000", "seat"]
		if supply.manpower_enabled():
			rows["men"] = ["人力补至上限", "seat"]
	if is_instance_valid(supply.get("rts_conquest")):
		rows["tickets"] = ["队伍票数 +50", "team"]
	return rows


func trainer_shared(game: Node, key: String, team: int) -> bool:
	return key != "recover" and not game.get("supply").split(team)


func trainer_apply(g: Node, key: String, team: int, seat: int) -> String:
	if key == "recover":
		var count := 0
		for body in g.get("soldiers"):
			if not is_instance_valid(body) or body.team != team or body.force != seat:
				continue
			if not body.dead and body.hp > 0.0 and body.hp < 100.0:
				body.hp = 100.0
				count += 1
		return "已恢复 %d 人" % count
	var supply: Node = g.get("supply")
	if team < 0 or team >= int(g.get("cfg").teams) or seat < 0 or (supply.split(team) and seat >= supply.forces_of(team)):
		return "没有可用的玩家席位"
	match key:
		"small", "large":
			var before := int(supply.balance(team, seat))
			supply.credit(team, 250.0 if key == "small" else 1000.0, seat)
			return "补给  %d → %d" % [before, int(supply.balance(team, seat))]
		"men":
			var before := float(supply.men(team, seat))
			var cap := float(supply.men_max(team, seat))
			if cap <= 0.0:
				return "当前对局未启用人力"
			if before >= cap:
				return "现有 %d，补充上限 %d，无需补充" % [int(before), int(cap)]
			supply.credit_men(team, cap - before, seat)
			return "人力  %d → %d" % [int(before), int(supply.men(team, seat))]
		"tickets":
			var conquest: Object = supply.get("rts_conquest")
			if is_instance_valid(conquest) and team < conquest.tickets.size():
				var before := float(conquest.tickets[team])
				conquest.tickets[team] = before + 50.0
				conquest.start = maxf(conquest.start, before + 50.0)
				return "队伍票数  %d → %d" % [int(before), int(conquest.tickets[team])]
	return "本局无此规则"
