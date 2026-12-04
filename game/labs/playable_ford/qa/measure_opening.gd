extends SceneTree
const Assault = preload("res://game/labs/playable_ford/assault.gd")
func _initialize():
	call_deferred("run")
func run():
	var base := Assault.new()
	while base.stage==0: base.step()
	for z in [-16,-12,-8,-4,0,4,8,12,16]:
		print("AIM front x=34 z=",z," hits=",base.targets_at(Vector2(34,z)).size())
	for sec in [0,1,2,3,4,5]:
		var battle := Assault.new()
		while battle.stage==0: battle.step()
		battle.cast_breath(Vector2(34,0))
		for i in sec*30: battle.step()
		var ordered := battle.order_push()
		while battle.phase!=5: battle.step()
		print("TIMING delay=",sec," ordered=",ordered," victor=",battle.victor," blue=",battle.counts[0]," red=",battle.counts[1]," end=",battle.tick)
	quit()
