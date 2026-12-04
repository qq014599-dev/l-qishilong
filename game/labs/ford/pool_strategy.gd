extends Node

const Melee = preload("res://game/combat/soldiers/soldier_melee.gd")
var field

func get_target(_squad: Node3D, index: int) -> Vector3:
	var p: Vector2 = field.sim.pos[index] * field.FIELD_SCALE
	return Vector3(p.x, 0.0, p.y)

func get_team_color(index: int, count: int) -> Color:
	return Melee.TEAM_COLORS[int(index >= count / 2)]

func get_ground_height(point: Vector3) -> float:
	return 0.09 if absf(point.x) <= 5.0 * field.FIELD_SCALE else 0.0

func advance(squad: Node3D, delta: float):
	field.elapsed += delta
	while field.elapsed + 0.0000001 >= field.TICK:
		field.elapsed -= field.TICK
		var start = Time.get_ticks_usec()
		if field.switches[1].button_pressed or field.switches[2].button_pressed:
			field.advance_rules()
			sync_bodies(squad)
		field.sim_us = Time.get_ticks_usec() - start

func sync_bodies(squad: Node3D):
	for i in squad.selected_count:
		var body: RigidBody3D = squad.bodies[i]
		var point = get_target(squad, i)
		point.y = get_ground_height(point) + squad.CUBE_SIZE * 0.5 + 0.025
		if not field.sim.alive(i):
			point.y -= 8.0
			body.collision_layer = 0
			body.collision_mask = 0
		body.global_position = point
		body.rotation.y = -PI/2 if i < field.sim.half else PI/2
