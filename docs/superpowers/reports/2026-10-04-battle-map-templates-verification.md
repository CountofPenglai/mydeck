# 章节战斗模板与有限移动搜索验收

日期：2026-10-04。环境：macOS / Apple M5；Godot 4.7.2 stable（Steam ed1daf0bf）；真实截图使用 Metal Forward+。

分支：`codex/battle-map-templates`；审查基线：`39086618ba17b9187cf2e74d0997118bbd080cbd`。主要功能提交：`d4ba547`、`3d190ec`、`5c5bce6`、`daf256f`、`9b75cd0`、`6d1c8aa`、`b9c8959`、`b97c089`。验收与后续审查修复记录随本报告提交。

## 交付内容

- 礁岸窄道（12×9，80 格地面）与圣垒门道（12×10，98 格地面），永久完整遮挡、缺口、章节固定地形、明确部署／出生／守位。
- 受保护通道之外随机布置可摧毁物；两图各 64 个种子的连通性、重复性与整组出生通过。
- 行走、飞行、传送、推拉与落点规则统一。连续飞行段只在合法地面提交占格；史莱姆副身体保持独立。
- 新普通战斗保存初始布局快照；恢复使用物化内容；旧版及首领沿用原生成规则。无效快照拒绝，存盘失败恢复事务和保底标记。
- 开场移动共享一次有限搜索，最多 24 次候选尝试、12 次精确合法性校验、64 个路径展开。无优解时前压／据守只读取已有路线，不追加搜索。
- 流寇弩手受阻前压；要塞弩手据守强化。强化仍来自实际可用行动，公开 NORMAL 类别及 CORE 牌承诺保持。

## 自动验证

最终全量结果：`HEADLESS_SUITE: 109 passed, 0 failed; logs: temp/logs/battle-map-templates-final-green`。

```sh
GODOT='/Users/zhengce/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot'
sh tools/diagnostics/run_headless_checks.sh "$GODOT" temp/logs/battle-map-templates-final-green
"$GODOT" --headless --path . tools/diagnostics/enemy_position_search_benchmark.tscn -- --main-menu-diagnostics
"$GODOT" --path . tools/diagnostics/battle_template_visual_check.tscn -- --main-menu-diagnostics
```

新增诊断：`battle_map_layout_check`、`battle_path_search_check`、`battle_template_movement_check`、`battle_template_generation_check`、`battle_template_save_check`、`battle_template_view_check`、`enemy_position_search_check`、`enemy_ranged_tendency_check`、`battle_template_integration_check` 均已单独通过。集成诊断使用真实会话／控制器，在受控站位下验证恢复、部署、绕墙、射击、摧毁、飞行、结束及奖励；三名混合倾向敌人逐次读取占格，未发生重叠。

首轮全量为 107 通过、2 失败。两个失败均来自本分支之前已存在的冒险 UI：卡牌身份测试仍读取废弃奖励弹窗；卡组 Esc 关闭事件被 GUI 消费。前者改为检查真实奖励卡牌详情，后者将受条件保护的关闭处理移到 `_input`。两项及相邻奖励检查已重新通过。Godot 退出时已有的 ObjectDB／资源／RID 清理告警按项目现行诊断规则排除，未将脚本异常或断言失败排除。

## 性能与选点质量

[原始 1,280 条样本](battle-map-templates/benchmark.csv)。每模板种子 0–63，分别 1／3／6 名远程敌人；每组预热一次后计时，固定五张攻击牌、三个目标和双攻击槽。只测开场移动；正常意图制定的搜索没有改成部分搜索。

完整参考保留已有“一次完整费用表＋全部可达候选”的整套评分与资源记账（`03644f5` 的算法形态），使用当前合法性与地形规则；不是对历史二进制或逐候选重复寻路版本的对照。机器时间不影响 AI 分支。

时间为中位 / P95（ms）；可射击率检查实际选中落点及剩余 AP；评分差为完整最优减有限搜索所得。

| 模板 | 敌人数 | 决策样本 | 有限耗时 | 完整耗时 | 可射击率：有限 / 完整 | 评分差：中位 / P95 |
| --- | ---: | ---: | --- | --- | --- | --- |
| reef_pass | 1 | 64 | 12.16 / 14.89 | 39.31 / 46.29 | 43.8% / 43.8% | 11.50 / 17.00 |
| reef_pass | 3 | 192 | 12.26 / 15.47 | 36.81 / 45.09 | 38.5% / 38.5% | 4.00 / 17.00 |
| reef_pass | 6 | 384 | 12.10 / 15.79 | 30.69 / 40.19 | 36.2% / 36.2% | 2.50 / 15.50 |
| bastion_gate | 1 | 64 | 12.45 / 14.87 | 54.37 / 64.76 | 42.2% / 50.0% | 15.50 / 48.80 |
| bastion_gate | 3 | 192 | 11.68 / 15.54 | 53.83 / 64.93 | 46.4% / 52.1% | 2.50 / 38.30 |
| bastion_gate | 6 | 384 | 11.53 / 16.08 | 48.52 / 61.34 | 46.9% / 53.4% | 2.50 / 38.30 |

总体有限耗时 **11.95 / 15.79 ms**；完整耗时 **40.47 / 61.24 ms**。有限 / 完整可射击率 **42.0% / 45.2%**；相对原地提高至少 8 分且能攻击的比例 **42.0% / 45.2%**。本夹具原地均尚未具备优质攻击，所以后两组比例一致。

有限展开中位 / P95：57.00 / 64.00；精确校验：6.00 / 12.00。完整展开：81.00 / 92.00；原始合法性入口调用：912.00 / 1632.00（含便宜距离拒绝和重复组合，和有限版缓存后的精确检查数口径不同）。所有样本均满足硬预算、AP、路径合法性及 RNG 不变约束。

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

- 有限搜索允许错过绕行解；圣垒样本的可射击率低于完整搜索，未隐藏该质量损失。没有追加精搜，也没有全图无解声明。
- 只保存本场初始布局，未增加回合中存档。地表深渊／岩浆裂隙仍是原有可行走效果，区别于不能停留的布局缺口。
- 受沙箱限制，未使用无法写入的托管 worktree；已归档该空 worktree，在原工作区的独立功能分支实现。代价是文件系统隔离较弱。
- 两项既有 UI 验收问题按上述方式修复；Esc 的优先级只对允许返回地图的弹窗生效。
- 尚未合并或推送。独立审查结果在完成后补充。
