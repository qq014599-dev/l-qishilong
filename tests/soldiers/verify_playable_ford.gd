extends SceneTree

const RULES := "res://game/labs/playable_ford/assault.gd"
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL ",label)

func advance(sim, limit: int, stop_at_contact: bool = false) -> void:
	for i in limit:
		sim.step()
		if sim.phase == 5 or (stop_at_contact and sim.contact_at >= 0):
			return

func run() -> void:
	if not ResourceLoader.exists(RULES):
		printerr("FAIL the playable assault rules do not exist")
		quit(1)
		return
	var rules = load(RULES)
	if not rules is Script or not rules.can_instantiate():
		printerr("FAIL could not load playable assault rules")
		quit(1)
		return
	var waiting = rules.new()
	check(not waiting.order_push(), "cannot push before deploying")
	advance(waiting,1600)
	check(waiting.phase==5 and waiting.victor==1, "inaction has a real loss")
	check(waiting.impact_at==-1 and waiting.skill_casts==0, "no automated breath")
	var solo = rules.new()
	advance(solo,700,true)
	var blue_before: int = solo.counts[0]
	var red_before: int = solo.counts[1]
	check(not solo.order_push(),"push without suppression cannot open defenses")
	check(solo.cast_breath(Vector2(33,0)) >= 8,"front breath suppresses visible enemy")
	check(solo.counts==[blue_before,red_before], "breath alone does not claim ground or erase soldiers")
	check(solo.cast_breath(Vector2(33,0)) == -1, "cooldown prevents spam")
	advance(solo,1400)
	check(solo.victor==1 and solo.phase==5, "breath without infantry follow-up loses")
	var win = rules.new()
	advance(win,700,true)
	win.cast_breath(Vector2(33,0))
	check(win.order_push(), "push works after properly aimed breath")
	check(not win.order_push(), "same opening cannot be spent twice")
	var front_before: float = win.pos[4].x
	var guard_before: float = win.pos[win.half+4].x
	advance(win,40)
	check(win.pos[4].x>front_before+.65,"order moves blue infantry through the opening on the field")
	check(win.pos[win.half+4].x>guard_before+.65,"red front physically yields ground")
	advance(win,1600)
	check(win.phase==5 and win.victor==0 and is_equal_approx(win.control,1.0),"coordinated assault wins and captures")
	check(win.counts[0]>0 and win.counts[0]<50,"blue still pays a combat cost")
	var miss = rules.new()
	advance(miss,700,true)
	check(miss.cast_breath(Vector2(8,14))==0 and not miss.order_push(), "miss neither creates a window nor damages friendlies")
	advance(miss,1600)
	check(miss.victor==1, "miss cannot equal a correct strike")
	var spam = rules.new()
	advance(spam,700,true)
	for i in 1600:
		if spam.ready_in()==0 and spam.stage==1:
			spam.cast_breath(Vector2(33,0))
		spam.step()
		if spam.phase==5:
			break
	check(spam.skill_casts>=3 and spam.victor==1,"repeated suppression cannot replace infantry follow-up")
	var expired = rules.new()
	advance(expired,700,true)
	expired.cast_breath(Vector2(33,0))
	advance(expired,int(expired.OPEN_TICKS)+1)
	check(not expired.order_push(), "opening expires")
	print("FORD_PLAY_TEST outcomes waiting=%d solo=%d combo=%d miss=%d combo_alive=%s ticks=%d failures=%d" % [waiting.victor,solo.victor,win.victor,miss.victor,win.counts,win.tick,failures])
	quit(int(failures>0))
