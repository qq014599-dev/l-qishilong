extends Control
## Compact presentation independent of the legacy benchmark UI.
const TEXT := Color("#f3eddf")
const MUTED := Color("#bab8ac")
const GOLD := Color("#d8ae66")
const RED := Color("#e29980")
const BLUE := Color("#92bee3")
const INK := Color("#142026")
const CJK = preload("res://game/labs/playable_ford/FordUI.otf")
var game

func panel(rect: Rect2, tint: Color = Color(INK,.9)) -> void:
	draw_rect(rect,tint)
	draw_rect(rect,Color(GOLD,.30),false,1.0)

func block_text(message: String, x: float, baseline: float, px: int, tone: Color = TEXT) -> void:
	draw_string(CJK,Vector2(x+1,baseline+1),message,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color(0,0,0,.81))
	draw_string(CJK,Vector2(x,baseline),message,HORIZONTAL_ALIGNMENT_LEFT,-1,px,tone)

func center(message: String, x: float, y: float, px: int, tone: Color = TEXT) -> void:
	var width := CJK.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	block_text(message,x-width*.5,y,px,tone)

func hbar(rect: Rect2, portion: float, tone: Color) -> void:
	draw_rect(rect,Color(1,1,1,.13))
	draw_rect(Rect2(rect.position,Vector2(rect.size.x*clampf(portion,0.0,1.0),rect.size.y)),tone)

func field_tag(message: String, world: Vector3, hue: Color, k: float, above: bool = true) -> void:
	if game.camera.is_position_behind(world):
		return
	var pin: Vector2 = game.camera.unproject_position(world)/k
	var viewport := size/k
	if not Rect2(57,113,viewport.x-114,viewport.y-245).has_point(pin):
		return
	var box_width := CJK.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x + 22
	var y := pin.y-41.0 if above else pin.y+11.0
	var r := Rect2(pin.x-box_width*.5,y,box_width,26)
	draw_line(pin,Vector2(pin.x,r.end.y if above else r.position.y),Color(hue,.75),1.0,true)
	draw_circle(pin,2.5,hue)
	panel(r,Color(INK,.87))
	draw_rect(Rect2(r.position,Vector2(3,r.size.y)),hue)
	center(message,pin.x,y+18,14,hue)

func tactical_pins(sim,k: float) -> void:
	var scale := 2.0
	var blue : Vector2 = sim.pos[4]*scale
	var red : Vector2 = sim.pos[sim.half+4]*scale
	var flag : Vector2 = sim.FLAG*scale
	if not game.flying_view:
		field_tag("蓝军前队",Vector3(blue.x,1.0,blue.y),BLUE,k)
		field_tag("红方盾阵",Vector3(red.x,1.2,red.y),RED,k,false)
		field_tag("夺旗点",Vector3(flag.x,2.3,flag.y),GOLD,k)
	elif sim.stage==1 and sim.opening_left()==0 and not sim.push_ordered and game.preview_hits<6:
		field_tag("红方盾阵",Vector3(red.x,3.1,red.y),RED,k)
	elif sim.stage==2:
		field_tag("夺旗点",Vector3(flag.x,3.0,flag.y),GOLD,k)

func _draw() -> void:
	if not is_instance_valid(game) or game.sim==null:
		return
	# Compose against a reference area, then scale down for smaller viewports.
	var k := minf(size.x/1100.0,size.y/620.0)
	if k<=0:
		return
	var w := size.x/k
	var h := size.y/k
	var cx := w*.5
	var cy := h*.5
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*k)
	var sim = game.sim
	panel(Rect2(26,22,195,77))
	block_text("渡口突袭",40,50,24)
	block_text("战场试炼  /  第一幕",40,77,15,GOLD)
	var objective := "护送蓝军渡河"
	if sim.stage==1:
		objective = "前队推进中" if sim.push_ordered else "压制盾阵，命令前队推进"
	elif sim.stage==2:
		objective = "旗点争夺结束前保持警戒"
	elif sim.stage==3:
		objective = "渡口战报"
	var top_width := 344.0
	panel(Rect2(cx-top_width*.5,22,top_width,61))
	center(objective,cx,49,20)
	if sim.stage>=2:
		hbar(Rect2(cx-145,65,290,4),absf(sim.control),BLUE if sim.victor==0 else RED)
	else:
		var step_name := "渡桥" if sim.stage==0 else ("推进" if sim.push_ordered else "接战")
		center(step_name+"  /  占领渡口需地面部队入圈",cx,71,14,MUTED)
	panel(Rect2(w-221,22,195,77))
	block_text("蓝军",w-207,47,16,BLUE)
	block_text("红军",w-117,47,16,RED)
	block_text(str(sim.counts[0]),w-207,75,23,BLUE)
	block_text(str(sim.counts[1]),w-117,75,23,RED)

	if not game.started or sim.stage==3:
		overlay(cx,cy,sim)
		bottom(cx,h,sim)
		return

	tactical_pins(sim,k)
	if game.flying_view:
		var hot: bool = game.preview_hits>=6 and game.can_aim()
		var tone := RED if hot else Color(TEXT,.9)
		var cross := Vector2(cx,cy)
		draw_arc(cross,12,0,TAU,32,Color(tone,.62),1.2,true)
		for v in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
			draw_line(cross+v*10,cross+v*17,tone,1.4,true)
		draw_circle(cross,2.2,tone)
		if hot:
			center("锁住盾阵",cx,cy+35,15,RED)
	if sim.opening_left()>0 and sim.stage==1 and not sim.push_ordered:
		panel(Rect2(cx-150,h-200,300,57),Color("#3a2a1d"))
		center("破绽！  按 F 下令推进",cx,h-171,21,GOLD)
		hbar(Rect2(cx-121,h-157,242,4),float(sim.opening_left())/135.0,GOLD)
	elif game.notice_until>sim.tick:
		panel(Rect2(cx-228,h-177,456,39),Color(INK,.80))
		center(game.status_notice,cx,h-152,15,TEXT)
	bottom(cx,h,sim)

func bottom(cx: float, h: float, sim) -> void:
	var r := Rect2(cx-349,h-105,698,78)
	panel(r)
	var breath := "就绪" if sim.ready_in()==0 else "%.1f 秒"% (float(sim.ready_in())/30.0)
	block_text("X / 左键",r.position.x+17,h-74,18,GOLD)
	block_text("龙息 · "+breath,r.position.x+17,h-48,15)
	hbar(Rect2(r.position.x+17,h-36,146,2),1.0-float(sim.ready_in())/105.0,GOLD)
	block_text("F",r.position.x+190,h-74,18,GOLD)
	block_text("推进 · "+("已下令" if sim.push_ordered else "等破绽"),r.position.x+190,h-48,15)
	block_text("TAB / R",r.position.x+354,h-74,18,GOLD)
	block_text(("俯视" if game.flying_view else "骑龙")+" / 重开",r.position.x+354,h-48,15)
	block_text("WASD / E Q",r.position.x+510,h-74,18,GOLD)
	block_text("飞行 / 升降 · SHIFT 加速",r.position.x+510,h-48,15)

func overlay(cx: float, cy: float, sim) -> void:
	var r := Rect2(cx-292,cy-112,584,219)
	panel(r,Color(INK,.96))
	draw_line(Vector2(cx-65,cy-88),Vector2(cx+65,cy-88),GOLD,2.0)
	if not game.started:
		center("渡口突袭",cx,cy-38,38)
		center("龙息能打乱盾阵，只有步兵能夺下渡口。",cx,cy+3,18)
		center("移动鼠标或方向键瞄准。前队到岸后，龙息压制再下令。",cx,cy+32,15,MUTED)
		center("ENTER / 单击开始",cx,cy+76,21,GOLD)
	else:
		var won: bool = sim.victor==0
		center("渡口已夺下" if won else "渡口守军获胜",cx,cy-38,36,BLUE if won else RED)
		center("蓝军余 %d  /  红军余 %d  /  龙息 %d 次" % [sim.counts[0],sim.counts[1],sim.skill_casts],cx,cy+2,17)
		var verdict := "压制和号令衔接成功，步兵已占旗。" if won else (
			"前队没收到推进号令。盾阵被压制时按 F。" if sim.last_hit_count>=6 and not sim.push_ordered
			else "等前队到岸，瞄准盾阵中央再用龙息和 F。")
		center(verdict,cx,cy+32,16,MUTED)
		center("R / ENTER 再试一次",cx,cy+76,21,GOLD)
