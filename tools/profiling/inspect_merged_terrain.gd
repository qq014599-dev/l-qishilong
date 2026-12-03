extends SceneTree
func _init() -> void:call_deferred("run")
func run() -> void:
	var world=load("res://game/world/main.tscn").instantiate();root.add_child(world)
	for i in 20:await physics_frame
	var terrain=world.get_node("Terrain3D")
	print("REGIONS ",terrain.data.get_region_locations()," size ",terrain.region_size," spacing ",terrain.vertex_spacing," heights ",terrain.data.get_height_range())
	for x in [0,256,512,768,1023]:
		for z in [-2048,-1800,-1024,0,1023]:print("HEIGHT ",x,",",z,"=",terrain.data.get_height(Vector3(x,0,z)))
	for p in terrain.material.get_property_list():
		if "background" in p.name:print("BG ",p.name," ",terrain.material.get(p.name))
	world.queue_free();await process_frame;quit()
