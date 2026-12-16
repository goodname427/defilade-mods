extends HelpPanel

var rules: Dictionary
var opened_once := false


func _fill() -> void:
	if opened_once:
		return
	super._fill()
	var title := _body.get_child(0) as Label
	var columns := _body.get_child(1)
	var footer := _body.get_child(2) as Label
	title.text = "僵尸求生 · 玩法说明"
	footer.text = "按 / 再次查看    Esc 或点击面板外关闭"
	_body.remove_child(columns)
	columns.queue_free()
	_paras.clear()
	if rules.endless:
		_para("无尽守城","准备 %d 秒后尸潮持续来袭，计时向上累加。最后一名队员失去行动能力时结算纪录。"%rules.prep)
	else:
		_para("守住 %d 波" % rules.waves, "开局有 %d 秒布防。坚守 %d 分钟，时间到时仍有己方队员能行动就赢。全员失去行动能力会立即失败。" % [rules.prep,rules.duration])
	_para("修筑防线", "用原版建造菜单修墙、造兵营和工厂。爬行者钻网，攀爬者翻墙。尸群能叠起越墙，倒在战壕里的丧尸堆高后，后排能踩过去。")
	_para("撤往下一道防线", "开阔地上的队员会尝试与尸群拉开距离，避开黄绿色酸液。驻楼、登车或执行直接移动指令时优先服从命令。破墙或被围后，向外撤离有 7 秒加速窗口。")
	_para("基地空投", "每 %d 秒派步兵或地面载具进绿烟圈等待收取，丧尸不会打断。每批从 %d 补给和 %d 弹药起逐渐增加，弹药存入基地。每分钟增援 %d 人。" % [rules.drop_interval,rules.drop_supply,rules.drop_ammo,rules.men_rate])
	_para("留意来向", "边缘箭头预告来向。前锋过后还有主群和尾队。白衣尖啸会引来尸群，红兜帽能扑倒队员，避开黄绿喷吐圈。")
	_para("战场环境", "夜晚和浓雾会缩短视距，暴雨会掩盖声音。血月加快尸群移动。悬停的直升机会尝试侧移避开粉色孢子圈。起降、索降和接人时请手动留意。")
	_para("波间整备", "首波奖励 %d 补给、%d 弹药、%d 人力。此后补给和弹药每波多发首波的 10%%。提前清场提前领奖，幸存的丧尸不会消失。" % [rules.reward_supply,rules.reward_ammo,rules.reward_men])
	_lay_paras()
	_body.move_child(footer, _body.get_child_count() - 1)
	opened_once = true


func close() -> void:
	if not is_open():
		return
	_root.hide()
	closed.emit()



func _unhandled_input(event: InputEvent) -> void:
	if is_open():
		super._unhandled_input(event)
		return
	# Keep the native slash shortcut available while the command layer is using another tool.
	if (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SLASH
			and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed):
		get_parent().call("_open_help")
		get_viewport().set_input_as_handled()
