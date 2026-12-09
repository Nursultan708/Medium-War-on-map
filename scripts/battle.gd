extends Node2D
# Бой: карта, камера, управление пальцами, симуляция (хост/одиночная), бот, сеть.

const MapGen = preload("res://scripts/map_gen.gd")
const Squad = preload("res://scripts/squad.gd")

const ARMY_SIZE := 24
const LINE_SIZE := 12
const LINE_GAP := 90.0
const FORMATIONS := ["Две линии", "Шеренга", "Колонна", "Клин", "Каре", "Рассыпной строй"]
const ROW_GAP := 99.0
const REAR_ARMY := [0, 0, 0, 0, 2, 2, 1, 1, 1, 1, 1, 2]
const BOT_FLANK := [12, 13, 14, 15]
const BOT_RESERVE := [16, 17, 23]
const UI = preload("res://scripts/ui_style.gd")
const FX_ARROW := 1
const ARROW_SPEED := 420.0
const COMMANDER_SLOT := ARMY_SIZE - 1
const MANEUVER_LIMIT := 12
const ROUT_THRESHOLD := 0.20
const PURSUIT_RADIUS := 255.0
const SNAPSHOT_STRIDE := 13
const GraphicsOptions = preload("res://scripts/animation_options.gd")
var animation_level := GraphicsOptions.read_level()
var dust: Array[Dictionary] = []
var dust_timer := 0.0
var dust_cursor := 0
const HAMLETS := [Vector2(355, 475), Vector2(2045, 875)]
const RATES := [0.0, 0.5, 1.0, 2.0, 3.0]
const OBJECTIVE_RADIUS := 110.0
const HOLD_TIME := 12.0

const WEATHER := ["Ясно","Дождь","Туман","Ночь","Снег"]
var intel := preload("res://scripts/field_intel.gd").new()
var fog := Sprite2D.new()
var intel_timer := 0.0
var weather := 0
var fort := Vector2.ZERO
var fort_owner := -1
var siege := 0.0
var siege_team := -1
var camps := [Vector2.INF,Vector2.INF]
var prisoners := [0,0]
var deserted := [0,0]
var staff
var world: Vector2 = MapGen.WORLD
var mapgen: MapGen
var units: Array[Squad] = []
var by_id: Dictionary = {}
var phase: int = 0          # 0 расстановка, 1 бой, 2 конец
var winner: int = -1
var my_team: int = 0
var is_client: bool = false
var selected: Array[int] = []
var ready_flags: Array[bool] = [false, false]
var battle_time: float = 0.0
var bot_timer: float = 1.0
var snap_timer: float = 0.0
var snap_seen: bool = false
var arrows: Array = []
var marker_pos := Vector2.ZERO
var marker_t: float = 0.0
var gesture := ""
var gesture_origin := Vector2.ZERO
var gesture_tip := Vector2.ZERO
var gesture_path := PackedVector2Array()
var gesture_hit: Squad
var toolbar: HBoxContainer
var tools_menu: MenuButton
var queue_moves := false
var lasso_mode := false
var lasso_path := PackedVector2Array()
var rmb_down := false
var rmb_moved := false
var rmb_start := Vector2.ZERO
var lasso_button: Button
var auto_button: Button
var officer_strip: HBoxContainer
var officer_chips: Array[Button] = []
var give_buttons: Array[Button] = []
var auto_timer := 0.0
var groups := [[], [], []]
var layouts := {}
var undo_state := [{}, {}]
var previous_orders := {}
var can_undo := false
const ORDER_FIELDS := ["order_kind","order_pos","order_target","auto_order","route","route_goal","repath","march_anchor","march_limit","march_facing","resume_route","formation","attack_move","hold_position","defending","pace"]
var orders: Dictionary = {}
var hud_theme: Theme
var marker_pts: Array = []
var next_group_id := 0
var camera_motion: Tween
var bot_committed: Dictionary = {}
var bot_flanked: Dictionary = {}
var sfx_timer := 0.0

var cam: Camera2D
var decor: Node2D
var unit_root: Node2D
var fx_node: Node2D
var ui: CanvasLayer
var status: Label
var bar: HBoxContainer
var btn_ready: Button
var ready_pointer := -1
var formation_picker: OptionButton
var formation_style := 0
var command_buttons: Array[Button] = []
var formation_panel: PanelContainer
var pace_picker: OptionButton
var time_picker: OptionButton
var stat_row: HBoxContainer
var stat_own: Label
var stat_enemy: Label
var stat_retreat: Label
var toast_box: PanelContainer
var toast_label: Label
var toast_tween: Tween
var save_menu: PopupMenu
var diagram: Control
var sim_rate := 1.0
var supplied_by := [-1, -1]
var attack_move_mode := false
var preview: Dictionary = {}
var preview_route := PackedVector2Array()
var preview_wait := 0.0
const City=preload("res://scripts/city_map.gd")
const SiegeCity=preload("res://scripts/siege_city.gd")
var city:SiegeCity
var reserves:={}
var repair_target := false
var siege_preview := -1
var scenario := 0
var objective_points := PackedVector2Array()
var objective_owner := -1
var objective_time := 0.0
var end_box: CenterContainer
var end_label: Label

var touches: Dictionary = {}
var tap_start := Vector2.ZERO
var tap_time: float = 0.0
var multi: bool = false
var pinch_dist: float = 0.0
var pinch_zoom: float = 1.0


func _ready() -> void:
	Snd.stop_front_music()
	Net.battle = self
	my_team = Net.my_team
	scenario = Net.scenario
	intel.FOG_OF_WAR=bool(Net.rules.get("fog",false))
	is_client = Net.mode == "client"
	mapgen = MapGen.new()
	mapgen.generate(Net.map_id,Net.map_seed,scenario not in [4,5,6,10])
	weather = posmod(Net.map_seed, WEATHER.size())
	fort = mapgen.nearest_walkable(Vector2(1190,675) if mapgen.open_field else Vector2(960,610))
	if scenario==11:
		var nearest:=INF
		var anchor:=Vector2(1550,690)
		var hill:=mapgen.nearest_walkable(anchor)
		for i in mapgen.grid.size():
			if mapgen.grid[i]!=MapGen.T_HILL:continue
			var p:=mapgen.nav.get_point_position(Vector2i(i%mapgen.nav.region.size.x,i/mapgen.nav.region.size.x))
			if p.distance_squared_to(anchor)<nearest:
				nearest=p.distance_squared_to(anchor)
				hill=p
		objective_points.append(hill)
	elif scenario == 9:
		objective_points.append(Vector2(mapgen._river_center(390),390))
	elif scenario == 1:
		for y: float in MapGen.CROSSINGS:
			objective_points.append(Vector2(mapgen._river_center(y), y))
	elif scenario == 2:
		objective_points.append(mapgen.nearest_walkable(Vector2(world.x * 0.07, world.y * 0.50)))

	var spr := Sprite2D.new()
	spr.texture = mapgen.texture
	spr.centered = false
	spr.scale = Vector2(MapGen.SC, MapGen.SC)
	add_child(spr)
	decor = Node2D.new()
	add_child(decor)
	decor.draw.connect(_draw_decor)
	if scenario in [4,5,6,10]:
		city=preload("res://scripts/siege_city.gd").new()
		var tiles:=Net.custom_city if scenario==10 and City.valid(Net.custom_city) else City.template(scenario==6)
		city.setup(self,tiles,int(Net.rules.get("defender",1)) if scenario==10 else (0 if scenario in [4,6] else 1))
		if scenario==10 and Net.sandbox_limit==3:
			objective_points.append(City.spot(int(Net.rules.get("point",city.keep))))
		spr.hide()
	fog.centered = false
	fog.scale = Vector2.ONE*intel.TILE
	add_child(fog)
	unit_root = Node2D.new()
	add_child(unit_root)
	fx_node = Node2D.new()
	add_child(fx_node)
	fx_node.draw.connect(_draw_fx)

	cam = Camera2D.new()
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = int(world.x)
	cam.limit_bottom = int(world.y)
	add_child(cam)
	cam.make_current()
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 8.5
	_set_zoom(0.74)
	cam.position = Vector2(world.x * (0.28 if my_team == 0 else 0.72), world.y * 0.5)
	cam.reset_smoothing()

	_make_units()
	_make_ui()
	staff=preload("res://scripts/command_staff.gd").new()
	add_child(staff)
	staff.setup(self)
	_update_visibility()
	if Net.mode == "solo":
		_bot_deploy()
		ready_flags[1] = true


func _exit_tree() -> void:
	Snd.stop_battle()
	if Net.battle == self:
		Net.battle = null


# ---------------------------------------------------------------- создание

func _default_pos(team: int, i: int) -> Vector2:
	if scenario==10 and Net.rules.get("starts",{}).has(team*24+i):
		return City.spot(Net.rules.starts[team*24+i])
	if city:
		if team==city.defender:
			return Vector2(1790+(i%4)*100,420+floori(i/4.0)*90)
		return Vector2(485+(i%4)*76,430+floori(i/4.0)*90)
	var x: float = world.x * (0.23 if i < LINE_SIZE else 0.16)
	var col: int = i % LINE_SIZE
	if i == LINE_SIZE + LINE_SIZE / 2:
		col = LINE_SIZE - 1
	var y: float = world.y * 0.5 + (float(col) - (LINE_SIZE - 1) * 0.5) * LINE_GAP
	if i == COMMANDER_SLOT:
		x = world.x * (0.34 if scenario == 2 and team == 0 else 0.16)
		y = world.y * 0.5 + LINE_GAP * 0.5
	return Vector2(x if team == 0 else world.x - x, y)


func _make_units() -> void:
	for team in 2:
		for i in ARMY_SIZE:
			var u: Squad = Squad.new()
			var kind: int = REAR_ARMY[i - LINE_SIZE] if i >= LINE_SIZE else (Squad.TYPE_HEAVY if i % 3 == 1 else Squad.TYPE_INF)
			if i in [12,13]:
				kind = Squad.TYPE_SCOUT
			elif i in [14,15]:
				kind = Squad.TYPE_HORSE
			if city and team!=city.defender and i>=14 and i<14+(Net.sandbox_engines if scenario==10 else 4):
				kind=5+i-14
			if scenario==10:kind=int(Net.rules.get("roster",{}).get(team*24+i,kind))
			if scenario==11 and i<12:kind=(4 if i%3==0 else 1) if team==0 else 2
			u.setup(team * ARMY_SIZE + i, team, kind)
			if i == COMMANDER_SLOT:
				u.banner_title = "Вы · Командир" if team == my_team else "Вражеский командир"
				u.z_index = 2
			u.position = mapgen.nearest_walkable(_default_pos(team, i))
			u.rotation = 0.0 if team == 0 else PI
			u.net_pos = u.position
			u.net_rot = u.rotation
			u.sim = not is_client
			unit_root.add_child(u)
			units.append(u)
			by_id[u.id] = u
			if (scenario==7 and team==1 and i<16) or (scenario==8 and team==0 and i>=12 and i<20):
				reserves[u.id]=float(25+(i/8)*30) if scenario==7 else 40.0
				u.dead=true
				u.hide()


func _bot_deploy() -> void:
	for u in units:
		if u.team == 1 and u.id % ARMY_SIZE != COMMANDER_SLOT and not Net.rules.get("starts",{}).has(u.id):
			u.position = mapgen.nearest_walkable(u.position + Vector2(randf_range(-17.0, 17.0), randf_range(-17.0, 17.0)))
			u.net_pos = u.position
	if scenario == 2:
		for i in 4:
			var hunter: Squad = by_id[ARMY_SIZE + i]
			hunter.position = mapgen.nearest_walkable(Vector2(world.x * 0.40, world.y * (0.33 + i * 0.115)))
			hunter.net_pos = hunter.position


func _update_visibility() -> void:
	intel.scan(units,mapgen,weather,my_team if is_client else -1)
	for u in units:
		u.visible = not reserves.has(u.id) and ((u.team == my_team and (not u.dead or u.self_modulate.a > 0.01)) or (phase > 0 and intel.contacts[my_team].has(u.id) and not u.dead))
	var mask := intel.overlay(my_team,weather == 3)
	if fog.texture == null:
		fog.texture = ImageTexture.create_from_image(mask)
	else:
		(fog.texture as ImageTexture).update(mask)

func _known(team: int, u: Squad) -> bool:
	return u.team == team or intel.contacts[team].has(u.id)

func _make_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	hud_theme = UI.make_theme()
	var header := PanelContainer.new()
	header.theme = hud_theme
	header.position = Vector2(18, 14)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_stylebox_override("panel", UI.box(Color(0.06, 0.05, 0.04, 0.88), UI.GOLD_DARK, 2, 12, 16, 10))
	ui.add_child(header)
	var hv := VBoxContainer.new()
	hv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hv.add_theme_constant_override("separation", 6)
	header.add_child(hv)
	stat_row = HBoxContainer.new()
	stat_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stat_row.add_theme_constant_override("separation", 22)
	hv.add_child(stat_row)
	stat_own = _stat_tile("Мои отряды", Color(0.96, 0.86, 0.55))
	stat_enemy = _stat_tile("Враги", Color(0.96, 0.52, 0.46))
	stat_retreat = _stat_tile("Отходят", Color(1.0, 0.72, 0.3))
	status = Label.new()
	status.theme = hud_theme
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status.add_theme_font_size_override("font_size", 20)
	status.add_theme_color_override("font_color", Color(0.93, 0.88, 0.76))
	status.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	status.add_theme_constant_override("outline_size", 5)
	hv.add_child(status)

	var key := PanelContainer.new()
	key.theme = hud_theme
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key.add_theme_stylebox_override("panel", UI.box(Color("#262820"), Color("#b49b66")))
	ui.add_child(key)
	key.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	key.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	key.offset_right = -18
	key.offset_left = -18
	key.offset_top = 14
	key.add_child(preload("res://scripts/tactical_sign.gd").legend(true, my_team))

	bar = HBoxContainer.new()
	bar.theme = hud_theme
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_constant_override("separation", 8)
	bar.alignment = BoxContainer.ALIGNMENT_END
	ui.add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -72.0
	bar.offset_bottom = -10.0
	bar.offset_right = -14.0
	lasso_button = _add_btn("Обвести", _toggle_lasso)
	lasso_button.toggle_mode = true
	auto_button = _add_btn("Автоатака", _toggle_auto)
	auto_button.toggle_mode = true
	command_buttons.append(_add_btn("Держать", func(): _group_command("defend")))
	command_buttons.append(_add_btn("Строй", func():
		formation_panel.visible = not formation_panel.visible
		if formation_panel.visible and not selected.is_empty():
			pace_picker.select(by_id[selected[0]].pace)
			pace_picker.visible = phase == 1
			diagram.queue_redraw()))
	command_buttons.append(_add_btn("Отход", func(): _group_command("withdraw")))
	_make_formation_panel()
	time_picker = OptionButton.new()
	time_picker.theme = hud_theme
	for title in ["Ⅱ Пауза", "×0.5", "×1", "×2", "×3"]:
		time_picker.add_item(title)
	time_picker.select(2)
	time_picker.item_selected.connect(func(i: int): sim_rate = RATES[i])
	stat_row.add_child(time_picker)
	time_picker.custom_minimum_size = Vector2(104, 46)
	btn_ready = _add_btn("Готов", _on_ready_pressed)
	btn_ready.theme_type_variation = &"PrimaryButton"
	btn_ready.tooltip_text = "Начать бой · Enter"
	_make_tools()
	_make_toast()

	end_box = CenterContainer.new()
	end_box.theme = hud_theme
	end_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(end_box)
	end_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 20)
	end_box.add_child(vb)
	end_label = Label.new()
	end_label.add_theme_font_size_override("font_size", 64)
	end_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	end_label.add_theme_constant_override("outline_size", 12)
	end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(end_label)
	var back := Button.new()
	back.text = "В меню"
	back.custom_minimum_size = Vector2(240, 80)
	back.add_theme_font_size_override("font_size", 30)
	back.pressed.connect(_go_menu)
	vb.add_child(back)
	end_box.visible = false


func _stat_tile(caption: String, color: Color) -> Label:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", -6)
	var num := Label.new()
	num.text = "0"
	num.mouse_filter = Control.MOUSE_FILTER_IGNORE
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num.add_theme_font_size_override("font_size", 36)
	num.add_theme_color_override("font_color", color)
	num.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	num.add_theme_constant_override("outline_size", 6)
	box.add_child(num)
	var cap := Label.new()
	cap.text = caption
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_theme_font_size_override("font_size", 16)
	cap.add_theme_color_override("font_color", Color(0.78, 0.72, 0.6))
	cap.add_theme_constant_override("outline_size", 3)
	box.add_child(cap)
	stat_row.add_child(box)
	return num


func _toast(text: String) -> void:
	if toast_box == null:
		return
	toast_label.text = text
	toast_box.modulate.a = 1.0
	toast_box.show()
	if toast_tween != null:
		toast_tween.kill()
	toast_tween = create_tween()
	toast_tween.tween_interval(4.0)
	toast_tween.tween_property(toast_box, "modulate:a", 0.0, 0.6)


func _make_toast() -> void:
	toast_box = PanelContainer.new()
	toast_box.theme = hud_theme
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_box.add_theme_stylebox_override("panel", UI.box(Color(0.06, 0.05, 0.04, 0.92), UI.GOLD, 2, 12, 20, 12))
	ui.add_child(toast_box)
	toast_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	toast_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast_box.offset_top = 132
	toast_label = Label.new()
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_label.custom_minimum_size = Vector2(520, 0)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_size_override("font_size", 22)
	toast_box.add_child(toast_label)
	toast_box.hide()


func _refresh_tools_title() -> void:
	if tools_menu != null:
		tools_menu.text = "Меню ▾"


func _add_btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(106, 52)
	b.add_theme_font_size_override("font_size", 23)
	b.pressed.connect(cb)
	bar.add_child(b)
	return b


func _make_tools() -> void:
	_make_officer_strip()
	toolbar = HBoxContainer.new()
	toolbar.theme = hud_theme
	ui.add_child(toolbar)
	toolbar.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	toolbar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	toolbar.offset_left = -18
	toolbar.offset_right = -18
	toolbar.offset_top = 74
	var all := Button.new()
	all.text = "Все"
	all.custom_minimum_size = Vector2(82, 50)
	all.pressed.connect(_select_all)
	toolbar.add_child(all)
	var staff_button := Button.new()
	staff_button.text="Штаб"
	staff_button.pressed.connect(func(): staff.ui_view.open(staff.last_wing))
	toolbar.add_child(staff_button)
	tools_menu = MenuButton.new()
	tools_menu.text = "Меню ▾"
	toolbar.add_child(tools_menu)
	var popup := tools_menu.get_popup()
	popup.about_to_popup.connect(_tools_items)
	popup.id_pressed.connect(_tool_chosen)
	save_menu = PopupMenu.new()
	save_menu.name = "SaveGroup"
	popup.add_child(save_menu)
	save_menu.id_pressed.connect(_tool_chosen)


func _tools_items() -> void:
	var menu := tools_menu.get_popup()
	menu.clear()
	menu.add_item("Отменить последний приказ", 1)
	if phase == 1:
		menu.add_separator("Особое")
		if city:
			menu.add_item("Ремонт объекта",42)
			menu.add_item("Вывести гарнизон",43)
		menu.add_item("Разбить лагерь", 40)
		if not city and not mapgen.open_field and not mapgen.bridge_broken:
			menu.add_item("Разобрать северный мост", 41)
	menu.add_separator("")
	menu.add_item("Выйти в главное меню", 30)


func _need_selection() -> bool:
	if selected.is_empty():
		_toast("Сначала выберите отряды: коснитесь отряда или нажмите «Обвести»")
		return true
	return false


func _tool_chosen(id: int) -> void:
	if id in [50, 51, 52]:
		staff.give(selected.duplicate(), [0, 1, -1][id - 50])
	elif id == 0:
		queue_moves = not queue_moves
		_toast("Маршрут по точкам включён: каждое касание карты добавляет точку пути" if queue_moves else "Маршрут по точкам выключен")
	elif id == 1:
		if phase != 1:
			_toast("Отменять приказы можно только во время боя")
		elif not can_undo:
			_toast("Нечего отменять")
		else:
			issue({"t": "undo"})
			orders = previous_orders.duplicate(true)
			can_undo = false
			_toast("Последний приказ отменён")
	elif id >= 10 and id < 13:
		if groups[id - 10].is_empty():
			_toast("Группа %d пока пустая. Выберите отряды и запомните их через «Запомнить выбранные»" % (id - 9))
			return
		_clear_selection()
		for uid in groups[id - 10]:
			if by_id[uid].combat_ready():
				_toggle_select(uid)
		_toast("Выбрана группа %d · %d отр." % [id - 9, selected.size()])
	elif id >= 20 and id < 23:
		if _need_selection():
			return
		groups[id - 20] = selected.duplicate()
		_toast("Группа %d запомнена · %d отр." % [id - 19, selected.size()])
	elif id == 2:
		attack_move_mode = not attack_move_mode
		_toast("Атака по пути включена: отряды в следующем приказе будут сражаться по дороге" if attack_move_mode else "Атака по пути выключена")
	elif id==42 and not _need_selection():
		repair_target=true
		_toast("Коснитесь повреждённого укрепления")
	elif id==43 and not _need_selection():
		issue({"t":"hold","ids":selected.duplicate()})
	elif id in [40, 41]:
		if phase != 1:
			_toast("Это доступно только во время боя")
		elif not _need_selection():
			issue({"t": "camp" if id == 40 else "bridge", "ids": selected.duplicate()})
			_toast("Выбранные отряды разбивают лагерь" if id == 40 else "Выбранные отряды разбирают мост")
	elif id == 30:
		_go_menu()


func _over_ui(sp: Vector2) -> bool:
	if staff and staff.ui_view:
		var v=staff.ui_view
		if (v.panel.visible and v.panel.get_global_rect().has_point(sp)) or (v.alert.visible and v.alert.get_global_rect().has_point(sp)):
			return true
	if toolbar.visible and toolbar.get_global_rect().has_point(sp):
		return true
	if (formation_panel.visible and formation_panel.get_global_rect().has_point(sp)) or (time_picker.visible and time_picker.get_global_rect().has_point(sp)):
		return true
	for button in bar.get_children():
		if button.visible and button.get_global_rect().has_point(sp):
			return true
	if officer_strip != null and officer_strip.visible:
		for chip in officer_strip.get_children():
			if chip.visible and chip.get_global_rect().has_point(sp):
				return true
	if end_box.visible:
		return true
	return false


# ---------------------------------------------------------------- ввод

func _two_dist() -> float:
	var keys: Array = touches.keys()
	if keys.size() < 2:
		return 0.0
	var a: Vector2 = touches[keys[0]]
	var b: Vector2 = touches[keys[1]]
	return a.distance_to(b)


func _set_zoom(z: float) -> void:
	_cancel_camera_motion()
	var vs: Vector2 = get_viewport_rect().size
	var zmin: float = minf(vs.x / world.x, vs.y / world.y)
	z = clampf(z, zmin, 1.8)
	cam.zoom = Vector2(z, z)


func _focus_commander() -> void:
	if phase == 2:
		return
	var chief: Squad = by_id[my_team * ARMY_SIZE + COMMANDER_SLOT]
	if chief.dead:
		return
	_clear_selection()
	if chief.combat_ready():
		_toggle_select(chief.id)
	_focus_camera(chief.position, 1.10)


func _overview() -> void:
	var view: Vector2 = get_viewport_rect().size
	_focus_camera(world * 0.5, minf(view.x / world.x, view.y / world.y))


func _focus_clash() -> void:
	var target := _closest_clash(cam.get_screen_center_position(), world.length())
	if target.is_finite():
		_focus_camera(target, 1.24)
	elif not selected.is_empty():
		_focus_camera(_selection_center(), 1.10)


func _focus_camera(target: Vector2, zoom: float) -> void:
	_cancel_camera_motion()
	camera_motion = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	camera_motion.tween_property(cam, "position", target, 0.42)
	camera_motion.tween_property(cam, "zoom", Vector2.ONE * zoom, 0.42)


func _cancel_camera_motion() -> void:
	if camera_motion != null and camera_motion.is_running():
		camera_motion.kill()


func _input(event: InputEvent) -> void:
	if _handle_ready_pointer(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch and event.pressed and _over_ui(event.position):
		_cancel_map_gesture()
		return
	if event is InputEventMouseButton and event.pressed and _over_ui(event.position):
		_cancel_map_gesture()
		return
func _handle_ready_pointer(event: InputEvent) -> bool:
	if phase != 0 or not is_instance_valid(btn_ready) or not btn_ready.visible or btn_ready.disabled:
		return false
	var pointer := -1
	var point := Vector2.ZERO
	var pressed := false
	if event is InputEventScreenTouch:
		pointer = event.index
		point = event.position
		pressed = event.pressed
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pointer = -2
		point = event.position
		pressed = event.pressed
	else:
		return false
	var inside: bool = btn_ready.get_global_rect().has_point(point)
	if pressed and inside and ready_pointer == -1:
		ready_pointer = pointer
		_cancel_map_gesture()
		return true
	if not pressed and ready_pointer == pointer:
		ready_pointer = -1
		if inside and not (event is InputEventScreenTouch and event.canceled):
			_on_ready_pressed()
		return true
	return false


func _cancel_map_gesture() -> void:
	_reset_stroke()
	touches.clear()
func _group_command(action: String) -> void:
	attack_move_mode = false
	_cancel_map_gesture()
	formation_panel.hide()
	if not selected.is_empty():
		issue({"t":action, "ids":selected.duplicate()})


func _make_formation_panel() -> void:
	formation_panel = PanelContainer.new()
	formation_panel.theme = hud_theme
	formation_panel.add_theme_stylebox_override("panel", UI.panel_box())
	ui.add_child(formation_panel)
	formation_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	formation_panel.offset_left = -375
	formation_panel.offset_top = -395
	formation_panel.offset_right = -18
	formation_panel.offset_bottom = -80
	var box := VBoxContainer.new()
	formation_panel.add_child(box)
	formation_picker = OptionButton.new()
	for title in FORMATIONS:
		formation_picker.add_item(title)
	box.add_child(formation_picker)
	formation_picker.item_selected.connect(func(index: int):
		formation_style = index
		layouts.erase(_layout_key())
		diagram.queue_redraw())
	diagram = Control.new()
	diagram.custom_minimum_size.y = 75
	box.add_child(diagram)
	diagram.draw.connect(_draw_scheme)
	pace_picker = OptionButton.new()
	for title in ["Обычный шаг", "Марш", "Бег"]:
		pace_picker.add_item(title)
	box.add_child(pace_picker)
	pace_picker.item_selected.connect(func(index: int):
		if phase == 1:
			issue({"t":"pace", "ids":selected.duplicate(), "pace":index}))
	var apply := Button.new()
	apply.text = "Принять строй"
	box.add_child(apply)
	apply.pressed.connect(func():
		if selected.is_empty():
			return
		var center := _selection_center()
		if phase == 1:
			var plan := _move_plan(center, PackedVector2Array(), Vector2.from_angle(by_id[selected[0]].rotation))
			_commit_move(plan)
		else:
			_deploy_selected(center)
		formation_panel.hide())
	var hint := Label.new()
	hint.text = "Выберите строй и темп.\nСтрой применится к следующему приказу."
	box.add_child(hint)
	formation_panel.hide()


func _draw_scheme() -> void:
	if selected.is_empty():
		return
	var points := _line_positions(world/2, Vector2.UP)
	var sample := points.size() == 1
	if sample:
		points = []
		for i in 9:
			match formation_style:
				0: points.append(Vector2(i%5, floori(i/5.0))*75)
				1: points.append(Vector2(i*75, 0))
				2: points.append(Vector2(0, i*75))
				3: points.append(Vector2((1 if i%2 else -1)*ceili(i/2.0), ceili(i/2.0))*75)
				4: points.append(Vector2(i%3, floori(i/3.0))*75)
				5: points.append(Vector2(i%3 + 0.45*(floori(i/3.0)%2), floori(i/3.0))*100)
	var low: Vector2 = points[0]
	var high := low
	for pt: Vector2 in points:
		low = low.min(pt)
		high = high.max(pt)
	var scale_by := minf(0.48, minf((diagram.size.x-16)/maxf(1, high.x-low.x), (diagram.size.y-14)/maxf(1, high.y-low.y)))
	for i in points.size():
		var center: Vector2 = diagram.size/2 + (points[i]-(low+high)/2)*scale_by
		var commander: bool = i == 4 if sample else selected[i] % ARMY_SIZE == COMMANDER_SLOT
		var color := UI.GOLD if commander else Color.LIGHT_BLUE
		diagram.draw_rect(Rect2(center-Vector2(3,3),Vector2(7,7)), color)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_A:
				if event.ctrl_pressed and phase < 2:
					_select_all()
			KEY_B:
				_focus_commander()
			KEY_M:
				_overview()
			KEY_F:
				_focus_clash()
			KEY_ESCAPE:
				_cancel_map_gesture()
				_clear_selection()
			KEY_ENTER, KEY_KP_ENTER:
				if phase == 0 and not btn_ready.disabled:
					_on_ready_pressed()
	elif event is InputEventScreenTouch:
		var e: InputEventScreenTouch = event
		if phase == 2:
			return
		if e.pressed:
			if _over_ui(e.position):
				return
			touches[e.index] = e.position
			if touches.size() == 1:
				tap_start = e.position
				tap_time = Time.get_ticks_msec()/1000.0
				gesture_origin = get_canvas_transform().affine_inverse()*e.position
				gesture_hit = _unit_at(gesture_origin)
				gesture = ""
				multi = false
			else:
				_reset_stroke()
				multi = true
				pinch_dist = _two_dist()
				pinch_zoom = cam.zoom.x
		elif touches.has(e.index):
			touches.erase(e.index)
			if not multi and not e.canceled and not _over_ui(e.position):
				gesture_tip = get_canvas_transform().affine_inverse()*e.position
				_finish_stroke(e.position)
			_reset_stroke()
			if touches.is_empty():
				multi = false
	elif event is InputEventScreenDrag:
		var e: InputEventScreenDrag = event
		if not touches.has(e.index):
			return
		touches[e.index] = e.position
		if multi:
			if touches.size() >= 2:
				if pinch_dist > 1:
					_set_zoom(pinch_zoom*_two_dist()/pinch_dist)
				cam.position -= e.relative*0.5/cam.zoom.x
			return
		gesture_tip = get_canvas_transform().affine_inverse()*e.position
		if gesture.is_empty() and tap_start.distance_to(e.position) >= 10:
			if _lasso_wanted() and phase < 2:
				gesture = "lasso"
				lasso_path = PackedVector2Array([gesture_origin])
			else:
				gesture = "pan"
		if gesture == "pan":
			cam.position -= e.relative/cam.zoom.x
		elif gesture == "lasso" and lasso_path[-1].distance_to(gesture_tip)*cam.zoom.x > 8.0:
			lasso_path.append(gesture_tip)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				rmb_down = true
				rmb_moved = false
				rmb_start = mb.position
			else:
				if rmb_down and not rmb_moved and phase == 1:
					_on_tap(mb.position, true)
				rmb_down = false
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_zoom(cam.zoom.x * 1.1)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_zoom(cam.zoom.x / 1.1)
	elif event is InputEventMouseMotion and rmb_down:
		var mm: InputEventMouseMotion = event
		if mm.position.distance_to(rmb_start) > 8.0:
			rmb_moved = true
		if rmb_moved:
			_cancel_camera_motion()
			cam.position -= mm.relative / cam.zoom.x


# Обводка: кнопкой «Обвести» (палец или мышь). На компьютере без сенсорного экрана
# левая кнопка мыши обводит всегда, а карта двигается правой кнопкой.
func _lasso_wanted() -> bool:
	return lasso_mode or not DisplayServer.is_touchscreen_available()


func _toggle_lasso() -> void:
	lasso_mode = not lasso_mode
	_cancel_map_gesture()
	if lasso_mode:
		_toast("Проведите пальцем или мышью вокруг своих отрядов")


func _reset_stroke() -> void:
	gesture = ""
	lasso_path.clear()
	gesture_path.clear()
	preview.clear()
	preview_route.clear()


func _layout_key() -> String:
	var ids := selected.duplicate()
	ids.sort()
	return str(ids)


func _stroke_preview() -> void:
	if selected.is_empty():
		return
	if gesture == "route":
		var via := gesture_path.duplicate()
		if not via.is_empty() and via[-1].distance_to(gesture_tip) < 35:
			via.remove_at(via.size()-1)
		preview = _move_plan(gesture_tip, via)
	else:
		var across := gesture_origin.direction_to(gesture_tip)
		if across.is_zero_approx():
			return
		var middle := (gesture_origin+gesture_tip)/2
		var heading := across.orthogonal()
		if heading.dot(middle-_selection_center()) < 0:
			heading = -heading
		var files := clampi(1+floori(gesture_origin.distance_to(gesture_tip)/78.0),1,selected.size())
		preview = _move_plan(middle, PackedVector2Array(), heading, files)
		preview["files"] = files
		preview["formation"] = 1
	var idx := 0
	for i in preview.pos.size():
		if preview.pos[i].distance_squared_to(preview.anchor) < preview.pos[idx].distance_squared_to(preview.anchor):
			idx = i
	var end: Vector2 = preview.pos[idx]
	var start: Vector2 = by_id[preview.ids[idx]].position
	preview_route = PackedVector2Array([start])
	var previous: Dictionary = orders.get(preview.ids[idx],{})
	if queue_moves and previous.has("pos"):
		var prior: Squad = by_id[preview.ids[idx]]
		if is_client:
			preview_route.append_array(_route_through(start,previous.pos,previous.get("via",PackedVector2Array())))
		elif prior.order_kind == 1:
			preview_route.append_array(prior.route)
	preview_route.append_array(_route_through(preview_route[-1],end,_lane_points(preview,end)))


func _finish_stroke(screen: Vector2) -> void:
	if gesture.is_empty():
		_on_tap(screen)
	elif gesture == "lasso":
		var poly := lasso_path.duplicate()
		lasso_mode = false
		if poly.size() < 4:
			return
		var area := 0.0
		for i in poly.size():
			var q: Vector2 = poly[(i + 1) % poly.size()]
			area += poly[i].x * q.y - q.x * poly[i].y
		# Тонкий мазок (почти прямая линия) выбирает отряды вдоль линии.
		var swipe: bool = absf(area) * 0.5 < 6000.0
		_clear_selection()
		for u in units:
			if u.team != my_team or not u.combat_ready() or reserves.has(u.id):
				continue
			var hit: bool = Geometry2D.is_point_in_polygon(u.position, poly)
			if not hit and swipe:
				for i in poly.size() - 1:
					if Geometry2D.get_closest_point_to_segment(u.position, poly[i], poly[i + 1]).distance_to(u.position) < 34.0:
						hit = true
						break
			if hit:
				_toggle_select(u.id)
		diagram.queue_redraw()
		_toast("Выбрано отрядов: %d" % selected.size() if not selected.is_empty() else "В контуре нет отрядов. Обведите отряды замкнутой линией")


func _unit_at(wp: Vector2) -> Squad:
	var best: Squad = null
	var banner: Squad
	var bd: float = 9999.0
	for u in units:
		if not u.combat_ready() or not u.visible:
			continue
		if not u.banner_title.is_empty() and Rect2(u.position + Vector2(-74, -137), Vector2(148, 91)).has_point(wp):
			banner = u
		var d: float = u.position.distance_to(wp)
		if d < maxf(u.radius * 1.1, 22.0/cam.zoom.x) and d < bd:
			bd = d
			best = u
	return best if best != null else banner


func _on_tap(sp: Vector2, command_only: bool = false) -> void:
	if phase == 2 or _over_ui(sp):
		return
	var wp: Vector2 = get_canvas_transform().affine_inverse() * sp
	if staff.editing>=0:
		staff.edit_at(wp)
		return
	if repair_target:
		repair_target=false
		issue({"t":"structure","ids":selected.duplicate(),"cell":City.index(wp),"repair":true})
		return
	var hit: Squad = _unit_at(wp)
	_purge_selection()
	if hit != null and hit.team == my_team and not command_only:
		_toggle_select(hit.id)
		diagram.queue_redraw()
		return
	if phase==1 and city and hit==null:
		var cell:=City.index(wp)
		if city.objects.has(cell):
			if not selected.is_empty():
				siege_preview=cell
				issue({"t":"structure","ids":selected.duplicate(),"cell":cell})
			return
	if selected.is_empty():
		return
	if phase == 0:
		if not btn_ready.disabled:
			_deploy_selected(wp)
	elif phase == 1:
		if hit != null and hit.team != my_team:
			issue({"t": "attack", "ids": selected.duplicate(), "target": hit.id})
			marker_pos = hit.position
			marker_pts = []
			marker_t = 0.6
		else:
			_order_move(wp)


func _toggle_select(id: int) -> void:
	var u: Squad = by_id[id]
	if selected.has(id):
		selected.erase(id)
		u.selected = false
	else:
		selected.append(id)
		u.selected = true


func _select_all() -> void:
	for u in units:
		if u.team == my_team and u.combat_ready() and not selected.has(u.id):
			selected.append(u.id)
			u.selected = true


func _clear_selection() -> void:
	for u in units:
		u.selected = false
	selected.clear()


func _purge_selection() -> void:
	for id in selected.duplicate():
		var u: Squad = by_id[id]
		if not u.combat_ready():
			selected.erase(id)
			u.selected = false


func _selection_center() -> Vector2:
	var center := Vector2.ZERO
	for id in selected:
		center += by_id[id].position
	return center / float(maxi(1, selected.size()))


func _line_positions(wp: Vector2, heading := Vector2.ZERO, files_override := 0) -> Array:
	var dir: Vector2 = heading if not heading.is_zero_approx() else _selection_center().direction_to(wp)
	if dir.is_zero_approx():
		dir = Vector2.RIGHT if my_team == 0 else Vector2.LEFT
	var side := dir.orthogonal()
	var ranked := selected.duplicate()
	ranked.sort_custom(func(a, b):
		var one: Squad = by_id[a]
		var two: Squad = by_id[b]
		if (one.type == Squad.TYPE_ARC) != (two.type == Squad.TYPE_ARC):
			return two.type == Squad.TYPE_ARC
		return one.position.dot(dir) > two.position.dot(dir))
	var positions: Dictionary = {}
	var custom_files := files_override if files_override > 0 else int(layouts.get(_layout_key(),0))
	if custom_files > 0:
		var files := mini(custom_files, ranked.size())
		var rows := ceili(float(ranked.size())/files)
		for i in ranked.size():
			var row := floori(float(i)/files)
			var count := mini(files, ranked.size()-row*files)
			positions[ranked[i]] = wp + side*((i%files)-(count-1)*0.5)*78 + dir*((rows-1)*0.5-row)*ROW_GAP
	elif formation_style == 2:
		var available_x: float = (world.x * 0.34 - 70.0) if phase == 0 else (world.x - 120.0)
		var limit_x: float = available_x / maxf(absf(dir.x), 0.01)
		var limit_y: float = (world.y - 120.0) / maxf(absf(dir.y), 0.01)
		var max_depth: int = 1 + floori(minf(limit_x, limit_y) / 83.0)
		var files: int = ceili(float(ranked.size()) / max_depth)
		var file_depth: int = ceili(float(ranked.size()) / files)
		for i in ranked.size():
			@warning_ignore("integer_division")
			var file: int = i / file_depth
			var offset: float = ((file_depth - 1) * 0.5 - (i % file_depth)) * 83.0
			positions[ranked[i]] = wp + dir * offset + side * (float(file) - (files - 1) * 0.5) * LINE_GAP
	elif formation_style == 4:
		var chief_id := my_team * ARMY_SIZE + COMMANDER_SLOT
		var ring := ranked.duplicate()
		if ring.has(chief_id):
			positions[chief_id] = wp
			ring.erase(chief_id)
		var corners := [Vector2(-1,-1), Vector2(1,-1), Vector2(1,1), Vector2(-1,1)]
		var radius := maxf(75, ring.size()*14.0)
		for i in ring.size():
			var t := 4.0*i/ring.size()
			var local: Vector2 = corners[int(t)].lerp(corners[(int(t)+1)%4], fmod(t,1.0))*radius
			positions[ring[i]] = wp + side*local.x + dir*local.y
	elif formation_style == 5:
		var cols := ceili(sqrt(float(ranked.size())))
		for i in ranked.size():
			var row := floori(float(i)/cols)
			positions[ranked[i]] = wp + side*((i%cols - (cols-1)*0.5)*132 + (row%2)*40) + dir*(row - (ceili(float(ranked.size())/cols)-1)*0.5)*127
	elif formation_style == 3:
		for i in ranked.size():
			var depth: int = (i + 1) >> 1
			var wing: float = 1.0 if i % 2 == 1 else -1.0
			positions[ranked[i]] = wp - dir * float(depth) * 61.0 + side * wing * float(depth) * 51.0
	else:
		var per_row: int = ceili(float(ranked.size()) * 0.5)
		if formation_style == 1:
			var horizontal: float = (world.x - 110.0) / maxf(absf(side.x), 0.01)
			var vertical: float = (world.y - 110.0) / maxf(absf(side.y), 0.01)
			per_row = mini(ranked.size(), 1 + floori(minf(horizontal, vertical) / LINE_GAP))
		var row_count: int = ceili(float(ranked.size()) / per_row)
		for row in row_count:
			var row_ids: Array = ranked.slice(row * per_row, mini((row + 1) * per_row, ranked.size()))
			row_ids.sort_custom(func(a, b): return by_id[a].position.dot(side) < by_id[b].position.dot(side))
			for i in row_ids.size():
				var across: float = (float(i) - (row_ids.size() - 1) * 0.5) * LINE_GAP
				positions[row_ids[i]] = wp + side * across + dir * ((row_count - 1) * 0.5 - row) * ROW_GAP
	var chief: int = my_team * ARMY_SIZE + COMMANDER_SLOT
	if positions.has(chief) and formation_style != 4:
		var average := Vector2.ZERO
		for position: Vector2 in positions.values():
			average += position
		average /= float(positions.size())
		var central := chief
		for id in ranked:
			if positions[id].distance_squared_to(average) < positions[central].distance_squared_to(average):
				central = id
		var chief_position: Vector2 = positions[chief]
		positions[chief] = positions[central]
		positions[central] = chief_position
		if formation_style == 3 and (positions[chief] as Vector2).distance_to(average) > LINE_GAP:
			positions[chief] = average
	var low: Vector2 = positions[selected[0]]
	var high: Vector2 = low
	for point: Vector2 in positions.values():
		low = low.min(point)
		high = high.max(point)
	var padding := Vector2(55, 55)
	var shift: Vector2 = low.max(padding) - low + high.min(world - padding) - high
	var result: Array = []
	for id in selected:
		result.append(positions[id] + shift)
	return result


func _formation_slot(point: Vector2, assigned: Array) -> Vector2:
	var candidate := mapgen.nearest_walkable(point)
	if _slot_clear(candidate, assigned):
		return candidate
	for radius in range(1, 8):
		for index in 12:
			var option := candidate + Vector2.from_angle(index * TAU / 12.0) * radius * 42.0
			if mapgen.walkable(option) and _slot_clear(option, assigned):
				return option
	return candidate


func _slot_clear(point: Vector2, assigned: Array) -> bool:
	for other: Vector2 in assigned:
		if point.distance_squared_to(other) < 65.0 * 65.0:
			return false
	return true


func _order_move(wp: Vector2, waypoints := PackedVector2Array()) -> void:
	_commit_move(_move_plan(wp, waypoints))


func _move_plan(wp: Vector2, waypoints: PackedVector2Array, fixed_heading := Vector2.ZERO, files_override := 0) -> Dictionary:
	var start := _selection_center()
	var from: Vector2 = waypoints[-1] if not waypoints.is_empty() else start
	var heading: Vector2 = fixed_heading if not fixed_heading.is_zero_approx() else from.direction_to(wp)
	if heading.is_zero_approx():
		heading = start.direction_to(wp)
	if heading.is_zero_approx():
		heading = Vector2.RIGHT if my_team == 0 else Vector2.LEFT
	var pos: Array
	if selected.size() > 1:
		pos = _line_positions(wp, heading, files_override)
	else:
		pos = [wp]
	var slots: Array = []
	for point: Vector2 in pos:
		slots.append(_formation_slot(point, slots))
	pos = slots
	return {"t": "move", "ids": selected.duplicate(), "pos": pos, "via": waypoints, "anchor": wp,
		"from": start, "heading": heading, "formation": formation_style, "attack_move": attack_move_mode}


func _commit_move(plan: Dictionary) -> void:
	plan["append"] = queue_moves
	issue(plan)
	marker_pos = plan.anchor
	marker_pts = plan.pos.duplicate()
	marker_t = 1.4


func _deploy_selected(wp: Vector2) -> void:
	var facing := Vector2.RIGHT if my_team == 0 else Vector2.LEFT
	var pos: Array = _line_positions(wp, facing) if selected.size() > 1 else [wp]
	var left: float = pos[0].x
	var right: float = left
	for point: Vector2 in pos:
		left = minf(left, point.x)
		right = maxf(right, point.x)
	var zone_left: float = _clamp_zone(my_team, Vector2.ZERO).x
	var zone_right: float = _clamp_zone(my_team, world).x
	var offset: float = maxf(0.0, zone_left - left) + minf(0.0, zone_right - right)
	for i in selected.size():
		var point: Vector2 = pos[i] + Vector2(offset, 0)
		issue({"t": "deploy", "id": selected[i], "pos": point})


func _on_ready_pressed() -> void:
	if phase != 0 or btn_ready.disabled:
		return
	_cancel_map_gesture()
	ready_pointer = -1
	_clear_selection()
	btn_ready.disabled = true
	btn_ready.release_focus()
	issue({"t": "ready"})


func _go_menu() -> void:
	Net.close()
	Net.battle = null
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


# ---------------------------------------------------------------- команды

func issue(cmd: Dictionary) -> void:
	if staff: staff.manual(cmd)
	if phase == 1 and not cmd.get("staff_order",false) and cmd.t in ["move","attack","hold","defend","pace"]:
		previous_orders = orders.duplicate(true)
		can_undo = true
	elif cmd.t == "withdraw":
		can_undo = false
	if cmd["t"] in ["hold", "defend", "withdraw","structure"]:
		for id in cmd["ids"]:
			orders.erase(id)
	if cmd["t"] == "move" or cmd["t"] == "attack":
		var ids: Array = cmd["ids"]
		next_group_id += 1
		for i in ids.size():
			if cmd["t"] == "move":
				var destination := mapgen.nearest_walkable(cmd["pos"][i])
				var via := _lane_points(cmd,destination)
				var old: Dictionary = orders.get(ids[i],{})
				if cmd.get("append",false) and old.has("pos"):
					var chain: PackedVector2Array = old.get("via",PackedVector2Array()).duplicate()
					chain.append(old.pos)
					chain.append_array(via)
					via = chain
				orders[ids[i]] = {"pos": destination, "via": via, "group": next_group_id,
					"anchor": cmd.get("anchor", destination)}
			else:
				orders[ids[i]] = {"target": cmd["target"], "group": next_group_id}
	if is_client:
		if cmd["t"] == "auto" or (cmd["t"] in ["move","attack","hold","defend","withdraw"] and not cmd.get("staff_order",false)):
			for id in cmd.get("ids",[]):
				var mirror: Squad = by_id.get(int(id)) as Squad
				if mirror != null and mirror.team == my_team:
					mirror.auto_mode = cmd.get("on", false)
		if cmd["t"] == "deploy" and phase == 0:
			_apply_cmd(my_team, cmd)
		Net.send_cmd(cmd)
	else:
		_apply_cmd(my_team, cmd)


func on_remote_cmd(cmd: Dictionary) -> void:
	_apply_cmd(1, cmd)


func _clamp_zone(team: int, p: Vector2) -> Vector2:
	if city:team=1 if team==city.defender else 0
	var x0: float = 30.0 if team == 0 else world.x * 0.66
	var x1: float = world.x * 0.34 if team == 0 else world.x - 30.0
	return Vector2(clampf(p.x, x0, x1), clampf(p.y, 30.0, world.y - 30.0))


func _apply_cmd(team: int, cmd: Dictionary) -> void:
	var t: String = cmd.get("t", "")
	if t == "ready":
		ready_flags[team] = true
		if ready_flags[0] and ready_flags[1] and phase == 0 and not is_client:
			_start_battle()
		return
	if t == "deploy":
		if phase != 0 or ready_flags[team]:
			return
		var du: Squad = by_id.get(int(cmd["id"])) as Squad
		if du == null or du.team != team:
			return
		var spot := _clamp_zone(team, cmd["pos"])
		if not mapgen.walkable(spot):
			return
		du.position = spot
		du.net_pos = du.position
		return
	if phase != 1:
		return
	if t == "undo":
		for id in undo_state[team]:
			var u: Squad = by_id[id]
			if not u.combat_ready():
				continue
			for field in ORDER_FIELDS:
				u.set(field, undo_state[team][id][field])
			if not u.route.is_empty():
				u.route = _route_through(u.position,u.route[-1],u.route.slice(0,-1))
		undo_state[team] = {}
		return
	var ids: Array = cmd.get("ids", [])
	if t == "auto":
		var on: bool = cmd.get("on", true)
		for id in ids:
			var au: Squad = by_id.get(int(id)) as Squad
			if au != null and au.team == team and au.combat_ready():
				au.auto_mode = on
				if on:
					au.hold_position = false
					au.defending = false
		return
	if t in ["move","attack","hold","defend","withdraw"] and not cmd.get("staff_order",false):
		for id in ids:
			var manual_unit: Squad = by_id.get(int(id)) as Squad
			if manual_unit != null and manual_unit.team == team:
				manual_unit.auto_mode = false
	if city and t=="structure":
		city.order(team,ids,int(cmd.get("cell",-1)),bool(cmd.get("repair",false)))
		return
	if city and t in ["move","attack","defend","hold","withdraw"]:
		for uid in ids:
			if by_id.has(uid) and by_id[uid].team==team:
				city.leave(by_id[uid])
				city.jobs.erase(uid)
	if t in ["camp","bridge"]:
		for id in ids:
			var worker: Squad = by_id.get(int(id))
			if worker == null or worker.team != team or not worker.combat_ready() or worker.engaged:
				continue
			if t == "camp":
				camps[team] = worker.position
				decor.queue_redraw()
				break
			var bridge := Vector2(mapgen._river_center(MapGen.CROSSINGS[0]),MapGen.CROSSINGS[0])
			if not city and not mapgen.open_field and worker.position.distance_to(bridge) < 200:
				_collapse_bridge()
				break
		return
	if not cmd.get("staff_order",false) and t in ["move","attack","hold","defend","pace","withdraw"]:
		undo_state[team] = {}
		for id in ids:
			var u: Squad = by_id.get(int(id))
			if u != null and u.team == team and u.combat_ready():
				var state := {}
				for field in ORDER_FIELDS:
					state[field] = u.get(field)
				undo_state[team][id] = state
	if t in ["pace", "withdraw"]:
		var front := -INF if team == 0 else INF
		if t == "withdraw":
			for id in ids:
				var member: Squad = by_id.get(int(id))
				if member != null and member.team == team and member.combat_ready():
					front = maxf(front, member.position.x) if team == 0 else minf(front, member.position.x)
		for id in ids:
			var u: Squad = by_id.get(int(id))
			if u == null or u.team != team or not u.combat_ready():
				continue
			if t == "pace":
				u.pace = clampi(int(cmd.get("pace",0)), 0, 2)
			else:
				var dx := (world.x*0.13 if team == 0 else world.x*0.87) - front
				dx = minf(dx, -40) if team == 0 else maxf(dx, 40)
				_begin_retreat(u, (u.position + Vector2(dx,0)).clamp(Vector2(20,20),world-Vector2(20,20)))
		return
	if t in ["hold", "defend"]:
		for id in ids:
			var u: Squad = by_id.get(int(id)) as Squad
			if u == null or u.team != team or not u.combat_ready():
				continue
			u.order_kind = 0
			u.hold_position = true
			u.defending = t == "defend"
			u.attack_move = false
			u.auto_order = false
			u.route.clear()
			u.resume_route.clear()
			u.march_anchor = Vector2.INF
		if team == my_team:
			for id in ids:
				orders.erase(id)
	elif t == "move":
		var pos: Array = cmd["pos"]
		var movers: Array[Squad] = []
		var distances: Array[float] = []
		var longest := 0.0
		for i in mini(ids.size(), pos.size()):
			var u: Squad = by_id.get(int(ids[i])) as Squad
			if u == null or u.team != team or not u.combat_ready():
				continue
			var destination := mapgen.nearest_walkable(pos[i])
			var prefix := u.route.duplicate() if cmd.get("append",false) and u.order_kind == 1 else PackedVector2Array()
			_march(u, destination, _lane_points(cmd, destination))
			if not prefix.is_empty():
				prefix.append_array(_route_through(prefix[-1],destination,_lane_points(cmd,destination)))
				u.route = prefix
			u.formation = clampi(int(cmd.get("formation", 0)), 0, FORMATIONS.size() - 1)
			u.attack_move = bool(cmd.get("attack_move", false))
			var heading: Vector2 = cmd.get("heading", Vector2.ZERO)
			if not heading.is_zero_approx():
				u.march_facing = heading.angle()
			var distance := 0.0
			var last: Vector2 = u.position
			for point in u.route:
				distance += last.distance_to(point)
				last = point
			movers.append(u)
			distances.append(distance)
			longest = maxf(longest, distance / u.speed_max)
		if movers.size() > 1 and longest > 0.0:
			for i in movers.size():
				movers[i].march_limit = clampf(distances[i] / longest, 12.0, movers[i].speed_max)
				movers[i].march_anchor = movers[i].order_pos
	elif t == "attack":
		var tg: Squad = by_id.get(int(cmd["target"])) as Squad
		if tg == null or tg.team == team or not tg.combat_ready() or not _known(team,tg):
			return
		for id in ids:
			var u2: Squad = by_id.get(int(id)) as Squad
			if u2 == null or u2.team != team or not u2.combat_ready():
				continue
			u2.order_kind = 2
			u2.hold_position = false
			u2.defending = false
			u2.attack_move = false
			u2.resume_route.clear()
			u2.march_anchor = Vector2.INF
			u2.auto_order = false
			u2.route_goal = Vector2.INF
			u2.repath = 0.0
			u2.order_target = tg.id


func _start_battle() -> void:
	phase = 1
	_clear_selection()
	_update_visibility()
	btn_ready.visible = false

	Snd.start_battle()
	if Net.mode == "host":
		Net.r_phase.rpc(1, -1)


func on_phase(p: int, w: int) -> void:
	phase = p
	winner = w
	if p == 1:
		_clear_selection()
		_update_visibility()
		btn_ready.visible = false

		Snd.start_battle()
	elif p == 2:
		# The reliable result also finalizes the losing army if a last snapshot was dropped.
		if is_client:
			for u in units:
				if winner == -1 or u.team != winner:
					u.set_hp(0.0)
		_show_end()


func on_disconnect() -> void:
	if phase != 2:
		phase = 2
		Snd.stop_battle()
		end_label.text = "Соперник отключился"
		end_box.visible = true


func _show_end() -> void:
	if staff:
		staff.finish(winner)
		staff.ui_view.close()
	phase = 2
	end_label.text = "НИЧЬЯ" if winner == -1 else ("ПОБЕДА!" if winner == my_team else "ПОРАЖЕНИЕ")
	end_box.visible = true
	Snd.stop_battle()


# ---------------------------------------------------------------- цикл

func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	var pan := Vector2(
		float(Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_LEFT)),
		float(Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_UP))
	)
	if not pan.is_zero_approx():
		_cancel_camera_motion()
	cam.position += pan.normalized() * 520.0 * delta / cam.zoom.x
	cam.position = cam.position.clamp(Vector2.ZERO, world)
	_update_orders(delta)
	var has_group := not selected.is_empty() and phase < 2
	for button in command_buttons:
		button.visible = has_group and (phase == 1 or button.text == "Строй")
	if not has_group:
		formation_panel.hide()
	lasso_button.visible = phase < 2
	lasso_button.set_pressed_no_signal(lasso_mode)
	auto_button.visible = phase == 1
	auto_button.set_pressed_no_signal(_auto_active())
	_update_officer_strip()

	toolbar.visible = phase < 2

	time_picker.visible = phase == 1 and Net.mode == "solo"
	preview_wait -= delta
	var elapsed := delta * (sim_rate if Net.mode == "solo" else 1.0)
	while elapsed > 0.00001 and phase == 1 and not (Net.mode=="solo" and staff.on_pause()):
		var tick := minf(0.04, elapsed)
		_tick_battle(tick)
		elapsed -= tick
	if phase==2:
		_update_visuals(delta,true)
	if marker_t > 0.0:
		marker_t -= delta
	fx_node.queue_redraw()
	_update_status()


func _tick_battle(delta: float) -> void:
	staff.tick(delta)
	if phase == 1 and not is_client:
		battle_time += delta
		_sim(delta)
		auto_timer -= delta
		if auto_timer <= 0.0:
			auto_timer = 1.0
			_auto_think()
		if Net.mode == "solo":
			bot_timer -= delta
			if bot_timer <= 0.0:
				bot_timer = [2.0, 1.0, 0.7][Net.difficulty]
				_bot_think()
		elif Net.mode == "host":
			snap_timer -= delta
			if snap_timer <= 0.0:
				snap_timer = 0.07
				_send_snapshot()
	_update_visuals(delta,phase!=1)
	_update_arrows(delta)
	if phase == 1:
		_update_combat_audio(delta)


func _update_visuals(dt:float,settling:bool) -> void:
	var gain:float=GraphicsOptions.GAIN[animation_level]
	for u in units:
		if u.visible or u.sway>0:
			var contacts:=u.net_contacts if is_client else u.touching.size()
			u.advance_pose(dt,contacts,gain,settling)
	for i in range(dust.size()-1,-1,-1):
		dust[i].age+=dt
		if dust[i].age>=0.68: dust.remove_at(i)
	if settling or gain==0 or weather in [1,4]: return
	dust_timer-=dt
	if dust_timer>0: return
	dust_timer=0.07
	var limit:int=GraphicsOptions.DUST_LIMIT[animation_level]
	for i in units.size():
		if dust.size()>=limit: break
		dust_cursor=(dust_cursor+1)%units.size()
		var u:Squad=units[dust_cursor]
		if not u.visible or u.dead or (u.net_speed if is_client else u.cur_speed)<16: continue
		var ground:=mapgen.type_at(u.position)
		if ground not in [MapGen.T_GRASS,MapGen.T_ROAD] or mapgen.river_pass(u.position): continue
		var tail:Vector2=u.position-Vector2.from_angle(u.rotation)*(u.radius*0.76)
		dust.append({"pos":tail,"age":0.0,"side":sin(float(u.id)+battle_time)})
		break


func _update_combat_audio(delta: float) -> void:
	sfx_timer -= delta
	if sfx_timer > 0.0 or not Snd.enabled:
		return
	sfx_timer = 0.43
	var center: Vector2 = cam.get_screen_center_position()
	var nearest := _closest_clash(center)
	if nearest.is_finite():
		Snd.play_clash(nearest, cam.zoom.x)


func _closest_clash(center: Vector2, radius: float = 760.0) -> Vector2:
	var best := Vector2.INF
	var distance: float = radius * radius
	for i in ARMY_SIZE:
		var a: Squad = units[i]
		if not a.combat_ready() or a.position.distance_squared_to(center) > (radius + 80.0) * (radius + 80.0):
			continue
		for j in range(ARMY_SIZE, units.size()):
			var b: Squad = units[j]
			if not _known(my_team,a) or not _known(my_team,b) or not b.combat_ready() or a.position.distance_to(b.position) > a.radius + b.radius + 12.0:
				continue
			var contact: Vector2 = a.position.lerp(b.position, 0.5)
			var gap: float = contact.distance_squared_to(center)
			if gap < distance and mapgen.clear_segment(a.position, b.position):
				distance = gap
				best = contact
	return best


func _selection_text() -> String:
	if gesture == "line" and preview.has("files"):
		return "Отряды %d · Ширина %d · Ряды %d" % [selected.size(),preview.files,ceili(float(selected.size())/preview.files)]
	if selected.is_empty():
		return "Выберите отряд, затем коснитесь своей половины и нажмите «Готов»" if phase == 0 else ""
	var counts := [0,0,0,0,0,0,0,0,0]
	for id in selected:
		var u: Squad = by_id[id]
		if not u.dead:
			counts[u.type] += 1
	var text := PackedStringArray()
	for type in counts.size():
		if counts[type] > 0:
			text.append("%s ×%d" % [Squad.STATS[type]["name"], counts[type]])
	if phase == 1:
		var totals := Vector3.ZERO
		for id in selected:
			var u: Squad = by_id[id]
			totals += Vector3(u.morale, u.stamina, u.rations)
		totals /= selected.size()
		return "Выбрано %d · %s\nДух %d%%  ·  Силы %d%%" % [selected.size(), ", ".join(text), roundi(totals.x), roundi(totals.y)]
	return ", ".join(text)


func _update_status() -> void:
	_refresh_tools_title()
	var lines := PackedStringArray()
	if phase == 0:
		stat_row.visible = false
		if btn_ready.disabled:
			lines.append("Ожидание соперника...")
		else:
			lines.append("%s  ·  Расстановка" % ["Город у реки" if city else MapGen.NAMES[clampi(Net.map_id, 0, MapGen.NAMES.size() - 1)]])
			lines.append(_selection_text())
	elif phase == 1:
		var own := 0
		var enemy := 0
		var retreating := 0
		for u in units:
			if u.dead:
				continue
			if u.team == my_team:
				own += int(u.combat_ready())
				retreating += int(not u.combat_ready())
			else:
				enemy += int(u.combat_ready() and _known(my_team, u))
		stat_row.visible = true
		stat_own.text = str(own)
		stat_enemy.text = str(enemy)
		stat_retreat.text = str(retreating)
		stat_retreat.get_parent().visible = retreating > 0
		var sel := _selection_text()
		if sel != "":
			lines.append(sel)
		if scenario==10 and Net.sandbox_limit!=1:
			lines.append(["Разгром армии","","Осталось %d с"%maxi(0,int(Net.rules.get("seconds",180))-int(battle_time)),"Удержание точки · %d/20"%int(objective_time)][Net.sandbox_limit])
		elif city:
			lines.append("%s · захват %d/10" % ["Удерживайте цитадель" if my_team == city.defender else "Захватите цитадель", int(city.held)])
		elif scenario == 7:
			lines.append("Выживание · до конца %d с" % maxi(0, 120 - int(battle_time)))
		elif scenario == 8:
			lines.append("Подкрепление · " + ("прибытие через %d с" % maxi(0, 40 - int(battle_time)) if battle_time < 40 else "соберите колонну у командира"))
		elif scenario==11:
			lines.append("Гастингс · удержите высоту %d/20"%int(objective_time))
		elif scenario == 9:
			lines.append("Стамфорд-Бридж · удерживайте переправу %d/20" % int(objective_time))
		if scenario == 1:
			var side: String = "вы" if objective_owner == 0 else ("враг" if objective_owner == 1 else "спорно")
			lines.append("Переправы · %s · %.0f / %.0f с" % [side, objective_time, HOLD_TIME])
		elif scenario == 3:
			lines.append("Удерживайте замок · %.0f / 20 с" % objective_time)
		elif scenario == 2:
			lines.append("Доведите командира до зоны в тылу")
	else:
		stat_row.visible = false
		lines.append(MapGen.NAMES[clampi(Net.map_id, 0, MapGen.NAMES.size() - 1)])
	status.text = "\n".join(lines)
	status.visible = status.text != ""


func _sim(delta: float) -> void:
	for id in reserves.keys():
		if battle_time>=reserves[id]:
			var arrival:Squad=by_id[id]
			arrival.dead=false
			arrival.show()
			arrival.set_process(true)
			arrival.self_modulate.a=1
			arrival.position=mapgen.nearest_walkable(Vector2(100,230+70*(id%8)) if scenario==8 else _default_pos(arrival.team,id%24))
			reserves.erase(id)
	if city:city.tick(delta)
	intel_timer -= delta
	if intel_timer <= 0:
		_update_visibility()
		intel_timer = 0.20
	var occupier := _zone_owner(fort)
	if occupier != siege_team:
		siege = 0
		siege_team = occupier
	if not city and occupier >= 0 and occupier != fort_owner:
		siege += delta
		if siege >= 8:
			fort_owner = occupier
			siege = 0
			decor.queue_redraw()
	for i in HAMLETS.size():
		supplied_by[i] = _zone_owner(HAMLETS[i])
	for u in units:
		if u.dead:
			continue
		if u.combat_ready():
			_condition(u, delta)
			if u.combat_ready() and (not city or not city.advance(u,delta)):
				_think(u, delta)
		else:
			_update_retreat(u, delta)
	_contacts(delta)
	_update_objectives(delta)
	if phase == 1:
		_check_end()


func _condition(u: Squad, delta: float) -> void:
	u.reveal = maxf(0,u.reveal-delta)
	var moving := u.cur_speed > 2.0
	var resting: bool = camps[u.team].is_finite() and u.position.distance_to(camps[u.team]) < 110 and not moving and not u.engaged
	var supplied := false
	for i in HAMLETS.size():
		if not city and supplied_by[i] == u.team and u.position.distance_squared_to(HAMLETS[i]) < 160.0*160.0:
			supplied = true
	if supplied:
		u.ammo = minf(20,u.ammo + delta*0.6)
	var use := 0.16 + (0.22 if moving else 0.0) + (0.4 if u.engaged else 0.0)
	u.rations = clampf(u.rations + (4.0 if supplied else -use)*delta, 0, 100)
	var fatigue := 2.4 if not moving else -float([0.12, 0.75, 2.0][u.pace])
	if not moving and (supplied or resting):
		fatigue += 2.4
	if moving and weather == 4:
		fatigue -= 0.75
	if u.engaged:
		fatigue = -1.4
	if u.rations < 15 and fatigue > 0:
		fatigue *= 0.3
	u.stamina = clampf(u.stamina + fatigue*delta, 0, 100)
	var chief: Squad = by_id[u.team*ARMY_SIZE+COMMANDER_SLOT]
	var led := chief.combat_ready() and chief.position.distance_squared_to(u.position) < 300.0*300.0
	var target := 34.0 + 42.0*u.hp/u.max_hp + 0.17*u.stamina + (12.0 if led else 0.0)
	if u.engaged:
		target -= 15.0 + minf(18.0, maxf(0, u.touching.size()-1)*8.0)
	if u.rations < 15:
		target -= 13.0
	u.morale = move_toward(u.morale, clampf(target,0,100), delta*(1.4 if led else 1.0))
	if u.rations <= 0.01:
		u.starvation += delta
		if u.starvation >= 8:
			u.starvation = 0
			deserted[u.team] += 3
			u.set_hp(maxf(1,u.hp-u.max_hp*0.02))
			if u.hp <= u.max_hp*ROUT_THRESHOLD:
				_begin_retreat(u)
				return
	if u.morale <= 23:
		if u.touching.size() >= 2 and not led:
			prisoners[1-u.team] += ceili(150*u.hp/u.max_hp)
			u.set_hp(0)
		else:
			_begin_retreat(u)


func _nearest_enemy(u: Squad, maxd: float, needs_shot: bool = false) -> Squad:
	var best: Squad = null
	var bd: float = maxd
	for e in units:
		if not e.combat_ready() or e.team == u.team or not _known(u.team,e):
			continue
		var d: float = e.position.distance_to(u.position)
		if d < bd and (not needs_shot or mapgen.clear_shot(u.position, e.position)):
			bd = d
			best = e
	return best


func _march(u: Squad, destination: Vector2, via := PackedVector2Array()) -> void:
	u.order_kind = 1
	u.auto_order = false
	u.hold_position = false
	u.defending = false
	u.attack_move = false
	u.resume_route.clear()
	u.march_limit = 0.0
	u.march_facing = INF
	u.march_anchor = Vector2.INF
	u.march_check = 0.0
	u.march_checkpoint = u.position
	u.order_pos = mapgen.nearest_walkable(destination)
	u.route_goal = u.order_pos
	if city and u.type in [5,8]:
		u.route.clear()
		var from:=u.position
		var stops:=via.duplicate()
		stops.append(u.order_pos)
		for point in stops:
			var leg:=city.heavy_route(from,point)
			if leg.is_empty():
				u.route.clear()
				break
			u.route.append_array(leg)
			from=leg[-1]
	else:
		u.route = _route_through(u.position, u.order_pos, via)


func _lane_points(cmd: Dictionary, end: Vector2) -> PackedVector2Array:
	var via: PackedVector2Array = cmd.get("via", PackedVector2Array())
	var anchor: Vector2 = cmd.get("anchor", end)
	var heading: Vector2 = cmd.get("heading", Vector2.RIGHT)
	var origin: Vector2 = cmd.get("from", anchor)
	var offset: Vector2 = (end - anchor).rotated(-heading.angle()).limit_length(510.0)
	var lane := PackedVector2Array()
	var count := mini(via.size(), MANEUVER_LIMIT)
	for i in count:
		var point: Vector2 = via[i]
		if not point.is_finite():
			continue
		var prior: Vector2 = origin if i == 0 else via[i - 1]
		var after: Vector2 = anchor if i + 1 == count else via[i + 1]
		var tangent: Vector2 = prior.direction_to(after)
		if tangent.is_zero_approx() or not tangent.is_finite():
			tangent = heading
		var spread: Vector2 = offset.rotated(tangent.angle())
		for scale in [1.0, 0.66, 0.33, 0.0]:
			var candidate: Vector2 = point + spread * scale
			if mapgen.walkable(candidate) and mapgen.clear_segment(mapgen.nearest_walkable(point), candidate):
				lane.append(candidate)
				break
	return lane


func _route_through(start: Vector2, destination: Vector2, via: PackedVector2Array) -> PackedVector2Array:
	var route := PackedVector2Array()
	var points := via.duplicate()
	points.append(destination)
	for point in points:
		if not point.is_finite():
			continue
		var leg := mapgen.path(start, point)
		if not leg.is_empty():
			route.append_array(leg)
			start = leg[-1]
	return route


func _think(u: Squad, delta: float) -> void:
	u.shoot_range = float(Squad.STATS[u.type].range) * (1.25 if mapgen.type_at(u.position)==MapGen.T_HILL else 1.0)
	u.fire_cd = maxf(0.0, u.fire_cd - delta)
	u.repath -= delta
	var tgt: Squad = null
	if u.order_kind == 1 and u.attack_move:
		var enemy := _nearest_enemy(u, u.shoot_range if u.type == Squad.TYPE_ARC else 150.0, u.type == Squad.TYPE_ARC)
		if enemy != null:
			u.resume_route = u.route.duplicate()
			_bot_attack(u, enemy)
			u.auto_order = true
	if u.order_kind == 2:
		tgt = by_id.get(u.order_target) as Squad
		if tgt == null or not tgt.combat_ready() or not _known(u.team,tgt) or (u.auto_order and u.position.distance_to(tgt.position) > PURSUIT_RADIUS + 95.0):
			u.order_kind = 0
			u.route.clear()
			tgt = null
			if not u.resume_route.is_empty():
				u.route = _route_through(u.position, u.order_pos, u.resume_route)
				u.resume_route.clear()
				u.order_kind = 1
	if u.order_kind == 0 and not u.hold_position:
		var seek: float = u.shoot_range if u.type == Squad.TYPE_ARC else PURSUIT_RADIUS
		tgt = _nearest_enemy(u, seek)
		if tgt != null:
			_bot_attack(u, tgt)
			u.auto_order = true
		elif u.march_anchor.is_finite() and u.position.distance_to(u.march_anchor) > 15.0:
			u.order_kind = 1
			u.route = mapgen.path(u.position, u.march_anchor)
	if u.order_kind == 1 and u.march_anchor.is_finite():
		_check_march_progress(u, delta)

	var in_reach := false
	if tgt != null:
		var stop: float = u.shoot_range * 0.85 if u.type in [Squad.TYPE_ARC,6] else u.radius + tgt.radius + 1.0
		var gap: float = u.position.distance_to(tgt.position)
		if gap <= stop:
			in_reach = mapgen.clear_shot(u.position, tgt.position) if u.type in [Squad.TYPE_ARC,6] else mapgen.clear_segment(u.position, tgt.position)
		if in_reach:
			u.rotation = lerp_angle(u.rotation, (tgt.position - u.position).angle(), delta * 3.5)
		elif u.repath <= 0.0 and (u.route.is_empty() or u.route_goal.distance_to(tgt.position) > 24.0):
			u.route_goal = tgt.position
			u.route = mapgen.path(u.position, tgt.position)
			u.repath = 0.65

	while not u.route.is_empty() and u.position.distance_to(u.route[0]) < 7.0:
		if u.route.size() > 1 and not mapgen.clear_segment(u.position, u.route[1]):
			if u.position.distance_squared_to(u.route[0]) > 0.04:
				break
		u.route.remove_at(0)
	if u.order_kind == 1 and u.route.is_empty():
		u.order_kind = 0

	var moving: bool = u.order_kind != 0 and not in_reach and not u.route.is_empty()
	if moving and u.engaged and u.type != Squad.TYPE_ARC:
		# A formation pins the enemy in melee instead of sliding through it.
		moving = u.order_kind == 1
	var speed: float = 0.0
	if moving:
		var goal: Vector2 = u.route[0]
		var dir: Vector2 = u.position.direction_to(goal)
		var march_speed: float = u.march_limit if u.order_kind == 1 and u.march_limit > 0 else u.speed_max
		var terrain: int = mapgen.type_at(u.position)
		speed = march_speed * mapgen.speed_mult(terrain, u.type) * lerpf(0.64, 1.0, u.stamina/100.0)
		if weather == 1:
			speed *= 0.82
		if mapgen.river_pass(u.position) and not city:
			speed *= 0.57
			u.march_limit = 0
		if u.type == Squad.TYPE_HORSE and terrain == MapGen.T_FOREST:
			speed *= 0.65
		speed *= lerpf(1.0, float([1.0,1.23,1.58][u.pace]), minf(1.0, u.stamina/20.0))
		if u.order_kind == 1 and u.formation == 2 and terrain == MapGen.T_ROAD:
			speed *= 1.14
		if u.engaged:
			speed *= 0.33
		var before := u.position
		_steer(u,goal,speed,delta,u.route.size()==1)
		if terrain == MapGen.T_HILL:
			u.stamina=maxf(0,u.stamina-4.0*maxf(0,mapgen._ridge(before)-mapgen._ridge(u.position)))
	else:
		_steer(u,u.position,0.0,delta,true)
		if u.order_kind == 0 and is_finite(u.march_facing):
			u.rotation = lerp_angle(u.rotation, u.march_facing, minf(1.0, delta * 4.0))

	if u.type in [Squad.TYPE_ARC,6] and not moving and u.fire_cd <= 0.0:
		var victim: Squad = _nearest_enemy(u, u.shoot_range, true)
		if victim != null and not u.engaged and (u.ammo >= 1 or u.type==6):
			u.ammo=maxf(0,u.ammo-1)
			u.reveal = 4
			u.rotation = lerp_angle(u.rotation, (victim.position - u.position).angle(), minf(1.0, delta * 5.0))
			u.fire_cd = 2.1 / lerpf(0.72, 1.0, u.stamina/100.0)
			var dmg: float = 6.0 * (0.25 + 0.75 * u.hp / u.max_hp)
			if u.type!=6 or not city:_spawn_arrow(u.position,victim.position,victim.id,dmg*2.2 if u.type==6 else dmg)
			if u.type==6:
				u.fire_cd=4.2
				if city:city.bolts.append({"a":u.position,"b":victim.position,"age":0.0,"area":true,"team":u.team})


func _steer(u:Squad,goal:Vector2,speed:float,dt:float,arriving:bool) -> void:
	var direction:=u.position.direction_to(goal)
	var distance:=u.position.distance_to(goal)
	var acceleration:=u.speed_max*1.9
	var braking:=acceleration*1.4
	if arriving:
		speed=minf(speed,sqrt(2.0*braking*distance))
	var desired:=direction*speed
	var velocity:=u.velocity.move_toward(desired,(braking if speed<u.cur_speed else acceleration)*dt)
	var step:=velocity*dt
	if speed>0 and step.length()>=distance and direction.dot(velocity.normalized())>0.85:
		step=goal-u.position
	var next:=u.position+step
	if city and u.type in [5,8] and not city.wide_clear(next):
		step=Vector2.ZERO
	elif city and city.docks.has(City.index(next)) and (u.team==city.defender or u.type not in [0,1,2,3]):
		step=Vector2.ZERO
	elif not mapgen.clear_segment(u.position,next):
		# Follow the validated navigation segment when the smoothed arc would clip terrain.
		step=direction*minf(distance,step.length())
		next=u.position+step
		if not mapgen.clear_segment(u.position,next):
			step=Vector2.ZERO
			if not u.route.is_empty():
				var leg:=mapgen.path(u.position,goal)
				if not leg.is_empty():
					leg.append_array(u.route.slice(1))
					u.route=leg
	elif speed>0 and _blocked_step(u,next):
		step=Vector2.ZERO
		if not u.engaged:
			for side in [u.pass_side,-u.pass_side]:
				var tangent:Vector2=(direction*0.25+direction.orthogonal()*side).normalized()
				var slide:=tangent*minf(speed*0.58,maxf(3,u.cur_speed+acceleration*dt))*dt
				if mapgen.clear_segment(u.position,u.position+slide) and not _blocked_step(u,u.position+slide):
					step=slide
					u.pass_side=side
					break
	if not step.is_zero_approx() and not _blocked_step(u,u.position+step):
		u.position+=step
		u.velocity=step/maxf(dt,0.00001)
		u.rotation=rotate_toward(u.rotation,u.velocity.angle(),dt*3.1)
	else:
		u.velocity=Vector2.ZERO
	u.cur_speed=u.velocity.length()


func _check_march_progress(u: Squad, delta: float) -> void:
	u.march_check += delta
	if u.march_check < 1.65:
		return
	if not u.engaged and u.position.distance_to(u.march_checkpoint) < 15.0 and not u.route.is_empty():
		# Skip a clogged intermediate point while preserving the final formation slot.
		var target_index: int = mini(1, u.route.size() - 1)
		var detour := mapgen.path(u.position, u.route[target_index])
		if not detour.is_empty():
			detour.append_array(u.route.slice(target_index + 1))
			u.route = detour
	u.march_check = 0.0
	u.march_checkpoint = u.position


func _blocked_step(u: Squad, next: Vector2) -> bool:
	for other in units:
		if other == u or other.dead:
			continue
		var limit := (u.radius + other.radius) * (0.83 if other.team == u.team else 0.96)
		var gap := next.distance_squared_to(other.position)
		if gap < limit*limit and gap < u.position.distance_squared_to(other.position):
			return true
	return false


func _flank(att: Squad, tg: Squad) -> float:
	var fwd: Vector2 = Vector2.RIGHT.rotated(tg.rotation)
	var to_att: Vector2 = (att.position - tg.position).normalized()
	var dot: float = fwd.dot(to_att)
	if dot < -0.4:
		return 1.22
	if dot < 0.4:
		return 1.10
	return 1.0


func _apply_damage(t: Squad, amount: float) -> void:
	if not t.combat_ready():
		return
	var mult: float = mapgen.def_mult(mapgen.type_at(t.position))
	if city:mult*=city.damage_bonus(t)
	if t.team == fort_owner and t.position.distance_to(fort) < 105:
		mult *= 0.70
	if t.type in [Squad.TYPE_INF,Squad.TYPE_HEAVY]:
		for village: Vector2 in HAMLETS:
			if t.position.distance_to(village) < 90:
				mult *= 0.82
				break
	if t.type == Squad.TYPE_HEAVY:
		mult *= 0.80
	if t.type == Squad.TYPE_ARC and t.formation == 0:
		for guard in units:
			if guard.team == t.team and guard.type != Squad.TYPE_ARC and guard.combat_ready() and guard.position.distance_squared_to(t.position) < 114.0 * 114.0:
				mult *= 0.86
				break
	if t.defending:
		mult *= 0.88
	t.morale = maxf(0, t.morale - amount*mult/t.max_hp*72.0)
	var hp_after: float = t.hp - amount * mult
	if hp_after > t.max_hp * ROUT_THRESHOLD:
		t.set_hp(hp_after)
		return
	t.set_hp(maxf(t.max_hp * 0.06, hp_after))
	_begin_retreat(t)


func _begin_retreat(t: Squad, rally := Vector2.INF) -> void:
	if city:city.leave(t)
	t.battle_state = Squad.RETREATING
	t.selected = false
	t.engaged = false
	t.touching.clear()
	t.order_kind = 0
	t.cur_speed = minf(t.cur_speed, t.speed_max * 0.82)
	t.auto_order = false
	_purge_selection()
	t.march_anchor = Vector2.INF
	var side: float = world.x * (0.93 if (t.team==city.defender if city else t.team==1) else 0.07)
	var home: Vector2 = _default_pos(t.team, t.id % ARMY_SIZE)
	t.order_pos = mapgen.nearest_walkable(rally if rally.is_finite() else Vector2(side, home.y))
	t.route = mapgen.path(t.position, t.order_pos)


func _update_retreat(u: Squad, delta: float) -> void:
	if u.route.is_empty():
		u.set_hp(0.0)
		return
	var goal: Vector2 = u.route[0]
	var speed:=u.speed_max*0.72*mapgen.speed_mult(mapgen.type_at(u.position),u.type)
	_steer(u,goal,speed,delta,u.route.size()==1)
	if u.position.distance_to(goal)<1.5:
		u.route.remove_at(0)


func _contacts(delta: float) -> void:
	var n: int = units.size()
	var pressure: Dictionary = {}
	for u in units:
		u.engaged = false
		u.touching.clear()
	for i in n:
		var a: Squad = units[i]
		if a.dead or a.inside>=0:
			continue
		for j in range(i + 1, n):
			var b: Squad = units[j]
			if b.dead or b.inside>=0:
				continue
			var d: Vector2 = b.position - a.position
			var dist: float = d.length()
			if dist < 0.01:
				d = Vector2(1.0, 0.0)
				dist = 1.0
			var mind: float = a.radius + b.radius
			if a.combat_ready() and b.combat_ready() and dist < mind + 5.0 and a.team != b.team and mapgen.clear_segment(a.position, b.position):
				a.touching.append(b)
				b.touching.append(a)
				var force_delta: float = _formation_force(a) - _formation_force(b)
				var shift: Vector2 = d.normalized() * clampf(force_delta * 8.0, -9.0, 9.0)
				pressure[a.id] = pressure.get(a.id, Vector2.ZERO) + shift
				pressure[b.id] = pressure.get(b.id, Vector2.ZERO) + shift
			if dist < mind:
				var nrm: Vector2 = d / dist
				var total: float = minf((mind - dist) * 0.56, 34.0 * delta)
				var wa: float = b.mass / (a.mass + b.mass)
				if a.team == b.team:
					var planted_a: bool = a.march_anchor.is_finite() and a.order_kind == 0
					var planted_b: bool = b.march_anchor.is_finite() and b.order_kind == 0
					if planted_a != planted_b:
						wa = 0.16 if planted_a else 0.84
				var next_a: Vector2 = a.position - nrm * total * wa
				var next_b: Vector2 = b.position + nrm * total * (1.0 - wa)
				if mapgen.walkable(next_a):
					a.position = next_a
				if mapgen.walkable(next_b):
					b.position = next_b
	for id in pressure:
		var u: Squad = by_id[id]
		var step: Vector2 = (pressure[id] as Vector2).limit_length(9.0) * delta
		if mapgen.walkable(u.position + step):
			u.position += step
	var damage: Dictionary = {}
	for u in units:
		if u.dead or u.touching.is_empty():
			continue
		u.engaged = true
		var tg: Squad = null
		var best: float = 99999.0
		for e in u.touching:
			var dd: float = e.position.distance_to(u.position)
			if dd < best:
				best = dd
				tg = e
		if tg == null or tg.dead:
			continue
		u.reveal = 4
		if u.order_kind != 1:
			u.rotation = lerp_angle(u.rotation, (tg.position - u.position).angle(), minf(delta * 2.8, 1.0))
		var amt: float = u.dps * delta * _flank(u, tg) * (0.23 + 0.77 * u.hp / u.max_hp)
		if u.type == Squad.TYPE_HORSE:
			amt *= 0.62 if mapgen.type_at(u.position)==MapGen.T_FOREST else (1.24 if mapgen.type_at(u.position)==MapGen.T_GRASS else 1.0)
		amt *= lerpf(0.68, 1.0, u.stamina/100.0) * lerpf(0.80, 1.0, u.morale/100.0)
		damage[tg.id] = float(damage.get(tg.id, 0.0)) + amt
	for id in damage:
		_apply_damage(by_id[id], damage[id])


func _formation_force(u: Squad) -> float:
	if mapgen.river_pass(u.position) and not city:
		return u.mass*0.55
	var force: float = u.mass * (0.30 + 0.70 * u.hp / u.max_hp)
	if u.formation == 3 and u.order_kind == 2:
		for ally in units:
			if ally != u and ally.team == u.team and ally.formation == 3 and ally.combat_ready() and ally.position.distance_squared_to(u.position) < 124.0 * 124.0:
				return force * 1.18
	if u.formation == 1 and u.hold_position:
		return force * 1.16
	return force


func _zone_owner(center: Vector2) -> int:
	var owner := -1
	for u in units:
		if not u.combat_ready() or u.position.distance_squared_to(center) > OBJECTIVE_RADIUS * OBJECTIVE_RADIUS:
			continue
		if owner == -1:
			owner = u.team
		elif owner != u.team:
			return -1
	return owner


func _update_objectives(delta: float) -> void:
	if scenario==10 and Net.sandbox_limit==3:
		var owner:=_zone_owner(objective_points[0])
		objective_time=objective_time+delta if owner>=0 and owner==objective_owner else 0.0
		objective_owner=owner
		if objective_time>=20:_finish_objective(owner)
		elif battle_time>=float(Net.rules.get("seconds",180)):_finish_objective(city.defender)
		return
	if city:
		if city.held>=10 and (scenario!=10 or Net.sandbox_limit==1):_finish_objective(1-city.defender)
		elif battle_time>=float(Net.rules.get("seconds",180)) and (scenario!=10 or Net.sandbox_limit==2):_finish_objective(city.defender if Net.sandbox_limit!=2 or scenario!=10 else int(fort_owner))
		return
	if scenario in [9,11]:
		objective_time=objective_time+delta if _zone_owner(objective_points[0])==0 else 0.0
		if objective_time>=20:_finish_objective(0)
		elif battle_time>=180:_finish_objective(1)
		return
	if scenario==7 and battle_time>=120:_finish_objective(0);return
	if scenario==8 and battle_time>=40:
		var joined:=false
		for i in range(12,20):
			if units[i].combat_ready() and units[23].combat_ready() and units[i].position.distance_to(units[23].position)<170:joined=true
		if joined:objective_time+=delta
		else:objective_time=0
		if objective_time>=10:_finish_objective(0)
		elif battle_time>=155:_finish_objective(1)
		return
	if scenario == 3:
		if fort_owner >= 0 and fort_owner == _zone_owner(fort):
			objective_time += delta
			if objective_time >= 20:
				_finish_objective(fort_owner)
		else:
			objective_time = 0
	elif scenario == 1:
		var owner := _zone_owner(objective_points[0])
		if owner != _zone_owner(objective_points[1]):
			owner = -1
		if owner != objective_owner:
			objective_time = 0.0
			objective_owner = owner
		if owner >= 0:
			objective_time += delta
			if objective_time >= HOLD_TIME:
				_finish_objective(owner)
	elif scenario == 2:
		var chief: Squad = by_id[COMMANDER_SLOT]
		if not chief.combat_ready():
			_finish_objective(1)
		elif chief.position.distance_squared_to(objective_points[0]) <= OBJECTIVE_RADIUS * OBJECTIVE_RADIUS:
			_finish_objective(0)


func _finish_objective(team: int) -> void:
	if phase!=1:return
	if Net.mode=="host":Net.r_phase.rpc(2,team)
	winner = team
	_show_end()


func _draw_objectives() -> void:
	for i in objective_points.size():
		var center: Vector2 = objective_points[i]
		var owner: int = _zone_owner(center) if scenario == 1 and intel.visible[my_team][intel.index(center)] else -1
		var tint: Color = Color("#ffe4a2") if owner == -1 else Squad.TEAM_COL[owner].lightened(0.52)
		fx_node.draw_circle(center, OBJECTIVE_RADIUS, Color(tint, 0.15))
		fx_node.draw_arc(center, OBJECTIVE_RADIUS, 0.0, TAU, 44, tint, 3.3, true)
		var label: String = ("Северная переправа" if i == 0 else "Южный брод") if scenario == 1 else ("Стамфорд-Бридж" if scenario==9 else ("Высота" if scenario==11 else ("Цель" if scenario==10 else "Эвакуация")))
		var font: Font = Squad.BANNER_FONT
		var width: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		var label_pos := center + Vector2(-width * 0.5, -OBJECTIVE_RADIUS - 8.0)
		fx_node.draw_string_outline(font, label_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 5, Color("#292418"))
		fx_node.draw_string(font, label_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, tint)


func _check_end() -> void:
	var a0: int = 0
	var a1: int = 0
	for u in units:
		if not u.dead or reserves.has(u.id):
			if u.team == 0:
				a0 += 1
			else:
				a1 += 1
	if a0 == 0 or a1 == 0:
		winner = -1 if a0 == a1 else (1 if a0 == 0 else 0)
		phase = 2
		_show_end()
		if Net.mode == "host":
			Net.r_phase.rpc(2, winner)


# ---------------------------------------------------------------- стрелы и эффекты

func _spawn_arrow(a: Vector2, b: Vector2, tid: int, dmg: float) -> void:
	_add_arrow(a, b, tid, dmg, true)
	if Net.mode == "host" and intel.visible[1][intel.index(a)]:
		Net.r_fx.rpc(FX_ARROW, a, b)


func _add_arrow(a: Vector2, b: Vector2, tid: int, dmg: float, sim_hit: bool) -> void:
	var dur: float = maxf(0.25, a.distance_to(b) / ARROW_SPEED)
	arrows.append({"a": a, "b": b, "t": 0.0, "dur": dur, "tid": tid, "dmg": dmg, "sim": sim_hit})


func _update_arrows(delta: float) -> void:
	var i: int = arrows.size() - 1
	while i >= 0:
		var ar: Dictionary = arrows[i]
		ar["t"] = float(ar["t"]) + delta
		if ar["t"] >= ar["dur"]:
			if ar["sim"] and phase == 1:
				var tg: Squad = by_id.get(int(ar["tid"])) as Squad
				if tg != null and not tg.dead and tg.position.distance_to(ar["b"]) < 70.0:
					_apply_damage(tg, float(ar["dmg"]))
			arrows.remove_at(i)
		i -= 1


func on_fx(kind: int, a: Vector2, b: Vector2) -> void:
	if kind == FX_ARROW and is_client and phase == 1:
		_add_arrow(a, b, -1, 0.0, false)


# ---------------------------------------------------------------- сеть (клиент)

func _send_snapshot() -> void:
	var data := PackedFloat32Array()
	data.resize(units.size() * SNAPSHOT_STRIDE)
	for i in units.size():
		var u: Squad = units[i]
		var slot: int = i * SNAPSHOT_STRIDE
		if u.team != 1 and not _known(1,u):
			data[slot+4] = -1
			continue
		data[slot+11] = u.touching.size()
		data[slot+12] = u.cur_speed
		data[slot+10] = u.ammo
		data[slot] = u.position.x
		data[slot + 1] = u.position.y
		data[slot + 2] = u.rotation
		data[slot + 3] = 0 if u.dead else u.hp
		data[slot + 4] = u.battle_state
		data[slot+5] = u.stamina
		data[slot+6] = u.morale
		data[slot+7] = u.rations
		data[slot+8] = u.pace
		data[slot+9] = float(u.defending)
	var summary:=city.state(1) if city else {}
	summary["time"]=battle_time
	summary["objective"]=objective_time
	Net.send_snapshot([data,fort_owner if intel.visible[1][intel.index(fort)] else -1,camps[1],mapgen.bridge_broken,prisoners[1],deserted[1],summary])


func on_snapshot(data: PackedFloat32Array,owner: int,camp: Vector2,broken: bool,captured: int,lost: int,city_state:Dictionary) -> void:
	if not is_client:
		return
	if phase != 1:
		return
	if data.size() != units.size() * SNAPSHOT_STRIDE:
		return
	for i in units.size():
		var slot: int = i * SNAPSHOT_STRIDE
		var u: Squad = units[i]
		if data[slot+4] < 0:
			intel.contacts[my_team].erase(u.id)
			u.hide()
			continue
		if u.team != my_team and data[slot+3]>0:
			if not intel.contacts[my_team].has(u.id):
				u.position = Vector2(data[slot],data[slot+1])
			intel.contacts[my_team][u.id] = true
		u.net_contacts = int(data[slot+11])
		u.net_speed = data[slot+12]
		u.ammo = data[slot+10]
		u.net_pos = Vector2(data[slot], data[slot + 1])
		u.net_rot = data[slot + 2]
		if not snap_seen:
			u.position = u.net_pos
			u.rotation = u.net_rot
		u.battle_state = int(data[slot + 4])
		u.stamina = data[slot+5]
		u.morale = data[slot+6]
		u.rations = data[slot+7]
		u.pace = int(data[slot+8])
		u.defending = data[slot+9] > 0.5
		if u.dead and data[slot+3]>0:
			u.dead=false
			u.set_process(true)
			reserves.erase(u.id)
		u.set_hp(data[slot + 3])
	_purge_selection()
	if city_state.has("time"):
		battle_time=city_state.time
		objective_time=city_state.objective
	if city:city.receive(city_state)
	fort_owner = owner
	if camps[my_team] != camp:
		camps[my_team] = camp
		decor.queue_redraw()
	prisoners[my_team] = captured
	deserted[my_team] = lost
	if broken:
		_collapse_bridge()
	_update_visibility()
	snap_seen = true


# ---------------------------------------------------------------- бот

func _bot_think() -> void:
	var diff: int = Net.difficulty
	if battle_time < [8.0, 4.0, 2.0][diff]:
		return
	var gap := _bot_gap()
	var sent_reserve := false
	var assigned: Dictionary = {}
	for u in units:
		if not u.combat_ready() or u.team == 0:
			continue
		if city and city.bot(u):continue
		var slot: int = u.id % ARMY_SIZE
		if scenario in [9,11] and slot<12 and _nearest_enemy(u,160)==null:
			if u.order_kind==0:_march(u,objective_points[0]+Vector2(40,(slot%4-1.5)*36))
			continue
		var threat: Squad = _nearest_enemy(u, 200.0)
		if diff > 0:
			u.pace = 1 if u.stamina > 65 and not u.engaged else 0
			if threat == null and u.rations < 24:
				var depot: Vector2 = HAMLETS[1]
				if u.position.distance_to(depot) > 75 and (u.order_kind != 1 or u.order_pos.distance_to(depot) > 60):
					_march(u, depot)
				if u.position.distance_to(depot) <= 75:
					u.order_kind = 0
					u.hold_position = true
					u.route.clear()
				continue
		if scenario == 3 and slot < 10 and threat == null:
			if u.position.distance_to(fort)>83 and u.order_kind != 1:
				_march(u,fort+Vector2.from_angle(slot*TAU/10)*58)
			continue
		if scenario == 1 and slot < 8 and threat == null:
			var crossing: Vector2 = objective_points[slot % 2]
			var spot: Vector2 = crossing + Vector2(29, (floorf(float(slot) * 0.5) - 1.5) * 36.0)
			if u.position.distance_to(spot) > 27.0 and u.order_kind != 1:
				_march(u, spot)
			continue
		if scenario == 2 and slot < 4:
			var chief: Squad = by_id[COMMANDER_SLOT]
			if chief.combat_ready() and _known(u.team,chief):
				_bot_attack(u, chief)
				continue
		if slot in BOT_RESERVE and not bot_committed.has(u.id):
			if threat == null and (not gap.is_finite() or sent_reserve):
				continue
			bot_committed[u.id] = true
			sent_reserve = true
			if threat == null:
				_march(u, gap + Vector2(100, 0))
				continue
		elif slot in BOT_FLANK and not bot_flanked.has(u.id):
			var edge: float = world.y * (0.14 if slot < 14 else 0.86)
			var exit_point := Vector2(world.x * 0.45, edge)
			if threat == null and u.position.distance_to(exit_point) > 110.0 and battle_time < 48.0:
				if u.order_kind != 1:
					_march(u, exit_point, PackedVector2Array([Vector2(world.x * 0.66, edge)]))
				continue
			bot_flanked[u.id] = true
		if slot in BOT_RESERVE and u.order_kind == 1 and threat == null and not u.route.is_empty():
			continue
		if diff > 0 and u.type == Squad.TYPE_ARC and threat != null:
			# Лучники отходят к своей линии, пока есть место для манёвра.
			var away: Vector2 = (u.position - threat.position).normalized()
			var retreat: Vector2 = (u.position + away * 165.0).clamp(Vector2(50, 50), world - Vector2(50, 50))
			if retreat.distance_to(u.position) > 70.0:
				_march(u, retreat)
				continue
		var target: Squad = null
		var best := INF
		for e in units:
			if not e.combat_ready() or e.team == u.team or not _known(u.team,e):
				continue
			var cost: float = mapgen.approach_cost(u.position, e.position)
			if slot < LINE_SIZE:
				var front_y: float = _default_pos(1, slot).y
				cost += absf(e.position.y - front_y) * 0.45
			if diff > 0:
				cost += int(assigned.get(e.id, 0)) * 92.0
				if u.type == Squad.TYPE_HEAVY and e.type != Squad.TYPE_ARC:
					cost -= 95.0
				# Прикрываем лучников от прорвавшихся отрядов.
				if u.type != Squad.TYPE_ARC and e.position.x > world.x * 0.68:
					cost -= 130.0
				if u.order_kind == 2 and u.order_target == e.id:
					cost -= 72.0
			if cost < best:
				best = cost
				target = e
		if target == null and u.order_kind == 0:
			var scout_goal := fort
			if u.type == Squad.TYPE_SCOUT:
				scout_goal = Vector2(world.x*(0.32 if battle_time > 35 else 0.50),_default_pos(0,slot).y)
			elif not intel.memory[u.team].is_empty():
				scout_goal = intel.memory[u.team].values()[0]
			if u.position.distance_to(scout_goal) > 85:
				_march(u,scout_goal)
		if target != null:
			assigned[target.id] = int(assigned.get(target.id, 0)) + 1
			_bot_attack(u, target)


# ---------------------------------------------------------------- автоатака

# Отряды, на которые действует кнопка «Автоатака»: выбранные, а без выбора вся армия.
# Командир (генерал) в автоатаку сам не уходит.
func _auto_targets() -> Array:
	var source: Array = []
	var explicit := not selected.is_empty()
	for u in units:
		if u.team != my_team or not u.combat_ready() or reserves.has(u.id):
			continue
		if u.id % ARMY_SIZE == COMMANDER_SLOT:
			continue
		if explicit and not selected.has(u.id):
			continue
		if not explicit and staff and staff.assigned_to.get(u.id, -1) >= 0:
			continue
		source.append(u.id)
	return source


func _auto_active() -> bool:
	var ids := _auto_targets()
	if ids.is_empty():
		return false
	for id in ids:
		if not by_id[id].auto_mode:
			return false
	return true


func _toggle_auto() -> void:
	var ids := _auto_targets()
	if ids.is_empty():
		_toast("Нет отрядов для автоатаки (командир сражается только по вашим приказам)")
		return
	var turn_on := not _auto_active()
	if turn_on and staff:
		var held: Array = []
		for id in ids:
			if staff.assigned_to.get(id, -1) >= 0:
				held.append(id)
		if not held.is_empty():
			staff.give(held, -1)
	issue({"t": "auto", "ids": ids, "on": turn_on})
	if turn_on:
		_toast("Автоатака: %d отр. сами выбирают цели. Любой ваш приказ вернёт отряду ручное управление" % ids.size())
	else:
		_toast("Автоатака выключена")


# Отряды в автоатаке сами выбирают цели: тяжёлые идут на пехоту, конница на лучников,
# цели распределяются между отрядами, лучники отходят от близкого врага,
# сильно побитые отряды выходят из схватки. Без врага отряды идут к его стороне.
func _auto_think() -> void:
	var taken: Dictionary = {}
	for u in units:
		if not u.auto_mode or not u.combat_ready() or u.dead:
			continue
		u.pace = 1 if u.stamina > 65.0 and not u.engaged else 0
		var toward := 1.0 if u.team == 0 else -1.0
		var threat: Squad = _nearest_enemy(u, 220.0)
		if u.type == Squad.TYPE_ARC and threat != null and not u.engaged and u.position.distance_to(threat.position) < 120.0:
			var away: Vector2 = (u.position - threat.position).normalized()
			var spot: Vector2 = (u.position + away * 150.0).clamp(Vector2(50, 50), world - Vector2(50, 50))
			if spot.distance_to(u.position) > 60.0:
				_march(u, mapgen.nearest_walkable(spot))
				continue
		if u.engaged and u.hp < u.max_hp * 0.36 and threat != null:
			var back := Vector2(clampf(u.position.x - toward * 200.0, 60.0, world.x - 60.0), u.position.y)
			_march(u, mapgen.nearest_walkable(back))
			continue
		var target: Squad = null
		var best := INF
		for e in units:
			if not e.combat_ready() or e.team == u.team or not _known(u.team, e):
				continue
			var cost: float = mapgen.approach_cost(u.position, e.position)
			cost += int(taken.get(e.id, 0)) * 92.0
			if u.type == Squad.TYPE_HEAVY and e.type != Squad.TYPE_ARC:
				cost -= 95.0
			if u.type == Squad.TYPE_HORSE and e.type == Squad.TYPE_ARC:
				cost -= 160.0
			if u.order_kind == 2 and u.order_target == e.id:
				cost -= 72.0
			if cost < best:
				best = cost
				target = e
		if target != null:
			taken[target.id] = int(taken.get(target.id, 0)) + 1
			_bot_attack(u, target)
		elif u.order_kind == 0:
			var goal := Vector2(world.x * (0.62 if u.team == 0 else 0.38), u.position.y)
			if not intel.memory[u.team].is_empty():
				goal = intel.memory[u.team].values()[0]
			if u.position.distance_to(goal) > 90.0:
				_march(u, mapgen.nearest_walkable(goal))


# ---------------------------------------------------------------- полководцы на экране

func _make_officer_strip() -> void:
	officer_strip = HBoxContainer.new()
	officer_strip.theme = hud_theme
	officer_strip.add_theme_constant_override("separation", 8)
	ui.add_child(officer_strip)
	officer_strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	officer_strip.offset_left = 14
	officer_strip.offset_top = -136
	officer_strip.offset_bottom = -80
	for w in 2:
		var chip := Button.new()
		chip.custom_minimum_size = Vector2(190, 52)
		chip.add_theme_font_size_override("font_size", 21)
		chip.pressed.connect(func(): _chip_pressed(w))
		officer_strip.add_child(chip)
		officer_chips.append(chip)
	for w in 3:
		var give := Button.new()
		give.custom_minimum_size = Vector2(140, 52)
		give.add_theme_font_size_override("font_size", 20)
		give.pressed.connect(func(): staff.give(selected.duplicate(), [0, 1, -1][w]))
		officer_strip.add_child(give)
		give_buttons.append(give)


# Нажатие на полководца выбирает его отряды, повторное переносит камеру к его флагу.
func _chip_pressed(w: int) -> void:
	if staff.holder[w] < 0:
		return
	var ids: Array = staff.members(w)
	if ids.is_empty():
		_toast("У полководца пока нет отрядов. Выберите отряды и нажмите «Передать»")
		return
	var all_selected := selected.size() == ids.size()
	for id in ids:
		if not selected.has(id):
			all_selected = false
	if all_selected:
		staff.focus(w)
		return
	_clear_selection()
	for id in ids:
		_toggle_select(id)
	diagram.queue_redraw()
	_toast("Выбраны отряды: %s · %d" % [staff.NAMES[staff.holder[w]], ids.size()])


func _update_officer_strip() -> void:
	if officer_strip == null or staff == null:
		return
	officer_strip.visible = phase == 1
	for w in 2:
		var chip: Button = officer_chips[w]
		var h: int = staff.holder[w]
		chip.disabled = h < 0
		chip.text = "%s · выбыл" % ["Л", "П"][w] if h < 0 else "%s · %s (%d)" % [["Л", "П"][w], staff.NAMES[h], staff.members(w).size()]
	var has_pick := not selected.is_empty()
	for w in 3:
		var give: Button = give_buttons[w]
		give.visible = has_pick
		if w < 2:
			give.text = "→ " + (staff.NAMES[staff.holder[w]] if staff.holder[w] >= 0 else "—")
			give.disabled = staff.holder[w] < 0
		else:
			give.text = "→ Себе"


func _bot_gap() -> Vector2:
	var best := Vector2.INF
	var urgency := 0.0
	for slot in LINE_SIZE:
		var front: Squad = by_id[ARMY_SIZE + slot]
		if front.combat_ready() and front.hp > front.max_hp * 0.52:
			continue
		var candidate := front.position if front.combat_ready() else Vector2(world.x * 0.57, _default_pos(1, slot).y)
		var threat := _nearest_enemy(front, 350.0)
		if threat == null or threat.position.distance_to(candidate) > 345.0:
			continue
		var score: float = 1.0 - front.hp / front.max_hp + (1.0 if not front.combat_ready() else 0.0)
		if score > urgency:
			urgency = score
			best = candidate
	return best


func _bot_attack(u: Squad, tg: Squad) -> void:
	if tg == null or not _known(u.team,tg):
		return
	if u.order_kind != 2 or u.order_target != tg.id:
		u.order_kind = 2
		u.order_target = tg.id
		u.route_goal = Vector2.INF
		u.repath = 0.0
		u.route.clear()
		u.auto_order = false


# ---------------------------------------------------------------- рисование

func _collapse_bridge() -> void:
	if mapgen.bridge_broken:
		return
	mapgen.break_bridge()
	for u in units:
		if not mapgen.walkable(u.position):
			u.position = mapgen.nearest_walkable(u.position)
		if not u.route.is_empty():
			u.route = mapgen.path(u.position,u.route[-1])
	decor.queue_redraw()

func _draw_decor() -> void:
	if city:
		city.draw(decor)
		return
	for i in mapgen.trees.size():
		var p: Vector2 = mapgen.trees[i]
		var r: float = 3.0 + float(i % 5) * 1.1
		var crown := Color("#4d5134").lightened(float(i % 7) * 0.025)
		decor.draw_circle(p + Vector2(r * 0.65, r * 0.75), r * 1.24, Color(0.04, 0.08, 0.06, 0.28))
		decor.draw_line(p, p + Vector2(1, 5), Color("#604c37"), 2.0, true)
		decor.draw_circle(p, r, crown.darkened(0.4))
		decor.draw_circle(p + Vector2(-r * 0.23, -r * 0.24), r * 0.8, crown)
		decor.draw_arc(p, r * 0.72, 3.2, 4.7, 7, crown.lightened(0.32), 1.1, true)
	_draw_hamlet(HAMLETS[0], "Кленовый двор")
	_draw_hamlet(HAMLETS[1], "Каменный двор" if mapgen.open_field else "Старый брод")
	var stone := Color("#a99c81")
	decor.draw_rect(Rect2(fort-Vector2(32,23),Vector2(64,46)),stone)
	for corner in [Vector2(-30,-22),Vector2(30,-22),Vector2(-30,22),Vector2(30,22)]:
		decor.draw_circle(fort+corner,10,Color("#655b4e"))
	decor.draw_string(Squad.BANNER_FONT,fort+Vector2(-32,-40),"Замок",-1,-1,22,Color.WHEAT)
	if mapgen.bridge_broken:
		var crossing := Vector2(mapgen._river_center(MapGen.CROSSINGS[0]),MapGen.CROSSINGS[0])
		decor.draw_rect(Rect2(crossing-Vector2(72,76),Vector2(144,152)),Color("#547d82"))
	for team in 2:
		var spot: Vector2 = camps[team]
		if spot.is_finite() and team == my_team:
			decor.draw_colored_polygon(PackedVector2Array([spot+Vector2(-23,15),spot+Vector2(0,-20),spot+Vector2(23,15)]),Squad.TEAM_COL[team])
			decor.draw_string(Squad.BANNER_FONT,spot+Vector2(-35,-25),"Лагерь",-1,-1,20,Color.WHEAT)
	decor.draw_rect(Rect2(Vector2.ZERO, world), Color("#3b3425"), false, 7.0)


func _draw_hamlet(origin: Vector2, title: String) -> void:
	var field := Rect2(origin + Vector2(-54, -45), Vector2(108, 91))
	decor.draw_rect(field, Color(0.40, 0.33, 0.16, 0.22))
	for i in 11:
		var start := field.position + Vector2(4.0 + float(i) * 10.0, 5.0)
		decor.draw_line(start, start + Vector2(0, 79.0), Color(0.31, 0.27, 0.16, 0.30), 1.4, true)
	var houses := [Vector2(-40, 50), Vector2(-13, 54), Vector2(15, 49), Vector2(40, 55)]
	for spot: Vector2 in houses:
		var rect := Rect2(origin + spot, Vector2(17, 11))
		decor.draw_rect(Rect2(rect.position + Vector2(3, 4), rect.size), Color(0.10, 0.07, 0.03, 0.45))
		decor.draw_rect(rect, Color("#745436"))
		decor.draw_line(rect.position + Vector2(1, 4), rect.position + Vector2(16, 4), Color("#b28a58"), 1.6, true)
	var font: Font = UI.font(UI.FONT_UI)
	if font != null:
		var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		var baseline := origin + Vector2(-width * 0.5, 89.0)
		decor.draw_string_outline(font, baseline, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 4, Color("#6b6244"))
		decor.draw_string(font, baseline, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("#eee1b5"))


func _update_orders(delta: float) -> void:
	for id in orders.keys():
		var unit: Squad = by_id[id]
		var order: Dictionary = orders[id]
		if phase != 1 or not unit.combat_ready() or (order.has("target") and not _known(my_team,by_id[order.target])):
			orders.erase(id)
		elif order.has("target"):
			if not by_id[order.target].combat_ready():
				orders.erase(id)
		elif is_client:
			var via: PackedVector2Array = order.get("via", PackedVector2Array())
			if via.is_empty() and unit.position.distance_to(order.pos) < 8.0:
				orders.erase(id)
				continue
			var previous: Vector2 = order.get("last_pos", unit.position)
			order["idle"] = float(order.get("idle", 0.0)) + delta if unit.position.distance_to(previous) < 0.04 else 0.0
			order["last_pos"] = unit.position
			if order.idle > 5.0:
				orders.erase(id)
		elif unit.order_kind != 1 and unit.resume_route.is_empty():
			orders.erase(id)


func _draw_orders() -> void:
	for id in _route_representatives().values():
		var u: Squad = by_id[id]
		var order: Dictionary = orders[id]
		var target: Vector2 = by_id[order.target].position if order.has("target") else order.pos
		var route: PackedVector2Array = u.route
		if is_client:
			var cell := Vector2i(u.position / MapGen.CELL)
			var target_cell := Vector2i(target / MapGen.CELL)
			if cell != order.get("cell") or target_cell != order.get("target_cell"):
				order["cell"] = cell
				order["target_cell"] = target_cell
				var via: PackedVector2Array = order.get("via", PackedVector2Array())
				while not via.is_empty() and u.position.distance_to(mapgen.nearest_walkable(via[0])) < 42.0:
					via.remove_at(0)
				order["via"] = via
				order["route"] = _route_through(u.position, target, via)
			route = order["route"]
		if route.is_empty():
			continue
		if order.has("target"):
			var enemy: Squad = by_id[order.target]
			var reach: float = u.shoot_range * 0.85 if u.type in [Squad.TYPE_ARC,6] else u.radius + enemy.radius + 5.0
			if u.position.distance_to(target) <= reach and mapgen.clear_segment(u.position, target):
				continue
		var tint := Color("#ffb193") if order.has("target") else Color("#ffe2a0")
		tint.a = 0.95 if u.selected else 0.63
		var trace := PackedVector2Array([u.position])
		trace.append_array(route)
		var width: float = 4.0 / cam.zoom.x
		fx_node.draw_polyline(trace, Color(0.04, 0.06, 0.09, 0.68), width + 4.0, true)
		fx_node.draw_polyline(trace, tint, width, true)
		var tip: Vector2 = trace[-1]
		var direction: Vector2 = trace[-2].direction_to(tip)
		var side := direction.orthogonal()
		var length: float = 17.0 / cam.zoom.x
		fx_node.draw_colored_polygon(PackedVector2Array([tip + direction * length * 0.25,
			tip - direction * length + side * length * 0.48,
			tip - direction * length - side * length * 0.48]), tint)


func _route_representatives() -> Dictionary:
	var groups: Dictionary = {}
	var weights: Dictionary = {}
	for id in orders:
		var u: Squad = by_id[id]
		var order: Dictionary = orders[id]
		if not u.combat_ready() or (not is_client and u.route.is_empty()):
			continue
		var group: int = order.group
		var weight: float = 0.0
		if order.has("target"):
			weight = u.position.distance_squared_to(by_id[order.target].position)
		else:
			weight = (order.pos as Vector2).distance_squared_to(order.anchor)
		if not groups.has(group) or weight < weights[group]:
			groups[group] = id
			weights[group] = weight
	return groups


func _draw_fx() -> void:
	if city and siege_preview>=0 and phase==1:
		for id in selected:
			if by_id[id].type==6 and by_id[id].combat_ready():
				fx_node.draw_arc(City.spot(siege_preview),48,0,TAU,36,Color("#f6c668"),2,true)
				break
	if city:
		for bolt in city.bolts:
			if intel.visible[my_team][intel.index(bolt.a)]:
				var k:=clampf(float(bolt.age)/0.8,0,1)
				if bolt.get("area",false):fx_node.draw_arc(bolt.b,48,0,TAU,32,Color(0.94,0.72,0.31,0.75),2,true)
				var stone:Vector2=bolt.a.lerp(bolt.b,k)-Vector2(0,48*sin(PI*k))
				fx_node.draw_circle(stone,6,Color("#453e35"))
	for puff in dust:
		var t:float=puff.age/0.68
		var point:Vector2=puff.pos+Vector2(puff.side*4.0,-6.0)*t
		if intel.visible[my_team][intel.index(point)]:
			fx_node.draw_circle(point,2.2+4.0*t,Color(0.77,0.67,0.48,(1.0-t)*0.28))
	if staff:
		for w in 2:
			var p:Dictionary=staff.pending[w]
			if not p.is_empty() and not p.ids.is_empty():
				var start:Vector2=staff.center(p.ids)
				var tint:=Color("#8bcad9") if w==0 else Color("#efbf72")
				for point:Vector2 in p.get("path",PackedVector2Array([p.dest])):
					if start.distance_to(point)>1:
						fx_node.draw_dashed_line(start,point,tint,3/cam.zoom.x,10/cam.zoom.x)
					start=point
				fx_node.draw_arc(p.dest,28,0,TAU,28,tint,3)
	if gesture == "lasso" and lasso_path.size() > 1:
		var outline := lasso_path.duplicate()
		outline.append(lasso_path[0])
		fx_node.draw_polyline(outline, Color(1.0, 0.86, 0.44, 0.95), 3.0 / cam.zoom.x, true)
		for u in units:
			if u.team == my_team and u.combat_ready() and Geometry2D.is_point_in_polygon(u.position, lasso_path):
				fx_node.draw_arc(u.position, 34.0, 0.0, TAU, 24, Color(1.0, 0.86, 0.44, 0.9), 3.0)
	_draw_orders()
	_draw_objectives()
	if gesture == "box":
		var area := Rect2(gesture_origin,gesture_tip-gesture_origin).abs()
		fx_node.draw_rect(area, Color(0.96,0.84,0.52,0.16))
		fx_node.draw_rect(area, UI.GOLD,false,2/cam.zoom.x)
	if gesture == "line":
		fx_node.draw_line(gesture_origin,gesture_tip,UI.GOLD,3/cam.zoom.x,true)
	if not preview.is_empty() and phase < 2:
		var gold := Color(0.98, 0.89, 0.68, 0.77)
		if preview_route.size() > 1:
			fx_node.draw_polyline(preview_route, Color(0.14, 0.09, 0.05, 0.75), 8.0 / cam.zoom.x, true)
			fx_node.draw_polyline(preview_route, gold, 3.2 / cam.zoom.x, true)
		for pt: Vector2 in preview.pos:
			fx_node.draw_circle(pt, 21, Color(0.98, 0.89, 0.68, 0.16))
			fx_node.draw_arc(pt, 21, 0.0, TAU, 20, gold, 1.5, true)
		var end: Vector2 = preview.anchor
		fx_node.draw_line(end, end + (preview.heading as Vector2) * 65.0, gold, 4.0, true)
	if phase == 0:
		var x0: float = world.x*0.66 if (my_team==city.defender if city else my_team==1) else 0.0
		var r := Rect2(x0, 0.0, world.x * 0.34, world.y)
		fx_node.draw_rect(r, Color(1.0, 0.9, 0.3, 0.035))
		fx_node.draw_rect(r, Color(1.0, 0.9, 0.3, 0.5), false, 3.0)
	for uid in intel.memory[my_team]:
		if phase == 1 and not intel.contacts[my_team].has(uid):
			var ghost: Vector2 = intel.memory[my_team][uid]
			fx_node.draw_string(Squad.BANNER_FONT,ghost,"?",HORIZONTAL_ALIGNMENT_CENTER,22,24,Color("#c6bea5"))
	if intel.visible[my_team][intel.index(fort)]:
		fx_node.draw_arc(fort,48,0,TAU,28,Squad.TEAM_COL[fort_owner] if fort_owner>=0 else Color.WHEAT,3)
	for ar in arrows:
		if not intel.visible[my_team][intel.index(ar.a)]:
			continue
		var k: float = clampf(float(ar["t"]) / float(ar["dur"]), 0.0, 1.0)
		var a: Vector2 = ar["a"]
		var b: Vector2 = ar["b"]
		var lift: float = a.distance_to(b) * 0.12
		var pos: Vector2 = a.lerp(b, k) + Vector2(0, -sin(PI * k) * lift)
		var back: Vector2 = a.lerp(b, maxf(0.0, k - 0.05)) + Vector2(0, -sin(PI * maxf(0.0, k - 0.05)) * lift)
		fx_node.draw_line(back, pos, Color(0.12, 0.08, 0.05), 2.0)
	if marker_t > 0.0:
		var opacity: float = clampf(marker_t / 0.55, 0.0, 1.0)
		if marker_pts.is_empty():
			fx_node.draw_arc(marker_pos, 24.0, 0.0, TAU, 24, Color(1, 0.72, 0.55, opacity), 2.6, true)
		else:
			for pt: Vector2 in marker_pts:
				fx_node.draw_circle(pt, 8.0, Color(1, 0.89, 0.57, opacity * 0.38))

