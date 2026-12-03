# Irval Dragon Playground 项目交接

接手对象：GPT‑6.2 或下一位开发者。现状核对日期：2026-11-18。工作区：`I:\l骑士龙`。

这是一个 Godot 4.5.1 的第三人称骑龙原型。最近完成的工作是整理工程结构，并移植 Petalwake 的天空，增加可在 Debug 切换的晴朗、大雾、雨天和雷雨。当前没有下一项已授权的开发任务。收到新需求后，从对应系统和回归脚本入手；下面的待验证项是背景信息。

## 打开和试玩

- 用 Godot 4.5.1 Mono 打开 [`project.godot`](../project.godot)，等首次导入完成后按 **F5**。项目使用 **Compatibility / OpenGL**。玩法主体使用 GDScript。
- 当前入口是 [`game/world/main.tscn`](../game/world/main.tscn)。`demo/Demo.tscn` 和 `demo/Scene2.tscn` 只是旧路径兼容入口。世界内容已合并为中央山地、外围草原和三倍大小的城堡；Debug 切地点是在这张地图内传送。
- 走近龙按 **E** 骑乘。骑龙后，**WASD** 移动，**Space** 起飞或上升，空中 **Q** 下降；**V** 在飞行中切换滞空。骑乘时按住 **鼠标右键** 持续喷火，移动鼠标瞄准。
- 地面按住右键时，滚轮向前让颈部前伸下压并平喷；向后先回中位，再继续向后拉远镜头。松开右键回中位。空中喷火会减速，并在同一台飞行相机上平滑后拉；停止喷火后平滑恢复。

| Debug 快捷键 | 页面和用途 |
| --- | --- |
| `P` | 角色与骑乘 |
| `Ctrl+0` / `Ctrl+F10` | 场景与城堡：山地／城堡传送、城堡大小与破坏参数 |
| `Ctrl+F1` | 喷火效果；「过肩相机」「龙头与低头姿态」也可从分类下拉进入 |
| `Ctrl+F2` | 士兵与战斗：开关、10／100／500 人、畏惧和战斗参数 |
| `Ctrl+F3` | 战场氛围：距离雾、贴地雾、战场光效 |
| `Ctrl+F4` | 树林与光效：森林和光效开关、颜色等参数 |
| `Ctrl+F5` | 飞行与滞空：喷火减速、镜头过渡和滞空参数 |
| `Ctrl+F6` | 天气与天空：晴朗、大雾、雨天、雷雨 |

面板靠屏幕右侧。按 **Tab** 在鼠标编辑和游戏控制之间切换，参数在运行时即时生效。要改启动默认值，查各系统的默认字段和场景属性。

## 从哪里改

| 系统 | 首选入口 | 接手时要保留的行为 |
| --- | --- | --- |
| 世界和传送 | [`main.tscn`](../game/world/main.tscn)、[`merged_world.gd`](../game/world/merged_world.gd)、[`merged_grassland.gd`](../game/world/merged_grassland.gd) | `MergedWorld.travel_to()` 在骑乘状态稳定后传送，清零速度并重新部署士兵。Terrain3D 地块在 `demo/data/`，不要当成旧示例清掉。 |
| 骑乘和移动 | [`dragon.tscn`](../game/actors/dragon/dragon.tscn)、[`dragon_controller.gd`](../game/actors/dragon/dragon_controller.gd)、[`player.tscn`](../game/actors/rider/player.tscn)、[`character_dragon_flow.gd`](../game/actors/rider/character_dragon_flow.gd) | 主场景组装角色，角色场景维护自己的节点和形状。调整龙体型时，胶囊和骑乘交互盒各自使用场景局部资源。 |
| 飞行、镜头和骨骼 | [`flight_combat_debug.gd`](../game/actors/dragon/flight_combat_debug.gd)、[`dragon_aim_camera.gd`](../game/actors/dragon/dragon_aim_camera.gd)、[`dragon_breath_aim.gd`](../game/actors/dragon/dragon_breath_aim.gd)、[`low_breath_debug.gd`](../game/actors/dragon/low_breath_debug.gd)、[`dragon_low_breath_pose.gd`](../game/actors/dragon/dragon_low_breath_pose.gd) | 巡航时 A/D 和鼠标作用于同一目标朝向，脖子先转、身体再沿弧线跟随；喷火时瞄准与飞行轨迹分开。地面喷火姿态叠加在行走动画上。改镜头时覆盖长按、松开和前后滚轮。 |
| 喷火 | [`reference_fire_debug.gd`](../game/combat/fire/reference_fire_debug.gd)、[`reference_fire_jet.gd`](../game/combat/fire/reference_fire_jet.gd)、[`force_field_fire_jet.gd`](../game/combat/fire/force_field_fire_jet.gd)、[`reference_fire_performance.gd`](../game/combat/fire/reference_fire_performance.gd)、[`reference_fire_combat.gd`](../game/combat/fire/reference_fire_combat.gd) | Debug 对外提供「视频参考火流」（默认）和 Force Field 体积火流，复用嘴部挂点、瞄准与喷火时序。旧 `dragon_lava.gd` 仍提供共享接口，旧岩浆绘制在现行方案中已停用，不能仅凭文件名删除。涉及视觉方案的后续试验，优先独立接入 Debug，保留当前效果作比较。 |
| 士兵 | [`npc_squad.gd`](../game/combat/soldiers/npc_squad.gd)、[`front_soldier_formation.gd`](../game/combat/soldiers/front_soldier_formation.gd)、[`soldier_fear.gd`](../game/combat/soldiers/soldier_fear.gd)、[`soldier_melee.gd`](../game/combat/soldiers/soldier_melee.gd) | 带贴图骑士替代方块，初始在前方方阵部署。近龙时表现避让；两阵营接敌后交战；龙碰撞及喷火可联动。改避让或战斗后检查大数量档位。 |
| 城堡与防空 | [`destructible_castle.gd`](../game/world/castle/destructible_castle.gd)、[`castle_flak.gd`](../game/world/castle/castle_flak.gd)、[`castle_stone_chips.gd`](../game/world/castle/castle_stone_chips.gd) | 龙撞击或火流命中要能毁坏实际构件，防空塔保留瞄准预兆与对长时间滞空的压力。城堡有空间索引、静止件合批和动态碎片预算；增加破坏密度时保留这些性能边界。 |
| Debug 界面 | [`runtime_tuning_panel.gd`](../game/ui/debug/runtime_tuning_panel.gd)、[`debug_navigation.gd`](../game/ui/debug/debug_navigation.gd) | 各系统创建并绑定自己的控件；导航层按分类移动现有控件并管理搜索和焦点。给新分组注册页签时检查延迟创建顺序、快捷键和 Tab 输入。 |

## 最近变更：Petalwake 天空和天气

外部参考是 `G:\gmae_text\花\petalwake-zh-CN.html`。晴天的蓝天渐变、太阳光晕和云层已在 Godot 中实现。参考 HTML 只用于读取原始效果，运行游戏不依赖 G 盘或浏览器。参考中的天空和云层代码大约在第 5158、5404、6778 行附近。

- [`weather_environment.tscn`](../game/world/weather/weather_environment.tscn) 保存晴天环境和主太阳。保持 `Environment/WorldEnvironment` 与 `Environment/DirectionalLight3D` 两条节点路径，现有氛围模块按此取节点。
- [`petalwake_sky.gdshader`](../game/world/weather/shaders/petalwake_sky.gdshader) 负责天空和太阳，并合成 [`petalwake_clouds.png`](../assets/weather/petalwake_clouds.png)（1536×384）。积云和卷云在离线工具 [`bake_petalwake_clouds.gd`](../tools/assets/weather/bake_petalwake_clouds.gd) 中烘焙。运行时不做云层体积光线步进。只有需要更改云层形态时才重烘，烘焙命令需要图形环境并会覆盖当前云贴图。
- [`weather_controller.gd`](../game/world/weather/weather_controller.gd) 的 `Mode`、`PRESETS`、`set_weather()` 是天气入口。晴朗用原始天空；三种非晴天模式复用一个阴天 `Sky`，避免频繁替换资源。雨线用 GPU 粒子，发射器跟随当前摄像机。雷雨增加更密的雨线、分叉闪电、短暂的场景补光和延迟雷声；离开雷雨会停掉闪电和雷声。
- [`battlefield_atmosphere_debug.gd`](../game/world/atmosphere/battlefield_atmosphere_debug.gd) 统一写入共享的 `Environment` 和主太阳光。非晴天预设优先控制距离雾和日光；F3/F4 原值仍保留，贴地雾和局部光效可独立工作；切回晴朗后恢复 F3/F4 的雾和光照。新增天气参数应通过 `set_weather_profile()` 接入，以免多个组件同时覆盖同一属性。
- 当前天气页只有预设切换，不保存选择。每次启动默认晴朗。没有自动天气轮换、地表湿润或天气玩法联动；若用户以后要求再扩展。

## 验证与定位

2026-11-18 已重新跑过主场景无界面启动，以及窗口模式的天气专项测试。主场景完成初始化并输出 `CASTLE built 649 model chunks`；天气测试退出码为 0，输出 `WEATHER failures=0`，覆盖天气快捷键、四种状态、雨量差异、闪电与雷声，以及晴天恢复 F3/F4。运行中仍有 Terrain3D 粒子拖尾不受 Compatibility 支持、物理插值接口弃用两类警告。

在 PowerShell 里从项目根目录运行。首次换机器或更换资源时先导入；渲染、天气、相机等测试用窗口模式，逐个运行。

```powershell
$dragonGodot = 'I:/GODOT/Godot_v4.5.1-stable_mono_win64/Godot_v4.5.1-stable_mono_win64_console.exe'
& $dragonGodot --headless --path . --editor --import
& $dragonGodot --headless --path . --quit-after 120
& $dragonGodot --path . --resolution 1280x720 --script res://tests/world/verify_weather.gd
```

| 改动范围 | 建议回归入口（路径前加 `res://`） |
| --- | --- |
| 天气、雾和光色 | `tests/world/verify_weather.gd`、`verify_battlefield_atmosphere.gd`、`verify_fog_parameters.gd`、`verify_light_colors.gd`、`verify_reference_forest.gd`（均在 `tests/world/`） |
| Debug 与视角 | `tests/ui/verify_debug_navigation.gd`、`tests/actors/verify_air_camera_continuity.gd`、`tests/actors/verify_low_breath_extension.gd` |
| 飞行和喷火 | `tests/actors/verify_air_combat.gd`、`tests/fire/verify_reference_fire_flight.gd`、`tests/fire/verify_force_field_fire.gd`、`tests/fire/verify_reference_performance.gd` |
| 城堡、合并地图、两军交战 | `tests/world/verify_castle.gd`、`tests/world/verify_castle_flak.gd`、`tests/world/verify_merged_world.gd`、`tests/soldiers/verify_soldier_melee.gd` |

天气此前的图形回归通过记录在 [`artifacts/work/weather/`](../artifacts/work/weather/)；专项以 [`weather_verify_weather_final.log`](../artifacts/work/weather/weather_verify_weather_final.log) 为准，文件名没有 `final` 的旧天气日志保留了早期修复过程。四种实机截图：[晴朗](../artifacts/screenshots/weather_clear.png)、[大雾](../artifacts/screenshots/weather_fog.png)、[雨天](../artifacts/screenshots/weather_rain.png)、[雷雨](../artifacts/screenshots/weather_storm.png)。目录迁移历史见 [`artifacts/migration/`](../artifacts/migration/)。

## 已知约束与下一轮验证

1. **发布还未实测。** 当前没有 `export_presets.cfg`。新建导出预设时建议先选「导出项目中的所有资源」；若只导出选定场景及依赖，需显式纳入 `demo/data/` 的地形块和脚本通过 `load()` 加载的运行资源。发布前至少用导出包验证山地、外围草原、龙模型和骑乘。
2. **组合压力场景没有本轮基准。** 本轮天气复测不能证明「雷雨 + 500 士兵 + 长按喷火 + 城堡大片坍塌」能维持目标帧率。做性能改动时用 [`profile_reference_hold.gd`](../tools/profiling/profile_reference_hold.gd) / [`profile_castle.gd`](../tools/profiling/profile_castle.gd) 建立同机对照，特别关注平均和第 95 百分位帧时间，再实际试玩组合场景。不要自行切换渲染器来掩盖瓶颈。
3. **当前目录无 `.git/` 或 `.codegraph/`。** 按用户的 `AGENTS.md`，只有已有 `.codegraph/` 才优先用 CodeGraph，索引由用户决定。未建立版本管理时先核对目标文件，保持变更范围清楚；旧文件和设计说明在 `artifacts/migration/`、`docs/history/`，旧说明里的路径和按键可能已过期。`tests/`、`tools/`、`docs/`、`artifacts/` 保持在游戏依赖之外。
