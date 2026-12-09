extends RefCounted
const W:=40
const H:=23
const TILE:=60
const FILE:="user://city_map.cfg"
const NAMES:=["Луг","Лес","Река","Мост","Поле","Улица","Стена","Ворота","Башня","Дом","Склад","Цитадель"]
const TEX=preload("res://assets/city_tiles.jpg")
static func template(compact:=false)->PackedByteArray:
	var g:=PackedByteArray()
	g.resize(W*H)
	var west:=25 if compact else 22
	var north:=6 if compact else 3
	var south:=16 if compact else 19
	for y in H:
		for x in W:
			var t:=0
			if x in [13,14]: t=3 if y in [10,11,12] else 2
			elif x<10 and (y<5 or y>18): t=1
			elif x in range(6,12) and y in range(13,18): t=4
			elif x>=west and x<=37 and y>=north and y<=south:
				t=5
				if x in [west,37] or y in [north,south]:
					t=6
					if x in [west,37] and y in [north,south]:t=8
					elif x==west and y in [10,11]:t=7
				elif (x-west)%4 in [2,3] and y%5 in [1,2] and y not in [10,11,12]:t=9
				if x==34 and y==11:t=11
				if x==west+3 and y==9:t=10
			elif y in [10,11]:t=5
			g[y*W+x]=t
	return g

static func load_map()->PackedByteArray:
	var f:=ConfigFile.new()
	if f.load(FILE)==OK:
		var g=f.get_value("city","cells",PackedByteArray())
		if g is PackedByteArray and valid(g):return g
	return template()

static func rules()->Dictionary:
	var f:=ConfigFile.new()
	if f.load(FILE)==OK:return f.get_value("city","rules",{})
	return {}

static func valid(g:PackedByteArray)->bool:
	if g.size()!=W*H or g.count(11)!=1:return false
	for t in g:
		if t>=NAMES.size():return false
	var start:=g.find(11)
	var seen:={start:true}
	var stack:=[start]
	var left:=false
	var right:=false
	while not stack.is_empty():
		var i:int=stack.pop_back()
		left=left or i%W==5
		right=right or i%W==32
		for d in [-W,W,-1,1]:
			var n:int=i+d
			if n<0 or n>=g.size() or absi(n%W-i%W)>1 or seen.has(n) or g[n] in [2,8,9,10]:continue
			seen[n]=true
			stack.append(n)
	return left and right

static func spot(i:int)->Vector2:
	return Vector2((i%W+0.5)*TILE,(floori(float(i)/W)+0.5)*TILE)

static func index(p:Vector2)->int:
	return clampi(floori(p.y/TILE),0,H-1)*W+clampi(floori(p.x/TILE),0,W-1)

static func tile(c:CanvasItem,t:int,rect:Rect2)->void:
	c.draw_texture_rect_region(TEX,rect,Rect2(t*64,0,64,64))
	if t==6:
		c.draw_rect(rect,Color("#5e584d"),false,1.5)
	if t==7:
		c.draw_line(rect.position+Vector2(rect.size.x*0.5,0),rect.position+Vector2(rect.size.x*0.5,rect.size.y),Color("#563c27"),maxf(2,rect.size.x*0.14))
	if t==11:
		c.draw_rect(rect.grow(-rect.size.x*0.15),Color("#e1be70"),false,maxf(2,rect.size.x*0.09))
