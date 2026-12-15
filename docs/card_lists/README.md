# 职业牌表索引

> 牌表根据当前仓库的 Godot `CardData` 资源整理；卡面说明优先使用 `card_text`，旧资源缺失时回退 `description`，详细 `resolution_rules` 可在卡牌详情中查看。

- [2026-12-15 下架清单与未实施更新](pending_rulings.md)汇总当前正式内容、已定裁定与待补配置。另见[灰垒大教堂与两阶段首领](chapter_two_enemy_rework.md#gray-cathedral)。
- [卡牌更新日志](CHANGELOG.md)：记录卡牌新增、调整、文本修正和删除。
- [三职业五层天赋](talents.md)（2026-12-15 定稿，待实现）。查阅[成长与选择](talents.md#progress)、[共用天赋](talents.md#shared)、[战士](talents.md#warrior)、[游侠](talents.md#ranger)和[德鲁伊](talents.md#druid)。
- [第二章敌人重做](chapter_two_enemy_rework.md)（2026-12-15，待实现）。灰垒士兵和强怪、[鬼灵骑士](chapter_two_enemy_rework.md#spectral-knight)的[流动遗兵](chapter_two_enemy_rework.md#relics)、[三招](chapter_two_enemy_rework.md#knight-moves)与[强化战法典](chapter_two_enemy_rework.md#codex-relic)，以及[军士长三人组](chapter_two_enemy_rework.md#sergeant)的[军令权重](chapter_two_enemy_rework.md#sergeant-orders)、[最后的军令](chapter_two_enemy_rework.md#sergeant-curse)和[减员策略](chapter_two_enemy_rework.md#sergeant-casualties)。
- [两类敌人冲锋](enemy_intent_moves.md#enemy-charge)（2026-12-13，待实现）。同时记录向两侧击退的[撞开](enemy_intent_moves.md#shoulder-aside)与状态触发的[追加意图](enemy_intent_moves.md#additional-intent)。
- [第二章 · 永恒裂片](enemy_intent_moves.md#eternal-shard)（原名「造物裂片」）。记录形象、职业能力方向和出场地图，具体意图待定。
- [章节战斗机制](enemy_intent_moves.md#chapter-combat-rules)（2026-12-10，待实现）。第一章[【得水】](enemy_intent_moves.md#chapter-one-water)奖励在水格结束回合，第二章[【协攻】](enemy_intent_moves.md#chapter-two-assist)奖励不同敌人在同一轮集火。
- [敌人意图框架与第一章敌人设计](enemy_intent_moves.md)。四名弱怪、[鱼人强怪三选二](enemy_intent_moves.md#fish-strong-trio)、[沉湖猎团](enemy_intent_moves.md#sunken-hunt-intents)、[法拉克斯](enemy_intent_moves.md#phalanx-intents)、首领[大湖主祭三人组](enemy_intent_moves.md#high-priest-trio)及[渊鳞](enemy_intent_moves.md#abyss-scale)的设计均待实现。另见[渊鳞初始战场与冲锋路线](enemy_intent_moves.md#abyss-battlefield)。
- [游侠与敌人的共用潜行](enemy_intent_moves.md#shared-stealth)（2026-12-10）。收录相邻识破、闪避与破隐攻击、隐藏意图的揭示时点，以及渊鳞的[饕餮之业预警与权重](enemy_intent_moves.md#abyss-gluttony)。
- [德鲁伊法力区与武器重做（2026-12-07）](druid_mana_and_weapon_rework.md)。收录法力与换形时点、元素打击调整，以及三种品质共九组职业武器的设计进度。
- [法力共鸣与随风入野／万物为途（2026-11-26）](druid_rework_mechanics.md#druid-2026-11-26)：新版卡面、六方向直线范围及永久地形遮挡。设计定稿，待实现。
- [德鲁伊机制与三张初始牌（2026-11-19）](druid_rework_mechanics.md#druid-2026-11-19)：普通移动首格免费、可选法力共鸣、晨光与月影双向检索，初始卡组改为 3／3／2。设计定稿，待实现。
- [游侠卡牌、武器与战斗机制重做（2026-11-18）](ranger_combat_rework.md)：11 张牌、5 组武器、初始武器适配，以及击杀元素掉落、连击、陷阱、碰撞、眩晕和伤害倍率。设计定稿，待实现。
- [战士架势、终势与卡牌／武器重做](warrior_stance_rework.md)：2026-11-14确认架势替代势资源、终势完整结算后结束架势、4张卡牌及7套武器重做；机芯最终为6伤害斧＋1减伤盾。已补齐触发树、优先级、延后死亡、独立抽牌阶段及7组裁定，鱼人冠军一并迁移；已实施、完成多智能体审查，33项相关诊断通过。
- [战士重做实施计划](../superpowers/plans/2026-11-14-warrior-stance-rework.md)：先改造结算与死亡边界，再接入架势、4张牌、7套武器和鱼人冠军；分批运行相关诊断，完整测试须另行确认。
- [统一祭坛、递增净化代价与德鲁伊替代净化](altars_and_druid_purification.md)（待实现）。打出诅咒后危险度 +1，牌永久入区，诅咒进度 +1。净化牌库中的诅咒得 1 点祝福。摧毁祭坛给予指定队员 2 张随机诅咒。
- [共享背包、消耗品栏位与战士营地回收](shared_inventory_and_warrior_salvage.md)。共享背包和每人两个消耗品栏位已实施，战士废料回收、物资与打磨待实现。 打磨直接使该武器主手的基础伤害 +1。
- [通用消耗品、掉落与游侠营地调制](consumables_and_ranger_brewing.md)。六种基础物品、伪随机掉落与调制已实施。[秘传配方与不竭药瓶](talents.md#brewing)已定稿，待实现。
- [零散设计想法（2026-11-04）](../design_notes/2026-11-04-gameplay-ideas.md)：异域特调与消耗品、连击里程碑、武器简化、德鲁伊前期收益、移动公式、算法优化、职业运营特色，以及诅咒／祭坛／天赋树联动；消耗品、游侠营地调制、战士背包／回收、战士架势与武器及祭坛／德鲁伊替代净化已整合，其余待讨论。
- [第一章敌人重做实施计划](../superpowers/plans/2026-10-29-chapter-one-enemy-rework.md)：2026-10-29 编排11项任务，包含正式接入战斗随机、死亡入口坚韧、共享移动／攻击、七个敌人和精英实际进入不连刷；2026-10-31已实施并完成相关诊断和多智能体审查，未提交／推送。
- [第一章敌人重做：普通敌人、决策树与共享机制](chapter_one_enemy_rework.md)：2026-10-29 汇总两组普通敌人的固定8张牌组、专有牌、意图方案与测试权重；统一纯打击、冲锋裁定、坚韧及死亡水域、鱼叉敏捷武器与水上回合开始强化、分层随机决策和模块职责边界。已实施，不计入玩家牌池统计。
- [第一章精英历史设计与通用规则](chapter_one_elites.md)收录沉湖猎团旧版、险恶预兆、腕足与爪牙标签。[克拉肯](chapter_one_elites.md#kraken-archive)自 2026-12-09 暂列废案，原稿及实现保留。
- [游侠早期机制](ranger_rework_mechanics.md)保留旧版意图干扰与战斗特调原稿。当前以 11 月战斗重做和营地调制为准。
- [德鲁伊牌池与机制记录](druid_rework_mechanics.md)收录各版卡面。法力与武器以 12 月方案为准。
- [2026-09-22 德鲁伊新牌实施计划](../superpowers/plans/2026-09-22-druid-expansion.md)中的七张均已实施，驱咒祷词后续下架。
- [2026-09-20 实施与验证记录](../superpowers/plans/2026-09-20-pending-card-mechanics.md)：本批运行时、交互与回归状态。

## 正式图鉴统计（2026-12-15）

按[正式图鉴](../../resources/card_catalog.tres)中的独立卡牌统计，共 75 张。战士与游侠共用 1 张牌，合计时只算一次。[冒险奖励目录](../../resources/adventure_reward_catalog.tres)另有 55 张可供抽选。

| 牌表 | 在架数 | 状态 |
| --- | ---: | --- |
| [战士](warrior.md) | 23 | 当前资源含新增5张普通牌；2026-11-14已实施4张牌与7套武器重做 |
| [法师](mage.md) | 0 | 尚无玩家卡牌资源 |
| [游侠](ranger.md) | 23 | 原稿 25 张，撤下 2 张。初始为险步突袭 ×5、衔尾射击 ×2、猎影穿行 ×1。 |
| [德鲁伊](druid.md) | 20 | 原稿 21 张，撤下驱咒祷词／荒魂怒啸。 |
| [术士](warlock.md) | 0 | 尚无玩家卡牌资源 |
| [中立与诅咒](neutral_and_curse.md) | 10 | 含 8 张业和 2 张衍生牌。 |

## 收录规则

- 原稿牌表保留下架牌并注明状态。图鉴统计只计正式目录中的卡牌，包括玩家可见的衍生牌。
- `allowed_classes` 存在时优先按该字段归类，否则按 `card_class` 归类。
- 德鲁伊正逆位属于同一张资源，在同一行展示两个牌面。
- 数值和说明来自资源文件；运行时效果实现仍以对应 GDScript 为准。
