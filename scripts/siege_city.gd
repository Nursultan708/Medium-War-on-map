extends RefCounted
const City=preload("res://scripts/city_map.gd")
const RANGES:=[410.0,300.0,74.0,142.0]
var b
var grid:=PackedByteArray()
var objects:={}
var gates:={}
var docks:={}
var jobs:={}
var food:=[90.0,90.0]
var defender:=1
var keep:=0
var held:=0.0
var redraw:=0.0
var bolts:=[]
var revision:=0
var heavy_nav:=AStarGrid2D.new()
func setup(battle,tiles:PackedByteArray,team:int):
	b=battle
	grid=tiles.duplicate()
	defender=team
	keep=grid.find(11)
	for i in grid.size():
		var t:=int(grid[i])
		if t>=6:
			var maxhp:=float([170,125,200,90,130,300][t-6])
			objects[i]={"hp":maxhp,"max":maxhp,"side":team,"claim":0.0,"captor":-1,"cool":0.0}
		set_cell(i)
	heavy_nav.region=Rect2i(0,0,City.W,City.H-1)
	heavy_nav.cell_size=Vector2.ONE*60
	heavy_nav.offset=Vector2.ONE*30
	heavy_nav.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	heavy_nav.update()
	refresh_heavy()
	b.fort=City.spot(keep)
	b.fort_owner=defender
func wide_clear(point:Vector2)->bool:
	for offset in [Vector2.ZERO,Vector2(31,0),Vector2(-31,0),Vector2(0,31),Vector2(0,-31)]:
		if blocked(City.index(point+offset)):return false
	return true
func refresh_heavy():
	for y in heavy_nav.region.size.y:
		for x in heavy_nav.region.size.x:
			heavy_nav.set_point_solid(Vector2i(x,y),not wide_clear(City.spot(y*City.W+x)))
func heavy_route(start:Vector2,goal:Vector2)->PackedVector2Array:
	var first:=Vector2i(start/60).clamp(Vector2i.ZERO,heavy_nav.region.end-Vector2i.ONE)
	var end:=Vector2i(goal/60).clamp(Vector2i.ZERO,heavy_nav.region.end-Vector2i.ONE)
	if heavy_nav.is_point_solid(first) or heavy_nav.is_point_solid(end):return PackedVector2Array()
	var path:=heavy_nav.get_point_path(first,end)
	if not path.is_empty() and wide_clear(goal):path.append(goal)
	return path

func blocked(i:int)->bool:
	var t:=grid[i]
	if t==2:return true
	if not objects.has(i) or objects[i].hp<=0:return false
	if t==7:return not gates.get(i,false)
	return t in [6,8,9,10] and not docks.has(i)
func set_cell(i:int):
	var t:=grid[i]
	var terrain:=1 if t==1 else (4 if t==2 else (5 if t in [3,5,7,11] else 0))
	for y in 2:
		for x in 2:
			var c:=Vector2i((i%City.W)*2+x,floori(float(i)/City.W)*2+y)
			if not b.mapgen.nav.region.has_point(c):continue
			b.mapgen.grid[c.y*b.mapgen.nav.region.size.x+c.x]=terrain
			b.mapgen.nav.set_point_solid(c,blocked(i))
			b.mapgen.nav.set_point_weight_scale(c,1.32 if terrain==1 else 1.0)
func changed(i:int):
	set_cell(i)
	refresh_heavy()
	revision+=1
	b.decor.queue_redraw()
	for u in b.units:
		if u.combat_ready() and u.order_kind==1 and not u.route.is_empty():
			u.route=heavy_route(u.position,u.order_pos) if u.type in [5,8] else b.mapgen.path(u.position,u.order_pos)
		if u.order_kind==2:u.repath=0;u.route.clear()
func occupied(i:int)->bool:
	var rect:=Rect2(City.spot(i)-Vector2(30,30),Vector2(60,60))
	for u in b.units:
		if not u.dead and rect.grow(u.radius*0.55).has_point(u.position):return true
	return false
func hit(i:int,amount:float):
	if not objects.has(i):return
	var o:Dictionary=objects[i]
	if o.hp<=0:return
	o.hp=maxf(0,o.hp-amount)
	if o.hp==0:
		docks.erase(i)
		changed(i)
		for u in b.units:
			if u.inside==i:leave(u)
func access(u,i:int,r:float)->Vector2:
	var target:=City.spot(i)
	var dir:Vector2=target.direction_to(u.position)
	if dir.is_zero_approx():dir=Vector2.LEFT
	for a in [0.0,0.4,-0.4,0.8,-0.8,1.6,-1.6,PI]:
		var p:Vector2=b.mapgen.nearest_walkable(target+dir.rotated(a)*r*0.85)
		if p.distance_to(target)>r:continue
		var path:=heavy_route(u.position,p) if u.type in [5,8] else PackedVector2Array(b.mapgen.path(u.position,p))
		if not path.is_empty():return p
	return Vector2.INF
func leave(u):
	if u.inside<0:return
	var center:=City.spot(u.inside)
	u.inside=-1
	u.tower_watch=false
	u.position=b.mapgen.nearest_walkable(center+Vector2.from_angle(u.rotation+PI)*56)
	u.net_pos=u.position
	jobs.erase(u.id)
	u.queue_redraw()

func order(team:int,ids:Array,i:int,repair_only:=false):
	if not objects.has(i):return
	var o:Dictionary=objects[i]
	var t:=grid[i]
	var usable:=[]
	for id in ids:
		var u=b.by_id.get(id)
		if u!=null and u.team==team and u.combat_ready():usable.append(u)
	if usable.is_empty():return
	if repair_only and (o.side!=team or o.hp>=o.max):return
	if t==7 and o.side==team and o.hp>0 and not repair_only:
		if gates.get(i,false) and occupied(i):return
		gates[i]=not gates.get(i,false)
		changed(i)
		return
	for u in usable:
		if u.inside>=0:leave(u)
		var ally:bool=o.side==team
		var kind:="station" if ally else "capture"
		if ally and o.hp<o.max:kind="repair"
		elif not ally and t in [6,7,8,9,10] and u.type>=5:
			kind="dock" if u.type==8 else "break"
		elif not ally and t in [6,7] and o.hp>0:kind="break"
		if u.type==7 and kind=="break" and t!=7:continue
		if kind=="dock" and t!=6:continue
		var reach:float=RANGES[u.type-5] if kind in ["break","dock"] and u.type>=5 else 84.0
		if (kind in ["break","dock"] and o.hp<=0):continue
		var pt:=access(u,i,reach)
		if not pt.is_finite():continue
		b._march(u,pt)
		jobs[u.id]={"i":i,"task":kind,"range":reach,"timer":0.0}
func damage_bonus(u)->float:
	if not jobs.has(u.id):return 1
	var j:Dictionary=jobs[u.id]
	return 0.63 if j.task=="station" and u.position.distance_to(City.spot(j.i))<90 and objects[j.i].hp>0 else 1.0
func advance(u,dt:float)->bool:
	if not jobs.has(u.id):return false
	var j:Dictionary=jobs[u.id]
	var o:Dictionary=objects[j.i]
	var dest:=City.spot(j.i)
	if u.position.distance_to(dest)>j.range:
		if u.route.is_empty():jobs.erase(u.id)
		return false
	u.hold_position=true
	u.order_kind=0
	u.route.clear()
	u.cur_speed=0
	u.velocity=Vector2.ZERO
	u.rotation=rotate_toward(u.rotation,u.position.direction_to(dest).angle(),dt*2)
	match j.task:
		"station":
			if u.inside<0 and u.type in [0,1,2,3] and grid[j.i] in [8,9,10,11] and o.hp>0:
				for other in b.units:
					if other.combat_ready() and other.inside==j.i and other!=u:return true
				u.inside=j.i
				u.tower_watch=grid[j.i]==8
				u.position=dest
				u.queue_redraw()
		"break":
			if u.type==5 and absf(angle_difference(u.rotation,u.position.direction_to(dest).angle()))>0.07:return true
			if o.hp<=0 or o.side==u.team: jobs.erase(u.id);return false
			j.timer-=dt
			if j.timer<=0:
				j.timer=3.4 if u.type==5 else 2.2
				hit(j.i,46 if u.type==5 else (34 if u.type==7 else (22 if u.type==6 else 5)))
				if u.type in [5,6]:bolts.append({"a":u.position,"b":dest,"age":0.0,"area":u.type==6,"team":u.team})
		"dock":
			if o.hp<=0:jobs.erase(u.id);return false
			if not docks.has(j.i):
				docks[j.i]=u.id
				changed(j.i)
		"repair":
			if o.side!=u.team or food[u.team]<1 or (o.hp<=0 and occupied(j.i)):return true
			var was:bool=o.hp<=0
			o.hp=minf(o.max,o.hp+dt*7)
			food[u.team]=maxf(0,food[u.team]-dt*0.75)
			if was:changed(j.i)
			if o.hp>=o.max:j.task="station"
		"capture":
			if o.side==u.team:j.task="station"
	return true
func tick(dt:float):
	for i in docks.keys():
		var id:int=docks[i]
		if not b.by_id[id].combat_ready() or not jobs.has(id) or jobs[id].i!=i:
			if not occupied(i):
				docks.erase(i)
				changed(i)
	for bolt in bolts:
		bolt.age+=dt
		if bolt.age>=0.8 and bolt.get("area",false):
			for enemy in b.units:
				if enemy.team!=bolt.team and enemy.combat_ready() and enemy.position.distance_to(bolt.b)<=48:b._apply_damage(enemy,12)
			bolt.area=false
	while not bolts.is_empty() and bolts[0].age>0.8:bolts.pop_front()
	redraw-=dt
	if redraw>0:return
	redraw=0.5
	for i in objects:
		if grid[i] not in [8,9,10,11]:continue
		var o:Dictionary=objects[i]
		var sides:=[0,0]
		var at:=City.spot(i)
		for u in b.units:
			if u.combat_ready() and u.position.distance_squared_to(at)<90*90:sides[u.team]+=1
		var team:=0 if sides[0]>0 and sides[1]==0 else (1 if sides[1]>0 and sides[0]==0 else -1)
		if team>=0 and team!=o.side:
			if o.captor!=team:o.claim=0
			o.captor=team
			o.claim+=0.5
			if o.claim>=5:
				o.side=team
				o.claim=0
				if i==keep:b.fort_owner=team
		else:o.claim=0
		if i==keep:
			held=held+0.5 if team==1-defender and o.side==team else 0
		if grid[i]==10 and o.hp>0:
			food[o.side]=minf(150,food[o.side]+0.32)
			for u in b.units:
				if u.combat_ready() and u.team==o.side and u.position.distance_to(at)<110 and u.rations<98 and food[o.side]>=0.7:
					u.rations=minf(100,u.rations+1.4)
					food[o.side]-=0.7
		if grid[i]==8 and sides[o.side]>0 and o.hp>0:
			o.cool-=0.5
			if o.cool<=0:
				for e in b.units:
					if e.team!=o.side and e.combat_ready() and b._known(o.side,e) and e.position.distance_to(at)<280:
						b._spawn_arrow(at,e.position,e.id,9.0)
						o.cool=2
						break
	b.decor.queue_redraw()
func gate()->int:
	return grid.find(7)
func bot(u)->bool:
	var slot:int=u.id%24
	if b.scenario==10 and Net.sandbox_limit==3 and slot<10 and not b.objective_points.is_empty():
		var point:Vector2=b.objective_points[0]
		var goal:Vector2=b.mapgen.nearest_walkable(point+Vector2((slot%3-1)*30,(slot/3-1)*30))
		if not b.mapgen.path(u.position,goal).is_empty():
			if b._nearest_enemy(u,120)!=null:return false
			if u.order_kind==0 and u.position.distance_to(goal)>40:
				leave(u)
				jobs.erase(u.id)
				b._march(u,goal)
			return true
	if u.team==defender and slot<10:
		var breach:=-1
		var count:=0
		for i in objects:
			if grid[i] in [6,7] and objects[i].hp<=0:
				count+=1
				if breach<0:breach=i
		if breach>=0:
			var anchor:=City.spot(keep) if count>=2 or u.morale<40 else City.spot(breach).move_toward(City.spot(keep),70)
			var goal:Vector2=b.mapgen.nearest_walkable(anchor+Vector2((slot%3-1)*38,(slot/3-1)*38))
			if b._nearest_enemy(u,125)!=null:
				leave(u)
				jobs.erase(u.id)
				return false
			if u.position.distance_to(goal)>50 and (u.order_kind!=1 or u.order_pos.distance_to(goal)>15):
				leave(u)
				jobs.erase(u.id)
				b._march(u,goal)
			return true
	if jobs.has(u.id):return true
	if u.team==defender:
		if b._nearest_enemy(u,200)!=null:return false
		if u.order_kind==0:
			var target:=keep
			if slot%4==0 and grid.has(8):target=grid.find(8)
			elif slot%4==1 and grid.has(10):target=grid.find(10)
			order(u.team,[u.id],target)
		return true
	var entrance:=gate()
	if entrance>=0 and blocked(entrance):
		if u.type>=5 or slot%4==0:
			var target:=entrance
			if u.type==8:
				target=grid.find(6)
				if target<0:return false
			order(u.team,[u.id],target)
		elif u.order_kind==0:
			var rally:Vector2=b.mapgen.nearest_walkable(City.spot(entrance)+Vector2(-145,((slot%5)-2)*60))
			b._march(u,rally)
		return true
	if b._nearest_enemy(u,160)!=null:return false
	if u.order_kind==0:order(u.team,[u.id],keep)
	return true
func draw(c:CanvasItem):
	for i in grid.size():
		var rect:=Rect2(City.spot(i)-Vector2(30,30),Vector2(60.2,60.2))
		var t:=int(grid[i])
		if objects.has(i):
			var o:Dictionary=objects[i]
			if o.hp<=0:
				City.tile(c,5,rect)
				for j in 5:c.draw_circle(rect.position+Vector2(8+j*9,15+(i+j*7)%32),4,Color("#726d60"))
				continue
			if t==7 and gates.get(i,false):t=5
			City.tile(c,t,rect)
			if o.hp<o.max:
				var wear:float=1-o.hp/o.max
				for branch in 3:
					var start:=rect.position+Vector2(7+branch*16,8+(i+branch*11)%17)
					var end:=start+Vector2(5,16)*wear
					c.draw_line(start,end,Color("#302620"),1.8,true)
					c.draw_line(end,end+Vector2(-7,14)*wear,Color("#302620"),1.8,true)
			if o.hp<o.max*0.55:
				for puff in 3:
					var drift:=fmod(float(b.battle_time)*0.62+puff/3.0+i*0.31,1)
					c.draw_circle(rect.get_center()+Vector2(sin(drift*4+i)*5,-5-drift*28),3+drift*6,Color(0.24,0.23,0.2,(1-drift)*0.67))
				c.draw_circle(rect.get_center(),6,Color("#a94425"))
				c.draw_circle(rect.get_center()+Vector2(2,-3),3,Color("#efb64b"))
			if o.hp<o.max:
				c.draw_rect(Rect2(rect.position+Vector2(4,54),Vector2(52,3)),Color("#55463b"))
				c.draw_rect(Rect2(rect.position+Vector2(4,54),Vector2(52*o.hp/o.max,3)),Color("#dbad74"))
			if grid[i] in [8,10,11]:
				c.draw_rect(Rect2(rect.position+Vector2(4,4),Vector2(17,10)),b.Squad.TEAM_COL[o.side])
		else:City.tile(c,t,rect)
func state(team:int)->Dictionary:
	var inside:={}
	for u in b.units:
		if u.inside>=0 and (u.team==team or b._known(team,u)):inside[u.id]=u.inside
	var seen:={}
	for i in objects:
		if b.intel.visible[team][b.intel.index(City.spot(i))]:
			var o:Dictionary=objects[i]
			seen[i]=[roundi(o.hp),o.side,gates.get(i,false),docks.has(i)]
	var shots:=[]
	for bolt in bolts:
		if b.intel.visible[team][b.intel.index(bolt.a)]:shots.append(bolt.duplicate())
	return {"shots":shots,"inside":inside,"seen":seen,"food":food[team],"held":held}
func receive(packet:Dictionary):
	if packet.is_empty():return
	bolts=packet.get("shots",[])
	for u in b.units:
		u.inside=int(packet.get("inside",{}).get(u.id,-1))
		u.tower_watch=u.inside>=0 and grid[u.inside]==8
	for i in packet.seen:
		if not objects.has(i):continue
		var v:Array=packet.seen[i]
		var before:=blocked(i)
		objects[i].hp=v[0]
		objects[i].side=v[1]
		gates[i]=v[2]
		if v[3]:docks[i]=-1
		else:docks.erase(i)
		if before!=blocked(i):
			set_cell(i)
			revision+=1
	food[b.my_team]=packet.food
	held=packet.held
	b.decor.queue_redraw()
