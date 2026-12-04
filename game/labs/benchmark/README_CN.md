# BattleBenchmark · 渡口第一局

在原工程中打开 game/labs/benchmark/BattleBenchmark.tscn 按 F6。默认 50 蓝对 50 红，西岸进攻、东岸防守。桥前收为双列，穿过窄桥、展开，旗点接战约 12 个模拟步后从西向东施放一次龙息。最终士气决定占领。默认约 25 秒一局。R 重开、C 轮换三种视角，也可用中文菜单选择人数、镜头和负载。百人使用原 NPCSquad、冻结的刚体池和原 Paladin 的静态实例姿态。256／1024／3072 为按队分批的贴图士兵实例，无骨骼动画、逐兵刚体或个体武器结算。高档使用同一座双列桥分批错峰通行。第一队展开即可接战，后队仍可在桥上，预备队不提前承受地面战损。矩阵用加速模拟生成检查点。

## 一个按钮跑表

点击“跑完整矩阵”，界面暂时锁定输入，完成后显示 CSV 目录。默认在 Godot 的 user://BattleBenchmark 下写入，下一次覆盖该目录内的同名表。Windows 已导入工程后，可双击本目录 run_windows.cmd；godot 需在 PATH，或把 GODOT_EXE 设为 Godot 4.5.1 控制台版 exe 的绝对路径。脚本用 Compatibility、1280×720、关闭 VSync，每次保存到用户目录 BattleBenchmark 下的新目录。检查 run.log 的 OpenGL 设备名以确认实际显卡。也可在工程根目录直接执行：

    godot --rendering-method gl_compatibility --resolution 1280x720 --disable-vsync res://game/labs/benchmark/BattleBenchmark.tscn -- --matrix --out=C:/BattleResults/run01
    godot --headless --fixed-fps 60 res://game/labs/benchmark/BattleBenchmark.tscn -- --matrix --out=/tmp/BattleResults

## 比较方法

种子 41917，模拟恒为 30 Hz。每档先从生成跑到胜负，逐个记录桥上出现的进攻士兵 ID，检查桥面宽度；每队展开时核对每人的实际坐标和东岸槽位。百人档保留原有流程。大档的接战在第一队展开且防线就位后开始，最终占点仍等待已安排的所有队伍完成部署。固定种子决定龙息偏移，在东岸空间范围内选择活着的守军，按实际命中人数压低本轮守方士气，战损仍由双方同步结算。特效为随模拟步变化的火舌及受击火星。龙息由模拟步触发，摄像机和视觉层级仅消费事件。battles.csv 记录检查点、过桥数、展开数、目标 ID、占点及结束状态。

每档每层共享三个 36 步窗口，同档同段从同一个快照开始，每步用相同的模拟数据定位镜头。俯视窗口从第 6 步之后开始；低空窗口从第一人上桥起，镜头随纵队前锋；交战窗口从首次接战起，包含龙息和两次以上的结算。每行舍弃前 4 步，32 步入表。每档三段、每段三层，总计 36 行。全程胜负由完整回放验证；性能窗口仅采样指定片段。

- 层 0 从预录快照提交相同姿态，不执行编队或战斗计算。交互试玩选择此层时保持静态阵形。
- 层 1 从同一快照实时推进编队和战斗，包含龙息的命中判定与压制。层 2 增开方向光阴影和龙息／命中视觉表现。每步比对坐标、两军人数、命中 ID 和占点。切镜头和重开另有原生入口回归。
- matrix.csv 的 shot 0/1/2 为俯视／贴地／桥头，layer 0/1/2 见上。replay_apply、formation、combat、breath、pool_sync、submit、camera、fx、script 均为每个采样步的平均 CPU 微秒。script 为计时块总时间；分项有函数边界开销。instance_writes 为该窗口实例变换写入总数；hit_targets 是截至窗口末的累计命中数。
- loop_p95_us 为一次脚本迭代到下一个 process_frame 的墙钟 P95，包含画面提交、引擎调度以及验证开销。headless 只反映无窗口循环；图形模式下该数仍不是 GPU 时间戳。硬件需在目标机器运行同一命令并记录 GPU、驱动、分辨率与电源模式。

## 增量接入

Codex 以公开提交 0287438447ccee716a65fd1d91e3b4ac40d9f687 加上一轮七文件包为基础，已核对七个原始文件字节。Dot 对应的本地提交由父会话记录为 8d25965e2ef2544e7688ab2102a741be278f6a70。合并前用本包 base-seven.sha256 从工程根目录核对基线（可在包外执行 sha256sum -c 指向该清单）。唯一替换文件是 game/labs/ford/battle.gd：从原 formation_step 抽取原样的守军到位循环 defenders_ready()，供新场景缓存。其余为新增。解包合并入对应工程即可。旧 ford.tscn、主场景和项目配置保持原有入口。

## 跑回归

    godot --headless --fixed-fps 60 --script tests/soldiers/verify_battle_benchmark.gd
    godot --headless --fixed-fps 60 --script tests/soldiers/verify_ford.gd
    godot --headless --fixed-fps 60 --script tests/soldiers/verify_ford_controls.gd
    godot --headless --fixed-fps 60 --script tests/soldiers/verify_npc_squad.gd
    godot --headless --script game/labs/benchmark/verify_submissions.gd

## 优化与复核

改动前旧场景 3072 个静止实例预热 8 次后重复提交 240 帧，均值 665.32 μs。此次实现将静止实例的变换保留在 MultiMesh，守军到位后只更新正在渡桥／展开的队，减员时独立更新可见数量。模拟侧还缓存静止队的空间格，并在活动队更换时重建。动态避让每格最多四个候选。

对照测试只切换同一新场景内的强制全量提交与按活动队提交；3072 人、同一第 155 步快照、同样 240 个采样步，按全量／局部／局部／全量顺序执行，核对模拟坐标和人数。在行军窗口，全量两次平均 646.53／643.43 μs，局部 50.65／50.41 μs；写入从 737280 降到 12000。静止窗口从约 633–634 μs 降到 38–42 μs。这些是脚本提交时间，无法用来推算整体帧率。详见 records。

## 上一版：串行渡桥实测基线

Linux x86_64，Godot 4.5.1.stable.official.f62fdbde1。无窗口与 Xvfb／Mesa 25.0.7 llvmpipe 软件 OpenGL 分别使用同一个场景。两个目录各提供 matrix.csv（每档九行）与 battles.csv（每档一行）。图形运行分辨率 1280×720，使用 Compatibility；截图 qa_0／1／2 分别可见全军、盾兵过桥、火锥和命中标记。Windows 命令文件待实际 Windows 硬件验证。

| 总人数 | 进攻方过桥／展开 | 首次接战步 | 龙息步／命中数 | 总模拟步 | 结束蓝／红 |
|---:|---:|---:|---:|---:|---:|
| 100 | 50／50 | 439 | 450／16 | 757 | 20／28 |
| 256 | 128／128 | 1296 | 1307／16 | 1566 | 48／90 |
| 1024 | 512／512 | 7533 | 7544／16 | 7815 | 204／363 |
| 3072 | 1536／1536 | 41014 | 41025／16 | 41320 | 582／1084 |

四局均由红方占点。龙息为相同大小的有限范围，因此四档命中数相同。3072 人阴影／特效层的 headless 俯视窗口，脚本平均 5.271 ms，其中编队 4.980 ms、实例提交 0.272 ms；此时整个守军仍向东岸防线集结。贴地窗口守军已就位，脚本平均 0.296 ms，桥头事件窗口为 0.079 ms。这些数字对应不同玩法阶段，优化收益只采用上面的同窗口 A/B 对照。

两个后端的 battles.csv 字节一致。3072 人在 llvmpipe 阴影／特效层的整循环 P95 为俯视 158.620 ms、贴地 107.954 ms、桥头 177.029 ms，均超出 16.7 ms。此处包含软件绘制与调度；CPU 脚本计时和实例提交优化不代表硬件达到 60 FPS。原版静态基线复测脚本为 records/measure_legacy_submit.gd。

本轮四个入口回归均退出 0。新场景正常物理回调两次第 757 步结束，切镜头结果相同；旧渡口回放仍为第 745 步、蓝 20 红 29，原生物理回调与控件回归通过；原版 NPC_VERIFY failures=0 pool=500。日志保存在 records/verify_*.log。

## 上一版：分批错峰过桥

仅改变大档（256／1024／3072）；100 人仍用上一版队列、对象池和交锋逻辑。桥宽、两列通道和桥上行进速度固定，队伍按 144 个 30 Hz 步错峰放行。后一队可以继续准备或进桥，先过桥的队伍同时在东岸展开或接战。未到岸的进攻队不会被地面交战减员，桥上不能走出两列通道。全部预定队伍到位后，才结算最终占领。这一版历史记录使用占位胶囊和编队级战损，陆地段并非逐兵物理寻路或冲撞。

本版使用同一台 Dot 云电脑、Godot 4.5.1、30 Hz 模拟，无窗口复跑三段和三层共 36 个采样窗口。首次接战时，三个大档均仅 1 队已抵达。以下是模拟内时间，不是命令运行时间或图形帧率。

| 总人数 | 首次接战步（旧 → 新） | 整局步数（旧 → 新） |
| ---: | ---: | ---: |
| 100 | 439 → 439 | 757 → 757 |
| 256 | 1,296 → 330 | 1,566 → 756 |
| 1,024 | 7,533 → 330 | 7,815 → 1,862 |
| 3,072 | 41,014 → 330 | 41,320 → 5,048 |

运行命令：

    godot --headless --fixed-fps 60 --script tests/soldiers/verify_ford_relay.gd
    godot --headless --fixed-fps 60 res://game/labs/benchmark/BattleBenchmark.tscn -- --matrix --out=/tmp/ford-relay

新矩阵的 battles.csv 增加 companies_at_contact、last_deploy_tick、bridge_combat_steps，分别记录首战已部署队数、最后一队展开时点、桥上仍有后队且战斗已开始的步数。检查每个过桥单位 ID、两列是否串位或重叠、所有队到岸后展开、受击事件、占点、复放一致性。旧版 records/headless 与 records/mesa 是串行渡桥的历史基线，不是本版的图形测量。本版本未测 Windows GPU 帧率；要看画面或测硬件，请在 Windows 打开 Benchmark 或执行 run_windows.cmd。


## 写实美术版

仍在 `game/labs/benchmark/BattleBenchmark.tscn` 按 F6 打开，默认百人。低空镜头最适合观察旧木桥的错缝木板、支撑和木纹，桥头镜头可以观察风中旗帜和龙息。河谷用独立地形网格绘制，草地、车辙和卵石岸分材质混合，岸线有浅水、砾石和芦苇，远处以山坡与山毛榉围合。美术网格不写入道路、寻路或战斗判定，也不引入地形碰撞体。

- 100 人维持原 Paladin 与 NPC 池。256／1024／3072 使用同源约 1050 三角面的模型和原 UV/贴图，继续按队 MultiMesh 批处理，不新增逐兵节点或骨骼动画。龙息仍是脚本事件，不代表增加了可骑乘巨龙。
- 原仓库的 Paladin、山毛榉和 Terrain3D 演示资源按原资产沿用；不从外部加入资产。原资源说明见 `assets/reference_forest/SOURCE.md`、`demo/assets/textures/asset_licenses.txt`。桥、地形、布旗与粒子资源均为本目录中可编辑的程序化网格和材质。
- 修改高档人物模型时，从项目根目录运行 `blender -b -t 2 -P game/labs/benchmark/art/build_soldier_lod.py`。原材质仍由 Godot 绑定；不要把原军队贴图再次写进 GLB。
- 写实版增加了几何、贴图、透明火焰和阴影成本。以前的数据只代表占位美术版，同一机器需重新跑三档画面、三层负载。不要把无窗口数据当作帧率。

    godot --headless --script tests/soldiers/verify_ford_art.gd
