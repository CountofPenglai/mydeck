# 通用敌人意图与战斗详情 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** 将全部现有敌人迁移到按类别执行的通用意图、独立方案预算和统一实时详情，停止旧意图链路。

**Architecture:** 敌人数据保存标签和行为／方案配置；规划器只在制定时加权抽取，执行器临场择优选牌和目标。预算、目标约束、行为规则、倾向规则、UI 展示分别封装，BattleController 仅提供主流程和结算栈接线。

**Tech Stack:** Godot 4.7.2、GDScript、原生 Control、现有 `.tscn` 诊断与 Shell 全量回归脚本。

**Spec:** [通用敌人意图与战斗详情重做](../specs/2026-10-04-generic-enemy-intents-and-inspection-design.md)，以及其引用的 2026-10-02 基础方案。

状态：已按用户选择在当前会话顺序实施，并由两位独立智能体额外审查。2026-10-04 验证结果为 96 项通过、1 项既有 Esc 失败，无新增回归；三档真实 UI 截图通过。改动保留在工作区，未提交／推送。详见 [验证记录](../reviews/2026-10-04-generic-enemy-intents-verification.md)。

## Global Constraints

- 第一层固定方案／自由方案基础权重：进攻型 65／35、均衡型 55／45、防守型 45／55；不可用项权重为零。
- 通用意图只绑定类别，执行时按最新手牌、目标和费用选行动。专属核心意图才绑定 card_id，本轮不新增专属组合。
- 自由预算 2＋2，固定支持 2＋2、3＋1、4＋0；额外主槽各 2 AP，备用最多 2 AP；不自动合并、不跨槽借款，每槽最多 8 次行动。
- 每次发起行动检查 `实际费用 <= min(实际剩余 AP, 当前槽剩余预算)`，不是只检查公开上限；实际付款和意图预算扣除各记账一次。
- 开场基础移动只规划和执行一次，全部派生效果完成后才分配预算；后续行动等待完整结算，保持眩晕结算契约。
- 全部 27 个敌人配置覆盖；保留原卡牌效果、牌组配比、特性和阶段变化。圣像不获得行动回合。
- 随机只在正式制定意图时使用 `controller.rng`；预览、可用性查询、目标评分和 UI 不消耗随机数、不修改计划。
- 原生布局沿用当前详情宽度、主题、立绘和正文可读字号，覆盖 1280×720、1920×1080、2560×1080。
- 本轮代码修改、测试和交付在同一工作区衔接；不得覆盖其它任务改动。未另获授权不提交或推送代码，任务末保留可单独审查的检查点。

## Review Focus

1. 多张卡有相同类别，但前槽已消耗规划证据：通用后槽仍按执行时真实牌选择，不误报指定牌丢失（Task 2、4）。
2. 行动派生结算减少 AP 或提高下一张费用：旧预算仍在时也不能透支，允许同类别低费替代（Task 4）。
3. 召唤、倒转、合体或武器切换产生新实例：配置和距离偏好不退回旧链路，圣像不被加入行动顺序（Task 5）。
4. 无固定方案、全部零权重、多个零费用行动：安全观望或有界执行，不重新抽计划，不陷循环（Task 1、3、4）。
5. 详情固定且已滚动时意图失败、目标死亡或武器切换：实时更新并保留阅读位置，且不消耗 RNG 或泄露内部 ID（Task 6）。

## 文件与接口约定

保留 `EnemyIntentPlan` 为公开计划／预算数据入口；内部执行组可以暂留原类型名，但每组只能对应一个槽，不再合并。避免为了改名扩大迁移范围。

| 文件 | 职责 |
| --- | --- |
| `scripts/enemies/enemy_intent_plan.gd`、`enemy_intent_execution_group.gd` | 槽上限、分配、偷取、剩余回流和有界推进 |
| `scripts/enemies/enemy_intent_declaration.gd` | 类别声明、独立目标字段、执行状态和实际结果 |
| 新增 `scripts/enemies/enemy_intent_target_rules.gd` | 显式目标、隐式目标和实际目标继承的统一约束 |
| 新增 `scripts/enemies/enemy_generic_intent_rules.gd` | 通用类别、虚拟证据、实时行动筛选 |
| `scripts/enemies/enemy_behavior_rules.gd` | 通用／核心规则分发，不复制性格评分 |
| 新增 `scripts/enemies/enemy_intent_scheme_rules.gd` | 六种公共模板和类别组合权重 |
| 新增 `scripts/enemies/enemy_intent_scheme_planner.gd` | 两层抽取、虚拟记账及自由方案 |
| `scripts/enemies/enemy_tendency_rules.gd`、`enemy_behavior_state_service.gd` | 风格和距离偏好，独立于行动合法性 |
| `scripts/enemies/enemy_opening_movement_planner.gd`、`enemy_intent_executor.gd` | 执行时移动及结算后的逐槽推进 |
| 两章 catalog、训练 `.tres`、`enemy_data.gd` | 逐敌人配置，不更改数值和配比 |
| 新增 `scripts/battle/ui/enemy_inspection_model.gd`、`enemy_inspection_content.gd` | 只读数值／风格／意图模型及原生排版组件 |
| `battle_detail_panel.gd`、`battle_map_view.gd`、`battle_scene.gd` | 面板和摘要接入、实时刷新，不承担意图决策 |

所有新增脚本的 Godot `.uid` 文件由编辑器导入生成并纳入本轮变更；每个新诊断同时有 `.gd` 与 `.tscn`。不手造外部资源 UID。

## 执行与验证命令

实际仓库：`/Users/zhengce/projects/my_deck/mydeck`。开始时核对路径和 `git status`，不使用不存在的旧工作目录。沙箱限制需对实际目录写入和 Godot 运行使用工具权限审批，不把沙箱启动失败当作产品失败。

下述命令在仓库根运行，变量仅为任务内局部便利：

```sh
intent_godot='/Users/zhengce/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot'
"$intent_godot" --headless --editor --path . --quit
"$intent_godot" --headless --path . tools/diagnostics/enemy_generic_intents_check.tscn -- --main-menu-diagnostics
```

各测试场景 `_ready()` 汇总断言并以非零退出码表示失败；成功输出自己的 `*_DIAG: completed` 标记，日志不得出现 `SCRIPT ERROR`、`Parse Error` 或断言失败。红灯须来自预期功能断言，不得以解析失败代替。后续单项测试复用以上命令并替换场景文件名。

### Task 1：独立预算与目标声明数据

**Files:** Modify `scripts/enemies/enemy_intent_plan.gd`, `enemy_intent_execution_group.gd`, `enemy_intent_declaration.gd`; Create `scripts/enemies/enemy_intent_target_rules.gd`; Test `tools/diagnostics/enemy_generic_intents_check.gd/.tscn`。

**Interfaces:**
- 新增 `EnemyIntentPlan.configure_scheme(categories: PackedInt32Array, caps: PackedInt32Array, fallback: int, locked_round: int, scheme_id: StringName) -> void`；保存 `primary_budget_caps`、`scheme_id`，空 id 表示自由方案。
- 新增 `get_slot_cap(index: int) -> int`；保留 `prepare_execution(total_ap: int, theft_already_applied: bool = false)`、预算削减和当前槽访问方法供现有消费者迁移。
- Declaration 新增独立枚举字段 `target_visibility`（IMPLICIT／EXPLICIT）、`target_kind`（NONE／UNIT／AREA）、`target_source`（EXECUTION／DECLARATION／PREVIOUS_ACTUAL），及 `inherit_slot = -1`、`actual_target_ids`、`actual_target_cells`；公开锁定数据继续用 `target_ids`／`target_cells`。
- `EnemyIntentTargetRules.matches(declaration: EnemyIntentDeclaration, targets: Array, plan: EnemyIntentPlan) -> bool` 只校验承诺；真实目标合法性由既有卡牌／战斗规则校验。

- [x] 写失败诊断：`configure_scheme([ATTACK, ATTACK], [2, 2], ..., ...)` 后分配 4 AP，得到两个独立组而非合并；3＋1 分配 3 AP 得 3＋0；4＋0 第一槽被偷 1 后得 3＋0，第二槽偷取结果为 0。
- [x] 补充断言：失败剩余只给备用且最多 2；额外槽顺序分配；显式单位移动仍锁身份，显式区域不跟随，隐式单位／区域允许执行时重选；继承读取前一步实际结果而非参考对象。
- [x] 运行新场景确认上述断言红灯，然后实现接口、独立槽分配与目标约束；非法 cap 长度安全失败，不静默猜预算。
- [x] 重新运行新场景确认通过；保存本任务 diff 检查点。旧 `configure` 消费者先转接默认每槽 2，最终由 Task 5 移除旧生产入口。

### Task 2：类别行动与规划证据

**Files:** Create `scripts/enemies/enemy_generic_intent_rules.gd`; Modify `enemy_behavior_rules.gd`, `enemy_intent_candidate_filter.gd`, `enemy_core_intent_resolver.gd`, `enemy_tactical_card_catalog.gd`, `enemy_intent_category.gd`; Test `enemy_generic_intents_check.gd`。

**Interfaces:**
- `EnemyGenericIntentRules.candidates(controller: BattleController, unit: BattleUnitState) -> Array[EnemyIntentDeclaration]` 仅枚举许可的 NORMAL 类别，不绑定 card_id。
- `evaluate(controller: BattleController, unit: BattleUnitState, declaration: EnemyIntentDeclaration, context: Dictionary) -> Dictionary` 返回 `available, cost, card, reason`；context 含 `budget, projected_ap, virtual_used_entities, combo_tags, reachable`。card 仅为一份虚拟证据，基础打击为 null。
- `resolve(controller: BattleController, unit: BattleUnitState, declaration: EnemyIntentDeclaration, budget: int) -> Dictionary` 返回 `action, failure_reason`，不修改状态；`budget` 必须与实际 AP 取较小值。

- [x] 写失败测试：用牌 A 提供攻击规划证据，制定后移除 A、加入同类别 B，执行可选 B；仅有防御牌时不能执行攻击；基础打击不要求手牌；同一实体不能为两个强制用牌槽重复作证。
- [x] 测试收割 50% 可用、51% 不可用、25% 更优；无合法残血目标不退化成普通攻击。零预算下合法零费用牌可以作为执行候选，但 WAIT 槽不能产生动作。
- [x] 红灯后实现通用规则；迁移 NORMAL 分支不再只会基础攻击；CORE 继续稳定 ID 匹配并接入 Task 1 目标规则。
- [x] 逐项审计战术卡目录的移动类别映射，按真实效果保留非移动类别；禁用接近／远离公开候选，UTILITY 的玩家文案改为“强化”。
- [x] 运行新场景通过；验证查询前后手牌、AP、坐标、RNG 和声明状态不变，保留 diff 检查点。

### Task 3：加权方案与距离偏好

**Files:** Create `scripts/enemies/enemy_intent_scheme_rules.gd`, `enemy_intent_scheme_planner.gd`; Modify `enemy_declaration_planner.gd`, `enemy_tendency_rules.gd`, `enemy_behavior_state_service.gd`, `enemy_data.gd`; Test `tools/diagnostics/enemy_intent_schemes_check.gd/.tscn`。

**Interfaces:**
- EnemyData 新增 `intent_scheme_ids: PackedStringArray`、`distance_style: String`（编辑器枚举 melee／ranged）、`distance_style_by_weapon: PackedStringArray`、`intent_category_modifiers: Dictionary`；沿用风格 intent_tags，状态配置可覆盖距离偏好。
- `EnemyIntentSchemeRules.definitions() -> Array[Dictionary]` 返回稳定排序的 `id, label, categories, caps, weight`；六种模板严格依设计表，基础 weight 为 10。
- `EnemyTendencyRules.scheme_mode_weights(unit: BattleUnitState) -> Vector2` 返回固定／自由权重；`distance_style(unit: BattleUnitState) -> StringName` 返回当前唯一偏好。
- `EnemyIntentSchemePlanner.build(controller: BattleController, unit: BattleUnitState, round_number: int) -> EnemyIntentPlan`；内部 `pick_weighted(weights: PackedFloat32Array, roll: float) -> int` 接收 [0,1) 的值，全零返回 -1。仅 build 在需要抽取时使用 controller.rng。

- [x] 写精确边界测试：进攻 roll=0.649 选固定、0.65 选自由；均衡分界 0.55、防守 0.45；全零返回 -1。加入更多组合不得改变第一层权重。
- [x] 测试固定不可用时选自由、自由无候选时观望；相同种子和输入得到相同计划；两次候选查询不改变随机状态。固定组合不得重复虚拟占用同一牌，不假设随机抽牌；额外槽独立自由制定。
- [x] 红灯后实现两层选择、六种模板、逐槽虚拟记账、备用独立候选。不要把固定组合候选数量累加为模式权重。
- [x] 实现风格／距离分离：默认和武器／状态覆盖来源明确，互斥；近战长枪不被自动判成远程。保留现有 50%／25% 目标评分阈值及其它性格条件。
- [x] 运行方案和通用两个场景通过，保存 diff 检查点；旧最高分声明规划入口转交新规划器，避免重复抽取。

### Task 4：开场移动、实际 AP 与结算续接

**Files:** Modify `scripts/enemies/enemy_opening_movement_planner.gd`, `enemy_intent_executor.gd`, `tactical_enemy_behavior.gd`, `enemy_intent_target_rules.gd`; Test `enemy_generic_intents_check.gd`, `enemy_intent_schemes_check.gd`, `enemy_intent_v2_check.gd`。

**Interfaces:** 保留 `EnemyOpeningMovementPlanner.choose(controller, unit, plan) -> EnemyIntentAction` 和 `EnemyIntentExecutor.begin_turn(unit)`／`choose_action(controller, unit, behavior)`／`complete_pending(unit)`；Task 2 的 resolve 负责实时候选，执行器发起前再次核验实际费用。

- [x] 写失败测试：意图预算 3、实际 AP 1、牌费用 2 不执行；实际 AP 3、预算 1 同样不执行；费用等于两者最小值时执行且两处各扣一次。
- [x] 使用派生行动帧在第一张牌后降低 AP 或提高费用，断言第二张不能透支；同类别低费替代可执行，只有其它类别不能替代；所有派生效果完成前不推进下槽或消耗眩晕。
- [x] 测试零费用动作第 8 次后结束；4＋0 的 WAIT 第二槽不执行；开场移动已做标记时重复 choose 不再次移动或扣偷取 AP。
- [x] 红灯后实现通用槽多次行动推进，区分“执行过后无更多动作”的完成与从未能行动的失败；实际目标与连携结果仅在完整结算后写入。
- [x] 移动候选只读评估当前可行同类别动作和移动后预算，原地作为候选；不沿用参考目标，不假定尚未选定的冲锋牌必出。不插入意图间通用移动。
- [x] 执行器处理预备特性时保留原付费／时机，不让通用开始回调重复触发；运行三项意图诊断通过，保存 diff 检查点。

### Task 5：全部敌人迁移和旧入口退役

**Files:** Modify `scripts/enemies/chapter_one_enemy_catalog.gd`, `chapter_two_enemy_catalog.gd`, `enemy_intent_planner.gd`, `tactical_enemy_behavior.gd`, `enemy_data.gd`, `resources/enemies/battle_melee_enemy_data.tres`, `battle_ranged_enemy_data.tres`, `sample_enemy_data.tres`; Test `chapter_one_enemy_check.gd`, `chapter_two_enemy_check.gd`, `enemy_intent_ai_check.gd`, `enemy_intent_schemes_check.gd`。

**Interfaces:** 各 catalog 的 create_enemy 接口不变；每个数据项填写类别池、方案池、距离及风格配置。`EnemyIntentPlanner.build_plan(controller, unit, round_number)` 统一进入 Task 3，继续执行既有特性装饰和显化规划；不保留 behavior_pool 为空时回退旧规划。

- [x] 添加遍历设计表 24 个章节 ID 和 3 个训练资源的配置断言；圣像不可行动，其余有效计划只含通用类别，不含 APPROACH／RETREAT 或 CORE 牌名声明。
- [x] 加入血肉衍生物、魔血构造体倒转、灰垒圣骑合体及军神换武器测试；明确断言圣像不进入行动队列、共享牌库结构不被重建。
- [x] 红灯后按设计逐敌人配置，保证牌组配比、基础数值、技能规则和合法目标不变；错误配置输出诊断并观望。
- [x] 对相关旧方法做调用点搜索，删除旧类别规划／执行回退、合并代码和失效注释；保留仍使用的卡牌评分、目标校验和特性逻辑。迁移旧 tests 的过时合并断言，不删除原权限和资源守恒覆盖。
- [x] 运行上述四场景及通用意图诊断通过；比较迁移前后固定配方计数和特性关键结果，保存 diff 检查点。

### Task 6：只读展示模型和敌人详情组件

**Files:** Create `scripts/battle/ui/enemy_inspection_model.gd`, `enemy_inspection_content.gd`; Modify `scripts/battle/ui/battle_detail_panel.gd`, `scripts/battle/battle_map_view.gd`, `scripts/battle/battle_scene.gd`, `scripts/enemies/enemy_intent_plan.gd`; Test `tools/diagnostics/enemy_inspection_check.gd/.tscn`, `enemy_inspection_visual_check.gd/.tscn`。

**Interfaces:**
- `EnemyInspectionModel.build(unit: BattleUnitState, controller: BattleController) -> Dictionary` 返回 `title, portrait, stats, style_text, intent_rows, compact_text, traits_text`；stats 为 label/value 行，intent_rows 为同源预算／状态行，未分配用显式标志而非伪造数值。
- `EnemyInspectionContent.configure(model: Dictionary, preserve_scroll: bool) -> void` 负责原生网格／意图分行和特性折叠；不访问执行器。
- 新增 `BattleDetailPanel.refresh_unit_inspection(controller: BattleController) -> void`，由 battle_scene 的既有状态刷新入口调用；同对象保留滚动，换对象重置，死亡对象保留可读的终态或按当前查看语义关闭。

- [x] 模型红灯测试：3＋1 被偷后实际 2＋1 正确显示；移动前标为上限，备用显示“最多”；失败原因中文、隐式目标不泄露 ID，0 预算和额外槽不遗漏；摘要与详情类别／预算一致。
- [x] 测试固定查看并滚动后减少 AP、切换武器、完成槽位可实时更新；连续 100 次 build 不改变手牌、AP、RNG、计划状态、参考目标。
- [x] 实现只读模型，数值从现有运行时 getter 获取，条件射程／伤害不显示成确定最终值；风格一至两句，完整特性保留在可展开区，预备动作明确为特性行动。
- [x] 实现组件并接入敌人详情专属分支，保留原卡牌／玩家／装备组件；战场摘要复用 compact_text，游侠意图选择列表使用同一预算事实来源。
- [x] 运行 enemy_inspection_check、battle_card_layers_check、card_detail_text_check、battle_map_info_check、battle_hud_layout_check 通过；视觉场景固定种子与真实敌人，支持三种视口并保存截图。
- [x] 使用非 headless Godot 运行 `enemy_inspection_visual_check.tscn -- --main-menu-diagnostics`，查看三种尺寸截图，验证无横向溢出、最后一行可读、状态刷新不跳滚动；若图形环境不可用须明确记录未验证，不能以无头结果替代。

### Task 7：集成回归与交付审查

**Files:** Modify 已覆盖到的诊断和两份意图设计状态；若发现新缺陷，只改其所属模块并补失败测试，不顺手重做无关功能。

- [x] **实施开始前先做此基线动作：**运行现有全量脚本并保存到 `mktemp -d /private/tmp/mydeck-intent-baseline.XXXXXX` 所创建的目录；记录 exit code 和失败列表。此前 Esc 关闭牌库问题仅作线索，必须用当前基线重新确认。
- [x] 完成 Task 1–6 后运行 `git diff --check`、Godot 导入、全量回归，命令为 `sh tools/diagnostics/run_headless_checks.sh "$intent_godot" "$intent_log_dir"`；日志使用另一新建临时目录。不得用忽略失败的退出码包装掩盖结果。
- [x] 逐项核对设计验收清单，特别检查游侠偷 AP／攻击意图干扰、眩晕栈结算、章一／章二特性、0 AP 上限及查看不重抽；比较基线区分新回归，新增失败全部定位到模块修复。
- [x] 检查快照与回滚边界：复用既有 controller RNG 快照，行动付款回滚不得重建公开计划；不为本轮新增战斗存档格式。用失败付款场景验证随机状态和公开计划均未意外改变。
- [x] 按选定执行方式完成独立审查，解决可复现问题；最后复跑受影响测试和三档 UI 截图，确认工作区只含本轮预期变更。
- [x] 更新文档的真实实现状态与明确剩余项，交付变更摘要、测试统计和截图路径；不把预备特性当成本轮新增专属意图，不自动提交推送代码。

## 依赖与执行建议

Task 1 → Task 2 → Task 3 → Task 4 → Task 5 → Task 6 → Task 7。Task 7 的基线动作必须提前到任何生产代码修改之前，其余为最终验收。各任务接口依赖较强，建议本会话顺序执行；若选择多智能体，则按任务交接实现与审查，不让多个实现者同时修改共享计划／执行器文件。

执行方式已确认并完成：主智能体顺序实施，子智能体仅审查；未并行修改共享模块。任务检查点保留为当前工作区 diff，未自动创建提交。
