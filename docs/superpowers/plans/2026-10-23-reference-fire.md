# Reference Fire Implementation Plan

> **For agentic workers:** Use superpowers:executing-plans inline, then request one fresh review. Track steps below.

**Goal:** 新增可对照切换的火流及士兵燃烧反馈，不改现有喷火。

**Architecture:** Demo 只增加 ReferenceFireDebug 节点。该节点读取旧喷吐状态，管理独立粒子系统、战斗扩展，并向现有 debug 的容器插入新增控件。战斗扩展利用已有冻结/击飞机制和临时材质副本，不改 npc_squad.gd。

**Tech Stack:** Godot 4.5.1 GDScript, Compatibility shaders, MultiMesh, existing rigid bodies.

**Spec:** docs/superpowers/specs/2026-10-23-reference-fire-design.md

## Global Constraints
- 只能新增，原喷火脚本/着色器/设置/默认表现不改。
- 默认显示原喷火，新增战斗反馈默认关。
- 参数加入 Ctrl+F1 / Ctrl+F2。
- 无 Git 仓库，不创建仓库或假造提交；仅备份 Demo 接入文件并保存旧文件 SHA256。

## Review Focus
- 原效果显示恢复、默认无新增伤害。
- 墙后目标及高空喷射不误伤地面士兵。
- 长按/松开/改朝向/切模式不产生跳动、无限积累。
- 500 人、全员燃烧时有固定粒子上限。
- 方阵重建、隐藏、切场景不遗留状态和材质。

### Task 1: Independent jet
Files: create scripts/reference_fire_jet.gd, scripts/reference_fire_smoke.gd, shaders/reference_fire.gdshader, shaders/reference_fire_smoke.gdshader. Test scripts/verify_reference_fire.gd.
Interfaces: advance(delta, emitting, mouth, inherited_velocity, settings, exclude); clear(); get_damage_segments(); emit_burning(delta, positions, settings); draw(settings).
- [x] Failing tests: no sources/no particles; emission followed by motion in world space; aiming leaves prior trajectory; stop expires; wall blocks; fixed bounds.
- [x] Implement independent particles with axial convection, expansion, turbulent masks, impact flames, bounded smoke and sparks.
- [x] Run tests and graphical preview; inspect rendered plume.

### Task 2: Combat extension
Files: create scripts/reference_fire_combat.gd; test scripts/verify_reference_fire_combat.gd.
Interfaces: advance(delta, jet, squad, settings); reset(squad); get_burning_count(); get_down_count().
- [x] Failing test: real jet ignites a soldier before a wall, misses lateral/occluded soldiers, knocks and chars the target; hidden and reset cleanly restore.
- [x] Spatially index soldiers, deduplicate exposure, check environmental occlusion; bounded burn source output; use existing rigid bodies for knockdown and temporary cloned material for charring.
- [x] Run combat tests including 500-soldier bounds.

### Task 3: Additive debug integration and verification
Files: create scripts/reference_fire_debug.gd, scripts/preview_reference_fire.gd, REFERENCE_FIRE_GUIDE_CN.md; append one ext_resource/node to demo/Demo.tscn.
- [x] Verify default mode has no changes to legacy visibility/settings and no damage.
- [x] Insert independent controls under original Ctrl+F1 and Ctrl+F2 headings; mode switch, reset and cleanup.
- [x] Verify mode switch roundtrip, original file hashes and relevant regression tests; request review and fix important findings.
- [x] Save rendered screenshots and update this checklist and guide.
