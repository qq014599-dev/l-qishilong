extends "res://game/labs/playable_ford/mission_hud.gd"
const RouteRules = preload("res://game/labs/ford_counterplay/route_assault.gd")
const RouteFont = preload("res://game/labs/ford_counterplay/RouteUI.otf")
const TEAL := Color("#8ad9cf")

func text_route(message: String, p: Vector2, px: int, tone: Color = TEXT) -> void:
	draw_string(RouteFont,p+Vector2.ONE,message,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color(0,0,0,.81))
	draw_string(RouteFont,p,message,HORIZONTAL_ALIGNMENT_LEFT,-1,px,tone)

func center_route(message: String, x: float, y: float, px: int, tone: Color = TEXT) -> void:
	var width := RouteFont.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	text_route(message,Vector2(x-width*.5,y),px,tone)

# Parent uses these methods for both standard and route-specific notices.
func block_text(message: String, x: float, baseline: float, px: int, tone: Color = TEXT) -> void:
	text_route(message,Vector2(x,baseline),px,tone)

func center(message: String, x: float, y: float, px: int, tone: Color = TEXT) -> void:
	center_route(message,x,y,px,tone)

func _draw() -> void:
	super._draw()
	if not is_instance_valid(game) or not game.sim is RouteRules:
		return
	var k := minf(size.x/1100.0,size.y/620.0)
	if k<=0:
		return
	var w := size.x/k
	var h := size.y/k
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*k)
	var s = game.sim
	if not game.started:
		center_route("两种打法：正面速攻，或飞到阵侧争取更长破绽。",w*.5,h*.5+52,14,TEAL)
		return
	if s.stage==3:
		if s.push_route!=0:
			center_route("本局打法："+("绕侧切入" if s.push_route==s.FLANK else "正面压制"),w*.5,h*.5-68,14,TEAL)
		return

	var flank: bool = game.current_route==s.FLANK
	var r := Rect2(26,111,255,104)
	panel(r,Color(INK,.89))
	var covered: bool = s.ward_covers(Vector2(game.wyvern.position.x,game.wyvern.position.z))
	var title := "此面已被封住" if covered else ("侧翼角度已到" if flank else "当前：正面压制")
	text_route(title,Vector2(39,137),18,RED if covered else (TEAL if flank else GOLD))
	text_route("正面 2.5 秒  /  绕侧 4.8 秒",Vector2(39,160),14)
	var hint := "飞到红阵两侧的蓝环，再回瞄"
	var tint := MUTED
	if flank:
		hint = "命中 8 人，步兵推进更有利"
		tint = TEAL
	if s.opening_left()>0 and s.stage==1 and not s.push_ordered:
		hint = "破绽仍有效，先下令让步兵推进"
		tint = TEAL if s.opening_route==s.FLANK else GOLD
	elif s.ward_left()>0 and not s.guard_live() and s.stage<2:
		hint = "守军正在升起正面护盾"
		tint = GOLD
	elif s.turning() and s.stage<2:
		hint = "虚线预警：护盾即将转向"
		tint = GOLD
	elif s.guard_live() and s.stage<2:
		if covered:
			hint = "此面封住，换一侧再喷"
			tint = RED
		elif s.ward_face!=Vector2.LEFT:
			hint = "护盾已转向，桥头露出了"
			tint = TEAL
		else:
			hint = "护盾朝桥头，找侧面"
			tint = GOLD
	text_route(hint,Vector2(39,184),14,tint)
	if s.turning() and s.stage<2:
		hbar(Rect2(39,195,224,3),float(s.ward_turn_at-s.tick)/RouteRules.TURN_TELL,GOLD)
	if s.opening_left()>0 and s.stage==1 and not s.push_ordered:
		# Match the true route window, not the base scene's fixed 4.5 s divisor.
		panel(Rect2(w*.5-150,h-200,300,57),Color("#3a2a1d"))
		var opening_text := "侧翼破绽！按 F 推进" if s.opening_route==s.FLANK else "正面破绽！按 F 推进"
		center_route(opening_text,w*.5,h-171,21,TEAL if s.opening_route==s.FLANK else GOLD)
		hbar(Rect2(w*.5-121,h-157,242,4),float(s.opening_left())/s.window_for(s.opening_route),TEAL if s.opening_route==s.FLANK else GOLD)
	if game.flying_view and game.block_preview and s.stage<2 and s.opening_left()==0:
		center_route("此面有盾",w*.5,h*.5+35,15,RED)
