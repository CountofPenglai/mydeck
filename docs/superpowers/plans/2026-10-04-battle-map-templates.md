# Chapter Battle Map Templates Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** 接入两张章节战斗地图，使固定空间、可摧毁随机物、存档恢复、有限位置搜索及两种远程受阻倾向形成可验证的完整战斗流程。

**Architecture:** 新增模板资源、模板服务、布局快照、位置搜索四个生产脚本；通行、路径执行、绘制与倾向配置分别扩展现有模块。模板编译为独立 `BattleMapData`，战斗 payload 保存已物化布局。AI 沿用当前方案规划器、通用行动规则和 `EnemyMovementCosts`；开场移动先有限找好点，找不到就从已知合法落点使用简单前压／据守策略，保留整套方案评分和公开承诺。

**Tech Stack:** Godot 4.7 / GDScript / `.tres` / 现有 JSON 冒险存档 / Node＋`.tscn` 诊断。当前已确认本机 Godot 为 `4.7.2.stable.steam.ed1daf0bf`。

**Spec:** [章节战斗地图模板设计](../specs/2026-10-04-battle-map-templates-design.md)。用户已确认该设计，本次修订合并职责相关的模块，明确“有限选点→简单退路”，并以 `03644f5`（包含 `6c91f92` 的通用意图方案更新）为代码基线。本文件仅制定实施步骤，所有复选框尚未执行。

## Global Constraints

- 模板决定地图大小、固定永久掩体和不可达区域，再随机生成部分元素。
- 首版永久掩体完整阻挡视线，不引入矮墙方向减伤。
- 随机生成的障碍必须可以摧毁，不能随机加入永久障碍。
- 明确区分可以跨越和不可跨越的空间；裂缝、缺口可以跨越。
- 跨越能力依赖单位或技能，本设计不让普通步行自动获得跨越裂缝的能力。
- 强化必须来自已有手牌／能力，满足费用、状态、目标及已声明行动约束。
- 搜索预算与行为倾向分别配置；“盲目前压”不必然意味着搜索次数更少，“据守”也不意味着更高的搜索精度。
- 首版首领战继续使用现有配置；普通／精英地图不能随机分配给未适配的首领。
- 已锁定旧战斗继续旧矩形与版本 1 生成规则；新模板使用版本 2 payload。保持外层 `AdventureSaveSchema.VERSION = 8`，在嵌套战场数据中做兼容校验。
- 首版为礁岸隘口 12×9、圣垒门庭 12×10；不实现镜像、旋转、拼图生成、首领新图或重做已有通用意图方案系统。
- 执行时先检查工作区，按 using-git-worktrees 流程选择隔离位置；不覆盖已有素材改动。每项只提交本任务的实际文件，不推送或合并。

## Review Focus

1. 飞行经过缺口时失去移动资格，以及双生史莱姆的异地身体：前者停在合法落点，后者保持既有独立占格语义，不能将所有额外身体平移成刚性体。任务 2、3。
2. JSON 将坐标读成浮点、损坏／未知版本快照、开始战斗时存盘失败：整数坐标可规范化，非法快照不重抽，失败恢复事务及深渊保底／战术预演标记。任务 5。
3. 多张候选牌、多个目标耗尽移动选点预算：结果为本轮未找到，立即进入简单退路，不能换策略后续费搜索或修改已公开意图。任务 7、8。
4. 军阵连续出生、拥挤区域及附加身体生成：全部单位有合法位置；不能静默丢弃敌人，也不能要求必须有飞行角色才能接战。任务 3、4、5。
5. 不规则地图在窄屏、详情展开及缩放后：墙石仍可检查、缺口不能成为落点、点击与绘制坐标一致。任务 6、9。

---

## 文件职责与任务顺序

任务顺序为 `1 → 2 → 3 → 4 → 5 → 6 → 7 → 8 → 9`。地图、寻路和 AI 共用接口较多，建议依次集成；阶段完成即可单独诊断，不等待全部实现后才检查。

本次将原计划的 **15 个新增生产脚本减为 4 个**；资源与诊断不计入生产模块数。九项任务保留为可独立验收的实施阶段，不再把每一项职责都拆成文件。

| 新增文件 | 合并后的职责 | 所属任务 |
| --- | --- | --- |
| `scripts/battle/battle_map_template.gd` | 模板资源：布局、适用条件、固定内容、随机约束 | 4 |
| `scripts/battle/battle_map_template_service.gd` | 显式目录、选择、构建、布局验证和整组出生规划 | 4 |
| `scripts/battle/battle_layout_snapshot.gd` | 初始布局的 JSON 编解码与不可信存档校验 | 5 |
| `scripts/enemies/enemy_position_search.gd` | 一次开场移动内的候选、搜索预算、路径会话和合法性缓存 | 7 |

| 现有模块 | 承接职责 |
| --- | --- |
| `BattleMapData` | 空间分类、布局查询、少量通道防守位数据，不另建防守位资源文件 |
| `BattlePathfinder` | 通行／落点规则与内部 `Search` 类，不另建规则文件和搜索内核文件 |
| `BattleCardPathMovement` | 扩展为基础移动与卡牌共用的路径推进；保留现有卡牌入口 |
| `BattlefieldFeatureGenerator` | 按模板限制填充随机内容，旧版生成入口保持独立 |
| `BattleMapView` | 直接扩展现有绘制层，不新增只被它调用的 renderer |
| `EnemyMovementCosts` | 保留数值费用表；可接收已确定的部分代价，不复制一套费用缓存 |
| `EnemyOpeningMovementPlanner` | 保留整套方案评分，在内部处理前压／据守比较 |
| `EnemyTendencyRules` / `EnemyAIProfile` | 标签及条件权重／搜索参数，不再新增配置和退路规则文件 |

模板服务处理新建战场，快照处理外部保存数据，两者边界保留；空间搜索不制定公开意图，方案规划器不实现寻路。`BattleController` 继续负责接线，不承接模板构建与 AI 规则。

### 已更新代码的接入基线

- `EnemyDeclarationPlanner.build()` 已是转发入口；正式逻辑在 `EnemyIntentSchemePlanner.build()`、`_scheme_proof()`、`_choices()`，不能再规划修改不存在的 `_choose()`。
- `EnemyGenericIntentRules.evaluate()/actions()` 已用候选起点检查真实手牌／普通攻击；开场移动 `_score()` 已按整个方案的槽预算、扣减、虚拟手牌及连携评分。保留这些逻辑，仅收窄待评估的位置。
- `EnemyMovementCosts` 已消除评估阶段的逐格重复寻路。新增工作是限制开场移动的候选和路径展开，不再将这项已有优化列为待实现成果。正常方案制定继续复用现有完整费用表，本轮不重做其可用性证明／回溯流程。
- 远近偏好来自 `EnemyTendencyRules.distance_style()`，包括武器／状态覆盖；新标签不能从当前射程倒推远程身份，也不能改变基础风格的两层随机比例。
- `EnemyIntentCandidateFilter.has_possible_target/has_possible_basic_target` 目前是兼容／诊断入口，不是新方案主链。保留兼容测试，不围绕它们另搭主流程。
- 通用行为类别现为 attack / defend / utility / curse / harvest；APPROACH / RETREAT 不再产生基础移动。前压接入开场移动，强化偏好接入正常制定权重。

新增诊断脚本配同名 `.tscn`，`.gd.uid` 由 Godot 生成；每项仅提交本任务实际文件。

### 验证约定

从实际执行工作区根目录运行。设置任务专用变量：

```sh
MYDECK_GODOT='/Users/zhengce/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot'
"$MYDECK_GODOT" --headless --editor --path . --quit
"$MYDECK_GODOT" --headless --path . tools/diagnostics/battle_map_layout_check.tscn -- --main-menu-diagnostics
```

后文 `Run <name>` 指同样命令中的 `tools/diagnostics/<name>.tscn`。新增诊断成功打印 `<NAME大写>: PASS` 并退出 0；失败打印命名断言并退出 1。既有诊断沿用自身标记，但必须退出 0 且无 `SCRIPT ERROR`、`Parse Error`、`FAIL` 或断言错误。

RED 阶段先写可加载的接口壳，或以 `ResourceLoader.exists()`／`has_method()` 检查缺失接口，失败必须来自具体断言；Godot 解析错误不是有效 RED。文档内代码是需要写入诊断的关键断言，省略同场景的初始化样板。

## Task 1: 静态空间及旧地图兼容

**Files:** Create `tools/diagnostics/battle_template_fixtures.gd`, `tools/diagnostics/battle_map_layout_check.gd/.tscn`; Modify `scripts/battle/battle_map_data.gd`, `scripts/battle/battle_targeting.gd`。

**Interfaces:**
- `BattleMapData.CellKind { FLOOR, GAP, SOLID, OUTSIDE }`；新增 `layout_rows: PackedStringArray`、`player_deployment_cells: Array[Vector2i]`、`enemy_spawn_cells: Array[Vector2i]`、`hold_positions: Array[Dictionary]`、`theme_id: StringName`。
- 新增 `get_cell_kind(cell: Vector2i) -> int`、`get_layout_cells() -> Array[Vector2i]`、`blocks_static_sight(cell: Vector2i) -> bool`、`rebuild_layout_geometry() -> void`。
- `hold_positions` 每项固定为 `{id: StringName, cell: Vector2i, watched_cells: Array[Vector2i]}`；由模板服务／快照校验字段、唯一 ID 与关联格，不为三个数据字段新增资源类型。
- 诊断夹具 `BattleTemplateFixtures.map_from_rows(rows: PackedStringArray) -> BattleMapData`；`make_controller(rows: PackedStringArray, player_cell: Vector2i, enemy_cells: Array[Vector2i]) -> BattleController`；`set_flying(unit: BattleUnitState, enabled: bool) -> void`。夹具沿用样例角色和测试装备，不修改正式资源。

- [x] **写 RED：** `test_cell_kinds_and_legacy` 与 `test_sight_across_gap_and_wall`。空 `layout_rows` 保留 12×9、原尺寸、原出生列；非空布局中的 `. / ~ / # / 空格` 分别为地面／缺口／结构／地图外。

```gdscript
var map := BattleTemplateFixtures.map_from_rows(PackedStringArray([".~# "]))
_check(map.is_valid_cell(Vector2i.ZERO), "floor is valid")
_check(not map.is_valid_cell(Vector2i(1, 0)), "gap is not a landing")
_check(map.get_all_cells().size() == 1, "floor enumeration")
_check(map.get_layout_cells().size() == 3, "outside excluded from layout")
_check(BattleMapData.new().get_all_cells().size() == 108, "legacy rectangle")
```

- [x] **运行 RED：** Run `battle_map_layout_check`，确认空间分类或视线断言失败。
- [x] **实现地图查询：** `get_all_cells()`／`is_valid_cell()` 只返回地面；`get_layout_cells()` 包含地面、缺口、结构。新布局的行列由字符串矩阵确定，部署显式列表不回退到列数；旧布局继续原有列数规则。`rebuild_layout_geometry()` 以完整布局六角多边形包络加 16 像素边距生成 origin／map_size；旧地图不调用该重算。
- [x] **接入视线：** `has_line_of_sight()` 沿现有 `get_line()` 检查中间格：SOLID／OUTSIDE 阻挡，GAP 不阻挡，再检查动态对象。不修改几何取线算法，不让检查墙格依赖 `is_valid_cell()`。
- [x] **运行 GREEN：** Run `battle_map_layout_check`, `hex_grid_check`, `battlefield_features_check`；增加 `test_layout_geometry_contains_every_polygon`，断言每个布局格多边形落在 map_size 内。
- [x] **提交：** 只暂存本任务文件并检查 staged diff；`git commit -m "feat(battle): model authored battlefield space"`。

## Task 2: 共用通行规则与可暂停路径搜索

**Files:** Create `tools/diagnostics/battle_path_search_check.gd/.tscn`; Modify `scripts/battle/battle_pathfinder.gd`, `scripts/battle/battle_object_definition.gd`, `scripts/battle/battle_object_state.gd`。

**Interfaces:**
- `BattlePathfinder.can_traverse(controller: BattleController, unit: BattleUnitState, cell: Vector2i) -> bool`；`can_land(controller: BattleController, unit: BattleUnitState, cell: Vector2i) -> bool`。原地允许；额外身体仍按现有占格禁止落入，不将其整体平移。
- `BattleObjectDefinition.allows_flying_over: bool` 与 `BattleObjectState.blocks_flying() -> bool`；炸药桶／储水罐／图腾／残骸允许飞越，不稳墙柱禁止飞越。
- `BattlePathfinder.Search.setup(start: Vector2i, neighbors: Callable, step_cost: Callable, may_expand: Callable) -> void`；`advance(max_expansions: int, max_cost: int = -1, goal: Vector2i = BattleHexGrid.INVALID_CELL) -> int` 返回本次实际展开数；`has_settled(cell: Vector2i) -> bool`、`cost_to(cell: Vector2i) -> int`（未知为 -1）、`path_to(cell: Vector2i) -> Array[Vector2i]`、`settled_cells() -> Array[Vector2i]`、`is_exhausted() -> bool`。
- `BattlePathfinder.create_search(map_data: BattleMapData, surfaces: BattleSurfaceState, start: Vector2i, is_clear: Callable, ignore_elemental_surface_penalties: bool = false, count_steps_only: bool = false, flying: bool = false) -> BattlePathfinder.Search`。已有 `find_path`／`find_reachable_costs`／`get_path_cost` 保留参数次序，仅末尾增加 `flying: bool = false`，由新内核实现。

- [x] **写 RED：** `test_pause_resume_matches_full_search`、`test_weighted_detour`、`test_flying_gap_and_pillar`。加权夹具让三步浅水路线比四步地面路线更贵；同一搜索分批推进与完整搜索的已确定费用／前驱一致。

```gdscript
var expanded := search.advance(2)
_check(expanded <= 2, "strict expansion budget")
_check(search.cost_to(unvisited_cell) == -1, "unknown is not unreachable")
_check(search.path_to(unvisited_cell).is_empty(), "no speculative path")
```

- [x] **运行 RED：** Run `battle_path_search_check`，确认暂停、加权或跨越断言失败。
- [x] **在 `BattlePathfinder` 内部 `Search` 类实现确定性 Dijkstra：** frontier 按累计代价、row、column 排序；只对已经取出的最小代价格标记 settled，保留前驱。`max_cost` 以上的 frontier 保留以供继续搜索；达到本次预算不清空 frontier。步行遵循地表代价和停止规则，飞行每边代价 1、忽略地表代价和停止规则，经过 GAP 但不能以 GAP 为最终落点。
- [x] **实现通行适配：** 飞行允许经过单位与低障碍，禁止经过 SOLID／OUTSIDE／高墙柱；步行只经过空的 FLOOR。路径包装器验证起止为地面，完整可达查询只导出可落脚格；几何中间点由专用通行规则检查。
- [x] **运行 GREEN：** Run `battle_path_search_check`, `battle_movement_action_check`, `movement_preview_check`；`test_stopped_tile_is_terminal` 验证冰面停止、地表保护与免费限步移动仍遵守既有规则。
- [x] **提交：** 检查本任务 staged diff；`git commit -m "feat(battle): share resumable movement search"`。

## Task 3: 将普通移动、位移与地表生成接入空间规则

**Files:** Create `tools/diagnostics/battle_template_movement_check.gd/.tscn`; Modify `scripts/battle/battle_controller.gd`, `scripts/battle/battle_card_path_movement.gd`, `scripts/battle/battle_targeting.gd`, `scripts/battle/battle_unit_state.gd`, `scripts/battle/battle_surface_state.gd`, `scripts/cards/charge_movement_rules.gd`, `scripts/cards/druid_wild_pounce_card_effect.gd`, `scripts/cards/druid_wild_wander_card_effect.gd`, `scripts/cards/ranger_shadow_passage_card_effect.gd`, `scripts/cards/ranger_cross_hunt_step_card_effect.gd`, `scripts/cards/monster_card_effect.gd`, `scripts/cards/curse_industry_card_effect.gd`, `scripts/enemies/chapter_two_enemy_rules.gd`, `scripts/items/effects/druid_weapon_effect.gd`。

**Interfaces:**
- `BattleCardPathMovement.advance_path(controller: BattleController, unit: BattleUnitState, path: Array[Vector2i]) -> Dictionary` 返回 `{started: bool, reached: bool, steps: int}`；只推进路径与地表结算，不支付 AP 或发最终完成通知。
- `BattleController.get_movement_path()`／`_get_movement_path_costs()` 使用任务 2 的内核与通行回调；`BattleCardPathMovement.execute()` 保留原签名，调用 `advance_path()` 后负责卡牌完成通知；基础移动调用同一推进方法后负责自己的付款／完成通知。
- 普通推拉保持逐地面格停止；`apply_card_movement_to_cell()` 是经验证的落点型位移入口，保留现有传送语义。`apply_movement_effect()` 的有路径移动不能再只截取直线末端后直接落地。

- [x] **写 RED：** `test_walk_fly_charge_agree_with_preview`、`test_flight_interruption_keeps_legal_cell`、`test_teleport_does_not_become_walk`、`test_independent_slime_body`。为 `.~~.` 走廊添加测试移动资格回调：跨越开始前失效则留在起点；可连续跨越时最终位于末端地面，任何效果回调看到的稳定占格都不是 GAP。
- [x] **运行 RED：** Run `battle_template_movement_check`，确认原直线飞行／路径执行或新边界断言失败。
- [x] **统一物理执行：** 全部路径先校验。飞越连续不可落脚中间格（GAP、单位、低障碍）视为到下一个合法落点的一段，距离含每条边；跨段前复核路径和落点，逻辑占格一次提交到该落点，不在空中格触发地表／站位回调。段间失效就停在上一合法落点。保留原 AP 扣除、移动完成和敌方移动通知次数，卡牌限步按真实经过边数计算。
- [x] **接入其他移动与生成：** 普通推拉遇 GAP／SOLID 停止；现有传送只检查合法落点与卡牌自身条件。审计 Files 中直接 `set_hex_cell()` 的诅咒位移和圣骑合体，保留各自既有移动性质；合体仍按既有顺序释放圣像占格。`set_hex_cell()` 拒绝非 FLOOR 目的地，保留显式 INVALID 清除状态的用途；调用者须先验证，不把被拒绝的移动当成成功。元素／地形／召唤／陷阱／残骸只生成在 FLOOR；不可改写永久空间。
- [x] **保护多格语义：** `get_occupied_cells()` 的史莱姆额外身体是独立位置，不随主身体平移。出生及召唤必须对所有实际新增占格验证，不能因地图变化把额外身体放入 GAP／SOLID。
- [x] **运行 GREEN：** Run `battle_template_movement_check`, `card_movement_check`, `charge_landing_check`, `druid_wild_wander_check`, `druid_weapons_check`, `ranger_traps_check`, `chapter_two_enemy_check`, `battlefield_features_check`；新增断言 `all(stable_occupied_cells are FLOOR)`、`preview_ap == actual_ap_spent`、`notification_count == 1`，并验证渊鳞改地形后结构／缺口不变。
- [x] **提交：** 检查本任务 staged diff；`git commit -m "feat(battle): enforce layout rules across movement effects"`。

## Task 4: 两张模板、受限随机生成与整组出生验证

**Files:** Create `scripts/battle/battle_map_template.gd`, `scripts/battle/battle_map_template_service.gd`, `resources/battle/templates/reef_pass.tres`, `resources/battle/templates/bastion_gate.tres`, `resources/battle/templates/compatibility_field.tres`, `tools/diagnostics/battle_template_generation_check.gd/.tscn`; Modify `scripts/battle/battlefield_feature_generator.gd`, `scripts/battle/battle_scenario.gd`, `scripts/battle/battle_controller.gd`。

**Interfaces:**
- `BattleMapTemplate` 字段：`template_id: StringName`, `display_name: String`, `version: int = 1`, `chapter: int`, `allowed_tiers: PackedInt32Array`, `excluded_enemy_archetypes: PackedStringArray`, `authored_map: BattleMapData`, `terrain_candidates/object_candidates/protected_cells: Array[Vector2i]`, `terrain_budget: Vector2i`, `object_budget: Vector2i`。首轮预算仍为地表 5–8、对象 3–5，总预算 8–12；不强行填满不足的候选区域。
- `BattleMapTemplateService.get_template(id: StringName) -> BattleMapTemplate`；`select(chapter: int, tier: int, enemy_archetypes: Array, seed: int) -> BattleMapTemplate`，显式索引以支持导出，不在运行时扫描目录。
- `BattleMapTemplateService.build(template: BattleMapTemplate, feature_seed: int, force_abyss: bool) -> BattleMapData`，失败为 null。`BattlefieldFeatureGenerator.populate_template(template: BattleMapTemplate, map_data: BattleMapData, seed: int, force_abyss: bool) -> void` 只修改独立 map_data 的 authored 数组；保留原 `generate()` 为版本 1 算法。
- `BattleMapTemplateService.validate(template: BattleMapTemplate, map_data: BattleMapData) -> PackedStringArray`；`BattleMapTemplateService.plan_spawns(map_data: BattleMapData, enemies: Array[EnemyState], seed: int) -> Dictionary` 返回 `{ok: bool, cells: Array[Vector2i], errors: PackedStringArray}`，顺序对应敌人数组。`BattleScenario.authored_enemy_spawn_cells: Array[Vector2i]` 承接结果。

- [x] **写 RED：** `test_template_dimensions_and_connectivity`、`test_seed_repeatability`、`test_random_blockers_are_destructible`、`test_full_roster_or_failure`；无模板资源时以命名断言失败。
- [x] **运行 RED：** Run `battle_template_generation_check`。
- [x] **建立明确布局：** 使用下列字符串，不自动旋转；行从 0 开始，空格属于 OUTSIDE。两份草图已按当前奇偶行六角邻接做过规划期连通性检查，分别有 80／98 个 FLOOR，仍需实现后的 Godot 诊断确认。

```text
reef_pass (12×9)       bastion_gate (12×10)
"   ......   "        "  ........  "
" .......... "        " ...##..... "
"....##......"        "....##......"
"....##..~~.."        "....##......"
"............"        "............"
"............"        "............"
"...~~..##..."        "....##......"
" ......##.. "        "....##..~~.."
"   ......   "        "....##......"
                      " .......... "
```

两图玩家部署取列 1–2、行 2–6 中的 FLOOR；敌方出生取列 9–10、行 2–7 中的 FLOOR，资源中保存具体坐标。保护完整第 4／5 行主路、全部出生格、固定地形和防守格；礁岸另保护第 1 行绕路，圣垒保护第 0／9 行绕路。随机候选取剩余 FLOOR；地形可分布于候选，对象放置后仍做连通校验。

礁岸固定浅水为 `(2..6, 7)`，防守格 `(7,4)`／`(6,5)` 关联通道 `(5,4)`／`(5,5)`。圣垒固定岩浆裂隙为 `(7..9,8)`，防守格 `(7,4)`／`(7,5)` 关联主门 `(5,4)`／`(5,5)`。防守格与随机障碍候选互斥；关联格必须是 FLOOR，且静态无遮挡。兼容回退图采用 12×9 全地面、旧左右部署列、无随机障碍，仍验证阵容容量。

- [x] **实现构建与随机约束：** 深复制 authored_map，按任务 1 重建新图几何；使用派生种子 `battlefield_template`／`battlefield_features_v2`／`battlefield_spawns_v2`，不消耗敌人牌组或 controller 的 RNG。随机池只含可破坏对象；固定地形／元素不可覆盖。强制深渊保底在允许的地表候选格中至少放置 1 格，模板不具备候选则判配置无效，不绕过保底。
- [x] **实现验证与出生：** 检查行宽／字符、所有引用格类别、部署区交叠、固定内容冲突、地面连通、随机物后的必要路线。出生规划沿用军事单位相邻倾向与圣像配对，预留整组位置后一次性创建；容量不足返回失败。版本 2 controller 使用预定格，不调用随机出生补救；版本 1 保持旧 RNG 调用顺序。
- [x] **运行 GREEN：** Run `battle_template_generation_check`, `battlefield_features_check`, `chapter_one_enemy_check`, `chapter_two_enemy_check`。以种子 0–63 覆盖两图及两章非首领敌群，断言固定格签名不变、每个生成对象 `destructible == true`、所有敌人数量相等、至少一条无需飞行或摧毁物体的接敌路线；第 65 个故意超容量阵容必须返回错误而非减少敌人。
- [x] **提交：** 检查本任务 staged diff；`git commit -m "feat(battle): author chapter templates and constrained features"`。

## Task 5: 布局快照、旧战斗恢复与失败原子性

**Files:** Create `scripts/battle/battle_layout_snapshot.gd`, `tools/diagnostics/battle_template_save_check.gd/.tscn`; Modify `scripts/adventure/adventure_battle_setup_service.gd`, `scripts/adventure/adventure_battle_scenario_builder.gd`, `scripts/adventure/adventure_save_schema.gd`, `scripts/adventure/adventure_session.gd`, `scripts/adventure/adventure_encounter_preview_service.gd`, `scripts/battle/battle_controller.gd`。

**Interfaces:**
- `BattleLayoutSnapshot.encode(map_data: BattleMapData, template_id: StringName, template_version: int, enemy_cells: Array[Vector2i]) -> Dictionary`；`validate(data: Dictionary) -> PackedStringArray`；`decode(data: Dictionary) -> BattleMapData`（无效返回 null）；`decode_enemy_cells(data: Dictionary) -> Array[Vector2i]`。
- `battlefield_generation_version = 2` 与 `battlefield_layout` 字典；外层另保存已派生的 `battlefield_template_seed`、`battlefield_feature_seed`、`battlefield_spawn_seed`，用于复现与诊断，恢复不再用它们重抽。字典固定字段：`version=1`, `template_id`, `template_version`, `layout_rows`, `hex_size`, `grid_origin:[x,y]`, `map_size:[x,y]`, `theme_id`, `player_cells`, `enemy_zone_cells`, `enemy_cells`, `terrain_cells:[{cell:[x,y],terrain:int}]`, `element_cells:[{cell:[x,y],element:int}]`, `object_placements:[{cell:[x,y],kind:int,fall_direction:[q,r]}]`, `hold_positions:[{id,cell,watched_cells}]`。所有数组顺序稳定，无 Resource／Vector2i 对象进入 JSON。
- `AdventureBattleSetupService.try_create_payload(run: PartyRunState, room: AdventureRoomState, tier: int, extra: Dictionary = {}) -> Dictionary` 返回 `{ok: bool, payload: Dictionary, errors: PackedStringArray}`。已有 `create_payload()` 保留为兼容适配，成功返回 payload、失败返回空字典；会话改用 try 入口取得具体错误，不能为取得错误重复构建。`AdventureSessionService._prepare_battle_transaction(...) -> bool` 替换原 void，并更新所有调用点。

- [x] **写 RED：** `test_json_roundtrip_layout`、`test_legacy_payload_v1`、`test_unknown_snapshot_no_reroll`、`test_failed_start_restores_flags`。关键断言：

```gdscript
var restored := BattleLayoutSnapshot.decode(JSON.parse_string(JSON.stringify(snapshot)))
_check(layout_signature(restored) == layout_signature(original), "exact saved layout")
_check(flags_after_failed_start == flags_before, "pity and rehearsal rolled back")
_check(pending_after_failed_start == pending_before, "transaction preserved")
```

- [x] **运行 RED：** Run `battle_template_save_check`。
- [x] **接入新建与恢复：** 非首领新战斗构建任务 4 布局／出生表后保存快照，scenario 设置 `generate_battlefield_features = false`；controller 只加载 terrain／elements／objects 一次。快照保存本场初始布局，沿用现有“从本场开始”恢复，不扩展回合中存档。恢复版本 2 只 decode，不调用目录选择／随机生成；模板已删除但物化快照有效仍可恢复，未知 theme 使用安全默认外观，不重抽几何。无版本或版本 1 继续现有代码；首领保持版本 1。未锁定的侦察 payload 只构建敌人预览，不生成新图。
- [x] **实现严格快照校验：** 接受 JSON 中数值上为整数的坐标，拒绝分数坐标、未知 enum、重复／越界格、相交出生区、错误行宽、尺寸超 64×64、未知快照版本；decode 不部分加载。固定几何无效时在首次创建选择并保存兼容回退；随机填充无效先退至固定布局。已保存快照损坏或未知版本进入现有损坏／不支持恢复流程，不随机修复。
- [x] **保证开始战斗事务：** 在 `_prepare_battle_transaction` 保存原 pending／scenario／adventure_flags，只有成功构建且 `_save_only()` 成功才进入战斗；失败还原深渊保底、战术预演、pending 与 scenario，显示具体构建错误。更新普通战斗、事件战斗及首次进入房间的全部调用者，失败不继续切场景。恢复错误不覆盖原存档。
- [x] **运行 GREEN：** Run `battle_template_save_check`, `adventure_hex_save_check`, `adventure_encounter_content_check`, `adventure_encounter_preview_check`, `adventure_hex_session_check`, `main_menu_return_check`。额外断言读档前后敌人牌组种子／布局／危险分配一致，反复侦察不更改 flags 和种子，版本 1 未新增 RNG 消耗；模拟存盘失败而非操作真实用户存档。
- [x] **提交：** 检查本任务 staged diff；`git commit -m "feat(adventure): persist compiled battle layouts"`。

## Task 6: 地图绘制、检查提示与不同尺寸适配

**Files:** Create `tools/diagnostics/battle_template_view_check.gd/.tscn`, `tools/diagnostics/battle_template_visual_check.gd/.tscn`; Modify `scripts/battle/battle_map_view.gd`, `scripts/battle/battle_scene.gd`, `scripts/battle/battle_controller.gd`, `scripts/battle/ui/movement_contours.gd`, `tools/diagnostics/battle_map_navigation_check.gd`, `tools/diagnostics/battle_map_info_check.gd`。

**Interfaces:** `BattleMapView._draw_template_base() -> void` 和 `_draw_template_structures() -> void` 接入现有 `_draw_map_space()`；`get_cell_detail_text()` 扩展到布局格，OUTSIDE 仍返回空字符串。模板绘制使用原生六角几何和按 theme 配置的低对比材质／笔触色块，先完成可玩的正式规则展示，不在本轮实现计划中强制生成整张背景插画。

- [x] **写 RED：** `test_gap_tooltip_not_landing`、`test_permanent_structure_no_health_bar`、`test_scaled_click_roundtrip`、`test_fit_bounds_with_detail_open`。墙石／缺口可悬停检查；移动、部署与卡牌落点只使用 FLOOR。
- [x] **运行 RED：** Run `battle_template_view_check`。
- [x] **实现分层绘制：** 背景与 FLOOR 网格 → 固定地形／元素 → 永久结构及缺口边缘 → 动态对象 → 移动／攻击提示 → 单位。结构几何使用实际格多边形，避免底图暗示不存在的阻挡；连续墙共享边，保持单位与提示层最清晰。reef 用灰绿湿石和暗水，bastion 用灰石／炭灰工事与克制暖色裂隙，沿用 MyDeck 技能规范。
- [x] **实现交互与文案：** 永久结构显示“永久掩体：阻挡移动、跨越与视线”；缺口显示“裂缝／缺口：不能停留，具备跨越能力时可以经过，不阻挡视线”；动态对象追加“可跨越／不可跨越”。永久结构不加入目标列表／血条。飞行路径穿缺口的段可显示，但 AP 可达轮廓不填充缺口为落点。
- [x] **运行 GREEN：** Run `battle_template_view_check`, `battle_map_navigation_check`, `battle_map_info_check`, `movement_contours_check`, `movement_preview_check`。旧矩形相机断言保留；新模板改用真实布局极值，不能继续把矩形四角作为全部可交互格。
- [x] **真实渲染检查：** `"$MYDECK_GODOT" --path . tools/diagnostics/battle_template_visual_check.tscn -- --main-menu-diagnostics`。生成两图在 1280×720、1920×1080、2560×1080 下的部署、墙体检查、飞行预览、详情打开四类状态，共 24 张图到 `docs/superpowers/reports/battle-map-templates/`；逐图检查遮挡、点击与布局。headless 运行本诊断必须明确失败，不能伪造视觉通过。
- [x] **提交：** 检查本任务 staged diff；`git commit -m "feat(ui): render and inspect tactical map layouts"`。

## Task 7: 开场移动先做有限选点

**Files:** Create `scripts/enemies/enemy_position_search.gd`, `tools/diagnostics/enemy_position_search_check.gd/.tscn`; Modify `scripts/enemies/enemy_movement_costs.gd`, `scripts/enemies/enemy_generic_intent_rules.gd`, `scripts/enemies/enemy_intent_planner.gd`, `scripts/enemies/enemy_opening_movement_planner.gd`, `scripts/enemies/enemy_ai_profile.gd`, `scripts/enemies/enemy_intent_action.gd`, `scripts/enemies/tactical_enemy_behavior.gd`, `scripts/battle/battle_controller.gd`, `tools/diagnostics/enemy_intent_performance_check.gd`。

**决策流程：** 原地 → 少量候选完整评估 → 找到满意点即采用；预算用尽或候选检查完仍无优解 → 任务 8 的简单策略。复杂仅通过预算用尽体现，不新增地图复杂度分类器、第二阶段精搜或强化组合搜索。正常方案制定的现有可用性验证及有限回溯保留，不接入新的部分搜索。

**Interfaces:**
- `EnemyAIProfile` 直接增加 `max_reference_targets=3`, `max_generated_candidates=24`, `max_legality_checks=12`, `max_path_expansions=64`, `good_position_gain=8`，均为首轮测试值。没有独立退路搜索额度；不恢复旧 profile 类别权重／执行预算。
- `EnemyMovementCosts._init(controller: BattleController, unit: BattleUnitState, populate: bool = true)` 保留默认完整快照；新增 `include_settled_costs(unit: BattleUnitState, config: BattleConfig, path_costs: Dictionary) -> void`，把已确定费用经 `get_move_ap_cost()` 转为数值。实例仍不持有 controller／unit／搜索对象引用，原查询接口不变。
- `EnemyPositionSearch._init(controller: BattleController, unit: BattleUnitState, decision_serial: int, profile: EnemyAIProfile)` 创建一个任务 2 的 `BattlePathfinder.Search` 和空费用表。`candidate_origins(move_ap_budget: int) -> Array[Vector2i]` 返回原地及有限候选；`ensure_cost(cell: Vector2i) -> int` 按剩余额度推进并返回已确定 AP，未知为 -1；`known_landings(move_ap_budget: int) -> Array[Vector2i]` 只读取已确定且可落脚的格，**不展开搜索**；`path_to(cell: Vector2i) -> Array[Vector2i]` 只恢复已有前驱；`stats() -> Dictionary` 返回 `generated_candidates, legality_checks, skipped_checks, path_expansions, budget_exhausted, exhaustive, reason`。
- `check_basic(target: Variant, origin: Vector2i) -> Dictionary`、`check_card(card: CardData, targets: Array, origin: Vector2i) -> Dictionary` 返回 `{checked: bool, legal: bool}`。缓存按起点、行动／实体牌、目标种类及 ID／目标数组、装备和模式区分；未知递增 `skipped_checks`，不能伪装为已检查的不合法。只缓存几何合法性，不缓存各槽的费用／虚拟手牌／连携证据。
- `EnemyOpeningMovementPlanner._score(c, u, p, cell, cost, position_search: EnemyPositionSearch = null) -> float` 增加可选上下文，原主体保留。它传给 `EnemyGenericIntentRules.actions()`，后者传给原目标枚举；其他调用不传此项，继续现有规则。
- `EnemyIntentAction.path: Array[Vector2i]` 保存选定路径；`BattleController.move_unit_along_path(unit: BattleUnitState, path: Array[Vector2i]) -> bool` 提交复制后的路径，结算入口 `_resolve_path_move_action(unit: BattleUnitState, path: Array[Vector2i]) -> void` 复核权限、每条边、费用及落点后付款／推进。普通 `move_unit_to_cell()` 求路后也委托它。敌人已有路径失效就停止，不经旧 `_resolve_direct_move_action()` 再求路。

- [x] **写 RED：** `test_bounded_search_counts`、`test_blocked_nearest_candidate`、`test_shared_budget_across_plan_slots`、`test_candidate_origin_matches_real_attack`、`test_unknown_is_not_no_target`。覆盖 5 张牌／3 个目标共享一次预算；加 `test_whole_scheme_score_retained`（可完成两槽优于只能完成一槽）、`test_all_wait_does_not_move`、`test_search_releases_after_decision`。

```gdscript
_check(search.stats().legality_checks <= 12, "shared exact-check budget")
_check(search.stats().path_expansions <= 64, "shared path budget")
_check(search.stats().generated_candidates <= 24, "bounded candidates")
# 夹具用尽额度后请求此前未检查的组合。
_check(not result.checked and not search.stats().exhaustive, "unknown preserved")
_check(before == [unit.cell, unit.current_ap, controller.rng.state], "read-only search")
```

- [x] **运行 RED：** Run `enemy_position_search_check`，失败须来自断言；现有 `enemy_intent_performance_check` 保留为基线。
- [x] **实现一次搜索：** 原地优先，从最多 3 个参考目标面向射手的射程边缘开始，按固定六角环顺序取少量不同侧面候选；过滤前计数，包括重复／越界格。不先全图枚举排序；同分顺序由单位 ID／正常 intent_serial 确定，不用 RNG。按需推进共享 Dijkstra，仅把 settled 且可落脚的费用加入现有数值表。达到预算就停止，有限候选耗尽不能宣称全图无解。
- [x] **在真实校验调用处计数：** 开场评分上下文中的普通攻击循环与 `_get_target_options()` 分别经过 `check_basic()`／`check_card()`，内部调用原 `can_basic_attack_target()`／`_targets_are_valid()`。一次检查是一个起点、行动、目标数组，不能将整个 `actions()` 计作一次。先做保守距离筛选；特殊范围不安全裁剪，指定／继承目标不被采样替换。SELF／非空间行动、正常制定及实际执行不受这个射击搜索预算影响。
- [x] **保留整套方案评分并提前停止：** 全 WAIT 及移动权限检查先于搜索；保留原距离偏好、`-1.5*移动AP`、每个可执行槽 `30 + clamp(action.score*0.1, 0, 10)`、slot cap／扣减、实体手牌占用与连携，远近继续来自 `distance_style()`；追加已有规则可计算的落点伤害惩罚。完整评估候选且具有合法攻击、相对原地收益达到 8，即采用；原地已能完成全部非 WAIT 主槽且距离合适时直接留原地。`skipped_checks` 在候选评分前后增加则只是机会下界，不能宣布优质。未找到优解即进入任务 8，不扩大范围。
- [x] **接通路径提交及生命周期：** 最终 MOVE 携带已有前驱路径，复用任务 3 的推进逻辑，实时失效则停止。搜索对象只在本次 `choose()` 内存活，不放入公开计划、单位或 UI；正常制定与开场继续各自读取最新战场。诊断保留评估 `path_calls == 0`，追加最多创建 1 次搜索及严格展开上限，继续检验完整费用表的折扣／加费、冰面、占格和 weakref 释放。
- [x] **运行 GREEN：** Run `enemy_position_search_check`, `enemy_intent_performance_check`, `enemy_generic_intents_check`, `enemy_intent_schemes_check`, `enemy_inspection_check`, `enemy_intent_v2_check`, `enemy_intent_ai_check`, `card_identity_rules_check`。覆盖多格／隐蔽、免费移动、无移动权限仍原地攻击及公开后占格变化；未标新倾向者也使用有限移动选点。正常方案制定的结果与 RNG 保持基线，移动结果允许因部分搜索改变。
- [x] **提交：** 检查本任务 staged diff；`git commit -m "perf(ai): bound opening movement position search"`。

## Task 8: 无优解时直接采用简单前压／据守

**Files:** Create `tools/diagnostics/enemy_ranged_tendency_check.gd/.tscn`; Modify `scripts/enemies/enemy_tendency_rules.gd`, `scripts/enemies/enemy_ai_profile.gd`, `scripts/enemies/enemy_opening_movement_planner.gd`, `scripts/enemies/enemy_intent_scheme_planner.gd`, `scripts/enemies/enemy_intent_scheme_rules.gd`, `scripts/enemies/chapter_one_enemy_catalog.gd`, `scripts/enemies/chapter_two_enemy_catalog.gd`。

**Interfaces:**
- 新标签 `ranged_press`／`ranged_hold`，中文“受阻前压”／“据守强化”；互斥，仍须一种基础风格，仅在 `distance_style(unit) == &"ranged"` 时启用。
- `EnemyOpeningMovementPlanner._choose_simple_fallback(c: BattleController, u: BattleUnitState, p: EnemyIntentPlan, search: EnemyPositionSearch, best_checked: Dictionary) -> Dictionary` 放在现有文件，结果 `{found, cell, move_ap, path, strategy}`。只消费 `known_landings()` 和已有候选证据，不调用 `ensure_cost()`、新寻路或新一轮整套行动评分。
- `EnemyTendencyRules.intent_modifier(controller, unit, category, spatial_summary: Dictionary = {}) -> float` 与 `EnemyIntentSchemeRules.category_modifier(c, u, category, spatial_summary: Dictionary = {}) -> float`、`category_weight(c, u, d, occurrences: Dictionary = {}, spatial_summary: Dictionary = {}) -> float` 接收正常制定已有证据形成的只读摘要 `{has_attack_evidence: bool}`，不持有搜索对象。
- `EnemyAIProfile.hold_candidate_limit=3` 限制附近防守锚点数量；不新增退路预算、复杂权重模型或组合搜索配置。

- [x] **写 RED：** `test_press_vs_hold_same_battle`、`test_no_extra_search_in_fallback`、`test_no_known_route_stays_put`、`test_hold_positions_not_shared`。强制小预算耗尽，断言退路前后展开数／完整行动校验数不变；前压从已知合法格缩短距离，据守保持／选择已有可达守位。再测标签互斥、无强化牌、全 WAIT 不移动、NORMAL 类别与 CORE 牌承诺。
- [x] **运行 RED：** Run `enemy_ranged_tendency_check`。
- [x] **实现简单前压：** 在已确定、AP 合法的落点中，先选与参考目标距离更近的格，再按低移动费、低已知落点伤害和固定坐标顺序打破同分；接受暴露和暂时没有射线。没有距离进展就原地，不为绕墙再开搜索。窄口复杂导致局部停滞是首版允许的弱点，下一次正常移动决策再重新尝试。
- [x] **实现简单据守和普通退路：** 当前已在可用防守位则优先保留；否则只看最多 3 个附近模板防守位，要求其已在 `known_landings()`、未被占用且已有规则允许落脚；按低移动费、固定锚点 ID 选择。关联通道的静态视线在模板构建时验证，动态遮挡由下一次正常射击校验处理，不为守位追加射击搜索。都不合适就原地。无新标签时采用本轮最佳已完整评估候选（须优于原地），否则原地；两种标签也保留已有明确可执行攻击的候选，优先选它再使用简单退路。
- [x] **强化仍由现有意图系统处理：** 正常制定继续原有方案／类别可用性验证，只复用其已取得的攻击行动证据形成摘要，收集完成后冻结，再统一算条件权重；不新增位置预搜索或临时方案模拟。没有攻击证据时据守对 DEFEND／UTILITY 各加 6；前压只调整移动，不为不可用攻击设置无效加权；不可用动作仍不能入选，APPROACH 不再加权，基础两层比例不变。这里判断的是制定时是否取得攻击证据，开场搜索是否取得优解只决定站位，不能据此临时改公开意图。后续槽／备用沿用冻结摘要，虚拟手牌和实际预算照常校验。
- [x] **配置并保护执行承诺：** 只给 `bandit_bow` 增加 `ranged_press`、`fortress_crossbow` 增加 `ranged_hold`，保留现有标签与牌组。强化来自真实可付费行动；NORMAL 可在原类别内重新解析，CORE 不换牌；显式目标／继承／预算不变。全 WAIT 不花 AP 移动，开场后不再补移动，多敌人逐次重读真实占格。
- [x] **运行 GREEN：** Run `enemy_ranged_tendency_check`, `enemy_position_search_check`, `enemy_generic_intents_check`, `enemy_intent_schemes_check`, `enemy_inspection_check`, `enemy_intent_v2_check`, `chapter_one_enemy_check`, `chapter_two_enemy_check`。验证无牌不涨属性、不生成手牌，通道被占／对象摧毁／武器状态切换后下一次决策更新；UI 不改变预算或 RNG。对有攻击证据和无证据两类场景分别断言条件权重，不能用默认非空摘要意外激活标签。
- [x] **提交：** 检查本任务 staged diff；`git commit -m "feat(ai): add simple ranged movement fallbacks"`。

## Task 9: 完整战斗、性能对照与交付验收

**Files:** Create `tools/diagnostics/battle_template_integration_check.gd/.tscn`, `tools/diagnostics/enemy_position_search_benchmark.gd/.tscn`, `docs/superpowers/reports/2026-10-04-battle-map-templates-verification.md`; Modify only failures所归属的上述实现／诊断文件，修复后重跑受影响检查。

**Interfaces:** 集成诊断只调用前述正式接口；benchmark 的完整搜索参考实现只存在于诊断脚本，不能将其作为运行时预算耗尽的兜底。输出 `seed, template, units, expansions, legality_checks, elapsed_us, found, good, fallback_strategy, reason`。

- [x] **写集成场景：** `test_adventure_battle_restore_and_finish` 覆盖两章各一次部署→接敌→绕墙射击→破坏随机物→完成战斗及奖励，再覆盖重启恢复同图。`test_three_ranged_units_share_choke` 覆盖有混合倾向的多敌人，占格不重叠、全部移动合法、每单位每决策预算受限。
- [x] **运行针对性集成：** Run `battle_template_integration_check` 和任务 1–8 的新诊断，出现失败在所属模块补回归，不在集成脚本绕过正式逻辑。
- [x] **记录性能与质量差异：** Run `enemy_position_search_benchmark`，两模板各 64 个种子，分别 1／3／6 个远程单位；固定手牌、目标与 RNG，预热后测量。以 `03644f5` 已有的一次费用表＋完整开场候选搜索为基线，对照有限选点＋简单退路；完整参考保留相同方案评分与资源记账，仅解除诊断内的位置／展开限制；报告中位／P95 时间、展开／合法性调用数、找到合法／优质点比例、与完整搜索的评分差。硬门槛是预算及合法性，不虚构预期加速倍数，不以机器耗时决定 AI 行为。
- [x] **运行一次最终全量回归：** `sh tools/diagnostics/run_headless_checks.sh "$MYDECK_GODOT" temp/logs/battle-map-templates-final`；Expected `HEADLESS_SUITE: N passed, 0 failed`，N 使用实际统计。先用任务级检查定位问题，全部通过后不无理由重复全量运行。
- [x] **完成真实操作验收：** 运行任务 6 的真实渲染诊断并查看 24 张图；在两张地图各手动验证一次部署、地面绕路、飞越缺口、墙后不可射击、跨缺口可射击、对象摧毁开路、前压与据守。记录输入步骤和截图，1280×720 与展开详情时必须可操作；不能用 headless PASS 代替图形证据。
- [x] **写验证报告并提交：** 记录 Godot 版本、最终提交、全部命令／结果、性能样本、实际视觉检查与未通过项；`git diff --check` 后仅提交本任务实际文件，`git commit -m "test: verify chapter battle templates and bounded ai"`。交付代码审查后再决定合并，不在本计划中自动推送。

## 设计覆盖与执行交接

| 设计要求 | 实施任务 |
| --- | --- |
| 尺寸、不可达空间、永久完整遮挡、旧矩形兼容 | 1、2 |
| 飞行跨越、传送区别、推拉停止、多格占用、元素转换 | 2、3 |
| 两章模板、可摧毁随机物、通道保护、出生及回退 | 4 |
| 一次生成、快照恢复、旧 payload、侦察只读、失败保护 | 5 |
| 章节画面、结构检查、可达提示与相机 | 6 |
| 候选反查、共享路径、有限预算、合法性复用 | 7 |
| 两种条件倾向、强化选择、公开意图与通道守位 | 8 |
| 规则回归、真实操作与性能测量 | 9 |

本计划建议原生串行执行：多个任务持续修改同一地图／移动／意图接口，顺序实现便于及时处理兼容问题。也可按任务使用独立实施子代理和审查子代理；执行方式由用户在审阅本计划后选择。实施状态与验证证据见 `docs/superpowers/reports/2026-10-04-battle-map-templates-verification.md`。
