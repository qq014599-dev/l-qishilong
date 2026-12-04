extends "res://game/labs/playable_ford/mission_hud.gd"
const Lettering = preload("res://game/labs/ford_mission/MissionUI.otf")
const PARCH := Color("#e8dac0")
const JADE := Color("#99d2b7")
const VOID := Color("#10161b")
const LINE := Color("#9e8051")

func block_text(message: String, x: float, baseline: float, px: int, tone: Color = TEXT) -> void:
	draw_string(Lettering,Vector2(x+1,baseline+1),message,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color(0,0,0,.77))
	draw_string(Lettering,Vector2(x,baseline),message,HORIZONTAL_ALIGNMENT_LEFT,-1,px,tone)

func center(message: String,x: float,y: float,px: int,tone: Color = TEXT) -> void:
	block_text(message,x-Lettering.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*.5,y,px,tone)

func rule(x: float,y: float,width: float) -> void:
	draw_line(Vector2(x,y),Vector2(x+width,y),Color(LINE,.65),1.0,true)

func card(r: Rect2,tint: Color = Color(VOID,.91)) -> void:
	draw_rect(Rect2(r.position+Vector2(0,4),r.size),Color(0,0,0,.45))
	draw_rect(r,tint)
	draw_rect(r,Color(LINE,.56),false,1.0)
	draw_line(r.position,r.position+Vector2(r.size.x,0),Color(GOLD,.84),2.0)
	for corner in [r.position,r.position+Vector2(r.size.x,0),r.end,r.position+Vector2(0,r.size.y)]:
		draw_circle(corner,2.0,GOLD)

func _draw() -> void:
	if not is_instance_valid(game) or game.sim==null:
		return
	var k := minf(size.x/1100.0,size.y/620.0)
	if k<=0:
		return
	var w := size.x/k
	var h := size.y/k
	var x := w*.5
	var y := h*.5
	var s = game.sim
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*k)
	if not game.started:
		title(x,y,w,h)
		return
	if s.stage==3:
		report(x,y,w,h,s)
		return
	header(w,x,s)
	tactical_pins(s,k)
	flight_instruments(x,y,s)
	directive(x,h,s)
	ribbon(x,h,s)

func title(x: float,y: float,w: float,h: float) -> void:
	draw_rect(Rect2(0,0,w,h),Color(VOID,.40))
	card(Rect2(x-301,y-162,602,324),Color(VOID,.97))
	center("第一章  /  灰水河谷",x,y-113,17,GOLD)
	center("渡口突袭",x,y-49,56,PARCH)
	rule(x-239,y-22,478)
	center("桥另一端就是守军的盾阵。",x,y+13,19)
	center("从空中撕开缺口，让你的步兵拿下渡口。",x,y+43,18,MUTED)
	center("压制盾阵    /    命令推进    /    占领旗点",x,y+84,17,JADE)
	center("ENTER  /  单击出战",x,y+130,22,GOLD)

func header(w: float,x: float,s) -> void:
	card(Rect2(24,22,185,64))
	block_text("灰水河谷",38,49,22,PARCH)
	block_text("第一章 · 渡口突袭",39,72,14,GOLD)
	card(Rect2(x-181,22,362,64))
	var body := ["护送前队渡桥","龙息压制，步兵推进","地面部队接管旗点"]
	center(body[mini(s.stage,2)],x,50,21,PARCH)
	if s.stage==2:
		hbar(Rect2(x-120,66,240,3),absf(s.control),BLUE if s.victor==0 else RED)
	else:
		center("一   渡桥        二   接战        三   占旗",x,73,13,MUTED)
	card(Rect2(w-209,22,185,64))
	block_text("蓝军",w-194,46,14,BLUE)
	block_text("%02d"%s.counts[0],w-194,72,24,BLUE)
	block_text("红军",w-102,46,14,RED)
	block_text("%02d"%s.counts[1],w-102,72,24,RED)

func flight_instruments(x: float,y: float,s) -> void:
	if not game.flying_view:
		return
	var covered: bool = game.block_preview
	var hot: bool = s.stage==1 and not s.push_ordered and game.preview_hits>=6 and game.can_aim()
	var tone := RED if covered or hot else Color(TEXT,.85)
	var p := Vector2(x,y)
	draw_arc(p,11,0,TAU,28,Color(tone,.54),1.0,true)
	for v in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
		draw_line(p+v*8,p+v*16,tone,1.5,true)
	draw_circle(p,2.0,tone)
	# Priority: an actionable F window owns the message; do not also say X.
	if s.stage==1 and not s.push_ordered and s.opening_left()==0:
		if covered:
			center("此面有盾",x,y+31,15,RED)
		elif hot and s.ready_in()==0:
			center("X  压制",x,y+31,16,GOLD)

func directive_text(s) -> PackedStringArray:
	if s.stage==0:
		return PackedStringArray(["跟随前队", "WASD 飞行 · 鼠标或方向键瞄准。等蓝军到岸。"])
	if s.stage==2:
		return PackedStringArray(["旗点争夺" if s.victor==0 else "守军反推", "步兵到达旗圈才会结算，龙息不能占旗。"])
	if s.push_ordered:
		return PackedStringArray(["前队已收到号令", "蓝军正在争夺桥头。Tab 可切到俯视。"])
	if s.opening_left()>0:
		return PackedStringArray(["F  下令推进", "趁盾阵未复位，让蓝军冲过缺口。"])
	if s.turning():
		return PackedStringArray(["守军准备转盾", "虚线是预警，实线才会挡住龙息。"])
	if s.guard_live():
		var covered: bool = s.ward_covers(Vector2(game.wyvern.position.x,game.wyvern.position.z))
		return PackedStringArray(["此面已被封住", "绕开实线护盾，别把龙息用在有盾的一面。"]) if covered else PackedStringArray(["护盾没有挡住这里", "回瞄盾阵中央，准星变红后喷火。"])
	if s.impact_at>=0 and s.tick-s.impact_at<42 and s.contest_casts>0:
		if s.last_hit_count>0:
			return PackedStringArray(["龙息擦过阵边", "这次压制不够，下一口瞄准盾阵中央。"])
		return PackedStringArray(["龙息打空", "等准星变红再喷，先别急着下推进令。"])
	if s.expired_openings>0:
		return PackedStringArray(["上一次破绽已经关闭", "等龙息恢复后再次压制；破绽出现就按 F。"])
	return PackedStringArray(["瞄准红方盾阵", "准星变红后按 X。盾阵松动时再按 F。"])

func directive(x: float,h: float,s) -> void:
	var d := directive_text(s)
	var active: bool = s.stage==1 and not s.push_ordered and s.opening_left()>0
	var turning: bool = s.turning() and s.stage==1 and not s.push_ordered
	var color := GOLD if active or turning else TEXT
	card(Rect2(x-264,h-169,528,70),Color(VOID,.89))
	center(d[0],x,h-140,22,color)
	center(d[1],x,h-118,15,MUTED)
	if active:
		hbar(Rect2(x-155,h-111,310,3),float(s.opening_left())/s.window_for(s.opening_route),GOLD)
	elif turning:
		hbar(Rect2(x-155,h-111,310,3),float(s.ward_turn_at-s.tick)/s.TURN_TELL,GOLD)

func ribbon(x: float,h: float,s) -> void:
	card(Rect2(x-345,h-78,690,53),Color(VOID,.88))
	var breath := "龙息就绪" if s.ready_in()==0 else "龙息 %.1f 秒" % (s.ready_in()/30.0)
	block_text("X  "+breath,x-324,h-48,16,GOLD if s.ready_in()==0 else MUTED)
	block_text("F  步兵推进",x-158,h-48,16,GOLD if s.opening_left()>0 and s.stage==1 else MUTED)
	block_text("TAB  "+("俯视" if game.flying_view else "骑龙"),x+15,h-48,16,PARCH)
	block_text("WASD  飞行",x+146,h-48,16,PARCH)
	block_text("R  重开",x+263,h-48,16,MUTED)

func report(x: float,y: float,w: float,h: float,s) -> void:
	draw_rect(Rect2(0,0,w,h),Color(VOID,.44))
	card(Rect2(x-323,y-169,646,338),Color(VOID,.97))
	var won: bool = s.victor==0
	var tone := JADE if won else RED
	var outcome: PackedStringArray = s.outcome()
	center("灰水河谷  /  战报",x,y-124,17,GOLD)
	center("渡口已夺下" if won else "未能夺下渡口",x,y-59,46,tone)
	rule(x-273,y-39,546)
	center("蓝军余 %d/%d     红军余 %d/%d     龙息 %d 次" % [s.counts[0],s.half,s.counts[1],s.half,s.skill_casts],x,y-11,17,PARCH)
	center(outcome[0],x,y+33,25,tone)
	center(outcome[1],x,y+67,17,TEXT)
	rule(x-273,y+94,546)
	center("ENTER  /  R  再战",x,y+135,21,GOLD)
