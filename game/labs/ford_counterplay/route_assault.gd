extends "res://game/labs/playable_ford/assault.gd"
## Single battlefield, different approach angles to the same warded line.
const FRONT := 1
const FLANK := 2
const BLOCKED := 3
const FRONT_WINDOW := 75
const FLANK_WINDOW := 144
const WARD_DURATION := 225
const TURN_TELL := 36 # 1.2 seconds, before any new coverage.
const GUARD_COS := .69 # About 46 degrees on each side of the ward normal.
const WARD_CHARGE := 24
const FLANK_X : float = 32.0
const FLANK_SIDE : float = 12.0
var ward_until := -1
var ward_raised_at := -1
var ward_face := Vector2.LEFT
var ward_next := Vector2.ZERO
var ward_turn_at := -1
var opening_route := 0
var push_route := 0
var impact_kind := 0

func route_for(origin: Vector2, destination: Vector2) -> int:
	var delta := destination-origin
	var swept_side := absf(origin.y)>=FLANK_SIDE and absf(delta.y)>=11.0
	var side_angle := absf(delta.y)>=absf(delta.x)*.66
	return FLANK if origin.x>=FLANK_X and swept_side and side_angle else FRONT

func ward_left() -> int:
	return maxi(0,ward_until-tick)

func guard_live() -> bool:
	return tick>=ward_raised_at and ward_left()>0

func ward_center() -> Vector2:
	return pos[half+4]*2.0

func turning() -> bool:
	return guard_live() and ward_turn_at>tick

func ward_covers(origin: Vector2) -> bool:
	return guard_live() and ward_face.dot((origin-ward_center()).normalized())>=GUARD_COS

func observe_dragon(origin: Vector2) -> void:
	if not guard_live() or stage!=1 or push_ordered:
		return
	if ward_turn_at>=0 or ward_left()<=TURN_TELL:
		return
	if route_for(origin,ward_center())==FLANK and not ward_covers(origin):
		ward_next = Vector2(0.0,signf(origin.y))
		ward_turn_at = tick+TURN_TELL

func step() -> void:
	super.step()
	if ward_turn_at==tick and guard_live():
		ward_face = ward_next

func minimum_targets(route: int) -> int:
	return 8 if route==FLANK else 6

func window_for(route: int) -> int:
	return FLANK_WINDOW if route==FLANK else FRONT_WINDOW

func cast_from(origin: Vector2, at: Vector2) -> int:
	if phase==5 or ready_in()>0 or victor>=0:
		return -1
	var route := route_for(origin,at)
	var raw := targets_at(at)
	skill_casts += 1
	breath_ready = tick+COOLDOWN
	impact_at = tick
	var blocked := ward_covers(origin) and not raw.is_empty()
	impact_kind = BLOCKED if blocked else route
	impact_ids = PackedInt32Array() if blocked else raw
	last_hit_count = impact_ids.size()
	if last_hit_count>=minimum_targets(route) and not push_ordered:
		opening_route = route
		opening_until = tick+window_for(route)
		# The initial reaction faces the bridge; after that it can commit once.
		if route==FRONT and ward_left()==0:
			ward_face = Vector2.LEFT
			ward_next = Vector2.ZERO
			ward_turn_at = -1
			ward_raised_at = tick+WARD_CHARGE
			ward_until = tick+WARD_DURATION
	return last_hit_count

func order_push() -> bool:
	var possible := super.order_push()
	if possible:
		push_route = opening_route
	return possible

func engage() -> void:
	advance_fronts()
	combat_ticks += 1
	if combat_ticks%12!=0:
		return
	var exploiting: bool = tick<push_until
	var disrupted := opening_left()>0
	# Defenders cannot simultaneously lean into the melee and anchor the ward.
	# This makes the re-route viable with keyboard-only turning, not just mouse flicks.
	var blue_loss := 1 if disrupted or exploiting else (2 if guard_live() else 3)
	var red_loss := (6 if push_route==FLANK else 4) if exploiting else 1
	won_exchanges += int(exploiting)
	counts[0] = maxi(0,counts[0]-blue_loss)
	counts[1] = maxi(0,counts[1]-red_loss)
	morale = [float(counts[0])/half,float(counts[1])/half]
	if counts[0]<=18 or counts[1]<=18:
		victor = 0 if counts[0]>counts[1] else 1
		stage = 2
