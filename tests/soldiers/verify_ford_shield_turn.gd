extends SceneTree
const Rules = preload("res://game/labs/ford_counterplay/route_assault.gd")
const BRIDGE := Vector2(3,0)
const BANK := Vector2(34,17)
const FAR_BANK := Vector2(34,-17)
const TARGET := Vector2(34,0)
var fails := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		fails += 1
		printerr("FAIL ",message)

func step_n(sim,n: int) -> void:
	for i in n:
		sim.step()

func primed():
	var sim = Rules.new()
	while sim.stage==0:
		sim.step()
	sim.cast_from(BRIDGE,TARGET)
	step_n(sim,sim.COOLDOWN)
	return sim

func run() -> void:
	var fast = primed()
	fast.observe_dragon(BANK)
	check(fast.turning() and fast.ward_covers(BRIDGE) and not fast.ward_covers(BANK),"tell changes no coverage")
	step_n(fast,fast.TURN_TELL-1)
	check(fast.turning() and not fast.ward_covers(BANK),"boundary one tick before")
	check(fast.cast_from(BANK,TARGET)>=8 and fast.order_push(),"quick flank lands just before the shield closes")
	step_n(fast,500)
	check(fast.stage==3 and fast.control==1.0,"infantry capture after beating the close")
	var late = primed()
	late.observe_dragon(BANK)
	var turn_at: int = late.ward_turn_at
	step_n(late,late.TURN_TELL)
	late.observe_dragon(FAR_BANK)
	check(late.ward_turn_at==turn_at and late.ward_covers(BANK) and not late.ward_covers(BRIDGE) and not late.ward_covers(FAR_BANK),"one committed turn, front and other side exposed")
	check(late.cast_from(BANK,TARGET)==0 and late.impact_kind==late.BLOCKED and not late.order_push(),"same flank denied at exact lock")
	var reroute = primed()
	reroute.observe_dragon(FAR_BANK)
	step_n(reroute,reroute.TURN_TELL)
	check(reroute.ward_covers(FAR_BANK) and not reroute.ward_covers(BANK),"either side symmetric")
	check(reroute.cast_from(BRIDGE,TARGET)>=6 and reroute.order_push(),"bait then attack from bridge")
	step_n(reroute,500)
	check(reroute.stage==3 and reroute.victor==0 and reroute.control==1.0,"bait preview reaches infantry victory")
	var expire = primed()
	expire.observe_dragon(BANK)
	step_n(expire,expire.WARD_DURATION)
	check(not expire.guard_live() and not expire.ward_covers(BANK),"expired ward does not block")
	print("WARD TURN quick=",fast.counts," bait=",reroute.counts," failures=",fails)
	quit(int(fails>0))
