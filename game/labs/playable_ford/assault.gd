extends "res://game/labs/benchmark/encounter.gd"
## Playable hundred-unit rules. Benchmark replay is intentionally unchanged.
const OPEN_TICKS := 135
const COOLDOWN := 105
const RADIUS := 4.9
const PUSH_TICKS := 220
const FLAG := Vector2(15.7,-5.8)
var opening_until := -1
var breath_ready := 0
var push_until := -1
var push_at := -1
var push_line := PackedVector2Array()
var skill_casts := 0
var won_exchanges := 0
var push_ordered := false
var last_hit_count := 0
var stage := 0 # 0 deploy, 1 contest, 2 secure, 3 result

func opening_left() -> int:
	return maxi(0,opening_until-tick)

func ready_in() -> int:
	return maxi(0,breath_ready-tick)

func targets_at(where: Vector2) -> PackedInt32Array:
	var targets := PackedInt32Array()
	for i in range(half,half+counts[1]):
		if (pos[i]*2.0).distance_squared_to(where) <= RADIUS*RADIUS:
			targets.append(i)
	return targets

func cast_breath(where: Vector2) -> int:
	if phase == 5 or ready_in()>0:
		return -1
	if victor >= 0:
		return -1
	breath_ready = tick + COOLDOWN
	skill_casts += 1
	impact_at = tick
	impact_ids = targets_at(where)
	last_hit_count = impact_ids.size()
	# Fire disrupts the shield line. It never kills infantry or owns the flag.
	if last_hit_count>=6 and not push_ordered:
		opening_until = tick+OPEN_TICKS
	return last_hit_count

func order_push() -> bool:
	if stage != 1 or opening_left() <= 0 or push_ordered:
		return false
	push_ordered = true
	push_at = tick
	push_line = pos.duplicate()
	opening_until = -1
	push_until = tick+PUSH_TICKS
	return true

func advance_fronts() -> void:
	if not push_ordered:
		return
	for side in 2:
		for j in counts[side]:
			var row := floori(j/10.0)
			var first := 0.0 if side==0 else 6.0
			var progress := smoothstep(first+row*4.0,54.0+row*4.0,float(tick-push_at))
			var i: int = side*half+j
			# Squads advance and yield in rank order, using the same positions as
			# the player aim and the final objective test.
			var distance := 2.25 if side==0 else 2.75
			pos[i] = push_line[i]+Vector2(distance*progress,0.0)

func engage() -> void:
	advance_fronts()
	combat_ticks += 1
	if combat_ticks%12 != 0:
		return
	var exploiting: bool = tick<push_until
	var disrupted := opening_left()>0
	var attackers_lost := 1 if disrupted or exploiting else 3
	var defenders_lost := 4 if exploiting else 1
	won_exchanges += int(exploiting)
	counts[0] = maxi(0,counts[0]-attackers_lost)
	counts[1] = maxi(0,counts[1]-defenders_lost)
	morale = [float(counts[0])/half,float(counts[1])/half]
	if counts[0]<=18 or counts[1]<=18:
		victor = 0 if counts[0]>counts[1] else 1
		stage = 2

func secure() -> void:
	var present := 0
	for j in counts[victor]:
		var i: int = victor*half+j
		var angle := float(j)*2.39996
		var radius := 0.8+sqrt(float(j))*.54
		var target := FLAG + Vector2(cos(angle),sin(angle))*radius
		pos[i] = pos[i].move_toward(target,.095)
		present += int(pos[i].distance_squared_to(FLAG)<15.0)
	# This ring only fills after victorious infantry physically get there.
	if present>=mini(6,counts[victor]):
		control = move_toward(control,1.0 if victor == 0 else -1.0,.014)
	if absf(control)>=1.0:
		stage = 3
		phase = 5

func step() -> void:
	if phase == 5:
		return
	tick += 1
	match stage:
		0:
			formation_step()
			if phase == 4:
				contact_at = tick
				stage = 1
		1: engage()
		2: secure()
