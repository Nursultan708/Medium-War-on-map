extends Control

const NAMES := ["Пехота", "Лучники", "Тяжёлая пехота", "Командир", "Разведчики", "Конница","Требушет","Катапульта","Таран","Осадная башня"]
const ROLES := ["Держит линию в ближнем бою.", "Стреляют из-за спин пехоты.", "Выдерживает больше ударов.", "Ведёт строй под своим знаменем.", "Видят дальше и находят отряды в лесу.", "Быстрее и сильнее на открытой земле.","Обстреливает выбранную стену.","Бросает камни в здания и отряды.","Разбивает ворота.","Стыкуется со стеной для прохода пехоты."]
const COLORS := [Color("#c94b4d"), Color("#465dc2")]
const EDGE := Color("#171925")
var kind := 0
var side := 0

static func paint(c: CanvasItem, rect: Rect2, symbol: int, color: Color) -> void:
	var tl := rect.position
	var br := rect.end
	var tr := Vector2(br.x, tl.y)
	var bl := Vector2(tl.x, br.y)
	var mid := rect.get_center()
	var width := rect.size.y * 0.10
	c.draw_rect(rect, color)
	c.draw_colored_polygon(PackedVector2Array([tl, tr, br]), color.lightened(0.18))
	match symbol:
		0:
			c.draw_line(tl, br, EDGE, width, true)
			c.draw_line(tr, bl, EDGE, width, true)
		1:
			c.draw_line(bl, tr, EDGE, width, true)
		2:
			var ellipse := PackedVector2Array()
			for i in 33:
				ellipse.append(mid + Vector2.from_angle(TAU * i / 32.0) * rect.size * Vector2(0.32, 0.26))
			c.draw_polyline(ellipse, EDGE, width, true)
		4:
			c.draw_arc(mid,rect.size.y*0.27,0,TAU,20,EDGE,width,true)
			c.draw_circle(mid,width,EDGE)
		5:
			c.draw_polyline(PackedVector2Array([bl+Vector2(width,-width),mid-Vector2(0,rect.size.y*0.27),br-Vector2(width,width)]),EDGE,width,true)
		6,7,8,9:
			var mark:String=["Тб","К","Тр","Б"][symbol-6]
			c.draw_string(ThemeDB.fallback_font,Vector2(tl.x,mid.y+rect.size.y*0.23),mark,HORIZONTAL_ALIGNMENT_CENTER,rect.size.x,roundi(rect.size.y*0.57),Color.WHEAT)
		3:
			var star := PackedVector2Array()
			for i in 10:
				star.append(mid + Vector2.from_angle(-PI/2 + i*PI/5) * rect.size.y * (0.4 if i % 2 == 0 else 0.18))
			c.draw_colored_polygon(star, Color("#ffdb71"))
	c.draw_rect(rect.grow(-width/2), EDGE, false, width)

func _draw() -> void:
	var extent := Vector2(34 if kind == 2 else 28, 28)
	paint(self, Rect2((size-extent)/2, extent), kind, COLORS[side])

static func legend(horizontal: bool, team: int = 0) -> BoxContainer:
	var box: BoxContainer = HBoxContainer.new() if horizontal else VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in (6 if horizontal else NAMES.size()):
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(row)
		var icon = new()
		icon.kind = i
		icon.side = team
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.custom_minimum_size = Vector2(38, 34)
		row.add_child(icon)
		var label := Label.new()
		label.text = NAMES[i] if horizontal else "%s   ·   %s" % [NAMES[i], ROLES[i]]
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size", 18 if horizontal else 23)
		row.add_child(label)
	return box
