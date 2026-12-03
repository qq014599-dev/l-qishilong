extends StaticBody3D
## Surrounds the existing terrain without placing a floor across its valleys.
var terrain:Node3D
var mountain:=Rect2(0,-2048,1024,3072)
const STEP:=32.0
const OUTER:=1024.0
var _heights:Dictionary={}
func _ready() -> void:
	collision_layer=1;collision_mask=3
	var tool:=SurfaceTool.new();tool.begin(Mesh.PRIMITIVE_TRIANGLES);tool.set_smooth_group(0)
	var min_x:=mountain.position.x-OUTER
	var min_z:=mountain.position.y-OUTER
	for x in range(int(min_x),int(mountain.end.x+OUTER),int(STEP)):
		for z in range(int(min_z),int(mountain.end.y+OUTER),int(STEP)):
			if mountain.has_point(Vector2(x+STEP*0.5,z+STEP*0.5)):continue
			var a:=Vector3(x,_height(x,z),z);var b:=Vector3(x+STEP,_height(x+STEP,z),z)
			var c:=Vector3(x,_height(x,z+STEP),z+STEP);var d:=Vector3(x+STEP,_height(x+STEP,z+STEP),z+STEP)
			for vertex in [a,b,c,b,d,c]:tool.add_vertex(vertex)
	tool.generate_normals()
	var mesh:=tool.commit()
	var visual:=MeshInstance3D.new();visual.mesh=mesh
	var material:=ShaderMaterial.new();material.shader=load("res://game/world/shaders/flat_grass.gdshader");visual.material_override=material;add_child(visual)
	var collision:=CollisionShape3D.new();collision.shape=mesh.create_trimesh_shape();add_child(collision)
	# Keep actors inside the finite playable world, beyond the added plains.
	var area:=mountain.grow(OUTER)
	for edge in [Vector3(area.position.x,2000,area.get_center().y),Vector3(area.end.x,2000,area.get_center().y),Vector3(area.get_center().x,2000,area.position.y),Vector3(area.get_center().x,2000,area.end.y)]:
		var wall:=CollisionShape3D.new();var box:=BoxShape3D.new()
		box.size=Vector3(2,4000,area.size.y) if edge.x in [area.position.x,area.end.x] else Vector3(area.size.x,4000,2)
		wall.shape=box;wall.position=edge;add_child(wall)
func contains_deployment(point:Vector3,width:float,depth:float) -> bool:
	var area:=mountain.grow(OUTER-40)
	return area.encloses(Rect2(point.x-width,point.z-depth,width*2,depth*2))
func clamp_deployment(point:Vector3,width:float,depth:float) -> Vector3:
	var area:=mountain.grow(OUTER-40)
	return Vector3(clampf(point.x,area.position.x+width,area.end.x-width),point.y,clampf(point.z,area.position.y+depth,area.end.y-depth))
func _height(x:float,z:float) -> float:
	var key:=Vector2(x,z)
	if _heights.has(key):return _heights[key]
	var edge:=Vector3(clampf(x,mountain.position.x+0.01,mountain.end.x-1.01),0,clampf(z,mountain.position.y+0.01,mountain.end.y-1.01))
	var height:float=terrain.data.get_height(edge)
	if not is_finite(height):height=0
	var distance:=Vector2(x-edge.x,z-edge.z).length()
	var result:=lerpf(height,0,smoothstep(0,160,distance))
	_heights[key]=result
	return result
func get_ground_height(point:Vector3) -> float:
	if mountain.has_point(Vector2(point.x,point.z)):
		var height:float=terrain.data.get_height(point)
		if is_finite(height):return height
	var x:=floorf(point.x/STEP)*STEP;var z:=floorf(point.z/STEP)*STEP
	var u:float=(point.x-x)/STEP;var v:float=(point.z-z)/STEP
	var a:=_height(x,z);var b:=_height(x+STEP,z);var c:=_height(x,z+STEP);var d:=_height(x+STEP,z+STEP)
	return a+(b-a)*u+(c-a)*v if u+v<=1 else d+(b-d)*(1-v)+(c-d)*(1-u)
