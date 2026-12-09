extends Node
# Local-player command staff. All resulting orders use the ordinary battle command channel.
const FILE := "user://command_staff.cfg"
const NAMES := ["Тимур","Арслан","Бекзат","Рустам","Айдар","Саид"]
const WINGS := ["Левая рука","Правая рука"]
const STATS := [[65,95,85,70,90],[95,55,80,90,75],[71,87,76,82,78],[84,74,93,73,88],[66,84,88,86,81],[80,82,80,84,95]]
const TRAITS := ["Осторожный","Агрессивный","Разведчик","Стойкий","Расчётливый","Наставник"]
const MODES := ["Ручное управление","Поддерживать строй","Тактическая самостоятельность","Полная самостоятельность"]
const GOALS := ["Удерживать позицию","Занять замок","Разведать фланг","Прикрыть генерала"]
const REPORTS := ["Начало операции","Угроза окружения","Большие потери","Перемещение","Запрос на отход","Смена строя"]
const RANKS := ["Сотник","Тысячник","Воевода","Маршал"]
var b
var cfg := ConfigFile.new()
var assigned_to := {}
var locked := {}
var leases := {}
var ai_orders := {}
var reconsider := [false,false]
var holder := [0,1]
var bearer := [-1,-1]
var deputy := [-1,-1]
var mode := [2,3]
var policy := [1,1]
var goal := [0,1]
var masks := [23,23]
var pause_request := [false,false]
var pending := [{},{}]
var active := [{},{}]
var due := [0.0,0.0]
var wait := 0.0
var clock := 0.0
var editing := -1
var sending := false
var finished := false
var journal: Array = []
var last_message := ""
var last_wing := 0
var repeated := {}
var participated := {}
var killed := {}
var ui_view
var menu_host

func setup(battle) -> void:
	b = battle
	cfg.load(FILE)
	for w in 2:
		mode[w] = cfg.get_value(str(w),"mode",mode[w])
		policy[w] = cfg.get_value(str(w),"policy",1)
		masks[w] = cfg.get_value(str(w),"reports",23)
		pause_request[w] = cfg.get_value(str(w),"pause",false)
		if Net.campaign:
			holder[w] = cfg.get_value("campaign","officer"+str(w),w)
	if b != null:
		default_split()
		for w in 2:
			bearer[w] = members(w)[0]
			participated[holder[w]] = true
		refresh_flags()
	ui_view = preload("res://scripts/command_ui.gd").new()
	add_child(ui_view)
	ui_view.setup(self)

# Два флага полководцев над отрядами-знаменосцами левой и правой руки.
func refresh_flags() -> void:
	if b == null:
		return
	for u in b.units:
		if u.team == b.my_team and not u.officer_title.is_empty():
			u.set_officer("", -1)
	for w in 2:
		if holder[w] < 0 or bearer[w] < 0:
			continue
		var u = b.by_id.get(bearer[w])
		if u != null and u.combat_ready() and u.banner_title.is_empty():
			u.set_officer("%s · %s" % [NAMES[holder[w]], WINGS[w]], w)

func save_settings() -> void:
	for w in 2:
		for pair in [["mode",mode[w]],["policy",policy[w]],["reports",masks[w]],["pause",pause_request[w]]]:
			cfg.set_value(str(w),pair[0],pair[1])
	cfg.save(FILE)

func members(w: int) -> Array:
	var ids := []
	for u in b.units:
		if u.team == b.my_team and u.combat_ready() and assigned_to.get(u.id,-1)==w:
			ids.append(u.id)
	return ids

func default_split() -> void:
	var ids: Array = []
	for u in b.units:
		if u.team==b.my_team and u.combat_ready(): ids.append(u.id)
	ids.sort_custom(func(a,c): return b.by_id[a].position.y < b.by_id[c].position.y)
	assign(ids,-1)
	var size := mini(6,floori(ids.size()/2.0))
	assign(ids.slice(0,size),0)
	assign(ids.slice(ids.size()-size),1)

func assign(ids: Array,w: int,seconds := 0) -> void:
	if w>=0 and holder[w]<0: return
	var cancel := []
	for id in ids:
		var u = b.by_id.get(id)
		if u==null or u.team!=b.my_team or not u.combat_ready(): continue
		var old: int = assigned_to.get(id,-1)
		if old>=0:
			pending[old]={}
			active[old]={}
		if w==-1 and ai_orders.has(id) and b.phase==1:
			cancel.append(id)
		ai_orders.erase(id)
		assigned_to[id]=w
		locked.erase(id)
		leases.erase(id)
		if seconds>0: leases[id]=clock+seconds
	if not cancel.is_empty():
		sending=true
		b.issue({"t":"hold","ids":cancel,"staff_order":true})
		sending=false
	if w>=0:
		pending[w]={}
		due[w]=clock+5
	if ids.size()>0:
		record(maxi(w,0),"Передано отрядов: %d → %s" % [ids.size(),WINGS[w] if w>=0 else "генерал"],-1)

func give(ids: Array, w: int, seconds := 0) -> void:
	# Передача отрядов игроком: с понятным сообщением на экране
	var ok: Array = []
	for id in ids:
		var u = b.by_id.get(id)
		if u != null and u.team == b.my_team and u.combat_ready():
			ok.append(id)
	if ok.is_empty():
		b._toast("Сначала выберите свои отряды: коснитесь отряда или нажмите «Обвести»")
		return
	if w >= 0 and holder[w] < 0:
		b._toast("%s: полководец выбыл, передать некому" % WINGS[w])
		return
	assign(ok, w, seconds)
	if w < 0:
		b._toast("Вы забрали %d отр. под своё управление" % ok.size())
		return
	var text := "%s (%s) получает %d отр." % [WINGS[w], NAMES[holder[w]], ok.size()]
	if seconds > 0:
		text += " на %d с" % seconds
	if mode[w] == 0:
		text += "\nВключено ручное управление: полководец сам действовать не будет (настройка в «Штабе»)"
	else:
		text += "\nЗадача: «%s». Сменить задачу можно в «Штабе»" % GOALS[goal[w]]
	b._toast(text)

func resize_wing(w:int,n:int) -> void:
	var current := members(w)
	if n<current.size(): assign(current.slice(n),-1)
	elif n>current.size():
		var pool := members(-1)+members(1-w)
		assign(pool.slice(0,n-current.size()),w)

func record(w:int,msg:String,category:int) -> void:
	var stamp := "%02d:%02d" % [floori(clock/60),int(clock)%60]
	var key:="%d|%s"%[w,msg]
	var count:=1
	for i in range(journal.size()-1,-1,-1):
		var prev:Dictionary=journal[i]
		if clock-prev.time>45: break
		if prev.key==key:
			count=int(prev.count)+1
			journal.remove_at(i)
			break
	var display:=msg+(" ×%d"%count if count>1 else "")
	journal.append({"text":stamp+" · "+WINGS[w]+" · "+display,"wing":w,"time":clock,"count":count,"key":key})
	if journal.size()>180: journal.pop_front()
	if category>=0 and (int(masks[w]) & (1<<category)):
		last_message=msg
		last_wing=w
		if ui_view: ui_view.notice(w,display)

func center(ids:Array) -> Vector2:
	var pos:=Vector2.ZERO
	for id in ids: pos+=b.by_id[id].position
	return pos/maxi(1,ids.size())

func manual(cmd:Dictionary) -> void:
	if sending or cmd.t not in ["move","attack","defend","hold","withdraw","structure"]: return
	for id in cmd.get("ids",[]):
		var w:int=assigned_to.get(id,-1)
		if w<0: continue
		ai_orders.erase(id)
		locked[id]=cmd.t
		pending[w]={}
		active[w]={}
	record(0,"Прямой приказ генерала · %d отр." % cmd.get("ids",[]).size(),-1)

func available(w:int) -> Array:
	var ids:=members(w)
	return ids.filter(func(id): return not locked.has(id))

func on_pause() -> bool:
	for w in 2:
		if pause_request[w] and not pending[w].is_empty() and not pending[w].get("deferred",false):
			return true
	return false

func valid(w:int,p:Dictionary) -> bool:
	if p.is_empty() or holder[w]<0 or mode[w]==0: return false
	for id in p.ids:
		if assigned_to.get(id,-1)!=w or locked.has(id) or not b.by_id[id].combat_ready(): return false
	if p.get("retreat",false):
		var now:=0.0
		for id in p.ids: now+=b.by_id[id].morale
		if now/p.ids.size()>65: return false
	if p.enemy>=0:
		var e=b.by_id[p.enemy]
		if not e.combat_ready() or not b._known(b.my_team,e) or e.position.distance_to(p.dest)>210: return false
	return true

func tick(delta:float) -> void:
	if finished: return
	clock+=delta
	wait-=delta
	if wait>0: return
	wait=0.8
	for id in leases.keys():
		if clock>=leases[id]: assign([id],-1)
	for id in locked.keys():
		if locked[id] in ["move","attack"] and not b.orders.has(id):
			locked.erase(id)
	for w in 2:
		if holder[w]<0: continue
		if bearer[w]>=0 and not b.by_id[bearer[w]].combat_ready():
			killed[holder[w]]=true
			assign(members(w),-1)
			record(w,"Полководец выбыл. Войска возвращены генералу.",2)
			holder[w]=-1
			bearer[w]=-1
			pending[w]={}
			refresh_flags()
			continue
		if not pending[w].is_empty():
			if not valid(w,pending[w]) or unsafe(w,pending[w]):
				pending[w]={}
				record(w,"Обстановка изменилась. Запрос снят.",-1)
				if ui_view.panel.visible: ui_view.render.call_deferred()
			else: continue
		var running:Dictionary=active[w]
		if not running.is_empty():
			if not valid(w,running) or unsafe(w,running):
				halt_plan(w,running)
				continue
			if valid(w,running) and clock<running.until:
				if running.action=="defend": continue
				if center(running.ids).distance_to(running.dest)>90: continue
				record(w,"Назначенная позиция занята.",0)
			active[w]={}
		if clock<due[w] or mode[w]==0: continue
		var ids:=available(w)
		due[w]=clock+maxf(5,14-(traits(w)[3]-65)*0.16-xp(w)*0.06)
		if ids.is_empty():
			if members(w).is_empty():
				var advice:String="Отправьте разведку к замку." if w==1 else "Оставьте резерв рядом с генералом."
				var chief=b.by_id[b.my_team*b.ARMY_SIZE+b.COMMANDER_SLOT]
				if b._nearest_enemy(chief,230)!=null: advice="У генерала замечен противник. Верните часть резерва."
				elif b.fort_owner==b.my_team: advice="Замок наш. Назначьте отряд для обороны."
				event(w,"Совет: "+advice,0,60)
			continue
		var p:=plan(w,ids)
		if p.is_empty(): continue
		var reason:=conflict(w,p)
		if reason!="":
			event(w,reason,3,15)
			continue
		survey(w,p)
		if policy[w]==0 or (policy[w]==1 and p.major):
			pending[w]=p
			record(w,"Запрашиваю разрешение: "+p.title,-1)
			ui_view.notice(w,p.title+" · решение"+(" ×%d"%journal[-1].count if journal[-1].count>1 else ""))
		else: execute(w,p)

func event(w:int,msg:String,kind:int,interval:float) -> void:
	var key:=str(w)+msg
	if clock<float(repeated.get(key,-1000))+interval: return
	repeated[key]=clock
	record(w,msg,kind)

func xp(w:int)->int:
	return int(cfg.get_value(str(holder[w]),"xp",0)) if Net.campaign else 0

func traits(w:int) -> Array:
	return STATS[maxi(0,holder[w])]

func council(w:int) -> Dictionary:
	var ids:=members(w)
	var scouts:=0
	var bows:=0
	for id in ids:
		scouts+=int(b.by_id[id].type==3)
		bows+=int(b.by_id[id].type==1)
	var task:=0
	if b.scenario==2: task=3
	elif b.scenario==3 or (b.mapgen.open_field and traits(w)[0]>=80): task=1
	elif scouts>0: task=2
	elif bows==0 and traits(w)[0]>traits(w)[1]: task=1
	var place:String=b.MapGen.NAMES[b.mapgen.layout]
	var terrain:String="Северный мост и южный брод ограничивают переход." if not b.mapgen.open_field else "Подход к замку открыт с нескольких сторон."
	return {"task":task,"text":"%s · %s Отрядов %d, разведчиков %d, лучников %d. Предлагаю: %s."%[place,terrain,ids.size(),scouts,bows,GOALS[task]]}

func trace(p:Dictionary) -> PackedVector2Array:
	var start:=center(p.ids)
	var points:=PackedVector2Array([start])
	points.append_array(b.mapgen.path(start,p.dest))
	return points

func near_path(point:Vector2,path:PackedVector2Array,radius:float) -> bool:
	for i in range(1,path.size()):
		if path[i].is_equal_approx(path[i-1]): continue
		if Geometry2D.get_closest_point_to_segment(point,path[i-1],path[i]).distance_to(point)<radius:
			return true
	return false

func hazards(p:Dictionary,path:PackedVector2Array,w:int) -> Array:
	var ids:=[]
	if p.action!="move": return ids
	for u in b.units:
		if u.team!=b.my_team and u.combat_ready() and b._known(b.my_team,u) and near_path(u.position,path,120+minf(55,xp(w))):
			ids.append(u.id)
	return ids

func conflict(w:int,p:Dictionary) -> String:
	if p.action!="move": return ""
	var other:Dictionary=active[1-w] if not active[1-w].is_empty() else pending[1-w]
	if other.is_empty() or other.ids.is_empty(): return ""
	var route:=trace(p)
	var theirs:=trace(other)
	if other.action=="move":
		if not b.mapgen.open_field:
			for y in b.MapGen.CROSSINGS:
				var gate:=Vector2(b.mapgen._river_center(y),y)
				if near_path(gate,route,100) and near_path(gate,theirs,100):
					return "Пропускаю другое крыло у переправы."
		for i in range(1,route.size()):
			for j in range(1,theirs.size()):
				var cross=Geometry2D.segment_intersects_segment(route[i-1],route[i],theirs[j-1],theirs[j])
				if cross!=null and center(p.ids).distance_to(cross)<350 and center(other.ids).distance_to(cross)<350:
					return "Жду освобождения пересечения маршрутов."
	var chief=b.by_id[b.my_team*b.ARMY_SIZE+b.COMMANDER_SLOT]
	if center(p.ids).distance_to(chief.position)<320 and p.dest.distance_to(chief.position)>385 and other.dest.distance_to(chief.position)>385 and b._nearest_enemy(chief,520)!=null:
		var guards:=0
		for id in members(-1):
			if id!=chief.id and b.by_id[id].position.distance_to(chief.position)<285: guards+=1
		if guards<3: return "Сохраняю прикрытие фланга генерала."
	return ""

func survey(w:int,p:Dictionary) -> void:
	var path:=trace(p)
	p.path=path.slice(1)
	p["threats"]=hazards(p,path,w)
	p["bridge_down"]=b.mapgen.bridge_broken
	if not p.threats.is_empty():
		p.major=true
		p.risk="Высокая"

func unsafe(w:int,p:Dictionary) -> bool:
	if p.action!="move": return false
	var path:=trace(p)
	if path.size()<2 and center(p.ids).distance_to(p.dest)>80: return true
	if not b.mapgen.open_field and b.mapgen.bridge_broken and not p.get("bridge_down",false):
		var former:=PackedVector2Array([center(p.ids)])
		former.append_array(p.get("path",PackedVector2Array()))
		if near_path(Vector2(b.mapgen._river_center(390),390),former,115): return true
	for id in hazards(p,path,w):
		if id not in p.get("threats",[]): return true
	return false

func halt_plan(w:int,p:Dictionary) -> void:
	var ids:Array=p.ids.filter(func(id): return ai_orders.has(id) and not locked.has(id) and assigned_to.get(id,-1)==w and b.by_id[id].combat_ready())
	if not ids.is_empty():
		sending=true
		b.issue({"t":"hold","staff_order":true,"ids":ids})
		sending=false
	active[w]={}
	due[w]=clock+3
	event(w,"Марш остановлен: изменился риск на маршруте.",1,4)

func plan(w:int,ids:Array) -> Dictionary:
	var pos:=center(ids)
	var morale:=0.0
	var losses:=0.0
	for id in ids:
		morale+=b.by_id[id].morale
		losses+=1.0-b.by_id[id].hp/b.by_id[id].max_hp
	morale/=ids.size()
	losses/=ids.size()
	var enemy=-1
	var nearby:=0
	var radius:float=220+traits(w)[0]*1.8
	for u in b.units:
		if u.team==b.my_team or not u.combat_ready() or not b._known(b.my_team,u): continue
		var d:float=u.position.distance_to(pos)
		if d<270: nearby+=1
		if d<radius:
			enemy=u.id
			radius=d
	var pressure:bool=nearby>=maxi(2,ids.size())
	if pressure: event(w,"Угроза окружения.",1,35)
	if losses>0.36: event(w,"Большие потери.",2,40)
	var dest:=pos
	var title: String=GOALS[goal[w]]
	var major:=false
	var action:="move"
	if mode[w]==1:
		# Regroup only units whose general-issued movement has completed.
		if ids.size()<2: return {}
		var spread:=0.0
		for id in ids: spread=maxf(spread,b.by_id[id].position.distance_to(pos))
		if spread<125+ids.size()*6: return {}
		title="Восстановить строй"
		enemy=-1
	elif morale<21+traits(w)[1]*0.24-(traits(w)[4]-75)*0.12 or (pressure and losses>0.30):
		dest=b.mapgen.nearest_walkable(b.HAMLETS[b.my_team])
		major=true
		title="Организованный отход к посёлку"
		enemy=-1
		event(w,"Боевой дух падает. Предлагаю отвод.",4,45)
	elif enemy>=0 and (mode[w]==3 or goal[w]==1) and not reconsider[w]:
		dest=b.by_id[enemy].position
		title="Атаковать замеченный отряд"
		action="attack"
		major=true
	else:
		enemy=-1
		var task:int=goal[w]
		if mode[w]==3 and not reconsider[w]: task=1 if traits(w)[0]>traits(w)[1] else 3
		match task:
			0: dest=pos
			1: dest=b.fort
			2: dest=Vector2(b.world.x*(0.56 if b.my_team==0 else 0.44),b.world.y*(0.23 if w==0 else 0.77))
			3: dest=b.by_id[b.my_team*b.ARMY_SIZE+b.COMMANDER_SLOT].position
		if task in [1,3]: dest.y+= -105 if w==0 else 105
		title=GOALS[task]
		if task==0: action="defend"
		elif dest.distance_to(pos)<70: return {}
		major=task==1 and ids.size()>=4
	if b.city and mode[w]>=2 and not title.begins_with("Организованный"):
		var entrance:int=b.city.gate()
		var cell:int=b.city.keep
		var operation:="Занять двор цитадели"
		if b.my_team!=b.city.defender and entrance>=0 and b.city.blocked(entrance):
			var engines:=ids.filter(func(id):return b.by_id[id].type>=5)
			if not engines.is_empty():
				cell=entrance
				operation="Осадный резерв к воротам"
				if engines.all(func(id):return b.by_id[id].type==8) and b.city.grid.has(6):
					cell=b.city.grid.find(6)
					operation="Подвести осадную башню"
				ids=engines
			else:cell=-1
		elif b.my_team==b.city.defender and b.city.grid.has(8):
			cell=b.city.grid.find(8) if w==0 else b.city.keep
			operation="Разместить гарнизон"
		if cell>=0:
			return {"ids":ids.duplicate(),"dest":b.City.spot(cell),"cell":cell,"enemy":-1,"title":operation,"major":true,"action":"structure","morale":roundi(morale),"risk":"Средняя"}
	var other:Dictionary=pending[1-w] if not pending[1-w].is_empty() else active[1-w]
	if not other.is_empty() and enemy>=0 and other.enemy==enemy:
		return {}
	return {"retreat":title.begins_with("Организованный"),"ids":ids.duplicate(),"dest":b.mapgen.nearest_walkable(dest),"enemy":enemy,"title":title,"major":major,"action":action,"morale":roundi(morale),"risk":"Высокая" if pressure or losses>0.35 else ("Средняя" if major else "Низкая")}

func execute(w:int,p:Dictionary) -> void:
	if not valid(w,p) or unsafe(w,p) or conflict(w,p)!="": return
	sending=true
	reconsider[w]=false
	for id in p.ids: ai_orders[id]=true
	if p.action=="move":
		var slots:=[]
		var origin:=center(p.ids)
		var spacing:float=66+(100-traits(w)[2])*0.5
		var cols:=ceili(sqrt(float(p.ids.size())))
		var dir:Vector2=origin.direction_to(p.dest)
		if dir.is_zero_approx(): dir=Vector2.RIGHT
		for i in p.ids.size():
			var offset:Vector2=dir.orthogonal()*(i%cols-(cols-1)*0.5)*spacing-dir*floori(float(i)/cols)*spacing
			slots.append(b._formation_slot(p.dest+offset,slots))
		b.issue({"t":"move","staff_order":true,"ids":p.ids,"pos":slots,"anchor":p.dest,"heading":dir,"formation":0,"attack_move":false})
	elif p.action=="structure":
		b.issue({"t":"structure","staff_order":true,"ids":p.ids,"cell":p.cell})
	elif p.action=="attack":
		b.issue({"t":"attack","staff_order":true,"ids":p.ids,"target":p.enemy})
	else:
		b.issue({"t":"defend","staff_order":true,"ids":p.ids})
	sending=false
	p["until"]=clock+50
	active[w]=p
	due[w]=clock+16
	record(w,p.title,5 if mode[w]==1 else (3 if not p.major and p.action=="move" else 0))

func decide(w:int,choice:String) -> void:
	var p:Dictionary=pending[w]
	if not valid(w,p) or (choice=="allow" and (unsafe(w,p) or conflict(w,p)!="")):
		record(w,"План снят. Требуется новая оценка маршрута.",1)
		pending[w]={}
		return
	match choice:
		"allow":
			pending[w]={}
			execute(w,p)
		"deny":
			pending[w]={}
			due[w]=clock+28
			goal[w]=(int(goal[w])+1)%GOALS.size()
			reconsider[w]=true
		"later":
			p["deferred"]=true
		"edit":
			editing=w
			p["deferred"]=true
			ui_view.close()
	record(w,{"allow":"Операция разрешена","deny":"План отклонён","later":"Решение отложено","edit":"Выберите новую цель на карте"}[choice],-1)

func edit_at(point:Vector2) -> void:
	var w:=editing
	editing=-1
	if w<0 or pending[w].is_empty(): return
	pending[w].dest=b.mapgen.nearest_walkable(point)
	pending[w]["path"]=b.mapgen.path(center(pending[w].ids),pending[w].dest)
	pending[w].enemy=-1
	pending[w].action="move"
	pending[w].title="Манёвр по плану генерала"
	survey(w,pending[w])
	pending[w].deferred=false
	ui_view.open(w)

func focus(w:int) -> void:
	var ids:=members(w)
	if bearer[w]>=0 and b.by_id[bearer[w]].combat_ready(): b._focus_camera(b.by_id[bearer[w]].position,1.1)
	elif not ids.is_empty(): b._focus_camera(center(ids),1.1)

func replace_officer(w:int) -> void:
	var ids:=members(-1)+members(w)
	if ids.is_empty(): return
	if deputy[w]>=0 and b.by_id[deputy[w]].combat_ready() and deputy[w] not in bearer:
		if deputy[w] not in ids: ids.append(deputy[w])
	var pick:int=deputy[w] if deputy[w] in ids else ids[0]
	if pick==bearer[1-w] and ids.size()>1: pick=ids[1]
	if pick==bearer[1-w]: return
	var next:int=(maxi(1,int(holder[w]))+1)%NAMES.size()
	for i in NAMES.size():
		if next not in holder and not killed.has(next): break
		next=(next+1)%NAMES.size()
	if next in holder or killed.has(next): return
	holder[w]=next
	bearer[w]=pick
	deputy[w]=-1
	assign([pick],w)
	refresh_flags()
	participated[next]=true
	record(w,"Назначен полководец "+NAMES[next],0)

func finish(winner:int) -> void:
	if finished: return
	finished=true
	if not Net.campaign: return
	for officer in participated:
		var key:=str(officer)
		var win:bool=winner==b.my_team
		var field:="wins" if win else ("draws" if winner<0 else "losses")
		cfg.set_value(key,field,int(cfg.get_value(key,field,0))+1)
		if not killed.has(officer):
			cfg.set_value(key,"xp",int(cfg.get_value(key,"xp",0))+(8 if win else 3))
		if win: cfg.set_value(key,"medals",int(cfg.get_value(key,"medals",0))+1)
	var next_roster:=holder.duplicate()
	for w in 2:
		if next_roster[w]<0 or killed.has(next_roster[w]):
			for candidate in NAMES.size():
				if candidate not in next_roster and not killed.has(candidate):
					next_roster[w]=candidate
					break
		cfg.set_value("campaign","officer"+str(w),next_roster[w])
	cfg.set_value("campaign","battles",int(cfg.get_value("campaign","battles",0))+1)
	cfg.save(FILE)
