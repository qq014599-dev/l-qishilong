# 骑士到飞龙控制说明

## 游戏流程

1. 游戏开始时默认控制骑士，飞龙在原地播放待机动作。
2. 使用 WASD 操控骑士靠近飞龙。
3. 进入飞龙附近的提示范围后按 E。
4. 骑士隐藏并关闭碰撞，控制权和摄像机切换到飞龙。

## 骑士操作

- WASD：移动
- Shift：奔跑
- Space：跳跃
- 鼠标：控制右肩后方第三人称摄像机
- P：打开或关闭调试面板，可调整步行、奔跑、动作、跳跃参数和龙模型大小
- E：靠近飞龙时骑乘

骑士的 Idle、Walk 和 Run 明确使用从 `I:\j角色模型\wasd` 迁移到 `assets/animations/wasd` 的动作，并以代码移动配合原地动画，避免动画结束时角色回到原点。待机期间会播放同一动作包中的随机手势动作。

### 跳跃动作规则

- 原地按下 Space：立即起跳并播放 `Jump`
- 移动时按下 Space：立即起跳并播放 `Jump2`
- 方向键 + Shift 跑动时按下 Space：立即播放 `Running_Jump`
- 跑动跳跃且前方障碍高度低于人物一半：优先播放 `Running_Jump_wall`
- 从高处下落超过 2.5 米：自动切换 `Jumping_down`
- 持续按住 Space：达到完整的 2.2 米跳跃高度
- 上升阶段提前松开 Space：垂直速度乘以 0.45，提前进入下落

所有跳跃使用 CharacterBody3D 代码控制实际高度和位移。Jump 类动画的 Root/Hips X、Y、Z 位移均已原地化；Walk/Run 继续保留 Hips 的轻微上下运动。跳跃动作存放在 `assets/animations/jump_godot45`。

## 飞龙操作

骑乘后保留原飞行 Demo 的完整操作。屏幕左上角显示当前状态，按 H 可查看操作指南；B 切换飞龙第一/第三人称视角，P 仍然打开调试面板，可实时调整龙模型大小（0.25×–3.0×），碰撞体和摄像机距离会同步变化。

## 主要整合文件

- `main.tscn`：骑士、飞龙、交互提示和两个控制模式
- `scripts/character_dragon_flow.gd`：靠近检测、E 键骑乘、控制权和摄像机切换
- `scripts/dragon_controller.gd`：增加飞龙控制启停接口
- `scenes/third_person/player.tscn`：骑士角色和第三人称摄像机
- `scripts/third_person/third_person_player.gd`：骑士移动、动作和摄像机
- `scripts/third_person/runtime_tuning_panel.gd`：P 参数面板
