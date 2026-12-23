# 第一章敌人重做实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans for inline implementation, or superpowers:subagent-driven-development only if the user selects that mode. Execute task-by-task; Implementation was authorized in this conversation; commits, pushes and the full test suite require separate authorization. Steps use checkbox (`- [ ]`) syntax for tracking. Project testing rules override generic test-first execution and automatic commit steps.

**Goal:** 接入整局战斗随机，完成四种普通敌人、克拉肯、沉湖猎团及其共享状态、卡牌、意图决策与精英遭遇规则。

**Architecture:** 六条整局随机序列通过战斗事务快照连接冒险和战斗；共享死亡／组件／移动结算独立于卡牌。数据化决策树只选择方案与意图，执行选择器评估真实合法行动，敌人专属能力分别调用物件、状态和地表服务。BattleController只组织时点和委托，不承载新增敌人策略或长篇专属规则。

**Tech Stack:** Godot 4、GDScript、现有CardRegistry与结算栈、JSON冒险存档、Godot headless诊断。

**Spec:** [普通敌人及最新裁定](https://github.com/CountofPenglai/mydeck/blob/c551e2dbac46afbc44e1c3d89007a67b5ccd5c2a/docs/card_lists/chapter_one_enemy_rework.md)、[精英设计](https://github.com/CountofPenglai/mydeck/blob/c551e2dbac46afbc44e1c3d89007a67b5ccd5c2a/docs/card_lists/chapter_one_elites.md)、[既有独立预算与目标约束](../specs/2026-10-02-enemy-intent-schemes-design.md)、项目 `.agents/skills/mydeck-programming/SKILL.md`。

**状态：** 2026-10-31已按本会话授权顺序完成任务1～11，并完成三名Terra审查者的独立审查及问题修复。已执行相关模块诊断和三种尺寸的渲染检查；未执行全量测试，未提交／推送。具体证据及未验证范围见[验收记录](../reviews/2026-10-31-chapter-one-enemy-rework-verification.md)。

**2026-10-30补充：** 精英身份抽选先从本次候选池排除上次精英，再固定消费敌人序列的一次随机数进行映射；即使只剩一个候选也消费。该规则独立于意图树的单候选免消费规则，任务10已同步，该规则已随任务10实施。

## Global Constraints

- 使用当前工作区，不重置已有文档改动；本会话已授权顺序实施及完成后多智能体审查，不创建工作树，不提交或推送。
- 不做旧版本兼容迁移。存档结构升级按当前项目的新冒险处理规则执行，不以旧档适配阻塞本批功能。
- 实施前不跑测试。每个小任务实施完成后只运行相关诊断；大版本推送前先说明全量范围并取得用户确认。本文仅列命令，不代表已运行或已获全量授权。
- 独立诊断数据、日志、截图和草稿放 `../mydeck-artifacts/`，不得使用玩家正式存档作为测试夹具。
- 六条整局随机序列：`map_events`、`enemies`、`card_rewards`、`equipment_rewards`、`shop`、`battle`。不能每场重置battle，不能读界面推进序列；敌人出场配置仍使用enemies。
- 战场模板、地形／障碍、出生点与战斗运行随机本轮接入battle。预览及恢复读取已生成结果；重开同场从已保存开战快照恢复，不重新生成或推进整局游标。
- 树节点多正权重候选消费一次随机数；单候选不消费；零候选返回不可用；只读权重与预览不消费。执行时普通目标／牌／落点择优，不随机降级。
- 精英身份抽选使用enemies流：先排除上次遭遇，再消费一次随机数选剩余候选；单候选同样消费，不复用树节点的免消费捷径。抽取只在首次进入新精英战斗时发生，重开同场不重复。
- 真实手牌证明全部步骤、实体不重复占用、执行时检查实际AP。普通敌人主预算2＋2；备用从残余池取得最多2 AP；每意图最多8次行动。
- 坚韧在死亡结算最开始检查，消耗1层、生命设为1、结束本次死亡；可抵抗斩杀及失去生命导致的死亡。最高9层，不衰减，战斗结束清除。
- 攻击、派生效果、牌内移动及行动末眩晕处理严格归属同一结算栈。移动阶段开始时重验到原定落点的合法路径，不重新选择落点，不回滚已完成攻击。
- 鱼叉鱼人敏捷5、敏捷伤害；水上开局＋2 AP与敏捷＋3，敏捷持续到自身本回合结束。删除旧站水实时加敏捷与跨水移动回AP。
- 四种普通敌人固定8张、克拉肯10张、沉湖猎团各8张；不使用随机补牌、保证起手或旧AP倍率弥补不可用方案。
- ID区分卡牌种类，实例区分真实手牌；近战／远程“打击”同名不同ID。玩家同名牌不随怪物重做改写，玩家冲锋保留参数。
- 本批专属方案替代旧六套通用固定方案；自由分支继续通用规则。其他敌人的现有方案不被顺带删掉。
- 不制作新美术：新资源使用现有怪物卡图／占位图，UI展示真实名称、关键词、预警和状态。

## Review Focus

1. 保存失败或重复提交导致战斗随机、精英历史和内容不同步：任务1、10验证原子回滚、同场恢复及结果幂等。
2. 坚韧被死亡通知、斩杀或生命损失旁路绕过，或触发错误击杀／铺水：任务4验证所有死亡来源与两层以上连续死亡尝试。
3. 嵌套攻击改变位置／占格后，牌内移动使用陈旧路线或提前衰减眩晕：任务3验证原落点重验及行动帧完成边界。
4. 规划证明偷偷消费卡／随机，后续指定牌被前一步耗掉，或显式目标漂移：任务5、9验证共享查询、实体保留、声明与实际目标。
5. 腕足死亡／物件免疫／胜利检查跨层冲突，地图自由选路破坏精英不重复：任务7、8、10验证所有权、最终结算及实际入场顺序。

## 分批交付与任务依赖

| 批次 | 任务 | 独立验收目标 |
| --- | --- | --- |
| A：随机与共享规则 | 1～4 | 六序列与事务、统一组件／打击、嵌套移动、坚韧死亡入口 |
| B：意图与普通敌人 | 5～6 | 数据化树、方案执行、固定牌组、四种敌人能力与权重 |
| C：精英与物件 | 7～9 | 敌方爪牙物件、克拉肯、沉湖猎团及险恶预兆 |
| D：冒险接入与审查 | 10～11 | 实际入场不连刷、预览存档闭环、相关回归与完成报告 |

任务3依赖2，任务4可独立于3；任务5依赖1～3共享接口；6依赖4～5；7依赖2／4；8依赖1／5／7；9依赖2／3／5；10依赖1／6／8／9。按顺序实施可避免半成品接口；若以后使用多智能体，不允许同时修改Controller、Registry或Session共享入口。

## 数据与首版计划配置

普通敌人属性、牌组、八套方案及动态权重逐项采用设计文档第1、4～7节，不再改数值。鱼叉与饥饿新能力替代旧效果。

精英剩余配置沿上一轮推荐作为本计划的测试基线，随计划审阅确认：持钩猎手进攻型65／35、默认远程模组、通用攻击为远程打击、通用防御为招架；沉锚者防守型45／55、备用防御优先其次攻击；克拉肯两个方案基础权重各10、备用合法攻击优先、通用防御用蜷缩硬皮。沉锚者1＋3组合与4＋0单独重击基础权重也各10，不新增未经设计的动态加成。

名称暂沿文档工作名；建议敌人ID为`drowned_hunter`、`sunken_anchor`，遭遇ID为`sunken_hunt_elite`，保留`kraken_elite`。新增卡牌资源统一放 `resources/cards/monster_cards/`，规划ID如下（实施前只读重查无并发占用）：

| 常量后缀（前缀ENEMY_） | ID | 资源文件／名称 |
| --- | --- | --- |
| STRIKE_MELEE | enemy_043 | strike_melee.tres／打击 |
| STRIKE_RANGED | enemy_044 | strike_ranged.tres／打击 |
| PARRY | enemy_045 | parry.tres／招架 |
| PURSUING_SLASH | enemy_046 | pursuing_slash.tres／追斩 |
| RETREAT_SHOT | enemy_047 | retreat_shot.tres／退射 |
| COVERING_SHOT | enemy_048 | covering_shot.tres／掩射 |
| HUNGRY_BITE | enemy_049 | hungry_bite.tres／饥噬 |
| HOOK_THRUST | enemy_050 | hook_thrust.tres／钩叉 |
| STILL_WATER_HIDE | enemy_051 | still_water_hide.tres／静水潜伏 |
| OMEN_MELEE | enemy_052 | omen_melee.tres／险恶预兆 |
| OMEN_RANGED | enemy_053 | omen_ranged.tres／险恶预兆 |
| HUNTER_PULL | enemy_054 | hunter_pull.tres／钩索牵引 |
| HUNTER_CUT | enemy_055 | hunter_cut.tres／近战切割 |
| ANCHOR_GUARD | enemy_056 | anchor_guard.tres／锚定 |
| ANCHOR_SLAM | enemy_057 | anchor_slam.tres／沉锚轰落 |
| KRAKEN_AREA | enemy_058 | kraken_area.tres／区域生腕牌（工作名） |
| KRAKEN_STRANGLE | enemy_059 | kraken_strangle.tres／绞杀 |

原怪物冲锋保留`enemy_019`种类ID并重做效果；旧猛击等仍被其他敌人引用时保留其资源，仅移出已重做牌组。共用基础牌沿现有ID，不复制污水喷吐、逼近啃咬等资源。全部新敌人牌`reward_eligible=false`，正文与详细裁定分字段。

## Task 1：战斗随机序列、场地生成与事务快照

**Files:** 修改 `scripts/random/run_random_streams.gd`、`scripts/curses/party_run_state.gd`、`scripts/adventure/adventure_save_schema.gd`、`adventure_battle_setup_service.gd`、`adventure_battle_scenario_builder.gd`、`adventure_session.gd`、`battle_result.gd`、`scripts/battle/battle_scenario.gd`、`battle_controller.gd`、`battle_map_template_service.gd`、`battlefield_feature_generator.gd`；新增 `scripts/random/battle_random_context.gd`。诊断新增 `tools/diagnostics/battle_random_stream_check.gd/.tscn`，维护现有三项`run_random_*`诊断。

**Interfaces:**
- 沿用 `RunRandomStreams.get_stream(id: StringName) -> RandomNumberGenerator`，IDS增加`battle`，保留五条现有种子派生输入；存档版本9→10，不写迁移分支。
- `BattleRandomContext.from_snapshot(snapshot: Dictionary) -> BattleRandomContext`、`get_rng() -> RandomNumberGenerator`、`to_snapshot() -> Dictionary`；快照字段`seed`、`state`为十进制字符串。
- Pending battle增加`battle_rng_start`（场地生成完成后、战斗运行前）、唯一`battle_id`与已生成`battlefield_layout`；`BattleResult`增加`battle_rng_after: Dictionary`，使用相同battle_id匹配当前事务。
- 场地选择／构造／部署入口新增显式`source_rng: RandomNumberGenerator`参数；冒险生产路径必传battle序列，独立编辑器测试从本地RunRandomStreams实例取得该流。

- [x] 阅读并列全战斗相关`randomize/rand*/seed/derive_seed`调用；区分出场配置enemies与战斗battle，移除锁定牌组后仍空耗旧随机种子的路径。
- [x] 实现第六条流及快照验证；不要用提高派生版本来无意改变其他五条序列的算法。
- [x] 场地、深渊生成判断、障碍和出生点从事务草稿battle流生成，保存完整布局，不保存“以后查询时再抽”的配方；Boss和普通场景均审计，不留旧seed分支旁路。
- [x] Controller使用BattleRandomContext的工作副本，所有牌库、决策、随机效果和腕足共用该实例；预览与重建不生成新随机数。
- [x] 保留当前“重开整场”语义，不新增战斗中途完整快照功能。同场恢复从battle_rng_start与已保存布局重演；战斗结束将battle_rng_after与结果／奖励事务原子提交，胜负路径均处理，重复结果不推进两次。
- 验证关注点：新诊断固定种子验证六流独立、跨两场连续推进、重开相同行动重演、反复预览不变、保存失败后重试与干净路径相同、错误battle_id拒绝。补齐布局恢复、Boss和冻结敌人牌组不重抽断言。
- [x] 完成实现后运行 `battle_random_stream_check`、`run_random_streams_check`、`run_random_content_check`、`run_random_transaction_check`、`battlefield_features_check`。若首次失败定位修复，仅重跑受影响项。

## Task 2：攻击模式、默认武器组件与通用牌资源

**Files:** 修改 `scripts/cards/card_data.gd`、`card_enums.gd`、`card_ids.gd`、`card_definition_index.gd`、`scripts/items/equipment_data.gd`、`scripts/battle/strike_profile.gd`、`battle_strike_resolver.gd`、`battle_range_target_query.gd`、`scripts/enemies/enemy_state.gd`；新增 `scripts/battle/attack_component_rules.gd`、`scripts/cards/enemy_basic_strike_effect.gd`；新增表内043～045资源。维护`card_identity_rules_check`并新增`enemy_attack_modes_check.gd/.tscn`。

**Interfaces:**
- `CardData.attack_mode`采用显式枚举`UNRESTRICTED/MELEE/RANGED`，默认不限；武器记录`default_attack_mode`，双模组由能力而非职业ID识别。
- `AttackComponentRules.resolve(user: BattleUnitState, card: CardData, context: Dictionary) -> Dictionary`返回`ok, slot, range_type, error`；具体属性／射程继续通过共享StrikeProfile读取，不各自复制公式。

- [x] 审计已有游侠组件选择入口并将新规则接入同一解析路径；效果指定模式／选择优先，未指定采用武器默认；模式冲突或缺组件返回明确不可用原因。
- [x] 玩家非游侠攻击保持不限，所有武器具有近远程类型；范围预览、AI与实际打击共用解析结果。近战不查远程视线，远程查视线，不限随实际组件。
- [x] 登记两张同名不同ID的2 AP打击与1 AP招架；统一其他敌人的纯武器打击引用，保留有附加效果的牌与无牌基础攻击入口。
- [x] 实现敌人双模组的范围、伤害、默认组件读取；固定近战／远程牌不得偷偷换组件。
- 验证关注点：诊断断言两种打击对象独立、同名可查不同ID、无对应组件不可用、单双武器范围与视线一致、鱼叉敏捷属性仍与近战类型独立、玩家不限不变。
- [x] 完成后运行 `enemy_attack_modes_check`、`card_identity_rules_check`，补测实际受影响的游侠组件诊断，不扩大为全职业回归。

## Task 3：统一嵌套移动与冲锋／退射／潜伏

**Files:** 修改 `scripts/battle/battle_card_path_movement.gd`、`battle_targeting.gd`、`scripts/cards/charge_movement_rules.gd`、`charge_card_effect.gd`、`chapter_one_enemy_class_card_effect.gd`、`dynamic_card_factory.gd`、`warrior_advance_retreat_card_effect.gd`、`scripts/enemies/enemy_intent_planner.gd`的组合目标枚举入口；新增 `scripts/cards/enemy_retreat_shot_effect.gd`、`enemy_still_water_hide_effect.gd`及047／051资源。查找所有牌内调用上述移动入口的同类效果逐项迁移，不改变传送／强制位移语义。新增 `nested_card_movement_check.gd/.tscn`，维护 `charge_landing_check.gd`。

**Interfaces:** `BattleCardPathMovement.move_to_committed_cell(controller: BattleController, unit: BattleUnitState, destination: Vector2i, max_steps: int, label: String) -> Dictionary`，返回`started, reached, steps, failure_reason`；从执行时当前位置查询固定目的地，底层仍复用`execute/advance_path`。

- [x] 接入统一重验入口：未开始时无合法路径则不移动，开始后按逐格规则停止；不另选落点，不回滚已完成效果，不虚报步数。
- [x] 怪物冲锋改R3／路径4，先目标再相邻落点；玩家R公式及长冲锋＋3保留。冠军共享怪物冲锋资源，不重做其余配置。
- [x] 退射先目标再落点（含原地），统一付2 AP，攻击及其派生结算全部结束后执行最多2步移动；移动挂在同一行动帧，不用延迟计时器。
- [x] 打击目标与落点的组合枚举、合法性描述共用于AI和选择交互，不能只有执行效果支持双目标而规划器仍只会生成单目标；所有选择完成前不支付费用。
- [x] 静水潜伏1 AP，水格范围4且路径≤4，可原地，失败移动仍得3护甲。死者不继续取得护甲等后续角色收益，沿正常行动终止规则。
- [x] 审计同类“攻击后移动／移动后打击”嵌套行动共享路径重验，保留每牌距离、选点顺序、失败分支及原地许可，不统一成万能传送。
- 验证关注点：诊断覆盖攻击后使用者位移、落点占用、路线变化但存在另一条限长路径、没有路径、途中地表中断、攻击击杀仍移动、原地与眩晕仅整牌后衰减。
- [x] 完成后运行 `nested_card_movement_check`、`charge_landing_check`及直接受影响的既有移动牌诊断。

## Task 4：坚韧与统一死亡入口

**Files:** 新增 `scripts/status/tenacity_status.gd`、`scripts/battle/battle_death_service.gd`；修改 `scripts/battle/battle_controller.gd`、`battle_unit_state.gd`、`scripts/enemies/enemy_rule_dispatcher.gd`、`chapter_one_enemy_rules.gd`，审计斩杀／直接设生命及清场入口。新增 `tenacity_death_check.gd/.tscn`。

**Interfaces:** `BattleDeathService.try_prevent_death(target: BattleUnitState, context: Dictionary) -> bool`；TenacityStatus的`status_id="tenacity"`，`add_stacks(amount: int)`截断至0～9，无回合衰减。

- [x] 在真正死亡处理的最开始调用统一拦截，先于death_notified、敌人专属死亡、notify_death、notify_kill与死亡清理；消耗1层并直接设置生命1后返回。
- [x] 确保伤害、生命损失和斩杀全部进入该入口；重复通知同一次死亡不能重复扣层，后续新的死亡尝试可继续扣层。对象清理不套用角色坚韧。
- [x] 不触发治疗或复活事件，不撤销已完成的伤害／生命损失通知；战斗结束清除坚韧，正常回合不减层。
- [x] 删除饥饿鱼人的逆位分支、属性覆盖与死亡眩晕；出场坚韧与死亡水域在任务6专属能力接入，避免两个死亡分支同时存在。
- 验证关注点：诊断断言0／1／9层、10层截断、生命损失、斩杀、多段伤害、重复通知、被拦截时无击杀／死亡事件、最后一层用尽后的最终死亡、战斗结束清理。
- [x] 完成后运行 `tenacity_death_check`及直接受影响的死亡／不死诅咒相关诊断；不能以新测试通过掩盖旧保护规则回归。

## Task 5：决策树、数据化方案与实际目标继承

**Files:** 新增 `scripts/enemies/enemy_decision_node.gd`、`enemy_decision_tree.gd`、`enemy_scheme_definition.gd`、`enemy_scheme_step.gd`、`enemy_scheme_weight_rules.gd`、`enemy_card_retention_rules.gd`、`chapter_one_intent_scheme_catalog.gd`；修改现有 `enemy_intent_scheme_planner.gd`、`enemy_intent_scheme_rules.gd`、`enemy_intent_candidate_filter.gd`、`enemy_intent_executor.gd`、`enemy_intent_target_rules.gd`、`enemy_core_intent_resolver.gd`、`enemy_opening_movement_planner.gd`、`enemy_tendency_rules.gd`、`enemy_behavior_rules.gd`、`enemy_intent_presentation.gd`。新增 `enemy_decision_tree_check.gd/.tscn`、`enemy_special_schemes_check.gd/.tscn`。

**Interfaces:**
- `EnemyDecisionNode`保存`node_id, base_weight, condition_ids, weight_rule_ids, children, payload`；稳定ID及顺序，条件和权重效果在规则文件中，不嵌入Controller。
- `EnemyDecisionTree.choose(root: EnemyDecisionNode, context: Dictionary, rng: RandomNumberGenerator) -> Dictionary`返回`available, payload, path, weights`；合法性评估递归只读，只有实际经过的多分支节点消费随机。
- `EnemySchemeStep`保存指定card_id／类别／不限三种约束、budget、显式目标类型、目标来源与inherit_slot；`EnemySchemeDefinition`保存scheme_id、steps与权重规则。
- `ChapterOneIntentSchemeCatalog.for_archetype(id: StringName) -> Array[EnemySchemeDefinition]`；未重做敌人保留现有通用配置。
- `EnemyCardRetentionRules.score_modifier(unit: BattleUnitState, card: CardData, context: Dictionary) -> float`提供软惩罚；不改合法性。首版对健康状态下唯一必要指定牌扣6分，多余副本／明确承诺步骤／≤50%状态不扣；作为可调实现参数，不新增卡牌限制。

- [x] 从现有两层选择迁移到显式节点树；自由主槽依次调用选择并虚拟记账，备用独立选择。权重计算与实际消费分离，树日志可解释路径、权重与失败原因。
- [x] 数据化专属步骤，保持不同实体可用性证明、不可假设抽牌成功、后续指定实体保留；执行时只绑定种类约束，不提前扣牌。
- [x] 参照设计逐项录入四种普通敌人的已定权重，尤其同参考目标条件、残血两档互斥与标签不重复加权。
- [x] 固定方案只留明确专属配置；单牌4＋0保留第二个空槽。预算独立、开场移动实际付费、剩余流向备用，不恢复大意图合并。
- [x] 贯彻显式锁定、执行时独立选目标、继承上一步实际目标三类约束；缺牌／AP不足／失效目标按声明失败，不重新抽方案。
- [x] 接入>50%软留牌和≤50%立即利用状态，仅正常制定时切换；通用选牌和备用同样遵守，参考目标和健康状态不导致中途重写公开意图。
- 验证关注点：诊断验证随机四规则、树叶固定步骤、不占用真实牌、同实体不能两用、唯一退射保留、双副本允许、两种目标关系、旧通用方案不混入新池、3＋1／4＋0／被偷AP／观望及8行动上限。
- [x] 完成后运行 `enemy_decision_tree_check`、`enemy_special_schemes_check`、`enemy_intent_schemes_check`、`enemy_intent_v2_check`。性能仅在发现回退时按项目上限10次抽样。

## Task 6：四种普通敌人的牌与专属能力

**Files:** 新增 `scripts/cards/enemy_pursuing_slash_effect.gd`、`enemy_covering_shot_effect.gd`、`enemy_hungry_bite_effect.gd`、`enemy_hook_thrust_effect.gd`及046／048～050资源；新增 `scripts/enemies/hungry_fish_ability.gd`、`harpoon_fish_ability.gd`、`scripts/status/enemy_turn_agility_bonus_status.gd`；修改 `chapter_one_enemy_catalog.gd`、`chapter_one_enemy_rules.gd`、`enemy_rule_dispatcher.gd`、`enemy_state.gd`及Registry索引。新增 `chapter_one_common_rework_check.gd/.tscn`，维护 `chapter_one_enemy_check.gd`。

**Interfaces:** 各卡复用现有`CardEffect`接口；专属能力提供 `on_battle_started(controller, unit)`、`on_turn_started(controller, unit)`、`on_death(controller, unit, context)`，按实际需要实现。临时敏捷以独立状态来源保存`amount=3`和所属turn_serial，在该自身回合末到期。

- [x] 登记四张独立小效果，追斩打击前按50%／25%加2／4；掩射打击时其他友军邻接＋2；饥噬打击完整结束后存活且站水则眩晕1，不需正伤；钩叉正伤且存活才拉1。
- [x] 按总览固定四套8张牌，使用共享ID与真实副本；移除旧随机基础抽样和旧借用牌，不影响其他仍引用它们的敌人。
- [x] 饥饿出场1坚韧；最终死亡将死亡格及六邻格施水，地图边缘裁切；入结算栈并处理地表派生效果后再结束战斗，不把保命当死亡。
- [x] 鱼叉敏捷改5、武器敏捷类型，回合开始统一快照水域条件，实际AP＋2及临时敏捷＋3。结束移除在随后意图评估前完成，不重新排序已经建立的本轮行动表；下一轮自然按正常排序流程处理。
- [x] 删除旧逆位、站水实时敏捷与跨水回AP路径；更新敌人详情的基础值／能力文案，不保留误导性的旧trait_summary。
- 验证关注点：诊断断言每套8张及精确ID数量，基线伤害刀手4／追斩6或8、弩手4／掩射6、饥噬4与伤后眩晕、鱼叉6／水上8；开局AP4／水上6，途中进出水不新增奖励，回合末加成仅清自身来源，死亡地表联动。
- [x] 完成后运行 `chapter_one_common_rework_check`、`chapter_one_enemy_check`、`enemy_special_schemes_check`。

## Task 7：敌方爪牙物件与范围查询

**Files:** 修改 `scripts/battle/battle_object_definition.gd`、`battle_object_state.gd`、`battle_targeting.gd`、`battle_range_target_query.gd`、`battle_strike_resolver.gd`及Controller目标／胜负委托；新增 `scripts/battle/battle_minion_rules.gd`、`battle_attack_coverage.gd`。新增 `enemy_minion_objects_check.gd/.tscn`。

**Interfaces:** `BattleMinionRules.blocks_victory(target: Variant) -> bool`；`BattleAttackCoverage.get_cells(controller: BattleController, attacker: BattleUnitState, context: Dictionary = {}) -> Array[Vector2i]`。对象保留owner、owner_faction，增加明确敌人／爪牙标签，不用is_trap冒充。

- [x] 扩展对象目标资格，让敌方腕足可被适用于敌对物件的单体／范围伤害命中，不因“非陷阱”被漏掉。
- [x] 腕足占位挡移动、不挡视线；只接物件地表与伤害能力，不接受角色推拉／治疗／护甲／状态或回合事件。普通桶柱和玩家陷阱行为不变。
- [x] 统一单位／物件的爪牙胜利判定，仍先遵守玩家败北等条件；不通用绑定主人死亡清理。
- [x] 攻击覆盖服务返回去重格集合，普通单位仍为现有武器范围。AI、预览、执行都通过同一覆盖查询；卡牌明确本体范围时使用其限定，不自动扩大。
- 验证关注点：诊断覆盖敌我物件目标、伤害与已毁对象、拒绝角色状态、地表物件行为、纯爪牙不阻塞胜利、普通敌人仍阻塞、双方同时死亡不误判、旧陷阱与桶柱不回归。
- [x] 完成后运行 `enemy_minion_objects_check`、`ranger_traps_check`及已有物件直接相关诊断。

## Task 8：克拉肯腕足、卡牌与10张牌组

**Files:** 新增 `scripts/enemies/kraken_ability.gd`、`scripts/cards/kraken_area_effect.gd`、`kraken_strangle_effect.gd`及058／059资源；修改 `chapter_one_enemy_catalog.gd`、`chapter_one_enemy_rules.gd`、`enemy_rule_dispatcher.gd`、`chapter_one_intent_scheme_catalog.gd`、`battle_attack_coverage.gd`。新增 `kraken_rework_check.gd/.tscn`。

**Interfaces:** `KrakenAbility.spawn_arms(controller, owner, count: int, center: Vector2i, radius: int) -> Array[BattleObjectState]`、`recycle_excess(controller, owner) -> int`、`clear_owned(controller, owner) -> void`。卡牌中心生腕调用单格合法生成分支，不用随机另找格。

- [x] 入场范围4生成3腕足，回合末1，合法格不足少生成不重试死循环；每个生命独立battle随机7～9，owner隔离。
- [x] 回合开始回收到4：按到最近存活玩家的距离降序、等距object_id升序，仅实际回收成功计永久伤害＋1与护甲3。玩家击毁与主人死亡清理无收益。
- [x] 本体半径2、每腕足半径1覆盖并集，腕足毁掉立即撤覆盖；方向性附带效果仍以本体为准。
- [x] 区域牌2 AP，显式本体范围4中心，中心＋一圈敌人受基础4力量伤害；完整伤害后检查中心合法空格，成功生成1腕足，不要求命中，不改位补生，不立即回收。墙不裁切区域。
- [x] 绞杀2 AP，共享武器打击，目标邻接至少一个自身存活腕足时＋3，打击前重验不叠加。
- [x] 接入两套2＋2方案、第二步独立目标、各权重10、方案／自由65／35；任意攻击及备用不允许未预警区域牌。牌组10张按设计，普通防御映射蜷缩硬皮；险恶预兆在任务9交付前资源配置标记为依赖，不用临时替代牌交付完成。
- [x] 删除旧HP阶段AP倍率与额外抽牌。诊断覆盖腕足0／3／4／5边界、空间不足、多主人、地表击毁、固定中心腾空生腕与阻挡、伤害5／绞杀3或6基线、跨回合永久收益、无重复命中、10张配比。
- [x] 任务9提供险恶预兆后运行 `kraken_rework_check`、`enemy_minion_objects_check`及相关章节诊断；腕足模块完成时可先运行不依赖险恶预兆的物件诊断。

## Task 9：沉湖猎团、险恶预兆与协作预警

**Files:** 新增 `scripts/cards/enemy_sinister_omen_effect.gd`、`hunter_pull_effect.gd`、`hunter_cut_effect.gd`、`anchor_slam_effect.gd`及052～057资源；锚定复用现有单纯护甲效果。新增 `scripts/enemies/sunken_hunt_coordination.gd`；修改 `chapter_one_enemy_catalog.gd`、`chapter_one_intent_scheme_catalog.gd`、`enemy_coordination_service.gd`、`enemy_intent_target_rules.gd`、`enemy_intent_presentation.gd`及战场预警显示入口。新增 `sunken_hunt_check.gd/.tscn`、`sinister_omen_check.gd/.tscn`。

**Interfaces:** `SunkenHuntCoordination.get_pending_area(controller, hunter) -> Dictionary`返回声明者ID／声明序号／中心／作用格，仅匹配公开且pending的区域；`score_pull_endpoint(controller, hunter, target, landing: Vector2i) -> float`只读评估真实拉动终点。`EnemySinisterOmenEffect`复用CardEffect，配置组件与近战＋1，不复制两份抽牌算法。

- [x] 险恶预兆先完整打击再从真实牌库取独特牌：优先手中缺少ID种类、种类等概率、再取该种一张实体；无候选不抽不洗弃牌，抽牌触发正常事件，击杀不阻止抽取。独特牌名单属于敌人配置，不按enemy前缀猜测。
- [x] 猎手力量2、实际生命24、敏捷7，双模组基础伤害3、近战1／远程4，默认远程。牵引2 AP远程打击－2、拉至多2不要求正伤；切割2 AP近战＋3；按真实目标继承，失败不临时改远程。
- [x] 沉锚者力量6、实际生命42、敏捷3，基础4范围1；锚定1 AP护甲5，轰落3 AP本体范围3固定中心、一圈基础8力量伤害。空区合法，墙不裁切，全部使用入口都须预警。
- [x] 猎团各8张：两专有各2、纯打击2、对应险恶预兆1、防御1。猎手纯打击远程、沉锚纯打击近战；两者通用防御位均映射招架。沉锚者专有锚定仍为2张，不能将通用防御位也算作锚定而变成3张。
- [x] 首次统一制定按协作依赖先锚后猎，不改行动敏捷顺序；后续各自回合结束制定。猎手执行时优先把目标送入当前有效重击区，无区则优先拉近切割；伙伴死亡／声明已执行不借用旧区域，不检查隐藏手牌来提前重写公开状态。
- [x] 接入猎手2＋2、锚者1＋3及4＋0，使用计划基线风格；猎手备用远程且独立选目标；锚者备用防御优先。区域与移动评分以可解释分项记录，区域协作优先级高于单纯切割收益，不做双方完整行动树搜索。
- 验证关注点：诊断覆盖抽牌ID种类概率候选、空牌库不洗、真实事件、低血量留牌释放、两个实体、墙后与空区、位移后失去中心范围、伙伴死亡／先后顺序变化／失效声明、牵引受阻和AP不足、20伤害完整连招基线不被当作保证输出。
- [x] 完成后运行 `sunken_hunt_check`、`sinister_omen_check`、`enemy_special_schemes_check`，并解锁任务8完整诊断。

## Task 10：精英实际入场不重复、预览与冒险闭环

**Files:** 修改 `scripts/adventure/adventure_encounter_content.gd`、`adventure_battle_setup_service.gd`、`adventure_encounter_preview_service.gd`、`adventure_save_schema.gd`、`adventure_enemy_snapshot.gd`、`adventure_session.gd`、`scripts/enemies/enemy_catalog_router.gd`；新增 `scripts/adventure/chapter_one_elite_selection.gd`。维护 `adventure_encounter_content_check.gd`、`adventure_encounter_preview_check.gd`、`adventure_hex_save_check.gd`，新增 `elite_entry_sequence_check.gd/.tscn`。

**Interfaces:** `ChapterOneEliteSelection.pick(pool: Array[Dictionary], last_id: StringName, rng: RandomNumberGenerator) -> Dictionary`返回`id, enemies`，无候选返回空字典并由入场事务报告配置错误；记录`run.adventure_flags["chapter_one_last_entered_elite"]`，在进入事务成功保存时更新。未进入精英格保存明确的`encounter_pending=true`，已进入保存完整`encounter`及真实配置；校验不把其他缺失冻结遭遇也视为合法pending。

- [x] 第一章精英首次进入从完整池复制稳定排序候选，移除上次遭遇ID，再调用一次`rng.randf()`；以该数映射剩余等宽候选区间，选中一个精英。首场没有上次记录，使用完整池；即使剩余一个候选也调用一次，绝不先抽中重复项再重抽。空候选在抽取前失败，不静默放回上次项。身份抽选之外的牌组等随机生成另行消费。
- [x] 每次重建本次候选池，不永久删除上次项，不用洗牌袋或硬编码两种交替。当前池为克拉肯／沉湖猎团，未来增加第三种时同一算法仍成立。普通战斗不重置历史，同场重开不产生新的“进入”抽选。
- [x] 地图生成只为第一章尚未进入精英格保存待定类型，取消提前具体抽选。普通、首领及其他章节冻结内容保持原规则，危险事件走精英入口时同样按实际首次进入应用策略。
- [x] 侦查与预览在pending时显示精英类型、已有危险规则及“具体遭遇入场确定”，不显示猜测的敌人名单，不消耗随机。锁定后显示保存的具体组合。
- [x] 入场事务原子锁定组合、真实牌组、危险度、战场布局、随机状态与历史标记；任一失败回滚，重复调用使用相同pending battle，不生成第二份。
- 验证关注点：自由选路场景诊断：依次进入任意三个不同精英格得到A→B→A；途中普通战斗不打断；重开仍A；读取／侦查／重载不推进；保存失败重试不漏过B。只有两个候选意味着首场随机后严格交替，这是规则自然结果。
- 验证关注点：单独检查选择器消费：与同状态副本调用一次`randf()`后的状态相等，覆盖首场、多候选和排除后单候选；其他五条流不变。额外用三项测试池验证排除上次、上上次重新可选、池本身未变、固定种子可复现以及无候选不重抽。此断言隔离于出场牌组／危险度等正常随机生成。
- [x] 更新存档校验，明确pending elite例外，继续拒绝普通战斗／危险事件缺失必需快照；验证重载不造成精英重新生成。
- [x] 完成后运行 `elite_entry_sequence_check`、`adventure_encounter_content_check`、`adventure_encounter_preview_check`、`adventure_hex_save_check`和直接受影响的随机事务诊断。

## Task 11：整批相关审查、UI和文档收尾

**Files:** 更新 `docs/card_lists/chapter_one_enemy_rework.md`、`chapter_one_elites.md`、`CHANGELOG.md`、`card_ids.md`及本计划证据记录；修改实际敌人详情与预警UI入口以适配方案／状态／腕足；需要更新随机边界时按skill-creator工作流同步 `.agents/skills/mydeck-programming/SKILL.md` 第9节，不改变其他规则。

- [x] 逐条对照设计表检查七个敌人：属性、ID／数量、卡面与裁定、基础风格、方案预算、权重、同／独立目标、能力时点与旧效果删除。
- [x] 手工检查敌人详情基础值排版、简短风格说明、实时方案步骤／预算／失败状态；明确区分显式区域、隐式参考与实际继承目标。腕足显示正确生命与所有者，坚韧可查看层数及规则。
- [x] 审计所有新增规则无随机查询副作用、无直接绕栈派生、无Controller新增大段能力；检查其他章节、玩家冲锋和游侠模式的直接共享边界。
- [x] 执行本批新增与直接受影响诊断集合，汇总每项退出码、PASS标记和失败；先前任务已通过且未再受影响的不重复运行。无理由不扩大到全仓。
- [x] 更新文档的实现／验证状态，记录尚未验证的手工场景与风险。计划审查可自行完成；仅用户选择多智能体时安排独立子智能体审查。
- [x] 准备交付报告；提交／推送与全量测试分别按用户后续授权执行，不将本计划审阅视作这些操作的许可。

## 验证命令与证据格式

Godot位置沿已验证的本机路径，实施时仅检查可执行文件存在；不在计划阶段启动：

`/Users/zhengce/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot`

每个任务**完成实施后**按需要执行导入检查，再运行该任务列出的具体场景：

```sh
"/Users/zhengce/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot" --headless --path . --editor --quit --log-file ../mydeck-artifacts/logs/enemy-rework/import.log
"/Users/zhengce/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot" --headless --path . tools/diagnostics/tenacity_death_check.tscn -- --main-menu-diagnostics
```

以上第二行仅示例，执行时替换为任务中列明场景。新增诊断沿已有SceneTree／场景退出约定输出唯一`<NAME>: PASS`，失败以非0退出并给出具体断言；完成判据同时要求无解析／脚本错误。诊断用`DiagnosticArtifacts.path`记录临时数据，不读写玩家正式存档。

全量脚本`tools/diagnostics/run_headless_checks.sh`存在，但本计划不安排自动执行；大版本推送前取得明确确认才运行。若工具运行环境阻止Godot启动，按实际审批机制申请运行，不将启动失败报告成游戏断言失败。

## 计划自审与当前证据

- 覆盖四普通敌人、克拉肯、沉湖猎团、两种打击、两种险恶预兆、死前坚韧、显式区域、腕足爪牙、六流与精英入场事务。
- 五类Review Focus均已有归属任务和明确断言；关键共享入口职责清楚。
- 原本仅伤害坚韧／跨水回AP／踏浪刺／提前冻结第一章精英／旧大意图均不作为后续实现规则。
- 本会话已确认首版配置与实施方式，沿用本计划数值。
- 任务1～11已实施；以下复选框记录实施／检查步骤完成。原计划中的组合验证清单作为检查关注点保留，实际自动断言与未验证范围以验收记录为准，不将历史测试当作本批结果。
