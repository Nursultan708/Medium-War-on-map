extends Control
# Главное меню: игра с ботом / создать комнату / подключиться.

const MapGen = preload("res://scripts/map_gen.gd")

const UI = preload("res://scripts/ui_style.gd")

const Sign = preload("res://scripts/tactical_sign.gd")
const TUTORIAL_FILE := "user://tutorial.cfg"
var menu_content: Control
var guide: CenterContainer
var guide_box: VBoxContainer

var map_opt: OptionButton
var diff_opt: OptionButton
const MODE_IDS:=[0,4,5,6,7,8,9,11,10,1,2,3]
const MODE_NAMES:=["Полевое сражение","Оборона города","Осада города","Оборона крепости","Выживание","Подкрепление","Стамфорд-Бридж · 1066","Гастингс · 1066","Песочница","Удержать переправы","Прикрыть отход","Удержать замок"]
var sandbox_end:OptionButton
var sandbox_army:OptionButton
var scenario_opt: OptionButton
var ip_edit: LineEdit
var info: Label
var buttons: Array[Button] = []


func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _button(text: String, cb: Callable, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 62 if primary else 56)
	b.add_theme_font_size_override("font_size", 28 if primary else 23)
	if primary:
		b.theme_type_variation = "PrimaryButton"
	b.pressed.connect(cb)
	buttons.append(b)
	return b


func _row_label(text: String) -> Label:
	var l := _label(text, 24)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.custom_minimum_size = Vector2(100, 0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.add_theme_color_override("font_color", UI.GOLD)
	return l


func _ready() -> void:
	Snd.start_front_music()
	theme = UI.make_theme()
	UI.make_background(self)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 70)
	margin.add_theme_constant_override("margin_right", 60)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_bottom", 30)
	add_child(margin)
	menu_content = margin
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 40)
	margin.add_child(cols)

	# ---- левая часть: название
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_theme_constant_override("separation", 6)
	cols.add_child(left)
	var kicker: Label = _label("ТАКТИЧЕСКАЯ СТРАТЕГИЯ", 22)
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	kicker.add_theme_color_override("font_color", Color(0.95, 0.75, 0.4))
	left.add_child(kicker)
	var t1: Label = UI.title_label("Medieval", 98)
	left.add_child(t1)
	var t2: Label = UI.title_label("Battles", 84)
	left.add_child(t2)
	var line: ColorRect = UI.divider(240)
	line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.add_child(line)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	left.add_child(gap)
	var tag: Label = _label("Веди в бой пехоту, лучников и тяжёлую пехоту. Бей во фланг и в тыл, держи холмы и леса.", 24)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tag.custom_minimum_size = Vector2(380, 0)
	tag.add_theme_color_override("font_color", Color(0.93, 0.88, 0.78))
	left.add_child(tag)

	# ---- правая часть: панель управления
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.panel_box())
	panel.custom_minimum_size = Vector2(580, 0)
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cols.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	var head: Label = _label("ВЫБОР БОЯ", 28)
	head.add_theme_color_override("font_color", UI.GOLD)
	box.add_child(head)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 12)
	row1.add_child(_row_label("Карта"))
	map_opt = OptionButton.new()
	map_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_opt.custom_minimum_size = Vector2(0, 52)
	map_opt.add_theme_font_size_override("font_size", 23)
	for title in MapGen.NAMES:
		map_opt.add_item(title)
	map_opt.select(1)
	row1.add_child(map_opt)
	box.add_child(row1)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 12)
	row2.add_child(_row_label("Бот"))
	diff_opt = OptionButton.new()
	diff_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diff_opt.custom_minimum_size = Vector2(0, 52)
	diff_opt.add_theme_font_size_override("font_size", 23)
	for n in ["Лёгкий", "Средний", "Сложный"]:
		diff_opt.add_item(n)
	diff_opt.select(1)
	row2.add_child(diff_opt)
	scenario_opt = OptionButton.new()
	scenario_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scenario_opt.add_theme_font_size_override("font_size", 20)
	for title in MODE_NAMES:
		scenario_opt.add_item(title)
	scenario_opt.tooltip_text = "Режим сражения"
	row2.add_child(scenario_opt)
	box.add_child(row2)
	var sandbox:=HBoxContainer.new()
	box.add_child(sandbox)
	sandbox_end=OptionButton.new()
	for caption in ["До разгрома","Удержать цитадель","На время","Из редактора"]:sandbox_end.add_item(caption)
	sandbox_end.select(3)
	sandbox_army=OptionButton.new()
	for caption in ["4 орудия","2 орудия","Без орудий"]:sandbox_army.add_item(caption)
	sandbox.add_child(sandbox_army)
	sandbox.add_child(sandbox_end)
	sandbox.hide()
	scenario_opt.item_selected.connect(func(i:int):sandbox.visible=MODE_IDS[i]==10)

	box.add_child(_button("ИГРАТЬ С БОТОМ", _solo, true))

	var or_label: Label = _label("— игра по сети —", 20)
	or_label.add_theme_color_override("font_color", Color(0.75, 0.68, 0.55))
	box.add_child(or_label)
	box.add_child(_button("Создать комнату", _host))
	var row3 := HBoxContainer.new()
	row3.add_theme_constant_override("separation", 10)
	ip_edit = LineEdit.new()
	ip_edit.placeholder_text = "IP друга, например 192.168.0.5"
	ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_edit.custom_minimum_size = Vector2(0, 56)
	ip_edit.add_theme_font_size_override("font_size", 21)
	row3.add_child(ip_edit)
	row3.add_child(_button("Подключиться", _join))
	box.add_child(row3)

	left.add_child(_button("Редактор города",func():get_tree().change_scene_to_file("res://scenes/city_editor.tscn")))
	left.add_child(_button("Кампания полководцев", _campaign))
	left.add_child(_button("Обучение", func(): _lesson(0)))
	left.add_child(_button("Настройки", _settings))

	info = _label("", 21)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
	box.add_child(info)

	# плавное появление
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.8)

	var progress := ConfigFile.new()
	if not FileAccess.file_exists(TUTORIAL_FILE):
		var previous := OS.get_user_data_dir().get_base_dir().path_join("Битва Средневековья/tutorial.cfg")
		if progress.load(previous) == OK and progress.get_value("guide", "seen", false):
			progress.save(TUTORIAL_FILE)
	if progress.load(TUTORIAL_FILE) != OK or not progress.get_value("guide", "seen_v2", false):
		_lesson(0)


func _page(title: String) -> void:
	if is_instance_valid(guide):
		remove_child(guide)
		guide.queue_free()
	menu_content.hide()
	guide = CenterContainer.new()
	add_child(guide)
	guide.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 680
	panel.add_theme_stylebox_override("panel", UI.panel_box())
	guide.add_child(panel)
	guide_box = VBoxContainer.new()
	guide_box.add_theme_constant_override("separation", 14)
	var scroller:=ScrollContainer.new()
	scroller.custom_minimum_size=Vector2(650,540)
	scroller.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	guide_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	panel.add_child(scroller)
	scroller.add_child(guide_box)
	guide_box.add_child(_label(title, 34))


func _guide_button(caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 54
	button.pressed.connect(callback)
	guide_box.add_child(button)
	return button


func _close_page() -> void:
	guide.hide()
	guide.queue_free()
	guide = null
	menu_content.show()


func _settings() -> void:
	_page("Настройки")
	var music := CheckButton.new()
	music.text = "Звук игры"
	music.button_pressed = Snd.enabled
	music.toggled.connect(func(on: bool): Snd.set_music(on))
	guide_box.add_child(music)
	var vision:=CheckButton.new()
	var cfg:=ConfigFile.new()
	cfg.load("user://visibility.cfg")
	vision.text="Туман войны в обычных боях"
	vision.button_pressed=bool(cfg.get_value("battle","fog",false))
	vision.toggled.connect(func(on:bool):
		cfg.set_value("battle","fog",on)
		cfg.save("user://visibility.cfg"))
	guide_box.add_child(vision)
	guide_box.add_child(_label("Обозначения войск", 26))
	guide_box.add_child(Sign.legend(false))
	var graphics := OptionButton.new()
	var options = preload("res://scripts/animation_options.gd")
	for caption in options.LABELS:
		graphics.add_item("Боевые анимации · "+caption)
	graphics.select(options.read_level())
	graphics.item_selected.connect(options.write_level)
	guide_box.add_child(graphics)
	_guide_button("Настройки командования",func():
		var staff=preload("res://scripts/command_staff.gd").new()
		add_child(staff)
		staff.setup(null)
		staff.ui_view.page=1
		staff.ui_view.open())
	_guide_button("Пройти обучение", func(): _lesson(0))
	_guide_button("В главное меню", _close_page)


func _finish_lesson() -> void:
	var progress := ConfigFile.new()
	progress.set_value("guide", "seen", true)
	progress.set_value("guide", "seen_v2", true)
	progress.save(TUTORIAL_FILE)
	_close_page()


const LESSONS := ["Цель боя", "Узнай свои отряды", "Обведи отряды", "Отдай приказ на движение", "Атакуй врага", "Построения", "Держать и отход", "Автоатака", "Полководцы и флаги", "Темп, силы и дух", "Управление и «Готов»"]
const SquadScript = preload("res://scripts/squad.gd")


func _text(text: String, size := 22) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 610
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return l


func _lesson_field(height: float) -> ColorRect:
	var field := ColorRect.new()
	field.color = Color("#414c37")
	field.custom_minimum_size.y = height
	field.clip_contents = true
	guide_box.add_child(field)
	return field


func _icon_button(kind: int, side := 0, button_size := Vector2(100, 64)) -> Button:
	var button := Button.new()
	button.custom_minimum_size = button_size
	var icon := Sign.new()
	icon.kind = kind
	icon.side = side
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(icon)
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return button


# Кнопки «Назад» / «Дальше». Возвращает «Дальше», чтобы шаг мог открыть её после задания.
func _lesson_nav(step: int, next_enabled := true) -> Button:
	var last := LESSONS.size() - 1
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	guide_box.add_child(row)
	if step > 0:
		var back := Button.new()
		back.text = "‹ Назад"
		back.custom_minimum_size = Vector2(0, 54)
		back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		back.pressed.connect(func(): _lesson(step - 1))
		row.add_child(back)
	var next := Button.new()
	next.text = "Завершить обучение" if step == last else "Дальше ›"
	next.custom_minimum_size = Vector2(0, 54)
	next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next.disabled = not next_enabled
	next.pressed.connect(func():
		if step == last:
			_finish_lesson()
		else:
			_lesson(step + 1))
	row.add_child(next)
	if step < last:
		_guide_button("Пропустить обучение", _finish_lesson)
	return next


func _lesson(step: int) -> void:
	_page("Обучение  ·  %d / %d" % [step + 1, LESSONS.size()])
	guide_box.add_child(_label(LESSONS[step], 29))
	match step:
		0:
			guide_box.add_child(_text("Ты командуешь армией из 24 отрядов. Бой идёт в реальном времени, а победа достаётся тому, у кого остаются боеспособные отряды."))
			guide_box.add_child(_text("Сначала идёт расстановка: размести отряды на своей половине карты и нажми «Готов». Потом начинается бой, и приказы отдаются на ходу."))
			guide_box.add_child(_text("Отряд с очень малым здоровьем (около 20%) перестаёт сражаться и отступает к краю карты, поэтому береги слабые отряды и меняй их свежими из резерва."))
			guide_box.add_child(_text("Обучение займёт пару минут: на каждом шаге есть задание. Позже его можно пройти заново через кнопку «Обучение» в главном меню."))
			_lesson_nav(step)
		1:
			guide_box.add_child(_text("Каждый отряд обозначен знаком. Цвет фишки — цвет армии, а тёмные трещины на ней показывают полученный урон."))
			guide_box.add_child(Sign.legend(false))
			_lesson_nav(step)
		2:
			guide_box.add_child(_text("Задание: обведи замкнутой линией только лучников (знак с одной диагональю). Води пальцем или мышью."))
			var field := Control.new()
			field.custom_minimum_size = Vector2(640, 190)
			field.clip_contents = true
			guide_box.add_child(field)
			var feedback := _text("", 21)
			guide_box.add_child(feedback)
			guide_box.add_child(_text("В бою нажми «Обвести» и проведи контур вокруг своих отрядов. На ПК левая кнопка мыши обводит сразу, а карта двигается правой кнопкой. Коснись отряда, чтобы добавить его или убрать из выбора. «Все» выбирает всю армию, Esc сбрасывает выбор.", 20))
			var spots := [Vector2(90, 60), Vector2(200, 135), Vector2(330, 50), Vector2(450, 130), Vector2(560, 55), Vector2(300, 150)]
			var kinds := [1, 0, 1, 2, 0, 1]
			var state := {"path": [], "drawing": false, "picked": []}
			field.draw.connect(func():
				field.draw_rect(Rect2(Vector2.ZERO, field.size), Color("#414c37"))
				for i in spots.size():
					var rect := Rect2(spots[i] - Vector2(24, 22), Vector2(48, 44))
					if i in state.picked:
						field.draw_rect(rect.grow(4), Color("#ffdb71"))
					Sign.paint(field, rect, kinds[i], Sign.COLORS[0])
				if state.path.size() > 1:
					var outline := PackedVector2Array(state.path)
					outline.append(outline[0])
					field.draw_polyline(outline, Color(1.0, 0.86, 0.44, 0.95), 3.0, true))
			var next := _lesson_nav(step, false)
			field.gui_input.connect(func(ev):
				if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
					field.accept_event()
					if ev.pressed:
						state.drawing = true
						state.path = [ev.position]
						state.picked = []
						feedback.text = ""
					elif state.drawing:
						state.drawing = false
						var poly := PackedVector2Array(state.path)
						var picked := []
						if poly.size() > 3:
							for i in spots.size():
								if Geometry2D.is_point_in_polygon(spots[i], poly):
									picked.append(i)
						state.picked = picked
						if picked == [0, 2, 5]:
							feedback.text = "Отлично! Выбраны все лучники и никого лишнего."
							next.disabled = false
						elif picked.is_empty():
							feedback.text = "В контуре никого нет. Обведи отряды замкнутой линией."
						else:
							feedback.text = "Выбрано отрядов: %d. Нужны только лучники, попробуй ещё раз." % picked.size()
					field.queue_redraw()
				elif ev is InputEventMouseMotion and state.drawing:
					field.accept_event()
					state.path.append(ev.position)
					field.queue_redraw())
		3:
			guide_box.add_child(_text("Задание: лучники выбраны. Коснись точки сбора, чтобы отправить их туда."))
			var field := _lesson_field(108)
			var archers := Sign.new()
			archers.kind = 1
			archers.position = Vector2(40, 31)
			archers.size = Vector2(48, 44)
			field.add_child(archers)
			var target := Button.new()
			target.text = "◎  Точка сбора"
			target.position = Vector2(370, 25)
			target.custom_minimum_size = Vector2(190, 58)
			field.add_child(target)
			var report := _text("", 21)
			guide_box.add_child(report)
			guide_box.add_child(_text("В бою выбери отряды и коснись земли: они пойдут туда. Горы и вода непроходимы, путь строится в обход. Колонна быстрее идёт по дорогам.", 20))
			var next := _lesson_nav(step, false)
			target.pressed.connect(func():
				target.disabled = true
				var tween := field.create_tween()
				tween.tween_property(archers, "position:x", 320.0, 0.65)
				tween.tween_callback(func():
					report.text = "Отряд дошёл. Так отдаётся любой приказ на движение."
					next.disabled = false))
		4:
			guide_box.add_child(_text("Задание: пехота выбрана. Коснись вражеского отряда, чтобы атаковать."))
			var field := _lesson_field(120)
			var friend := Sign.new()
			friend.kind = 0
			friend.side = 0
			friend.position = Vector2(40, 38)
			friend.size = Vector2(48, 44)
			field.add_child(friend)
			var foe := _icon_button(0, 1, Vector2(80, 60))
			foe.position = Vector2(480, 30)
			foe.size = Vector2(80, 60)
			field.add_child(foe)
			var report := _text("", 21)
			guide_box.add_child(report)
			guide_box.add_child(_text("Лучники стреляют на расстоянии, пока есть стрелы, и лучше держать их за спинами пехоты. Тяжёлая пехота медленнее, но держит удар. Конница сильна на открытой земле, а в лесу теряет скорость. Чем меньше здоровья у отряда, тем слабее его удар.", 20))
			var next := _lesson_nav(step, false)
			foe.pressed.connect(func():
				foe.disabled = true
				var tween := field.create_tween()
				tween.tween_property(friend, "position:x", 400.0, 0.7)
				tween.tween_callback(func(): report.text = "Бой! Отряды сошлись в схватке.")
				tween.tween_property(foe, "modulate:a", 0.3, 0.7)
				tween.tween_callback(func():
					report.text = "Враг разбит. Помни, что слабые отряды лучше вовремя отвести."
					next.disabled = false))
		5:
			guide_box.add_child(_text("Перед приказом выбери построение кнопкой «Строй». Нажми на каждое, чтобы увидеть, как встанут отряды (стрелка показывает направление движения)."))
			var state := {"formation": 0}
			var info := [
				"Две линии: лучники стоят за пехотой и получают защиту. Универсальный строй.",
				"Шеренга: одна длинная линия. Лучше всего держит натиск, когда отряд стоит на месте.",
				"Колонна: узкий строй, быстрее идёт по дорогам. Хорош для марша и узких проходов.",
				"Клин: усиливает натиск при атаке, пока рядом есть другой клин."]
			var field := Control.new()
			field.custom_minimum_size = Vector2(640, 150)
			guide_box.add_child(field)
			var layouts := [
				[Vector2(-22, -42), Vector2(-22, -14), Vector2(-22, 14), Vector2(-22, 42), Vector2(22, -42), Vector2(22, -14), Vector2(22, 14), Vector2(22, 42)],
				[Vector2(0, -59), Vector2(0, -42), Vector2(0, -25), Vector2(0, -8), Vector2(0, 8), Vector2(0, 25), Vector2(0, 42), Vector2(0, 59)],
				[Vector2(-140, 0), Vector2(-100, 0), Vector2(-60, 0), Vector2(-20, 0), Vector2(20, 0), Vector2(60, 0), Vector2(100, 0), Vector2(140, 0)],
				[Vector2(62, 0), Vector2(38, -17), Vector2(38, 17), Vector2(14, -34), Vector2(14, 34), Vector2(-10, -51), Vector2(-10, 51), Vector2(-10, 0)]]
			field.draw.connect(func():
				field.draw_rect(Rect2(Vector2.ZERO, field.size), Color("#414c37"))
				var mid := field.size * 0.5
				for p in layouts[state.formation]:
					Sign.paint(field, Rect2(mid + p - Vector2(10, 10), Vector2(20, 20)), 0, Sign.COLORS[0])
				field.draw_line(Vector2(mid.x + 190, mid.y), Vector2(mid.x + 280, mid.y), Color("#ffdb71"), 4.0, true)
				field.draw_colored_polygon(PackedVector2Array([Vector2(mid.x + 292, mid.y), Vector2(mid.x + 274, mid.y - 9), Vector2(mid.x + 274, mid.y + 9)]), Color("#ffdb71")))
			var caption := _text(info[0], 21)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			guide_box.add_child(row)
			guide_box.add_child(caption)
			guide_box.add_child(_text("Есть ещё каре и рассыпной строй. На поворотах отряды перестраиваются по маршруту, а у края карты большой строй делится на несколько рядов.", 20))
			var next := _lesson_nav(step, false)
			var tried := {}
			for i in 4:
				var b := Button.new()
				b.text = ["Две линии", "Шеренга", "Колонна", "Клин"][i]
				b.custom_minimum_size = Vector2(0, 50)
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				row.add_child(b)
				b.pressed.connect(func():
					state.formation = i
					caption.text = info[i]
					tried[i] = true
					field.queue_redraw()
					if tried.size() >= 2:
						next.disabled = false)
		6:
			guide_box.add_child(_text("Задание: отряд ослаб под ударами. Какая кнопка уведёт его от боя к краю карты?"))
			var feedback := _text("", 21)
			var box := VBoxContainer.new()
			guide_box.add_child(box)
			guide_box.add_child(feedback)
			var answers := ["Держать", "Автоатака", "Отход"]
			var replies := [
				"«Держать» ставит отряд в оборону: он остаётся на месте и получает на 12% меньше урона, но из боя не уходит.",
				"«Автоатака» не отводит отряд, а наоборот отправляет его в бой (подробнее на следующем шаге).",
				"Верно! «Отход» уводит выбранные отряды к краю карты, и их можно сменить свежими."]
			guide_box.add_child(_text("«Держать» хорошо подходит лучникам и обороне холма. Любой новый приказ отменяет «Держать». Ошибся с приказом? В «Меню ▾» есть «Отменить последний приказ».", 20))
			var next := _lesson_nav(step, false)
			for i in 3:
				var b := Button.new()
				b.text = answers[i]
				b.custom_minimum_size = Vector2(0, 52)
				box.add_child(b)
				b.pressed.connect(func():
					feedback.text = replies[i]
					if i == 2:
						next.disabled = false)
		7:
			guide_box.add_child(_text("Задание: нажми «Автоатака», и отряды сами пойдут на врага."))
			var field := _lesson_field(150)
			var friends := []
			for i in 3:
				var f := Sign.new()
				f.kind = [0, 2, 1][i]
				f.side = 0
				f.position = Vector2(30 + i * 8, 14 + i * 44)
				f.size = Vector2(48, 40)
				field.add_child(f)
				friends.append(f)
			var foes := []
			for i in 2:
				var f := Sign.new()
				f.kind = [0, 4][i]
				f.side = 1
				f.position = Vector2(540, 32 + i * 62)
				f.size = Vector2(48, 40)
				field.add_child(f)
				foes.append(f)
			var report := _text("", 21)
			guide_box.add_child(report)
			var auto_btn := Button.new()
			auto_btn.text = "Автоатака"
			auto_btn.custom_minimum_size = Vector2(0, 54)
			guide_box.add_child(auto_btn)
			guide_box.add_child(_text("Без выбора кнопка работает на всю армию, с выбором только на выбранные отряды. Отряды сами выбирают цели: тяжёлая пехота идёт на пехоту, конница на лучников, цели распределяются между отрядами, лучники отходят от близкого врага, а сильно побитые выходят из схватки. Командир в автоатаку не уходит. Любой твой приказ возвращает отряду ручное управление, повторное нажатие выключает автоатаку.", 20))
			var next := _lesson_nav(step, false)
			auto_btn.pressed.connect(func():
				auto_btn.disabled = true
				var tween := field.create_tween().set_parallel()
				for i in friends.size():
					tween.tween_property(friends[i], "position:x", 440.0 - i * 6.0, 0.9 + i * 0.1)
				tween.chain().tween_callback(func(): report.text = "Отряды сошлись с врагом сами.")
				for foe in foes:
					tween.tween_property(foe, "modulate:a", 0.3, 0.6)
				tween.chain().tween_callback(func():
					report.text = "Враг разбит без единого приказа. Следи за боем и вмешивайся, когда нужно."
					next.disabled = false))
		8:
			guide_box.add_child(_text("Над твоим командирским отрядом развевается большое знамя «Вы · Командир». Два малых флага несут твои полководцы: «Левая рука» (круг на флаге) и «Правая рука» (ромб). Это отряды-знаменосцы."))
			var field := _lesson_field(215)
			field.color = Color("#37452f")
			var spots := [Vector2(130, 188), Vector2(320, 188), Vector2(510, 188)]
			for i in 3:
				var squad = SquadScript.new()
				squad.setup(100 + i, 0, [2, 0, 0][i])
				squad.position = spots[i]
				if i == 1:
					squad.banner_title = "Вы · Командир"
				else:
					squad.set_officer(["Тимур · Левая рука", "Арслан · Правая рука"][0 if i == 0 else 1], 0 if i == 0 else 1)
				field.add_child(squad)
			guide_box.add_child(_text("Слева внизу две кнопки полководцев: «Л · Тимур (6)» и «П · Арслан (6)». Нажми на кнопку, и выберутся все его отряды. Нажми ещё раз, и камера перейдёт к его флагу.", 20))
			guide_box.add_child(_text("Обвёл отряды? Над ними появятся кнопки «→ Тимур», «→ Арслан» и «→ Себе»: одно нажатие передаёт отряды полководцу или забирает их обратно. Полководец ведёт отряды сам и присылает донесения, а подробные настройки в «Штабе».", 20))
			guide_box.add_child(_text("Если отряд-знаменосец выбывает, полководец теряется, а его войска возвращаются к тебе. Клавиша B переносит камеру к командиру.", 20))
			_lesson_nav(step)
		9:
			guide_box.add_child(_text("Выбери отряд и открой «Строй»: там можно задать темп. Нажимай на варианты и читай, что меняется."))
			var info := [
				"Обычный шаг: силы почти не тратятся, отряд восстанавливается на ходу. Подходит для долгих переходов.",
				"Марш: примерно на 23% быстрее, силы тратятся заметно. Для манёвра перед боем.",
				"Бег: примерно на 58% быстрее, но силы быстро тают. Усталый отряд медленнее и бьёт слабее, поэтому бегом лучше выходить на фланг, а не в атаку."]
			var caption := _text(info[0], 21)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			guide_box.add_child(row)
			guide_box.add_child(caption)
			guide_box.add_child(_text("Дух отряда выше рядом с командиром и падает от потерь и окружения. Провиант пополняется у посёлков. Стрелы у лучников ограничены, а колонна и дороги экономят время и силы.", 20))
			var next := _lesson_nav(step, false)
			var tried := {}
			for i in 3:
				var b := Button.new()
				b.text = ["Обычный шаг", "Марш", "Бег"][i]
				b.custom_minimum_size = Vector2(0, 50)
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				row.add_child(b)
				b.pressed.connect(func():
					caption.text = info[i]
					tried[i] = true
					if tried.size() >= 2:
						next.disabled = false)
		10:
			guide_box.add_child(_text("Вот что нужно помнить в бою:"))
			guide_box.add_child(_text("• Выбор: коснись отряда, либо нажми «Обвести» и проведи контур, либо «Все». На ПК левая кнопка мыши обводит сразу, а правая двигает карту.\n• Приказы: коснись земли для движения, врага для атаки. «Держать», «Отход», «Строй» (строй и темп).\n• «Автоатака»: отряды сражаются сами.\n• Полководцы: кнопки слева внизу, передача отрядов кнопками «→».\n• Камера: перетаскивание на телефоне, щипок или колёсико, стрелки. Клавиши B (командир), F (столкновение), M (вся карта).\n• «Готов» (Enter) начинает бой, когда отряды расставлены.", 20))
			guide_box.add_child(_text("Скорость боя в игре с ботом меняется в выпадающем списке (пауза, ×0.5, ×1, ×2, ×3). На паузе можно спокойно раздать приказы. Удачи, командир!"))
			_lesson_nav(step)


func _prepare() -> void:
	Net.map_id = map_opt.selected
	Net.map_seed = randi() % 100000
	Net.difficulty = diff_opt.selected


func _solo() -> void:
	Net.close()
	_prepare()
	_choose_mode()
	if Net.scenario == 1:
		Net.map_id = 0
	get_tree().change_scene_to_file("res://scenes/battle.tscn")


func _choose_mode() -> void:
	var cfg:=ConfigFile.new()
	cfg.load("user://visibility.cfg")
	Net.rules={"fog":bool(cfg.get_value("battle","fog",false))}
	Net.scenario=MODE_IDS[scenario_opt.selected]
	if Net.scenario in [1,9]:Net.map_id=0
	if Net.scenario==9:Net.map_seed=1066
	if Net.scenario==11:Net.map_seed=1067;Net.map_id=3
	if Net.scenario==10:
		Net.custom_city=preload("res://scripts/city_map.gd").load_map()
		Net.sandbox_engines=[4,2,0][sandbox_army.selected]
		Net.rules=preload("res://scripts/city_map.gd").rules()
		Net.sandbox_limit=int(Net.rules.get("goal",0)) if sandbox_end.selected==3 else sandbox_end.selected


func _campaign() -> void:
	Net.close()
	_prepare()
	Net.campaign=true
	var progress:=ConfigFile.new()
	progress.load("user://command_staff.cfg")
	var chapter:=int(progress.get_value("campaign","battles",0))
	Net.scenario=[0,1,3,2][chapter%4]
	Net.map_id=0 if Net.scenario==1 else chapter%4
	get_tree().change_scene_to_file("res://scenes/battle.tscn")


func _local_ips() -> String:
	var out: Array[String] = []
	for ip in IP.get_local_addresses():
		if ":" in ip:
			continue
		if ip.begins_with("192.168.") or ip.begins_with("10.") or ip.begins_with("172."):
			out.append(ip)
	return ", ".join(out)


func _host() -> void:
	_prepare()
	var err: int = Net.host_game()
	if err != OK:
		info.text = "Не удалось создать комнату (код %d)" % err
		return
	info.text = "Ждём друга... Ваш IP: %s\nДруг должен быть в той же Wi-Fi сети." % _local_ips()
	if not Net.client_joined.is_connected(_on_client_joined):
		Net.client_joined.connect(_on_client_joined)


func _on_client_joined() -> void:
	Net.map_seed = randi() % 100000
	_choose_mode()
	Net.r_start.rpc(Net.map_id,Net.map_seed,Net.difficulty,Net.scenario,Net.custom_city,Net.sandbox_limit,Net.sandbox_engines,Net.rules)
	get_tree().change_scene_to_file("res://scenes/battle.tscn")


func _join() -> void:
	var ip: String = ip_edit.text.strip_edges()
	if ip == "":
		info.text = "Введите IP друга"
		return
	var err: int = Net.join_game(ip)
	if err != OK:
		info.text = "Не удалось подключиться (код %d)" % err
		return
	info.text = "Подключаемся..."
	if not Net.joined.is_connected(_on_joined):
		Net.joined.connect(_on_joined)
	if not Net.join_failed.is_connected(_on_join_failed):
		Net.join_failed.connect(_on_join_failed)


func _on_joined() -> void:
	info.text = "Подключено. Ждём, пока хост начнёт бой..."


func _on_join_failed() -> void:
	info.text = "Не удалось подключиться. Проверьте IP и Wi-Fi."
	Net.close()
