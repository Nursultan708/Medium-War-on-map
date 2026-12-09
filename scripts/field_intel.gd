extends RefCounted

var FOG_OF_WAR := false   # true - вернуть туман войны
const TILE := 60
const COLS := 40
const ROWS := 23
const MapGen = preload("res://scripts/map_gen.gd")
var visible := [PackedByteArray(), PackedByteArray()]
var explored := [PackedByteArray(), PackedByteArray()]
var contacts := [{}, {}]
var memory := [{}, {}]

func _init() -> void:
	for team in 2:
		visible[team].resize(COLS*ROWS)
		explored[team].resize(COLS*ROWS)

func index(p: Vector2) -> int:
	return clampi(floori(p.y/TILE),0,ROWS-1)*COLS + clampi(floori(p.x/TILE),0,COLS-1)

func scan(units: Array, map, weather: int, client_team := -1) -> void:
	if not FOG_OF_WAR:
		# без тумана: вся карта открыта, все враги видны
		for team in 2:
			if client_team >= 0 and team != client_team:
				continue
			visible[team].fill(1)
			explored[team].fill(1)
			memory[team].clear()
			if client_team < 0:
				contacts[team].clear()
				for enemy in units:
					if enemy.team != team and not enemy.dead:
						contacts[team][enemy.id] = true
		return
	for team in 2:
		if client_team >= 0 and team != client_team:
			continue
		var mask: PackedByteArray = visible[team]
		var known: PackedByteArray = explored[team]
		mask.fill(0)
		if client_team < 0:
			contacts[team].clear()
		for u in units:
			if u.team != team or not u.combat_ready():
				continue
			var sight := (525.0 if u.type == 3 else 345.0) * float([1.0,0.88,0.60,0.46,0.85][weather])
			if u.tower_watch:sight*=1.6
			if map.type_at(u.position) == MapGen.T_HILL:
				sight *= 1.38
			for y in range(maxi(0,floori((u.position.y-sight)/TILE)),mini(ROWS,1+floori((u.position.y+sight)/TILE))):
				for x in range(maxi(0,floori((u.position.x-sight)/TILE)),mini(COLS,1+floori((u.position.x+sight)/TILE))):
					if u.position.distance_squared_to(Vector2(x+0.5,y+0.5)*TILE) <= sight*sight:
						mask[y*COLS+x] = 1
						known[y*COLS+x] = 1
			if client_team >= 0:
				continue
			for enemy in units:
				if enemy.team == team or enemy.dead or contacts[team].has(enemy.id):
					continue
				var distance: float = u.position.distance_to(enemy.position)
				if distance > sight:
					continue
				if map.type_at(enemy.position) == MapGen.T_FOREST and enemy.reveal <= 0:
					var detect := 135.0 if u.type == 3 else 78.0
					for ally in units:
						if ally != enemy and ally.team == enemy.team and ally.combat_ready() and ally.position.distance_squared_to(enemy.position)<130*130:
							detect += 13.0
					if distance > minf(sight,detect):
						continue
				contacts[team][enemy.id] = true
		visible[team] = mask
		explored[team] = known
		for id in memory[team].keys():
			if mask[index(memory[team][id])] != 0:
				memory[team].erase(id)
		for id in contacts[team]:
			memory[team][id] = units[id].position

func overlay(team: int, night: bool) -> Image:
	var img := Image.create_empty(COLS,ROWS,false,Image.FORMAT_RGBA8)
	for y in ROWS:
		for x in COLS:
			var i := y*COLS+x
			var opacity := 0.88 if not explored[team][i] else (0.50 if not visible[team][i] else (0.23 if night else 0.0))
			if not FOG_OF_WAR:
				opacity = 0.14 if night else 0.0
			img.set_pixel(x,y,Color(0.045,0.06,0.11,opacity))
	return img
