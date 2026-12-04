extends Node3D
## The mission uses the original textured, animated wyvern; its small arena has
## its own tuning so changing this slice never changes the main world's controls.
const DragonModel = preload("res://assets/Irval_Dragon_Textured.glb")
const START := Vector3(3.0, 8.6, -1.45)
const HEADING := -PI*.5
const START_PITCH := -.305
var wing := Node3D.new()
var anim: AnimationPlayer
var skeleton: Skeleton3D
var jaw_index := -1
var look_yaw := HEADING
var pitch := START_PITCH
var banking := 0.0
var flight_velocity := Vector3.ZERO

func _ready() -> void:
	wing.name = "FlightRig"
	add_child(wing)
	var model := DragonModel.instantiate() as Node3D
	model.rotation.y = PI
	model.scale = Vector3.ONE*.011
	wing.add_child(model)
	anim = model.find_children("*","AnimationPlayer",true,false)[0] as AnimationPlayer
	skeleton = model.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
	jaw_index = skeleton.find_bone(&"Jaw")
	for clip in [&"WD_C_Fly_Stand",&"WD_C_Glide_Forward",&"WD_C_Fly_Forward"]:
		if anim.has_animation(clip):
			anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	reset()

func reset() -> void:
	position = START
	look_yaw = HEADING
	rotation.y = look_yaw
	pitch = START_PITCH
	banking = 0.0
	flight_velocity = Vector3.ZERO
	wing.rotation = Vector3.ZERO
	if anim:
		anim.play(&"WD_C_Fly_Stand")

func turn(change: Vector2) -> void:
	look_yaw = wrapf(look_yaw-change.x,-PI,PI)
	pitch = clampf(pitch-change.y,-1.18,.23)

func direction() -> Vector3:
	return -Basis(Vector3.UP,look_yaw).z

func view_direction() -> Vector3:
	return direction()*cos(pitch)+Vector3.UP*sin(pitch)

func mouth() -> Vector3:
	if jaw_index>=0:
		var point := skeleton.to_global(skeleton.get_bone_global_pose(jaw_index).origin)+direction()*.58
		return point
	return position+direction()*3.6+Vector3.UP*.6

func move(delta: float, movement: Vector2, climb: float, boost: bool, landscape: Node3D) -> void:
	var input := movement.limit_length(1.0)
	var facing := direction()
	var lateral := facing.cross(Vector3.UP)
	var desired := (facing*input.y+lateral*input.x*(.56 if boost else .78))*(24.0 if boost else 14.0)
	desired.y = climb*8.3
	var response := 3.4 if boost else 5.0
	flight_velocity = flight_velocity.lerp(desired,1.0-exp(-response*delta))
	position += flight_velocity*delta
	position.x = clampf(position.x,-95.0,105.0)
	position.z = clampf(position.z,-89.0,89.0)
	var min_y := maxf(3.65,landscape.ground(position.x,position.z)+3.65)
	position.y = clampf(position.y,min_y,45.0)
	if (position.y<=min_y and flight_velocity.y<0) or (position.y>=45.0 and flight_velocity.y>0):
		flight_velocity.y = 0.0
	var heading_diff := wrapf(look_yaw-rotation.y,-PI,PI)
	rotation.y = lerp_angle(rotation.y,look_yaw,1.0-exp(-7.0*delta))
	banking = lerpf(banking,clampf(-input.x*.20+heading_diff*.21,-.42,.42),1.0-exp(-5.0*delta))
	wing.rotation.z = banking
	wing.rotation.x = lerpf(wing.rotation.x,clampf(-flight_velocity.y*.025,-.2,.2),1.0-exp(-4.0*delta))
	var next := &"WD_C_Fly_Stand"
	if flight_velocity.length() > 6.8:
		next = &"WD_C_Glide_Forward" if boost else &"WD_C_Fly_Forward"
	if anim.current_animation!=next and anim.has_animation(next):
		anim.play(next,.34)
