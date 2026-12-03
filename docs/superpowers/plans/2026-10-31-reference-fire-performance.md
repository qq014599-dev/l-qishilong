# 视频参考火流长喷优化

请求：视频参考火流持续喷射掉帧，恢复正常帧率。持久约束：只新增方案/Debug，不直接改原喷火文件。

根因证据：默认独显视频火流仍有800隐藏岩浆样本、隐藏表面与约2.65ms隐藏粒子开销。高流量测试1400/秒、65米射程、20米/秒、35度、5米半径时960火焰样本叠加，12秒后平均16.87ms/P95 23.73ms。隔离隐藏岩浆后验证重复计算显著。原_make_room逐次出生全数组扫描，绘制始终覆盖全部物理样本。

- [x] 新增独立profile_reference_hold.gd，默认/隔离/高负载采样。
- [x] 缺优化适配器时初始RED。
- [x] reference_fire_performance.gd在独显参考模式维护原发射时钟、停止隐藏模拟；退出恢复。原参数和原脚本保留。
- [x] reference_fire_fast_jet.gd保持原物理，绘制预算240、密度补偿、批次容量统计；独立fast材质跳过透明角。
- [x] Ctrl+F1新增开关/预算/统计，HIP独显隐藏该组。默认开启。
- [x] 实际长按/释放、原参数、单发时钟、叠加恢复、禁用恢复，REFERENCE_OPT failures=0。
- [x] 独立审查发现退出未恢复原jet显隐/UI未清理；补充RED 2项并修复，最终0失败。
- [x] 原完整火流仿真验证套用新fast类（临时测试位于.reference_perf_work/verify_fast_sim.gd），REFERENCE_FAST_SIM failures=0。
- [x] 同设置12秒压力复测后段2.65ms/P95 7.48ms，物理960、隐藏blob0，未持续恶化；实际材质噪声和过肩效果检查通过。
- [x] 原士兵战斗 REFERENCE_COMBAT failures=0；飞行联动 FLIGHT_BREATH_VERIFY failures=0，双侧瞄准 path_dot=1.0000，body_errors=0。

最终审查确认退出修复，无剩余重要问题。仍存在原工程Compatibility粒子trails和插值弃用警告，新增代码无脚本/材质错误。

新文件：独立适配器、fast jet、fast shader、专用验证、性能采样与说明；Demo.tscn仅增加节点/资源。原9份龙/喷火/NPC来源哈希与此前保护记录一致（不包含上一任务已修改的RuntimeTuning UI）。
