extends Node2D
# Отряд на тактической карте.

const TYPE_INF := 0
const TYPE_ARC := 1
const TYPE_HEAVY := 2
const TYPE_SCOUT := 3
const TYPE_HORSE := 4
const IN_FORMATION := 0
const RETREATING := 1

# w - фронт строя, d - глубина
const STATS := {
	5: {"name":"Требушет","hp":260.0,"speed":21.0,"dps":1.0,"w":55.0,"d":42.0,"range":0.0,"mass":2.3},
	6: {"name":"Катапульта","hp":215.0,"speed":30.0,"dps":1.3,"w":50.0,"d":39.0,"range":260.0,"mass":1.9},
	7: {"name":"Таран","hp":370.0,"speed":27.0,"dps":2.0,"w":60.0,"d":35.0,"range":0.0,"mass":2.6},
	8: {"name":"Осадная башня","hp":420.0,"speed":19.0,"dps":1.0,"w":62.0,"d":45.0,"range":0.0,"mass":2.9},
	3: {"name":"Разведчики","hp":155.0,"speed":64.0,"dps":3.4,"w":42.0,"d":22.0,"range":0.0,"mass":0.8},
	4: {"name":"Конница","hp":255.0,"speed":68.0,"dps":7.4,"w":62.0,"d":32.0,"range":0.0,"mass":1.9},
	0: {"name": "Пехота", "hp": 270.0, "speed": 43.0, "dps": 7.2, "w": 66.0, "d": 34.0, "range": 0.0, "mass": 1.6},
	1: {"name": "Лучники", "hp": 195.0, "speed": 39.0, "dps": 2.3, "w": 56.0, "d": 28.0, "range": 300.0, "mass": 1.0},
	2: {"name": "Тяжёлая пехота", "hp": 390.0, "speed": 34.0, "dps": 7.8, "w": 72.0, "d": 43.0, "range": 0.0, "mass": 2.2},
}
const Sign = preload("res://scripts/tactical_sign.gd")
const TEAM_COL := Sign.COLORS
const BANNER_FONT = preload("res://assets/fonts/Philosopher-Bold.ttf")
const INK := Color("#201f19")
const IVORY := Color("#f1e2b8")

const CRACK_MAIN := [Vector2(0.16, 0.07), Vector2(0.29, 0.34),
	Vector2(0.49, 0.40), Vector2(0.40, 0.62), Vector2(0.60, 0.71), Vector2(0.53, 0.96)]
const CRACK_BRANCH := [Vector2(0.49, 0.40), Vector2(0.70, 0.35),
	Vector2(0.79, 0.48), Vector2(0.95, 0.38)]

var inside := -1
var tower_watch := false
var banner_title := ""
var officer_title := ""   # флаг полководца (левая / правая рука)
var officer_wing := -1
var auto_mode := false    # режим автоатаки (отряд сам выбирает цели)

var id: int = 0
var team: int = 0
var type: int = 0
var hp: float = 100.0
var max_hp: float = 100.0
var visual_damage := 0.0
var battle_state := IN_FORMATION
var speed_max: float = 40.0
var dps: float = 5.0
var frontage: float = 60.0
var depth: float = 30.0
var shoot_range: float = 0.0
var mass: float = 1.0
var radius: float = 28.0
var dead: bool = false
var selected: bool = false
var sim: bool = true

# сеть (клиент)
var net_pos := Vector2.ZERO
var net_rot: float = 0.0

# приказы и состояние боя (считает только хост / одиночная игра)
var order_kind: int = 0      # 0 нет, 1 идти, 2 атаковать
var order_pos := Vector2.ZERO
var order_target: int = -1
var auto_order: bool = false
var reveal := 0.0
var ammo := 20.0
var starvation := 0.0
var stamina := 100.0
var morale := 90.0
var rations := 75.0
var pace := 0
var defending := false
var velocity := Vector2.ZERO
var pass_side := 1.0
var sway := 0.0
var sway_clock := 0.0
var pose_offset := Vector2.ZERO
var pose_angle := 0.0
var net_contacts := 0
var net_speed := 0.0
var impact := 0.0
var was_contact := false
var painted_rotation := INF
var painted_damage := -1.0
var painted_selected := false
var cur_speed: float = 0.0
var march_limit := 0.0
var march_facing := INF
var formation := 0
var hold_position := false
var attack_move := false
var resume_route := PackedVector2Array()
var march_anchor := Vector2.INF
var march_check := 0.0
var march_checkpoint := Vector2.ZERO
var engaged: bool = false
var route := PackedVector2Array()
var route_goal := Vector2.INF
var repath := 0.0
var touching: Array = []
var fire_cd: float = 0.0

func setup(p_id: int, p_team: int, p_type: int) -> void:
	id = p_id
	team = p_team
	type = p_type
	var s: Dictionary = STATS[type]
	max_hp = s["hp"]
	hp = max_hp
	visual_damage = 0.0
	speed_max = s["speed"]
	dps = s["dps"]
	frontage = s["w"]
	depth = s["d"]
	shoot_range = s["range"]
	mass = s["mass"]
	radius = frontage * 0.46


func combat_ready() -> bool:
	return not dead and battle_state == IN_FORMATION


func set_hp(v: float) -> void:
	hp = clampf(v, 0.0, max_hp)
	if hp <= 0.0 and not dead:
		dead = true
		selected = false


func _process(delta: float) -> void:
	if not sim and not dead:
		position = position.lerp(net_pos, minf(1.0, delta * 10.0))
		rotation = lerp_angle(rotation, net_rot, minf(1.0, delta * 10.0))
	# Network snapshots and heavy hits affect combat immediately. The surface catches up smoothly.
	var target_damage: float = 1.0 - hp / max_hp
	var target_opacity: float = 0.0 if dead else (0.60 if battle_state == RETREATING else 1.0)
	self_modulate.a = move_toward(self_modulate.a, target_opacity, delta * 0.85)
	visual_damage = move_toward(visual_damage, target_damage, delta * 2.1)
	if dead and is_zero_approx(self_modulate.a):
		visible = false
		set_process(false)
	if painted_rotation != rotation or painted_damage != visual_damage or painted_selected != selected:
		queue_redraw()

func advance_pose(dt:float,contacts:int,gain:float,settling:=false) -> void:
	var battling := contacts>0 and combat_ready() and not settling
	if battling and not was_contact: impact=1.0
	was_contact=battling
	impact=move_toward(impact,0,dt*2.7)
	var panic:=battling and morale<35
	var pressure:=clampf(0.52+0.16*(contacts-1)+0.30*impact+0.18*int(panic),0,1)
	var target:=gain*pressure if battling else 0.0
	if gain==0: sway=0
	else: sway=move_toward(sway,target,dt*(6.0 if target>sway else 2.4))
	if sway==0:
		if pose_angle!=0 or pose_offset!=Vector2.ZERO:
			pose_angle=0
			pose_offset=Vector2.ZERO
			queue_redraw()
		return
	sway_clock+=dt*(5.2+fmod(id*0.71,2.1)+2.4*int(panic))
	var phase:=sway_clock+id*2.39996
	var wave:=0.72*sin(phase)+0.28*sin(phase*1.67+id)
	pose_angle=deg_to_rad(5.0)*wave*sway
	pose_offset=Vector2(1.7*sin(phase*0.87),1.25*wave)*sway
	queue_redraw()


func _draw() -> void:
	painted_rotation=rotation
	painted_damage=visual_damage
	painted_selected=selected
	var base: Color = TEAM_COL[team]
	var kind := 3 if not banner_title.is_empty() else (type+1 if type >= 3 else type)
	var extent := Vector2(52 if kind == TYPE_HEAVY else 44, 44)
	if inside>=0:extent*=0.62
	var rect := Rect2(-extent/2, extent)
	draw_set_transform(pose_offset, -rotation + pose_angle)
	if selected:
		draw_rect(rect.grow(3.0), Color("#ffdb71"))
	Sign.paint(self, rect, kind, base.darkened(visual_damage * 0.24))
	if visual_damage > 0.02:
		_draw_cracks(rect, visual_damage, id % 2 == 0)
	if selected:
		var facing := Vector2.from_angle(rotation)
		var edge_distance := 1.0 / maxf(absf(facing.x)/extent.x, absf(facing.y)/extent.y) * 0.5 + 4.0
		var foot := facing * edge_distance
		var wing := facing.orthogonal() * 4.5
		draw_colored_polygon(PackedVector2Array([foot + wing, foot + facing*7.0, foot - wing]), Color("#ffdb71"))
	if kind == 3:
		_draw_banner(base)
	elif not officer_title.is_empty():
		_draw_officer_flag(base)
	draw_set_transform(Vector2.ZERO)


func set_officer(title: String, wing: int) -> void:
	if officer_title == title and officer_wing == wing:
		return
	officer_title = title
	officer_wing = wing
	queue_redraw()


# Флаг полководца: меньше и ниже знамени генерала, с раздвоенным полотнищем.
func _draw_officer_flag(base: Color) -> void:
	var pole_color := Color("#bd9d63")
	var top := -88.0
	draw_line(Vector2(0, -22), Vector2(0, top), INK, 5.0, true)
	draw_line(Vector2(0, -22), Vector2(0, top), pole_color, 2.0, true)
	draw_circle(Vector2(0, top - 2), 3.6, pole_color)
	var cloth := PackedVector2Array([Vector2(1, top + 2), Vector2(38, top + 2), Vector2(28, top + 15),
		Vector2(38, top + 28), Vector2(1, top + 28)])
	draw_colored_polygon(cloth, base.lightened(0.05))
	var trim := cloth.duplicate()
	trim.append(cloth[0])
	draw_polyline(trim, pole_color, 2.0, true)
	var mark := Vector2(14, top + 15)
	if officer_wing == 0:
		draw_circle(mark, 5.5, IVORY)
		draw_circle(mark, 2.4, base.darkened(0.4))
	else:
		draw_colored_polygon(PackedVector2Array([mark + Vector2(0, -7), mark + Vector2(6, 0), mark + Vector2(0, 7), mark + Vector2(-6, 0)]), IVORY)
		draw_circle(mark, 2.2, base.darkened(0.4))
	var text_width: float = BANNER_FONT.get_string_size(officer_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var badge := Rect2(-text_width * 0.5 + 12.0 - 7.0, top - 28.0, text_width + 14.0, 21)
	draw_rect(badge, Color("#eadbb4"))
	draw_rect(badge, INK, false, 1.4)
	draw_string(BANNER_FONT, Vector2(badge.position.x + 7.0, badge.position.y + 16.0), officer_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, INK)


func _draw_cracks(rect: Rect2, wear: float, mirror: bool) -> void:
	var width: float = lerpf(0.8, 2.2, wear) * clampf(rect.size.x / 19.0, 0.3, 1.0)
	var highlight := Color(0.96, 0.82, 0.63, smoothstep(0.0, 0.30, wear) * 0.67)
	var shade := Color(0.07, 0.045, 0.035, smoothstep(0.0, 0.18, wear))
	_draw_crack_path(rect, CRACK_MAIN, smoothstep(0.025, 0.65, wear), mirror, width, highlight, shade)
	_draw_crack_path(rect, CRACK_BRANCH, smoothstep(0.38, 0.89, wear), mirror, width * 0.73, highlight, shade)


func _draw_crack_path(rect: Rect2, path: Array, growth: float, mirror: bool, width: float,
		highlight: Color, shade: Color) -> void:
	var segment_count: int = path.size() - 1
	for i in segment_count:
		var part: float = clampf(growth * segment_count - i, 0.0, 1.0)
		if part <= 0.0:
			break
		var a: Vector2 = path[i]
		var b: Vector2 = a.lerp(path[i + 1], part)
		if mirror:
			a.x = 1.0 - a.x
			b.x = 1.0 - b.x
		a = rect.position + a * rect.size
		b = rect.position + b * rect.size
		var lip := Vector2(0.55, 0.40) * width
		draw_line(a + lip, b + lip, highlight, width, true)
		draw_line(a, b, shade, width, true)


func _draw_banner(base: Color) -> void:
	var pole_color := Color("#bd9d63")
	draw_line(Vector2(-2, -24), Vector2(-2, -104), INK, 6.0, true)
	draw_line(Vector2(-3, -24), Vector2(-3, -104), pole_color, 2.4, true)
	draw_line(Vector2(-27, -100), Vector2(27, -100), pole_color, 4.0, true)
	var cloth := PackedVector2Array([Vector2(-25, -98), Vector2(25, -98),
		Vector2(23, -57), Vector2(0, -44), Vector2(-23, -57)])
	draw_colored_polygon(cloth, base)
	var trim := cloth.duplicate()
	trim.append(cloth[0])
	draw_polyline(trim, pole_color, 2.5, true)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -91), Vector2(4, -80), Vector2(16, -78),
		Vector2(6, -72), Vector2(0, -59), Vector2(-6, -72), Vector2(-16, -78),
		Vector2(-4, -80)]), IVORY)
	draw_circle(Vector2(0, -77), 3.2, base.darkened(0.4))
	var text_width: float = BANNER_FONT.get_string_size(banner_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	var badge := Rect2(-text_width * 0.5 - 9.0, -135, text_width + 18.0, 27)
	draw_rect(badge, Color("#eadbb4"))
	draw_rect(badge, INK, false, 1.6)
	draw_string(BANNER_FONT, Vector2(-text_width * 0.5, -115), banner_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, INK)
