extends CanvasLayer
const Style = preload("res://scripts/ui_style.gd")
var staff
var panel := PanelContainer.new()
var content := VBoxContainer.new()
var alert := Button.new()
var wing := 0
var page := 0
var scroll := ScrollContainer.new()
var message_age := 0.0

func setup(controller) -> void:
	staff=controller
	layer=5
	add_child(panel)
	panel.theme=Style.make_theme()
	panel.add_theme_stylebox_override("panel",Style.box(Color("#23251f"),Style.GOLD_DARK,2,10,16,12))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	panel.offset_left=-590
	panel.offset_right=-12
	panel.offset_top=-325
	panel.offset_bottom=325
	var layout:=VBoxContainer.new()
	panel.add_child(layout)
	var nav:=HBoxContainer.new()
	layout.add_child(nav)
	for i in 3:
		var btn:=Button.new()
		btn.text=["Штаб","Связь","Журнал"][i]
		btn.pressed.connect(func(): page=i; render())
		nav.add_child(btn)
	var done:=Button.new()
	done.text="Закрыть"
	done.pressed.connect(close)
	nav.add_child(done)
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)
	content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",7)
	scroll.add_child(content)
	panel.hide()
	alert.theme=panel.theme
	alert.position=Vector2(18,235)
	alert.add_theme_font_size_override("font_size",18)
	add_child(alert)
	alert.hide()
	alert.pressed.connect(func():
		staff.focus(staff.last_wing)
		open(staff.last_wing))

func _process(delta:float) -> void:
	if message_age>0:
		message_age-=delta
		if message_age<=0: alert.hide()

func notice(w:int,text:String) -> void:
	staff.last_wing=w
	alert.text=staff.WINGS[w]+" · "+text
	alert.show()
	message_age=7
	if panel.visible and wing==w: render.call_deferred()

func open(w:=0) -> void:
	wing=w
	panel.show()
	render()

func close() -> void:
	panel.hide()
	if staff.b==null: staff.queue_free()

func label(text:String,size:=21,parent:Control=content) -> Label:
	var l:=Label.new()
	l.text=text
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size",size)
	parent.add_child(l)
	return l

func button(text:String,cb:Callable,parent:Control=content) -> Button:
	var btn:=Button.new()
	btn.text=text
	btn.custom_minimum_size.y=44
	btn.add_theme_font_size_override("font_size",19)
	parent.add_child(btn)
	btn.pressed.connect(cb)
	return btn

func choices(items:Array,initial:int,cb:Callable) -> void:
	var pick:=OptionButton.new()
	for t in items: pick.add_item(t)
	pick.select(initial)
	content.add_child(pick)
	pick.item_selected.connect(cb)

func row() -> HBoxContainer:
	var box:=HBoxContainer.new()
	content.add_child(box)
	return box

func render() -> void:
	if not is_instance_valid(staff) or not panel.visible: return
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	scroll.scroll_vertical=0
	var tabs:=row()
	for w in 2:
		button(staff.WINGS[w],func(): open(w),tabs)
	var w:=wing
	var id:int=staff.holder[w]
	var portrait:=TextureRect.new()
	if id>=0: portrait.texture=load("res://assets/officer%d.jpg"%id)
	portrait.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size=Vector2(82,82)
	var header:=row()
	header.add_child(portrait)
	var details:=VBoxContainer.new()
	details.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	header.add_child(details)
	label(staff.NAMES[id] if id>=0 else "Должность свободна",27,details)
	label(staff.WINGS[w]+(" · "+staff.TRAITS[id] if id>=0 else ""),20,details)
	if page==2:
		if staff.journal.is_empty(): label("Журнал пока пуст.")
		for i in range(staff.journal.size()-1,-1,-1):
			var entry:Dictionary=staff.journal[i]
			button(entry.text,func(): staff.focus(entry.wing); close())
		return
	if page==1 or staff.b==null:
		settings(w)
		return
	var b=staff.b
	var live:int=staff.members(-1).size()+staff.members(0).size()+staff.members(1).size()
	label("Левая рука %d   ·   Генерал %d   ·   Правая рука %d"%[staff.members(0).size(),staff.members(-1).size(),staff.members(1).size()])
	var p:Dictionary=staff.pending[w]
	if not p.is_empty():
		label("Запрос · "+p.title,25)
		label("Отряды %d / %d   ·   Дух %d%%   ·   Риск %s"%[p.ids.size(),live,p.morale,p.risk])
		var actions:=row()
		for key in ["allow","deny","edit","later"]:
			button({"allow":"Разрешить","deny":"Запретить","edit":"Изменить","later":"Отложить"}[key],func(): staff.decide(w,key); render(),actions)
		button("Показать план на карте",func(): b._focus_camera(p.dest,0.85); close())
	elif b.phase==0:
		var advice:Dictionary=staff.council(w)
		label("Военный совет · "+advice.text)
		button("Принять рекомендацию",func(): staff.goal[w]=advice.task; staff.reconsider[w]=true; render())
	var transfer:=row()
	button("Передать выбранные",func(): staff.give(b.selected.duplicate(),w); render(),transfer)
	button("На 60 секунд",func(): staff.give(b.selected.duplicate(),w,60); render(),transfer)
	button("Забрать себе",func(): staff.give(b.selected.duplicate(),-1); render(),transfer)
	var counter:=label("Численность крыла · %d"%staff.members(w).size())
	var slider:=HSlider.new()
	slider.max_value=live
	slider.step=1
	slider.value=staff.members(w).size()
	slider.custom_minimum_size.y=38
	content.add_child(slider)
	slider.value_changed.connect(func(v:float):
		staff.resize_wing(w,int(v))
		counter.text="Численность крыла · %d"%staff.members(w).size())
	var army:=row()
	button("Забрать все",func(): staff.assign(staff.members(0)+staff.members(1),-1); render(),army)
	button("Разделить все",func(): staff.resize_wing(0,ceili(live/2.0)); staff.assign(staff.members(-1),1); render(),army)
	button("6 / 12 / 6",func(): staff.default_split(); render(),army)
	label("Задача крыла")
	choices(staff.GOALS,staff.goal[w],func(i:int):
		staff.goal[w]=i
		staff.active[w]={}
		staff.pending[w]={}
		staff.due[w]=staff.clock)
	var stats:Array=staff.traits(w)
	label("Агрессивность %d · Осторожность %d · Дисциплина %d · Решительность %d · Лидерство %d"%stats,18)
	if id>=0:
		var key:=str(id)
		label("%s · Опыт %d · Победы %d · Поражения %d · Награды %d"%[staff.RANKS[mini(3,floori(staff.xp(w)/12.0))],staff.xp(w),staff.cfg.get_value(key,"wins",0),staff.cfg.get_value(key,"losses",0),staff.cfg.get_value(key,"medals",0)],18)
	label("Заместитель · "+("отряд %d"%(int(staff.deputy[w])%24+1) if staff.deputy[w]>=0 else "не назначен"),18)
	button("Назначить заместителя из выделения",func():
		for uid in b.selected:
			if uid not in staff.bearer and b.by_id[uid].combat_ready():
				staff.deputy[w]=uid
				break
		render())
	button("Назначить нового полководца",func(): staff.replace_officer(w); render())

func settings(w:int) -> void:
	label("Самостоятельность и доверие")
	choices(staff.MODES,staff.mode[w],func(i:int):
		staff.mode[w]=i
		staff.pending[w]={}
		staff.active[w]={}
		staff.save_settings())
	label("Согласование")
	choices(["Все важные приказы","Только крупные операции","Без запросов"],staff.policy[w],func(i:int):
		staff.policy[w]=i
		if i==2 and not staff.pending[w].is_empty(): staff.decide(w,"allow")
		staff.save_settings())
	var pause:=CheckButton.new()
	pause.text="Пауза при запросе · одиночный бой"
	pause.button_pressed=staff.pause_request[w]
	content.add_child(pause)
	pause.toggled.connect(func(on:bool): staff.pause_request[w]=on; staff.save_settings())
	label("Доклады")
	for i in staff.REPORTS.size():
		var opt:=CheckButton.new()
		opt.text=staff.REPORTS[i]
		opt.button_pressed=bool(int(staff.masks[w]) & (1<<i))
		content.add_child(opt)
		opt.toggled.connect(func(on:bool):
			if on: staff.masks[w]=int(staff.masks[w]) | (1<<i)
			else: staff.masks[w]=int(staff.masks[w]) & ~(1<<i)
			staff.save_settings())
	button("Отключить запросы и доклады обоих",func():
		for side in 2:
			staff.policy[side]=2
			staff.masks[side]=0
			staff.pause_request[side]=false
			if not staff.pending[side].is_empty(): staff.decide(side,"allow")
		staff.save_settings()
		render())
