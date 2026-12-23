# 战士架势、终势与结算结构重做实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use `superpowers:executing-plans` to implement this plan task-by-task. Only if the user chooses delegated execution, use `superpowers:subagent-driven-development`. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 落地已确认的触发批次、延后死亡与独立抽牌阶段，并完整实现战士架势／终势、4张卡牌、7套武器和鱼人冠军迁移。

**Architecture:** 外层保留行动帧与完成屏障，内部由触发树记录因果、由批次决定同一时点的执行顺序。死亡、回合阶段、架势／终势、装备主动能力分别封装；卡牌、装备与敌人只组合共享规则，`BattleController`负责主流程接线。按依赖顺序推进，不同时维护两套新旧规则。

**Tech Stack:** Godot 4、GDScript、`.tres`资源及现有`tools/diagnostics/*.tscn`行为诊断。

**Spec:** [战士架势、终势与卡牌／武器重做](https://github.com/CountofPenglai/mydeck/blob/c551e2dbac46afbc44e1c3d89007a67b5ccd5c2a/docs/card_lists/warrior_stance_rework.md)，包含2026-11-14确认的结算结构与7组实施裁定；本计划不重新决定玩法。

**Status:** 11项任务已顺序实施，三名Terra智能体完成审查，发现的问题已修复并复核；33项相关诊断通过。未运行全量测试；2026-11-17用户授权沿用相关模块测试直接提交推送。实际验证记录见文末。

## Global Constraints

- 先完整读取项目`AGENTS.md`与`.agents/skills/mydeck-programming/SKILL.md`。当前阶段不做旧版本兼容，不把旧势转换为架势，不为旧逻辑保留隐藏分支。
- 不实施消耗品、祭坛、诅咒成长、连击里程碑等其他待办；不新增玩家卡牌数量或改变卡牌ID。
- `BattleController`不新增卡名／武器名判断或具体武器计数；所有新模块注释说明职责，关键分支说明时点、资格快照与失败原因。
- 终势在确认和支付成功后锁定；全行动及其派生、死亡链完成后结束架势。0 AP行动也必须走完成边界。
- 同批次按数值优先级降序、稳定效果名称升序、同名收集顺序排列；默认正面300、负面200、地表100。正文有序步骤不能被优先级重排。
- 斩铁按独立打击计数，双持两段算一次；铁誓按完整攻击行动一次。不得用“打出攻击牌”替代实际武器打击事件。
- 启动预览、AI、合法性检查只读；执行时重验目标、装备、AP与状态；取消选择不扣费用／次数、不触发终势。
- 不新增随机序列；使用现有六序列。触发排序、预览和确定性路径评分不消费随机数。
- 开始实施前不跑测试。完成每个小任务后只跑相关诊断；任务11是关联集成检查，不是全量回归。大版本推送前完整测试须另行取得用户确认。
- 本计划不授权提交、推送或修改其他未提交设计。临时输出统一放`../mydeck-artifacts/`。

## Review Focus

1. 0生命角色被同批派生治疗救回、双方同时死亡、死亡触发继续杀人：不能提前移除、扣多层坚韧或结算胜负。任务3验证。
2. 选择暂停／取消、嵌套移动、表现等待与场景退出：保持行动归属，不能漏掉子批次、重复终势或提前衰减眩晕。任务1、2、5、7验证。
3. 终势中换装及同角色嵌套终势：已取得收益保留，新装备不追溯，余烬与返AP不重复。任务5、8、9验证。
4. 三次打击、双持两段、打击战场物件、完全防住：斩铁、铁誓、潮汐的三种计数必须区别处理。任务2、7、8、9验证。
5. 部署反复换装、回合外切换、额外行动阶段、重复打开UI／AI预览：不刷次数或随机数，回合外潮汐期限正确。任务4、9、10、11验证。

## 代码依据与职责地图

实施前读取代码确认的主要差距（下列问题已在本轮处理）：`invoke_trigger()`仍直接调用回调；装备通知与状态入队混用；队列同优先级只按入队顺序。伤害／失去生命立即调用死亡入口，治疗拒绝0生命；抽牌仍挂在回合开始队列的负优先级。打击已有主副手统一返回及一次`notify_after_strike`，但没有独立打击ID。武器启动沿用旧势费用字段，且没有通用目标选择流程。

| 模块 | 文件（相对仓库根目录） | 边界 |
| --- | --- | --- |
| 触发结构与排序 | 新建`scripts/battle/battle_trigger_batch.gd`、`battle_trigger_tree.gd`、`battle_effect_priority.gd` | 因果树、批次可执行性、稳定排序；不包含职业规则或UI |
| 行动执行 | 修改`scripts/battle/battle_resolution_runner.gd`、`battle_resolution_entry.gd`、`battle_action_frame.gd`、`battle_effect_timing.gd` | 执行回调、选择暂停、表现时钟、完成屏障与AP记录 |
| 同时触发收集 | 新建`scripts/battle/battle_trigger_dispatcher.gd`；修改`battle_unit_state.gd`、`scripts/enemies/enemy_rule_dispatcher.gd`及现有通知入口 | 把同一事件所有来源收集到同批，不同步执行装备特例 |
| 死亡生命周期 | 修改`scripts/battle/battle_death_service.gd`、`battle_unit_state.gd`、相关伤害／治疗调用 | 待死亡、保命、共同确认、死亡批次及击杀归属 |
| 回合阶段 | 新建`scripts/battle/battle_turn_phase_service.gd` | 回合开始、抽牌、行动的续接；控制器只调用 |
| 架势与终势 | 新建`scripts/status/warrior_stance_status.gd`、`scripts/warrior/warrior_stance_service.gd`、`warrior_finisher_scope.gd` | 角色状态及同一行动的终势资格，不以装备作为状态所有者 |
| 装备主动能力 | 新建`scripts/items/equipment_action_service.gd`；修改`equipment_effect.gd`、`equipment_action_payment.gd`及现有战斗选择UI | 可用性、目标选择、支付与执行；不包含具体武器伤害公式 |
| 卡牌／武器 | 下方任务所列4个卡牌资源及效果、7个装备资源及效果 | 正文、数值与共享规则组合；保持现有资源路径 |
| 鱼人冠军 | 新建`scripts/enemies/fish_champion_rules.gd`；修改第一章规则、目录与意图规划器 | 专有切换组合，复用架势、终势和移动；不另造势资源 |
| 展示与诊断 | 现有HUD、规则文本、装备详情和`tools/diagnostics/` | 显示真实状态；用行为验收裁定，不从文案推导机制 |

以上模块均已落地；另外新增`battle_action_root_state.gd`记录行动根及AP完成账本、`battle_result_resolution_service.gd`组织战后触发与结果发布。所有状态和调度对象由当前战斗实例持有，重开／退出时清理。

## 公共接口与完成边界

### 触发、步骤与打击身份

- `BattleResolutionEntry`新增`entry_id: int`、`batch_id: int`、`parent_entry_id: int`、`sort_name: StringName`；保留数值`priority`与稳定`order`。`label`继续用于可变日志，不能作为排序键。
- `BattleTriggerTree.begin_batch(event_name: StringName, parent_entry_id: int = 0) -> int`创建事件批次；`add_entry(batch_id: int, entry: BattleResolutionEntry) -> void`收集；`seal_batch(batch_id: int) -> void`封闭收集，之后才允许执行。
- `take_next_entry() -> BattleResolutionEntry`、`complete_entry(entry: BattleResolutionEntry) -> void`由runner调用。当前批次执行完，再依产生顺序处理派生批次；各批内部独立排序。`is_subtree_complete(batch_id: int) -> bool`供步骤、死亡及终势屏障使用，`reset() -> void`负责生命周期清理。
- `BattleTriggerDispatcher.begin_scope(event_name, simultaneous)`、`enqueue(entry, trigger, context)`及`end_scope()`负责收集与封闭批次；对外由runner的`begin_trigger_event()/end_trigger_event()`组织同一时点；事件参与的装备、状态、区域、职业和敌人规则使用同一入口；包括其他角色对该事件的监听，不能按来源模块拆成几个先后批次。
- runner提供`after_trigger_subtree(batch_id, callback, args)`承接同一攻击内部的派生续接（例如吸血，先于该攻击的死亡检查）。正文“然后”使用有序主步骤及子树依赖，等待前一步连同死亡检查完成；外层流程用`BattleActionFrame.after_settlement()`。不得把同批内部治疗和死亡检查后的下一步混为同一边界。
- 上下文区分`action_id`（外层行动）、`attack_action_id`（整次攻击行动）与`strike_id`（独立武器打击）。双持两段共享`strike_id`；同次多击卡共享`attack_action_id`但每击ID不同。伤害、受到攻击、打击完成均传递实际装备实例和这些ID。
- 纯属性／合法性查询保持只读同步返回；事件通知必须进入树。正式打击的`reserve_strike`在伤害前原子锁定次数、元素和弹药，抵挡／护甲作为伤害替代步骤同步消耗；这些不是只读预览，也不是延后的事件通知。由它们产生的通知仍进树。依赖前置事件结果的后续步骤使用批次完成边界，不能只包一层入队后继续读取旧状态。

### 死亡与终势

- `BattleUnitState`区分生命值、待死亡和已确认死亡；新增`is_death_confirmed() -> bool`、`can_receive_pending_effects() -> bool`与`can_receive_healing() -> bool`。保留新行动入口的存活要求，不能全局把0生命改成可自由行动。
- `BattleDeathService.mark_pending(controller, source, target, context: Dictionary) -> void`记录首次降至0的来源；`resolve_pending(controller: BattleController, scope_id: int = 0) -> Array[BattleUnitState]`在合法检查点执行保命、共同确认死亡并收集死亡批次。已确认死亡名单先固定，再发任何死亡触发。
- 每个根事件记录`death_scope_id`，派生批次继承；只有整个死亡检查作用域完成才检查，不能因其中某个子批次先结束而跳过仍待执行的同级治疗。一次双持打击的两段共享该作用域。
- `BattleDeathService.request_execution(controller, source, target, context: Dictionary = {}) -> bool`返回是否受理斩杀，不提前声称实际死亡；替代当前`execute()`同步返回“是否已死”的契约。死亡结果日志由确认阶段输出。
- `WarriorStanceService.has_stance(unit: BattleUnitState) -> bool`、`enter_stance(controller, unit, context: Dictionary = {}) -> bool`、`end_stance(controller, unit, context: Dictionary = {}) -> bool`统一供玩家与敌人使用；重复进入返回false且不发事件。
- `WarriorStanceService.begin_finisher(controller, unit, context: Dictionary) -> WarriorFinisherScope`仅在已锁定的终势生效时调用。同一角色同一外层行动共享scope；保存触发时的装备资格、已消耗余烬、待结算收益与完成状态，不使用全局“正在终势”布尔量。
- `finish_action(controller, root: BattleActionRootState) -> bool`在行动主效果、后代、攻击收尾及死亡链完成后统一结束各scope的架势，再处理已取得资格的终势完成收益；这些收益新产生的工作也要排空，随后进入AP行动完成／眩晕衰减和外层流程续接。
- 作用域内子终势不得自行完成父scope。结束／退出／重开清理所有scope，不把半结算状态带入下一场战斗。

## 验证命令约定（实施时才执行）

每个任务先完成代码与相关诊断，再运行其列出的命令。已定位用户所装Godot的实际Steam可执行文件，版本4.7.2.stable.steam；原应用入口为启动器。以下辅助函数仅用于实施阶段的终端会话，不写入游戏代码：

```sh
run_diag() {
    mkdir -p "../mydeck-artifacts/logs/warrior-stance/$1"
    "/Users/zhengce/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot"         --headless --path "/Users/zhengce/projects/my_deck/mydeck"         "res://tools/diagnostics/$2.tscn"         > "../mydeck-artifacts/logs/warrior-stance/$1/$2.log" 2>&1
}
```

成功要求：进程退出码0，诊断完成且0项失败，日志无脚本／解析错误；不能只看`completed`。已有Godot运行权限问题时使用已授权的本机执行方式，不降低诊断覆盖代替运行。新诊断都包含同名`.gd`与`.tscn`；记录行为事件顺序，不依赖等待真实时间。性能冒烟如被直接受影响诊断运行，维持项目约定10次，不扩大成优化任务。

## Task 1：建立触发树与批次调度

**Files:** 新建职责表中的3个触发结构文件；修改`battle_resolution_runner.gd`、`battle_resolution_entry.gd`、`battle_action_frame.gd`、`battle_effect_timing.gd`；新建`tools/diagnostics/battle_trigger_tree_check.gd`与`.tscn`。

**Interfaces:** 实现上文`BattleTriggerTree`接口及runner的`after_trigger_subtree()`；行动帧的外层推进顺序、AP登记和选择提交入口保持对调用者稳定。

- [x] 为条目与批次建立稳定身份、父子关系、封闭收集状态与完成计数；同批先收集后执行，不允许边收集边同步触发。
- [x] 实现优先级／名称／收集顺序排序与派生批次调度；正文`enqueue_inline_steps()`按明确步骤组织，不参与同时触发排序。
- [x] 让runner逐条消费树，保留表现时钟和暂停恢复；把完成屏障绑定子树，不再依赖“当前数组暂时为空”。
- [x] 保留有限的条目／行动执行预算及循环诊断，错误记录行动ID、批次、来源。达到上限不能清空剩余效果并伪报成功；场景关闭时显式终止并清理。
- [x] 编写断言：同批输入`[(100,Surface),(300,B),(300,A),(200,Negative)]`执行为A、B、Negative、Surface；同名保留顺序；A生成的更高优先级子效果仍等当前整批完成；连续两步正文顺序不变。
- [x] 编写断言：暂停期间子树不完成；恢复后各条目恰好一次；循环达到预算输出明确错误；重开后无旧批次。
- [x] 实施后运行`run_diag task1 battle_trigger_tree_check`。

## Task 2：迁移共享触发入口与打击边界

**Files:** 新建`battle_trigger_dispatcher.gd`；修改`battle_unit_state.gd`、`battle_strike_resolver.gd`、`battle_resolution_runner.gd`、`battle_controller.gd`、`scripts/items/equipment_effect.gd`、`scripts/status/status_effect.gd`、`scripts/cards/card_effect.gd`、`scripts/enemies/enemy_rule_dispatcher.gd`。

同时迁移实际使用同步围栏的卡牌：`scripts/cards/{ranger_exotic_bottle_card_effect,enemy_fixed_area_effect,enemy_sinister_omen_effect,enemy_hook_thrust_effect,druid_spirit_whisper_card_effect,druid_channeling_claws_card_effect,hunter_pull_effect,druid_overgrowth_graft_card_effect}.gd`。共享移动见`scripts/battle/battle_card_path_movement.gd`。诊断修改`battle_effect_timing_check`、`battle_card_layers_check`、`nested_card_movement_check`。

**Interfaces:** 实现`BattleTriggerDispatcher`的scope收集接口及三类行动／打击ID；现有通知方法转接收集入口。需要后代结果才能继续的调用改用任务1的完成续接，不返回虚假的同步完成结果。

- [x] 枚举`invoke_trigger`、攻击／后代围栏、装备／状态／法力区／诅咒通知的调用点，迁移所有有状态副作用的同步触发；纯属性计算保留同步查询。
- [x] 为同时触发赋稳定效果名称与数值优先级，采用300／200／100基线；阶段前置条件与状态替代处理使用阶段边界，避免资源产出尚未完成就读取旧资源。
- [x] 打击开始分配独立`strike_id`并绑定装备实例；主副手共享打击资格快照，在全部伤害段完成后发一次打击完成事件；打击物件走同一身份规则。
- [x] 补足“受到攻击”事件，包含被护甲／抵挡完全防住的攻击；以`attack_action_id`去重，不把地表或持续伤害当攻击。
- [x] 为打击后移动、强制移动后地表、爆瓶与德鲁伊追击等等待结果的路径配置完成续接，保持选择／执行重验和原有文字步骤；不改变这些卡牌数值。
- [x] 更新诊断：双持两段1个strike、多击3个strike、同一行动ID不变；范围物件打击也有事件；旧“同步返回前子效果必已完成”的断言改为新完成屏障断言。
- [x] 实施后运行`run_diag task2 battle_effect_timing_check`、`run_diag task2 battle_card_layers_check`、`run_diag task2 nested_card_movement_check`；断言后续移动等待攻击后代，眩晕不在子动作提前衰减。

## Task 3：延后死亡、同批治疗与死亡链

**Files:** 修改`battle_death_service.gd`、`battle_unit_state.gd`、`battle_resolution_runner.gd`、`battle_controller.gd`、`battle_strike_resolver.gd`、`scripts/status/tenacity_status.gd`、`scripts/cards/merciless_slaughter_card_effect.gd`及敌人死亡通知；新建`tools/diagnostics/battle_deferred_death_check.gd`与`.tscn`，更新`tenacity_death_check`。

**Interfaces:** 实现公共接口节的待死亡、确认和斩杀请求接口；控制器伤害、失去生命、治疗、胜负入口调用服务，不自行保命／确认死亡。

- [x] 在生命首次降至0时记录来源与待检查身份；同批后续伤害不改归属，救回后清除本次记录，再致命时记录新来源。
- [x] 允许尚未确认死亡的0生命角色接受已排队及派生治疗、完成所属批次；阻止已确认死亡者被普通治疗恢复，保留新主动行动的存活检查。
- [x] 在根事件的死亡检查作用域完整结束后，批量处理坚韧／现有保命规则，先共同确认死亡再收集死亡与击杀触发；新增死亡批次完成后再次检查，稳定后才允许胜负判断。
- [x] 迁移斩杀调用者的返回值与日志，避免“请求已接受”被描述成“已经死亡”；保留无情屠杀的后续换装与眩晕，不因为目标最终被坚韧保住而吞掉后续效果。
- [x] 审计原`is_alive()`判断：区分新行动合法性、待死亡角色接收效果、同次双持后续段、选目标与胜负；逐处使用正确语义，不全局替换。陷阱／可破坏物件保持自身销毁合同，但派生爆炸纳入所属树和战斗结束屏障。
- [x] 诊断断言：0生命后同批治疗到3不死且不消耗坚韧；某个子批次致命但同级后续批次治疗时不能提前宣告死亡；同批多段致命只消耗1层，恢复至1；斩杀也可被坚韧挡住；已确认死亡不可普通治疗；同时死亡触发时另一名死者已确认死亡。
- [x] 诊断断言：被甲致命、治疗、再被乙致命，击杀归乙；未治疗时乙不抢归属；死亡触发造成新死亡进入下一批；最后敌人待死亡时不提前胜利。
- [x] 实施后运行`run_diag task3 battle_deferred_death_check`、`run_diag task3 tenacity_death_check`。

## Task 4：独立抽牌阶段与正式开战切入

**Files:** 新建`battle_turn_phase_service.gd`；修改`battle_controller.gd`、`battle_unit_state.gd`、`scripts/druid/druid_turn_rules.gd`及装备开战通知；新建`tools/diagnostics/battle_turn_phases_check.gd`与`.tscn`，更新`battle_flow_check`。

**Interfaces:** `BattleTurnPhaseService.begin_turn(controller: BattleController, unit: BattleUnitState) -> bool`组织开始、抽牌、行动续接；`initialize_current_weapon(controller, unit) -> void`在正式开战时发一次切入，不能由UI查询调用。

- [x] 将回合开始的触发收集与抽牌从控制器的一个队列拆为独立阶段；开始阶段死亡链稳定、当前角色仍存活才进入抽牌。
- [x] 保留抽牌前→抽牌→腐化／抽牌后等既有顺序及无羁跳过流程；德鲁伊产法先于法力区收益，不靠资源恰好足够蒙混通过。
- [x] 在正式开战时初始化当前武器一次；保留独立的`on_battle_started`职责，防止它和切入初始化各发一遍相同收益。部署换装及备战槽不取得切入资格。
- [x] 诊断断言：开始批次与所有后代、死亡处理先于任何抽牌；死亡者不抽；同批救回或坚韧保命后继续抽；抽牌触发选择完成前不进入自由行动。
- [x] 诊断断言：部署换装多次仍只记录正式切入1次；额外行动阶段不重新执行`start_turn`或刷新每回合计数。
- [x] 实施后运行`run_diag task4 battle_turn_phases_check`、`run_diag task4 battle_flow_check`。

## Task 5：角色架势与行动级终势作用域

**Files:** 新建`warrior_stance_status.gd`、`warrior_stance_service.gd`、`warrior_finisher_scope.gd`；修改`battle_unit_state.gd`、`battle_action_frame.gd`、`card_play_context.gd`、`battle_resolution_runner.gd`、控制器出牌支付及行动结束接线；新建`tools/diagnostics/warrior_stance_check.gd`与`.tscn`。

**Interfaces:** 实现公共接口节的`WarriorStanceService`与`WarriorFinisherScope`；`CardPlayContext`携带已锁定的`finisher_active: bool`与作用域引用，预览不创建scope。

- [x] 实现不叠加、跨回合、重复进入无触发的状态，正式开战默认无架势、战后清除；玩家与敌人使用相同入口。
- [x] 完成目标／费用确认后锁定模式；普通／余势模式是否有终势由卡牌效果契约提供，不能仅凭手牌正文包含“终势”。自动终势在正式触发时锁定。
- [x] 同角色同外层行动复用终势scope；保留来源装备资格与已触发奖励，分别登记原有效果、追加效果和结束收益，不允许子终势提前清除父scope。
- [x] 将终势完成屏障接在主效果、卡牌离区／弃牌、攻击收尾及死亡链之后；结束架势、结算结束收益及新后代，再处理AP行动完成。眩晕仅按实际已消费AP衰减。
- [x] 诊断断言：已有架势重复进入无事件；0 AP终势也正确结束；中途获得架势不切换普通模式；两层嵌套终势只结束1次；两名角色的scope不串用。
- [x] 诊断断言：派生选择暂停时仍有架势；恢复并处理死亡链后才结束；支付失败无scope；同链再次进入无效；退出／重开无遗留。
- [x] 实施后运行`run_diag task5 warrior_stance_check`。

## Task 6：四张卡牌及余势模式迁移

**Files:** 修改`resources/cards/{defensive_stance,battle_charge,warrior_advance_retreat,gather_momentum_whirlwind}.tres`；修改`scripts/cards/{defensive_stance,charge,warrior_advance_retreat,gather_momentum_whirlwind}_card_effect.gd`及对应费用／条件资源；更新`warrior_mechanics_check`、`warrior_common_cards_check`、`card_choice_flow_check`、`charge_landing_check`。

**Interfaces:** 四牌使用任务5的模式锁定和任务2的打击／有序步骤；`CardEnums.CardPlayMode.MOMENTUM`仍表示余势，不能随势资源一起删除。

- [x] 防御架势`warrior_009`：1 AP切换→进入架势→抵挡1；无法切换仍执行后两项；移除余势入口与限制条件。
- [x] 冲锋`warrior_004`：普通模式保持目标半径R、实际路径≤R+1、先目标后落点及移动>5时+3；新增余势1 AP纯打击，复用模式对应目标查询，不显示落点选择，不误改怪物冲锋。
- [x] 进退有势`warrior_018`：2 AP；无架势打击后护甲2并进入；有架势只做+5打击。删除手动二选一与旧势费用，使用已锁定模式而非打击后临时状态。
- [x] 蓄势／回旋斩`warrior_010`：普通1 AP进入架势+4护甲；余势2 AP保留武器选择与范围+1的敌人／物件打击，只有余势终势每击+3；普通效果不生成打击事件。
- [x] 同步`description`、`card_text`、`resolution_rules`，不写两份不同效果；余势从弃牌堆支付并放逐，清除已无引用的旧条件资源前先核对引用。
- [x] 诊断断言覆盖四牌精确AP、护甲与加值；普通模式中途进入架势不反转；回旋斩无架势也能余势；普通蓄势不消耗打击次数；冲锋余势不移动且正常放逐；取消选择不付款。
- [x] 实施后运行`run_diag task6 warrior_mechanics_check`、`run_diag task6 warrior_common_cards_check`、`run_diag task6 card_choice_flow_check`、`run_diag task6 charge_landing_check`。

## Task 7：装备主动选择与三套基础攻防武器

**Files:** 新建`scripts/items/equipment_action_service.gd`；修改`equipment_effect.gd`、`equipment_action_payment.gd`、`battle_unit_state.gd`、`battle_selection_service.gd`、`battle_scene.gd`、`battle_equipment_actions_popup.gd`、`block_status.gd`及控制器接线；修改`resources/items/{ceremonial_sword_shield,mountain_cleaver,lion_greatsword}.tres`和`scripts/items/effects/{ceremonial_sword_shield_effect,mountain_cleaver_effect,lion_weapon_effect}.gd`。新建`equipment_targeted_action_check`诊断双文件，更新`warrior_weapons_check`。

**Interfaces:** `EquipmentActionService.can_begin(controller, unit, effect, action_id: String) -> bool`与`begin(controller, unit, effect, action_id: String) -> bool`封装选择及执行；动作描述补`requires_target: bool`与`finisher: bool`。共享装备钩子补`modify_incoming_damage(...)`、`on_block_spent(...)`、`on_attack_action_completed(...)`，参数沿现有owner/root/component/runtime/context约定。

- [x] 使用现有战斗目标选择服务完成“点启动→选合法目标→执行前重验→付款／记次数→入栈”；0 AP仍走支付成功与终势锁定。取消或无合法目标不消耗次数、不结束架势，执行中不开放其他自由行动。
- [x] 圣礼剑盾保持3伤害、范围2；切入抵挡1，实际通过抵挡抵消伤害后进入架势，回合开始保留抵挡。删除抽牌产势与旧主动动作。
- [x] 砍山刀保持5伤害、范围2；架势武器伤害+3、每段受伤+2先于目标防御；启动终势武器打击0 AP、每切入1次。切出关闭持续被动，重新切入刷新。
- [x] 铁誓保持5伤害、范围2，取消正逆位；无架势打击+2，有架势减伤2且实际用本武器的整次攻击行动结束获3护甲；自身回合开始终势磨2，磨牌后代先于结束架势／抽牌阶段。
- [x] 铁誓护甲资格在符合条件的实际打击时登记，后续切出仍兑现；一次行动多次打击只记1次，磨牌不是攻击不获护甲。
- [x] 诊断断言：圣礼被完全防住仍发正确抵挡事件且只进入一次；砍山取消目标不消耗、启动伤害包含+3、受伤+2被正常减伤／抵挡处理；铁誓三击只获3护甲，开始磨牌事件早于抽牌且无正逆位按钮。
- [x] 实施后运行`run_diag task7 equipment_targeted_action_check`、`run_diag task7 warrior_weapons_check`。

## Task 8：斩铁爆发次数与余烬固定伤害

**Files:** 修改`resources/items/{iron_rock_pair,ember_iron_greataxe}.tres`及`scripts/items/effects/{iron_rock_pair_effect,ember_iron_greataxe_effect}.gd`；修改`scripts/battle/damage_context.gd`、`scripts/presentation/rules_text_formatter.gd`及`warrior_weapons_check`。

**Interfaces:** 斩铁读取任务2的`strike_id`与实际装备实例，巨斧监听任务5的终势scope。`DamageContext.fixed_metadata(extra: Dictionary = {}) -> Dictionary`统一标记固定伤害，沿现有伤害管线处理目标防御；禁止巨斧直接扣生命。

- [x] 斩铁两组件各3伤害范围1；切入重置2次爆发，每次实际独立打击+3，双持共享该次快照；架势额外伤害+1、敏捷+2。第2次完成达成免费切换条件，自由时间才可启动，切出清除并等待下次切入重置。
- [x] 巨斧每张实际进入弃牌堆的牌给1余烬、上限6；切出保留，战后清理。删除旧切出爆发与护甲。
- [x] 终势触发时一次锁定并消耗全部余烬，原有效果完成后追加每层2点武器范围固定伤害；同scope只释放一次，新产生余烬留存。即使中途切出，已取得的释放仍结算，使用其来源武器的范围规则，不误用新武器。
- [x] 用统一固定伤害标记与关键词显示，禁止加力量、基础武器伤害或来源伤害加值；沿用目标防御，不把固定伤害误作无视护甲的生命损失。
- [x] 诊断断言：一牌三击加值为3、3、0；双持每击两段都获加值但只消耗1次；第2次中途UI仍不可切；别的武器与蓄势不消耗次数；重新切入恢复2次。
- [x] 诊断断言：6余烬基础爆发12，额外来源增伤不放大；目标减伤／护甲正常；非攻击终势也爆发；新增余烬保留；切出后兑现；嵌套终势无第二次爆发。
- [x] 实施后运行`run_diag task8 warrior_weapons_check`。

## Task 9：潮汐交接与机芯循环

**Files:** 修改`resources/items/{molten_blackstone_pair,clockwork_gear_pair}.tres`及`scripts/items/effects/{molten_blackstone_effect,clockwork_gear_effect}.gd`；新建`scripts/items/equipment_tide_buff.gd`保存受益装备实例与剩余自身回合；修改`equipment_effect.gd`、`battle_unit_state.gd`的仇恨查询接线；更新`warrior_weapons_check`、`warrior_reserve_weapon_check`。

**Interfaces:** `EquipmentTideBuff.apply(receiver: EquipmentData, amount: int) -> void`、`on_owner_turn_end() -> void`、`on_receiver_switched_out() -> void`；由装备运行时持有，不能写共享资源。装备增加只读`get_threat_level_bonus(...) -> int`供统一仇恨查询使用；机芯沿用终势scope的资格与完成通知。

- [x] 猎潮叉基础4、范围2，盾常驻减伤1；有架势仇恨+1、额外减伤1、保留抵挡。收到攻击按`attack_action_id`最多给1潮汐、上限3，完全防住也算，地表／持续伤害不算。
- [x] 切出消费X潮汐，给本次切入的实际装备实例+X伤害、持续X自身回合结束；回合外从下次自身回合末扣，其他单位回合末不扣；受益武器切出立即清理。不通过共享资源或装备名称存储增益。
- [x] 机芯改为6伤害、范围2的单手斧＋1减伤盾，移除副手攻击；自身回合用本武器完成打击且无架势时进入，已有架势不消耗机会。
- [x] 机芯三个每自身回合次数独立：进入架势、终势结束返1 AP、0 AP启动终势抽1；切换和额外行动阶段不刷新。次数以角色自身回合序号判断，武器在备战槽跨过回合开始再切入时也能识别新回合，不能只依赖当前装备的回合开始通知。回合外打击／终势不领取这两项自身回合收益。
- [x] 终势发生时记录机芯返AP资格，结束架势后兑现；同scope和同回合只领1次，中途切出保留，后来才切入机芯不追领。终势打击期间仍有架势，不靠这一击预存新架势。
- [x] 诊断断言：潮汐双持／多段只涨1，防住也涨，地表不涨；X=1/2/3得到对应伤害与期限；当前回合／回合外计时准确，换下受益武器即失效。
- [x] 诊断断言：机芯无副手伤害，3个次数分别独立；在备战槽跨回合后切入正确刷新，额外行动不刷新，回合外不触发；已触发切出仍返AP，新切入不追领；取消启动不消耗抽牌机会。
- [x] 实施后运行`run_diag task9 warrior_weapons_check`、`run_diag task9 warrior_reserve_weapon_check`。

## Task 10：鱼人冠军迁移与AI一致性

**Files:** 新建`scripts/enemies/fish_champion_rules.gd`；修改`chapter_one_enemy_rules.gd`、`chapter_one_enemy_catalog.gd`、`enemy_intent_planner.gd`、`enemy_rule_dispatcher.gd`；更新`tools/diagnostics/chapter_one_enemy_check.gd`，补相关`enemy_action_ap_check`用例；下一击加值接线涉及`battle_unit_state.gd`和`battle_strike_resolver.gd`时一并维护。

**Interfaces:** `FishChampionRules.on_turn_started(controller, unit) -> void`、`switch_weapon(controller, unit, target) -> bool`；`preview_switch(controller, unit, target) -> Dictionary`返回只读的目标／移动／加值预览。调用共享架势服务、终势scope和`BattleCardPathMovement.query_path()`，不自行瞬移或生成打击。下一击加值必须在一个独立`strike_id`内消费，双持共享加值、之后的独立打击不再领取；先核对现有`gain_next_attack_damage_bonus()`是否按整张牌绑定，不能直接复用语义不同的接口。

- [x] 当前潮痕大剑自身回合开始进入架势；切至浪脊长枪时有架势则终势，向当前目标合法移动最多2步并赋下一次武器打击+4；无架势只切换。
- [x] 当前目标无效时仍切换，已发动终势正常结束架势，但不给移动与加值；有目标但不能移动的情况使用合法的0步落点，不改选另一目标，不附赠攻击。
- [x] 删除敌人`runtime_state["momentum"]`读写及规划器的“预计下回合势×2”分支；说明、评分和执行共用新预览规则，执行仍检查真实AP与目标，不擅改意图权重或卡组。
- [x] 诊断断言：大剑进入且不叠加，长枪移动≤2实际路径，不能穿障；移动／地表后代结束前仍有架势；无目标不获+4，无架势不发动终势；下一次打击+4而非永久加值。
- [x] 诊断断言：多次预览无状态／随机游标变化；执行AP不足仍被原行动入口拦截；没有额外免费攻击，已存在的双持与多击计数不被敌人专属分支绕开。
- [x] 实施后运行`run_diag task10 chapter_one_enemy_check`、`run_diag task10 enemy_action_ap_check`。

## Task 11：清除旧势入口、展示对齐与关联验收

**Files:** 修改`scripts/characters/character_class_defaults.gd`、`scripts/items/equipment_effect.gd`、`battle_unit_state.gd`及控制器旧资源／主动费用入口；修改`scripts/battle/ui/battle_bottom_hud.gd`、`battle_equipment_actions_popup.gd`、`scripts/presentation/rules_text_formatter.gd`和需要更新的装备详情；维护`warrior_hooks_check`、`battle_effect_integration_check`、卡牌文字／ID诊断及本计划、设计文档、`CHANGELOG.md`。

**Interfaces:** HUD只读架势服务、装备运行时摘要和主动能力服务；具体资格或计数不在UI另算一份。通用资源支付仍供其他职业使用，仅移除战士势专属字段。

- [x] 清除势初始1／上限5、`WARRIOR_MOMENTUM_RESOURCE`、旧`momentum_cost`主动接口和新设计取代的旧效果；逐项检查`momentum`命名，保留表示余势的模式、条件和历史文档，不机械全删。
- [x] HUD从“势X/5”改为架势状态；装备摘要显示剩余爆发次数、启动可用、余烬、潮汐与受益剩余回合；铁誓无倒转，圆盘为盾，无旧势支付按钮。预览与实际能力共享接口。
- [x] 检查其他卡牌与敌人仍引用旧资源的实际调用点；已被本设计覆盖的迁移，若发现未定稿的真正新机制冲突，单独列出而非偷偷删效果。保持卡牌ID与资源引用稳定。
- [x] 若本轮实际改变了保存格式，使用既有存档版本失效流程，不新增旧势迁移；纯战斗运行时状态不额外持久化。
- [x] 维护受影响的已有诊断预期，不保留“初始1势”“5层上限”“旧大剑倒转”“主手3副手1机芯”等过时断言；保留其他职业与原有余势行为验证。
- [x] 编写整链验收：带架势的回旋斩＋武器联动＋触发治疗／死亡＋弃牌收益，所有后代完成后只结束一次架势、再返AP、最后按实际AP衰减眩晕；铁誓磨牌／切出、反击、陷阱派生均不越过屏障。
- [x] 在新增／修改诊断中验证一次固定战斗种子重复操作得到一致事件顺序；重复打开HUD／启动列表和AI预览不推进随机序列。
- [x] 实施后按受影响范围运行`run_diag task11 warrior_hooks_check`、`run_diag task11 battle_effect_integration_check`、`run_diag task11 ranger_traps_check`、`run_diag task11 battle_random_stream_check`；文本／ID入口有改动时再运行`run_diag task11 card_detail_text_check`、`run_diag task11 card_identity_rules_check`。仅在本任务新增改动影响先前断言时重跑对应任务，不无理由重复全部任务。
- [x] 更新设计文档实现状态，记录各任务实际运行的诊断、结果和未验证范围。运行`git diff --check`，核查资源引用及未提交用户内容均保留；不把相关测试通过写成全量通过。

## 依赖顺序与交付检查

顺序：任务1→2→3→4→5→6→7→8→9→10→11。底层几项接口密切相关，建议在本会话顺序实施；是否另加多智能体审查由用户决定，不由本计划自动启动。

| 已确认设计 | 落地任务 |
| --- | --- |
| 触发树、同时批次、优先级、正文步骤、暂停／AP完成 | 1、2、5 |
| 同批救回、共同确认死亡、坚韧、斩杀、击杀归属 | 3 |
| 独立抽牌阶段、正式开战切入、额外行动不重置 | 4、9 |
| 架势持久、终势锁定／嵌套、换装后资格 | 5、7、8、9 |
| 4张卡与余势保留 | 6 |
| 7套武器、独立打击计数、固定伤害、潮汐时限 | 7、8、9 |
| 鱼人冠军与只读AI预览 | 10 |
| 清除旧势、UI／正文／ID、关联回归 | 11 |

计划自审范围：逐项对照设计正文与7组裁定；接口名称及返回含义前后一致；每项Review Focus均有归属任务和行为断言。实施阶段不得跳过未完成任务后宣称整批落地。当前没有新增待用户决定的玩法裁定；若代码审计发现额外冲突，报告具体情形并继续无冲突任务。

完成实施后再由用户决定提交／推送；完整测试另行说明范围并取得确认。本轮仅按关联范围执行以下诊断，没有运行全量测试。


## 实施结果与验证记录（2026-11-14）

11项任务完成，保留现有卡牌ID与资源路径，无旧势兼容分支。其他待办设计及用户已有文档改动保留。控制器组织流程，触发调度、死亡、回合阶段、战后结果、装备主动能力和职业状态分别由独立模块负责。

三名Terra审查者分别审查结算、内容和集成。已修复并复核的主要问题：普通嵌套行动归属、主步骤与攻击的死亡边界、回合开始优先级、余烬的来源武器范围及敌方召唤物、逐格移动的派生等待、支付回滚的待死亡清理、导航误判、战后触发先于存档和结果发布，以及跨职业武器的前置参数／本次打击载荷。

额外接口说明：

- `BattleCardPathMovement`在行动内按格排入有序步骤；返回字典的`started`表示已启动，`steps/reached`在完整路径结算后才确定，调用者在后续主步骤读取。每格完成地表、派生和死亡后再重验下一格。
- `has_pending_effects()`回答是否仍有工作；`create_effect_checkpoint()`与`cancel_effects_after_checkpoint()`只用于支付回滚。累计条目编号不作为是否忙碌的判断。
- 战后结果服务先完成战后触发及后代，再保存角色／诅咒状态并发布战斗结果。
- 诊断原先直接调用通知后立即断言的部分，改为通过正式行动帧或完成树后断言；没有放宽设计数值。

实际完成33项相关诊断。下表记录每项最后一次有效运行所在日志子目录，均为退出码0、断言无失败且无脚本／解析错误；`battle_effect_integration_check`含67项表现／结算断言。日志统一位于`../mydeck-artifacts/logs/warrior-stance/<目录>/<诊断>.log`。

| 诊断 | 最后验证目录 |
| --- | --- |
| `battle_card_layers_check` | `task2` |
| `battle_deferred_death_check` | `final` |
| `battle_effect_integration_check` | `final` |
| `battle_effect_timing_check` | `review5` |
| `battle_flow_check` | `final` |
| `battle_random_stream_check` | `integration2` |
| `battle_trigger_tree_check` | `review2` |
| `battle_turn_phases_check` | `review4` |
| `card_choice_flow_check` | `final` |
| `card_detail_text_check` | `task11` |
| `card_identity_rules_check` | `task11` |
| `chapter_one_enemy_check` | `review4` |
| `chapter_two_enemy_check` | `review5` |
| `charge_landing_check` | `review2` |
| `druid_rare_cards_check` | `integration2` |
| `druid_rework_cards_check` | `integration2` |
| `druid_weapons_check` | `weapon-final2` |
| `druid_wellspring_return_check` | `integration2` |
| `enemy_action_ap_check` | `review4` |
| `equipment_targeted_action_check` | `final` |
| `kraken_rework_check` | `final` |
| `nested_card_movement_check` | `final` |
| `ranger_bottle_contracts_check` | `integration2` |
| `ranger_mechanics_check` | `weapon-final3` |
| `ranger_traps_check` | `integration` |
| `ranger_weapons_check` | `weapon-final3` |
| `tenacity_death_check` | `review5` |
| `warrior_common_cards_check` | `review5` |
| `warrior_hooks_check` | `review4` |
| `warrior_mechanics_check` | `final` |
| `warrior_reserve_weapon_check` | `review5` |
| `warrior_stance_check` | `review5` |
| `warrior_weapons_check` | `review4` |

Godot编辑器资源导入检查通过，记录为`result-import.log`。诊断退出时仍有此前已存在的ObjectDB／RID／资源未释放警告，不能将本次功能诊断通过解释为已解决所有清理问题。未运行全量回归，也未进行人工图形界面游玩验收；本轮没有提交或推送。


## 审查后三项修复与复核（2026-11-14）

按本轮审查发现的三项偏差修复，不扩大为全仓重构，不提交或推送：

1. 护卫死亡反噬从防止死亡检查移到确认死亡后的派生触发。整批先处理坚韧等保护，再确认死亡；护卫被救回不触发反噬，主祭被坚韧救回后仍正常承受真正死亡护卫的反噬。
2. 灼喉囊、污水喷吐共用伤害后施加地表的有序步骤。伤害的全部派生及死亡检查完成后才施加地表，最后完成出牌；即使伤害为零或目标已死，仍按正文向其所在格施加元素。
3. 诅咒触发支持逐hook优先级配置，明确的生命损失、弃牌、行动限制等使用200，资源收益仍为300。孽生生成敌／友活根、无羁限制／奖励行动类别、不息扣除／恢复生命上限按当前分支只读确定优先级，显式配置仍优先。

新增 `battle_resolution_contracts_check`，69条断言覆盖死亡登记顺序互换、坚韧护卫、真实异域爆瓶范围伤害、两张怪物牌的正常／致命／伤害全吸收、伤害子孙与地表及出牌完成的顺序、福音与饕餮的报／果和登记顺序互换、夺舍扣AP，以及三类状态相关诅咒的六个正负分支。

仅运行以下8项相关诊断，最后有效运行均退出码0、无断言失败或脚本／解析错误：

- `battle_resolution_contracts_check`（69条断言）
- `battle_deferred_death_check`
- `tenacity_death_check`
- `chapter_one_enemy_check`
- `chapter_two_enemy_check`
- `curse_system_check`
- `battle_trigger_tree_check`
- `ranger_bottle_contracts_check`

日志目录：`../mydeck-artifacts/logs/warrior-stance/fixes/`。新增诊断曾因观察器读取伤害上下文的位置和循环局部变量的类型声明失败，修正后独立重跑通过；未修改行为预期来迁就实现。

两名Terra审查者分别复核死亡／正文步骤、诅咒分类与回归覆盖。复核中补齐了孽生等状态相关分类，再次复核未发现确定的新问题。`git diff --check`通过。仍有诊断退出时ObjectDB／RID／资源未释放警告；未运行全量测试或人工界面游玩验收。


## 版本提交授权（2026-11-17）

用户确认“沿用相关模块测试，直接推送”。本次提交包含已完成的战士架势／终势、全局结算树改造、审查修复与回归，以及当前工作区已有的设计文档；未再次执行测试。先前33项相关诊断和修复后的8项诊断记录保留，未将其表述为全量通过。游侠本轮元素掉落、爆瓶、绊索／震荡陷阱和碰撞规则仍处于讨论阶段，不属于本次已实现内容。
