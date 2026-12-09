extends Control
const City=preload("res://scripts/city_map.gd")
var cells:=City.load_map()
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
	picker.select(brush)
	picker.item_selected.connect(func(i):brush=i)
	tools.add_child(picker)
	for name in ["Сохранить","Открыть","Испытать","В меню"]:
		var key:=Button.new()
		key.text=name
		tools.add_child(key)
		key.pressed.connect(func():action(name))
	box.add_child(message)
	message.text="Выберите объект и коснитесь клетки. Цитадель ставится один раз."
	board.size_flags_vertical=Control.SIZE_EXPAND_FILL
	box.add_child(board)
	board.draw.connect(paint)
	board.gui_input.connect(input_map)
	board.resized.connect(board.queue_redraw)
func step()->float:
	return minf(board.size.x/City.W,board.size.y/City.H)
func paint():
	var sz:=step()
	for i in cells.size():
		City.tile(board,cells[i],Rect2(Vector2(i%City.W,floori(float(i)/City.W))*sz,Vector2.ONE*(sz+0.2)))
func input_map(e:InputEvent):
	if not ((e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed) or (e is InputEventScreenTouch and e.pressed) or e is InputEventScreenDrag):return
	var cell:=Vector2i(e.position/step())
	if not Rect2i(0,0,City.W,City.H).has_point(cell):return
	var i:=cell.y*City.W+cell.x
	if brush==11 and cells.has(11):cells[cells.find(11)]=5
	cells[i]=brush
	board.queue_redraw()
func action(name:String):
	if name=="В меню":
		get_tree().change_scene_to_file("res://scenes/menu.tscn")
		return
	if name=="Открыть":
		cells=City.load_map()
		board.queue_redraw()
		return
	if not City.valid(cells):
		message.text="Нужна цитадель и сухопутные подходы от обеих зон через ворота или пролом."
		return
	var file:=ConfigFile.new()
	file.set_value("city","cells",cells)
	if file.save(City.FILE)!=OK:
		message.text="Не удалось сохранить карту."
		return
	message.text="Карта сохранена."
	if name=="Испытать":
		Net.close()
		Net.scenario=10
		Net.custom_city=cells.duplicate()
		get_tree().change_scene_to_file("res://scenes/battle.tscn")
