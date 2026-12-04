extends RefCounted

# XZ ground coordinates stored as Vector2. Waypoint graph is the single legal
# route between these banks. Only the active attacking company traverses it.
const MAX_COMPANY = 50
const LANES = 2
const BANK = 5.0
const STEP = 0.19
# Landmarks include a dead-end ford on each bank. Only the bridge links banks.
var route: PackedVector2Array
var defense: PackedVector2Array
var pos = PackedVector2Array()
var counts = [50, 50]
var morale = [1.0, 1.0]
var control = 0.0
var phase = 0
var half: int
var company = 0
var deployed_companies = 0
var lead: Vector2
var combat_ticks = 0
var victor = -1
var grid = {}

func band(k: int) -> float:
	return float(ceili(k / 2.0)) * (12 if k % 2 == 1 else -12)

func slot(i: int, east: bool) -> Vector2:
	var local = i % MAX_COMPANY
	return Vector2((1 if east else -1) * floori(local / 10.0) * 0.86,
		band(floori(i / float(MAX_COMPANY))) + (local % 10 - 4.5) * 0.9)

func _init(total: int = 100):
	var graph = AStar2D.new()
	var sites = [Vector2(-17,0),Vector2(-11,0),Vector2(8,0),Vector2(15,0),
		Vector2(-8,12),Vector2(8,12),Vector2(22,0),Vector2(16.4,0)]
	for i in sites.size():
		graph.add_point(i,sites[i])
	for edge in [[0,1],[1,2],[2,3],[0,4],[2,5],[6,7],[7,3]]:
		graph.connect_points(edge[0],edge[1])
	route = graph.get_point_path(0,3)
	defense = graph.get_point_path(6,7)
	half = total >> 1
	counts = [half, half]
	pos.resize(total)
	for i in half:
		pos[i] = route[0] + slot(i,false)
		pos[half+i] = defense[0] + slot(i,true)
	lead = route[1]

func alive(i: int) -> bool:
	return i % half < counts[int(i >= half)]

func index_neighbors():
	grid.clear()
	for i in pos.size():
		if not alive(i):
			continue
		var key = Vector2i(pos[i].floor())
		if not grid.has(key):
			grid[key] = []
		if grid[key].size() < 4:
			grid[key].append(i)

func march(i: int, target: Vector2) -> bool:
	var p = pos[i]
	if p.distance_to(target) <= 0.04:
		pos[i] = target
		return true
	var push = Vector2.ZERO
	var cell = Vector2i(p.floor())
	for x in range(-1,2):
		for y in range(-1,2):
			for j in grid.get(cell + Vector2i(x,y), []):
				if i == j:
					continue
				var diff = p - pos[j]
				var d = diff.length()
				if d > 0.001 and d < 0.48:
					push += diff / d * (0.48-d)
	var next = p.move_toward(target, STEP) + push.limit_length(0.035)
	if abs(next.x) <= BANK + 0.3:
		next.y = clampf(next.y, -1.2, 1.2)
	pos[i] = next
	return false

func defenders_ready() -> bool:
	var ready = true
	for i in half:
		if not march(half+i,defense[1]+slot(i,true)):
			ready = false
	return ready

func formation_step():
	if phase >= 4:
		return
	index_neighbors()
	var begin = company * MAX_COMPANY
	var end = mini(begin + MAX_COMPANY,half)
	var ready = true
	if phase == 1:
		var tail = floori((end-begin-1) / float(LANES)) * 0.83
		lead = lead.move_toward(route[2]+Vector2(tail,0), STEP*0.85)
	for i in range(begin,end):
		var local = i-begin
		var column = Vector2(-floori(local/float(LANES))*0.83, (local%2-0.5)*0.85)
		var goal: Vector2 = lead + column
		# Turn off the road on the east bank while the tail clears the deck.
		if phase == 1 and goal.x > route[2].x:
			goal = Vector2(route[2].x + column.y, goal.x - route[2].x)
		if phase >= 2:
			goal = route[3] + slot(i,false)
		if not march(i,goal):
			ready = false
	if not defenders_ready():
		ready = false
	if phase == 1 and lead.x < route[2].x + floori((end-begin-1)/float(LANES))*0.83 - 0.01:
		ready = false
	if ready:
		if phase == 2:
			deployed_companies += 1
			if end == half:
				phase = 4
			else:
				company += 1
				lead = route[1]
				phase = 0
		else:
			phase += 1

func combat_step():
	if phase != 4:
		return
	combat_ticks += 1
	if victor < 0 and combat_ticks % 12 == 0:
		var losses = [0,0]
		for side in 2:
			var other = 1-side
			var frontage = mini(counts[other], deployed_companies*10)
			var strength = frontage * morale[other] * sqrt(float(counts[other])/half)
			# The defenders hold the marked high ground.
			losses[side] = maxi(1,roundi(strength * (0.20 if other == 1 else 0.12)))
		for side in 2:
			counts[side] = maxi(0,counts[side]-losses[side])
			morale[side] = float(counts[side])/half
		if minf(morale[0],morale[1]) <= 0.4:
			victor = int(counts[1] >= counts[0])
	if victor >= 0:
		control = move_toward(control, 1.0 if victor == 0 else -1.0, 0.018)
		if abs(control) >= 1:
			phase = 5
