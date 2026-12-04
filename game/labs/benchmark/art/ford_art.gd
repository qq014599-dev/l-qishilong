extends Node3D
## Art for BattleBenchmark only. Never use these props as simulation obstacles.
const TerrainShader = preload("res://game/labs/benchmark/art/terrain.gdshader")
const RiverShader = preload("res://game/labs/benchmark/art/river.gdshader")
const TimberShader = preload("res://game/labs/benchmark/art/timber.gdshader")
const ClothShader = preload("res://game/labs/benchmark/art/cloth.gdshader")
const GrassMap = preload("res://demo/assets/textures/ground037_alb_ht.png")
const StoneMap = preload("res://demo/assets/textures/rock023_alb_ht.png")
const StoneNormal = preload("res://demo/assets/textures/rock023_nrm_rgh.png")
const ForestMesh = preload("res://assets/reference_forest/beech_tree.res")
const Rocks = [
	preload("res://demo/assets/models/RockA.glb"),preload("res://demo/assets/models/RockB.glb"),
	preload("res://demo/assets/models/RockC.glb")
]
const Z_EDGE := 525.0
const WATER_Y := -0.96
var banner: ShaderMaterial
var rng := RandomNumberGenerator.new()

func build() -> void:
	rng.seed = 471605
	build_land()
	build_water()
	build_bridge()
	build_banks()
	build_standard()

func shore_offset(z: float) -> float:
	return (sin(z*.079)*.74+sin(z*.18)*.16)*smoothstep(5.0,15.0,absf(z)) \
		+ (sin(z*.028)*4.8+sin(z*.061)*1.4)*smoothstep(24.0,95.0,absf(z))

func ground(x: float, z: float) -> float:
	var cross := absf(x-shore_offset(z))
	# Keep crossing corridors, staging areas and every soldier footprint at the
	# existing simulation heights. Sculpt relief only beyond the combat footprint.
	var bank := -2.25*(1.0-smoothstep(6.65,9.85,cross))
	var upland := smoothstep(59.0,175.0,absf(x))
	var slope := 0.60+0.20*sin(z*.038+x*.031)+0.11*cos(z*.079-x*.054)
	var ridge := (15.0 + 19.0*sin(z*.016+x*.021)**2.0) * smoothstep(94.0,290.0,absf(x))
	return bank + upland*(7.0*slope+ridge)

func vertex(st: SurfaceTool, p: Vector3, uv: Vector2, shade: Color) -> void:
	st.set_uv(uv)
	st.set_color(shade)
	st.add_vertex(p)

func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		uv_a: Vector2, uv_b: Vector2, uv_c: Vector2, uv_d: Vector2, shade: Color) -> void:
	vertex(st,a,uv_a,shade)
	vertex(st,b,uv_b,shade)
	vertex(st,c,uv_c,shade)
	vertex(st,a,uv_a,shade)
	vertex(st,c,uv_c,shade)
	vertex(st,d,uv_d,shade)

func start_surface() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

func finish(st: SurfaceTool, label: String, mat: Material, shadows: bool = true) -> MeshInstance3D:
	st.index()
	st.generate_normals()
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = st.commit()
	instance.material_override = mat
	if not shadows:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance

func build_land() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = TerrainShader
	mat.set_shader_parameter(&"meadow",GrassMap)
	mat.set_shader_parameter(&"rock",StoneMap)
	var xs := PackedFloat32Array()
	for x in range(-380,-16,4):
		xs.append(float(x))
	for i in range(-48,49):
		xs.append(float(i)/3.0)
	for x in range(20,381,4):
		xs.append(float(x))
	var st := start_surface()
	for row in 350:
		var z := -Z_EDGE+row*3.0
		var zz := z+3.0
		for i in xs.size()-1:
			var x := xs[i]
			var xx := xs[i+1]
			quad(st,Vector3(x,ground(x,z),z),Vector3(xx,ground(xx,z),z),
				Vector3(xx,ground(xx,zz),zz),Vector3(x,ground(x,zz),zz),
				Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Color.WHITE)
	finish(st,"RiverValley",mat,false)

func build_water() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = RiverShader
	var st := start_surface()
	for slab in 175:
		var z := -Z_EDGE+slab*6.0
		var zz := z+6.0
		quad(st,Vector3(-11+shore_offset(z),WATER_Y,z),Vector3(11+shore_offset(z),WATER_Y,z),
			Vector3(11+shore_offset(zz),WATER_Y,zz),Vector3(-11+shore_offset(zz),WATER_Y,zz),
			Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Color.WHITE)
	finish(st,"RiverSurface",mat,false)

# Beveled, slightly irregular hewn members sharing one surface. Grain UV follows
# each beam's long axis, including the bridge's diagonal braces and end grain.
func beam(st: SurfaceTool, a: Vector3, b: Vector3, width: float, depth: float, shade: Color) -> void:
	st.set_smooth_group(-1)
	var axis := (b-a).normalized()
	var ref := Vector3.UP if absf(axis.dot(Vector3.UP))<.9 else Vector3.RIGHT
	var u := axis.cross(ref).normalized()
	var v := axis.cross(u).normalized()
	var w := width*.5
	var h := depth*.5
	var chamfer := minf(w,h)*.3
	var section: Array[Vector2] = [Vector2(-w+chamfer,-h),Vector2(w-chamfer,-h),Vector2(w,-h+chamfer),Vector2(w,h-chamfer),
		Vector2(w-chamfer,h),Vector2(-w+chamfer,h),Vector2(-w,h-chamfer),Vector2(-w,-h+chamfer)]
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	for p in section:
		var radial := (u*p.x+v*p.y)
		left.append(a+radial*rng.randf_range(.96,1.035))
		right.append(b+radial*rng.randf_range(.96,1.035))
	var length := a.distance_to(b)
	var uv_phase := rng.randf_range(-40,40)
	for i in 8:
		var j := (i+1)%8
		var v0 := uv_phase+i*.131
		var v1 := v0 + section[i].distance_to(section[j])
		quad(st,left[i],right[i],right[j],left[j],
			Vector2(0,v0),Vector2(length,v0),Vector2(length,v1),Vector2(0,v1),shade)
		vertex(st,a,Vector2(.5,uv_phase),shade.darkened(.12))
		vertex(st,left[i],section[i],shade)
		vertex(st,left[j],section[j],shade)
		vertex(st,b,Vector2(.5,uv_phase),shade.darkened(.12))
		vertex(st,right[j],section[j],shade)
		vertex(st,right[i],section[i],shade)

func oak() -> Color:
	return Color(.25,.145,.080).lerp(Color(.44,.33,.216),rng.randf())

func build_bridge() -> void:
	var wood := ShaderMaterial.new()
	wood.shader = TimberShader
	var st := start_surface()
	var board_x := -10.8
	while board_x < 10.78:
		var advance := minf(rng.randf_range(.24,.43),10.8-board_x)
		var center := board_x+advance*.5
		var y := rng.randf_range(-.004,.027)
		beam(st,Vector3(center,y,-3.28+rng.randf_range(-.075,.075)),
			Vector3(center+rng.randf_range(-.028,.028),y,3.28+rng.randf_range(-.075,.075)),
			advance-.019,.145,oak())
		board_x += advance
	for z in [-3.12,-1.84,0.0,1.84,3.12]:
		beam(st,Vector3(-11.0,-.25,z),Vector3(11.0,-.22,z),.26,.31,oak().darkened(.19))
	for x in [-8.8,-4.4,0.0,4.4,8.8]:
		beam(st,Vector3(x,-.44,-3.47),Vector3(x,-.41,3.47),.31,.37,oak())
		for z in [-2.7,2.7]:
			beam(st,Vector3(x+.21,-2.75,z*1.07),Vector3(x,-.42,z),.31,.33,oak().darkened(.12))
			beam(st,Vector3(x,-1.56,z),Vector3(x+1.55,-.43,z),.18,.20,oak())
		beam(st,Vector3(x,-1.97,-2.7),Vector3(x,-.53,2.7),.19,.19,oak())
	for z in [-3.10,3.10]:
		for x in [-9.98,-7.5,-5.0,-2.5,0.0,2.5,5.0,7.5,9.98]:
			beam(st,Vector3(x,-.33,z),Vector3(x+rng.randf_range(-.06,.06),1.02,z),.154,.2,oak())
		for x in range(8):
			var start := -10.00+float(x)*2.5
			for y in [.42,.81]:
				beam(st,Vector3(start,y,z),Vector3(start+2.5,y+rng.randf_range(-.048,.048),z),
					.108,.139,oak())
	finish(st,"WeatheredTimberBridge",wood)

func stone_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = StoneMap
	m.normal_enabled = true
	m.normal_texture = StoneNormal
	m.normal_scale = .48
	m.albedo_color = Color(.73,.71,.62)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE*.46
	m.uv1_triplanar_sharpness = 5.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func scatter(label: String, mesh: Mesh, poses: Array[Transform3D], mat: Material = null) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = poses.size()
	for i in poses.size():
		mm.set_instance_transform(i,poses[i])
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = mm
	node.material_override = mat
	add_child(node)
	return node

func build_banks() -> void:
	var rock_mat := stone_material()
	for variant in Rocks.size():
		var source: Node = Rocks[variant].instantiate()
		var mesh := (source.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D).mesh
		var poses: Array[Transform3D] = []
		for side in [-1,1]:
			for i in 105:
				var z := rng.randf_range(-Z_EDGE,Z_EDGE)
				if i < 30:
					z = rng.randf_range(-60,60)
				if absf(z) < 4.4:
					continue
				var x := float(side)*rng.randf_range(7.35,11.55)+shore_offset(z)
				var k := rng.randf_range(.045,.258)
				var scale := Vector3(k*rng.randf_range(.92,1.29),k*.56,k)
				poses.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(scale),
					Vector3(x,ground(x,z)-mesh.get_aabb().get_center().y*scale.y-.16,z)))
		for i in 30:
			var z := rng.randf_range(-170,170)
			var x := rng.randf_range(61,143) * (-1 if i%2 == 0 else 1)
			var k := rng.randf_range(.14,.46)
			poses.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(k*1.45,k*.53,k)),
				Vector3(x,ground(x,z)-mesh.get_aabb().get_center().y*k*.53-.24,z)))
		# Stone riprap on both landings sits outside the passable deck.
		for x in [-10.1,10.1]:
			for z in [-3.55,3.55]:
				poses.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(.20,.12,.17)),
					Vector3(x,-.66-variant*.29,z)))
		scatter("ShoreRiprap%d"%variant,mesh,poses,rock_mat)
		source.free()
	var trees: Array[Transform3D] = []
	for i in 330:
		var side := -1.0 if i%2 == 0 else 1.0
		var z := rng.randf_range(-510,510)
		var x := side*(66.0+rng.randf_range(0,156.0)+14.0*sin(z*.024))
		if i<160:
			# Groves frame the bridge shot rather than dotting the valley evenly.
			var grove := floori(i/32.0)
			z = [-48.0,37.0,85.0,-111.0,152.0][grove]+rng.randf_range(-22.0,22.0)
			x = side*(64.0+float(grove)*4.0+rng.randf_range(0,38.0))
		if absf(x)<63.0 or absf(z)<8.0:
			continue
		var height := rng.randf_range(.48,1.2)
		trees.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(height*.82,height,height*.82)),
			Vector3(x,ground(x,z)-.06,z)))
	scatter("RiverbankForest",ForestMesh,trees)
	build_sedges()

func build_sedges() -> void:
	var st := start_surface()
	for tuft in 2200:
		var z := rng.randf_range(-520,520) if tuft>540 else rng.randf_range(-50,50)
		if absf(z)<4.8:
			continue
		var x := (1.0 if tuft%2==0 else -1.0)*rng.randf_range(9.35,14.2)+shore_offset(z)
		var y := ground(x,z)
		if y < WATER_Y:
			continue
		var color := Color(.115,.145,.054).lerp(Color(.32,.31,.133),rng.randf())
		for leaf in 4:
			st.set_smooth_group(-1)
			var turn := rng.randf()*TAU
			var vec := Vector3(cos(turn),0,sin(turn))
			var cross := vec.cross(Vector3.UP)*rng.randf_range(.025,.065)
			var plant := Vector3(x,y-.025,z)+vec*rng.randf_range(.03,.24)
			var h := rng.randf_range(.16,.72)
			var mid := plant+Vector3.UP*h*.64+vec*h*.19
			var tip := plant+Vector3.UP*h*.98+vec*h*.58
			quad(st,plant-cross,plant+cross,mid+cross*.46,mid-cross*.46,
				Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,color)
			vertex(st,mid-cross*.46,Vector2.ZERO,color)
			vertex(st,mid+cross*.46,Vector2.ZERO,color)
			vertex(st,tip,Vector2.ZERO,color.lightened(.12))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	finish(st,"RiverbankSedges",mat,false)

func build_standard() -> void:
	var mast_at := Vector3(31.4,-.10,-11.6)
	var st := start_surface()
	beam(st,mast_at,mast_at+Vector3.UP*4.15,.091,.091,Color(.16,.105,.068))
	beam(st,mast_at+Vector3(-.18,3.98,0),mast_at+Vector3(1.93,3.98,0),.07,.07,Color(.16,.105,.068))
	var wood := ShaderMaterial.new()
	wood.shader = TimberShader
	finish(st,"StandardMast",wood)
	banner = ShaderMaterial.new()
	banner.shader = ClothShader
	var cloth := start_surface()
	for i in 24:
		var u := float(i)/24.0
		var v := float(i+1)/24.0
		var bottom_a := -1.21+pow(absf(u-.75)*1.32,4.0)*.20
		var bottom_b := -1.21+pow(absf(v-.75)*1.32,4.0)*.20
		quad(cloth,Vector3(u*1.86,0,0),Vector3(v*1.86,0,0),Vector3(v*1.86,bottom_b,0),Vector3(u*1.86,bottom_a,0),
			Vector2(u,0),Vector2(v,0),Vector2(v,1),Vector2(u,1),Color.WHITE)
	var node := finish(cloth,"BridgeStandard",banner)
	node.position = mast_at+Vector3(0,3.95,0)
	node.extra_cull_margin = .3

func set_standard(color: Color) -> void:
	banner.set_shader_parameter(&"cloth_color",color)
