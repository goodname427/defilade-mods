extends MatchEndScreen

const RECORDS := "user://defilade-survival-records.cfg"

func present(view: Dictionary) -> void:
	var book:=ConfigFile.new()
	var state:=book.load(RECORDS)
	var section:=("coop" if view.party>1 else "solo")+("_endless" if view.options.endless else "_timed")
	var data: Dictionary=view.report
	var elapsed:=floori(view.clock)
	var high:=maxi(elapsed,book.get_value(section,"seconds",0))
	var waves:=maxi(data.waves,book.get_value(section,"waves",0))
	var kills:=maxi(data.kills,book.get_value(section,"kills",0))
	book.set_value(section,"seconds",high)
	book.set_value(section,"waves",waves)
	book.set_value(section,"kills",kills)
	var saved: bool=(state==OK or state==ERR_FILE_NOT_FOUND) and book.save(RECORDS)==OK
	_title.text="坚守成功" if view.won else ("无尽守城结束" if view.options.endless else "防线失守")
	_title.add_theme_color_override("font_color",COL_VICTORY if view.won else COL_DEFEAT)
	_verdict_ink()
	_reason.text="坚守 %s    ·    守住 %d 波" % [_duration(elapsed),data.waves]
	var lines:PackedStringArray=[]
	lines.append("消灭 %d    特殊丧尸 %d    其中巨尸与尸王 %d" % [data.kills,data.special,data.bosses])
	lines.append("人员损失 %d    载具损失 %d    建筑与墙段损失 %d" % [data.lost,data.vehicles,data.buildings])
	if saved: lines.append("本地最佳    %s    %d 波    消灭 %d" % [_duration(high),waves,kills])
	_stats.text="\n".join(lines)
	for child in _buttons: child.visible=child==_menu_btn
	_buttons.clear()
	_buttons.append(_menu_btn)
	_menu_btn.text="返回主菜单"
	shown=true
	_root.show()
	_grab(0)


func _wanted() -> bool:
	return shown


func _duration(seconds:int)->String:
	return "%02d:%02d" % [int(seconds/60.0),seconds%60]
