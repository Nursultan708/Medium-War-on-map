extends Control
const City=preload("res://scripts/city_map.gd")
var cells:=City.load_map()
var rules:=City.rules()
var side:=OptionButton.new()
var slot:=OptionButton.new()
var kind:=OptionButton.new()
var goal:=OptionButton.new()
var role:=OptionButton.new()
var limit:=SpinBox.new()
var fog:=CheckBox.new()
const TYPES:=["Пехота","Лучники","Тяж. пехота","Разведка","Конница","Требушет","Катапульта","Таран","Осадная башня"]
var brush:=6
var message:=Label.new()
var board:=Control.new()
func _ready():
	theme=preload("res://scripts/ui_style.gd").make_theme()
	var box:=VBoxContainer.new()
	add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tools:=HBoxContainer.new()
	box.add_child(tools)
	var picker:=OptionButton.new()
	for n in City.NAMES:picker.add_item(n)
	picker.add_item("Старт отряда")
	picker.add_item("Цель удержания")
	picker.select(brush)
	picker.item_selected.connect(func(i):brush=i)
	tools.add_child(picker)
	for name in ["Сохранить","Открыть","Испытать","В меню"]:
		var key:=Button.new()
		key.text=name
		tools.add_child(key)
		key.pressed.connect(func():action(name))
	var army:=HBoxContainer.new()
	box.add_child(army)
	for title in ["Ваша армия","Вторая армия"]:side.add_item(title)
	for i in 24:slot.add_item("Отряд %d"%(i+1) if i!=23 else "Командир")
	for title in TYPES:kind.add_item(title)
	for item in [side,slot,kind]:army.add_child(item)
	var apply:=Button.new()
	apply.text="Назначить тип"
	army.add_child(apply)
	apply.pressed.connect(func():
		var id:=side.selected*24+slot.selected
		var roster:Dictionary=rules.get("roster",{});roster[id]=kind.selected;rules["roster"]=roster
		message.text="%s · %s · %s"%[side.text,slot.text,kind.text])
	var setup:=HBoxContainer.new()
	box.add_child(setup)
	for title in ["Игрок штурмует","Игрок обороняет"]:role.add_item(title)
	for title in ["Разгром","Захват цитадели","По времени","Удержание точки"]:goal.add_item(title)
	limit.min_value=30;limit.max_value=900;limit.step=10;limit.suffix="с"
	fog.text="Туман войны"
	for item in [role,goal,limit,fog]:setup.add_child(item)
	refresh_rules()
	box.add_child(message)
	message.text="Выберите объект и коснитесь клетки. Цитадель ставится один раз."
	board.size_flags_vertical=Control.SIZE_EXPAND_FILL
	box.add_child(board)
	board.draw.connect(paint)
	board.gui_input.connect(input_map)
	board.resized.connect(board.queue_redraw)
func refresh_rules():
	role.select(1-int(rules.get("defender",1)))
	goal.select(int(rules.get("goal",0)))
	limit.value=float(rules.get("seconds",180))
	fog.button_pressed=bool(rules.get("fog",false))

func step()->float:
	return minf(board.size.x/City.W,board.size.y/City.H)
func paint():
	var sz:=step()
	for i in cells.size():
		City.tile(board,cells[i],Rect2(Vector2(i%City.W,floori(float(i)/City.W))*sz,Vector2.ONE*(sz+0.2)))
	for id in rules.get("starts",{}):
		var cell:int=rules.starts[id]
		var center:=Vector2(cell%City.W+0.5,floori(float(cell)/City.W)+0.5)*sz
		board.draw_circle(center,sz*0.37,Color.CORNFLOWER_BLUE if id<24 else Color.INDIAN_RED)
	if rules.has("point"):
		var p:int=rules.point
		board.draw_arc(Vector2(p%City.W+0.5,floori(float(p)/City.W)+0.5)*sz,sz*0.45,0,TAU,24,Color.GOLD,2)
func input_map(e:InputEvent):
	if not ((e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed) or (e is InputEventScreenTouch and e.pressed) or e is InputEventScreenDrag):return
	var cell:=Vector2i(e.position/step())
	if not Rect2i(0,0,City.W,City.H).has_point(cell):return
	var i:=cell.y*City.W+cell.x
	if brush>=12:
		if cells[i] in [2,6,7,8,9,10] or cell.y>=22:
			message.text="Выберите доступную клетку."
			return
		if brush==12:
			var starts:Dictionary=rules.get("starts",{});starts[side.selected*24+slot.selected]=i;rules["starts"]=starts
		else:rules["point"]=i
		board.queue_redraw()
		return
	if brush==11 and cells.has(11):cells[cells.find(11)]=5
	cells[i]=brush
	board.queue_redraw()
func action(name:String):
	if name=="В меню":
		get_tree().change_scene_to_file("res://scenes/menu.tscn")
		return
	if name=="Открыть":
		cells=City.load_map()
		rules=City.rules()
		refresh_rules()
		board.queue_redraw()
		return
	if not City.valid(cells):
		message.text="Нужна цитадель и сухопутные подходы от обеих зон через ворота или пролом."
		return
	rules["goal"]=goal.selected
	rules["defender"]=1-role.selected
	rules["seconds"]=int(limit.value)
	rules["fog"]=fog.button_pressed
	if goal.selected==3 and not rules.has("point"):
		message.text="Отметьте цель удержания на карте."
		return
	for cell in rules.get("starts",{}).values()+([rules.point] if rules.has("point") else []):
		if cells[cell] in [2,6,7,8,9,10]:
			message.text="Перенесите маркер на доступную клетку."
			return
	var file:=ConfigFile.new()
	file.set_value("city","rules",rules)
	file.set_value("city","cells",cells)
	if file.save(City.FILE)!=OK:
		message.text="Не удалось сохранить карту."
		return
	message.text="Карта сохранена."
	if name=="Испытать":
		Net.close()
		Net.scenario=10
		Net.rules=rules.duplicate(true)
		Net.sandbox_limit=goal.selected
		Net.sandbox_engines=4
		Net.custom_city=cells.duplicate()
		get_tree().change_scene_to_file("res://scenes/battle.tscn")
