extends Control


var player: Node
var visible_mode: int = 1


func _init() -> void:
	RenderingServer.set_debug_generate_wireframes(true)


func _process(p_delta) -> void:
	$Label.text = "帧率：%d\n" % Engine.get_frames_per_second()
	if(visible_mode == 1):
		var move_speed := 0.0
		if player:
			var configured_speed = player.get("walk_speed")
			if configured_speed == null:
				configured_speed = player.get("MOVE_SPEED")
			move_speed = float(configured_speed) if configured_speed != null else 0.0
		$Label.text += "移动速度：%.1f\n" % move_speed if player else ""
		$Label.text += "位置：%.1v\n" % player.global_position if player else ""
		$Label.text += """
			骑士 / 巨龙
			移动：WASD
			奔跑：Shift   跳跃 / 飞行：空格键
			骑士视角：C   巨龙视角：B
			骑乘 / 下龙：E
			参数调节面板：P
			岩浆参数 Debug：Ctrl+F1
			NPC 士兵方阵：Ctrl+F2
			场景选择：Ctrl+0 / Ctrl+F10
			持续喷岩浆：按住右键，鼠标瞄准

			窗口
			退出：F8
			界面显示切换：F9
			渲染模式：F10
			全屏切换：F11
			鼠标捕获切换：Esc / F12
			"""


func _unhandled_key_input(p_event: InputEvent) -> void:
	if p_event is InputEventKey and p_event.pressed:
		match p_event.keycode:
			KEY_F8:
				get_tree().quit()
			KEY_F9:
				visible_mode = (visible_mode + 1 ) % 3
				$Label/Panel.visible = (visible_mode == 1)
				visible = visible_mode > 0
			KEY_F10:
				var vp = get_viewport()
				vp.debug_draw = (vp.debug_draw + 1 ) % 6
				get_viewport().set_input_as_handled()
			KEY_F11:
				toggle_fullscreen()
				get_viewport().set_input_as_handled()
			KEY_ESCAPE, KEY_F12:
				if Input.get_mouse_mode() == Input.MOUSE_MODE_VISIBLE:
					Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
				else:
					Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
				get_viewport().set_input_as_handled()
		
		
func toggle_fullscreen() -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN or \
		DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2(1280, 720))
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
