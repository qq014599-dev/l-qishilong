# 制作过程与技术说明

## 1. 模型、骨架和动作来源

游戏是 Unreal Engine 4.26 打包项目。资源从 `HeIsReal-WindowsNoEditor.pak` 中读取，使用 UModel 按 UE 4.26 格式导出：

- 主模型：`SK_Irval_the_Wyvern_Re.psk`
- 其他模型：PA、Mobile 和 8 个 Horn 变体
- 动作：135 个 `.psa`
- 纹理：35 张 `.png`

Blender 中以 `SK_Irval_the_Wyvern_Re` 作为主模型。PSK 创建网格和 Armature；每个 PSA 都导入到同一 Armature 上成为 Action。网格的父级和 Armature Modifier 都明确指向这套骨架。

## 2. Blender 材质

主模型有两个材质槽：

- `MI_Eye_Yellow`：Base Color 使用 `T_Eye.png`，附加少量自发光，使眼睛在阴影下仍可见。
- `MI_Wyvern_Realistic_Grey`：Base Color 使用 `T_Irval_The_Wyven_Albedo_Grey.png`；Normal 使用 `T_Irval_The_Wyven_Normal.png`。

AO 与 Metallic/Smoothness 贴图也打包在 `blender/Irval_FullRig_Textured.blend` 中，方便以后继续调整材质。当前 Godot GLB 使用 Albedo、Normal 和适合写实皮肤的固定 Roughness/Metallic 参数，避免 Unreal 打包通道与 glTF 通道定义不同导致材质异常。

## 3. 为什么使用 GLB

单动作 FBX 每个都重复包含网格和骨架，不适合实时项目。Blender 以 glTF `ACTIONS` 模式输出 `Irval_Dragon_Textured.glb`：

- 只保存一份网格和一套骨架。
- 内置全部 135 个动画。
- Albedo、Normal 和眼睛贴图嵌入 GLB。
- Godot 可以通过一个 AnimationPlayer 在运行时切换动作。

模型原始单位近似厘米，长度约 12 米，因此 Godot 的 `VisualRoot` 使用 `0.01` 比例。模型额外旋转 180 度，使它的前方向与 Godot 的角色前进方向一致。

## 4. Godot 控制器

`Dragon` 是 `CharacterBody3D`：

- 地面模式使用重力、碰撞、走路、奔跑和跳跃。
- 飞行模式关闭重力，通过 `WASD + E/Q` 做三维移动。
- 相机由 `CameraPivot + SpringArm3D + Camera3D` 组成，鼠标控制环绕，滚轮控制距离。
- 移动时优先使用 `WD_IP_*` 原地动画，由 CharacterBody3D 负责真实位移，避免根骨位移和物理位移重复。
- 所有动作通过 AnimationPlayer 名称查找，切换时使用 0.16 秒混合。
- J/K 从 GLB 的实际动画列表中浏览动作，因此新增动作后不需要修改列表代码。

## 5. 验证结果

使用 Godot 4.6.3 完成实际导入和运行验证：

- AnimationPlayer 动作数：135
- MeshInstance3D：1
- 带 Albedo 贴图的材质面：2
- 带 Normal 贴图的材质面：1
- 主场景无 GDScript 解析错误或运行错误
- 已离线渲染 1280x720 预览帧，确认相机、比例、地面、光照、贴图和待机动作正常

Godot 导入器会为基础睡眠片段生成同名内部条目，因此导出时把原始
`WD_C_Sleep` 改名为 `WD_C_Sleep_Base`，避免 AnimationLibrary 重名错误。
