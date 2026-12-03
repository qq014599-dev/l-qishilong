# Irval Dragon Playground

Godot 4.5.1 的第三人称骑龙原型。用 Godot 打开 `project.godot`，按 F5 运行。[主场景](game/world/main.tscn)包含中央山地、外围草原和可破坏城堡。

中央山地的出生岭有一条石径。沿主路可进入山脊哨塔，从分岔路左转可到俯瞰草原城堡的观景台。

主场景使用[烬冠龙](game/actors/dragon/embercrown_dragon.tscn)。可在编辑器打开[原版 Irval 场景](game/actors/dragon/dragon.tscn)，按 F6 单独查看。烬冠龙模型可通过 `python tools/assets/dragon/build_embercrown.py` 重新生成。

第三条龙[玄鳞龙](game/actors/dragon/flintscale_dragon.tscn)沿用烬冠龙的骨架和几何形态，独立的 GLB 内嵌鳞皮、翼膜和角质的 PBR 贴图。打开[玄鳞龙试玩场景](game/world/flintscale_world.tscn)按 **F6**，可以骑乘，也可以按 **F7** 进入玄鳞龙的龙穴。它有独立的体型存档。安装 Pillow 后可运行 `python tools/assets/dragon/build_embercrown.py --flintscale` 重建第三条龙。

接手开发可先读[项目交接文档](docs/HANDOFF_CN.md)，里面有功能入口、常用回归和当前待验证项。

## 项目结构

| 目录 | 内容 |
| --- | --- |
| `game/actors/dragon/` | 龙的场景、移动、骑乘挂点、颈部姿态、飞行和相机 |
| `game/actors/rider/` | 骑士场景、第三人称控制和上下龙流程 |
| `game/combat/fire/` | 喷火时序、两种火焰效果、命中与性能逻辑 |
| `game/combat/soldiers/` | 士兵生成、方阵、避让、碰撞和两军交战 |
| `game/world/` | 主场景、合并地图、传送、城堡、森林、天气和战场氛围 |
| `game/ui/debug/` | Debug 面板、分类导航、搜索和编辑输入 |
| `assets/`、`blender/` | 游戏资源和 Blender 源文件 |
| `addons/`、`demo/` | Terrain3D 插件、地形资源和示例场景 |
| `tests/`、`tools/` | 回归脚本、预览、性能分析和离线资源转换 |
| `docs/history/`、`artifacts/` | 历史文档、预览截图、日志、备份和旧地图源件 |

`game/world/main.tscn` 负责组装场景。单独编辑龙和骑士时，打开各自的 `dragon.tscn`、`player.tscn`。`MergedWorld` 负责在同一张地图内传送，城堡、士兵和氛围控制继续使用当前场景实例。`demo/Demo.tscn` 与 `demo/Scene2.tscn` 都指向主场景，以便旧场景路径仍可打开。

新增代码与着色器放到对应的玩法目录。保持测试、离线工具和输出目录在游戏依赖之外。运行时仍使用 `demo/data/` 的 Terrain3D 地形和 `demo/components/` 的环境、HUD。

发布时使用「导出项目中的所有资源」，使 Terrain3D 地形区块和通过脚本路径加载的资源一起打包。

## 龙穴工坊

主场景按 **F7** 进入烬冠龙的洞穴。用左侧滑杆或拖动模型上的手柄调整吻部长度、头部宽度、脖子长度、翅膀大小和尾巴长度。

「拍照姿势」可以在洞内定格龙的动作。选好后点「无界面取景」，拖动旋转镜头、滚轮缩放，按 **Esc** 返回编辑。姿势只用于洞内取景，不写入体型存档。

「头部近景」会隐藏界面。移动鼠标时红橙色泛光显示在龙头表面，可拖动下吻、鼻梁、下颌或额颅改变局部尺寸。按住 **Shift** 上下拖动可改变深度方向的尺寸。点选一只角后沿着红色引导线从角根向外描画，画面会实时显示平滑笔迹，松手后调整龙角弧度。右键退出描画。按 **Esc** 或 **Tab** 返回全身，按 **Enter** 保存并观察。

「锁定并观察」会保存体型并切到骑士视角，用 **WASD** 和鼠标走到龙身边观察。观察时按 **F7** 重新编辑，按 **Esc** 回到原来的地图位置。编辑时按 **Esc** 会丢弃本次修改。要恢复默认体型，点击「恢复原始体型」后再锁定。

## Debug

| 快捷键 | 面板 |
| --- | --- |
| `P` | 角色与骑乘 |
| `Ctrl+0` / `Ctrl+F10` | 场景与城堡 |
| `Ctrl+F1` | 喷火效果 |
| `Ctrl+F2` | 士兵与战斗 |
| `Ctrl+F3` | 战场氛围 |
| `Ctrl+F4` | 树林与光效 |
| `Ctrl+F5` | 飞行与滞空 |
| `Ctrl+F6` | 天空与天气 |

面板打开时按 `Tab` 切换鼠标编辑与游戏控制。游戏默认晴朗，天气页可切换大雾、雨天和雷雨。切回晴朗时恢复 F3 / F4 的雾与光照设置。

## 回归验证

在项目根目录运行下列命令，将 `$Godot` 指向本机 Godot 控制台程序。首次在新目录打开项目时，先让编辑器完成资源导入。

```powershell
& $Godot --headless --path . --quit-after 120
& $Godot --headless --path . --script res://tests/world/verify_merged_world.gd
& $Godot --headless --path . --script res://tests/soldiers/verify_soldier_melee.gd
& $Godot --headless --path . --script res://tests/world/verify_castle.gd
& $Godot --path . --resolution 1280x720 --script res://tests/ui/verify_debug_navigation.gd
& $Godot --path . --resolution 1280x720 --script res://tests/ui/verify_dragon_workshop.gd
& $Godot --path . --resolution 1280x720 --script res://tests/fire/verify_reference_fire_flight.gd
```

`tests/legacy/` 保留早期岩浆的专项验证。预览截图输出到 `artifacts/screenshots/`。本次移动清单、改写前文本和验证日志位于 `artifacts/migration/`。
