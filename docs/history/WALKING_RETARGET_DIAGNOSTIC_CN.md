# Walking 动画脚踝诊断

## 结论

当前 `Walking.fbx` 的脚踝异常不是 Mesh 权重，也不是 Source/Target Rest Pose 或 Bone Axis 不一致。

根因在运行时地面姿势混合，而不是 Walking 骨架轴：通用 Foot IK 会改写地面腿链；AnimationTree 原先按 Idle 帧推进，并以较短 CrossFade 在首帧姿势差异较大的 Idle/Walk 之间切换，导致脚踝在单个物理帧内发生额外旋转。

## Walking 腿部轨道

- Hips：`POSITION_3D`、`ROTATION_3D`
- Left/Right UpperLeg：仅 `ROTATION_3D`
- Left/Right LowerLeg：仅 `ROTATION_3D`
- Left/Right Foot：仅 `ROTATION_3D`
- Left/Right ToeBase：仅 `ROTATION_3D`
- 腿、脚和脚趾没有 `POSITION_3D`
- 上述骨骼没有 `SCALE_3D`

## Rest Rotation 差异

源骨架与 juese 目标骨架的 Rest Rotation 差异：

- LeftFoot：约 `0°`
- RightFoot：约 `0°`
- LeftLowerLeg：约 `0°`
- RightLowerLeg：约 `0°`

因此不需要对当前 Walking 使用 BoneMap/`SkeletonProfileHumanoid` 修正，也不能强制把 Foot Rotation 设为零。

## 逐帧测试

- Walking.fbx 原始完整腿链在 60 Hz 下：左脚踝最大约 `10.922°/帧`，右脚踝约 `10.122°/帧`
- 修复后的运行时 Walk：左脚踝最大约 `10.922°/帧`，右脚踝约 `10.036°/帧`
- Walk 状态 Foot IK 权重：`0`

## 修复

- 普通 Idle/Walk/Run 全部关闭通用 Foot IK，保留各 FBX 自带的 Foot/Toe Rotation。
- Foot IK 仅在 Jump1 下蹲预备段启用。
- Jump/Fall 继续关闭 Foot IK。
- AnimationTree 改为 Physics 回调，与 CharacterBody3D 使用同一固定时间步。
- Idle↔Walk CrossFade 调整为 `0.45 秒`，消除首帧姿势差异造成的脚踝突变。
- 外部人形动画统一删除非 True Root/Hips/Pelvis 的 Position Track。
- 外部人形动画统一删除 Scale Track。
