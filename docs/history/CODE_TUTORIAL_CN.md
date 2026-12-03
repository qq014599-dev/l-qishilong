# 从零理解 Irval 龙控制器

这份说明假设你没有写过 Godot 代码。建议在 Godot 编辑器中同时打开 `main.tscn`、`scripts/dragon_controller.gd` 和 `shaders/rugged_desert.gdshader`，按下面顺序阅读。

## 1. 场景和脚本是什么关系

`main.tscn` 是场景树，负责放置地面、灯光、Dragon、相机和界面。`dragon_controller.gd` 挂在 Dragon 节点上，负责告诉这个节点什么时候移动、播放什么动作、相机放在哪里。

`extends CharacterBody3D` 的意思是：这份脚本继承 Godot 的三维角色能力，可以使用 `velocity`、`is_on_floor()` 和 `move_and_slide()`。

## 2. 变量的三种常见写法

```gdscript
const RUN_SPEED := 10.0
var flight_mode := false
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
```

- `const`：不会变化的配置。
- `var`：运行时会变化的状态。
- `@onready var`：场景创建完后取得一个子节点。

## 3. 为什么需要 `_physics_process(delta)`

Godot 固定频率调用 `_physics_process`。每一帧先读取 WASD，再计算方向和速度，最后执行 `move_and_slide()`。`delta` 是这一帧经过的秒数；加速度乘以 delta 后，不同帧率下移动速度仍一致。

## 4. 前后左右动画如何选择

输入被保存为 `Vector2`：

- W：`(0, -1)`
- S：`(0, 1)`
- A：`(-1, 0)`
- D：`(1, 0)`

`_update_locomotion()` 比较 x 和 y 的绝对值，判断主要方向，再分别选择 `Run_Forward`、`WalkBack`、`Run_Left` 或 `Run_Right`。第三个参数 `true` 会把动作设为循环，因此按住按键时不会只跑一步。

## 5. 为什么移动使用 `WD_IP_*`

IP 是 In Place，骨架原地跑。真正位置由 CharacterBody3D 改变。这样碰撞体、相机和模型永远保持同步。`WD_RM_*` 自带根骨位移，如果再让 CharacterBody3D 移动，就会出现双倍位移或模型离开碰撞体。

## 6. 攻击为什么不会立刻被跑步覆盖

攻击调用 `_trigger_action()`，把 `action_locked` 设为 true。`_update_locomotion()` 看到锁定后暂时返回。攻击结束时，AnimationPlayer 发出 `animation_finished` 信号，脚本再解除锁定。

## 7. 第一人称为什么不会被龙挡住

所有龙网格放在可见层 2。第三人称相机显示层 2；第一人称相机关闭层 2。龙的物理、动画和阴影仍然存在，只是不绘制到第一人称相机中。

按钮的 `pressed` 信号连接到 `_toggle_view()`。键盘 `P` 调用同一个函数，所以按钮和快捷键不会产生两套不同逻辑。

## 8. 沙漠 Shader 怎样工作

Shader 在 GPU 上运行：

1. `hash_21()` 生成稳定伪随机数。
2. `value_noise()` 把随机值平滑连接成噪声。
3. `fbm()` 叠加五层噪声，形成大沙丘和细碎岩石。
4. `vertex()` 改变顶点高度，让地面轮廓真正起伏。
5. `fragment()` 为每个像素计算浅沙、深沙、岩块和粗糙度。

## 9. 适合初学者的修改练习

1. 把 `RUN_SPEED` 从 10 改成 14，观察速度变化。
2. 把动作混合时间 `0.16` 改成 `0.35`，观察动作切换变柔和。
3. 修改 Shader 的 `sand_light` 和 `sand_mid`，制作红色荒漠。
4. 修改 `FIRST_PERSON_PIVOT` 的 y 和 z，找到你最喜欢的骑乘视角。
5. 在 `_handle_key()` 中仿照数字键动作，给一个新按键绑定其他 Action。

修改后先保存，再运行项目。发生错误时，Godot 下方面板会显示文件名和行号；先读第一条红色错误，因为后面的错误经常只是第一条错误引起的连锁反应。

