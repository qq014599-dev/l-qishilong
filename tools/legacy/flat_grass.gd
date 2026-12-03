extends StaticBody3D
func _ready() -> void:
	collision_layer = 1
	collision_mask = 3
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2000, 2, 2000)
	collider.shape = box
	collider.position.y = -1.0
	add_child(collider)
	var surface := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2000, 2000)
	surface.mesh = plane
	var material := ShaderMaterial.new()
	material.shader = load("res://game/world/shaders/flat_grass.gdshader")
	surface.material_override = material
	add_child(surface)
func get_ground_height(_point: Vector3) -> float:
	return 0.0
