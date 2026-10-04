# 敌人决策流程审查

日期：2026-10-04。审查起点：`codex/battle-map-templates` 的 `8c7a605`；主分支基线：`master` 的 `3908661`。本轮聚焦意图制定、开场移动、行动选择和执行之间的条件遗漏及重复判断。

三处可复现的条件问题已修复。遵照本轮要求，保持现有统一决策规程，剩余重复判断和权重边界记录在下文，不扩大到方案缓存、目标模型或决策架构重构。无 Critical 发现。

## 已修复问题

| 问题与触发条件 | 修复及验证 |
| --- | --- |
| 开场移动只评估主意图，遗漏备用意图。主攻击不可用、备用防御可用且仅剩 1 AP 时，前压可能耗尽防御费用。 | 备用意图使用相同的 `EnemyGenericIntentRules.actions` 入口评分；主槽未用的预算退回后，按虚拟实际支出评估备用槽。回归覆盖前压、据守、仅备用攻击及真实防御行动执行。 |
| 候选位置只按武器射程生成。武器射程为 4、公开攻击牌射程为 1 时，近处明明存在可行动的位置，搜索却可能向外退。 | 候选环读取公开意图对应手牌的有效射程，最多保留 3 个半径；仍共用 24 次候选尝试、12 次精确合法性校验、64 个路径展开预算。射程只提供几何提示，合法性继续复用现有行动判断。NORMAL 和 CORE 均有隔离目标的回归。 |
| 怪物卡牌校验忽略假想出发位置。移动后的触手攻击、潜水水面选点仍按当前占格判断。 | `MonsterCardEffect` 校验及水面枚举读取 `targeting_origin`，单位距离使用已有 `BattleTargetProjection`。回归比较假想位置与实际移动后的结果，并验证评估不改变真实占格。 |

开场评分中已删除一次多余的 CORE 卡牌 ID 过滤，统一使用 `EnemyGenericIntentRules.actions` 的结果。三处行为修复均先用诊断观察到失败，再确认修复后通过。

## 未解决问题

| 位置 | 现象及影响 | 本轮处理 |
| --- | --- | --- |
| `enemy_intent_scheme_planner.gd` 的 `_prove_steps`，约 194 行 | `actions` 已按 CORE 卡牌 ID 过滤，方案证明再次过滤同一 ID。属于同一次评估的重复判断。 | 保留并记录；后续统一清理时可收敛到公共入口。 |
| `enemy_intent_planner.gd` 的 `_position_targets_valid`，约 182 行；`enemy_generic_intent_rules.gd` 的 `actions`，约 91 行 | UNIT／AREA 路径先匹配公开目标，外层又匹配一次。但 NONE／ALL／SELF 分支未经过同一个内层入口。 | 不直接删外层条件，避免遗漏这些分支的公开目标限制。已补 NONE／ALL／SELF 行为回归。后续应先统一入口再去重。 |
| `enemy_intent_scheme_planner.gd` 的 `build`，约 52、87 行 | 自由模式首槽在资源尚未变化时重复执行可用行动证明；冻结空间摘要后主要变化是权重。 | 暂不新增缓存流程。未来若复用证明，需同时处理权重重算及新激活候选，不能直接复用旧候选列表。 |
| 同文件约 69、87 行 | 自定义 DEFEND 修正为 `-5` 时，初始基础权重 5 被抵消为 0；据守摘要随后可将它提升为正值，但自由模式已因初始候选为空被排除，主槽仍可能 WAIT。备用槽可能仍选到防御。 | 已用自定义配置复现，未确认常规敌人配置必然触发。按用户要求延期；不为此重构方案制定。 |

后两项的实验诊断保存在 `../mydeck-artifacts/drafts/decision-review/deferred_first_slot_check.gd`，失败证据为 `../mydeck-artifacts/logs/decision-review-proof-red.log`。该文件不是正式检查套件的一部分，未将这两项报告为通过。

此前报告中的单位／对象数字目标 ID 命名空间碰撞风险及 Godot 退出资源清理告警仍未处理，详见[模板验收报告](2026-10-04-battle-map-templates-verification.md)。

## 保留的决策规程

开场移动先做有限搜索，未找到优解时使用已有证据采取前压或据守策略，不追加全图搜索。范围、预算和目标承诺仍由现有公共行动规则约束，未引入第二套行动合法性判断。

计划生成、行动提交、队列执行之间的目标、费用及状态重验必须保留；地图、手牌、占格或资源在这些阶段之间可能改变。移动扣费通知和逐步地形检查也保留，不将执行时重验视作可删除的冗余。

有限搜索遗漏绕行解或暂时停滞属于既定取舍。本轮不评价整体敌人平衡，也不据 10 个样本推断性能收益；美术、存档恢复等沿用既有验收，不作为本轮重点审查结论。

## 临时产物整理

统一目录为项目外一层的 `../mydeck-artifacts/`，按 `logs/`、`screenshots/`、`drafts/`、`workspaces/` 分类。迁移清单含 114 项，原 `temp` 产物中 617 个文件经 SHA-256 核对；此前位于 `/private/tmp` 的审查副本也已迁入统一目录。

清单保存在 `../mydeck-artifacts/drafts/temp-migration-2026-10-04.json`。仓库中的 `temp/` 只保留迁移说明和 `.gdignore`。无头检查、截图诊断和基准输出已改用统一路径，后续约定写入根目录 `AGENTS.md`。已入库的正式报告附件继续随报告维护。

## 验证

针对性检查已通过：`enemy_position_search_check`、`enemy_ranged_tendency_check`、`enemy_generic_intents_check`、`enemy_intent_schemes_check`、`enemy_intent_v2_check`、`enemy_intent_performance_check`、`chapter_one_enemy_check`、`chapter_two_enemy_check`。

有限搜索冒烟结果：`ENEMY_POSITION_SEARCH_BENCHMARK: samples=10 failures=0`。Godot 编辑器导入未报告脚本或解析错误；真实渲染的 `card_identity_ui_check` 已验证截图写入新目录。

全量检查：**109 项通过，0 项失败**。汇总日志为 `../mydeck-artifacts/logs/decision-review-full.log`，逐项日志位于 `../mydeck-artifacts/logs/headless.j1NtgS/`。既有退出资源清理告警继续按项目现行规则过滤，脚本错误和断言失败未被排除。
