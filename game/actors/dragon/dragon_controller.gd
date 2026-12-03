extends CharacterBody3D

# =============================================================================
# 第 1 节：可以调节的游戏参数
# =============================================================================
# const 表示“运行时不会改变的值”。把速度集中放在这里，初学者修改手感时
# 不需要在整份脚本里寻找数字。例如把 RUN_SPEED 改成 14.0，龙就会跑得更快。
const WALK_SPEED := 5.5
const RUN_SPEED := 10.0
const BACKWARD_SPEED_SCALE := 0.72
const STRAFE_SPEED_SCALE := 0.82
const VERTICAL_SPEED := 8.0
const TURN_SPEED := 4.5

# 飞行速度不是瞬间跳到最大值，而是经过一条平滑曲线逐渐加速。
# MIN 是刚起飞的速度，MAX 是巡航上限，BOOST 是按住 Shift 的上限。
const FLIGHT_MIN_SPEED := 5.0
const FLIGHT_MAX_SPEED := 18.0
const FLIGHT_BOOST_SPEED := 27.0
const FLIGHT_CURVE_SECONDS := 3.2
const FLIGHT_SPEED_RESPONSE := 9.0
const TAKEOFF_HOLD_SECONDS := 0.18
const TAKEOFF_VERTICAL_SPEED := 7.5
const GLIDE_SINK_SPEED := 1.35
const LAND_DESCEND_SPEED := 7.0
const VERTICAL_RESPONSE := 12.0
const FALL_LOW_TO_FLY_STAND_SECONDS := 2.0

# 第三人称相机在龙身后；第一人称相机位于肩背上方。
# 第一人称时会让相机不渲染龙的第 2 可见层，避免翅膀和身体挡住画面。
const THIRD_PERSON_PIVOT := Vector3(0.0, 4.2, 0.0)
const FIRST_PERSON_PIVOT := Vector3(0.0, 3.15, -1.25)
const THIRD_PERSON_DISTANCE := 11.5
const FIRST_PERSON_DISTANCE := 0.2
const DRAGON_VISUAL_LAYER := 2
const BASE_DRAGON_VISUAL_SCALE := 0.01
const BASE_COLLISION_POSITION_Y := 2.4
const BASE_COLLISION_RADIUS := 1.6
const BASE_COLLISION_HEIGHT := 4.8


# =============================================================================
# 第 2 节：取得场景节点
# =============================================================================
# @onready 表示等场景里的子节点都创建好以后再赋值。
# $VisualRoot 是节点路径；%ViewButton 是带 unique_name_in_owner 的唯一节点名。
@onready var visual_root: Node3D = $VisualRoot
@onready var collision_shape: CollisionShape3D = $Collision
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var status_label: Label = %StatusLabel
@onready var action_label: Label = %ActionLabel
@onready var guide_panel: PanelContainer = %GuidePanel
@onready var guide_text: RichTextLabel = %GuideText
@onready var view_button: Button = %ViewButton
@onready var dragon_hud: CanvasLayer = $HUD


# =============================================================================
# 第 3 节：运行时状态
# =============================================================================
# 这些 var 会在游戏运行时变化。例如 flight_mode 记录当前是否在飞行。
var animation_player: AnimationPlayer
var animation_names: Array[StringName] = []
var selectable_actions: Array[StringName] = []
var selected_action := 0
var flight_mode := false
var first_person := false
var action_locked := false
var current_action: StringName = &""
var camera_yaw := 0.0
var camera_pitch := -0.25
var takeoff_hold_time := 0.0
var flight_elapsed_time := 0.0
var current_flight_speed := 0.0
var control_enabled := true
var dragon_size_multiplier := 3.0
var dragon_speed_multiplier := 1.0
var fall_low_active := false
var fall_low_elapsed_time := 0.0
var lava_breath: Node3D
var tuning_paused := false
var lava_held := false
var _lava_flight_yaw := 0.0
var flak_stagger_time := 0.0
var aim_camera: Node3D
const LAVA_HOLD_ANIMATION := &"Lava/FireBreath_Hold"


# =============================================================================
# 第 4 节：初始化模型、动画和按钮
# =============================================================================
func _ready() -> void:
	var dragon := visual_root.get_child(0) if visual_root.get_child_count() > 0 else null
	if dragon == null:
		push_error("Dragon scene needs a model under VisualRoot.")
		status_label.text = "缺少巨龙模型"
		return
	_configure_dragon_visual_layers(dragon)
	lava_breath = load("res://game/combat/fire/dragon_lava.gd").new()
	lava_breath.name = "LavaBreath"
	add_child(lava_breath)

	# AnimationPlayer 在导入的 GLB 内部，所以用递归函数向下查找。
	animation_player = _find_animation_player(dragon)
	if animation_player == null:
		push_error("No AnimationPlayer found in the dragon model.")
		status_label.text = "缺少动画播放器"
		return

	# get_animation_list() 直接读取 GLB 内的动作，因此以后增加动作也不必
	# 手工维护列表。RESET 是 Godot 自动生成的复位动作，不放进动作浏览器。
	animation_names.assign(animation_player.get_animation_list())
	for animation_name in animation_names:
		if String(animation_name).to_upper() != "RESET":
			selectable_actions.append(animation_name)
	selectable_actions.sort()
	_create_lava_hold_animation()
	aim_camera = load("res://game/actors/dragon/dragon_aim_camera.gd").new()
	aim_camera.name = "DragonAimCamera"
	aim_camera.dragon = self
	aim_camera.lava = lava_breath
	add_child(aim_camera)

	animation_player.animation_finished.connect(_on_animation_finished)
	animation_player.active = true
	view_button.pressed.connect(_toggle_view)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# camera_yaw 保存“世界空间”的相机水平朝向，而不是 CameraPivot 相对
	# Dragon 的局部角度。CameraPivot 是 Dragon 的子节点，这样才能在龙转身时
	# 抵消父节点旋转，避免“移动 + 转鼠标”时相机旋转被重复叠加。
	_capture_camera_world_yaw()
	_update_camera_pivot_rotation()
	guide_text.text = _guide_bbcode()
	# Apply the authored P-panel default to the visual, collision, and camera as
	# soon as the Dragon scene is ready.
	reset_dragon_size()
	_show_selected_action()
	_play_candidates(["WD_C_Idle"], false, true)


# =============================================================================
# 第 5 节：每个物理帧读取输入并移动角色
# =============================================================================
func _physics_process(delta: float) -> void:
	if lava_held and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_stop_lava_hold()
	if tuning_paused:
		return
	flak_stagger_time = maxf(0.0, flak_stagger_time - delta)
	if not control_enabled:
		_reset_fall_low_state()
		# The waiting dragon still needs world gravity and floor detection. Without
		# this, it remains 0.2 m above the floor and enters Fall on the first frame
		# after mounting instead of beginning from its idle grounded state.
		velocity.x = 0.0
		velocity.z = 0.0
		if is_on_floor():
			velocity.y = -0.5
		else:
			velocity.y -= float(ProjectSettings.get_setting("physics/3d/default_gravity")) * delta
		move_and_slide()
		return
	if animation_player == null:
		return

	# input_vector 的 x 为左右，y 为前后：
	# A=-1、D=+1、W=-1、S=+1。保留这个二维输入，后面才能准确选择
	# 前跑、后退、左跑和右跑动画。
	var input_vector := Vector2(
		float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
	)
	var sprinting := Input.is_key_pressed(KEY_SHIFT)
	var space_held := Input.is_key_pressed(KEY_SPACE)
	# Resolve takeoff and staged flight steering before constructing velocity.
	_update_takeoff_hold(space_held, delta)
	var air := get_parent().get_node_or_null("FlightCombatDebug")
	var cruise_steered: bool = air != null and air.update_cruise_turn(input_vector, delta)
	if cruise_steered and input_vector.x != 0.0:
		# Turn through a forward arc with A/D alone. W or S still supplies the
		# fore/aft input when held, and locomotion uses that same movement axis.
		input_vector = Vector2(0.0, -1.0 if input_vector.y == 0.0 else input_vector.y)
	input_vector = input_vector.limit_length(1.0)

	# 相机决定“玩家眼中的前方”。去掉 y 分量后，移动不会因为相机向上看
	# 而钻进天空，也不会因为相机向下看而钻进地面。
	var movement_basis := _get_movement_basis()
	var forward := -movement_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := movement_basis.x
	right.y = 0.0
	right = right.normalized()
	var direction := (right * input_vector.x + forward * -input_vector.y).normalized()
	if flight_mode:
		_apply_flight_movement(direction, sprinting, space_held, delta)
		if flak_stagger_time > 0.0:
			velocity.y = minf(velocity.y, -9.0)
	else:
		_apply_ground_movement(direction, input_vector, sprinting, delta)

	# Body follows the movement frame. Airborne breath retains that frame while
	# mouse motion independently steers the neck and shoulder camera.
	if not cruise_steered and direction.length_squared() > 0.01:
		var target_yaw := atan2(-forward.x, -forward.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, TURN_SPEED * delta)

	# Dragon 刚刚可能发生了水平旋转。CameraPivot 是它的子节点，如果不在这里
	# 做反向补偿，父节点的旋转会再次叠加到鼠标视角上，形成旋转正反馈。
	_update_camera_pivot_rotation()

	move_and_slide()

	# 飞行状态碰到地面时，不需要玩家再按一个切换键。
	# 只要已经离开起飞瞬间并且 Space 没有继续提供升力，就自动着陆。
	if flight_mode and is_on_floor() and flight_elapsed_time > 0.35 and not space_held:
		_finish_landing()
	_update_locomotion(input_vector, sprinting, space_held, delta)
	_update_hud()


# 地面移动单独放进函数，代码会比全部挤在 _physics_process 里更好读。
func _apply_ground_movement(direction: Vector3, input_vector: Vector2, sprinting: bool, delta: float) -> void:
	if not is_on_floor():
		velocity.y -= float(ProjectSettings.get_setting("physics/3d/default_gravity")) * delta

	var speed := (RUN_SPEED if sprinting else WALK_SPEED) * get_effective_movement_speed_scale()
	if input_vector.y > 0.2:
		speed *= BACKWARD_SPEED_SCALE
	elif abs(input_vector.x) > abs(input_vector.y):
		speed *= STRAFE_SPEED_SCALE

	velocity.x = move_toward(velocity.x, direction.x * speed, speed * 8.0 * delta)
	velocity.z = move_toward(velocity.z, direction.z * speed, speed * 8.0 * delta)


# 飞行不使用普通重力，但松开 Space 后会有轻微下沉，形成滑翔并最终着陆。
func _apply_flight_movement(direction: Vector3, sprinting: bool, space_held: bool, delta: float) -> void:
	var air := get_parent().get_node_or_null("FlightCombatDebug")
	if air != null and air.enabled:
		air.move(direction,sprinting,space_held,delta)
		return
	flight_elapsed_time += delta

	# smoothstep 曲线 t*t*(3-2*t) 的开头和结尾都很平滑。
	# 它把 0..1 的时间转换成“慢起步、逐渐加速、平滑到顶速”的曲线。
	var curve_t := clampf(flight_elapsed_time / FLIGHT_CURVE_SECONDS, 0.0, 1.0)
	var smooth_curve := curve_t * curve_t * (3.0 - 2.0 * curve_t)
	var size_speed_scale := get_effective_movement_speed_scale()
	var maximum_speed := (FLIGHT_BOOST_SPEED if sprinting else FLIGHT_MAX_SPEED) * size_speed_scale
	var curved_speed := lerpf(FLIGHT_MIN_SPEED * size_speed_scale, maximum_speed, smooth_curve)
	var target_speed := curved_speed if direction.length_squared() > 0.01 else 0.0
	current_flight_speed = move_toward(current_flight_speed, target_speed, FLIGHT_SPEED_RESPONSE * size_speed_scale * delta)
	velocity.x = direction.x * current_flight_speed
	velocity.z = direction.z * current_flight_speed

	# Space 提供升力，E 也是上升备用键，Q 用于快速降落。
	var target_vertical_speed := -GLIDE_SINK_SPEED * size_speed_scale
	if space_held or Input.is_key_pressed(KEY_E):
		target_vertical_speed = VERTICAL_SPEED * size_speed_scale
	elif Input.is_key_pressed(KEY_Q):
		target_vertical_speed = -LAND_DESCEND_SPEED * size_speed_scale
	velocity.y = move_toward(velocity.y, target_vertical_speed, VERTICAL_RESPONSE * size_speed_scale * delta)


# 只有在地面长按 Space 才累积起飞时间。松开后计时立即归零。
func _update_takeoff_hold(space_held: bool, delta: float) -> void:
	if flight_mode:
		return
	if is_on_floor() and space_held:
		takeoff_hold_time += delta
		if takeoff_hold_time >= TAKEOFF_HOLD_SECONDS:
			_begin_flight()
	else:
		takeoff_hold_time = 0.0


func _begin_flight() -> void:
	if flight_mode:
		return
	if lava_held:
		_capture_breath_flight_heading()
	flight_mode = true
	takeoff_hold_time = 0.0
	flight_elapsed_time = 0.0
	_reset_fall_low_state()
	var size_speed_scale := get_effective_movement_speed_scale()
	current_flight_speed = FLIGHT_MIN_SPEED * size_speed_scale
	velocity.y = TAKEOFF_VERTICAL_SPEED * size_speed_scale
	if lava_held:
		return
	action_locked = false
	_trigger_action(["WD_IP_TakeOff", "WD_C_Fly_Stand"])


func _finish_landing() -> void:
	flight_mode = false
	takeoff_hold_time = 0.0
	flight_elapsed_time = 0.0
	_reset_fall_low_state()
	current_flight_speed = 0.0
	velocity.y = 0.0
	if lava_held:
		return
	action_locked = false
	_trigger_action(["WD_IP_Land", "WD_C_Idle"])


# =============================================================================
# 第 6 节：鼠标、按键和按钮事件
# =============================================================================
func _input(event: InputEvent) -> void:
	# Mouse-up must work even if a Control consumes it or capture was released.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
		_stop_lava_hold()
	# Camera motion is sampled before full-screen HUD Controls can consume it.
	# Clicks and keys remain in _unhandled_input so visible UI stays interactive.
	if control_enabled and not tuning_paused and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_apply_camera_motion(event.relative)


func _apply_camera_motion(relative_motion: Vector2) -> void:
	# camera_yaw 始终表示世界空间中的相机朝向。鼠标只改变这个目标值，
	# Dragon 自己的转身不会再额外改变玩家的观察方向。
	camera_yaw = wrapf(camera_yaw - relative_motion.x * 0.003, -PI, PI)
	# The normal view accepts the same vertical range so releasing aim cannot
	# make the next mouse event snap an upward-looking camera back to 20 degrees.
	var pitch_down := -deg_to_rad(lava_breath.settings[&"lava_aim_down"])
	var pitch_up := deg_to_rad(lava_breath.settings[&"lava_aim_pitch"])
	camera_pitch = clampf(camera_pitch - relative_motion.y * 0.003, pitch_down, pitch_up)
	_update_camera_pivot_rotation()


func _capture_camera_world_yaw() -> void:
	# 从当前相机的世界前方向量反推出水平 Yaw。使用方向向量而不是直接读取
	# Euler 角，可以避免 Pitch 存在时全局欧拉角分解造成的歧义。
	var world_forward := -camera.global_basis.z
	world_forward.y = 0.0
	if world_forward.length_squared() <= 0.0001:
		world_forward = -global_basis.z
		world_forward.y = 0.0
	world_forward = world_forward.normalized()
	camera_yaw = atan2(-world_forward.x, -world_forward.z)


func _update_camera_pivot_rotation() -> void:
	# CameraPivot 的本地 Yaw = 目标世界 Yaw - Dragon 的世界 Yaw。
	# 因此 Dragon 向相机方向转身时，CameraPivot 会自动反向补偿相同角度，
	# 相机世界朝向只会由鼠标改变，不会被父节点再次带着旋转。
	var local_yaw := wrapf(camera_yaw - global_rotation.y, -PI, PI)
	camera_pivot.rotation = Vector3(camera_pitch, local_yaw, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
		_stop_lava_hold()
		return
	if not control_enabled or tuning_paused:
		return
	if event is InputEventMouseMotion:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_trigger_action(["WD_C_Attack_Bite_Front"])
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_trigger_lava_breath(true)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and not first_person:
			spring_arm.spring_length = max(7.0 * dragon_size_multiplier, spring_arm.spring_length - dragon_size_multiplier)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and not first_person:
			spring_arm.spring_length = min(28.0 * dragon_size_multiplier, spring_arm.spring_length + dragon_size_multiplier)
	elif event is InputEventKey and event.pressed and not event.echo:
		_handle_key(event.keycode)


func _handle_key(keycode: Key) -> void:
	match keycode:
		KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
		KEY_B:
			_toggle_view()
		KEY_H:
			guide_panel.visible = not guide_panel.visible
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if guide_panel.visible else Input.MOUSE_MODE_CAPTURED
		KEY_F:
			# F 保留为安全的备用起飞/降落键，但主要操作是长按 Space。
			# 使用普通 if/else，不再用会在 Godot 4.5.1 触发类型错误的数组三元式。
			if flight_mode:
				velocity.y = -LAND_DESCEND_SPEED * get_effective_movement_speed_scale()
			else:
				_begin_flight()
		KEY_1:
			_trigger_action(["WD_C_Attack_Bite_Front"])
		KEY_2:
			_trigger_lava_breath()
		KEY_3:
			_trigger_action(["WD_C_Attack_FireBall", "WD_C_Attack_FireBall1"])
		KEY_4:
			_trigger_action(["WD_IP_Attack_Tail_Left", "WD_RM_Attack_Tail_Left"])
		KEY_5:
			_trigger_action(["WD_IP_Attack_Tail_Right", "WD_RM_Attack_Tail_Right"])
		KEY_6:
			_trigger_action(["WD_C_Attack_Wing_Fist_Left", "WD_C_Attack_Wing_Fist_Right"])
		KEY_Z:
			_trigger_action(["WD_IP_Dodge_Ground_Left", "WD_C_Dodge_Air_Left"])
		KEY_X:
			_trigger_action(["WD_IP_Dodge_Ground_Right", "WD_C_Dodge_Air_Right"])
		KEY_T:
			_trigger_action(["WD_C_Sleep_Loop", "WD_C_Sleep_Base"], true)
		KEY_G:
			_trigger_action(["WD_C_Sleep_End", "WD_C_Idle"])
		KEY_C:
			_trigger_action(["WD_C_Damage_Front_Left", "WD_IP_Damage_Left"])
		KEY_V:
			_trigger_action(["WD_C_Death01", "WD_C_Death02"])
		KEY_J:
			_select_relative(-1)
		KEY_K:
			_select_relative(1)
		KEY_ENTER, KEY_KP_ENTER:
			if not selectable_actions.is_empty():
				_play_animation(selectable_actions[selected_action], true, false)
		KEY_R:
			var fire := get_parent().get_node_or_null("ReferenceFireDebug")
			if fire != null:
				fire.clear_effect()
			else:
				lava_breath.clear_lava()
			global_position = Vector3(0, 0.2, 0)
			velocity = Vector3.ZERO
			flight_mode = false
			flak_stagger_time = 0.0
			action_locked = false
			takeoff_hold_time = 0.0
			flight_elapsed_time = 0.0
			current_flight_speed = 0.0


# =============================================================================
# 第 7 节：根据移动方向选择动画
# =============================================================================
# 这是本次“跑动看起来真实”的核心。旧代码只判断有没有移动，因此无论按
# W、A、S、D 都播放 Forward。现在保留 input_vector，并按轴向选择动作。
func _update_locomotion(input_vector: Vector2, sprinting: bool, space_held: bool, delta: float) -> void:
	# Fall Low is a distinct recoverable airborne state. It is evaluated before
	# action_locked so an old attack/action cannot prevent the dragon from
	# entering its falling animation.
	if not flight_mode and not is_on_floor():
		_update_fall_low_state(space_held, delta)
		return

	if fall_low_active:
		_reset_fall_low_state()

	if action_locked:
		return

	if flight_mode:
		_play_flight_locomotion(input_vector)
		return

	if input_vector.length_squared() < 0.01:
		_play_candidates(["WD_C_Idle"], false, true)
		return

	# 后退斜向动作在资源中有专门版本，先判断它们。
	if input_vector.y > 0.25 and input_vector.x < -0.25:
		_play_candidates(["WD_IP_WalkBack_Left", "WD_RM_WalkBack_Left"], false, true)
	elif input_vector.y > 0.25 and input_vector.x > 0.25:
		_play_candidates(["WD_IP_WalkBack_Right", "WD_RM_WalkBack_Right"], false, true)
	elif abs(input_vector.y) >= abs(input_vector.x):
		if input_vector.y < 0.0:
			if sprinting:
				_play_candidates(["WD_IP_Run_Forward", "WD_IP_Trot_Forward"], false, true)
			else:
				_play_candidates(["WD_IP_Trot_Forward", "WD_IP_Walk_Forward"], false, true)
		else:
			_play_candidates(["WD_IP_WalkBack", "WD_RM_WalkBack"], false, true)
	elif input_vector.x < 0.0:
		if sprinting:
			_play_candidates(["WD_IP_Run_Left", "WD_IP_Trot_Left"], false, true)
		else:
			_play_candidates(["WD_IP_Trot_Left", "WD_IP_Walk_Left"], false, true)
	else:
		if sprinting:
			_play_candidates(["WD_IP_Run_Right", "WD_IP_Trot_Right"], false, true)
		else:
			_play_candidates(["WD_IP_Trot_Right", "WD_IP_Walk_Right"], false, true)


func _update_fall_low_state(space_held: bool, delta: float) -> void:
	if not fall_low_active:
		fall_low_active = true
		fall_low_elapsed_time = 0.0
		action_locked = false

	# Space has priority over the two-second timeout and immediately stops the
	# downward state. The dragon receives lift on this frame instead of waiting
	# for the ground-only takeoff hold logic.
	if space_held:
		_resume_flight_from_fall(true)
		return

	fall_low_elapsed_time += delta
	if fall_low_elapsed_time >= FALL_LOW_TO_FLY_STAND_SECONDS:
		_resume_flight_from_fall(false)
		return

	# Prefer the requested low-fall animation. The other names are fallbacks for
	# compatible dragon files which do not contain WD_C_Fall_Low.
	_play_candidates(["WD_C_Fall_Low", "WD_C_Fall_Loop", "WD_IP_Jump_In_Place"], false, true)


func _resume_flight_from_fall(space_interrupted: bool) -> void:
	if lava_held:
		_capture_breath_flight_heading()
	flight_mode = true
	takeoff_hold_time = 0.0
	flight_elapsed_time = 0.0
	current_flight_speed = 0.0
	action_locked = false
	var size_speed_scale := get_effective_movement_speed_scale()
	velocity.y = VERTICAL_SPEED * size_speed_scale if space_interrupted else 0.0
	_reset_fall_low_state()
	_play_candidates(["WD_C_Fly_Stand"], false, true)


func _reset_fall_low_state() -> void:
	fall_low_active = false
	fall_low_elapsed_time = 0.0


func _play_flight_locomotion(input_vector: Vector2) -> void:
	if input_vector.length_squared() < 0.01:
		_play_candidates(["WD_C_Fly_Stand"], false, true)
	elif abs(input_vector.y) >= abs(input_vector.x):
		if input_vector.y < 0.0:
			_play_candidates(["WD_C_Fly_Forward", "WD_C_Glide_Forward"], false, true)
		else:
			_play_candidates(["WD_C_Fly_Backwards"], false, true)
	elif input_vector.x < 0.0:
		_play_candidates(["WD_C_Fly_Left", "WD_C_Glide_Left"], false, true)
	else:
		_play_candidates(["WD_C_Fly_Right", "WD_C_Glide_Right"], false, true)


# =============================================================================
# 第 8 节：统一的动画播放函数
# =============================================================================
# candidates 是候选动作名。这里故意使用普通 Array，而不是 Array[String]：
# Godot 4.5.1 会把条件表达式生成的列表视为普通 Array，严格类型会在运行时报错。
# 列表内容全部由本脚本写死，因此放宽容器类型不会引入不可信数据。
# 第一个动作不存在时会尝试第二个，适合兼容不同资源。
# lock_action=true 会暂时阻止走路动画覆盖攻击动作。
# loop_action=true 会把 Animation.loop_mode 设为循环，解决跑一步就停的问题。
func _trigger_action(candidates: Array, loop_action := false) -> void:
	_stop_lava_hold()
	if lava_breath != null:
		lava_breath.cancel_burst()
	_play_candidates(candidates, true, loop_action)


func _trigger_lava_breath(continuous := false) -> void:
	var flow := get_parent().get_node_or_null("CharacterDragonFlow")
	if not control_enabled or tuning_paused or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if flak_stagger_time > 0.0:
		return
	if flow == null or not bool(flow.get("mounted")) or lava_breath == null:
		return
	if continuous and lava_held:
		return
	if not continuous and (action_locked or lava_breath.is_active()):
		return
	if continuous:
		_capture_breath_flight_heading()
		lava_held = true
		action_locked = false
		# Locomotion keeps the entire body; the skeleton modifier layers only
		# neck aiming and the mouth/tongue pose over walk/run/flight animation.
		if "FireBreath" in String(current_action):
			_play_candidates(["WD_C_Fly_Stand"] if flight_mode else ["WD_C_Idle"], false, true)
		lava_breath.start_spray()
		aim_camera.set_aiming(true)
		action_label.text = "持续喷火 · 可移动 · 鼠标瞄准"
		return
	var animation_name := _resolve_animation(["WD_C_Attack_FireBreath", "WD_C_Attack_FireBreath1"])
	if animation_name == &"":
		return
	_play_animation(animation_name, true, false)
	# The longest debug burst must fit inside the animation instead of being
	# truncated by animation_finished (the imported clip is about 5.83 seconds).
	var burst_seconds: float = lava_breath.settings[&"lava_delay"] + lava_breath.settings[&"lava_duration"] + 0.15
	animation_player.speed_scale = minf(1.0, animation_player.get_animation(animation_name).length / burst_seconds)
	lava_breath.start_burst()


func apply_flak_hit() -> void:
	if not flight_mode or not control_enabled:
		return
	_stop_lava_hold()
	lava_breath.cancel_burst()
	if action_locked and "FireBreath" in String(current_action):
		action_locked = false
		_play_candidates(["WD_C_Fly_Stand"], false, true)
	var air := get_parent().get_node_or_null("FlightCombatDebug")
	if air != null:
		air.set_hover(false)
	flak_stagger_time = 0.9
	velocity.y = minf(velocity.y, -9.0)


func _stop_lava_hold() -> void:
	if not lava_held:
		return
	if flight_mode:
		# Return normal camera steering to the retained heading, so release does
		# not turn a forward flight toward the former sideways breath target.
		camera_yaw = _lava_flight_yaw
		var air := get_parent().get_node_or_null("FlightCombatDebug")
		if air == null or not air.is_camera_blending():
			_update_camera_pivot_rotation()
	lava_held = false
	lava_breath.cancel_burst()
	action_locked = false
	if aim_camera != null:
		aim_camera.set_aiming(false)
	if action_label != null:
		action_label.text = "正在播放动作 %d / %d" % [selectable_actions.find(current_action) + 1, selectable_actions.size()]
	# Releasing aim preserves the current walk/run/flight pose.


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _accept_focus_loss():
		if lava_held:
			print("LAVA_INPUT: stopped spray on window focus loss")
		_stop_lava_hold()


func _accept_focus_loss() -> bool:
	return true


func _create_lava_hold_animation() -> void:
	var name := _resolve_animation(["WD_C_Attack_FireBreath", "WD_C_Attack_FireBreath1"])
	if name == &"":
		return
	var source := animation_player.get_animation(name)
	var hold := Animation.new()
	hold.length = 0.8
	hold.loop_mode = Animation.LOOP_PINGPONG
	# Sample only the sustained open-mouth part, excluding windup and recovery.
	for source_track in source.get_track_count():
		var type := source.track_get_type(source_track)
		if type not in [Animation.TYPE_ROTATION_3D, Animation.TYPE_POSITION_3D, Animation.TYPE_SCALE_3D]:
			continue
		var track := hold.add_track(type)
		hold.track_set_path(track, source.track_get_path(source_track))
		for sample in 25:
			var time := sample / 30.0
			var value: Variant
			match type:
				Animation.TYPE_ROTATION_3D:
					value = source.rotation_track_interpolate(source_track, 3.0 + time)
				Animation.TYPE_POSITION_3D:
					value = source.position_track_interpolate(source_track, 3.0 + time)
				Animation.TYPE_SCALE_3D:
					value = source.scale_track_interpolate(source_track, 3.0 + time)
			hold.track_insert_key(track, time, value)
	var library := AnimationLibrary.new()
	library.add_animation(&"FireBreath_Hold", hold)
	animation_player.add_animation_library(&"Lava", library)


func _play_candidates(candidates: Array, lock_action: bool, loop_action: bool) -> void:
	var resolved := _resolve_animation(candidates)
	if resolved != &"":
		_play_animation(resolved, lock_action, loop_action)


func _play_animation(animation_name: StringName, lock_action: bool, loop_action: bool) -> void:
	if lava_breath != null and "FireBreath" not in String(animation_name):
		if lock_action:
			_stop_lava_hold()
		if not lava_held:
			lava_breath.cancel_burst()
	var animation := animation_player.get_animation(animation_name)
	if animation != null:
		animation.loop_mode = Animation.LOOP_LINEAR if loop_action else Animation.LOOP_NONE

	if current_action == animation_name and animation_player.is_playing():
		return
	if flight_mode and lock_action and "FireBreath" in String(animation_name):
		_capture_breath_flight_heading()
	current_action = animation_name
	action_locked = lock_action
	animation_player.speed_scale = 1.0
	animation_player.play(animation_name, 0.16)
	action_label.text = "持续喷火 · 可移动 · 鼠标瞄准" if lava_held else "正在播放动作 %d / %d" % [selectable_actions.find(animation_name) + 1, selectable_actions.size()]


func _resolve_animation(candidates: Array) -> StringName:
	for candidate in candidates:
		var wanted := String(candidate).to_lower()
		for animation_name in animation_names:
			var actual := String(animation_name).to_lower()
			if actual == wanted or actual.ends_with("/" + wanted):
				return animation_name
	return &""


# =============================================================================
# 第 9 节：第一/第三人称相机
# =============================================================================
func _toggle_view() -> void:
	if lava_held:
		return
	var air := get_parent().get_node_or_null("FlightCombatDebug")
	if air != null:air.finish_camera_blend()
	_set_first_person(not first_person)


func _set_first_person(enabled: bool) -> void:
	first_person = enabled
	if first_person:
		camera_pivot.position = FIRST_PERSON_PIVOT * dragon_size_multiplier
		spring_arm.spring_length = FIRST_PERSON_DISTANCE * dragon_size_multiplier
		camera.near = 0.05
		camera.set_cull_mask_value(DRAGON_VISUAL_LAYER, false)
		view_button.text = "第三人称视角  [B]"
	else:
		camera_pivot.position = THIRD_PERSON_PIVOT * dragon_size_multiplier
		spring_arm.spring_length = THIRD_PERSON_DISTANCE * dragon_size_multiplier
		camera.near = 0.1
		camera.set_cull_mask_value(DRAGON_VISUAL_LAYER, true)
		view_button.text = "第一人称视角  [B]"


# 所有龙模型节点只放到可见层 2。第一人称相机关闭这一层后，龙仍在游戏中
# 移动和投射阴影，但不会用翅膀遮满屏幕。
func _configure_dragon_visual_layers(node: Node) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = 1 << (DRAGON_VISUAL_LAYER - 1)
	for child in node.get_children():
		_configure_dragon_visual_layers(child)


# =============================================================================
# 第 10 节：动作浏览器、辅助查找和 HUD
# =============================================================================
func _select_relative(offset: int) -> void:
	if selectable_actions.is_empty():
		return
	selected_action = wrapi(selected_action + offset, 0, selectable_actions.size())
	_show_selected_action()


func _show_selected_action() -> void:
	if selectable_actions.is_empty():
		action_label.text = "未导入动作"
	else:
		action_label.text = "动作 %d / %d" % [selected_action + 1, selectable_actions.size()]


func _on_animation_finished(animation_name: StringName) -> void:
	if animation_name == current_action:
		action_locked = false
		if lava_breath != null and not lava_held:
			lava_breath.cancel_burst()


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found:
			return found
	return null


func _update_hud() -> void:
	var mode := "飞行" if flight_mode else "地面"
	var view := "过肩瞄准" if lava_held else ("第一人称" if first_person else "第三人称")
	var displayed_speed := current_flight_speed if flight_mode else Vector2(velocity.x, velocity.z).length()
	status_label.text = "%s  |  %s  |  速度 %.1f  |  动作数量 %d" % [mode, view, displayed_speed, selectable_actions.size()]


func reset_dragon_size() -> void:
	set_dragon_size_multiplier(float(get_meta(&"default_dragon_size", 3.0)))


func set_dragon_size_multiplier(value: float) -> void:
	dragon_size_multiplier = clampf(value, 0.25, 5.0)
	visual_root.scale = Vector3.ONE * BASE_DRAGON_VISUAL_SCALE * dragon_size_multiplier
	collision_shape.position.y = BASE_COLLISION_POSITION_Y * dragon_size_multiplier
	var mount_points := get_node_or_null("MountPoints") as Node3D
	if mount_points != null:
		mount_points.scale = Vector3.ONE * dragon_size_multiplier
	var capsule := collision_shape.shape as CapsuleShape3D
	if capsule != null:
		capsule.radius = BASE_COLLISION_RADIUS * dragon_size_multiplier
		capsule.height = BASE_COLLISION_HEIGHT * dragon_size_multiplier
	_set_first_person(first_person)
	var mount_component := get_node_or_null("DragonMountComponent")
	if mount_component != null and mount_component.has_method("update_mount_interaction_bounds"):
		mount_component.update_mount_interaction_bounds()


func get_dragon_size_multiplier() -> float:
	return dragon_size_multiplier


func set_dragon_speed_multiplier(value: float) -> void:
	dragon_speed_multiplier = clampf(value, 0.1, 5.0)


func get_dragon_speed_multiplier() -> float:
	return dragon_speed_multiplier


func get_effective_movement_speed_scale() -> float:
	return dragon_size_multiplier * dragon_speed_multiplier


func _get_movement_basis() -> Basis:
	var air := get_parent().get_node_or_null("FlightCombatDebug")
	if air != null and air.enabled and air.hovering and flight_mode:
		return Basis(Vector3.UP,air.hover_yaw)
	if flight_mode and (lava_held or (action_locked and "FireBreath" in String(current_action))):
		return Basis(Vector3.UP, _lava_flight_yaw)
	if air != null and air.uses_cruise_turn():
		return Basis(Vector3.UP, global_rotation.y)
	if air != null and air.is_camera_blending():
		# Camera recenters visually while movement retains its original heading.
		return Basis(Vector3.UP,camera_yaw)
	if lava_held and aim_camera != null:
		return aim_camera.camera.global_basis
	return camera.global_basis


func get_flight_neck_yaw() -> float:
	var air := get_parent().get_node_or_null("FlightCombatDebug")
	return air.get_cruise_neck_yaw() if air != null else 0.0


func _capture_breath_flight_heading() -> void:
	var forward := get_w_forward_direction()
	_lava_flight_yaw = atan2(-forward.x, -forward.z)


func get_w_forward_direction() -> Vector3:
	# The rider and movement must use the same frame, including airborne aim.
	var forward := -_get_movement_basis().z
	forward.y = 0.0
	if forward.length_squared() <= 0.0001:
		forward = -global_basis.z
		forward.y = 0.0
	return forward.normalized()


func set_control_enabled(enabled: bool) -> void:
	if not enabled:
		_stop_lava_hold()
		flak_stagger_time = 0.0
	tuning_paused = false
	if not enabled and lava_breath != null:
		lava_breath.cancel_burst()
	# 重新取得控制权时，以此刻实际的相机世界朝向作为新的基准。这样即使龙在
	# 未控制期间被骑乘流程或其他系统调整过 Transform，上龙也不会突然跳视角。
	if enabled and not control_enabled:
		_capture_camera_world_yaw()
		_update_camera_pivot_rotation()
	control_enabled = enabled
	velocity = Vector3.ZERO
	camera.current = enabled
	dragon_hud.visible = enabled
	set_process_input(enabled)
	set_process_unhandled_input(enabled)
	if not enabled and animation_player != null:
		flight_mode = false
		action_locked = false
		_play_candidates(["WD_C_Idle"], false, true)


func set_tuning_paused(paused: bool) -> void:
	# Debug editing holds the dragon in place without resetting flight or cameras.
	tuning_paused = paused
	if not paused and aim_camera != null:
		aim_camera.set_preview(false)
	if paused:
		_stop_lava_hold()
		lava_breath.cancel_burst()
		_play_candidates(["WD_C_Fly_Stand"] if flight_mode else ["WD_C_Idle"], false, true)


func get_follow_camera() -> Camera3D:
	return camera


# =============================================================================
# 第 11 节：游戏内帮助文字
# =============================================================================
func _guide_bbcode() -> String:
	return """[font_size=20][b]移动[/b][/font_size]
[b]W A S D[/b] 方向移动    [b]Shift[/b] 奔跑 / 飞行加速
[b]按住空格键[/b] 起飞并上升    松开：滑翔下降    [b]Q[/b] 快速降落
[b]F[/b] 紧急起飞 / 下降    [b]E[/b] 备用上升键
移动鼠标：观察    滚轮：第三人称缩放    [b]R[/b] 重置

[font_size=20][b]相机[/b][/font_size]
[b]B[/b] 或右上角按钮：切换第一 / 第三人称
第一人称视角会隐藏巨龙模型，避免翅膀遮挡画面。

[font_size=20][b]战斗与反应[/b][/font_size]
[b]鼠标左键 / 1[/b] 撕咬    [b]按住右键[/b] 持续喷火，松开停止
喷吐时移动鼠标：龙头瞄准    [b]2[/b] 单次喷吐（骑乘时）
[b]Ctrl+F1[/b] 火焰方案与参数，修改后立即生效
[b]3[/b] 火球    [b]4 / 5[/b] 尾部攻击    [b]6[/b] 翅膀攻击
[b]Z / X[/b] 左 / 右闪避    [b]C[/b] 受伤    [b]V[/b] 死亡
[b]T[/b] 睡觉    [b]G[/b] 醒来

[font_size=20][b]全部动作浏览[/b][/font_size]
[b]J / K[/b] 上一个 / 下一个动作    [b]Enter[/b] 播放选中动作
原地动作与根运动动作均可浏览。

[b]H[/b] 关闭帮助。 [b]Esc[/b] 释放 / 捕获鼠标。"""
