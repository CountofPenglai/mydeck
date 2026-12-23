# 德鲁伊普通牌与冲锋选点 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** 实施四张已定稿德鲁伊普通双面牌，并统一玩家战士冲锋、德鲁伊掠袭的目标与落点选择。

**Architecture:** 每张双面牌一个效果模块；共享冲锋几何与移动规则独立封装，复用已有路径、结算栈和选择接口。战斗场景按效果能力进入落点选择，战斗控制器仅负责主流程，不承担逐牌规则。

**Tech Stack:** Godot 4.7.2、GDScript、`.tres` 资源、现有 headless diagnostics。

**Spec:** [德鲁伊机制第十节](https://github.com/CountofPenglai/mydeck/blob/c551e2dbac46afbc44e1c3d89007a67b5ccd5c2a/docs/card_lists/druid_rework_mechanics.md#十普通牌补充与冲锋选点统一2026-10-03-已实现)，包括 2026-10-03 确认的 R＋1 路径上限。

## Global Constraints

- 在当前工作区实施，保留现有敌人意图文档改动；本轮不自动提交或推送。
- 仅四张已定稿普通牌及玩家冲锋。第五张元素普通牌、眩晕层数再平衡、敌人意图方案/显隐目标/近远程标签不在本轮范围。
- 暂用「蓄灵／唤流、灵击／灌魔爪、植根／循根击、逐野／掠袭」；品质普通，高于基础。四张正逆位均正常弃置，无专属法力区效果，其他来源入区时默认产法。
- 沿用双面牌、变形、武器、法力与结算栈，不绕开通用目标权限、打击触发和行动后眩晕结算。正文与详细裁定分别填写，不由文本驱动逻辑。
- 目标半径 R；路径最多 R＋1 步，不含起点，允许合法绕至目标身后。预览不改变单位或资源，确认两次选择后才支付。
- 不改初始卡组、不改敌人专用冲锋效果，不生成新美术。为新增模块职责及关键分支添加少量注释。

## Review Focus

- 预览、取消、选择中资源变化：不提前扣费，确认时重新校验，非法选择不付费（任务 1、4）。
- 绕行、已相邻、落点阻挡或远程视线：路径按步计数，移动后必须仍可合法打击（任务 1）。
- 途中地表致死或打断移动：不能把计划步数当实际步数，也不能继续远程越界打击（任务 1、4）。
- 同名不同实体、空区域、选择中卡牌离区：只移动真实可用实体，不能复制牌或凭空获得法力（任务 2）。
- 根系目标死亡、零生命伤害与全场友军：按打击前快照选择唯一分支，按结算顺序给予收益（任务 3）。

## 文件职责与接口

- 新建 `scripts/cards/charge_movement_rules.gd`（`ChargeMovementRules`）：只读目标/相邻落点/路径校验，以及通过现有路径移动接口执行冲锋；不处理 AP 或法力支付。
  - `static func get_legal_landings(context: Dictionary, target: BattleUnitState, target_radius: int) -> Array[Vector2i]`
  - `static func move_to_landing(context: Dictionary, landing: Vector2i, max_steps: int, label: String) -> Dictionary`，返回 `reached: bool`、`steps: int`；`steps` 必须是实际移动步数。
- 修改 `scripts/cards/charge_card_effect.gd`：战士距离和长冲锋加值；实现现有 `provides_landing_target_cells()` 与 `get_landing_target_cells(context, targets)` 接口。
- 修改 `scripts/battle/battle_scene.gd`：从交错猎步类型特判改为上述能力接口。`scripts/battle/battle_map_view.gd` 已消费接口，必要时仅适配高亮；保留交错猎步独有落点规则。
- 四张新牌各创建 `scripts/cards/<id>_card_effect.gd`、`resources/cards/<id>_effect.tres`、`resources/cards/<id>.tres`：`druid_spirit_reserve`、`druid_mana_claw`、`druid_root_guard`、`druid_wild_pounce`。
- `scripts/battle/battle_unit_state.gd`：只补充缺少的原子区域移动接口 `move_discard_card_to_mana(card: CardData, context: Dictionary = {}) -> bool`，复用入区通知；不存放卡牌专属规则。
- `scripts/battle/battle_controller.gd`：若路径移动结果无法报告实际步数，仅扩展通用路径移动结果/通知；保留旧布尔接口的调用契约。不得用起终点距离替代实际步数。
- 图鉴、奖励及说明：`resources/card_catalog.tres`、`resources/adventure_reward_catalog.tres`、`docs/card_lists/druid.md`、`docs/card_lists/warrior.md`、`docs/card_lists/druid_rework_mechanics.md`、`docs/card_lists/CHANGELOG.md`。

## 验证命令

以下从仓库根目录执行；Godot 使用本机已验证路径，若沙箱运行失败使用获准的非沙箱执行，不把环境失败当断言失败。

```sh
GODOT_BIN='/Users/zhengce/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot'
"$GODOT_BIN" --headless --editor --path . --quit
"$GODOT_BIN" --headless --path . tools/diagnostics/charge_landing_check.tscn -- --main-menu-diagnostics
"$GODOT_BIN" --headless --path . tools/diagnostics/druid_common_cards_check.tscn -- --main-menu-diagnostics
```

新诊断使用现有断言与非零退出规范，成功必须打印各自 `CHARGE_LANDING: PASS` / `DRUID_COMMON_CARDS: PASS`；缺失资源、解析失败不作为预期 RED。

### Task 1：通用落点交互与战士冲锋

**Files:** 上述冲锋规则、战士效果、战斗场景；`resources/cards/battle_charge.tres`；新建 `tools/diagnostics/charge_landing_check.gd` / `.tscn`；修改 `tools/diagnostics/warrior_mechanics_check.gd`。

**Interfaces:** 产出 `ChargeMovementRules` 及现有落点能力接口；消费 `BattleController.get_movement_path(unit, cell)`、`BattleTargetProjection` 的只读射程/视线计算与既有实际路径移动。

- [x] 添加失败断言：R 范围内目标的背后落点，路径 R＋1 可选、R＋2 不可选；目标超 R 不可选；相邻时当前位置可选；绕障不能穿越敌人或阻挡。
- [x] 运行诊断，确认旧版直线实现因背后/绕行落点断言失败。
- [x] 实现共享规则，目标选取不以出发点打击视线否决合法绕行，落点按武器实际射程、视线及目标权限校验。移动逐格触发表面效果；由通用移动执行返回实际步数，不从计划路径推断中断后的步数。
- [x] 战士仍为 2 AP、R＝相当于 2 AP 的移动距离＋3；实际移动超过 5 步才获得 +3。场景先验证目标再进入通用落点状态，点击落点后才调用付费打牌；取消清理待定目标。
- [x] 添加并跑通：选择取消不扣 AP、非法落点不扣 AP、预览无移动通知；途中死亡不打击、提前停止不得越界打击；交错猎步既有选择不回归。更新旧直线诊断，不能删掉原费用/加值断言。
- [x] 跑通 `charge_landing_check`、`warrior_mechanics_check`、`card_movement_check`，检查 diff；暂不提交。

### Task 2：蓄灵／唤流及真实区域移动

**Files:** `druid_spirit_reserve` 三个文件、`battle_unit_state.gd`；新建 `tools/diagnostics/druid_common_cards_check.gd` / `.tscn`。

**Interfaces:** 复用 `resolution_runner.request_zone_card_choice`、`move_hand_card_to_mana`、`move_mana_card_to_hand`；新增 `move_discard_card_to_mana` 仅在源区确有此实体时返回 true。

- [x] 在同一诊断中加入空手/弃牌、同名不同实体、选择 0/1 张、选择时实体被移走用例；先以可加载的最小资源建立 RED：护甲应为 3，逆位成功回收应回 2 法力，空选应回 0。
- [x] 实现正位先获 3 护甲，再从其他手牌与弃牌堆合计选至多 1 张入区；排除当前结算牌，不触发打出、不立即产法。
- [x] 实现逆位至多回收 1 张法力区牌，实际成功才回 2 法力；保留实体，不触发抽牌。选择由结算栈管理，不能让行动提前结束。
- [x] 跑通新增用例及 `druid_selection_check`、`druid_twin_spell_check`，核对两面均 1 AP、正常弃置与默认产法；暂不提交。

### Task 3：灵击／灌魔爪与植根／循根击

**Files:** `druid_mana_claw`、`druid_root_guard` 各三个文件；扩展 `druid_common_cards_check.gd`。

**Interfaces:** 消费现有法力支付、根系状态、武器打击及打击后结算接口；不新增持续监听。每张双面牌仅一个效果类，按既有方向上下文分支。

- [x] 添加 RED：灵击无/有法力为 4/6 智力基础伤害、至多付 1 法力；灌魔爪无/有法力为普通打击/+4。正 1 AP 范围 3，逆 2 AP 武器范围；验证支付在伤害计算前，使用现有伤害加值规则。
- [x] 实现灵击／灌魔爪，自动支付失败仍结算基础效果，不另开选择。
- [x] 添加 RED：植根不可选自身，可选其他敌我；先施根再使全场根系友方各获 2 护甲，包括已根系自身；无额外法力。
- [x] 添加 RED：循根击按打击前根系快照，已有根系则 +2 且打击后回 1 法力，击杀或伤害被吸收也回法；未有则普通打击，存活才施根，无回法。
- [x] 实现植根／循根击，正 1 AP 范围 3、逆 2 AP 武器范围，打击后的分支留在原结算栈内，两面不消费根系。
- [x] 跑通新增用例及 `druid_simple_cards_check`、`druid_rework_cards_check`，检查资源文本、普通品质与正常弃置；暂不提交。

### Task 4：逐野／掠袭与法力强化预览

**Files:** `druid_wild_pounce` 三个文件；扩展 `druid_common_cards_check.gd`、`charge_landing_check.gd`。

**Interfaces:** 消费任务 1 的 `ChargeMovementRules.get_legal_landings` / `move_to_landing` 与通用落点 UI；正位用现有区域选点能力，调用现有变形请求。

- [x] 添加 RED：正位 1 AP、可选 0 至 2 步合法移动后变形、不回法力；不能传送越障，移动不额外扣 AP，途中死亡不继续变形。
- [x] 实现正位区域预览和路径移动，起点允许代表移动 0 格。
- [x] 添加 RED：逆位 2 AP，无/有法力目标 R＝3/5、路径上限 4/6；有法力付 1 并打击 +3，无力支付仍基础打击，绝不继承战士长冲锋 +3。
- [x] 实现逆位：预览按当前可支付法力推导范围；目标、落点确认时重新校验；预览/取消不扣资源。支付值冻结在本次行动上下文，支付后不因余额变化回退成未强化范围。
- [x] 跑通预览后法力变化导致重新判定、背后落点、取消、地表打断、两面正常弃置用例；暂不提交。

### Task 5：图鉴奖励登记、文档同步与回归

**Files:** 上述两个目录资源和四份牌表/设计日志；`tools/diagnostics/druid_expansion_catalog_check.gd`、`druid_expansion_metadata_check.gd`、`druid_expansion_ui_check.gd`。

**Interfaces:** 四张顶层 `CardData` 显式登记图鉴和冒险奖励池；继续使用现有双面显示与详细裁定接口，不改初始卡组。

- [x] 先更新目录诊断，RED 应为新增卡缺少登记；断言顶层玩家牌 82、德鲁伊 21（基础 3、普通 4、稀有 8、史诗 6），逐牌验证两个显式目录均有且不重复。
- [x] 登记四张资源，核对双面费用、目标/射程、武器选择、文本与详细裁定；普通牌用现有美术，初始卡组保持原实体列表。
- [x] 同步德鲁伊/战士牌表、设计实施状态与日志；保留第五张未定稿及历史记录，删除本批“尚未实施”的当前状态，不覆盖其他待办。
- [x] 执行 `sh tools/diagnostics/run_headless_checks.sh "$GODOT_BIN" /private/tmp/mydeck-common-cards-20261003`，要求全部诊断通过并核对新增完成标记；执行 `git diff --check`。
- [x] 在可运行界面验证两段选点、取消、背后落点高亮、四张双面详情及区域选择；无法完成的交互实测如实记录，不用无头成功代替。
- [x] 对照本计划五项 Review Focus 审查完整 diff，修复确认的问题并重跑关联诊断。汇报验证结果与未提交状态；等待用户的提交/推送指令。

## 计划自审

- 四张牌均有对应任务，R＋1 与背后落点覆盖任务 1、4；目录、说明与回归覆盖任务 5。
- 共享接口先于依赖卡实施；资源预览与实际支付、目标半径与路径步数、计划路径与实际移动分别校验。
- 不实施未定稿第五张、敌人 AI 待办及眩晕数值再平衡；不自动提交推送。
- 用户已确认本会话实施。五项任务、独立审查及审查修复后的全量回归均已完成。

## 验证记录（2026-10-03）

- 基线 78 项通过；首轮全量 80 项通过，新增 UI 诊断单独通过。
- 独立审查发现并修复飞行冲锋的预览/执行不一致，以及固定范围卡牌的范围底色被武器射程错误限制；均先复现失败再修复。补充绕行实际步数增伤和冰面非致死中断覆盖。无遗留审查项。
- 修复后全量回归 **81 项通过、0 项失败**，日志 `/private/tmp/mydeck-common-reviewed-20261003`；真实渲染 UI 再次通过，日志 `/private/tmp/mydeck-common-render-reviewed.log`。
- 已运行真实 Godot OpenGL 渲染，在 1280×720、1920×1080、2560×1080 检查四张双面详情，并检查掠袭落点及蓄灵区域选择。截图位于 `/private/tmp/mydeck-*.png`，自动交互诊断通过；尚无人工长局平衡实测。
- 现有诊断进程退出时仍报告资源/RID 清理警告；与基线一致，非脚本错误。完整日志 `/private/tmp/mydeck-common-cards-20261003`。
- 未提交或推送。
