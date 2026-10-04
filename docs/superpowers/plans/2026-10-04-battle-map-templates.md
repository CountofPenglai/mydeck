# Chapter Battle Map Templates Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 接入两张章节战斗地图，使固定空间、可摧毁随机物、存档恢复、有限位置搜索及两种远程受阻倾向形成可验证的完整战斗流程。

**Architecture:** 模板编译为独立 `BattleMapData`，静态空间与动态对象、元素地表分离；正常操作与 AI 共用移动和攻击合法性。可暂停的路径搜索同时提供费用与路径前驱，AI 在确定预算内寻找满意位置，并按受阻标签选择前压或据守。战斗 payload 保存已物化的布局，恢复时直接加载。

**Tech Stack:** Godot 4.7 / GDScript / `.tres` / 现有 JSON 冒险存档 / Node＋`.tscn` 诊断。当前已确认本机 Godot 为 `4.7.2.stable.steam.ed1daf0bf`。

**Spec:** [章节战斗地图模板设计](../specs/2026-10-04-battle-map-templates-design.md)。用户已确认该设计，最新补充为有限搜索、受阻前压与据守强化。本文件仅制定实施步骤，所有复选框尚未执行。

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
- 首版为礁岸隘口 12×9、圣垒门庭 12×10；不实现镜像、旋转、拼图生成、首领新图或新一代意图方案系统。
- 执行时先检查工作区，按 using-git-worktrees 流程选择隔离位置；不覆盖已有素材改动。每项只提交本任务的实际文件，不推送或合并。

## Review Focus

1. 飞行经过缺口时失去移动资格，以及双生史莱姆的异地身体：前者停在合法落点，后者保持既有独立占格语义，不能将所有额外身体平移成刚性体。任务 2、3。
2. JSON 将坐标读成浮点、损坏／未知版本快照、开始战斗时存盘失败：整数坐标可规范化，非法快照不重抽，失败恢复事务及深渊保底／战术预演标记。任务 5。
3. 多张候选牌、多个目标与后备策略耗尽共同预算：结果为未知而非无目标，不能偷偷续费搜索或修改已公开意图。任务 7、8。
4. 军阵连续出生、拥挤区域及附加身体生成：全部单位有合法位置；不能静默丢弃敌人，也不能要求必须有飞行角色才能接战。任务 3、4、5。
5. 不规则地图在窄屏、详情展开及缩放后：墙石仍可检查、缺口不能成为落点、点击与绘制坐标一致。任务 6、9。

---

## 文件职责与任务顺序

任务顺序为 `1 → 2 → 3 → 4 → 5 → 6 → 7 → 8 → 9`。地图、寻路和 AI 共用接口较多，建议依次集成；阶段完成即可单独诊断，不等待全部实现后才检查。

| 新增文件 | 单一职责 | 所属任务 |
| --- | --- | --- |
| `scripts/battle/battle_hold_position.gd` | 防守格及其关联通道格的资源定义 | 1 |
| `scripts/battle/battle_movement_rules.gd` | 区分可经过与可落脚，组合静态空间与动态占格 | 2 |
| `scripts/battle/battle_path_search.gd` | 可暂停、可计数的加权路径搜索与前驱恢复 | 2 |
| `scripts/battle/battle_path_execution.gd` | 基础移动与卡牌路径的统一逐段执行 | 3 |
| `scripts/battle/battle_map_template.gd` | 模板元数据、静态地图与随机约束 | 4 |
| `scripts/battle/battle_map_template_catalog.gd` | 显式模板索引与适用性过滤 | 4 |
| `scripts/battle/battle_map_template_builder.gd` | 独立地图实例、固定内容与受限随机填充 | 4 |
| `scripts/battle/battle_map_template_validator.gd` | 格子、连通性、固定内容与出生容量校验 | 4 |
| `scripts/battle/battle_spawn_planner.gd` | 在真正创建单位之前安排整组出生位置 | 4 |
| `scripts/battle/battle_layout_snapshot.gd` | 战场数据与纯 JSON 字典的转换／校验 | 5 |
| `scripts/battle/battle_template_renderer.gd` | 按实际占格绘制章节地面、缺口和永久结构 | 6 |
| `scripts/enemies/enemy_position_search_config.gd` | 搜索预算与首轮调参值 | 7 |
| `scripts/enemies/enemy_spatial_decision_context.gd` | 单次正常决策的共同预算、路径表及只读结果缓存 | 7 |
| `scripts/enemies/enemy_firing_position_search.gd` | 候选生成、完整合法性检查、评分和停止原因 | 7 |
| `scripts/enemies/enemy_ranged_fallback_rules.gd` | 前压／据守候选及条件倾向修正 | 8 |

保持 `BattleController` 为编排入口；只抽取本功能需要的移动执行职责，不顺便拆分其他战斗子系统。新增诊断脚本均配同名 `.tscn`，`.gd.uid` 由 Godot 生成并随相应源码提交。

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

**Files:** Create `scripts/battle/battle_hold_position.gd`, `tools/diagnostics/battle_template_fixtures.gd`, `tools/diagnostics/battle_map_layout_check.gd/.tscn`; Modify `scripts/battle/battle_map_data.gd`, `scripts/battle/battle_targeting.gd`。

**Interfaces:**
- `BattleMapData.CellKind { FLOOR, GAP, SOLID, OUTSIDE }`；新增 `layout_rows: PackedStringArray`、`player_deployment_cells: Array[Vector2i]`、`enemy_spawn_cells: Array[Vector2i]`、`hold_positions: Array[BattleHoldPosition]`、`theme_id: StringName`。
- 新增 `get_cell_kind(cell: Vector2i) -> int`、`get_layout_cells() -> Array[Vector2i]`、`blocks_static_sight(cell: Vector2i) -> bool`、`rebuild_layout_geometry() -> void`。
- `BattleHoldPosition` 字段：`position_id: StringName`, `cell: Vector2i`, `watched_cells: Array[Vector2i]`。
- 诊断夹具 `BattleTemplateFixtures.map_from_rows(rows: PackedStringArray) -> BattleMapData`；`make_controller(rows: PackedStringArray, player_cell: Vector2i, enemy_cells: Array[Vector2i]) -> BattleController`；`set_flying(unit: BattleUnitState, enabled: bool) -> void`。夹具沿用样例角色和测试装备，不修改正式资源。

- [ ] **写 RED：** `test_cell_kinds_and_legacy` 与 `test_sight_across_gap_and_wall`。空 `layout_rows` 保留 12×9、原尺寸、原出生列；非空布局中的 `. / ~ / # / 空格` 分别为地面／缺口／结构／地图外。

```gdscript
var map := BattleTemplateFixtures.map_from_rows(PackedStringArray([".~# "]))
_check(map.is_valid_cell(Vector2i.ZERO), "floor is valid")
_check(not map.is_valid_cell(Vector2i(1, 0)), "gap is not a landing")
_check(map.get_all_cells().size() == 1, "floor enumeration")
_check(map.get_layout_cells().size() == 3, "outside excluded from layout")
_check(BattleMapData.new().get_all_cells().size() == 108, "legacy rectangle")
```

- [ ] **运行 RED：** Run `battle_map_layout_check`，确认空间分类或视线断言失败。
- [ ] **实现地图查询：** `get_all_cells()`／`is_valid_cell()` 只返回地面；`get_layout_cells()` 包含地面、缺口、结构。新布局的行列由字符串矩阵确定，部署显式列表不回退到列数；旧布局继续原有列数规则。`rebuild_layout_geometry()` 以完整布局六角多边形包络加 16 像素边距生成 origin／map_size；旧地图不调用该重算。
- [ ] **接入视线：** `has_line_of_sight()` 沿现有 `get_line()` 检查中间格：SOLID／OUTSIDE 阻挡，GAP 不阻挡，再检查动态对象。不修改几何取线算法，不让检查墙格依赖 `is_valid_cell()`。
- [ ] **运行 GREEN：** Run `battle_map_layout_check`, `hex_grid_check`, `battlefield_features_check`；增加 `test_layout_geometry_contains_every_polygon`，断言每个布局格多边形落在 map_size 内。
- [ ] **提交：** 只暂存本任务文件并检查 staged diff；`git commit -m "feat(battle): model authored battlefield space"`。

## Task 2: 共用通行规则与可暂停路径搜索

**Files:** Create `scripts/battle/battle_movement_rules.gd`, `scripts/battle/battle_path_search.gd`, `tools/diagnostics/battle_path_search_check.gd/.tscn`; Modify `scripts/battle/battle_pathfinder.gd`, `scripts/battle/battle_object_definition.gd`, `scripts/battle/battle_object_state.gd`。

**Interfaces:**
- `BattleMovementRules.can_traverse(controller: BattleController, unit: BattleUnitState, cell: Vector2i) -> bool`；`can_land(controller: BattleController, unit: BattleUnitState, cell: Vector2i) -> bool`。原地允许；额外身体仍按现有占格禁止落入，不将其整体平移。
- `BattleObjectDefinition.allows_flying_over: bool` 与 `BattleObjectState.blocks_flying() -> bool`；炸药桶／储水罐／图腾／残骸允许飞越，不稳墙柱禁止飞越。
- `BattlePathSearch.setup(start: Vector2i, neighbors: Callable, step_cost: Callable, may_expand: Callable) -> void`；`advance(max_expansions: int, max_cost: int = -1, goal: Vector2i = BattleHexGrid.INVALID_CELL) -> int` 返回本次实际展开数；`has_settled(cell: Vector2i) -> bool`、`cost_to(cell: Vector2i) -> int`（未知为 -1）、`path_to(cell: Vector2i) -> Array[Vector2i]`、`settled_cells() -> Array[Vector2i]`、`is_exhausted() -> bool`。
- `BattlePathfinder.create_search(map_data: BattleMapData, surfaces: BattleSurfaceState, start: Vector2i, is_clear: Callable, ignore_elemental_surface_penalties: bool = false, count_steps_only: bool = false, flying: bool = false) -> BattlePathSearch`。已有 `find_path`／`find_reachable_costs`／`get_path_cost` 保留参数次序，仅末尾增加 `flying: bool = false`，由新内核实现。

- [ ] **写 RED：** `test_pause_resume_matches_full_search`、`test_weighted_detour`、`test_flying_gap_and_pillar`。加权夹具让三步浅水路线比四步地面路线更贵；同一搜索分批推进与完整搜索的已确定费用／前驱一致。

```gdscript
var expanded := search.advance(2)
_check(expanded <= 2, "strict expansion budget")
_check(search.cost_to(unvisited_cell) == -1, "unknown is not unreachable")
_check(search.path_to(unvisited_cell).is_empty(), "no speculative path")
```

- [ ] **运行 RED：** Run `battle_path_search_check`，确认暂停、加权或跨越断言失败。
- [ ] **实现确定性 Dijkstra：** frontier 按累计代价、row、column 排序；只对已经取出的最小代价格标记 settled，保留前驱。`max_cost` 以上的 frontier 保留以供继续搜索；达到本次预算不清空 frontier。步行遵循地表代价和停止规则，飞行每边代价 1、忽略地表代价和停止规则，经过 GAP 但不能以 GAP 为最终落点。
- [ ] **实现通行适配：** 飞行允许经过单位与低障碍，禁止经过 SOLID／OUTSIDE／高墙柱；步行只经过空的 FLOOR。路径包装器验证起止为地面，完整可达查询只导出可落脚格；几何中间点由专用通行规则检查。
- [ ] **运行 GREEN：** Run `battle_path_search_check`, `battle_movement_action_check`, `movement_preview_check`；`test_stopped_tile_is_terminal` 验证冰面停止、地表保护与免费限步移动仍遵守既有规则。
- [ ] **提交：** 检查本任务 staged diff；`git commit -m "feat(battle): share resumable movement search"`。

## Task 3: 将普通移动、位移与地表生成接入空间规则

**Files:** Create `scripts/battle/battle_path_execution.gd`, `tools/diagnostics/battle_template_movement_check.gd/.tscn`; Modify `scripts/battle/battle_controller.gd`, `scripts/battle/battle_card_path_movement.gd`, `scripts/battle/battle_targeting.gd`, `scripts/battle/battle_unit_state.gd`, `scripts/battle/battle_surface_state.gd`, `scripts/cards/charge_movement_rules.gd`, `scripts/cards/druid_wild_pounce_card_effect.gd`, `scripts/cards/druid_wild_wander_card_effect.gd`, `scripts/cards/ranger_shadow_passage_card_effect.gd`, `scripts/cards/ranger_cross_hunt_step_card_effect.gd`, `scripts/cards/monster_card_effect.gd`, `scripts/cards/curse_industry_card_effect.gd`, `scripts/enemies/chapter_two_enemy_rules.gd`, `scripts/items/effects/druid_weapon_effect.gd`。

**Interfaces:**
- `BattlePathExecution.execute(controller: BattleController, unit: BattleUnitState, path: Array[Vector2i], card_movement: bool, label: String) -> Dictionary` 返回 `{started: bool, reached: bool, steps: int}`；不支付 AP，沿用各调用方既有支付与通知时机。
- `BattleController.get_movement_path()`／`_get_movement_path_costs()` 使用任务 2 的内核与通行回调；`BattleCardPathMovement.execute()` 成为上述执行器的薄适配。
- 普通推拉保持逐地面格停止；`apply_card_movement_to_cell()` 是经验证的落点型位移入口，保留现有传送语义。`apply_movement_effect()` 的有路径移动不能再只截取直线末端后直接落地。

- [ ] **写 RED：** `test_walk_fly_charge_agree_with_preview`、`test_flight_interruption_keeps_legal_cell`、`test_teleport_does_not_become_walk`、`test_independent_slime_body`。为 `.~~.` 走廊添加测试移动资格回调：跨越开始前失效则留在起点；可连续跨越时最终位于末端地面，任何效果回调看到的稳定占格都不是 GAP。
- [ ] **运行 RED：** Run `battle_template_movement_check`，确认原直线飞行／路径执行或新边界断言失败。
- [ ] **统一物理执行：** 全部路径先校验。飞越连续不可落脚中间格（GAP、单位、低障碍）视为到下一个合法落点的一段，距离含每条边；跨段前复核路径和落点，逻辑占格一次提交到该落点，不在空中格触发地表／站位回调。段间失效就停在上一合法落点。保留原 AP 扣除、移动完成和敌方移动通知次数，卡牌限步按真实经过边数计算。
- [ ] **接入其他移动与生成：** 普通推拉遇 GAP／SOLID 停止；现有传送只检查合法落点与卡牌自身条件。审计 Files 中直接 `set_hex_cell()` 的诅咒位移和圣骑合体，保留各自既有移动性质；合体仍按既有顺序释放圣像占格。`set_hex_cell()` 拒绝非 FLOOR 目的地，保留显式 INVALID 清除状态的用途；调用者须先验证，不把被拒绝的移动当成成功。元素／地形／召唤／陷阱／残骸只生成在 FLOOR；不可改写永久空间。
- [ ] **保护多格语义：** `get_occupied_cells()` 的史莱姆额外身体是独立位置，不随主身体平移。出生及召唤必须对所有实际新增占格验证，不能因地图变化把额外身体放入 GAP／SOLID。
- [ ] **运行 GREEN：** Run `battle_template_movement_check`, `card_movement_check`, `charge_landing_check`, `druid_wild_wander_check`, `druid_weapons_check`, `ranger_traps_check`, `chapter_two_enemy_check`, `battlefield_features_check`；新增断言 `all(stable_occupied_cells are FLOOR)`、`preview_ap == actual_ap_spent`、`notification_count == 1`，并验证渊鳞改地形后结构／缺口不变。
- [ ] **提交：** 检查本任务 staged diff；`git commit -m "feat(battle): enforce layout rules across movement effects"`。

## Task 4: 两张模板、受限随机生成与整组出生验证

**Files:** Create `scripts/battle/battle_map_template.gd`, `scripts/battle/battle_map_template_catalog.gd`, `scripts/battle/battle_map_template_builder.gd`, `scripts/battle/battle_map_template_validator.gd`, `scripts/battle/battle_spawn_planner.gd`, `resources/battle/templates/reef_pass.tres`, `resources/battle/templates/bastion_gate.tres`, `resources/battle/templates/compatibility_field.tres`, `tools/diagnostics/battle_template_generation_check.gd/.tscn`; Modify `scripts/battle/battlefield_feature_generator.gd`, `scripts/battle/battle_scenario.gd`, `scripts/battle/battle_controller.gd`。

**Interfaces:**
- `BattleMapTemplate` 字段：`template_id: StringName`, `display_name: String`, `version: int = 1`, `chapter: int`, `allowed_tiers: PackedInt32Array`, `excluded_enemy_archetypes: PackedStringArray`, `authored_map: BattleMapData`, `terrain_candidates/object_candidates/protected_cells: Array[Vector2i]`, `terrain_budget: Vector2i`, `object_budget: Vector2i`。首轮预算仍为地表 5–8、对象 3–5，总预算 8–12；不强行填满不足的候选区域。
- `BattleMapTemplateCatalog.get_template(id: StringName) -> BattleMapTemplate`；`select(chapter: int, tier: int, enemy_archetypes: Array, seed: int) -> BattleMapTemplate`，显式索引以支持导出，不在运行时扫描目录。
- `BattleMapTemplateBuilder.build(template: BattleMapTemplate, feature_seed: int, force_abyss: bool) -> BattleMapData`，失败为 null。`BattlefieldFeatureGenerator.populate_template(template: BattleMapTemplate, map_data: BattleMapData, seed: int, force_abyss: bool) -> void` 只修改独立 map_data 的 authored 数组；保留原 `generate()` 为版本 1 算法。
- `BattleMapTemplateValidator.validate(template: BattleMapTemplate, map_data: BattleMapData) -> PackedStringArray`；`BattleSpawnPlanner.plan(map_data: BattleMapData, enemies: Array[EnemyState], seed: int) -> Dictionary` 返回 `{ok: bool, cells: Array[Vector2i], errors: PackedStringArray}`，顺序对应敌人数组。`BattleScenario.authored_enemy_spawn_cells: Array[Vector2i]` 承接结果。

- [ ] **写 RED：** `test_template_dimensions_and_connectivity`、`test_seed_repeatability`、`test_random_blockers_are_destructible`、`test_full_roster_or_failure`；无模板资源时以命名断言失败。
- [ ] **运行 RED：** Run `battle_template_generation_check`。
- [ ] **建立明确布局：** 使用下列字符串，不自动旋转；行从 0 开始，空格属于 OUTSIDE。两份草图已按当前奇偶行六角邻接做过规划期连通性检查，分别有 80／98 个 FLOOR，仍需实现后的 Godot 诊断确认。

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

- [ ] **实现构建与随机约束：** 深复制 authored_map，按任务 1 重建新图几何；使用派生种子 `battlefield_template`／`battlefield_features_v2`／`battlefield_spawns_v2`，不消耗敌人牌组或 controller 的 RNG。随机池只含可破坏对象；固定地形／元素不可覆盖。强制深渊保底在允许的地表候选格中至少放置 1 格，模板不具备候选则判配置无效，不绕过保底。
- [ ] **实现验证与出生：** 检查行宽／字符、所有引用格类别、部署区交叠、固定内容冲突、地面连通、随机物后的必要路线。出生规划沿用军事单位相邻倾向与圣像配对，预留整组位置后一次性创建；容量不足返回失败。版本 2 controller 使用预定格，不调用随机出生补救；版本 1 保持旧 RNG 调用顺序。
- [ ] **运行 GREEN：** Run `battle_template_generation_check`, `battlefield_features_check`, `chapter_one_enemy_check`, `chapter_two_enemy_check`。以种子 0–63 覆盖两图及两章非首领敌群，断言固定格签名不变、每个生成对象 `destructible == true`、所有敌人数量相等、至少一条无需飞行或摧毁物体的接敌路线；第 65 个故意超容量阵容必须返回错误而非减少敌人。
- [ ] **提交：** 检查本任务 staged diff；`git commit -m "feat(battle): author chapter templates and constrained features"`。

## Task 5: 布局快照、旧战斗恢复与失败原子性

**Files:** Create `scripts/battle/battle_layout_snapshot.gd`, `tools/diagnostics/battle_template_save_check.gd/.tscn`; Modify `scripts/adventure/adventure_battle_setup_service.gd`, `scripts/adventure/adventure_battle_scenario_builder.gd`, `scripts/adventure/adventure_save_schema.gd`, `scripts/adventure/adventure_session.gd`, `scripts/adventure/adventure_encounter_preview_service.gd`, `scripts/battle/battle_controller.gd`。

**Interfaces:**
- `BattleLayoutSnapshot.encode(map_data: BattleMapData, template_id: StringName, template_version: int, enemy_cells: Array[Vector2i]) -> Dictionary`；`validate(data: Dictionary) -> PackedStringArray`；`decode(data: Dictionary) -> BattleMapData`（无效返回 null）；`decode_enemy_cells(data: Dictionary) -> Array[Vector2i]`。
- `battlefield_generation_version = 2` 与 `battlefield_layout` 字典；外层另保存已派生的 `battlefield_template_seed`、`battlefield_feature_seed`、`battlefield_spawn_seed`，用于复现与诊断，恢复不再用它们重抽。字典固定字段：`version=1`, `template_id`, `template_version`, `layout_rows`, `hex_size`, `grid_origin:[x,y]`, `map_size:[x,y]`, `theme_id`, `player_cells`, `enemy_zone_cells`, `enemy_cells`, `terrain_cells:[{cell:[x,y],terrain:int}]`, `element_cells:[{cell:[x,y],element:int}]`, `object_placements:[{cell:[x,y],kind:int,fall_direction:[q,r]}]`, `hold_positions:[{id,cell,watched_cells}]`。所有数组顺序稳定，无 Resource／Vector2i 对象进入 JSON。
- `AdventureBattleSetupService.try_create_payload(run: PartyRunState, room: AdventureRoomState, tier: int, extra: Dictionary = {}) -> Dictionary` 返回 `{ok: bool, payload: Dictionary, errors: PackedStringArray}`。已有 `create_payload()` 保留为兼容适配，成功返回 payload、失败返回空字典；会话改用 try 入口取得具体错误，不能为取得错误重复构建。`AdventureSessionService._prepare_battle_transaction(...) -> bool` 替换原 void，并更新所有调用点。

- [ ] **写 RED：** `test_json_roundtrip_layout`、`test_legacy_payload_v1`、`test_unknown_snapshot_no_reroll`、`test_failed_start_restores_flags`。关键断言：

```gdscript
var restored := BattleLayoutSnapshot.decode(JSON.parse_string(JSON.stringify(snapshot)))
_check(layout_signature(restored) == layout_signature(original), "exact saved layout")
_check(flags_after_failed_start == flags_before, "pity and rehearsal rolled back")
_check(pending_after_failed_start == pending_before, "transaction preserved")
```

- [ ] **运行 RED：** Run `battle_template_save_check`。
- [ ] **接入新建与恢复：** 非首领新战斗构建任务 4 布局／出生表后保存快照，scenario 设置 `generate_battlefield_features = false`；controller 只加载 terrain／elements／objects 一次。快照保存本场初始布局，沿用现有“从本场开始”恢复，不扩展回合中存档。恢复版本 2 只 decode，不调用目录选择／随机生成；模板已删除但物化快照有效仍可恢复，未知 theme 使用安全默认外观，不重抽几何。无版本或版本 1 继续现有代码；首领保持版本 1。未锁定的侦察 payload 只构建敌人预览，不生成新图。
- [ ] **实现严格快照校验：** 接受 JSON 中数值上为整数的坐标，拒绝分数坐标、未知 enum、重复／越界格、相交出生区、错误行宽、尺寸超 64×64、未知快照版本；decode 不部分加载。固定几何无效时在首次创建选择并保存兼容回退；随机填充无效先退至固定布局。已保存快照损坏或未知版本进入现有损坏／不支持恢复流程，不随机修复。
- [ ] **保证开始战斗事务：** 在 `_prepare_battle_transaction` 保存原 pending／scenario／adventure_flags，只有成功构建且 `_save_only()` 成功才进入战斗；失败还原深渊保底、战术预演、pending 与 scenario，显示具体构建错误。更新普通战斗、事件战斗及首次进入房间的全部调用者，失败不继续切场景。恢复错误不覆盖原存档。
- [ ] **运行 GREEN：** Run `battle_template_save_check`, `adventure_hex_save_check`, `adventure_encounter_content_check`, `adventure_encounter_preview_check`, `adventure_hex_session_check`, `main_menu_return_check`。额外断言读档前后敌人牌组种子／布局／危险分配一致，反复侦察不更改 flags 和种子，版本 1 未新增 RNG 消耗；模拟存盘失败而非操作真实用户存档。
- [ ] **提交：** 检查本任务 staged diff；`git commit -m "feat(adventure): persist compiled battle layouts"`。

## Task 6: 地图绘制、检查提示与不同尺寸适配

**Files:** Create `scripts/battle/battle_template_renderer.gd`, `tools/diagnostics/battle_template_view_check.gd/.tscn`, `tools/diagnostics/battle_template_visual_check.gd/.tscn`; Modify `scripts/battle/battle_map_view.gd`, `scripts/battle/battle_scene.gd`, `scripts/battle/battle_controller.gd`, `scripts/battle/ui/movement_contours.gd`, `tools/diagnostics/battle_map_navigation_check.gd`, `tools/diagnostics/battle_map_info_check.gd`。

**Interfaces:** `BattleTemplateRenderer.draw_base(canvas: CanvasItem, map_data: BattleMapData) -> void` 和 `draw_structures(canvas: CanvasItem, map_data: BattleMapData) -> void`；`get_cell_detail_text()` 扩展到布局格，OUTSIDE 仍返回空字符串。模板 renderer 使用原生六角几何和按 theme 配置的低对比材质／笔触色块，先完成可玩的正式规则展示，不在本轮实现计划中强制生成整张背景插画。

- [ ] **写 RED：** `test_gap_tooltip_not_landing`、`test_permanent_structure_no_health_bar`、`test_scaled_click_roundtrip`、`test_fit_bounds_with_detail_open`。墙石／缺口可悬停检查；移动、部署与卡牌落点只使用 FLOOR。
- [ ] **运行 RED：** Run `battle_template_view_check`。
- [ ] **实现分层绘制：** 背景与 FLOOR 网格 → 固定地形／元素 → 永久结构及缺口边缘 → 动态对象 → 移动／攻击提示 → 单位。结构几何使用实际格多边形，避免底图暗示不存在的阻挡；连续墙共享边，保持单位与提示层最清晰。reef 用灰绿湿石和暗水，bastion 用灰石／炭灰工事与克制暖色裂隙，沿用 MyDeck 技能规范。
- [ ] **实现交互与文案：** 永久结构显示“永久掩体：阻挡移动、跨越与视线”；缺口显示“裂缝／缺口：不能停留，具备跨越能力时可以经过，不阻挡视线”；动态对象追加“可跨越／不可跨越”。永久结构不加入目标列表／血条。飞行路径穿缺口的段可显示，但 AP 可达轮廓不填充缺口为落点。
- [ ] **运行 GREEN：** Run `battle_template_view_check`, `battle_map_navigation_check`, `battle_map_info_check`, `movement_contours_check`, `movement_preview_check`。旧矩形相机断言保留；新模板改用真实布局极值，不能继续把矩形四角作为全部可交互格。
- [ ] **真实渲染检查：** `"$MYDECK_GODOT" --path . tools/diagnostics/battle_template_visual_check.tscn -- --main-menu-diagnostics`。生成两图在 1280×720、1920×1080、2560×1080 下的部署、墙体检查、飞行预览、详情打开四类状态，共 24 张图到 `docs/superpowers/reports/battle-map-templates/`；逐图检查遮挡、点击与布局。headless 运行本诊断必须明确失败，不能伪造视觉通过。
- [ ] **提交：** 检查本任务 staged diff；`git commit -m "feat(ui): render and inspect tactical map layouts"`。

## Task 7: 有限射击点搜索与重复寻路消除

**Files:** Create `scripts/enemies/enemy_position_search_config.gd`, `scripts/enemies/enemy_spatial_decision_context.gd`, `scripts/enemies/enemy_firing_position_search.gd`, `tools/diagnostics/enemy_position_search_check.gd/.tscn`; Modify `scripts/enemies/enemy_opening_movement_planner.gd`, `scripts/enemies/enemy_intent_candidate_filter.gd`, `scripts/enemies/enemy_declaration_planner.gd`, `scripts/enemies/enemy_ai_profile.gd`。

**Interfaces:**
- `EnemyAIProfile.position_search: EnemyPositionSearchConfig`；默认配置 `max_reference_targets=3`, `max_generated_candidates=24`, `max_legality_checks=12`, `max_path_expansions=64`, `fallback_legality_reserve=3`, `fallback_expansion_reserve=16`, `good_enough_score=8`, `legal_shot_score=12`, `movement_weight=1.5`, `range_weight=2`, `adjacency_weight=3`。这些是首轮测试配置，集中定义，不分散硬编码。
- `EnemySpatialDecisionContext.create(controller: BattleController, unit: BattleUnitState, decision_serial: int, config: EnemyPositionSearchConfig) -> EnemySpatialDecisionContext`；持有一次任务 2 搜索、目标池和计数。`remaining_legality(fallback: bool = false) -> int`、`remaining_expansions(fallback: bool = false) -> int`、`record_candidate() -> bool`（预算不足返回 false）、`record_legality() -> void`、`advance_navigation(goal: Vector2i, fallback: bool = false) -> void`、`stats() -> Dictionary`。
- `EnemyFiringPositionSearch.find(context: EnemySpatialDecisionContext, card: CardData, declaration: EnemyIntentDeclaration, move_ap_budget: int) -> Dictionary`；card=null 表示普通攻击。固定结果键：`found`, `good`, `cell`, `target`（运行时引用）, `target_kind`（unit／object）, `target_id`, `score`, `move_ap`, `path`, `budget_exhausted`, `exhaustive`, `reason`；缓存目标身份包含 kind，避免单位 ID 与陷阱 ID 相撞。`reason` 为 `good_enough / budget_exhausted / candidates_exhausted / no_movement_budget`。
- `EnemyIntentCandidateFilter` 的现有 context 增加 `spatial`；`EnemyDeclarationPlanner.build()` 创建一次共同 context 并传给各 `_choose()`，不得逐牌重建。执行回合的开场移动创建一次新的实时 context；UI 只读已有结果，不调用创建或推进。

- [ ] **写 RED：** `test_bounded_search_counts`、`test_blocked_nearest_candidate`、`test_shared_budget_across_cards`、`test_candidate_origin_matches_real_attack`、`test_unknown_is_not_no_target`。一次 decision 搜索 5 张牌、3 个目标并保留后备预算后仍满足：

```gdscript
_check(ctx.stats().legality_checks <= 12, "shared legality budget")
_check(ctx.stats().path_expansions <= 64, "shared path budget")
_check(ctx.stats().generated_candidates <= 24, "bounded candidate generation")
_check(not result.exhaustive if result.budget_exhausted else true, "unknown preserved")
_check(before == [unit.cell, unit.current_ap, controller.rng.state], "read-only search")
```

- [ ] **运行 RED：** Run `enemy_position_search_check`。
- [ ] **实现候选顺序与合法性复用：** 首先原地；随后从每个参考目标面向射手一侧的射程边缘格开始，以固定六角环顺序渐进枚举其他侧面。每个新格在过滤前调用 `record_candidate()`，包括越界／重复格，避免零次射线却遍历全图；该上限专管射击候选，退路另受最多 3 个防守位及已知邻格限制，仍共享射线／路径总预算。按几何距离下界／偏好维护小候选队列，按需推进共享路径搜索，不先全图遍历／排序。特殊范围无法保守裁剪时保留有界其他候选。显式／继承目标不受参考目标截取替换，仍计入完整校验预算。
- [ ] **实现费用、评分和停止：** 使用已经 settled 的路径费用计算实际移动 AP。候选完整合法性调用现有普通攻击／卡牌投影接口。首轮满意评分采用 `12 - 1.5*move_ap - 2*preferred_range_distance - 3*adjacent_hostiles - landing_damage`，达到 8 提前结束；`landing_damage` 从已有地形／保护／飞行规则读取，不模拟未来回合；默认 preferred range 沿用 AI profile，未配置时取 1 到本次有效射程。保留最高分已验证候选，未验证格不用于扣费。按正常 decision_serial 轮换同分候选起点，不能由 UI 推进。
- [ ] **接入制定与开场移动：** 去掉候选循环内的逐格 `get_movement_path()`；只从共享前驱恢复最终路径。制定时只允许“当前已合法／搜索已确认有机会”的行动取得可执行证据；预算耗尽未找到者可不被选入本轮方案，但原因记录为 search_unknown，不能写为已公开意图失败。SELF／非空间型功能行动继续原规则，不因射击搜索预算耗尽被禁用。缓存仅活于本次只读决策，结果键包括卡牌实体或普通攻击、装备槽、目标约束及移动 AP 预算；执行时状态变化后重建，不能复用此前位置／武器／地表结果。此次只限制射击位置／移动机会搜索，不重写所有范围法术枚举。
- [ ] **运行 GREEN：** Run `enemy_position_search_check`, `enemy_intent_v2_check`, `enemy_intent_ai_check`, `card_identity_rules_check`。检查墙后近点失败时预算内仍可发现侧点；特殊射程、多格目标、隐蔽、原地合法但无法移动均遵循原校验。未标新倾向敌人使用同一有限搜索，但不强加后备性格。
- [ ] **提交：** 检查本任务 staged diff；`git commit -m "perf(ai): bound firing position search and reuse paths"`。

## Task 8: 受阻前压／据守强化与首批敌人配置

**Files:** Create `scripts/enemies/enemy_ranged_fallback_rules.gd`, `tools/diagnostics/enemy_ranged_tendency_check.gd/.tscn`; Modify `scripts/enemies/enemy_tendency_rules.gd`, `scripts/enemies/enemy_position_search_config.gd`, `scripts/enemies/enemy_opening_movement_planner.gd`, `scripts/enemies/enemy_declaration_planner.gd`, `scripts/enemies/chapter_one_enemy_catalog.gd`, `scripts/enemies/chapter_two_enemy_catalog.gd`。

**Interfaces:**
- 新标签 `ranged_press`／`ranged_hold`，活动配置互斥，仍要求一种基础风格；中文标签“受阻前压”／“据守强化”。
- `EnemyRangedFallbackRules.choose(context: EnemySpatialDecisionContext, shot_result: Dictionary, move_ap_budget: int) -> Dictionary` 返回与任务 7 相同的落点／费用／路径字段，额外 `strategy: StringName`；`intent_modifier(unit: BattleUnitState, category: int, shot_result: Dictionary) -> float` 只读修正。
- `EnemyTendencyRules.intent_modifier(...)` 末尾增加 `spatial_summary: Dictionary = {}` 兼容参数；常规调用默认无新修正。首次实装目录只给 `bandit_bow` 加 `ranged_press`、`fortress_crossbow` 加 `ranged_hold`；其他敌人及牌组配方不变。

- [ ] **写 RED：** `test_fallback_tags_mutually_exclusive`、`test_press_vs_hold_same_battle`、`test_buff_requires_real_card`、`test_public_attack_not_replaced`、`test_hold_positions_not_shared`。同一张遮挡图、同样预算下，前压单位向目标方向的已知路径前进，据守单位保持或前往关联通道的防守位；路径／占格必须合法。
- [ ] **运行 RED：** Run `enemy_ranged_tendency_check`。
- [ ] **实现有限退路：** 使用任务 7 预留的 3 次合法性／16 次路径展开额度，不能重置总预算。前压在已知可达格和少量扩展路线中优先减小接敌距离，接受无立即射线的落点。首轮分数为 `2*接敌距离进展 - 1.5*move_ap - 0.75*adjacent_hostiles - landing_damage`，其中绕行进展采用已找到通路的前驱信息；未找到通路时只评估已验证格，不新增无界路线搜索。无合法路径则原地。没有标签则保留当前距离偏好的保守移动。
- [ ] **实现据守与制定偏好：** 按距离先选最多 3 个模板防守格，检查占格、可达及关联通道视线；分数为 `4*能控制关联通道 + 2*保留当前守位 - 1.5*move_ap - 3*adjacent_hostiles - landing_damage`，同分优先留原地，再按 position_id。无锚点仅考察原地与已知邻近格。正常制定意图、且未找到优质射点时，前压为 APPROACH 加 4／ATTACK 加 1；据守为 DEFEND、UTILITY 各加 6／APPROACH 减 4。将 `press_progress_weight=2`, `press_adjacency_weight=0.75`, `hold_control_bonus=4`, `hold_stay_bonus=2`, `hold_candidate_limit=3` 和分类修正字典 `press_intent_modifiers`／`hold_intent_modifiers` 加入测试配置；可用性仍先于权重，不能凭标签添加卡牌或增益。
- [ ] **保护执行承诺：** 标签只能影响尚未执行的开场移动和正常制定时的权重。执行器继续已有公开牌、目标与 AP 规则，不在受阻时重新制定；保留普通可用射点与退路比较，不能机械放弃明显更优攻击。多名单位只在真实执行后占位，后行动者重新检查，禁止共享陈旧可达结果。
- [ ] **运行 GREEN：** Run `enemy_ranged_tendency_check`, `enemy_position_search_check`, `enemy_intent_v2_check`, `chapter_one_enemy_check`, `chapter_two_enemy_check`。验证目录只有两项新增标签；没有强化牌时不涨属性、不生成手牌；通道被占／掩体摧毁／恢复好射点后行为能更新；UI 查询不变更偏好触发状态。
- [ ] **提交：** 检查本任务 staged diff；`git commit -m "feat(ai): add ranged pressure and hold tendencies"`。

## Task 9: 完整战斗、性能对照与交付验收

**Files:** Create `tools/diagnostics/battle_template_integration_check.gd/.tscn`, `tools/diagnostics/enemy_position_search_benchmark.gd/.tscn`, `docs/superpowers/reports/2026-10-04-battle-map-templates-verification.md`; Modify only failures所归属的上述实现／诊断文件，修复后重跑受影响检查。

**Interfaces:** 集成诊断只调用前述正式接口；benchmark 的完整搜索参考实现只存在于诊断脚本，不能将其作为运行时预算耗尽的兜底。输出 `seed, template, units, expansions, legality_checks, elapsed_us, found, good, reason`。

- [ ] **写集成场景：** `test_adventure_battle_restore_and_finish` 覆盖两章各一次部署→接敌→绕墙射击→破坏随机物→完成战斗及奖励，再覆盖重启恢复同图。`test_three_ranged_units_share_choke` 覆盖有混合倾向的多敌人，占格不重叠、全部移动合法、每单位每决策预算受限。
- [ ] **运行针对性集成：** Run `battle_template_integration_check` 和任务 1–8 的新诊断，出现失败在所属模块补回归，不在集成脚本绕过正式逻辑。
- [ ] **记录性能与质量差异：** Run `enemy_position_search_benchmark`，两模板各 64 个种子，分别 1／3／6 个远程单位；固定手牌、目标与 RNG，预热后测量。对照旧逐候选寻路、一次费用表的完整候选搜索、有限搜索；报告中位／P95 时间、展开／合法性调用数、找到合法／优质点比例、与完整搜索的评分差。硬门槛是预算及合法性，不虚构预期加速倍数，不以机器耗时决定 AI 行为。
- [ ] **运行一次最终全量回归：** `sh tools/diagnostics/run_headless_checks.sh "$MYDECK_GODOT" temp/logs/battle-map-templates-final`；Expected `HEADLESS_SUITE: N passed, 0 failed`，N 使用实际统计。先用任务级检查定位问题，全部通过后不无理由重复全量运行。
- [ ] **完成真实操作验收：** 运行任务 6 的真实渲染诊断并查看 24 张图；在两张地图各手动验证一次部署、地面绕路、飞越缺口、墙后不可射击、跨缺口可射击、对象摧毁开路、前压与据守。记录输入步骤和截图，1280×720 与展开详情时必须可操作；不能用 headless PASS 代替图形证据。
- [ ] **写验证报告并提交：** 记录 Godot 版本、最终提交、全部命令／结果、性能样本、实际视觉检查与未通过项；`git diff --check` 后仅提交本任务实际文件，`git commit -m "test: verify chapter battle templates and bounded ai"`。交付代码审查后再决定合并，不在本计划中自动推送。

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

本计划建议原生串行执行：多个任务持续修改同一地图／移动／意图接口，顺序实现便于及时处理兼容问题。也可按任务使用独立实施子代理和审查子代理；执行方式由用户在审阅本计划后选择。本轮只制定计划，未实施上述步骤，也未声称任何产品诊断已通过。
