# 敌人现状

[更新日志](CHANGELOG.md) · [更新计划](PLAN.md) · [玩家牌与诅咒](../card_lists/README.md)

2026-12-17 核对。按正式冒险的[出场快照](../../scripts/adventure/adventure_enemy_snapshot.gd)与[招式目录](../../scripts/enemies/enemy_move_catalog.gd)统计。两章共 **23 种可直接出场的敌人**，另有灰垒圣骑转阶段后的军神圣骸。24 个形态条目共绑定 90 个招式 ID，另有 11 个通用施咒招式和 3 个遗兵招式。召唤物、备用模板与废案不另计入编队。

[行动与预警](#move-resources) · [危险与施咒](#danger-casting) · [第一章编队](#chapter-one) · [沉湖猎团](#sunken-hunt-intents) · [法拉克斯](#phalanx) · [主祭](#high_priest) · [渊鳞](#abyss_scale) · [第二章编队](#chapter-two) · [鬼灵骑士](#spectral_knight) · [军士长小队](#sergeant) · [灰垒圣骑与军神圣骸](#boss-miracles)

<a id="move-resources"></a>

## 看懂一轮行动

1. **声明。** 敌人没有真实手牌。按当前武器、阶段、剩余次数与可达性筛出招式，再按权重抽选。普通候选基础权重 10，修正看上次声明。某招被打断，下一次仍按已经声明过它处理。没有合法候选时游荡，只按风格走位。
2. **开场走位。** 执行时再选落点。每个自身回合的基础移动距离为 2＋⌊敏捷÷3⌋。先为计划动作预留 AP，普通移动够不到合适落点时才考虑花费 2 AP 疾跑，增加一份移动上限。标明原地起手的招式跳过这一步。招式本身的冲锋、转移仍按正文处理。
3. **逐步执行。** 每步重验当前 AP、目标、射程、阻挡和使用次数。实际发动才付费、消耗次数，走共用[出牌结算](../card_lists/README.md#action-kinds)。一步及其所有触发、死亡检查结清后再处理下一步。指定继承目标的追击不能换人。
4. **收尾。** 开场和收尾共用移动距离与每回合一次的疾跑机会。即使 AP 用尽，也可走完剩余距离。带【收尾·驻足】则停步。没有备用出牌。军令、追加意图和召唤物另见对应敌人。

查实现可从[选招](../../scripts/enemies/enemy_move_planner.gd)、[走位](../../scripts/enemies/enemy_move_position.gd)、[执行](../../scripts/enemies/enemy_move_executor.gd)、[追加意图](../../scripts/enemies/enemy_additional_intent.gd)进入。

<a id="threat-preview"></a>

### 仇恨、点名和锁区

| 战场提示 | 已经确定的内容 | 玩家可以怎样应对 |
| --- | --- | --- |
| 实时第一仇恨 | 当前最受关注的目标。普通招式执行时再选合法目标 | 拉开距离、改仇恨或利用遮挡 |
| 点名，范围以黄色虚线提示 | 锁定角色。方向或范围可随其移动，目标失效则失败 | 引开攻击方向，让队友离开波及区 |
| 锁区，红色实线 | 锁定地格或路线。原目标离开仍按公开格结算 | 离开红区，必要时阻止敌人到达指定起点 |

[目标评分](../../scripts/enemies/enemy_target_selection_service.gd)为 20 × 仇恨等级 − 2 × 六边形距离 ＋ 条件倾向 ＋ 4 × 可用协攻层数。收割倾向对半血及以下加 12 分，四分之一血及以下改加 24 分。同分优先仇恨高、距离近者，再按角色优先和稳定 ID 排序。第一仇恨可以与点名不同。[潜行](../card_lists/README.md#ranger)时位置可见，招式暂不公开。解除潜行后才公开并锁定显式目标。

### 位移与拦截

- 选敌冲锋先确定目标与合法落点，路径可以被阻断。六向冲锋沿一个六边格方向前进，途经与碰撞效果看具体招式。「撞开」将挡路角色向路线两侧击退。
- 护卫只代受符合条件的单体武器打击，一次确定一名承受者，不连锁。借机攻击由招式授予。只有移动者本人因此损失生命才截停，护甲完全挡下或他人代受时继续移动。

<a id="danger-casting"></a>

## 危险与施咒

冒险按[敌人本身的阶级](../../scripts/adventure/adventure_battle_danger_service.gd)提高生命和伤害。鱼人冠军在混合战和主祭战里都按强怪算，普通随从不会因为加入强怪编队而升阶。

| 阶级 | 生命 | 伤害 | 适用对象 |
| --- | --- | --- | --- |
| 普通、爪牙 | — | — | 两章普通士兵、鱼人和遗兵等 |
| 强怪 | +35% | +15% | 冠军、祭司、鱼人护卫、刑罚骑士、执旗官 |
| 精英 | +50% | +20% | 沉湖猎团、法拉克斯、军士长三人组、鬼灵骑士 |
| 首领 | +60% | +25% | 大湖主祭、渊鳞、灰垒圣骑与军神圣骸 |

阶级和危险度的百分比相加。生命向上取整，伤害四舍五入，最后加受咒固定值。固定伤害、环境伤害、自伤与直接失去生命均不吃伤害提升。例如危险 12 时，渊鳞的生命为 100 × (1 + 60% + 20%) = 180。撞礁仍损失 6 点。

[地图危险度](../../scripts/adventure/adventure_danger_service.gd)在 0～5 无加成，6／12／18／24 起对敌方生命和伤害分别提高 10%／20%／40%／60%。每跨过一个门槛，排入一个倒计时为 2 的强化。新进入的非首领战同时推进各项倒计时，每战最多兑现最早的一项。首领与重开不消耗次数。

[受咒者](../../scripts/adventure/adventure_battle_danger_service.gd)按编队中预设的位置固定，表中用粗体标出。第一章额外生命 +6、伤害 +1，第二章 +10、+2。未被危险强化的精英战有 50% 概率携咒，已强化时不再抽第二次。首领带专属诅咒。胜利后可指定一名队员获得本场诅咒或放弃，打断施咒不影响领取。

[普通施咒](../../scripts/enemies/enemy_curse_rules.gd)初始权重 10，尚可使用时每次声明其他招式加 10，声明施咒后重置。不休在自身生命严格低于 25% 时额外加 100。每场一份，实际发动消耗机会。被打断不会强制重试。弱怪施咒单独占一轮，沉锚者、法拉克斯、鬼灵骑士和军士长有专属安排。玩家版的业和报见[诅咒池](../card_lists/README.md#curse-pools)。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [鲜血之业](../../resources/enemy_moves/curse_blood.tres)<br>[neutral_002](../../resources/cards/curse_industry_blood.tres) | 0 | — | 失去5点生命。对范围3内的所有敌人造成12点固定伤害，恢复等同于这些敌人因此实际失去的生命总和的生命值。 |
| [跛行之业](../../resources/enemy_moves/curse_cripple.tres)<br>[neutral_004](../../resources/cards/curse_industry_cripple.tres) | 0 | — | 对范围4内的1名敌人造成10点固定伤害，将其向你【牵引】3格，并施加【定身】。 |
| [凭依之业](../../resources/enemy_moves/curse_possession.tres)<br>[neutral_011](../../resources/cards/curse_industry_possession.tres) | 0 | — | 选择范围3内的1名敌人。令其对武器范围内最近的1名其他友军进行1次伤害+6的武器打击。若没有合法目标，令其对自身造成等于当前攻击值+6的伤害。 |
| [不休之业](../../resources/enemy_moves/curse_unrest.tres)<br>[neutral_015](../../resources/cards/curse_industry_unrest.tres) | 0 | — | 将你的当前生命设为1，获得2层【坚韧】。对武器范围内的1名敌人连续进行2次武器打击。 |
| [溺亡之业](../../resources/enemy_moves/curse_drowning.tres)<br>[neutral_019](../../resources/cards/curse_industry_drowning.tres) | 0 | 锁区、原地起手 | 选择范围4内的1格，对该格及周围两圈内的所有敌人施加2层【眩晕】，然后对范围内所有地格施加水元素。 |
| [孤绝之业](../../resources/enemy_moves/curse_isolation.tres)<br>[neutral_020](../../resources/cards/curse_industry_isolation.tres) | 0 | — | 对范围4内的1名敌人造成8点固定伤害。若其范围2内没有其他友军，则改为造成18点固定伤害。 |
| [鳞化之业](../../resources/enemy_moves/curse_scale.tres)<br>[neutral_021](../../resources/cards/curse_industry_scale.tres) | 0 | — | 获得15点护甲。直到你的下个回合开始，伤害减免+3。 |
| [殉道之业](../../resources/enemy_moves/curse_martyrdom.tres)<br>[neutral_022](../../resources/cards/curse_industry_martyrdom.tres) | 0 | — | 失去3点生命，施展【圣盾奇迹】。 |
| [施舍之业](../../resources/enemy_moves/curse_alms.tres)<br>[neutral_023](../../resources/cards/curse_industry_alms.tres) | 0 | — | 失去3点生命，施展【圣杯奇迹】。 |
| [升天之业](../../resources/enemy_moves/curse_ascension.tres)<br>[neutral_024](../../resources/cards/curse_industry_ascension.tres) | 0 | 锁区、原地起手 | 失去3点生命，施展【圣翼奇迹】。 |
| [裁决之业](../../resources/enemy_moves/curse_judgment.tres)<br>[neutral_025](../../resources/cards/curse_industry_judgment.tres) | 0 | 锁区、原地起手 | 失去3点生命，施展【圣剑奇迹】。 |

**下表读法**　招式名链接到独立招式资源，编号链接到每一步的动作牌。AP 按步列出。除特别标注外，招式可在开场走位，目标在执行时选择。驻足只禁止收尾移动。「隔一次声明」表示该招刚声明过，下一次常规选择权重为零。军令可另行锁定格位或单位。生命一栏按 1 级、默认难度、危险 0、未受咒列出，箭头表示阶级加成前后。原值为基础生命加 3 倍力量。招式正文不含阶级与危险增幅。武器列为初始主手的基础伤害与射程，不含属性加值。详见[生命计算](../../scripts/enemies/enemy_state.gd)。

<a id="chapter-one"></a>

## 第一章

**得水**　敌人在水地表上结束自身回合，下一个自身回合移动距离 +1、伤害 +2。中途离水不丢失，连续在水上结束回合只续期。固定伤害不增加。鱼人祭司和大湖主祭仍在自身回合开始时向脚下施水。

第一章精英在[首次实际进入](../../scripts/adventure/chapter_one_elite_selection.gd)时抽取，排除上次精英。只有一个候选仍消耗一次敌人序列。沉湖猎团与法拉克斯均已入池。

[本章出场目录](../../scripts/enemies/chapter_one_enemy_catalog.gd)按槽位列出，同名敌人各占一位。首领栏的粗体为专属诅咒来源。

| 层级 | 成员与受咒者 | 遭遇 ID |
| --- | --- | --- |
| 弱 | **[饥饿鱼人](#hungry_fish)**、[饥饿鱼人](#hungry_fish) | `double_hungry` |
| 弱 | [饥饿鱼人](#hungry_fish)、**[鱼叉鱼人](#harpoon_fish)** | `harpoon_patrol` |
| 弱 | **[流寇刀手](#bandit_blade)**、[流寇弩手](#bandit_bow) | `bandit_pair` |
| 混合 | **[鱼人祭司](#fish_priest)**、[饥饿鱼人](#hungry_fish)、[饥饿鱼人](#hungry_fish) | `priest_school` |
| 混合 | **[鱼人冠军](#fish_champion)**、[饥饿鱼人](#hungry_fish) | `champion_guard` |
| 混合 | **[流寇刀手](#bandit_blade)**、[流寇弩手](#bandit_bow)、[饥饿鱼人](#hungry_fish) | `bandit_school` |
| 强 | **[鱼人冠军](#fish_champion)**、[鱼人祭司](#fish_priest) | `champion_priest` |
| 强 | **[鱼人冠军](#fish_champion)**、[鱼人护卫](#fish_guard) | `champion_bodyguard` |
| 强 | **[鱼人祭司](#fish_priest)**、[鱼人护卫](#fish_guard) | `priest_bodyguard` |
| 精英 | **[法拉克斯](#phalanx)** | `phalanx_elite` |
| 精英 | [持钩猎手](#drowned_hunter)、**[沉锚者](#sunken_anchor)** | `sunken_hunt_elite` |
| 首领 | **[大湖主祭](#high_priest)**、[鱼人冠军](#fish_champion)、[鱼人护卫](#fish_guard) | `high_priest_boss` |
| 首领 | **[渊鳞](#abyss_scale)** | `abyss_scale_boss` |

| 单位 | 生命 | 力／敏／智 | 武器伤害／射程 | 特点 |
| --- | --- | --- | --- | --- |
| [流寇刀手](#bandit_blade) | 18 | 3／7／2 | 3／1 | 贴近后追杀残血。 |
| [流寇弩手](#bandit_bow) | 14 | 2／8／2 | 3／4 | 协同射击，受压时退射。 |
| [饥饿鱼人](#hungry_fish) | 15 | 2／4／2 | 3／2 | 出场时获得1层坚韧。最终死亡后，在自身格及周围一圈生成水域。 |
| [鱼叉鱼人](#harpoon_fish) | 19 | 2／5／2 | 4／2 | 交替使用攻后潜伏和钩拽追击。 |
| [鱼人冠军](#fish_champion) | 28 → 38 | 4／4／2 | 4／2 | 大剑回合开始进入架势。破浪突刺换枪，收枪回斩换剑。招架强化下一回合的伤害。 |
| [鱼人祭司](#fish_priest) | 25 → 34 | 2／5／4 | 2／3 | 回合开始时在脚下施水。祈愈受伤友军，提前公开引潮祷告区域。 |
| [鱼人护卫](#fish_guard) | 25 → 34 | 3／3／2 | 4／2 | 护卫。每轮代替相邻友军承受1次单体武器打击。 |
| [沉锚者](#sunken_anchor) | 42 → 63 | 6／3／2 | 4／1 | 近身时连锤或横扫。轰落区提前公开，不随目标移动。 |
| [持钩猎手](#drowned_hunter) | 24 → 36 | 2／7／2 | 3／1 | 用钩索将猎物拉近后切割，或拖入沉锚者已公开的轰落区。 |
| [法拉克斯](#phalanx) | 66 → 99 | 6／2／0 | 6／1 | 每回合最多主动移动3格。点名随目标改变朝向，沉钟回响锁定地格。 |
| [大湖主祭](#high_priest) | 75 → 120 | 3／5／4 | 2／4 | 开战施放兼爱之业。回合开始向脚下施水。每第4回合施放覆舟大潮。每名随从死亡时失去5点生命。 |
| [渊鳞](#abyss_scale) | 100 → 160 | 5／11／3 | 4／1 | 狂澜冲锋分别点名两人，首段撞礁会取消折返。潜渊后准备冲锋或咬碎船体。每回合结束失去3点生命。饕餮之业每战限一次。 |

<a id="bandit_blade"></a>

### 流寇刀手 · `bandit_blade`

追斩对生命不高于 50%／25% 的目标分别加 10／20 权重，取最高档。目标在武器射程外时，突进连斩加 10。两击共用一个目标，第二击需要另付 2 AP。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [逼命追斩](../../resources/enemy_moves/blade_pursuit.tres)<br>[enemy_046](../../resources/cards/monster_cards/pursuing_slash.tres) | 2 | — | 追斩生命不高于一半的目标时伤害 +2，不高于四分之一时改为 +4。 |
| [突进连斩](../../resources/enemy_moves/blade_charge.tres)<br>[enemy_019](../../scripts/cards/dynamic_card_factory.gd) → [enemy_043](../../resources/cards/monster_cards/strike_melee.tres) | 2＋2 | 驻足、隔一次声明、继承目标 | 冲锋至范围 3 内的目标身旁并打击，再对同一目标打击一次。 |

<a id="bandit_bow"></a>

### 流寇弩手 · `bandit_bow`

目标身旁有弩手的同伴时协同压制加 10。最近敌人在 2 格内时射击撤离加 10。两段独立选敌，退射可原地结束。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [协同压制](../../resources/enemy_moves/bow_cover.tres)<br>[enemy_048](../../resources/cards/monster_cards/covering_shot.tres) | 2 | — | 远程打击。目标与弩手的另一名友军相邻时伤害 +2。 |
| [射击撤离](../../resources/enemy_moves/bow_retreat.tres)<br>[enemy_044](../../resources/cards/monster_cards/strike_ranged.tres) → [enemy_047](../../resources/cards/monster_cards/retreat_shot.tres) | 2＋2 | 驻足、隔一次声明 | 分别选敌进行两次远程打击，第二击后沿可通行路径移动至多 2 格。 |

<a id="hungry_fish"></a>

### 饥饿鱼人 · `hungry_fish`

目标不在水格时喷吐加 10，空格也铺水。目标在水格时扑食加 10，恰差一格能贴近饥噬再加 10。击穿坚韧后还要再造成一次致命伤。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [浸湿猎物](../../resources/enemy_moves/fish_spray.tres)<br>[enemy_014](../../resources/cards/monster_cards/sewage_spit.tres) | 1 | — | 沿直线喷吐，对3格内所有敌人造成3点智力伤害，随后向这些格施水。 |
| [扑食](../../resources/enemy_moves/fish_pounce.tres)<br>[enemy_001](../../resources/cards/monster_cards/approach_bite.tres) → [enemy_049](../../resources/cards/monster_cards/hungry_bite.tres) | 1＋2 | 隔一次声明、继承目标 | 逼近至多1格并啃咬，再对同一目标发动饥噬。目标在水格时，饥噬施加1层眩晕。 |

<a id="harpoon_fish"></a>

### 鱼叉鱼人 · `harpoon_fish`

初次选择时，在水格给钩拽追击加 10，在陆地给攻后潜伏加 10。之后两招交替。轮到的招式无法声明就游荡，保留下一招。施咒后恢复初选。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [攻后潜伏](../../resources/enemy_moves/harpoon_hide.tres)<br>[enemy_014](../../resources/cards/monster_cards/sewage_spit.tres) → [enemy_051](../../resources/cards/monster_cards/still_water_hide.tres) | 1＋1 | — | 污水喷吐后沿至多4步的路径移动到水格，获得3点护甲。 |
| [钩拽追击](../../resources/enemy_moves/harpoon_pursuit.tres)<br>[enemy_050](../../resources/cards/monster_cards/hook_thrust.tres) → [enemy_043](../../resources/cards/monster_cards/strike_melee.tres) | 2＋2 | 继承目标 | 钩叉造成伤害后拉近目标1格，再对同一目标进行近战打击。 |

<a id="fish_champion"></a>

### 鱼人冠军 · `fish_champion`

大剑限定前三招，长枪限定后三招。横斩能覆盖两人、突刺能补足距离、长枪冲锋主目标在 2～3 格、连刺能收割半血目标、回斩时被两人贴身，各自权重升至 20。无甲且 2 格内有敌人时招架为 15。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [裂潮横斩](../../resources/enemy_moves/champion_cleave.tres)<br>[enemy_069](../../resources/cards/monster_cards/champion_cleave.tres) | 3 | 大剑 | 近战。对正面相邻的连续3格内的敌人各进行1次武器打击。 |
| [架剑招架](../../resources/enemy_moves/champion_parry.tres)<br>[enemy_070](../../resources/cards/monster_cards/champion_parry.tres) | 2 | 隔一次声明、大剑 | 获得8点护甲。下个自身回合获得+2伤害加值。 |
| [破浪突刺](../../resources/enemy_moves/champion_thrust.tres)<br>[enemy_071](../../resources/cards/monster_cards/champion_thrust.tres) | 3 | 大剑 | 切换长枪。终势：向目标接近至多2格，下一次武器打击获得+4伤害加值。然后进行1次武器打击。 |
| [跃浪冲锋](../../resources/enemy_moves/champion_charge.tres)<br>[enemy_072](../../resources/cards/monster_cards/champion_charge.tres) | 2 | 长枪 | 近战。冲锋至范围4内1名敌人的相邻格，进行1次获得+2伤害加值的武器打击。 |
| [逐浪连刺](../../resources/enemy_moves/champion_double.tres)<br>[enemy_073](../../resources/cards/monster_cards/champion_double.tres) | 3 | 长枪 | 近战。进行1次武器打击。若目标的生命不高于一半，则追击1次，该次打击伤害+3。 |
| [收枪回斩](../../resources/enemy_moves/champion_recall.tres)<br>[enemy_074](../../resources/cards/monster_cards/champion_recall.tres) | 2 | 长枪 | 近战。进行1次获得+1伤害加值的武器打击，然后切换大剑。 |

<a id="fish_priest"></a>

### 鱼人祭司 · `fish_priest`

祈愈按可恢复量与血线取 5／10／20。引潮按覆盖评分取 0／10／20，连续声明减半向下取整。无甲且被贴身时打击为 15。引潮提前公开中心格。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [引潮祷告](../../resources/enemy_moves/priest_tide.tres)<br>[enemy_066](../../resources/cards/monster_cards/priest_tide.tres) | 2 | 锁区、原地起手 | 选择范围3内的1格，向该格及周围一圈施加水元素。 |
| [月光祈愈](../../resources/enemy_moves/priest_heal.tres)<br>[enemy_067](../../resources/cards/monster_cards/priest_heal.tres) | 1 | 隔一次声明 | 为范围3内的1名受伤友军恢复4点生命。 |
| [苍翠打击](../../resources/enemy_moves/priest_strike.tres)<br>[enemy_068](../../resources/cards/monster_cards/priest_strike.tres) | 2 | — | 远程。进行1次伤害+2的武器打击，然后获得3点护甲。 |

<a id="fish_guard"></a>

### 鱼人护卫 · `fish_guard`

举盾的保护对象不相邻时权重 20，已相邻时无甲取 10、有甲取 5。盾击目标旁有同伴，或自身有相邻友军且刺击能打到 2 格处目标，对应招式升至 20。盾击完全被护甲挡下仍施加眩晕。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [并肩举盾](../../resources/enemy_moves/guard_cover.tres)<br>[enemy_064](../../resources/cards/monster_cards/guard_cover.tres) | 2 | 点名、原地起手 | 选择1名其他友军，移动至多2格至其相邻格，获得5点护甲。 |
| [盾击](../../resources/enemy_moves/guard_bash.tres)<br>[enemy_065](../../resources/cards/monster_cards/guard_bash.tres) | 3 | 隔一次声明 | 近战。对1名相邻敌人进行1次武器打击，然后施加1层眩晕。 |
| [守线刺击](../../resources/enemy_moves/guard_stab.tres)<br>[enemy_043](../../resources/cards/monster_cards/strike_melee.tres) | 2 | — | 近战。对范围2内的1名敌人进行1次武器打击。 |

<a id="sunken-hunt-intents"></a>

### 沉湖猎团

[配合判定](../../scripts/enemies/sunken_hunt_coordination.gd)只参考尚未落下的公开轰落区。猎手负责把人拖进圈，沉锚者不会追着被拉走的角色改落点。可以避开拉索路径，也可以先限制猎手。

<a id="sunken_anchor"></a>

#### 沉锚者 · `sunken_anchor`

守锚有至少两个相邻敌人、连锤有至少一个，各加 10，连续声明减半。轰落能覆盖多人或获得拖网配合时加 10。强化时施咒成功后可另付 1 AP 获得 5 护甲。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [守锚](../../resources/enemy_moves/anchor_hold.tres)<br>[enemy_056](../../resources/cards/monster_cards/anchor_guard.tres) → [enemy_063](../../resources/cards/monster_cards/anchor_sweep.tres) | 1＋1 | — | 获得5点护甲，再对相邻的所有敌人造成1点基础力量伤害。 |
| [连锤](../../resources/enemy_moves/anchor_double.tres)<br>[enemy_043](../../resources/cards/monster_cards/strike_melee.tres) → [enemy_043](../../resources/cards/monster_cards/strike_melee.tres) | 2＋2 | — | 近战。连续进行2次武器打击。 |
| [沉锚轰落](../../resources/enemy_moves/anchor_slam.tres)<br>[enemy_057](../../resources/cards/monster_cards/anchor_slam.tres) → [enemy_056](../../resources/cards/monster_cards/anchor_guard.tres) | 3＋1 | 锁区、原地起手、驻足、隔一次声明 | 对标记格及周围一圈的敌人造成11点基础力量伤害，再获得5点护甲。 |

<a id="drowned_hunter"></a>

#### 持钩猎手 · `drowned_hunter`

拖网基础权重 30，仅在能将圈外目标拉进已公开的轰落区时加入。钩刃切割需能拉进近战距离，对超过 1 格的目标加 10。单射基础权重 10，仍可独立选中。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [掩护射击](../../resources/enemy_moves/hunter_cover.tres)<br>[enemy_044](../../resources/cards/monster_cards/strike_ranged.tres) | 2 | — | 远程。进行1次武器打击。 |
| [拖网入围](../../resources/enemy_moves/hunter_net.tres)<br>[enemy_054](../../resources/cards/monster_cards/hunter_pull.tres) → [enemy_045](../../resources/cards/monster_cards/parry.tres) | 2＋1 | — | 远程。以−2伤害打击圈外敌人，将其拉向轰落区至多2格。随后获得5点护甲。 |
| [钩刃切割](../../resources/enemy_moves/hunter_cut.tres)<br>[enemy_054](../../resources/cards/monster_cards/hunter_pull.tres) → [enemy_055](../../resources/cards/monster_cards/hunter_cut.tres) | 2＋2 | 继承目标 | 远程。以−2伤害打击敌人并拉近至多2格。近战。再以+5伤害打击同一目标。 |

<a id="phalanx"></a>

### 法拉克斯 · `phalanx`

锈红机械由水草与受咒水生物驱动。三招基础权重各 10，均不能连续声明。下表写基础值，力量 6 再加 3。压舷的突进计入每回合 3 格的主动移动上限。铺轨重槌只命中实际覆盖的格子，点名者可以斜向躲开槌线。遇永久障碍或战场边缘时，震荡中心取最后一个有效格。槌线与震荡重叠只算槌线。沉钟回响声明时区域内须有敌人，随后即使法拉克斯被推走，仍按原中心计算两圈。受咒后「送葬钟声」原地施咒，收尾时可以走位。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [压舷](../../resources/enemy_moves/phalanx_press.tres)<br>[enemy_060](../../resources/cards/monster_cards/phalanx_press.tres) | 2 | 点名、原地起手、隔一次声明 | 朝点名敌人突进至多2格。对正面相邻的连续3格内的敌人造成9点基础力量伤害，施加1层眩晕。 |
| [铺轨重槌](../../resources/enemy_moves/phalanx_hammer.tres)<br>[enemy_061](../../resources/cards/monster_cards/phalanx_hammer.tres) | 4 | 点名、原地起手、驻足、隔一次声明 | 朝点名敌人当前方向落槌。对直线5格内的所有角色造成13点基础力量伤害，末端周围一圈的其他角色受到8点基础力量伤害。 |
| [沉钟回响](../../resources/enemy_moves/phalanx_echo.tres)<br>[enemy_062](../../resources/cards/monster_cards/phalanx_echo.tres) | 3 | 锁区、原地起手、驻足、隔一次声明 | 对预告中心周围1格内的敌人造成6点基础力量伤害并施加1层眩晕，对距离2至4格的敌人造成12点基础力量伤害。 |

<a id="high_priest"></a>

### 大湖主祭 · `high_priest`

固定每第 4 个自身回合覆舟大潮，错过不补。其余三招权重接近。祝潮覆盖至少两名水上同伴、祈愈目标不高于半血、涌泉同时覆盖敌人与缺水友军时，相应权重由 10 升至 12。主祭生命必须高于 8 才能祈愈。涌泉可点空格。

覆舟大潮在预告时固定方向和五列地格，各列独立判断遮挡。先结算伤害，再按每列由远及近击退，最后向整个预告区铺水。此时站在水上的其他友军都能获益，包括预告区外的友军。借机攻击在每个角色的行动回合最多发动一次，主祭下个回合开始或死亡时解除。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [祝潮](../../resources/enemy_moves/lake_bless.tres)<br>[enemy_075](../../resources/cards/monster_cards/lake_bless.tres) | 2 | 原地起手 | 站在水地表上的其他友军获得3点护甲，下一次武器打击伤害+2。 |
| [舍身祈愈](../../resources/enemy_moves/lake_heal.tres)<br>[enemy_076](../../resources/cards/monster_cards/lake_heal.tres) | 2 | 点名、原地起手 | 失去8点生命，为范围3内点名的其他友军恢复8点生命。 |
| [涌泉](../../resources/enemy_moves/lake_spring.tres)<br>[enemy_077](../../resources/cards/monster_cards/lake_spring.tres) | 2 | — | 对范围4内1格的敌人造成3点法术伤害，向该格及周围一圈施水。 |
| [覆舟大潮](../../resources/enemy_moves/lake_wave.tres)<br>[enemy_078](../../resources/cards/monster_cards/lake_wave.tres) | 4 | 锁区、原地起手 | 对预告的宽5格、长4格区域内的所有敌人造成14点法术伤害，沿潮水方向击退至多2格，并在该区域铺水。所有站在水上的其他友军获得4点护甲和【借机攻击】，借机攻击持续至主祭的下个回合开始。 |

**兼爱之业**　战斗开始固定链接主祭、冠军和护卫，后两人伤害 +1。护卫、减伤与护甲结算后，将实际生命损失尽量均分，余数优先留给受击者，每名同伴每段最多分摊 2 点，不再次分摊。三人俱在时 10 点分为 6＋2＋2。每名随从确认死亡时，主祭另失去 5 点生命，不再分摊。主祭先死则存活随从失去链接与增伤。压低同伴血线可诱使主祭消耗生命治疗，再转火主祭。

<a id="abyss_scale"></a>

### 渊鳞 · `abyss_scale`

前三招基础 10，冲锋或咬碎覆盖多人、追袭有半血目标时相应加 5，连用减半。2 格内有至少两名敌人时潜渊升至 20。潜行时只选冲锋或咬碎，各 10。只有暴食追袭会派生撕扯啃咬。咬碎船体只付一次基础费用，之后按正常收尾规则走位。开场部署区就是甲板，沉没时转为深渊。冒险初始为 160 生命，每回合结束失去 3 点生命。玩家可引诱冲锋撞礁，或在甲板耗尽前主动围攻。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [狂澜冲锋](../../resources/enemy_moves/abyss_charge.tres)<br>[enemy_079](../../resources/cards/monster_cards/abyss_charge.tres) → [enemy_138](../../resources/cards/monster_cards/abyss_return.tres) | 2＋1 | 分别点名、原地起手、驻足 | 依次朝两名不同的点名角色各六向冲锋至多6格，沿途打击敌人，伤害+4。撞礁受到6点固定伤害并中止后续冲锋。只有一个目标时仅冲一次。 |
| [咬碎船体](../../resources/enemy_moves/abyss_sink.tres)<br>[enemy_080](../../resources/cards/monster_cards/abyss_sink.tres) | 2 | 锁区、原地起手 | 突进至预告甲板旁，对中心格的敌人进行1次武器打击。对中心及半径2格内的所有敌人施加2层眩晕，使中心甲板沉没。 |
| [暴食追袭](../../resources/enemy_moves/abyss_hunt.tres)<br>[enemy_081](../../resources/cards/monster_cards/abyss_hunt.tres) → [enemy_084](../../resources/cards/monster_cards/abyss_bite.tres) | 2＋1 | — | 向范围4内的敌人突进至多3格，进行1次打击。然后撕扯啃咬。将范围3内的1名敌人向自己牵引至多2格。若其与你相邻，对其进行1次伤害+2的武器打击。 |
| [潜渊](../../resources/enemy_moves/abyss_hide.tres)<br>[enemy_082](../../resources/cards/monster_cards/abyss_hide.tres) | 2 | 原地起手、驻足 | 转移至范围5内的深渊空格，进入潜行。 |
| [饕餮之业](../../resources/enemy_moves/abyss_gluttony.tres)<br>[enemy_083](../../resources/cards/monster_cards/abyss_gluttony.tres) | 3 | 点名、原地起手、驻足 | 向范围4内点名的敌人突进至多3格并打击。若其生命不高于25%，将其斩杀。未击杀则失去15生命。 |

**[狂澜冲锋](../../scripts/enemies/abyss_scale_rules.gd)**　首段按常规仇恨点名。折返从预计停留格向另一人点名，沿用常规评分。路径经过任意尚存甲板加 12 分，每多覆盖一名敌人再加 6 分。两段分开付费，同一角色可以被两次击中。没有第二个目标时只声明第一段。

预览按编号及箭头显示两段路线。点名后目标移动会改变路线，不会改选目标。预判首段撞礁时隐藏第二段，实际撞礁才取消折返。抵达地图边缘仍可折返。折返从实际停留格出发，第一段未发动、第二个目标失效或 AP 不足时跳过。

**咬碎船体**　优先选择能震到最多敌人的甲板，人数相同时优先咬有敌人的格子。深红中心受打击，整个红区包含中心都受眩晕。即使中心格已空，仍施加眩晕并让中心甲板沉没。

**[饕餮的判定](../../scripts/enemies/abyss_scale_rules.gd)**　有坚韧、会由护卫代受或仍潜行的目标不参与斩杀估值。当前已在斩杀线内取 500。估计打击后能进线时，至少还需 5 点保护才能脱离则取 500，否则取 100。其余取 0，不随回合累积。预测只决定选招。未能发动不反噬、不消耗机会，发动后未击杀才反噬。玩家版见[首领诅咒](../card_lists/README.md#curse-pools)。

<a id="abyss-battlefield"></a>

#### 船体与礁石

[深渊孤舟](../../resources/battle/templates/abyss_ship.tres)采用 12 列、9 行的六边格坐标，裁去外围 36 格，形成 **72 格**不规则战场。开场有 10 格甲板、56 格深渊和 6 格永久礁石。66 格可站立，渊鳞从深渊格 **C9** 出场。

行从上到下为 A～I，列从左到右为 1～12。B、D、F、H 行向右错开半格。图中 `P` 为可部署甲板，`.` 为深渊，`@` 为渊鳞起点，`#` 为礁石，`-` 为地图外。

```text
     1   2   3   4   5   6   7   8   9  10  11  12
A    -   -   -   -   .   .   .   .   -   -   -   -
B      -   -   .   .   .   .   #   .   .   -   -   -
C    -   -   .   #   .   .   .   .   @   .   .   -
D      -   .   .   .   P   P   P   .   .   .   .   -
E    -   .   .   .   P   P   P   P   .   .   .   .
F      .   .   .   .   P   P   P   .   .   .   -   -
G    -   .   .   .   .   .   .   .   #   .   -   -
H      -   -   .   #   #   .   .   .   .   -   -   -
I    -   -   -   -   #   .   .   .   .   -   -   -
```

- **船体。** 中型甲板横向排列为 3－4－3，覆盖 D5～D7、E5～E8、F5～F7。玩家从这 10 格中选择部署位置。
- **礁石。** B7、C4、G9 各为一块小礁石。南侧 H4、H5、I5 三格连成一块三角形大礁石。四处礁石都阻挡通行和视线，与甲板之间至少隔一格深渊。
- **冲锋示例。** 开场渊鳞在 C9，朝 E7 冲锋会依次经过 D8、E8、F7、G7、H6，停在 I6。被点名者从 E7 移至 D6 后，渊鳞改向左冲，撞上 C4，停在 C5。若渊鳞已移到 C8，再朝 E7 冲锋，会撞上南侧大礁石 H5，停在 G6。

<a id="chapter-two"></a>

## 第二章 · 灰垒

**[协攻](../../scripts/enemies/bastion_crossfire.gd)**　每名敌人直接令目标损失生命后，本轮其他敌人对该目标每个不同来源 +2 伤害，上限 +4。排除自身，同名单位分开算。全被护甲吸收、分摊、失去生命的代价与环境伤害不登记，固定伤害不吃增幅。例如三人依次造成 5 点伤害，实际为 5、7、9。首击全被护甲挡下则是 0、5、7。

[本章出场目录](../../scripts/enemies/chapter_two_enemy_catalog.gd)按槽位列出，同名敌人各占一位。首领栏的粗体为专属诅咒来源。

| 层级 | 成员与受咒者 | 遭遇 ID |
| --- | --- | --- |
| 弱 | [灰垒盾卫](#gray_shield_guard)、**[圣枪兵](#holy_spearman)** | `shield_spear` |
| 弱 | [灰垒盾卫](#gray_shield_guard)、**[要塞弩手](#fortress_crossbow)** | `shield_crossbow` |
| 弱 | **[圣枪兵](#holy_spearman)**、[要塞弩手](#fortress_crossbow) | `spear_crossbow` |
| 弱 | [灰垒盾卫](#gray_shield_guard)、**[马丁弟兄](#field_priest)** | `shield_priest` |
| 混合 | [灰垒盾卫](#gray_shield_guard)、**[圣枪兵](#holy_spearman)**、[要塞弩手](#fortress_crossbow) | `formation_trio` |
| 混合 | [灰垒盾卫](#gray_shield_guard)、**[马丁弟兄](#field_priest)**、[圣枪兵](#holy_spearman) | `chaplain_line` |
| 混合 | **[刑罚骑士](#punishment_knight)**、[灰垒盾卫](#gray_shield_guard) | `punishment_wall` |
| 混合 | **[执旗官](#standard_bearer)**、[圣枪兵](#holy_spearman)、[要塞弩手](#fortress_crossbow) | `banner_fireteam` |
| 强 | **[执旗官](#standard_bearer)**、[灰垒盾卫](#gray_shield_guard)、[圣枪兵](#holy_spearman) | `banner_spearhead` |
| 强 | **[刑罚骑士](#punishment_knight)**、[马丁弟兄](#field_priest)、[灰垒盾卫](#gray_shield_guard) | `penitent_wall` |
| 强 | **[执旗官](#standard_bearer)**、[灰垒盾卫](#gray_shield_guard)、[要塞弩手](#fortress_crossbow)、[要塞弩手](#fortress_crossbow) | `crossbow_square` |
| 强 | **[刑罚骑士](#punishment_knight)**、[执旗官](#standard_bearer)、[要塞弩手](#fortress_crossbow) | `punishment_banner` |
| 精英 | [架盾兵](#siege_shield)、**[军士长](#holy_bastion_commander)**、[攻城手](#siege_hammer) | `holy_bastion_commander_elite` |
| 精英 | **[鬼灵骑士](#spectral_knight)** | `spectral_knight_elite` |
| 首领 | **[灰垒圣骑](#gray_bastion_paladin)** | `gray_bastion_paladin_boss` |

| 单位 | 生命 | 力／敏／智 | 武器伤害／射程 | 特点 |
| --- | --- | --- | --- | --- |
| [灰垒盾卫](#gray_shield_guard) | 33 | 4／3／2 | 3／1 | 推进至前排，举盾保护身边友军。警戒时主动离开其射程会触发借机攻击，受伤则停步。 |
| [要塞弩手](#fortress_crossbow) | 23 | 2／4／3 | 6／5 | 开场已装填。狙击点名后原地发射，靠近至相邻或利用遮挡可使狙击落空。 |
| [圣枪兵](#holy_spearman) | 28 | 4／5／2 | 4／2 | 与相邻近战友军共同打击。第3回合发动殉圣，血绽后持续失去生命。 |
| [马丁弟兄](#field_priest) | 25 | 2／4／5 | 3／3 | 一哄而散。每轮首次受到近战打击后远离攻击者至多2格，护甲完全吸收也触发。 |
| [刑罚骑士](#punishment_knight) | 42 → 57 | 5／5／2 | 5／1 | 生命首次降至一半或以下后失控。下次起招式扩大范围，可能伤及友军。 |
| [执旗官](#standard_bearer) | 29 → 40 | 3／7／4 | 3／2 | 战旗范围3内友军伤害与减伤各+1。友军阵亡或出现斩杀机会时插旗，拔剑参战。 |
| [鬼灵骑士](#spectral_knight) | 64 → 96 | 4／8／4 | 4／1 | 声明时唤醒遗兵。每件4生命，命令每件需1 AP，被击破后沉睡。断枪于本轮最后齐刺。 |
| [架盾兵](#siege_shield) | 26 → 39 | 4／7／2 | 3／1 | 先行架盾，清路、借机攻击或护卫相邻友军。 |
| [军士长](#holy_bastion_commander) | 44 → 66 | 5／5／4 | 5／2 | 统一发布军令。跟进冲锋或掩护同伴撤回。 |
| [攻城手](#siege_hammer) | 28 → 42 | 6／2／2 | 6／1 | 重甲。开场获得10护甲，借已架好的盾起跳砸击。 |
| [灰垒圣骑](#gray_bastion_paladin) | 75 → 120 | 6／5／3 | 5／1 | 圣徽提供加护。首次破柱或生命降至半数时预告神谕，死亡后军神圣骸复起。 |
| [军神圣骸](#military_god_remains) | 98 → 157 | 7／6／4 | 6／2 | 破碎的圣徽会使对应的奇迹扭曲。已经公开的奇迹不改变。 |

<a id="gray_shield_guard"></a>

### 灰垒盾卫 · `gray_shield_guard`

无人贴身时列阵推进为 20。盾墙按可达落点相邻敌人数取 0／10／20，有威胁且相邻友军再加 5。守住狭口时可借机拦截。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [列阵推进](../../resources/enemy_moves/wall_advance.tres)<br>[enemy_085](../../resources/cards/monster_cards/wall_advance.tres) | 2 | — | 近战。向目标移动至多2格，进行1次打击。 |
| [坚守盾墙](../../resources/enemy_moves/wall_watch.tres)<br>[enemy_086](../../resources/cards/monster_cards/wall_watch.tres) | 3 | 驻足、隔一次声明 | 自身与所有相邻友军获得4点护甲。获得【借机攻击】直到下个自身回合开始。 |

<a id="fortress_crossbow"></a>

### 要塞弩手 · `fortress_crossbow`

有弹时选狙击，声明时即标记空仓。下一次常规招式需装填，施咒不改变弹药状态。点名后贴近弩手或切断视线能阻止射击。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [重弩狙击](../../resources/enemy_moves/fortress_snipe.tres)<br>[enemy_087](../../resources/cards/monster_cards/fortress_snipe.tres) | 3 | 点名、原地起手、驻足 | 远程。对距离2至5格的指定敌人进行1次伤害+4的打击。 |
| [装填](../../resources/enemy_moves/fortress_load.tres)<br>[enemy_088](../../resources/cards/monster_cards/fortress_load.tres) | 2 | 原地起手 | 获得3点护甲并装填重弩。 |

<a id="holy_spearman"></a>

### 圣枪兵 · `holy_spearman`

突刺按能跟击的相邻近战友军数加权，每人 +15，最多两人。横扫按贴身敌人 0／1／2／3 及以上取 0／5／30／50。第三个自身回合固定殉圣，优先于普通施咒，不顺延。成功血绽后换用猩红花冠，从下个自身回合结束起每回合失去 3 生命。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [并肩突刺](../../resources/enemy_moves/holy_stab.tres)<br>[enemy_089](../../resources/cards/monster_cards/holy_stab.tres) | 3 | — | 近战。打击1次，相邻近战友军各对射程内的同一目标打击1次。 |
| [横扫千军](../../resources/enemy_moves/holy_sweep.tres)<br>[enemy_090](../../resources/cards/monster_cards/holy_sweep.tres) | 3 | 驻足 | 近战。打击所有相邻敌人。血绽后改为正面范围2的扇形。 |
| [殉圣](../../resources/enemy_moves/holy_bloom.tres)<br>[enemy_091](../../resources/cards/monster_cards/holy_bloom.tres) | 3 | 锁区、原地起手、驻足 | 失去4点生命。对直线4格内所有敌人各打击1次，伤害+4。进入血绽。 |

<a id="field_priest"></a>

### 马丁弟兄 · `field_priest`

包扎按预计实际治疗总量 0／1～3／4～6／7 及以上取 0／5／15／25。优先两名缺血最多的友方。齐声祷告保留基础权重。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [分头包扎](../../resources/enemy_moves/martin_bandage.tres)<br>[enemy_092](../../resources/cards/monster_cards/martin_bandage.tres) | 2 | 点名、原地起手、隔一次声明 | 为范围3内至多2名指定的其他友军各恢复4点生命。 |
| [齐声祷告](../../resources/enemy_moves/martin_pray.tres)<br>[enemy_093](../../resources/cards/monster_cards/martin_pray.tres) | 2 | — | 对范围3内1名敌人造成4点智力伤害。自身及范围3内友军获得2点护甲。 |

<a id="punishment_knight"></a>

### 刑罚骑士 · `punishment_knight`

前三招对应常态，生命降至一半及以下后改用后三招。两种奔踏共用间隔，直线无人不选，能命中多人加 15，正常／失控基础为 10／15。宣告、连坐有半血目标时从 15 提至 25。最近敌人超过 3 格时进军为 25，血路终点有多人时为 20。

两种奔踏均在位移及碰撞结算后，按当前仇恨从相邻敌人中选择一人追斩。奔踏沿途没有命中仍能追斩，追斩包含在原有的 4 AP 内。无赦奔踏会撞开中心线上的友军和敌人。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [拖刃进军](../../resources/enemy_moves/penitent_march.tres)<br>[enemy_094](../../resources/cards/monster_cards/penitent_march.tres) | 2 | 原地起手 | 获得5点护甲，向敌人移动至多2格。 |
| [刑罚宣告](../../resources/enemy_moves/penitent_verdict.tres)<br>[enemy_096](../../resources/cards/monster_cards/penitent_verdict.tres) | 3 | 点名、驻足 | 近战。对指定敌人进行1次伤害+3的打击。 |
| [铁骑奔踏](../../resources/enemy_moves/penitent_ride.tres)<br>[enemy_098](../../resources/cards/monster_cards/penitent_ride.tres) | 4 | 锁区、原地起手、驻足 | 六向冲锋4格，对沿途敌人造成10点基础力量伤害。抵达后对1名相邻敌人进行1次武器打击。 |
| [血路](../../resources/enemy_moves/penitent_blood.tres)<br>[enemy_095](../../resources/cards/monster_cards/penitent_blood.tres) | 2 | 原地起手 | 向敌人移动至多3格。对相邻的所有其他角色造成5点力量伤害。 |
| [连坐](../../resources/enemy_moves/penitent_sentence.tres)<br>[enemy_097](../../resources/cards/monster_cards/penitent_sentence.tres) | 3 | 点名、驻足 | 近战。对指定敌人进行1次伤害+3的打击，再对目标相邻的其他角色造成4点力量伤害，自身除外。 |
| [无赦奔踏](../../resources/enemy_moves/penitent_stampede.tres)<br>[enemy_099](../../resources/cards/monster_cards/penitent_stampede.tres) | 4 | 锁区、原地起手、驻足 | 六向冲锋4格，对中心线和两侧的其他角色分别造成13点和8点基础力量伤害，将中心线上的其他角色向侧面击退至多2格。抵达后对1名相邻敌人进行1次武器打击。 |

<a id="standard_bearer"></a>

### 执旗官 · `standard_bearer`

携旗时推进和点名基础 10，连续声明减半。超过 4 格加 20，友军未接敌再加 10。圣旗所指按能跟进的人数每人加 10，最多两人。插旗后改用佩剑。合围按人数取 0／20／35，身先士卒偏好孤身接敌和斩杀，军旗受威胁时优先回防，插旗当回合不回防。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [协同推进](../../resources/enemy_moves/banner_advance.tres)<br>[enemy_100](../../resources/cards/monster_cards/banner_advance.tres) | 2 | 原地起手、携旗 | 向敌人移动至多2格。旗下友军获得3点护甲，移动距离+1，持续至各自下个回合结束。 |
| [圣旗所指](../../resources/enemy_moves/banner_signal.tres)<br>[enemy_101](../../resources/cards/monster_cards/banner_signal.tres) | 2 | 点名、原地起手、携旗 | 对范围5内指定的1名敌人造成1点智力伤害。其仇恨等级+1，持续1轮。 |
| [确立阵地](../../resources/enemy_moves/banner_plant.tres)<br>[enemy_102](../../resources/cards/monster_cards/banner_plant.tres) | 3 | 原地起手、携旗 | 在相邻空格放置战旗，切换武器。向敌人移动至多2格并打击。 |
| [身先士卒](../../resources/enemy_moves/banner_lead.tres)<br>[enemy_085](../../resources/cards/monster_cards/wall_advance.tres) | 2 | 佩剑 | 近战。向目标移动至多2格，进行1次打击。 |
| [合围](../../resources/enemy_moves/banner_surround.tres)<br>[enemy_103](../../resources/cards/monster_cards/banner_surround.tres) | 3 | 佩剑 | 近战。进行1次打击，目标每相邻1名你的其他友军，伤害+3，最多+6。 |
| [回防军旗](../../resources/enemy_moves/banner_return.tres)<br>[enemy_104](../../resources/cards/monster_cards/banner_return.tres) | 2 | 原地起手、佩剑 | 移动至多4格至战旗相邻格。抵达时旗下友军获得4点护甲。 |

<a id="spectral_knight"></a>

### 鬼灵骑士 · `spectral_knight`

每招基础 10，每件有目标的对应遗兵加 5。距离 3～4 时剑舞加 10，横斩能扫到多人时列阵加 15，被贴身时齐射加 10、生命不高于半血再加 5。剑舞 → 列阵 → 齐射 → 剑舞的后继招各加 10。剑舞可连用但权重减半，其余两招不可连用。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [旧日剑舞](../../resources/enemy_moves/spectral_dance.tres)<br>[enemy_105](../../resources/cards/monster_cards/spectral_dance.tres) → [enemy_108](../../resources/cards/monster_cards/spectral_order.tres) → [enemy_108](../../resources/cards/monster_cards/spectral_order.tres) | 2＋1＋1 | 原地起手、驻足 | 突进至多4格并进行1次伤害+2的打击。命令残剑。 |
| [亡者列阵](../../resources/enemy_moves/spectral_rank.tres)<br>[enemy_106](../../resources/cards/monster_cards/spectral_rank.tres) → [enemy_108](../../resources/cards/monster_cards/spectral_order.tres) → [enemy_108](../../resources/cards/monster_cards/spectral_order.tres) | 2＋1＋1 | 原地起手 | 范围2扇形横斩并眩晕1。命令断枪。 |
| [幽冥齐射](../../resources/enemy_moves/spectral_volley.tres)<br>[enemy_107](../../resources/cards/monster_cards/spectral_volley.tres) → [enemy_108](../../resources/cards/monster_cards/spectral_order.tres) → [enemy_108](../../resources/cards/monster_cards/spectral_order.tres) | 2＋1＋1 | 原地起手 | 获得6点护甲，转移至范围4内空格。命令朽弩。 |

<a id="relics"></a>

**流动遗兵。** [残剑、断枪、朽弩](../../scripts/enemies/spectral_relics.gd)各两件，强化战多一份法典。沉睡时占物件位置。声明时提前唤醒对应遗兵，每件有 4 临时生命，玩家可以提前击破。沉睡位置被占时先移到最近合法格再公开预警。骑士每命令一件付 1 AP，下面的 AP 是遗兵自身费用。遗兵以独立单位行动、触发协攻，回合结束死亡，在新位置留下遗兵。

残剑、法典敏捷 8，排在骑士之后，朽弩 4，断枪 1。强化战第 4 个自身回合原地施咒，支付命令费后由法典在自身位置复制一次。施咒被打断不补放，法典被破坏不能复制。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [残剑突袭](../../resources/enemy_moves/relic_sword.tres)<br>[enemy_109](../../resources/cards/monster_cards/relic_sword.tres) | 0 | 点名、原地起手、驻足 | 近战。打击指定敌人，落在目标身后。 |
| [断枪齐刺](../../resources/enemy_moves/relic_lance.tres)<br>[enemy_110](../../resources/cards/monster_cards/relic_lance.tres) | 0 | 锁区、原地起手、驻足 | 沿预告直线4格齐刺并前往线末。 |
| [朽弩狙击](../../resources/enemy_moves/relic_bolt.tres)<br>[enemy_111](../../resources/cards/monster_cards/relic_bolt.tres) | 0 | 点名、原地起手、驻足 | 远程。打击指定敌人后沿反方向后撤2格。 |

<a id="sergeant"></a>

### 军士长小队

[整队声明](../../scripts/enemies/siege_orders.gd)在开场以及本轮最后一名存活成员行动结束时进行。按架盾兵、军士长、攻城手的顺序分别付费。玩家在三人之间仍有机会行动。以下权重来自[军令策略](../../scripts/enemies/siege_strategy.gd)，只在具备合法路径的候选里抽取。

| 军令 | 盾 → 戟 → 锤 | 常态 | 后排暴露 | 攻城手受压 |
| --- | --- | --- | --- | --- |
| 肃清道路 | 预告盾格并架盾 → 战戟压前排 → 借盾大跳砸击 | 60 | 25 | 20 |
| 分进夹击 | 连枷拉开挡路者或警戒 → 沿公开路线冲锋 → 进身重锤 | 30 | 60 | 15 |
| 佯攻收队 | 结盾护卫 → 击退并回撤 → 沿预告路线撤退并撞开 | 10 | 15 | 65 |

- 攻城手 2 格内至少两敌，且无夹击路线或距架盾兵至少 3 格时优先按受压算。否则若可夹击且攻城手已在夹击目标身旁，用暴露列。前两令连用减半，收队不可连用。
- 架盾兵最多步行 3 格，抵达预告盾格再付 2 AP。盾格被占则就近驻足。攻城手小跳 2 格，借到盾可再跳至多 3 格，正面三格中间 12 伤、两侧各 6 伤。未借到盾只小砸 1 格、4 伤，守格者仍要承受战戟与小跳的威胁。落点受阻时按[重锤落点规则](../../scripts/cards/siege_hammer_effect.gd)向来路回退。已经声明的行动保留至执行时重验。
- 无锤时盾戟保留掩护、牵引接战戟和夹击。无盾时戟锤保留独立小跳、夹击与收队。军士长阵亡后随员各自选招。独存时盾兵牵引或盾击，军士长冲锋或横扫，锤兵按距离与被围情况选择进身、跳砸或横扫。
- **最后的军令**仅受咒军士长拥有。满员不施咒，随员阵亡后状态栏预告，下一自身回合开始追加一次施咒，再继续原定招式。两人同时阵亡也只追加一次。

<a id="siege_shield"></a>

#### 架盾兵 · `siege_shield`

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [架盾](../../resources/enemy_moves/siege_brace.tres)<br>[enemy_112](../../resources/cards/monster_cards/siege_brace.tres) | 2 | 驻足 | 在预告的盾格架盾，供攻城手借力。 |
| [连枷清路](../../resources/enemy_moves/siege_flail.tres)<br>[enemy_113](../../resources/cards/monster_cards/siege_flail.tres) | 2 | 原地起手、驻足 | 将范围2内的指定目标牵引1格。 |
| [持盾警戒](../../resources/enemy_moves/siege_watch.tres)<br>[enemy_114](../../resources/cards/monster_cards/siege_watch.tres) | 2 | 驻足 | 获得借机攻击，持续至下个自身回合开始。 |
| [结盾掩护](../../resources/enemy_moves/siege_cover.tres)<br>[enemy_115](../../resources/cards/monster_cards/siege_cover.tres) | 2 | 驻足 | 获得6点护甲与护卫，持续至下个自身回合开始。 |
| [连枷追击](../../resources/enemy_moves/siege_pursue.tres)<br>[enemy_113](../../resources/cards/monster_cards/siege_flail.tres) → [enemy_043](../../resources/cards/monster_cards/strike_melee.tres) | 2＋2 | 原地起手、驻足 | 牵引指定敌人1格，再进行1次打击。 |
| [盾击](../../resources/enemy_moves/siege_bash.tres)<br>[enemy_116](../../resources/cards/monster_cards/siege_bash.tres) | 2 | 原地起手、驻足 | 近战。打击1次，获得借机攻击。 |

<a id="holy_bastion_commander"></a>

#### 军士长 · `holy_bastion_commander`

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [肃清道路](../../resources/enemy_moves/siege_press.tres)<br>[enemy_043](../../resources/cards/monster_cards/strike_melee.tres) | 2 | 驻足 | 近战。对指定敌人进行1次战戟打击。 |
| [跟进冲锋](../../resources/enemy_moves/siege_charge.tres)<br>[enemy_117](../../resources/cards/monster_cards/siege_charge.tres) | 2 | 原地起手、驻足 | 近战。冲锋至范围4内指定目标相邻的预告落点，再打击1次。 |
| [掩护撤退](../../resources/enemy_moves/siege_feint.tres)<br>[enemy_118](../../resources/cards/monster_cards/siege_feint.tres) | 2 | 原地起手、驻足 | 对范围2内1名敌人造成4点力量伤害并击退1格，向集合点回撤至多2格。 |
| [战戟横扫](../../resources/enemy_moves/siege_sweep.tres)<br>[enemy_119](../../resources/cards/monster_cards/siege_sweep.tres) | 2 | 原地起手、驻足 | 打击正面范围2扇形内的敌人。 |

<a id="siege_hammer"></a>

#### 攻城手 · `siege_hammer`

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [借盾重砸](../../resources/enemy_moves/siege_leap.tres)<br>[enemy_120](../../resources/cards/monster_cards/siege_leap.tres) | 3 | 原地起手、驻足 | 小跳至2格内，砸击1格造成4点伤害。若借盾，再跳至3格内，改为砸击正面3格，中央12点伤害，两侧各6点。 |
| [进身重锤](../../resources/enemy_moves/siege_crush.tres)<br>[enemy_121](../../resources/cards/monster_cards/siege_close.tres) → [enemy_043](../../resources/cards/monster_cards/strike_melee.tres) | 1＋2 | 原地起手、驻足 | 向指定敌人移动至多2格，然后打击1次。已相邻时跳过进身。 |
| [铁壁突围](../../resources/enemy_moves/siege_retreat.tres)<br>[enemy_122](../../resources/cards/monster_cards/siege_retreat.tres) | 2 | 原地起手、驻足 | 沿预告路线回撤至多2格，撞开挡路者并造成2点伤害。 |
| [狂怒砸击](../../resources/enemy_moves/siege_fury.tres)<br>[enemy_123](../../resources/cards/monster_cards/siege_fury.tres) | 3 | 原地起手、驻足 | 小跳至2格内，砸击正面3格，中央12点伤害，两侧各6点。 |
| [重锤横扫](../../resources/enemy_moves/siege_circle.tres)<br>[enemy_124](../../resources/cards/monster_cards/siege_circle.tres) | 2 | 原地起手、驻足 | 对相邻的所有敌人造成6点伤害。 |

<a id="boss-miracles"></a>

### 灰垒大教堂的两阶段

[当前战场](../../scripts/enemies/cathedral_battle.gd)在占位地图上就近放置祭台与四根圣徽廊柱。每根 8 耐久，柱子与祭台均挡视线，沉睡祭台不能破坏。下表按完整与破坏后的对应关系阅读。破柱使相应加护消失，也会改变后续招式。精确坐标、长椅与两根普通柱见[专用地图计划](PLAN.md#gray-cathedral)。

| 廊柱 | 完好时加护 | 圣骸完整招式 | 破坏后扭曲招式 |
| --- | --- | --- | --- |
| 圣剑 | 每回合首次武器打击伤害 +3 | 万军之剑 | 天降审判 |
| 圣翼 | 最大 AP、移动距离各 +1 | 圣翼降临 | 折翼坠击 |
| 圣盾 | 伤害减免 +2 | 不破圣盾 | 剥夺圣盾 |
| 圣杯 | 回合结束恢复 4 生命 | 生命圣餐 | 饥渴圣餐 |

<a id="oracle"></a>

**神谕**在首次破柱或圣骑降至半血时预告。优先取同批最早破坏的圣徽，无破柱时随机选一个。达到半血时选扭曲版，包括同批破柱和半血。下个自身回合开始以 0 AP 追加一次，接着执行原招。

**转阶段**发生在圣骑确认死亡后、判定胜利之前。圣骸在祭台格复起，将相邻角色击退 2 格。派生效果结清后，第一招按当时圣翼柱的状态固定为圣翼降临或折翼坠击，之后才按权重抽选。场上剩余柱子保留，未发动的神谕与原回合不移交。

<a id="gray_bastion_paladin"></a>

#### 灰垒圣骑 · `gray_bastion_paladin`

迫阵距离至少 2 时权重 ×1.5，回身二斩被贴身时 ×2，两者连用各减半。裁决重剑距离至少 3 时 ×1.5。神谕以状态预告，触发时追加，不能随机抽中。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [迫阵](../../resources/enemy_moves/paladin_press.tres)<br>[enemy_125](../../resources/cards/monster_cards/paladin_press.tres) | 2 | — | 对正面范围2的扇形内所有敌人造成6点伤害，并击退1格。 |
| [回身二斩](../../resources/enemy_moves/paladin_double.tres)<br>[enemy_126](../../resources/cards/monster_cards/paladin_double.tres) | 3 | — | 对相邻的1名敌人进行2次武器打击，第二次伤害+3。 |
| [驻剑](../../resources/enemy_moves/paladin_guard.tres)<br>[enemy_127](../../resources/cards/monster_cards/paladin_guard.tres) | 2 | 驻足、隔一次声明 | 获得10点护甲，优先靠近仍完好的圣徽。 |
| [裁决重剑](../../resources/enemy_moves/paladin_verdict.tres)<br>[enemy_128](../../resources/cards/monster_cards/paladin_verdict.tres) | 4 | 锁区、原地起手、驻足、隔一次声明 | 对预告的6格直线内所有敌人和可破坏物各造成16点伤害。 |
| [虔信之业](../../resources/enemy_moves/god_oracle.tres)<br>[enemy_137](../../resources/cards/monster_cards/god_oracle.tres) | 0 | 原地起手、驻足、追加 | 施展神谕已公开的奇迹。 |

<a id="military_god_remains"></a>

#### 军神圣骸 · `military_god_remains`

每次每组奇迹只开放一种版本。上一轮使用同一组时权重降至四分之一。破柱影响下一次选招，已经公开的奇迹不变。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [万军之剑](../../resources/enemy_moves/god_blades.tres)<br>[enemy_129](../../resources/cards/monster_cards/god_blades.tres) | 3 | — | 对武器范围内所有敌人各进行1次伤害加值+2的武器打击。 |
| [圣翼降临](../../resources/enemy_moves/god_wing.tres)<br>[enemy_130](../../resources/cards/monster_cards/god_wing.tres) | 3 | 点名、原地起手 | 【转移】至范围5内1名敌人的相邻格，对其进行1次伤害加值+2的武器打击。 |
| [不破圣盾](../../resources/enemy_moves/god_shield.tres)<br>[enemy_131](../../resources/cards/monster_cards/god_shield.tres) | 2 | 原地起手 | 获得14点护甲，将相邻的所有敌人击退2格。 |
| [生命圣餐](../../resources/enemy_moves/god_cup.tres)<br>[enemy_132](../../resources/cards/monster_cards/god_cup.tres) | 3 | — | 对范围5内的1名敌人造成6点伤害，自身恢复12点生命。 |
| [天降审判](../../resources/enemy_moves/god_rain.tres)<br>[enemy_133](../../resources/cards/monster_cards/god_rain.tres) | 4 | 锁区、原地起手、驻足 | 每名敌人的原格各落下1柄断剑，对本格及相邻的所有敌人造成10点伤害。 |
| [折翼坠击](../../resources/enemy_moves/god_fall.tres)<br>[enemy_134](../../resources/cards/monster_cards/god_fall.tres) | 4 | 锁区、原地起手、驻足 | 进行宽3长6的【六向冲锋】，沿途造成10点伤害，落点周围一圈造成6点伤害。撞墙时自身受到6点固定伤害。 |
| [剥夺圣盾](../../resources/enemy_moves/god_strip.tres)<br>[enemy_135](../../resources/cards/monster_cards/god_strip.tres) | 2 | 原地起手 | 移除每名敌人至多6点护甲，自身获得等同于实际移除总量的护甲。 |
| [饥渴圣餐](../../resources/enemy_moves/god_thirst.tres)<br>[enemy_136](../../resources/cards/monster_cards/god_thirst.tres) | 3 | 原地起手 | 【吸血】。对所有敌人各造成6点伤害。 |

[待制作战场与暂缓方案](PLAN.md) · [已移出正式遭遇的内容](CHANGELOG.md#retired)
