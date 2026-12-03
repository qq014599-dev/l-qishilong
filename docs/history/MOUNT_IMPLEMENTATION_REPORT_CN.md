# Irval 骑龙过渡实现报告

## 资源诊断

1. 上龙动画文件：`res://assets/animations/mount_godot45/Climbing.fbx`，来源为 `I:\j角色模型\wasd\Climbing.fbx`。
2. 动画真实名称：`mixamo_com`。
3. 原始长度：`3.83333325386047` 秒，运行时固定 `TimeScale = 1.0`。
4. 源 Skeleton：`Climbing/Skeleton3D`，65 根骨；目标 Skeleton：`Player/ModelRoot/CharacterModel/juese_Armature/Skeleton3D`，57 根骨。
5. Retarget 诊断：Spine、腿、脚、脚趾、手臂、前臂、手的 Rest Rotation 差均为 0°；Hips Rest Rotation 差为约 55.1195°。代码使用 Rest-space quaternion conjugation 修正 Hips，不再只做 BoneName 轨道重命名。
6. 原动画只有 Hips 带 POSITION_3D；Foot/Toe/Leg/Spine/Arm/ForeArm/Hand 均无 Position Track；没有任何 SCALE_3D Track。导入后仍统一清理非 Root/Hips Position 与全部 Scale。

## RiderSeat 与场景节点

7. RiderSeat 绑定到龙的 `Pelvis` 骨。运行时路径：`Dragon/VisualRoot/Irval_Dragon_Textured/SK_Irval_the_Wyvern_Re_Armature/Skeleton3D/RiderSeatAttachment/RiderSeat`。
8. MountStart 路径：
   - `Dragon/MountPoints/MountStartLeft`
   - `Dragon/MountPoints/MountStartRight`
   - 下龙点：`Dragon/MountPoints/DismountPointLeft`
9. 新增场景节点：`InteractionArea`、`MountPoints`、左右 MountStart、`DismountPointLeft`、`RiderCameraRig`、`DragonMountComponent`，以及运行时 BoneAttachment/RiderSeat。

## 状态、Motion Warp 与镜头

10. 状态流程：`ON_FOOT -> MOUNT_ALIGN -> MOUNTING -> MOUNTED -> DISMOUNTING`。
11. `mount_attach_ratio = 0.82`。
12. Motion Warp 使用动画 normalized progress 和 smoothstep 分段权重：前 20% 保持 MountStart，20% 到 82% 平滑收敛到动态 RiderSeat；位置和旋转分别可配置。CharacterBody3D 世界位置只由代码写入，FBX 不直接驱动世界坐标。
13. 镜头在 attach 时建立临时 Camera3D，从人物相机 Transform/FOV 插值到龙相机，默认 `camera_blend_duration = 0.65` 秒，结束后再切换 current，不瞬切。
14. Mounted 后 Player physics、重力、jump、move_and_slide 和碰撞关闭；Dragon 是唯一世界移动主体；Player 保持可见并逐帧跟随 RiderSeat。Climbing 最后一帧作为当前 RiderIdle 占位姿势。

## 修改与新增文件

- `scripts/third_person/third_person_player.gd`：Mount 动画加载、轨道清理、Rest-space Retarget、播放与时长接口。
- `scripts/character_dragon_flow.gd`：完整骑乘状态机、Align、Motion Warp、挂座、上下龙、镜头混合和控制权切换。
- `scripts/dragon_mount_component.gd`：交互点访问、骨骼挂座、RiderSeat 跟随与安全下龙检测。
- `scripts/dragon_controller.gd`：未操控时仍执行落地重力/地面检测，防止启用控制第一帧误播 Fall。
- `main.tscn`：新增交互区、Mount/Dismount 标记、RiderCameraRig 与 DragonMountComponent。
- `assets/animations/mount_godot45/Climbing.fbx`：上龙动画。

## Inspector 可调参数

- `mount_align_duration = 0.28`
- `mount_attach_ratio = 0.82`
- `mount_position_warp_start = 0.20`
- `mount_position_warp_end = 0.82`
- `mount_rotation_warp_start = 0.15`
- `mount_rotation_warp_end = 0.82`
- `camera_blend_duration = 0.65`
- `dismount_duration = 0.35`
- `DragonMountComponent.rider_bone_name = Pelvis`
- `DragonMountComponent.rider_seat_world_up_offset = 0.15`
- 场景中的 MountStart、DismountPoint 与 RiderCameraRig Transform。

## 验收结果

- E 不瞬移，0.28 秒平滑对齐；重复 E 不会重触发。
- Climbing 以原始 1.0x、3.833333 秒播放。
- 0.82 进度准确挂到 RiderSeat，人物保持可见且随龙移动。
- 镜头执行 0.65 秒 Transform/FOV 混合。
- 骑乘后龙可播放 `WD_IP_Run_Forward` 等真实动作；Player 物理与碰撞关闭。
- 地面低速 E 可下龙，并恢复 Player physics、碰撞、输入与人物相机。
- 人物第一人称、Jump、Fall 和龙原控制回归全部通过。
- 未检测到 Foot/Hand Position 或 Scale 异常；Hips Rest Rotation 差已由 Retarget 修正。Mount 的 Hips XYZ 已完全原地化，避免与 Motion Warp 重复抬高；RiderSeat 只继承龙的世界位置与水平 Yaw，不继承 Pelvis Pitch/Roll。最终高度可通过上述 Inspector 参数按美术观感微调。
