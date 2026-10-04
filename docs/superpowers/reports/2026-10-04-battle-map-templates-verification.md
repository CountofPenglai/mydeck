# 章节战斗模板与有限移动搜索验收

日期：2026-10-04。环境：macOS / Apple M5；Godot 4.7.2 stable（Steam ed1daf0bf）；真实截图使用 Metal Forward+。

分支：`codex/battle-map-templates`；审查基线：`39086618ba17b9187cf2e74d0997118bbd080cbd`。主要功能提交：`d4ba547`、`3d190ec`、`5c5bce6`、`daf256f`、`9b75cd0`、`6d1c8aa`、`b9c8959`、`b97c089`。初次验收提交 `280a227`；四项审查修复提交 `fd37992`。

## 交付内容

- 礁岸窄道（12×9，80 格地面）与圣垒门道（12×10，98 格地面），永久完整遮挡、缺口、章节固定地形、明确部署／出生／守位。
- 受保护通道之外随机布置可摧毁物；两图各 64 个种子的连通性、重复性与整组出生通过。
- 行走、飞行、传送、推拉与落点规则统一。连续飞行段只在合法地面提交占格；史莱姆副身体保持独立。
- 新普通战斗保存初始布局快照；恢复使用物化内容；旧版及首领沿用原生成规则。无效快照拒绝，存盘失败恢复事务和保底标记。
- 开场移动共享一次有限搜索，最多 24 次候选尝试、12 次精确合法性校验、64 个路径展开。无优解时前压／据守只读取已有路线，不追加搜索。
- 流寇弩手受阻前压；要塞弩手据守强化。强化仍来自实际可用行动，公开 NORMAL 类别及 CORE 牌承诺保持。

## 自动验证

最终全量结果：`HEADLESS_SUITE: 109 passed, 0 failed; logs: ../mydeck-artifacts/logs/battle-map-templates-review-green`。

```sh
GODOT='/Users/zhengce/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot'
sh tools/diagnostics/run_headless_checks.sh "$GODOT" ../mydeck-artifacts/logs/battle-map-templates-review-green
"$GODOT" --headless --path . tools/diagnostics/enemy_position_search_benchmark.tscn -- --main-menu-diagnostics
"$GODOT" --path . tools/diagnostics/battle_template_visual_check.tscn -- --main-menu-diagnostics
```

新增诊断：`battle_map_layout_check`、`battle_path_search_check`、`battle_template_movement_check`、`battle_template_generation_check`、`battle_template_save_check`、`battle_template_view_check`、`enemy_position_search_check`、`enemy_ranged_tendency_check`、`battle_template_integration_check` 均已单独通过。集成诊断使用真实会话／控制器，在受控站位下验证恢复、部署、绕墙、射击、摧毁、飞行、结束及奖励；三名混合倾向敌人逐次读取占格，未发生重叠。

首轮全量为 107 通过、2 失败。两个失败均来自本分支之前已存在的冒险 UI：卡牌身份测试仍读取废弃奖励弹窗；卡组 Esc 关闭事件被 GUI 消费。前者改为检查真实奖励卡牌详情，后者将受条件保护的关闭处理移到 `_input`。两项及相邻奖励检查已重新通过。Godot 退出时已有的 ObjectDB／资源／RID 清理告警按项目现行诊断规则排除，未将脚本异常或断言失败排除。

## 有限搜索冒烟验证

按用户最新要求，默认性能检查缩减为 **总计 10 次决策**：[原始样本](battle-map-templates/benchmark.csv)。两模板各 5 次，使用种子 0–4，覆盖 1／3／6 名远程敌人的场景，每场只抽取一名敌人；固定五张攻击牌、三个目标和双攻击槽。

`ENEMY_POSITION_SEARCH_BENCHMARK: samples=10 failures=0`。10 次均满足候选／精确校验／路径展开硬预算、AP、路径合法性及 RNG 不变约束。完整搜索参考只存在于诊断脚本，用于观察差异；运行时不会调用它兜底。保留原始计时和评分，不报告小样本 P95、总体可射击率或加速结论；优化阶段再安排更大规模对照。

此前大样本检查已经跑完，后续常规检查不再自动执行该规模。全量 109 项通过后，只修改了此诊断的抽样数量及文档，并单独重跑 10 次检查通过；生产代码没有再变化。

## 图形与真实操作

两模板 × 1280×720／1920×1080／2560×1080 × 部署／墙体悬停／飞行预览／展开详情，共 **24 张真实渲染图**，已逐张查看。`battle_template_visual_check` 在 headless 模式明确拒绝生成视觉通过结果。截图夹具额外断言飞行预览路径非空。

- [礁岸墙体检查](battle-map-templates/reef_pass-1280x720-wall.png)
- [礁岸飞行预览](battle-map-templates/reef_pass-1280x720-flight.png)
- [圣垒窄屏详情](battle-map-templates/bastion_gate-1280x720-detail.png)
- [圣垒宽屏部署](battle-map-templates/bastion_gate-2560x1080-deploy.png)

另用原生 Godot 窗口和真实鼠标／键盘操作，两图均点击部署三名角色；墙后点击攻击被拒绝，点击 (6,4) 绕行后可射击；点击缺口保持原位，飞行抵达缺口另一侧；点击炸药桶实际摧毁；小预算下流寇前压、要塞弩手保留 (7,4) 守位。展开详情后重新映射到地图的点击成功移动至 (3,4)。夹具键只安排可重复的站位，鼠标行动仍经过正式界面与控制器。

可重复启动：`battle_template_visual_check.tscn -- --main-menu-diagnostics --template-playtest`。键 1 换图，2 墙后攻击站位，3 移动模式，4 飞行站位，5 对象攻击站位，6 展示两种退路，7 展开详情，8 截图，9 切换普通远程武器并进入攻击模式。切换夹具后应等一帧再操作。

- [礁岸跨缺口射击：目标 14→9](battle-map-templates/manual-reef_pass-21.png)
- [礁岸飞行抵达](battle-map-templates/manual-reef_pass-4.png)
- [两种退路与详情](battle-map-templates/manual-reef_pass-6.png)
- [圣垒跨缺口射击：目标 8→3](battle-map-templates/manual-bastion_gate-26.png)
- [圣垒飞越缺口及单位：抵达 (11,7)](battle-map-templates/manual-bastion_gate-28.png)
- [详情展开后点击移动成功](battle-map-templates/manual-bastion_gate-32.png)

## 边界与决定

- 有限搜索允许错过绕行解或暂时停滞；这是既定设计取舍，不用 10 次冒烟抽样推断整体质量。没有追加精搜，也没有全图无解声明。
- 只保存本场初始布局，未增加回合中存档。地表深渊／岩浆裂隙仍是原有可行走效果，区别于不能停留的布局缺口。
- 受沙箱限制，未使用无法写入的托管 worktree；已归档该空 worktree，在原工作区的独立功能分支实现。代价是文件系统隔离较弱。
- 两项既有 UI 验收问题按上述方式修复；Esc 的优先级只对允许返回地图的弹窗生效。
- 简单退路按原地已验证行动保留 AP，并计入前序槽分配；未查清的槽保守预留。该选择可能减少证据不完整时的移动距离。
- 审查提及的单位／对象共用数字目标 ID 命名空间属于既有问题，本次不扩大到目标模型重构；已有碰撞风险保留，新增指定目标回归使用独立对象 ID。
- 既有退出资源清理告警按项目规则处理，根因留待独立排查。
- 本报告记录功能分支合并前的验收；后续决策专项审查、临时产物整理及验证见[决策流程审查报告](2026-10-04-enemy-decision-flow-review.md)。

## 独立审查与修复

一次独立全分支审查覆盖 `3908661..280a227`，确认四项 Important 问题，无 Critical 或 Minor。四项均已加入行为回归，先观察失败，再在同一轮修复；修复后相邻九项诊断及最终全量验证通过。没有追加第二轮审查。

| 问题 | 最终处理 | 行为回归 |
| --- | --- | --- |
| 出生数量损坏被视为当前存档，场景重建才拒绝，跳过有效备份 | Schema 比对出生表与敌人名单；恢复后的 v2 战斗需能完整重建，再接受主档，否则走原备份流程 | 主档缺少出生点、部署容量不足两种情况下，实际 load_run 都恢复备份且能重建 |
| 前压／据守耗尽已公开防御行动的 AP | 第一阶段记录行动费用及前序槽分配，简单退路按剩余移动预算过滤已有落点 | 两种标签、单防御槽／次槽防御、零／一个额外 AP 都保留可执行防御 |
| 最近三个目标挤掉公开目标，前压反而远离承诺目标 | 显式及已解析继承目标优先占参考名额，候选和前压距离共用允许目标集 | 右侧三名近处诱饵不能夺走左侧公开或继承目标的移动方向 |
| 原地耗尽校验预算后仍展开路径 | 原地未完整或预算耗尽时跳过候选，后续每个终止点直接转已有证据退路 | 五张牌与三个目标先耗尽 12 次精确校验，choose 不再生成候选或展开路径 |

审查中未判定为本次缺陷的三项已明确处理：有限搜索质量差／局部停滞是允许的设计取舍；既有目标 ID 命名空间问题延期；既有退出清理告警保留现行排除规则。两项既有 UI 修复与 worktree 的决定也在上文保留。
