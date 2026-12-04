# 渡口编队 · 原工程接入包

对应 qq014599-dev/l-qishilong 的 main 提交 0287438447ccee716a65fd1d91e3b4ac40d9f687。基线来自公开仓库浅克隆的独立 detached HEAD 检出。Windows I 盘未提交的内容需要在本机单独比对。

## 安装与运行

将 ZIP 中的 game 和 tests 两个目录按相对路径合并到**同提交的本地工作副本**。打开现有 project.godot，等首次资源导入完成。选中 game/labs/ford/ford.tscn，按 F6。F5 仍进入 game/world/main.tscn。移除此原型只需删除本包列出的新增文件。本包复用原工程的士兵模型与贴图，模型文件由原工程提供。

默认西岸蓝方 50 人、东岸红方 50 人。十列横阵在西岸缩为双列纵队，全员过桥后在东岸展开，接战、减员、士气变化和占领旗点按队伍结算。R 重开，C 切换俯视与低空掠过。方向键和滚轮控制俯视镜头。中文面板可分别切换渲染、编队、接战。只开渲染可观察静态队列；在桥头先关闭接战，等两队到位后关闭编队、开启接战可隔离结算。实时数字是脚本 CPU 耗时。

## 原工程核查与接入边界

| 原文件 | 已核对的职责与本次用法 |
| --- | --- |
| game/combat/soldiers/npc_squad.gd | configure() 只接受 10、100、500，复用最多 500 个冻结的 RigidBody3D。_ready() 载入 assets/soldiers/paladin.glb 和 paladin_albedo.jpeg。get_formation_target()、_physics_process() 将目标与推进委托给 formation_behavior；set_soldier_tint() 和 _update_visuals() 将姿态、颜色提交给同一 MultiMesh。 |
| game/combat/soldiers/front_soldier_formation.gd、soldier_fear.gd | begin_deployment()、get_target() 和 advance() 提供原有面向龙的部署与恐惧移动策略。默认矩形模式在 NPCSquad 中用 _build_neighbour_grid() 和 _separation()。 |
| game/combat/soldiers/soldier_melee.gd | advance()、_refresh_targets() 和 _fall() 负责原版逐兵交战、目标与倒地。渡口沿用 TEAM_COLORS，独立测试的战损由队伍级模型单独结算。 |
| game/combat/soldiers/soldier_fear_debug.gd、game/ui/debug/runtime_tuning_panel.gd | set_mode() 选择原编队策略，原面板通过 configure() 选择人数。渡口使用自己的测试面板。 |
| tests/soldiers/verify_npc_squad.gd、verify_soldier_melee.gd | 原版主场景 10／100／500 人对象池与碰撞回归，以及 500 人近战 CPU 采样。另有 tests/fire/verify_reference_performance.gd 与 tests/world/verify_castle_performance.gd，分别覆盖喷火与城堡。 |

百人档使用**原 NPCSquad 实例**和它的真实 100 个冻结刚体。本包的 pool_strategy.gd 实现 get_target()、get_team_color() 和 advance()；用最小 Dragon／Player 节点满足原池的初始化接口，并提供测试桥面的高度。strategy 把原物理步累计成 30 Hz 模拟步，把二维槽位映射到真实刚体和原渲染器。减员时在池内关闭该兵碰撞并将其移至地表以下，重开经 configure() 恢复。整个场景使用程序生成的两岸与木桥。

battle.gd 中的 AStar2D 只计算队伍共享路线。空间哈希按九格、每格四个候选限制避让。256／1024／3072 人档延用上一版按队分批的占位 MultiMesh，使大档可测槽位和提交开销。高档位的时间不能与原版 500 个带碰撞士兵直接比较。

## 复现

从已解包的原工程根目录执行，godot 指向 4.5.1-stable。首次使用可运行 godot --headless --import 建立导入缓存。

    godot --headless --rendering-method gl_compatibility --fixed-fps 60 --script tests/soldiers/verify_npc_squad.gd
    godot --headless --rendering-method gl_compatibility --fixed-fps 60 --script tests/soldiers/verify_ford.gd
    godot --headless --rendering-method gl_compatibility --fixed-fps 60 --script tests/soldiers/verify_ford_controls.gd

第一项可在解包前执行作基线。第二项比对两次回放，逐兵从原对象池检查桥面位置、编队与减员顺序，并用引擎实际物理回调跑完一局。第三项触发面板控件，检查四档人数、实例开关和独立结算。

## 本次实测

当前 Codex 云环境为 Linux x86_64，使用 Godot 4.5.1.stable.official.f62fdbde1，项目渲染配置为 Compatibility。检出含该提交全部 1006 个受控路径，未发现 Git LFS 指针。Terrain3D Linux 库、Paladin 模型与贴图均已取得。首次导入 assets/animations/mount_godot45/Climbing.fbx 时，仓库同目录缺少 Armor、Cloth、Gambeson、Scalemail、Sword、Tabard 各自的 BaseColor 和 Normal，共 12 张 PNG；没有从其他目录补图。编辑器个人配置目录初次不可写，引擎继续完成了资源导入。实际回归使用已导入缓存。

- 原版 verify_npc_squad 在添加本包**之前和之后**均得到 NPC_VERIFY failures=0 pool=500。原测试从主场景生成 10／100／500 人，检验阵型、碰撞及复用；内置测试会切换隔离地面。其单次 NPC_500 tick_ms 输出分别为 6.59 和 6.14，仅是最后一次队伍脚本物理步的 CPU 样本。
- 渡口入口可直接启动。verify_ford 的两次回放均在第 745 步结束。50 名蓝方士兵全部经桥面抵达东岸，实际刚体位置与槽位一致；展开后首次减员。每 23 步切换镜头与始终俯视的逐步状态一致。第三局由引擎实际驱动 NPCSquad，100 个池内刚体，结果同为蓝余 20、红余 29、红方完成占点。
- verify_ford_controls 检查了 100、256、1024、3072 四档的实例数量与开关；后三档覆盖初始化和控件冒烟。全部验证均为 headless。图形画面、硬件 GPU 帧率、大档全程回放，以及雷雨＋持续喷火＋大范围坍塌＋500 士兵的组合性能待目标机器实测。
- 本次运行了 tests/soldiers 中全部五个原版回归：verify_npc_squad、verify_npc_speed、verify_scene_paladin、verify_soldier_fear、verify_soldier_melee，均退出 0。近战原测试的 500 人段共采样 180 个物理帧，队伍脚本耗时 P95 为 10.402 ms，记录 712 次打击、两方各 80 人减员。该值是当前 Linux 云环境下的一次 CPU 测量。以上脚本可用同一条命令替换脚本名复跑。
