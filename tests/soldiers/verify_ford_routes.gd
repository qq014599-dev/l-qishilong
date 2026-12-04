extends SceneTree
const PATH := "res://game/labs/ford_counterplay/route_assault.gd"
const CORE := Vector2(34,0)
const FRONT := Vector2(3,-1)
const SIDE := Vector2(33,16)
var failures := 0

func _initialize() -> void:
	call_deferred("verify")

func require(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ",message)

func steps(sim,n: int) -> void:
	for i in n:
		if sim.stage==3:
			break
		sim.step()

func battle(rules):
	var sim = rules.new()
	while sim.stage==0 and sim.tick<650:
		sim.step()
	return sim

func verify() -> void:
	if not ResourceLoader.exists(PATH):
		printerr("FAIL missing route rules")
		quit(1)
		return
	var rules = load(PATH)
	if not rules.can_instantiate():
		quit(1)
		return
	var front = battle(rules)
	require(front.route_for(FRONT,CORE)==front.FRONT,"spawn remains a valid frontal route")
	require(front.route_for(Vector2(3,16),CORE)==front.FRONT,"not a flank when still west")
	require(front.route_for(Vector2(22,9),CORE)==front.FRONT,"must get around the shield, not nudge sideways")
	require(front.route_for(SIDE,CORE)==front.FLANK and front.route_for(Vector2(33,-16),CORE)==front.FLANK,"either bank-side flank is valid")
	require(front.cast_from(FRONT,CORE)>=6 and front.opening_left()==front.FRONT_WINDOW,"short frontal opening")
	require(front.ward_left()>0 and front.counts==[50,50],"ward responds, breath does not kill")
	require(front.order_push(),"front order")
	steps(front,1000)
	require(front.victor==0 and front.stage==3 and front.control==1.0,"front wins only after infantry captures")
	var flank = battle(rules)
	require(flank.cast_from(SIDE,CORE)>=8 and flank.opening_left()==flank.FLANK_WINDOW,"longer and better aimed flank opening")
	require(flank.order_push(),"flank order")
	steps(flank,1000)
	require(flank.victor==0 and flank.stage==3 and flank.counts[0]>front.counts[0],"flank preserves more infantry")
	var ward = battle(rules)
	ward.cast_from(FRONT,CORE)
	steps(ward,ward.COOLDOWN)
	require(ward.opening_left()==0 and ward.ward_left()>0,"window closes while ward is live")
	require(ward.cast_from(FRONT,CORE)==0 and ward.impact_kind==ward.BLOCKED and not ward.order_push(),"repeat attack from ward-facing direction is denied")
	steps(ward,1000)
	require(ward.victor==1,"fire alone does not win")
	var exploit = battle(rules)
	exploit.cast_from(FRONT,CORE)
	steps(exploit,exploit.COOLDOWN)
	require(exploit.ward_left()>0 and exploit.cast_from(SIDE,CORE)>=8 and exploit.order_push(),"real flank bypasses frontal ward during its lifetime")
	steps(exploit,1000)
	require(exploit.victor==0 and exploit.stage==3,"rescue via side after frontal ward raised")
	var miss = battle(rules)
	require(miss.cast_from(SIDE,Vector2(34,18))==0 and not miss.order_push(),"scooting sideways isn't an auto-hit")
	steps(miss,1000)
	require(miss.victor==1,"miss costs the opening")
	print("ROUTES RULES front=",front.counts," flank=",flank.counts," rescue=",exploit.counts," failures=",failures)
	quit(int(failures>0))
