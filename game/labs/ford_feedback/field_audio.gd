extends Node3D
const Streams := [
	preload("res://game/labs/ford_feedback/raise.ogg"),
	preload("res://game/labs/ford_feedback/turn.ogg"),
	preload("res://game/labs/ford_feedback/lock.ogg"),
	preload("res://game/labs/ford_feedback/scatter.ogg"),
	preload("res://game/labs/ford_feedback/block.ogg"),
]
var players: Array[AudioStreamPlayer3D] = []
var count: Array[int] = [0,0,0,0,0]
var happened := PackedInt32Array()
var prev_face := Vector2.LEFT
var prev_guard := false

func _ready() -> void:
	for i in Streams.size():
		var p := AudioStreamPlayer3D.new()
		add_child(p)
		p.stream = Streams[i]
		p.volume_db = [-11.5,-13.5,-10.0,-9.0,-8.0][i]
		p.unit_size = 14
		p.max_distance = 86.0
		players.append(p)
	reset()

func reset() -> void:
	for p in players:
		p.stop()
	count.fill(0)
	happened = PackedInt32Array([-1,-1,-1,-1,-1])
	prev_face = Vector2.LEFT
	prev_guard = false

func emit_cue(i: int, tick: int, where: Vector2) -> void:
	if happened[i]==tick:
		return
	happened[i] = tick
	count[i] += 1
	if DisplayServer.get_name()=="headless":
		return
	players[i].position = Vector3(where.x,1.1,where.y)
	players[i].play()

func update_for(s) -> void:
	if s.stage!=1 or s.tick==0:
		return
	var center: Vector2 = s.ward_center()
	if s.ward_left()>0 and s.tick==s.ward_raised_at-s.WARD_CHARGE+7:
		emit_cue(0,s.tick,center)
	if s.turning() and s.tick==s.ward_turn_at-s.TURN_TELL:
		emit_cue(1,s.tick,center+s.ward_next*3.0)
	var up: bool = s.guard_live()
	if up and (s.ward_face!=prev_face or not prev_guard):
		emit_cue(2,s.tick,center+s.ward_face*3.0)
	prev_face = s.ward_face
	prev_guard = up
	if s.impact_at==s.tick:
		if s.impact_kind==s.BLOCKED:
			emit_cue(4,s.tick,center+s.ward_face*3.0)
		elif s.opening_left()>0 and s.last_hit_count>=s.minimum_targets(s.impact_kind):
			emit_cue(3,s.tick,center)
