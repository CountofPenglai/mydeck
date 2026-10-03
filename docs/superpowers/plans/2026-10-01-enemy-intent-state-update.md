# 敌人行为状态、核心卡牌与协作意图更新 Implementation Plan

> **2026-10-03 目标与标签补充，尚未实现：**[意图方案设计](../specs/2026-10-02-enemy-intent-schemes-design.md)新增显式／隐式声明与目标类型、选择时机分离的规则。显式承诺不更改；隐式参考目标只用于决策权重，执行时重新选最佳合法目标，不绑定开场移动；组合继承前一步实际目标。近战／远程作为互斥的距离偏好，可随行为状态切换，与基础风格独立。下文旧字段及“通常意图不提前选目标”的表述按历史实现理解，不能据此禁止内部参考目标或推导单位／区域的声明方式。

> **2026-10-02 后续设计覆盖，尚未实现：**新增[意图方案与自由意图设计](../specs/2026-10-02-enemy-intent-schemes-design.md)。先加权随机选择固定方案或自由方案，再加权随机决定组合或各主意图；执行目标与落点仍评分择优。固定方案支持 3＋1、4＋0 等显式预算，取代旧“大意图”自动合并；自由方案默认 2＋2。下文旧合并任务、统一单槽 2 AP 限制和最高分选意图的描述仅作历史记录，以新设计为准；此前测试通过不代表新设计已实现。

> **2026-10-02 实施记录：**本轮意图系统已在当前工作区落地，独立模块、敌人配置保存标签与行为池、标签效果与行为效果分文件、权重先采用测试值。完成一次独立审查及修正，最终无界面诊断 78 通过、0 失败；未提交或推送，未进行图形界面人工验收。以下原任务清单保留作为设计与审查依据；实际模块映射、测试整合与验收见第八节。

**Goal:** 保留真实怪物牌组和独立意图 AP 预算，以行为状态、可复用倾向标签、固定核心牌配方和公开协作约定体现敌人个性，实现“制定时筛选可用意图，执行时重新验证”的流程。

**Architecture:** 行为状态决定当前目的，倾向标签统一修正决策权重，协作服务协调角色与条件；候选筛选器将不可用意图权重归零，规划器锁定公开招式。执行回合先由独立移动规划模块临场选择并结算开场移动，再给意图分配剩余 AP；行动开始时绑定真实手牌，并由目标选择模块选择当前合法目标，只有明确的沉重型特殊意图提前锁定目标或区域。预算仍归 `EnemyIntentPlan`／`EnemyIntentExecutionGroup` 管理；`BattleController` 只编排主流程和行动栈入口。

**Tech Stack:** 现有 Godot 4 项目、GDScript、`CardData`／`EnemyDeckRule` 资源、场景式非视觉诊断。

**Spec:** 本文件第一至三节为 2026-10-01 对话确认规则与待审技术细节的集中记录；预算与眩晕兼容基线见 [2026-09-03 意图预算计划](2026-09-03-intent-budget-and-stun.md)。本次用户要求先保存计划，不代表已批准实施。

## Global Constraints

- 实际项目路径：`/Users/zhengce/projects/my_deck/mydeck`；2026-10-02 已授权代码实施。保留 `docs/card_lists/CHANGELOG.md` 与 `druid_rework_mechanics.md` 中既有未提交改动。
- 普通敌人维持 2 个主意图、1 个备用意图；特殊敌人允许更多主意图。新设计中自由方案默认 2＋2，固定方案可配置 3＋1、4＋0 等预算；每个执行意图最多 8 次行动，备用最多 2 AP。
- 新设计取消相邻同类主意图自动合并，高费牌改由固定方案显式分配预算支持；不跨槽借用资源、不额外生成 AP。方案统一制定两个主意图，但保留各自预算、干扰入口与执行结果。
- 只用当前手牌和状态判断制定阶段的可用性；不可用候选权重必须为 0，且绝不参与选择。不能依赖未来随机抽牌来使当前不可用意图入选。
- 性格统一采用“一种基础风格＋若干条件倾向”：进攻型／防守型／均衡型三选一，收割、避近等可组合。同一标签共用条件与修正规则，重复标签不叠加，不得在每种敌人的脚本里重复实现性格评分。
- 敌对目标选择采用综合评分 `20 × 当前仇恨等级 − 2 × 六边形距离 + 条件倾向修正`，不再先硬筛最高仇恨。收割标签在生命比例 `(25%, 50%]` 加 12，`≤25%` 加 24，两档不叠加；无该标签不获得此加分。
- 执行回合先临场规划、完整结算开场移动，再依次执行主意图与备用。移动消耗角色共享总 AP，移动完成后才分配剩余预算；被偷 AP 在移动前扣除且只扣一次。没有通用免费移动额度。
- 普通及通常的核心意图均在执行行动时选具体目标；仅明确声明的沉重型特殊意图在制定时锁定单位或固定区域。特定敌人可有增强机动性的能力，具体能力及数值另行设计。
- 核心意图绑定卡牌种类，允许同名实体替换；不预先移走、锁住或消耗具体手牌。执行该行动时只检查一次当前手牌；其他时机不判缺牌失败、不自动重规划。
- 每种敌人保持独立、固定的卡牌配比：特色核心／指定牌为主，少量通用、畸变、诅咒槽位；允许某类槽位为 0。状态转换不重新生成牌组、不自动检索或补牌。
- 不改动眩晕层数、伤害规则、玩家牌池或德鲁伊待实现普通牌，不改危险度数值或畸变池。协作不赠送行动、不共享敌人之间的 AP、不改变敏捷行动顺序。
- 卡牌主动效果、显化、诅咒、地表、眩晕消耗仍依附现有结算栈；行动全部派生效果结算完成后才写入协作结果。
- 本轮不擅定沉湖猎团的最终卡牌、血量、配比、重击区域或伤害；先实现可验证的通用支持，具体敌人接入须等其设计定稿。
- 实施时每任务按行为诊断 RED → GREEN → 回归验收；解析错误不是有效行为红灯。未经另行授权，不自动提交或推送。

## Review Focus

1. 手牌被清空后又补入同名牌：公开意图不提前失败，仅执行时判定；Task 4 覆盖。
2. 重复牌、生成副本、显示名称变化：种类相同不等于同一实体；不重复消耗一张牌，不以显示名驱动新规则；Task 1、3、4 覆盖。
3. 开场移动、预算被偷、合并高费牌、备用回流：先扣已偷 AP，再付移动，最后分配预算，不能重复扣偷取量；不突破单槽 2 AP 或组 8 次行动，不把失败预算赠给另一个主意图；Task 3、4、5 覆盖。
4. 协作同伴死亡、行动顺序变化、目标被拖入后再次移出：只有实际行动完整结算后的事实有效，且不能改写已公开计划；Task 5 覆盖。
5. 空候选、重复／冲突标签、旧预设叠加、UI 悬浮读取和特殊步骤：不能从零权重选出意图、重复计算性格偏置、由预览改变状态、过早锁定新意图或漏执行既有特殊机制；Task 2、3、5、6 覆盖。

## 一、已确认的设计规则

### 1. 牌组与行为状态

- 敌人保留真实的手牌、牌库、弃牌堆、放逐、显化及现有诅咒互动，不改为脱离卡牌的技能冷却库。
- 指定牌固定种类与数量；填充槽位固定数量、限定候选池，在生成敌人时确定。战斗中状态改变不重抽配方。
- 行为状态表达跨回合目的，意图表达下一回合尝试做的事，卡牌／基础行动是执行手段。例如猎手可有围猎、自保、孤猎状态；具体触发阈值尚未定稿。
- 正常在制定下回合意图时更新行为状态；中途发生的生命、手牌或战场变化留给执行合法性检查及下一次规划，不因此反复改写意图。

### 1.1 可复用倾向标签（2026-10-01 补充确认）

- 行为状态表达当前处境与目的，如围猎、自保、孤猎；倾向标签表达长期性格；意图与卡牌表达本次实际行动。标签不取代状态，也不成为另一个会自动出招的状态机。
- 每个采用新体系的敌人选择一种基础风格，并可配置若干条件倾向。基础风格互斥，条件倾向可以组合，重复标签按一份计算。

| 标签 | 分组 | 生效条件 | 统一影响 |
| --- | --- | --- | --- |
| 进攻型 | 基础风格 | 始终 | 提高攻击、接近权重，降低防御、逃离权重 |
| 防守型 | 基础风格 | 始终 | 提高防御及保护行动权重，降低主动接敌权重 |
| 均衡型 | 基础风格 | 始终 | 不额外施加攻守偏置，仍依据牌、状态、战场与协作评分；不表示各类行动等概率或轮流使用 |
| 收割 | 条件倾向 | 存在符合 50%／25% 残血档位的合法目标 | 提高收割意图权重（类别修正待定）；敌对目标评分两档分别 +12／+24，不叠加 |
| 避近 | 条件倾向 | 被敌对单位贴身 | 提高脱离近战、拉开距离的权重，降低继续贴身进攻的权重 |

**统一评分规则**

- 先确定可用性。不可用候选始终为 0，后续标签、协作或其他评分都不能将其重新激活。
- 可用候选按“基础评分＋状态修正＋标签修正＋协作修正”相加，最终权重不低于 0，只从正权重候选中选择。战场条件及原有重复意图惩罚只计入一次，不被不同模块重复计算。
- 同一标签的生效条件、50%／25% 残血阈值及修正项在统一定义中维护。多个不同标签相加，不连乘，不为个别敌人内嵌另一份同名标签公式。
- 标签是偏好而非强制行为：没有合法撤退动作的避近敌人，可以选择其他可用意图；进攻型敌人没有攻击手牌或攻击条件时，攻击候选仍为 0。
- 目标选择先满足卡牌与行动合法性，再按下节公式评分。收割同时影响意图与合法目标评分，但不能绕过目标限制或特殊意图提前锁定的目标。不能只提高“收割”类别分数却仍无差别选择满血目标，也不在通用目标评分中重复叠加旧预设的残血／斩杀偏置。
- 50% 和 25% 为已确认阈值，以当前生命占当前生命上限的比例衡量，不用绝对生命值代替；不继续沿用旧预设的 30% 收割阈值作为新标签通则。
- 距离因素不能让超射程目标凭高分成为合法目标。执行时重新选择通常意图的目标不等于重规划招式；只有特殊意图提前锁定的目标不得据此替换。
- 普通及核心意图执行时均可在已公开类别和目标策略内应用标签评分；不能借目标变化临时改写核心牌种类、重新规划整套意图或提前判定缺牌失败。
- 状态修正只表达当前战术阶段；通用好战、守势、收割、避近逻辑集中到标签规则，避免在状态服务与标签服务中重复加权。
- 现有整套 AI 预设逐步迁移为标签组合的快捷配置。迁移期间，旧预设性格偏置与新标签规则不可同时生效；尚未定义对应标签的旧特性不能静默丢失。

**已接受的组合示例（不是具体敌人的正式配置）**

- 进攻型＋收割：偏好追杀残血。
- 防守型＋避近：受到近身威胁时优先考虑脱离与防护。
- 均衡型＋收割＋避近：日常随局面决策，兼顾收割机会与近身安全。
- 除已确认的目标公式与收割目标加分外，类别／移动修正量及旧预设迁移映射仍须补充确认；不据此给沉湖猎团分配最终标签。

### 1.2 敌对目标选择公式

- 在本次行动的合法敌对目标中取最高分：`20 × 实际仇恨等级 − 2 × 当前六边形距离 + 条件目标修正`。这是软性综合评分，低仇恨目标可以胜出；合法目标即使得分为负仍可选择，不能套用意图候选“权重 0 不可选”的规则。
- 收割修正：生命比例 `>50%` 为 0，`25% < 比例 ≤50%` 为 +12，`≤25%` 为 +24；只取所属一档。没有收割标签则这三档均为 0。
- 同分依次比较更高仇恨、更短距离、稳定单位顺序，不使用随机数。读取潜行等效果修正后的实际仇恨；陷阱等对象同样参与，残血判断使用当前／最大耐久比例，1／1 耐久不视为残血。
- 该公式用于敌对目标选择；治疗、友方增益等使用各自的目标规则。进攻／防守主要影响意图，避近主要影响移动，不凭标签名额外杜撰目标加分。
- 示例：收割敌人有合法目标 A（仇恨 1、距离 2、满血）、B（仇恨 1、距离 4、40% 生命）、C（仇恨 0、距离 1、20% 生命），得分分别为 16、24、22，选 B；没有 B 时选 C；没有收割标签时选 A。

### 2. 制定时先筛选，再选权重

1. 读取当前真实手牌、行为状态和战场条件，枚举候选。
2. 没有对应可用牌、状态不允许或必要条件不成立的候选，权重设为 0。
3. 其余候选统一按基础、状态、倾向标签及协作修正评分，从正权重候选中选择；不再逐敌人编写独立性格加权分支。
4. 当前不可用的牌不能以“下回合可能抽到”为依据入选。
5. 基础攻击等非卡牌行动按自身条件筛选，不强行要求对应一张手牌。通用接近／撤退移至开场移动策略，不重复占用主意图制造第二次自动移动。
6. 多个用牌意图规划时维护虚拟消耗数量，不能把同一张实体同时当成多次已具备的行动资源。虚拟记账不改变实际手牌。
7. 制定时不确定开场路径、落点和通常意图的具体目标。当前站位暂时超射程不等于意图不可用：允许评估开场移动后可执行的可能性，但不预先承诺路线，不假设未来抽牌、概率协作成功或无限 AP。预算投影不是提前分配实际资源。

### 3. 核心意图与普通意图

- 保留接近、防御、攻击、功能、施咒、逃离、收割类别，供预算、UI 和游侠针对类别的干扰使用；不为每张招牌牌新增顶层类别。
- 核心意图额外绑定卡牌种类、执行条件及协作引用；执行时可以用另一张同种卡，通常也在此时选择具体目标。
- 明确标注的沉重型特殊意图可在制定时锁定单位或固定格区域。固定区域不随执行前移动而平移；锁定目标失效时不自动改打其他目标。单位锁定与区域锁定分开表达，不能把普通核心牌一律做成提前锁定。
- 普通意图在已公开类别与目标策略内动态选取合法行动，不能把防御临时变成攻击。
- 公开的是行动承诺，不是成功保证；不自动补充卡牌，也不免费更换已经失效的核心招式。

### 4. 执行时检查一次

- 轮到核心行动开始执行时，检查当前手牌内是否存在符合要求的同种卡，再验证费用、路径和行动条件；通常意图枚举当前合法目标并按统一规则选择，特殊提前锁定意图只验证其承诺。意图 2 使用意图 1 全部结算后的战场重新选目标。
- 有合法卡则选择一个真实实体并支付执行；无合法卡则本次行动失败。不查询牌库／弃牌堆替代手牌，不自动检索，不换招，不等待后来抽牌重试。
- 制定后到执行前的弃牌、放逐、抽牌、回收、显化等，不触发缺牌失败判定。禁止在 UI 刷新、手牌监听、其他行动收尾中执行该判定。
- 所有同名手牌曾被破坏不代表提前失败：执行前又获得同种牌，仍可使用；制定时有牌也不保证执行时成功。
- 一个意图若明确含多个行动，分别在每个行动真正开始时验证一次，不把“一次检查”误解成整回合只能检查一次。

## 二、意图指定与执行时序

### A. 战斗开始

部署、牌组与起手牌初始化、战斗开始效果及其派生结算全部结束 → 确定初始行为状态与协作提案 → 按手牌／状态过滤候选 → 指定所有敌人的首次意图 → 公开 → 正常行动顺序开始。

只公开类别、核心招式、顺序与协作条件；通常意图不提前选目标，不规划开场移动。仅特殊沉重意图额外公开锁定单位或区域。

### B. 敌人自己的回合结束

该敌人回合结束及所有派生结算结束 → 更新行为状态 → 引用现有协作承诺或提出新提案 → 过滤候选并指定自己的下一次意图 → 公开 → 切换行动角色。

- 不在全局每轮开始时统一替换所有意图，也不在下次敌人回合开始时重新选一套。
- 下一次行动的身份使用敌人自身行动序号，而不是仅依赖全局 `battle_round + 1`；旧 `round_locked` 可保留供兼容显示与既有干扰检查，但不能作为跨单位计划唯一有效期。

### C. 敌人回合开始与执行

回合开始、抽牌、畸变／显化等全部处理完成 → 确定实际总 AP，扣除已被偷取的 AP → 根据当前战场与已公开招式临场规划开场移动（可以不动）→ 支付移动 AP 并完成全部派生结算 → 按主意图顺序分配剩余 AP → 合并兼容的相邻同类意图 → 依次执行意图 1、意图 2 等主意图，每次行动检查手牌并临场选目标 → 向备用分配残余资源（最多 2 AP）→ 执行备用 → 回合结束流程。

- 开场移动使用共享总 AP，不占用一个主意图槽，也没有独立免费移动池。移动规划考虑可达格、地表、眩晕、倾向和后续核心牌费用，避免无收益地耗尽后续行动预算；不预设所有敌人统一保留固定 AP。
- 移动只在执行回合规划一次，不能在决策循环重入时重复触发；移动派生效果全部结束后才分配预算，眩晕消耗遵循完整行动栈终结时机。普通意图之间不再补一次通用自动移动，卡牌明确自带的冲锋、后退等照常执行。
- 干扰账目只结算一次：已偷资源不能用于开场移动，也不能在后续 `prepare_execution` 再扣一次。原槽位预算削减与备用上限仍需保留，不因总池处理而抹去针对某槽的干扰。
- 无其他修正时，4 AP 不移动可分配 2＋2；移动花 1 AP 后分配 2＋1。总 AP 4、已偷 1、移动花 1 时，可供分配总量为 2，具体槽位再受各自干扰上限约束。
- 特定敌人可以通过专属能力增强机动性，例如更有效率的位移或明确自带移动的技能；这只是内容设计空间，不视为已批准任何具体能力、免费移动或数值。

- 预算为 0 或行动次数耗尽，按既有执行组规则结束；不以同名牌存在为由突破预算。
- 削减、偷走的 AP 不在规划、合并、失败回流或备用阶段返还。
- 行动开始前因缺牌等失败不扣费；主意图未花费 AP 回到残余池，不能直接扩大后一个独立主意图的预算；备用仍受自身上限与干扰限制。
- 已经支付并开始结算后，因护甲、抵挡、目标死亡等造成效果落空，不自动退款。
- 开场移动不得调用核心执行 resolver 提前判缺牌失败；即使后续核心行动失败，已付移动费用也不退款。
- 单个核心行动失败不取消所有其他独立主意图；有真实前置依赖的后续行动在自身执行时核验。

### D. 协作

- 协作预先协调角色、顺序与条件，通常的具体受害目标在执行时选择；可参考队友明确锁定的重击区域。协作不增加免费行动、不插队、不借用队友资源。
- 首次计划可统一协调；后续只有轮到正常规划的敌人可以更新自己的新声明，不得改写队友已经公开的声明。
- 计划必须引用参与者、具体声明版本和有效行动机会，避免把下一轮的同名动作误当成本轮承诺。
- 共享结果以行动完整结算后的真实位置、存活和效果为准；卡牌被提交不等于牵引成功，预期位置不等于实际位置。
- 队友被击杀或局势改变可使协作不能完成，但不能提前按手牌变化给核心意图判失败，不能把失败转化为队友免费追击。

## 三、实施前随计划审阅的技术细节

以下不是擅自追加的已定稿卡牌效果，须在执行前确认或采用所列推荐项。

1. **权重全为 0：**推荐生成“观望”的空声明，保留槽位索引及干扰兼容，不抽取零权重候选、不创造免费防御。
2. **评分与随机：**2026-10-02 后续设计已确认改为两层加权随机：先选择固定／自由方案，再选择具体组合或逐槽意图；执行目标与落点仍择优。此前最高分选意图的实现须迁移，详见新设计。
3. **制定阶段的可达性评估深度：**已确认不提前规划移动、不锁定通常目标，允许接近后攻击。推荐只读评估存在可达执行机会，不保存路径或目标；协作收益不能把不确定成功当成既成事实。具体搜索成本与保守边界实施前审阅，不恢复旧的预定移动步骤。
4. **方案预算替代核心合并：**2026-10-02 后续设计取消普通及核心意图的自动合并，以固定方案的预算分配和步骤依赖覆盖旧“大意图”；自由方案不合并。3＋1、4＋0 为预算上限配置，实际分配仍受总 AP、移动及干扰限制。
5. **首批内容迁移：**既有怪物配方数量、数值与特殊行动先保持，新增稳定标识并用诊断配置验证新系统；逐敌人的核心牌新配方、状态阈值及沉湖猎团两名敌人的完整设计另行确认，不能根据“核心为主”自行改数值或批量塞牌。
6. **倾向标签数值与迁移：**目标公式、收割目标 +12／+24 和档位边界已定；其他类别／移动修正及旧“残血固守／残血狂攻”等预设的等价迁移尚未定稿。诊断可使用显式测试加权参数，不把测试加分当成平衡定稿。不要直接将旧“残血狂攻”等同于“进攻型＋收割”，两者分别涉及自身与目标的生命条件。
7. **开场移动评分与内容迁移：**共享 AP、移动后分配、执行时规划已定。落点评分中安全、行动可用性与移动成本的具体权重，旧接近／逃离类别如何兼容展示，以及逐敌人增强机动的能力仍须审阅；不得把旧移动执行入口与新开场入口叠加，也不静默删除已有特殊能力。

## 四、现有代码依据与职责拆分

当前 `EnemyIntentPlanner` 按类别评分，缺少硬性零权重过滤；`EnemyIntentPlan` 主要存类别、预算与执行组；`TacticalEnemyBehavior` 执行时动态选行动。现有连携标签保存在单个执行组，不能直接作为跨单位的已完成事实。第一章精英池目前只有克拉肯，沉湖猎团尚无实际卡牌资源。

| 文件 | 改动职责 |
| --- | --- |
| `scripts/cards/card_data.gd`；`scripts/enemies/enemy_card_pool_entry.gd` | 增加稳定意图卡牌标识；重复实体与显示名称解耦 |
| 新 `scripts/enemies/enemy_intent_declaration.gd` | 公开招式、选目标时机、特殊锁定对象／区域、结果与次数；通常声明不保存预选目标 |
| 新 `scripts/enemies/enemy_intent_card_matcher.gd` | 当前手牌按稳定种类查询，不执行效果，不访问其他区域补牌 |
| 新 `scripts/enemies/enemy_behavior_state_profile.gd`、`enemy_behavior_state_service.gd` | 状态数据、转换条件和战术阶段偏好；只在规划入口更新，不重复实现通用性格标签 |
| 新 `scripts/enemies/enemy_tendency_rules.gd` | 标签定义、50%／25% 生命档位、触发条件、统一加法修正、去重及基础风格校验；只读评估，不出牌或修改意图 |
| 新 `scripts/enemies/enemy_target_selection_service.gd` | 合法敌对目标综合评分、稳定平局；兼容角色与陷阱，不替代友方选目标规则 |
| 新 `scripts/enemies/enemy_opening_movement_planner.gd` | 执行回合临场选择开场移动，考虑共享 AP 与后续招式；只返回行动方案，不支付、不调用核心执行检查 |
| 新 `scripts/enemies/enemy_intent_candidate_filter.gd` | 只读可用性、权重归零、虚拟手牌数量和预算投影 |
| 新 `scripts/enemies/enemy_core_intent_resolver.gd` | 执行时一次性验证和选择实体；不负责支付与实际效果 |
| 新 `scripts/enemies/enemy_coordination_plan.gd`、`enemy_coordination_service.gd` | 有期限的协作约定、声明版本与行动完成事实 |
| `scripts/enemies/enemy_intent_planner.gd`、`enemy_ai_profile.gd` | 配置风格与标签，编排状态、候选与声明，兼容未迁移预设；不承担运行时移动与目标评分细节 |
| `scripts/enemies/enemy_intent_plan.gd`、`enemy_intent_execution_group.gd` | 声明与旧类别接口兼容、预算、合并、失败收尾；不重复实现选牌 |
| `scripts/enemies/tactical_enemy_behavior.gd` | 编排一次性开场移动阶段、核心／普通行动分派，通过现有行动入口执行 |
| `scripts/enemies/enemy_data.gd`、`enemy_state.gd`、`enemy_deck_rule.gd`、两章 catalog | 固定配方、状态配置与稳定卡牌 ID 的接线，不擅改逐敌人配比 |
| `scripts/battle/battle_controller.gd` | 初始、回合末、移动及行动完成接线；不把评分、移动搜索、状态或协作逻辑放回主控 |
| `scripts/battle/ui/battle_detail_panel.gd`、`scripts/battle/battle_map_view.gd` | 只读展示状态、标签、招式、选目标时机、特殊锁定目标／区域、预算与失败原因 |

## 五、实施任务（尚未开始）

> 以下清单为原版实施任务，其落地情况见第八节。自动合并及统一 2 AP 槽位相关任务已被新方案设计取代，不应继续作为新版本验收要求；新版本验收重点见链接的设计文档。

### Task 1：稳定卡牌身份与公开声明模型

**Files:** 修改 `card_data.gd`、`enemy_card_pool_entry.gd`、`enemy_intent_plan.gd`；新建上表 declaration 与 matcher；新建 `tools/diagnostics/enemy_intent_contract_check.gd/.tscn`。

**Interfaces:** `CardData.intent_card_key: StringName`；`EnemyIntentCardMatcher.find_in_hand(unit: BattleUnitState, key: StringName) -> Array[CardData]`；`EnemyIntentDeclaration` 包含 `mode`（普通／核心／观望）、`category`、`card_key`、`target_ids: PackedInt64Array`、`target_cells: Array[Vector2i]`、`coordination_id: StringName`、`planned_action_count: int`、`status`、`failure_reason`、`declaration_serial: int`。Plan 新声明数组与旧类别列表保持一致，不改变游侠索引语义。

增加 `target_selection_timing`：默认 `EXECUTION`，特殊配置为 `DECLARATION_UNIT` 或 `DECLARATION_AREA`。默认声明的目标数组为空，执行结果另行记录，不把临时评分候选写回公开承诺。

- [ ] 写失败诊断：同 key 的两个实体都可匹配；显示同名但 key 不同不能互替；改变显示名不影响匹配；只在弃牌堆存在则返回 0；查询不改变手牌、预算或声明。
- [ ] 运行 `enemy_intent_contract_check.tscn`，确认行为断言红灯；实现最小身份与声明模型。
- [ ] 给两章生成的敌人牌和怪物资源分配稳定 key：静态资源使用项目内固定资源标识，动态牌使用目录中的内部 card ID；复制保留 key。不以翻译后的 `card_name` 创建新核心绑定。
- [ ] 兼容未设置新字段的既有普通意图；不让新核心牌静默退回显示名匹配。
- [ ] 覆盖默认核心不锁定目标，特殊单位／区域锁定可序列化且不可被预览修改。
- [ ] 重跑新诊断与 `enemy_intent_ai_check.tscn`，检查原普通意图、重复牌查找和槽位干扰仍成立；保存差异检查点，不自动提交。

### Task 2：状态、可复用倾向标签与固定配方支持

**Files:** 新 state profile／service、`scripts/enemies/enemy_tendency_rules.gd`；修改 `enemy_data.gd`、`enemy_state.gd`、`enemy_ai_profile.gd`、`enemy_deck_rule.gd`、`chapter_one_enemy_catalog.gd`、`chapter_two_enemy_catalog.gd`；新建 `tools/diagnostics/enemy_behavior_state_check.gd/.tscn`、`tools/diagnostics/enemy_tendency_check.gd/.tscn`。

**Interfaces:** `EnemyData.behavior_state_profile: EnemyBehaviorStateProfile`；`EnemyState.behavior_state_id: StringName`；`EnemyBehaviorStateService.choose_state(controller: BattleController, unit: BattleUnitState) -> StringName`，按 profile 的有序转换条件返回状态，不修改牌区；profile 明确状态 ID、允许类别、权重修正和公开说明。旧敌人无配置时使用原 AI profile。

**Tag interfaces:** `EnemyAIProfile.style_tag: StringName`（新配置为 `aggressive`／`defensive`／`balanced` 之一，空值仅兼容旧预设）、`tendency_tags: PackedStringArray`（首批 `finisher`／`keep_distance`）。`EnemyTendencyRules.intent_modifier(controller: BattleController, unit: BattleUnitState, candidate: EnemyIntentDeclaration) -> float` 与 `target_modifier(controller: BattleController, unit: BattleUnitState, target: BattleUnitState, category: int) -> float` 只返回标签修正，不包含基础分、状态分或协作分。统一规则表保存在该模块；同组基础风格冲突／未知标签须给出配置诊断，重复条件标签去重。

目标接口落地时将上述 `target: BattleUnitState` 扩展为支持角色与陷阱的公共目标类型或经类型验证的 `Variant`，不能只支持角色。新增 `enemy_target_selection_service.gd` 负责公式与排序，诊断纳入 `enemy_tendency_check`；意图规划与运行时执行调用不同入口，不能用评分代替执行合法性检查。

- [ ] 写失败诊断：固定配方的指定牌种类／数量跨种子不变，随机槽位数量不变；状态转换前后卡牌实体和各牌区不变。
- [ ] 写状态诊断：用测试专用“围猎／自保／孤猎”配置，正常规划入口按同伴存活和测试阈值转换；手牌变化与 UI 查询不直接改变已公开意图。测试阈值不是沉湖猎团正式数值。
- [ ] 写标签失败诊断：相同情境下进攻型的攻击修正为正、防御修正为负；防守型反向偏好；均衡型攻守偏置为 0；收割仅在存在合格目标时生效，避近仅在贴身条件成立时生效。
- [ ] 覆盖重复标签只计一次、不同标签修正相加、标签顺序不影响结果、基础风格非法配置被报告；两名不同敌人在等价情境下同一标签的修正一致。
- [ ] 生命上限 100、当前生命 51／50／26／25／1 时，收割目标修正分别为 0／12／12／24／24，无标签均为 0；另测变化上限、非整除上限、陷阱 1／1 耐久不算残血。死亡对象排除。
- [ ] 覆盖第一节示例 16／24／22 分、低仇恨可胜出、负分合法目标仍可选、同分依次按仇恨／距离／稳定顺序排序；非法目标不能凭高分入选，友方治疗不使用此公式，无重复残血偏置。
- [ ] 运行状态诊断确认红灯，再实现数据驱动状态服务和牌组配置校验；复用现有 `fixed_cards`／`category_slots`，不再做平行牌组生成器。
- [ ] 运行 `enemy_tendency_check.tscn` 确认行为红灯，再实现统一标签规则与新旧配置互斥入口；标签评分不得读写牌区、改变状态、调用出牌或消耗 RNG。
- [ ] 保留两章现有敌人的配方数量、特殊能力与数值；缺少逐敌人新配方时不进行内容重配。
- [ ] 覆盖旧预设修正与标签不重复加权，未迁移敌人保持旧特性；映射不完整时不擅自迁移。重跑标签、状态、第一章及第二章敌人诊断，验证无免费补牌、无重生成牌组；保存检查点。

### Task 3：制定阶段的严格可用性过滤

**Files:** 新 candidate filter；修改 `enemy_intent_planner.gd`、`enemy_ai_profile.gd`、`enemy_intent_plan.gd`；新建 `tools/diagnostics/enemy_intent_availability_check.gd/.tscn`。

**Interfaces:** `EnemyIntentCandidateFilter.evaluate(controller: BattleController, unit: BattleUnitState, candidate: EnemyIntentDeclaration, planning_context: Dictionary) -> Dictionary`，返回 `available: bool`、`weight: float`、`reason: StringName`。`planning_context` 包含 `virtual_card_counts`、`projected_slot_budgets`、`prior_steps`；只读现实状态，投影写在局部上下文。

`prior_steps` 仅用于已声明行动依赖，不保存提前规划的开场路径／通常目标。预算投影仅做可能性判断，实际预算在执行回合移动完整结算后分配。

- [ ] 写失败诊断：基础权重 100 但无对应手牌，输出权重 0 且不会入选；牌只在牌库中也为 0；状态禁用亦为 0；可用候选优先于所有零权重候选。
- [ ] 覆盖仅一张实体不能规划两个各耗一张的核心行动，两张同种实体可以；合并的两个 2 AP 槽位可支持一张 4 AP 核心牌，单槽不行。不得把当前回合末已归零的 `current_ap` 当作下回合必定 0 AP。
- [ ] 覆盖当前超射程但存在合理开场移动机会的攻击不会一律被过滤；制定结果不含预定移动路径或通常目标。不预测未来随机抽牌补足卡牌数量，协作投影不替代实际成功事实。
- [ ] 运行诊断确认红灯，再接入“筛选 → 基础／状态／统一标签／协作加法评分 → 选择”，确保任何后续评分都不能使不可用候选重新变成正权重。
- [ ] 覆盖进攻型缺攻击牌仍为 0、避近但无撤退路径时可选择其他可用意图；收割同时影响类别和合法目标，不能只选收割类别却无差别选择满血目标。
- [ ] 添加近处高生命、远处 50% 残血、另一处 25% 残血及不同仇恨的目标组合，分别记录距离、仇恨处理和条件标签贡献；潜行单位与陷阱沿用其真实仇恨等级，不能因收割只读取角色而破坏既有对象目标规则。
- [ ] 覆盖空手但可基础移动／攻击、全候选为 0 时观望、连续预览不变更 RNG／手牌／意图。重跑现有 AI 意图与配方诊断，保存检查点。

### Task 4：核心执行、同种替换与预算收尾

**Files:** 新 core resolver；修改 `tactical_enemy_behavior.gd`、`enemy_intent_plan.gd`、`enemy_intent_execution_group.gd`；扩展 contract 与既有 AI 诊断。

**Interfaces:** `EnemyCoreIntentResolver.resolve(controller: BattleController, unit: BattleUnitState, declaration: EnemyIntentDeclaration, ap_budget: int) -> Dictionary`，返回 `action: EnemyIntentAction`（可为空）、`failure_reason: StringName`；只允许由真实执行入口调用。执行器负责状态转为执行中／失败，支付仍走现有 `play_card` 等入口。

- [ ] 写诊断：制定时有两张同种牌，弃掉一张后可用另一张；全弃后补回一张，执行成功；全弃未补，只有执行到该动作时失败；不能用牌库或弃牌堆同种牌救场。
- [ ] 记录 resolver 调用次数：弃牌、抽牌、放逐、状态变化和 UI 刷新均为 0；执行该核心行动一次为 1；失败后同一行动不重试。多个独立行动分别判断。
- [ ] 写预算断言：4 AP 不移动分给两个主槽各 2；移动花 1 后分为 2＋1；总量 4、已偷 1、移动花 1 后可分总量为 2，并受受损槽上限约束。首槽缺牌未支出不扩大第二槽，残余仅供备用；偷取量不重复扣或回流，付费后抵消不退款，连续 0 AP 行动仍受组 8 次上限限制。
- [ ] 红灯后实现核心／普通分支；核心支付前冻结本次实际实体和声明约束，经原行动栈提交，不在支付后再扫描同名牌偷换实体。
- [ ] 覆盖兼容／不兼容核心合并、明确次数、目标失效／预算不足、失败不修改其他特殊锁定目标；普通动态选牌仍受类别约束。
- [ ] 覆盖通常核心执行时选择新出现的合法残血目标，意图 2 按意图 1 完整结算后的场面选择；特殊锁定单位失效不替换，固定区域不随移动平移。标签不更换核心牌种类／类别，不触发提前缺牌检查。
- [ ] 重跑 `enemy_intent_ai_check.tscn`、新 contract 诊断、游侠陷阱及现有 AP／眩晕相关诊断，保存检查点。

### Task 5：开场移动、时机与协作服务接线

**Files:** 新 coordination plan／service；修改 `enemy_intent_planner.gd`、`tactical_enemy_behavior.gd`、`battle_controller.gd`；检查现有 `enemy_rule_dispatcher.gd`、两章 rules 的特殊行动接线；新建 `tools/diagnostics/enemy_coordination_check.gd/.tscn`。

同时新增 `scripts/enemies/enemy_opening_movement_planner.gd`、`tools/diagnostics/enemy_opening_movement_check.gd/.tscn`，调整 `enemy_intent_plan.gd` 的执行准备入口，避免开场移动前后重复扣除 `stolen_ap_total`。

**Interfaces:** `EnemyCoordinationPlan` 保存计划 ID、参与者 ID、各参与声明序号、有效的角色行动序号、目标／区域和执行结果。`EnemyCoordinationService.prepare_for_lock(controller: BattleController, unit: BattleUnitState) -> Dictionary` 返回只用于本次规划的协调上下文；`record_completed_action(controller: BattleController, unit: BattleUnitState, declaration: EnemyIntentDeclaration) -> void` 在完整行动终结点读取实际战场结果，不触发出牌。服务实例按战斗持有，不使用跨战斗全局状态。

- [ ] 写失败诊断：首次计划在全部开战效果完成后锁定；回合末派生弃牌／抽牌完成后才制定下一意图；下次回合开始抽牌不触发重新制定；AP 分配必须在开场移动及全部派生效果完成后进行。
- [ ] 开场移动规划只在真实执行回合读取当前场面，可返回不动；同一回合阶段只能进入一次。覆盖回合间目标移位后采用新路线、移动中地表／眩晕／死亡结算、共享 AP 不足、无路可走及无收益移动不耗尽核心费用。
- [ ] 覆盖已偷 AP 不能用于移动且只扣一次，保留单槽削减；移动不调用核心 resolver，后续缺牌不退移动费；通用移动不在意图间重复，自带位移的卡牌仍可正常使用。
- [ ] 红灯后实现独立移动规划模块（只返回行动或不动），执行器经既有付费和完整行动栈入口提交；主控仅安排阶段。专属机动能力走明确配置，不引入全敌人免费移动。
- [ ] 用测试牌模拟拉拽与固定区域攻击：行动提交时不写“拉入成功”，所有后续地表／死亡／位移结算结束后按实际结果写入；顺序不满足的协作不插队、不执行免费追击。
- [ ] 覆盖伙伴死亡、提前消费协作、过期声明、角色额外行动机会和新旧轮次交错；一个角色重新锁定只更新自己，不改写队友已公开卡牌、目标与干扰预算。
- [ ] 红灯后接线到真正的完整结算边界，必要时使用已有行动栈终结回调；不能仅依赖 `play_card`／`perform_strike` 的返回值。
- [ ] 保留第一章换武器、第二章 `forced_steps` 与显化原有语义；新核心行动不得借特殊步骤绕过预算，也不能为迁移方便删除既有特殊能力。
- [ ] 重跑开场移动、协作、两章敌人、contract 与行动栈相关诊断，保存检查点。沉湖猎团仅用测试配置，不登记正式遭遇。

### Task 6：公开展示、全量回归与交付

**Files:** 修改 `battle_detail_panel.gd`、`battle_map_view.gd`、`enemy_intent_plan.gd` 的展示方法，按需复用既有格式化模块；扩展 contract／availability／coordination 诊断；新增报告 `docs/superpowers/reports/2026-10-01-enemy-intent-state-review.md`（完成实现后再创建）。

**Interfaces:** 保留 `get_primary_slot_display(index)`、`get_fallback_display()`、`get_compact_execution_display()` 的只读职责；详情显示行为状态、基础风格与条件倾向标签的公开说明，意图显示类别、核心牌名、公开目标／区域、预算和实际失败原因。渲染不调用执行 resolver，不根据实时标签条件重写已公开声明。

通常意图标注“执行时选择目标”，只有特殊意图显示锁定目标／区域。移动前不得把预算投影视为已经分配；如展示估计需明确区分。UI 不提前运行移动规划并伪装成锁定路线。

- [ ] 写失败诊断：尚未执行时即使手牌暂时为空，也显示原声明而不是“缺牌失败”；执行失败后才显示原因；预算削减始终可见；普通意图继续显示类别。
- [ ] 红灯后接入 UI；核验通常意图无假锁定目标，特殊目标与区域高亮不被悬浮、同名替换、队友刷新或自身移动改写。
- [ ] 验证状态与标签分栏表达，均衡型说明不宣称均匀随机；重复悬浮标签不改变评分结果、RNG 或公开意图。标签详细说明放详情，避免挤满地图短标签。
- [ ] 运行下面的新旧专项与全量非视觉诊断，检查退出码、完成标记和错误日志；不预填“全部通过”，不沿用旧回归数作为本轮结果。
- [ ] 逐条复核 Global Constraints、第三节裁定和 Review Focus，在报告记录真实通过项、未完成内容迁移和独立环境／清理告警。
- [ ] 只在全部授权范围完成后更新本文任务状态；交付审查结果，提交／推送另行由用户授权。

## 六、验证命令与验收标准

工作目录固定为实际项目根目录。以下 Godot 路径为此前使用位置，执行前先确认仍存在；沙箱阻止运行时申请权限，不把环境失败当作行为失败。本次写计划不运行游戏测试。

```sh
"/Users/zhengce/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot" --headless --path . --editor --quit
"/Users/zhengce/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot" --headless --path . tools/diagnostics/enemy_intent_contract_check.tscn -- --main-menu-diagnostics
"/Users/zhengce/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot" --headless --path . tools/diagnostics/enemy_behavior_state_check.tscn -- --main-menu-diagnostics
"/Users/zhengce/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot" --headless --path . tools/diagnostics/enemy_tendency_check.tscn -- --main-menu-diagnostics
"/Users/zhengce/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot" --headless --path . tools/diagnostics/enemy_intent_availability_check.tscn -- --main-menu-diagnostics
"/Users/zhengce/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot" --headless --path . tools/diagnostics/enemy_coordination_check.tscn -- --main-menu-diagnostics
"/Users/zhengce/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot" --headless --path . tools/diagnostics/enemy_opening_movement_check.tscn -- --main-menu-diagnostics
"/Users/zhengce/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot" --headless --path . tools/diagnostics/enemy_intent_ai_check.tscn -- --main-menu-diagnostics
sh tools/diagnostics/run_headless_checks.sh "/Users/zhengce/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot"
git diff --check
```

- 新 `.gd/.tscn` 诊断须沿用现有 `_exit_code`、失败日志与显式完成标记模式；同名脚本配场景，不因脚本未被加载而假绿。
- 新场景分别输出 `ENEMY_INTENT_CONTRACT_DIAG: completed`、`ENEMY_BEHAVIOR_STATE_DIAG: completed`、`ENEMY_TENDENCY_DIAG: completed`、`ENEMY_INTENT_AVAILABILITY_DIAG: completed`、`ENEMY_COORDINATION_DIAG: completed`、`ENEMY_OPENING_MOVEMENT_DIAG: completed`。通过要求退出 0、有完成标记、无 SCRIPT ERROR／Parse Error／失败断言。
- 全量脚本自动发现非视觉场景；仍需检查新增场景各自的完成标记，不能只凭总退出码。
- 补测已有 `chapter_one_enemy_check.tscn`、`chapter_two_enemy_check.tscn`、`ranger_traps_check.tscn`、`druid_whisper_target_edges_check.tscn` 及预算／眩晕诊断，以保护跨系统行为。
- 人工验收至少包括：核心意图、状态与倾向标签详情可读、目标／区域承诺稳定、同名替换成功、执行时缺牌失败、游侠偷 AP 可破坏行动、协作不能免费追击、不同标签在等价合法局面体现预期偏好而不突破硬约束。

## 七、本次保存与后续边界

- 已完成：记录制定／执行两次不同用途的检查、风格与倾向标签、目标综合公式和收割 +12／+24 档位；补入先临场移动并消耗总 AP、移动后分配预算、通常目标执行时选择及特殊沉重意图提前锁定的例外，更新模块拆分和验收任务。
- 未完成且未获本次授权：任何代码或资源实施、沉湖猎团正式卡牌／状态阈值／配方、第二组精英设计、提交与推送。
- 执行前先审阅第三节技术细节并确认实施范围，再选择本会话执行或多智能体方式。此前其他任务的执行授权不自动延续到本计划。

## 八、2026-10-02 实施与测试版配置

本节为后续落地记录，覆盖前文“尚未授权实施”的历史状态；不表示授权提交、推送或新精英内容设计。

### 实际模块边界

- `EnemyData.intent_tags`、`behavior_pool`、`behavior_options`、`behavior_states` 保存敌人的公开配置；两章 catalog 的 `INTENT_CONFIG` 逐敌人列出标签与行为池。
- `enemy_tendency_rules.gd`：标签生效条件、去重、加法修正、残血档位和展示名称。
- `enemy_behavior_rules.gd`：行为池展开、行为选项与效果分派；核心使用真实手牌，基础攻击走现有攻击入口。
- `enemy_declaration_planner.gd`／`enemy_intent_candidate_filter.gd`：声明制定、硬性可用性过滤、虚拟手牌计数、正权重选择；不保存通常目标或移动路线。
- `enemy_core_intent_resolver.gd`／`enemy_target_selection_service.gd`：执行时验证同种手牌、合法目标与统一选目标。
- `enemy_opening_movement_planner.gd`／`enemy_intent_executor.gd`：开场移动及逐意图执行，偷取只扣一次，移动后分配预算。
- `enemy_behavior_state_service.gd`／`enemy_coordination_service.gd`：只在规划入口更新行为状态、绑定参与者与声明版本、记录完整行动后的真实位置；状态定义直接放敌人配置，不再额外创建平行 profile 资源。
- `EnemyIntentPlan` 继续负责槽预算、兼容合并与展示；`BattleController` 只增加开战／回合末完整结算后的流程衔接。
- 通用 `BattleActionFrame.after_settlement()` 将流程续接标记为结算屏障，`BattleResolutionRunner` 优先结算普通行动帧及其后代；开战锁定、回合末锁定、下一次敌方决策都使用该屏障，仍受原队列上限与选择暂停机制约束。
- `battle_target_projection.gd` 只提供假想起点的距离、射程与视线计算；目标权限仍经过原完整目标校验入口。主控相应入口增加可选起点参数，不包含敌人评分或路线决策。

### 测试版数值（不是最终平衡值）

类别顺序统一为：接近、防御、攻击、功能、施咒、逃离、收割。

| 项目 | 修正值 |
| --- | --- |
| 类别基础权重 | 8、5、10、7、4、1、3 |
| 进攻型 | +3、−3、+4、0、0、−3、+2 |
| 防守型 | −3、+5、−2、+1、0、+2、−1 |
| 均衡型 | 全 0 |
| 收割（存在 ≤50% 生命的敌对目标时） | 0、0、+1、0、0、0、+6 |
| 避近（相邻存在敌对目标时） | −3、+1、−2、0、0、+6、0 |
| 残血固守（自身 ≤35%，保留旧预设特色） | −2、+12、−4、+2、0、+6、−2 |
| 残血狂攻（自身 ≤35%，保留旧预设特色） | +3、−6、+10、+1、0、−3、+12 |

核心候选额外使用现有卡牌类别评分；每次重复类别的主意图扣 3、备用扣 5。先过滤不可用候选，再相加，只取最高正分；没有正分则观望。准备牌的既有后续联动偏好保留。新配置不再同时叠加旧 profile 的性格数值。

敌对目标公式仍为 `20×实际仇恨 − 2×六边形距离 + 收割档位修正`；收割 +12／+24，其他标签不额外加入残血目标偏置。相同牌的目标先按公式选定，再比较不同牌的行动价值。

开场移动以有效射程、安全距离、AP 成本为测试评分；优先保留首个已声明行动所需费用，不设通用免费额度。既有鱼叉鱼人的回 AP、刑罚骑士的移动距离加成等继续通过原角色能力生效。

### 配置用法

- 标签必须恰有一种基础风格：`aggressive`、`defensive`、`balanced` 三选一；可追加 `finisher`、`keep_distance`，旧自身残血特点用 `wounded_guard`、`wounded_berserk`。制定入口检查未知标签与风格冲突；非法配置记录 `runtime_state.intent_configuration_errors` 和日志，返回观望，不叠加冲突风格。
- 行为池 `cards`：允许手牌中已登记种类的卡牌行为；`attack`／`defend`／`utility`／`curse`／`harvest`／`approach_card`／`retreat_card` 限定卡牌类别；`basic_attack` 允许武器基础打击；`card:<稳定种类键>` 可限定指定牌。
- 普通卡牌的稳定键使用资源路径，动态第一章职业牌用 `chapter_one:<内部ID>`，第二章动态牌用 `chapter_two:<效果种类ID>`；复制继承键，显示名改变不改变核心绑定。
- `behavior_options` 按稳定卡牌键配置：`target_timing` 为 0（执行时选择，默认）、1（提前锁定单位）、2（提前锁定区域）。特殊锁定无合法目标时不制定；不为现有敌人擅自增加沉重能力。
- 协作选项为 `coordination_id`、`provides`、`requires`，绑定具体友军及其声明版本；`provides_outcome` 默认为 `target_moved`，也支持 `target_damaged`。提交前保存目标状态，完整连锁结束后确认实际位移／生命减少才发布结果；空转、阻止效果、死亡目标、未知结果类型不发布。结果引用包含目标位置，位置再次变化后旧位置条件失效。实际沉湖猎团的配方、状态阈值、卡牌和协作效果仍须后续定稿，不新增正式遭遇。
- `behavior_states` 是有序字典列表，支持 `id`、`health_at_most`、`partner_tag`／`partner_alive`、`allowed_categories`、`modifiers`；状态转变不改牌组或牌区。
- 虚拟手牌核算在本次规划内记录已消耗的可用实体 ID，避免同种牌中仅一张可用时重复承诺；公开声明仍只绑定种类，执行时允许其它同种实体替换，不实际预留手牌。
- 同一敌方回合内，卡牌的组合标签在完整结算后写入 `settled_combo_tags`，后续主意图与备用意图均可读取；新执行回合清空。组合依赖不合并不兼容的 AP 池。

### 验证与兼容

- 新诊断集中在 `tools/diagnostics/enemy_intent_v2_check.gd/.tscn`，替代原计划中多个薄诊断场景；旧 `enemy_intent_ai_check` 保留预算与旧配置兼容覆盖。旧权重专用测试显式选择旧配置路径，新敌人生成走新版声明。
- 已观察到 RED→GREEN：缺失子系统、无合法区域却被接近性误判为可用、禁用行动类别未过滤、回合末治疗派生弃牌后再锁定、开战装备派生结算、协作声明版本。
- 新专项还覆盖：同种实体替换／补回、牌库不能救场、虚拟数量、高费合并只用一张牌、实时／沉重目标差异、低仇恨胜出、残血边界、陷阱耐久比例、实际移动支付与完整 AP 结算后才分配、状态不改手牌。
- 最终全量非视觉回归：78 通过、0 失败，进程退出 0；新增与旧意图专项均出现完成标记。最终日志：`/private/tmp/mydeck-intent-release-suite-summary.log`，逐项日志：`/private/tmp/mydeck-intent-release-suite/`。已修改和新增文件的差异空白检查均通过。
- 原有 ObjectDB、RID、资源退出清理告警仍存在；不将此类告警包装成无告警通过。当前仅补充详情文字，未宣称图形渲染人工验收完成。

### 独立审查修正记录

2026-10-02 完成一次只读独立审查；发现 6 项重要边界和 2 项配置／扩展边界，已逐项修正并增加专项断言：

1. 普通 FIFO 会在触发的行动帧后代之前继续敌人决策；新增通用结算屏障，覆盖嵌套行动帧以及开战锁定。
2. 不可移动且超射程、禁用攻击模式的基础攻击仍能被制定；改为完整当前／可达起点合法性验证。
3. 移动预判绕过隐蔽、披夜与视线遮挡；复用完整目标校验，专项覆盖禁止与解除条件。
4. 同种牌的一张可用实体可能被承诺两次；虚拟消耗按实际可用实体核算。
5. 空转拉拽错误发布协作成功；按配置的实际结果确认，保持声明版本隔离。
6. 规划与执行的组合标签作用域不一致；统一为本次回合完整结算后的标签，不扩大合并条件。
7. 标签冲突只在诊断中检查；将校验接到真实规划入口。
8. 显式多行动声明执行一次后停留在 executing；未完成计数时恢复 pending。

额外关联修正：基础攻击行动允许有效的战场对象目标，避免按仇恨选中陷阱后被提交校验拒绝。

失败证据：`/private/tmp/mydeck-intent-review-red.log`、`/private/tmp/mydeck-intent-combo-red.log`；修正后专项：`/private/tmp/mydeck-intent-review-complete.log`、`/private/tmp/mydeck-intent-target-edges.log`。审查者未运行游戏；测试由主执行者运行。中间全量为 77 通过、1 失败：旧“三主意图”断言将合法的观望备用意图视为无效；已维护断言，仍严格检查槽数量、声明存在及类型一致性，未放宽生产可用性规则。最终全量见上文。

本轮验收边界：模块接线、声明时机、候选过滤、目标公式、移动与 AP、兼容合并、协作结果接口、配置与详情文字均已实现并通过非视觉诊断。保留既有真实牌组、手工旧意图及特殊预备步骤，不增加沉湖猎团正式遭遇。旧战术评分表的名称分类未整体迁移；新／改名内容仍需维护类别元数据。最终数值平衡、正式协作敌人设计、渲染 UI 人工验收、提交和推送不在本轮完成声明中。
