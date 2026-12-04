extends SceneTree

const ScenePath := "res://game/labs/ford_feedback/WyvernFordFieldSignals.tscn"
var fails := 0
var field

func _initialize() -> void:
	call_deferred("run")

func require(ok: bool,message: String) -> void:
	if not ok:
		fails += 1
		printerr("FAIL ",message)

func key(code: Key,down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func press(code: Key) -> void:
	key(code,true)
	key(code,false)

func frames(n: int,draw_each: bool = true) -> void:
	for f in n:
		field._physics_process(1.0/60.0)
		if draw_each:
			field._process(1.0/60.0)
	if not draw_each:
		field._process(1.0/60.0)

func to_contact() -> void:
	var steps := 0
	while field.sim.stage==0 and steps<1100:
		frames(1,false)
		steps += 1
	require(field.sim.stage==1,"units cross and contact in mission")

func aim_ground(xz: Vector2) -> void:
	var p: Vector3 = field.wyvern.position
	var d := xz-Vector2(p.x,p.z)
	var want_yaw := atan2(-d.x,-d.y)+asin(clampf(5.5/d.length(),-.99,.99))
	var change := wrapf(want_yaw-field.wyvern.look_yaw,-PI,PI)
	var turn := KEY_LEFT if change>0 else KEY_RIGHT
	key(turn,true)
	frames(abs(roundi(change*60.0/1.25)))
	key(turn,false)
	var dist := sqrt(maxf(1.0,d.length_squared()-5.5*5.5))+13.8
	var want_pitch := -atan2(p.y+5.5,dist)
	var move: float = want_pitch-field.wyvern.pitch
	var tilt := KEY_UP if move>0 else KEY_DOWN
	key(tilt,true)
	frames(abs(roundi(move*60.0/.91)))
	key(tilt,false)
	frames(35)

func run() -> void:
	var packed := load(ScenePath) as PackedScene
	field = packed.instantiate()
	root.add_child(field)
	if not "wyvern" in field:
		printerr("FAIL mission didn't instantiate its script")
		quit(1)
		return
	field.set_process(false)
	field.set_physics_process(false)
	press(KEY_ENTER)
	to_contact()
	press(KEY_H)
	require(not field.mission_ui.visible and field.text_off,"H removes HUD during real X/F play")
	var ready_y: float = field.guard_payload(50).r
	press(KEY_X)
	frames(2)
	require(field.battlefield_audio.count[0]==0 and field.battlefield_audio.count[3]==1,"impact foley starts first; delayed raising sound leaves room")
	require(field.sim.impact_kind==field.sim.FRONT and field.sim.last_hit_count>=6,"X from start produces frontal opening")
	frames(52)
	require(field.ward.visible and field.sim.guard_live(),"front ward visually raised after charge")
	var active_idx := 0
	var drop_idx: int = field.strategy.pressure_group[0]
	for i in range(50,50+field.sim.counts[1]):
		if not field.strategy.pressure_group.has(i):
			active_idx = i
			break
	if active_idx!=0:
		var elevated: float = field.guard_payload(active_idx).r
		var dropped: float = field.guard_payload(drop_idx).r
		require(field.squad.visuals.multimesh.visible_instance_count==50 and elevated>ready_y+.35 and dropped<elevated-.25,"untouched guards hold shields high while disrupted guards drop")
	else:
		require(false,"guard sample contains both reactions")
	require(field.battlefield_audio.count[0]==1 and field.battlefield_audio.count[2]==1,"raise and initial lock each play once")
	press(KEY_F)
	frames(450)
	require(field.sim.stage==3 and field.sim.victor==0,"frontal input path reaches flag result")
	require(field.sim.outcome()[0]=="正面速攻","win report names frontal play")
	require(field.mission_ui.visible,"report returns even after no-text play")
	var front_count: int = field.sim.counts[0]
	press(KEY_ENTER)
	require(field.started and field.sim.tick==0 and field.sim.loss_reason==&"","Enter from report starts clean immediately")
	press(KEY_R)
	require(field.sim.tick==0 and not field.ward.visible and field.started,"manual restart resets the ward and immediately redeploys")
	press(KEY_ENTER)
	key(KEY_W,true)
	key(KEY_D,true)
	frames(180)
	key(KEY_W,false)
	key(KEY_D,false)
	frames(35)
	var flank_spot: Vector3 = field.wyvern.position
	require(flank_spot.x>32.0 and flank_spot.z>12.0,"actual flight inputs reached the far side")
	aim_ground(Vector2(34.0,0.0))
	to_contact()
	print("ROUTE_INPUT pos=",flank_spot," aim=",field.aimed_at," hits=",field.preview_hits," route=",field.current_route)
	require(field.current_route==field.sim.FLANK and field.preview_hits>=8,"player returns aim from side")
	press(KEY_X)
	frames(2)
	require(field.sim.impact_kind==field.sim.FLANK and field.sim.opening_left()>field.sim.FRONT_WINDOW,"actual flank input creates longer window")
	press(KEY_F)
	frames(460)
	require(field.sim.victor==0 and field.sim.stage==3 and field.sim.counts[0]>=front_count,"flank path wins with a stronger ground outcome")
	require(field.sim.outcome()[0]=="侧翼突破","win report names flank play")
	press(KEY_R)
	require(field.started and field.sim.openings==0,"R from result starts next battle instead of a second confirmation")
	press(KEY_R)
	require(field.sim.opening_left()==0 and field.current_route==field.sim.FRONT,"no route state leaked into next match")
	press(KEY_ENTER)
	to_contact()
	press(KEY_X)
	key(KEY_W,true)
	key(KEY_D,true)
	for f in 210:
		frames(1)
		if field.sim.turning():
			break
	key(KEY_D,false)
	require(field.sim.turning() and field.ward_tell.visible,"side flight visibly signals upcoming ward turn")
	require(field.battlefield_audio.count[1]==1,"turn cue dispatched exactly once")
	key(KEY_SHIFT,true)
	frames(70)
	key(KEY_SHIFT,false)
	key(KEY_W,false)
	aim_ground(Vector2(29.0,1.0))
	print("WARD_INPUT pos=",field.wyvern.position," aim=",field.aimed_at," hit=",field.preview_hits," face=",field.sim.ward_face," stage=",field.sim.stage," ward=",field.sim.ward_left())
	require(field.sim.guard_live() and field.sim.ward_face==Vector2.DOWN and not field.ward_tell.visible,"flight commits ward to the bait side")
	var soldier_idx: int = field.sim.half
	var side_pose: Transform3D = field.strategy.get_fighting_pose(soldier_idx,field.squad.bodies[soldier_idx].global_transform)
	require((-side_pose.basis.z).dot(Vector3.BACK)>.90 and field.battlefield_audio.count[2]==2,"physical soldiers face the committed flank and lock cue fired once per orientation")
	require(not field.block_preview and field.preview_hits>=field.sim.minimum_targets(field.current_route),"aiming from behind the turned shield exposes ground targets")
	press(KEY_X)
	frames(2)
	press(KEY_F)
	frames(460)
	require(field.sim.stage==3 and field.sim.control==1.0,"keyboard bait, breath and ordered infantry win")
	require(field.sim.outcome()[0]=="诱盾成功","result recognizes a turned shield bypass")
	press(KEY_ENTER)
	to_contact()
	require(field.mission_ui.directive_text(field.sim)[0]=="瞄准红方盾阵","neutral coaching leads to aim")
	press(KEY_X)
	frames(2)
	require(field.mission_ui.directive_text(field.sim)[0]=="F  下令推进","opening flips to actionable F prompt")
	# Deliberately never order. A later failed cast must not erase opening evidence.
	frames(216)
	press(KEY_X)
	frames(2)
	require(field.battlefield_audio.count[4]==1,"explicit frontal ward block plays distinct foley exactly once")
	frames(650)
	require(field.sim.stage==3 and field.sim.loss_reason==&"expired" and field.sim.expired_openings==1,"loss correctly identifies unused opening")
	press(KEY_ENTER)
	to_contact()
	frames(650)
	require(field.sim.stage==3 and field.sim.loss_reason==&"no_support" and field.sim.openings==0,"unassisted loss is distinct and reset is clean")
	press(KEY_ENTER)
	to_contact()
	key(KEY_UP,true)
	frames(36)
	key(KEY_UP,false)
	# Use valid ground aim that does not overlap the formation.
	aim_ground(Vector2(16.0,16.0))
	press(KEY_X)
	frames(2)
	require(field.mission_ui.directive_text(field.sim)[0]=="龙息打空","miss has an immediate cue before the report")
	frames(650)
	require(field.sim.stage==3 and field.sim.contest_casts==1 and field.sim.loss_reason==&"miss","air support aimed off the formation gives miss report")
	print("WORLD SIGNAL INPUT failures=",fails)
	field.queue_free()
	await process_frame
	quit(int(fails>0))
