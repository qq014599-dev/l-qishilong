extends "res://game/labs/ford/battle.gd"

const SEED = 41917
# Companies share one two-lane bridge. A 144-step launch separation exceeds
# the time for a 25-row company to clear the entry at 0.18 units/step.
const LAUNCH_INTERVAL = 144
const BRIDGE_SPEED = 0.18
const FIRST_LAUNCH = 96
const APPROACH_X = -8.0
const EXIT_X = 8.0
var relay = false
var relay_moved = PackedInt32Array()
var company_living = PackedInt32Array()
var company_arrived = PackedByteArray()
var relay_arrival_ticks = PackedInt32Array()
var latest_arrival = -1
var gate_company = 0
var launch_times = PackedInt32Array()
var stage_times = PackedInt32Array()
var exit_times = PackedInt32Array()
var spread_times = PackedInt32Array()
var company_total = 0
var tick = 0
var settled = false
var indexed_company = -1
var fixed_cells = {}
var touched = {}
var impact_ids = PackedInt32Array()
var impact_at = -1
var contact_at = -1
var aim_z = 0.0
var formation_us = 0
var combat_us = 0
var event_us = 0

func _init(total: int = 100):
	super(total)
	relay = total > 100
	if not relay:
		return
	company_total = ceili(half/float(MAX_COMPANY))
	company_arrived.resize(company_total)
	for wave in company_total:
		var units = mini(MAX_COMPANY, half-wave*MAX_COMPANY)
		var launch = FIRST_LAUNCH + wave*LAUNCH_INTERVAL
		var tail = floori((units-1)/2.0)*0.83
		launch_times.append(launch)
		stage_times.append(maxi(0,launch-72-ceili(absf(band(wave))/0.42)))
		exit_times.append(launch+ceili((EXIT_X-APPROACH_X+tail)/BRIDGE_SPEED))
		spread_times.append(34+ceili(absf(band(wave))/0.48))
		company_living.append(units)
	for wave in company_total:
		company_living.append(company_living[wave])

func alive(i: int) -> bool:
	if not relay:
		return super.alive(i)
	var local = i % half
	return local % MAX_COMPANY < batch_living(i-local%MAX_COMPANY)

func batch_living(first: int) -> int:
	if not relay:
		return clampi(counts[int(first>=half)] - first%half,0,MAX_COMPANY)
	return company_living[int(first>=half)*company_total + floori((first%half)/float(MAX_COMPANY))]

func relay_form():
	relay_moved.clear()
	var defenders_were_settled = settled
	if not settled:
		# No need to re-index the entire field for a short, uncontested deployment.
		defenders_ready()
	if not defenders_were_settled:
		for wave in company_total:
			relay_moved.append(half+wave*MAX_COMPANY)
	for wave in company_total:
		if company_arrived[wave] or tick < stage_times[wave]:
			continue
		var begin = wave*MAX_COMPANY
		var end = mini(begin+MAX_COMPANY,half)
		var launch = launch_times[wave]
		var fan = spread_times[wave]
		for i in range(begin,end):
			var row = floori((i-begin)/2.0)*0.83
			var lane = ((i-begin)%2-0.5)*0.85
			var entry = Vector2(APPROACH_X-row,lane)
			var elapsed = tick-launch
			if elapsed < 0:
				var blend = float(tick-stage_times[wave])/maxi(1,launch-stage_times[wave])
				pos[i] = (route[0]+slot(i,false)).lerp(entry,blend)
			else:
				var walk_x = entry.x+elapsed*BRIDGE_SPEED
				if walk_x <= EXIT_X:
					pos[i] = Vector2(walk_x,lane)
				else:
					var t = clampf((walk_x-EXIT_X)/(BRIDGE_SPEED*fan),0.0,1.0)
					pos[i] = Vector2(EXIT_X,lane).lerp(route[3]+slot(i,false),t)
		relay_moved.append(begin)
		if tick >= exit_times[wave]+fan:
			company_arrived[wave] = 1
			deployed_companies += 1
			latest_arrival = tick
			relay_arrival_ticks.append(tick)
	while gate_company+1<company_total and tick>=exit_times[gate_company]:
		gate_company += 1
	company = gate_company
	if deployed_companies == company_total:
		phase = 4
	elif tick < launch_times[company]:
		phase = 0
	elif tick < exit_times[company]:
		phase = 1
	else:
		phase = 2

func relay_losses(side: int, loss: int):
	for wave in company_total:
		if loss <= 0:
			break
		if side == 0 and not company_arrived[wave]:
			continue
		var index = side*company_total+wave
		var taken = mini(company_living[index],loss)
		company_living[index] -= taken
		counts[side] -= taken
		loss -= taken

func relay_fight():
	var committed = 0
	var ready_fronts = 0
	for wave in company_total:
		if company_arrived[wave]:
			committed += company_living[wave]
			if company_living[wave] > 0:
				ready_fronts += 1
	if committed > 0 and counts[1] > 0 and settled and victor < 0:
		if contact_at < 0:
			contact_at = tick
		combat_ticks += 1
		if combat_ticks%12 == 0:
			var frontage = mini(committed,ready_fronts*10)
			var defense_frontage = mini(counts[1],maxi(10,frontage))
			var attack_power = frontage * morale[0] * sqrt(float(committed)/maxi(1,deployed_companies*MAX_COMPANY))
			var defend_power = defense_frontage * morale[1] * sqrt(float(counts[1])/half)
			relay_losses(0,maxi(1,roundi(defend_power*0.20)))
			relay_losses(1,maxi(1,roundi(attack_power*0.12)))
			morale = [float(counts[0])/half,float(counts[1])/half]
	# Contact and ongoing losses are independent from the closing result. Let
	# all scheduled reinforcements arrive before the final flag can settle.
	if deployed_companies == company_total:
		if victor < 0 and minf(morale[0],morale[1]) <= 0.4:
			victor = int(counts[1]>=counts[0])
		if victor >= 0:
			control = move_toward(control,1.0 if victor == 0 else -1.0,0.018)
			if absf(control) >= 1:
				phase = 5

func defenders_ready() -> bool:
	if not settled:
		settled = super.defenders_ready()
	return settled

func index_neighbors():
	if not settled:
		super.index_neighbors()
		return
	var first = company * MAX_COMPANY
	var last = mini(first + MAX_COMPANY,half)
	if indexed_company != company:
		fixed_cells.clear()
		for i in pos.size():
			if i >= first and i < last:
				continue
			var cell = Vector2i(pos[i].floor())
			if not fixed_cells.has(cell):
				fixed_cells[cell] = []
			if fixed_cells[cell].size() < 4:
				fixed_cells[cell].append(i)
		grid = fixed_cells.duplicate()
		touched.clear()
		indexed_company = company
	for key in touched:
		if fixed_cells.has(key):
			grid[key] = fixed_cells[key]
		else:
			grid.erase(key)
	touched.clear()
	for i in range(first,last):
		var cell = Vector2i(pos[i].floor())
		if not touched.has(cell):
			grid[cell] = grid.get(cell,[]).duplicate()
			touched[cell] = true
		if grid[cell].size() < 4:
			grid[cell].append(i)

func breath():
	var rng = RandomNumberGenerator.new()
	rng.seed = SEED
	aim_z = rng.randf_range(-0.45,0.45)
	for i in range(half,pos.size() if relay else half+counts[1]):
		if relay and not alive(i):
			continue
		var p = pos[i]
		if p.x >= 16 and p.x <= 19 and absf(p.y-aim_z) <= 1.6:
			impact_ids.append(i)
	# Suppress the defending front during this exchange; unit losses remain
	# simultaneous company-level outcomes of the existing combat model.
	morale[1] = maxf(0.1,morale[1]-minf(0.45,impact_ids.size()*0.035))
	impact_at = tick

func step():
	if phase == 5:
		return
	tick += 1
	if relay:
		var mark = Time.get_ticks_usec()
		relay_form()
		formation_us = Time.get_ticks_usec()-mark
		mark = Time.get_ticks_usec()
		# One breath, on the first sustained exchange. A camera change is visual only.
		if contact_at >= 0 and combat_ticks == 11 and impact_at < 0:
			breath()
		event_us = Time.get_ticks_usec()-mark
		mark = Time.get_ticks_usec()
		relay_fight()
		combat_us = Time.get_ticks_usec()-mark
		return
	var start = Time.get_ticks_usec()
	formation_step()
	formation_us = Time.get_ticks_usec()-start
	start = Time.get_ticks_usec()
	if phase == 4 and contact_at < 0:
		contact_at = tick
	if phase == 4 and combat_ticks == 11 and impact_at < 0:
		breath()
	event_us = Time.get_ticks_usec()-start
	start = Time.get_ticks_usec()
	combat_step()
	combat_us = Time.get_ticks_usec()-start

const STATE = ["pos","counts","morale","control","phase","company","deployed_companies","lead","combat_ticks","victor","tick","settled","impact_ids","impact_at","contact_at","aim_z","relay_moved","company_living","company_arrived","latest_arrival","gate_company","relay_arrival_ticks"]
func snapshot() -> Dictionary:
	var state = {}
	for key in STATE:
		state[key] = get(key)
	return state.duplicate(true)

func restore(state: Dictionary):
	var copy = state.duplicate(true)
	for key in STATE:
		set(key,copy[key])
	indexed_company = -1
	touched.clear()
