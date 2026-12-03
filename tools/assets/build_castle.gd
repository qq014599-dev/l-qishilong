extends SceneTree
## Offline asset conversion: preserves source UVs, clips triangles into masonry cells.
const DEST:="res://assets/destructible_castle/"
const MODULES:={2:Vector3(10,10,2.8),3:Vector3(4.4,18,4.4),7:Vector3(8,10,1.8),9:Vector3(8,9,1.6),10:Vector3(7,13,1.7),18:Vector3(5,2,0.6)}
var meshes:Dictionary={}
func _init() -> void:
	call_deferred("run")
func image_texture(path:String) -> Texture2D:
	var img:=Image.load_from_file(path)
	if img.get_width()>2048: img.resize(2048,2048,Image.INTERPOLATE_LANCZOS)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
func run() -> void:
	DirAccess.make_dir_recursive_absolute(DEST)
	var source=load("res://tools/assets/source/raw_fortress.scn").instantiate()
	var files:=DirAccess.get_files_at("I:/demo/模型/城堡散件/textures")
	for part in source.find_children("*","MeshInstance3D",true,false):
		var id:=int(str(part.name))
		if not MODULES.has(id): continue
		var mat:=StandardMaterial3D.new()
		mat.roughness=0.88
		for file in files:
			if int(file.get_slice("_",0))!=id: continue
			if "BaseColor" in file: mat.albedo_texture=image_texture("I:/demo/模型/城堡散件/textures/"+file)
			elif "Normal" in file:
				mat.normal_enabled=true
				mat.normal_texture=image_texture("I:/demo/模型/城堡散件/textures/"+file)
				mat.normal_scale=0.65
		ResourceSaver.save(mat,DEST+"material_%d.res"%id,ResourceSaver.FLAG_COMPRESS)
		mat=load(DEST+"material_%d.res"%id)
		var basis:Basis=part.basis
		var bounds:AABB=Transform3D(basis,Vector3.ZERO)*part.mesh.get_aabb()
		var factor:Vector3=MODULES[id]/bounds.size
		var cells:Dictionary={}
		var interior:=StandardMaterial3D.new()
		interior.albedo_color=Color(0.36,0.31,0.23)
		interior.roughness=1.0
		for surface in part.mesh.get_surface_count():
			var arrays:Array=part.mesh.surface_get_arrays(surface)
			var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
			var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
			var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
			if indices.is_empty():
				for v in vertices.size(): indices.append(v)
			for v in vertices.size():
				vertices[v]=((basis*vertices[v])-Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z))*factor
				normals[v]=((basis.inverse().transposed()*normals[v])/factor).normalized()
			for t in range(0,indices.size(),3):
				var poly:Array=[]
				var low:=Vector3(INF,INF,INF)
				var high:=-low
				for k in 3:
					var index:=indices[t+k]
					poly.append({"p":vertices[index],"n":normals[index],"uv":uv[index]})
					low=low.min(vertices[index]); high=high.max(vertices[index])
				var a:=Vector3i((low/2.6).floor())
				var b:=Vector3i((high/2.6).floor())
				for x in range(a.x,b.x+1):
					for y in range(a.y,b.y+1):
						for z in range(a.z,b.z+1):
							var cell:=Vector3i(x,y,z)
							var clipped:Array=poly
							for axis in 3:
								clipped=clip(clipped,axis,float(cell[axis])*2.6,true)
								clipped=clip(clipped,axis,float(cell[axis]+1)*2.6,false)
							if clipped.size()<3: continue
							if not cells.has(cell): cells[cell]=[]
							for k in range(1,clipped.size()-1):
								cells[cell].append_array([clipped[0],clipped[k],clipped[k+1]])
		var result:Array=[]
		for cell in cells:
			var faces:Array=cells[cell]
			if faces.size()<3:continue
			var chunk_bounds:=AABB(faces[0].p,Vector3.ZERO)
			for vertex in faces:chunk_bounds=chunk_bounds.expand(vertex.p)
			if chunk_bounds.size.length()<0.08:continue
			var center:=chunk_bounds.get_center()
			var tool:=SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			tool.set_material(mat)
			for vertex in faces:
				tool.set_normal(vertex.n)
				tool.set_uv(vertex.uv)
				tool.add_vertex(vertex.p-center)
			tool.generate_tangents()
			var mesh:=tool.commit()
			# Close internal grid cuts with stone cross sections, retaining outer UVs.
			var cap:=SurfaceTool.new()
			cap.begin(Mesh.PRIMITIVE_TRIANGLES)
			cap.set_material(interior)
			var cap_count:=0
			for axis in 3:
				var u:=(axis+1)%3
				var v:=(axis+2)%3
				for side in 2:
					var edge:=float(cell[axis]+side)*2.6
					var points:=PackedVector2Array()
					for vertex in faces:
						if absf(vertex.p[axis]-edge)<0.001:points.append(Vector2(vertex.p[u],vertex.p[v]))
					if points.size()<3:continue
					var hull:=Geometry2D.convex_hull(points)
					var normal:=Vector3.ZERO
					normal[axis]=-1.0 if side==0 else 1.0
					for k in range(1,hull.size()-2):
						for p in [hull[0],hull[k+1] if side==1 else hull[k],hull[k] if side==1 else hull[k+1]]:
							var position:=Vector3.ZERO
							position[axis]=edge;position[u]=p.x;position[v]=p.y
							cap.set_normal(normal);cap.set_uv(p*0.3);cap.add_vertex(position-center)
							cap_count+=1
			if cap_count>0:cap.commit(mesh)
			var path:=DEST+"part_%d_%d.res"%[id,result.size()]
			ResourceSaver.save(mesh,path,ResourceSaver.FLAG_COMPRESS)
			result.append({"mesh":path,"center":[center.x,center.y,center.z],"size":[chunk_bounds.size.x,chunk_bounds.size.y,chunk_bounds.size.z]})
		meshes[str(id)]=result
		print("BUILT ",id," chunks=",result.size())
	var file:=FileAccess.open(DEST+"modules.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(meshes))
	file.close()
	# Native resource references let exported builds include meshes and textures.
	for chunks in meshes.values():
		for chunk in chunks:chunk.mesh=load(chunk.mesh)
	var library:=Resource.new()
	library.set_meta("modules",meshes)
	ResourceSaver.save(library,DEST+"library.res",ResourceSaver.FLAG_COMPRESS)
	source.free()
	quit()
func clip(poly:Array,axis:int,edge:float,keep_above:bool) -> Array:
	if poly.is_empty():return []
	var result:Array=[]
	var previous:Dictionary=poly.back()
	var previous_inside:bool=previous.p[axis]>=edge-0.00001 if keep_above else previous.p[axis]<=edge+0.00001
	for current in poly:
		var inside:bool=current.p[axis]>=edge-0.00001 if keep_above else current.p[axis]<=edge+0.00001
		if inside!=previous_inside:
			var t:float=clampf((edge-previous.p[axis])/(current.p[axis]-previous.p[axis]),0,1)
			result.append({"p":previous.p.lerp(current.p,t),"n":previous.n.lerp(current.n,t).normalized(),"uv":previous.uv.lerp(current.uv,t)})
		if inside:result.append(current)
		previous=current;previous_inside=inside
	return result
