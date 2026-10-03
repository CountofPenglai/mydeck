# Unified Card Identity Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 所有正式卡牌以职业前缀固定 ID 标识，通过 `CardRegistry.get_card(id)` 取得独立对象，并统一迁移规则、奖励与存档引用。

**Architecture:** 轻量 ID 常量与显式定义索引分离；登记器负责解析和实例隔离，动态工厂负责构造无状态新牌。不保留旧路径/意图键兼容层，正式规则只消费 `card_id`；既有进度只在确认开始新冒险后按精确槽位文件替换；进入菜单不清理。

**Tech Stack:** Godot 4 / GDScript / `.tres` / JSON 存档 / 现有 headless 诊断。

**Spec:** `docs/superpowers/specs/2026-10-03-card-identity-design.md`

## Global Constraints

- ID 为 `warrior_`、`mage_`、`ranger_`、`druid_`、`warlock_`、`neutral_`、`enemy_` 加至少三位固定编号；永不重排、不复用。资源、动态定义和内嵌定义全部覆盖。
- `card_id` 是种类，不是实体、卡堆、商品或奖励候选身份；双面共用 ID，同名异效定义不得合并。
- 公开入口固定为 `CardRegistry.get_card(card_id: StringName) -> CardData`，每次取得独立新对象；未知 ID 返回 `null` 并产生可识别诊断，不提供名称/路径兜底。
- 具体牌区内已存在的卡牌继续按实体传递，不为“统一 ID”破坏区域移动、附魔状态或绑定诅咒实例。
- 不改变数值、规则、奖励池成员/顺序、初始卡组、随机消耗和物品/装备身份；不把身份逻辑放进 BattleController。
- 存档版本 7 → 8，不做旧存档兼容；新开局始终可用，确认后替换当前槽位进度及备份（含不兼容/损坏文件）；普通保存保留版本保护。
- 当前工作区实施，不自动提交或推送运行代码；执行前重新检查工作区与最新 HEAD，保留并行 UI 开发改动。

## Review Focus

1. 同 ID 副本的嵌套效果/条件资源共享导致跨牌修改：任务 1 验证可变子资源隔离，而不只比较 CardData 对象。
2. 运行时生成牌或内嵌 CardData 漏登记，同名怪物变体误合并：任务 1、2 覆盖全量工厂与定义来源。
3. 同种牌多条商品/奖励因去重而丢失领取状态：任务 3 验证两个条目同种不同实例，仅领取指定项。
4. 新开局替换边界：任务 4 验证菜单/取消不删档、确认前无覆盖、写入失败保留旧进度及暂存回滚。
5. 新对象无 resource_path 导致间接业务失败、嵌套事件卡牌引用未迁移：任务 3、4、5 以无路径副本与真实 UI/事件数据覆盖。

## 文件职责与验证命令

- `scripts/cards/card_ids.gd`：可读常量与固定编号，不加载工厂或登记器。
- `scripts/cards/card_definition_index.gd`：静态 ID → 资源地址、动态 ID 清单、登记归属及废弃编号。保持确定顺序。
- `scripts/cards/dynamic_card_factory.gd`：从章节敌人目录和德鲁伊武器抽取动态 CardData 构造；依赖效果类与 CardIds，不反向依赖 CardRegistry。
- `scripts/cards/card_registry.gd`：统一取牌、内部模板缓存、独立副本创建与登记校验。
- `docs/card_lists/card_ids.md`：完整固定编号对照表，注明静态资源/动态工厂来源和旧来源。
- 诊断脚本均配同名 `.tscn`，Godot 生成 `.uid`；失败非零退出，成功打印专用 PASS 标记。

从仓库根目录执行；Godot 沙箱限制使用获准的非沙箱运行，不将环境/解析失败当作预期 RED：

```sh
GODOT_BIN='/Users/zhengce/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot'
"$GODOT_BIN" --headless --editor --path . --quit
"$GODOT_BIN" --headless --path . tools/diagnostics/card_identity_check.tscn -- --main-menu-diagnostics
```

## Task 1: 固定编号、全量登记与 get_card

**Files:** 新建上述四个 ID/索引/工厂/登记模块、`docs/card_lists/card_ids.md`、`tools/diagnostics/card_identity_check.gd/.tscn`；修改 `scripts/cards/card_data.gd`、完整盘点出的 CardData `.tres`/内嵌资源、`scripts/enemies/chapter_one_enemy_catalog.gd`、`scripts/enemies/chapter_two_enemy_catalog.gd`、`scripts/items/effects/druid_weapon_effect.gd`。

**Interfaces:**
- 产出 `CardRegistry.get_card(card_id: StringName) -> CardData`、`get_all_ids() -> PackedStringArray`、`validate_definitions() -> PackedStringArray`（空表示通过）。
- 产出 `DynamicCardFactory.create_card(card_id: StringName) -> CardData`，只接受显式动态 ID。

- [x] 盘点所有 CardData 来源与运行时工厂；同一资源复用合并、同名异效分开。按登记归属分组、来源稳定排序，只在首次分配编号；固定清单写入对照表，后续任务不能重排。测试临时 CardData 不进入正式登记。
- [x] 写 RED：新建可加载的空接口壳后，`test_registry_completeness` 断言所有来源均有非空 ID 且独立定义不重复；`test_get_card` 断言战士冲锋 ID 可取回 CardData。
- [x] 运行 `card_identity_check`；Expected：因未登记/返回 null 的断言失败，而非解析失败。
- [x] 实现固定字段与索引，抽取动态构造入口，避免登记器→章节目录→登记器循环。业务工厂调用统一入口；同一牌的临时改动在取回副本后进行，不修改模板。
- [x] 扩展 `test_instance_isolation`：两次取同 ID 得到 `a != b`、ID 相等，修改 a 的名称/AP/效果参数/条件资源后 b 和第三次结果不变；纹理与脚本等不可变资源允许共享。绑定诅咒及运行时状态不得来自污染模板。
- [x] 扩展 `test_dynamic_and_embedded`：动态敌人、蛊蚀、所有内嵌定义都可取回；同名玩家/怪物冲锋 ID 不同；双面复制仍同 ID；未知/空 ID 为 null，诊断可识别且不让预期错误测试被当作脚本崩溃。
- [x] 运行 identity、chapter_one_enemy、chapter_two_enemy、druid_weapons 相关诊断（先核对现有场景名）；Expected：新增 PASS 标记和退出 0。保留敌人旧键到任务 2 一次性迁完，不在中间状态将两字段作为可独立配置的公开身份。

## Task 2: 规则、敌人意图与图鉴改用 ID

**Files:** 修改 `scripts/enemies/enemy_card_pool_entry.gd`、`enemy_intent_declaration.gd`、`enemy_intent_card_matcher.gd`、`enemy_behavior_rules.gd`、`enemy_core_intent_resolver.gd`、`enemy_intent_candidate_filter.gd`、`enemy_opening_movement_planner.gd`、`enemy_tactical_card_catalog.gd`、`enemy_state.gd`、两章敌人目录、`scripts/menu/card_catalog.gd`、`scripts/curses/core_curse_effect.gd`、`scripts/battle/battle_scene.gd`、`card_data.gd`；迁移引用旧字段的敌人资源及诊断。新建 `tools/diagnostics/card_identity_rules_check.gd/.tscn`。

**Interfaces:** 消费任务 1；`EnemyIntentDeclaration.card_id`、`EnemyCardPoolEntry.card_id` 代替 card_key；`EnemyIntentCardMatcher.find_in_hand(unit: BattleUnitState, card_id: StringName) -> Array[CardData]` 返回现有手牌实体。已见牌记录改为 `seen_card_ids`。

- [x] 写 `test_rename_invariance`：修改运行时卡名后，意图匹配、评分、病症识别和图鉴去重不变；`test_same_name_distinct_ids`：两个同名异 ID 手牌不能互相完成核心意图；按 ID 找到的对象必须就是手牌中的那个对象。
- [x] 运行 rules 诊断；Expected：旧按名称分派/回退至少一项断言失败。
- [x] 将规则判断与评分键改为 CardIds 常量；迁移行为池 `card:<id>`、选项索引、意图/牌池字段、已见牌集合及全部调用者。无调用的旧卡名评分函数删除，不新增兼容名称分支。
- [x] 图鉴只按 ID 去重，仍按卡名搜索/排序；既有目录不增加隐藏牌。已有集合显示从定义读名字，不缓存身份意义上的卡名。
- [x] 删除 `intent_card_key` 及正式调用链中的旧 card_key，迁移测试夹具；旧历史键只留在历史文档/测试旧样例。适配同种比较而非区域实体比较。
- [x] 运行 rules、enemy_intent_ai、enemy_intent_v2、chapter_one_enemy、chapter_two_enemy、curse_system、druid_expansion_catalog 诊断；Expected：全部退出 0 且 PASS。扫描剩余名称匹配，逐项确认仅显示/排序或测试断言。

## Task 3: 奖励、商店、事件和显示引用

**Files:** 修改 `scripts/adventure/adventure_reward_service.gd`、`adventure_session.gd`、`adventure_map_scene.gd`、相关运行数据构造点；新建 `tools/diagnostics/card_identity_adventure_check.gd/.tscn`；修改 `adventure_shop_stream_check.gd` 中旧卡牌路径夹具。

**Interfaces:** `AdventureRewardService.create_card_stack(card_id: StringName, stack_id: String, card_class: int = -1) -> CardStack`；所有卡牌候选/货物保留条目 `id`、增加 `card_id` 并停止生产卡牌 `path`。装备/物品 path 不变。

- [x] 写 RED `test_offers_use_card_id` 与 `test_pathless_card_claim`：奖励、商店、事件产出的卡牌引用可解析，无路径副本也能发奖；库存价格、生成顺序、随机状态保持预期。
- [x] 运行 adventure 诊断；Expected：现有 path 字段/加载接口断言失败。
- [x] 改卡牌生成/购买/领取/事件入口及预览调用，统一 get_card；在付钱/标记领取前完成 ID、职业和奖励资格验证；不把实际卡堆实体重新生成后替换掉。
- [x] 写并跑通 `test_two_offers_same_card`：相同 card_id 两个候选 ID，只领取选中的一项；两个库存条目分别售罄，价格不变。`test_unknown_card_no_side_effect`：未知 ID 不扣钱、不改变领取/库存状态。
- [x] 覆盖真实事件中含卡牌和装备混合候选，卡牌预览无 resource_path 也可展示，装备仍正常用路径；显示名称来自当前定义。
- [x] 运行 adventure、adventure_shop_stream、adventure_danger_event 和现有冒险 UI 诊断；Expected：全部 PASS。磁盘旧存档处置属于任务 4，不能在每个消费者加入旧路径回退。

## Task 4: 新存档与确认后替换（用户后续确认的新规则）

**Files:** `adventure_new_run_save.gd` 封装替换流程；save_store 暴露独立的 `replace_with_new_run`；lifecycle 区分开始与继续；main_menu 只提供覆盖确认。原 `adventure_obsolete_save_cleanup` 已移除。

**Interfaces:** 普通 `save_run` 保留不兼容版本保护；确认新开局后调用独立替换入口，新文件验证成功后再提交。只处理已配置的槽位文件，不递归删目录。

- [x] RED：旧版/未来版仍可开始；取消保留每个文件；打开菜单不删档。
- [x] 保留版本 8 的 card_id 往返，未知 ID 拒绝载入。
- [x] 新文件先写入并复核，主档原位保留至原子替换，其他旧文件先暂存；提交前失败恢复暂存文件，提交后删除旧备份，防止恢复上一场冒险。
- [x] GREEN：new_adventure_save、card_identity_ui、main_menu_session（真实部分写入失败）、card_identity_save、adventure_hex_save；仅操作专用测试槽位。

## Task 5: 文档、完整回归与交互验收

**Files:** 完成 `docs/card_lists/card_ids.md`，更新 `docs/card_lists/CHANGELOG.md` 与本计划；新增 `tools/diagnostics/card_identity_ui_check.gd/.tscn`；适配全量诊断中依赖旧字段/路径的夹具，不删除原行为断言。

**Interfaces:** 消费任务 1—4 的统一取牌、业务引用和旧档处置接口，不引入新的身份入口。

- [x] 写 UI 回归：通过新 ID 加载图鉴详情，奖励与商店卡牌预览，测试槽位确认覆盖、取消保留及新存档“继续游戏”；同 ID 不同实体详情修改互不污染。执行前建立现有诊断基线，区分已有失败。
- [ ] 运行无头全量：`sh tools/diagnostics/run_headless_checks.sh "$GODOT_BIN" /private/tmp/mydeck-card-identity-final`；Expected：`HEADLESS_SUITE: N passed, 0 failed`，逐个核对新增 identity/rules/adventure/save/ui PASS 标记，不预先硬编码当前用例数。
- [x] 用真实 Godot 渲染运行 `card_identity_ui_check.tscn`，覆盖 1280×720 与 1920×1080；Expected：PASS，截图检查卡名、双面、卡牌详情与继续游戏结果。无法实测的项目如实记录。
- [x] 静态扫描 `intent_card_key`、旧 card_key、卡名规则分派、卡牌 resource_path；Expected：除旧映射/旧样例及加载/显示用途外无业务身份残留。核对目录/奖励资格和初始卡组未变。
- [x] 核对固定 ID 对照表和退役规则，补充 get_card 用法、null 处理、实体与种类区别；`git diff --check` 必须通过。
- [x] 按五项 Review Focus 审查完整 diff，修复确认的问题并复跑针对诊断与全量；保留工作区，不自动提交/推送运行代码。

## 自审与执行交接

- 设计第 1—5 节由任务 1—3 覆盖；第 6 节由任务 4；校验与验收贯穿五项任务。用户追加 get_card 已纳入任务 1 的公开契约。
- 依赖顺序：任务 1 提供 ID/注册/工厂，任务 2/3 消费；任务 4 依赖任务 3 的最终引用结构；任务 5 全量验证。共享文件多，推荐本会话顺序实施，最后一次独立审查。
- 用户已选择本会话顺序实施；运行代码已落地，针对性验收通过；全量存在已复现的基线失败，详见下方记录。

## 首轮验证记录（2026-10-03，存档策略已被上述任务 4 的后续裁定取代）

- 固定登记 125 种牌：99 个静态资源仅新增 ID，26 个动态定义；无数值变更。
- 五项新诊断 identity / rules / adventure / save / ui 全部 PASS。独立审查指出的存档测试漏检已 RED→GREEN 修正：有效商品、重复奖励及真实 chaos_gate / 单卡事件均显式保存成功后重载；无效 ID 另测，重载不重复领取。
- 最终完整回归：`/private/tmp/mydeck-id-final-suite.log`，**91 通过、1 失败**。基线为 86 通过、1 失败；两次都是 `adventure_player_ui_check: Esc does not close the deck browser`，不属于本轮身份迁移。任务 5 的“全绿”门槛保持未勾选，未隐藏或放宽该诊断。
- 真实 Godot 渲染在 1280×720 和 1920×1080 PASS；核对旧档提示、双面图鉴、当前存档继续资格、实际商店与奖励名称/详情。日志 `/private/tmp/mydeck-id-final-render720.log`、`/private/tmp/mydeck-id-final-render1080.log`。截图 `/private/tmp/mydeck-card-id-cleanup.png`、`/private/tmp/mydeck-card-id-reward.png`。
- 资源导入无脚本/解析错误；`git diff --check` 通过；正式脚本没有 `intent_card_key`、旧 `card_key`、卡名规则比较、卡牌 resource_path 身份读取残留。
- 独立审查：未确认新增玩法或误删缺陷。暂缓一个轻微文案问题：旧档清理后若保留未来版本文件或删除失败，按钮正确禁用，但提示仍可能显示“可以开始新的冒险”。
- 裁定：按用户要求不兼容旧档；当前/未来/无法判版文件保留。跨职业与玩家诅咒归 neutral，退役编号不复用。不扩改既有 Esc 问题与普通保存临时文件策略。当前版本未提交/推送，保留工作区审查记录；没有清理用户真实存档，仅删除本轮专用诊断文件。

## 后续裁定：新开局不受旧档限制

用户已确认：始终允许新开局，打开菜单不删档；保留覆盖提示，确认后才清理上一场冒险的当前/旧槽位文件，无版本筛选。原审查 P3 提示矛盾随旧自动清理流程一起移除。新模块 `AdventureNewRunSave` 负责写入验证、提交与失败恢复，不扩大主菜单职责。

- 独立审查未确认替换流程的阻断问题，但指出地图入口仍沿用旧限制；已纳入相同规则，启动门先展示覆盖确认，不直接删档，RED→GREEN 记录 `/private/tmp/mydeck-new-run-map-red.log` 与 `mydeck-id-task-adventure_hex_startup.log`。
- 执行者额外发现自定义槽位默认共用全局旧槽位的隔离漏洞，已改为默认 `<槽位>_legacy` 并加入 RED→GREEN 测试。早一轮回归执行于此修复前，可能触及全局旧槽位，无法确认当时该旧文件是否存在；已明确告知用户不确定性，检查时当前主存档仍在。不能将此轮记录描述为已证明所有用户旧档未受影响。
- 主菜单的 720p/1080p 真实渲染通过，沿用既有主题；取消操作保留存档，确认警告明确说明进度与备份不可恢复。截图 `/private/tmp/mydeck-new-run-confirmation.png`。
- 新版针对性诊断通过；槽位隔离修正后的最终完整回归为 **92 通过、1 失败**，唯一失败仍为基线 `adventure_player_ui_check` 的 Esc 关闭卡组问题。日志 `/private/tmp/mydeck-new-run-final.log`；new_adventure_save、adventure_hex_startup、main_menu_session 与全部 card_identity 诊断通过。Godot 导入无脚本/解析错误，`git diff --check` 通过。未提交或推送。
