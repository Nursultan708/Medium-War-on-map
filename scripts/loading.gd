extends Control
# Загрузочный экран: ~5.5 секунды, затем плавный переход в главное меню.
# Пока идёт анимация, меню реально подгружается в фоне.

const UI = preload("res://scripts/ui_style.gd")
const MENU := "res://scenes/menu.tscn"
const DURATION := 5.5

const STEPS := [
	"Точим мечи...",
	"Куём доспехи...",
	"Седлаем коней...",
	"Натягиваем тетиву...",
	"Строим пехоту в шеренги...",
	"Поднимаем знамёна...",
	"Трубим в рог...",
]
const TIPS := [
	"Удар в бок и в тыл намного сильнее удара в лоб.",
	"Пехота крепко держит удар конницы.",
	"Лучники опасны на расстоянии, но слабы в ближнем бою.",
	"Холмы, лес и горы защищают, но замедляют отряд.",
	"Конница с разбега бьёт сильнее всего. Целься в лучников.",
]

var t: float = 0.0
var done: bool = false
var bar: ProgressBar
var pct: Label
var step: Label
var tip: Label
var fade: ColorRect
var tip_swapped: bool = false


func _ready() -> void:
	Snd.start_front_music()
	theme = UI.make_theme()
	ResourceLoader.load_threaded_request(MENU)
	UI.make_background(self)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 90)
	margin.add_theme_constant_override("margin_right", 90)
	margin.add_theme_constant_override("margin_top", 40)
	margin.add_theme_constant_override("margin_bottom", 50)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	margin.add_child(col)

	var top := Control.new()
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(top)

	var t1: Label = UI.title_label("Medieval", 98)
	t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(t1)
	var t2: Label = UI.title_label("Battles", 84)
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(t2)
	var line: ColorRect = UI.divider(260)
	line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(line)

	var mid := Control.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(mid)

	var row := HBoxContainer.new()
	step = Label.new()
	step.text = STEPS[0]
	step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	step.add_theme_font_size_override("font_size", 24)
	step.add_theme_color_override("font_color", UI.GOLD)
	row.add_child(step)
	pct = Label.new()
	pct.text = "0%"
	pct.add_theme_font_size_override("font_size", 24)
	row.add_child(pct)
	col.add_child(row)

	bar = ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 0.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 20)
	col.add_child(bar)

	tip = Label.new()
	tip.text = "Совет: " + TIPS[randi() % TIPS.size()]
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_font_size_override("font_size", 21)
	tip.add_theme_color_override("font_color", Color(0.9, 0.85, 0.75))
	var tip_gap := Control.new()
	tip_gap.custom_minimum_size = Vector2(0, 10)
	col.add_child(tip_gap)
	col.add_child(tip)

	# чёрный занавес: плавное появление и уход
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 1)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	create_tween().tween_property(fade, "color:a", 0.0, 0.7)


func _process(delta: float) -> void:
	if done:
		return
	t += delta
	var x: float = clampf(t / DURATION, 0.0, 1.0)
	var p: float = x * x * (3.0 - 2.0 * x)   # плавный старт и финиш
	bar.value = p * 100.0
	pct.text = "%d%%" % int(round(p * 100.0))
	step.text = STEPS[mini(int(x * STEPS.size()), STEPS.size() - 1)]
	if x >= 0.5 and not tip_swapped:
		tip_swapped = true
		tip.text = "Совет: " + TIPS[randi() % TIPS.size()]
	if t >= DURATION and ResourceLoader.load_threaded_get_status(MENU) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		done = true
		_finish()


func _finish() -> void:
	var tw: Tween = create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.5)
	await tw.finished
	var res: Resource = null
	if ResourceLoader.load_threaded_get_status(MENU) == ResourceLoader.THREAD_LOAD_LOADED:
		res = ResourceLoader.load_threaded_get(MENU)
	if res is PackedScene:
		get_tree().change_scene_to_packed(res)
	else:
		get_tree().change_scene_to_file(MENU)
