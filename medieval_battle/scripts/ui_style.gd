extends RefCounted
# Общий стиль интерфейса (меню, загрузка): шрифты, цвета, кнопки, панели.

const GOLD := Color(0.93, 0.78, 0.38)
const GOLD_DARK := Color(0.62, 0.48, 0.2)
const CREAM := Color(0.96, 0.92, 0.82)
const FONT_TITLE := "res://assets/fonts/CormorantSC-Bold.ttf"
const FONT_UI := "res://assets/fonts/Philosopher-Bold.ttf"


static func font(path: String) -> Font:
	if ResourceLoader.exists(path):
		return load(path) as Font
	return null


static func box(bg: Color, border: Color, bw: int = 2, radius: int = 8, pad_h: int = 18, pad_v: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	return s


static func panel_box() -> StyleBoxFlat:
	var s: StyleBoxFlat = box(Color(0.05, 0.035, 0.03, 0.80), GOLD_DARK, 2, 14, 28, 24)
	s.shadow_color = Color(0, 0, 0, 0.55)
	s.shadow_size = 18
	return s


static func _button_styles(t: Theme, type_name: String, base: Color, hover: Color, press: Color, border: Color) -> void:
	t.set_stylebox("normal", type_name, box(base, border))
	t.set_stylebox("hover", type_name, box(hover, GOLD))
	t.set_stylebox("pressed", type_name, box(press, GOLD))
	t.set_stylebox("disabled", type_name, box(Color(0.12, 0.1, 0.09, 0.7), Color(0.3, 0.26, 0.2)))
	t.set_stylebox("focus", type_name, StyleBoxEmpty.new())
	t.set_color("font_color", type_name, CREAM)
	t.set_color("font_hover_color", type_name, Color(1, 1, 1))
	t.set_color("font_pressed_color", type_name, GOLD)
	t.set_color("font_disabled_color", type_name, Color(0.5, 0.46, 0.4))
	t.set_color("font_outline_color", type_name, Color(0, 0, 0, 0.8))
	t.set_constant("outline_size", type_name, 3)


static func make_theme() -> Theme:
	var t := Theme.new()
	var f: Font = font(FONT_UI)
	if f != null:
		t.default_font = f
	t.default_font_size = 24

	t.set_color("font_color", "Label", CREAM)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.85))
	t.set_constant("outline_size", "Label", 4)

	_button_styles(t, "Button", Color(0.16, 0.12, 0.09, 0.92), Color(0.27, 0.19, 0.12, 0.96), Color(0.10, 0.07, 0.05, 1.0), GOLD_DARK)
	_button_styles(t, "MenuButton", Color(0.16, 0.12, 0.09, 0.92), Color(0.27, 0.19, 0.12, 0.96), Color(0.10, 0.07, 0.05, 1.0), GOLD_DARK)
	# главная кнопка (красная)
	t.set_type_variation("PrimaryButton", "Button")
	_button_styles(t, "PrimaryButton", Color(0.50, 0.09, 0.08, 0.96), Color(0.68, 0.13, 0.11, 1.0), Color(0.36, 0.06, 0.05, 1.0), GOLD)
	t.set_color("font_color", "PrimaryButton", Color(1.0, 0.95, 0.85))
	t.set_stylebox("normal", "PrimaryButton", box(Color(0.50, 0.09, 0.08, 0.96), GOLD, 2, 8, 18, 8))

	_button_styles(t, "OptionButton", Color(0.12, 0.09, 0.07, 0.95), Color(0.22, 0.16, 0.10, 0.98), Color(0.08, 0.06, 0.04, 1.0), GOLD_DARK)
	t.set_color("font_color", "OptionButton", GOLD)

	t.set_stylebox("panel", "PopupMenu", box(Color(0.08, 0.06, 0.05, 0.98), GOLD_DARK, 2, 8, 8, 8))
	t.set_stylebox("hover", "PopupMenu", box(Color(0.4, 0.12, 0.08, 0.95), Color(0, 0, 0, 0), 0, 6, 8, 6))
	t.set_color("font_color", "PopupMenu", CREAM)
	t.set_color("font_hover_color", "PopupMenu", Color(1, 1, 1))
	t.set_constant("v_separation", "PopupMenu", 14)
	t.set_font_size("font_size", "PopupMenu", 24)

	t.set_stylebox("normal", "LineEdit", box(Color(0.06, 0.045, 0.035, 0.95), GOLD_DARK, 2, 8, 14, 8))
	t.set_stylebox("focus", "LineEdit", box(Color(0.09, 0.07, 0.05, 0.98), GOLD, 2, 8, 14, 8))
	t.set_color("font_color", "LineEdit", CREAM)
	t.set_color("font_placeholder_color", "LineEdit", Color(0.62, 0.56, 0.46))
	t.set_color("caret_color", "LineEdit", GOLD)

	t.set_color("font_color", "CheckButton", CREAM)
	t.set_color("font_hover_color", "CheckButton", Color(1, 1, 1))
	t.set_color("font_pressed_color", "CheckButton", GOLD)
	for sb in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		t.set_stylebox(sb, "CheckButton", StyleBoxEmpty.new())

	t.set_stylebox("background", "ProgressBar", box(Color(0.04, 0.03, 0.03, 0.85), GOLD_DARK, 2, 6, 0, 0))
	var fill: StyleBoxFlat = box(GOLD, GOLD, 0, 4, 0, 0)
	fill.bg_color = Color(0.86, 0.62, 0.20)
	t.set_stylebox("fill", "ProgressBar", fill)
	return t


# Лёгкая тёмная рамка по краям + затемнение сверху/снизу (чтобы текст читался на фото).
static func make_shade() -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, 0.55), Color(0, 0, 0, 0.12), Color(0, 0, 0, 0.18), Color(0, 0, 0, 0.78)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	var tr := TextureRect.new()
	tr.texture = gt
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


# Фоновая картинка боя с медленным "наездом" камеры.
static func make_background(owner: Control) -> Control:
	var holder := Control.new()
	holder.clip_contents = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	owner.add_child(holder)
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var path := "res://assets/menu_bg.jpg"
	if ResourceLoader.exists(path):
		var pic := TextureRect.new()
		pic.texture = load(path) as Texture2D
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(pic)
		pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pic.resized.connect(func(): pic.pivot_offset = pic.size * 0.5)
		var tw: Tween = owner.create_tween().set_loops()
		tw.tween_property(pic, "scale", Vector2(1.07, 1.07), 20.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(pic, "scale", Vector2.ONE, 20.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	else:
		var cr := ColorRect.new()
		cr.color = Color(0.1, 0.07, 0.06)
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(cr)
		cr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade: TextureRect = make_shade()
	holder.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return holder


static func title_label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	var f: Font = font(FONT_TITLE)
	if f != null:
		l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.98, 0.84, 0.46))
	l.add_theme_color_override("font_outline_color", Color(0.12, 0.04, 0.02, 0.95))
	l.add_theme_constant_override("outline_size", int(size * 0.14))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", int(size * 0.06))
	return l


static func divider(width: float) -> ColorRect:
	var r := ColorRect.new()
	r.color = GOLD
	r.custom_minimum_size = Vector2(width, 3)
	return r
