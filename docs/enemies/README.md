# 敌人现状

[更新日志](CHANGELOG.md) · [更新计划](PLAN.md) · [玩家牌与诅咒](../card_lists/README.md)

按正式冒险的[出场快照](../../scripts/adventure/adventure_enemy_snapshot.gd)与[招式目录](../../scripts/enemies/enemy_move_catalog.gd)统计。两章共 **24 种可直接出场的敌人**，另有灰垒圣骑复起后的军神圣骸。25 个形态共绑定 95 个招式 ID，另有 3 个遗兵招式。召唤物、备用模板与已退出编队的招式分开计算。

[行动与预警](#move-resources) · [危险与施咒](#danger-casting) · [第一章编队](#chapter-one) · [沉湖猎团](#sunken-hunt-intents) · [法拉克斯](#phalanx) · [主祭](#high_priest) · [渊鳞](#abyss_scale) · [第二章编队](#chapter-two) · [鬼灵骑士](#spectral_knight) · [军士长小队](#sergeant) · [灰垒圣骑与军神圣骸](#boss-miracles)

<a id="move-resources"></a>

## 看懂一轮行动

1. **声明。** 敌人没有真实手牌。按当前武器、阶段、剩余次数与可达性筛出招式，再按权重抽选。固定循环和联合作战按各自规则决定下一招。某招被打断，下一次仍按已经声明过它处理。没有合法候选时通常声明[疾跑贴近](PLAN.md#enemy-sprint)，途中进入射程也不补刀。仅配置了「疾跑＋一刀」的敌人能在开场这样追击。
2. **开场走位。** 执行时再选落点。每个自身回合的基础移动距离为 2＋⌊敏捷÷3⌋。先为计划动作预留 AP，普通移动够不到合适落点时才考虑花费 2 AP 疾跑，增加当前移动距离的 50%，向下取整。标明原地起手的招式跳过这一步。招式本身的冲锋、转移仍按正文处理。
3. **逐步执行。** 每步重验当前 AP、目标、射程、阻挡和使用次数。实际发动才付费、消耗次数，走共用[出牌结算](../card_lists/README.md#action-kinds)。一步及其所有触发、死亡检查结清后再处理下一步。指定继承目标的追击不能换人。
4. **收尾。** 开场和收尾共用移动距离与每回合一次的疾跑机会。即使 AP 用尽，也可走完剩余距离。带【收尾·驻足】则停步。没有备用出牌。军令、追加意图和召唤物另见对应敌人。

**配合走位**　需要配合的敌人在合法落点中考虑[队友距离](../../scripts/enemies/enemy_formation_position.gd)。支援者倾向与搭档相距 3 格以内，前排更愿意上前接敌。鱼人祭司和大湖主祭会照顾最近的在场队友。已声明的招式仍可走出队形施放，落单后恢复原有追击方式。

查实现可从[选招](../../scripts/enemies/enemy_move_planner.gd)、[走位](../../scripts/enemies/enemy_move_position.gd)、[执行](../../scripts/enemies/enemy_move_executor.gd)、[追加意图](../../scripts/enemies/enemy_additional_intent.gd)进入。

<a id="threat-preview"></a>

### 仇恨、点名和锁区

| 战场提示 | 已经确定的内容 | 玩家可以怎样应对 |
| --- | --- | --- |
| 脚印与数字 | 普通地面上剩余的自主移动格数，计入已声明的疾跑。起始驻足为 0 格 | 留意地形消耗，脚印为 0 时仍可发动招式自带的冲锋和转移 |
| 橙红枪锋 | 冲锋，旁边的数值是伤害 | 结合点名或锁区判断路线 |
| 蓝色双箭头 | 这一步还会逼近、撤退或转移，与旁边的效果共用一组 AP 点 | 按住 Shift 对照图例，在敌人详情查看位移条件 |
| 实时第一仇恨 | 当前最受关注的目标。普通招式执行时再选合法目标 | 拉开距离、改仇恨或利用遮挡 |
| 点名，范围以蓝色虚线提示 | 锁定同一角色，出手时瞄准其当前格。目标失效则失败 | 把攻击带离队友，避开中线、槌头或后续段 |
| [高危区域](PLAN.md#high-risk-area)，红色实线 | 固定强化格，攻击方向仍可改变 | 离开红区可以避开强化。留在区内但没有被招式命中也不会受伤 |
| 锁区，红色实线 | 锁定地格或路线。原目标离开仍按公开格结算 | 离开红区，必要时阻止敌人到达指定起点 |

[目标评分](../../scripts/enemies/enemy_target_selection_service.gd)为 20 × 仇恨等级 − 2 × 六边形距离 ＋ 条件倾向 ＋ 4 × 可用协攻层数。收割倾向对半血及以下加 12 分，四分之一血及以下改加 24 分。同分优先仇恨高、距离近者，再按角色优先和稳定 ID 排序。第一仇恨可以与点名不同。[潜行](../card_lists/README.md#ranger)时位置可见，招式暂不公开。解除潜行后才公开并锁定显式目标。

### 位移与拦截

- [冲锋](PLAN.md#enemy-charge)按目标或预告格确定朝向，沿直线尽量冲满。六向限定方向，贯穿允许穿过角色和可破坏物。侧翼也会撞上永久障碍。每段首次踏入冰面可延长 2 格。范围武器攻击每段只计一次打击，逐人结算防护。
- 每层[护卫](PLAN.md#guard-layers)每轮能为每名相邻友军各代受一次单体武器打击。双持同一次打击共用承受者，代受不连锁。主动离开警戒范围可触发[借机攻击](../card_lists/PLAN.md#reaction-attacks)，只有移动者本人因此损失生命才截停。
- [缓慢](../card_lists/PLAN.md#slow)削减移动距离。[眩晕](../card_lists/PLAN.md#stun-resistance)跨回合累计，达到晕抗时清空进度，跳过下个自身回合的行动，保留回合开始和结束结算。

<a id="danger-casting"></a>

## 危险与施咒

冒险按[敌人本身的阶级](../../scripts/adventure/adventure_battle_danger_service.gd)提高生命和伤害。鱼人冠军在混合战和主祭战里都按强怪算，普通随从不会因为加入强怪编队而升阶。

| 阶级 | 生命 | 伤害 | 适用对象 |
| --- | --- | --- | --- |
| 普通、爪牙 | — | — | 两章普通士兵、鱼人和遗兵等 |
| 强怪 | +35% | +15% | 冠军、祭司、鱼人护卫、刑罚骑士、执旗官 |
| 精英 | +50% | +20% | 沉湖猎团、法拉克斯、军士长四人组、鬼灵骑士 |
| 首领 | +60% | +25% | 大湖主祭、渊鳞、灰垒圣骑与军神圣骸 |

阶级和危险度的百分比相加。生命和伤害均向下取整，最后加受咒固定值。固定伤害、环境伤害、自伤与直接失去生命均不吃伤害提升。例如危险 8 时，渊鳞的生命为 ⌊182 × (1 + 60% + 20%)⌋ = 327。撞礁仍损失 6 点。

[地图危险度](../../scripts/adventure/adventure_danger_service.gd)在 0～3 无加成，4／8／12／16 起对敌方生命和伤害分别提高 10%／20%／40%／60%。每跨过一个门槛，排入一个倒计时为 2 的强化。新进入的非首领战同时推进各项倒计时，每战最多兑现最早的一项。首领与重开不消耗次数。

[受咒者](../../scripts/adventure/adventure_battle_danger_service.gd)按编队中预设的位置固定，表中用粗体标出。第一章额外生命 +6、伤害 +1，第二章 +10、+2。未被危险强化的精英战有 50% 概率携咒，已强化时不再抽第二次。首领带专属诅咒。胜利后可指定一名队员获得本场诅咒或放弃，打断施咒不影响领取。危险度超过 16 后的[强敌拦截](../design/PLAN.md#treasure)只给 5 金币并保留奇物效果，携咒者也不掉落诅咒。

[随机受咒](../../scripts/enemies/enemy_curse_rules.gd)默认从开战起生效，状态栏标出咒名，保留章节固定加成，不消耗 AP 或占用招式顺位。目前逐咒额外被动尚未定稿。法拉克斯在鸣钟后尝试施咒一次，三位首领各有专属触发时机。详见[诅咒强化](PLAN.md#enemy-curse-enhancement)和[玩家的业与报](../card_lists/README.md#curse-pools)。

[抽取](../../scripts/adventure/adventure_curse_pool.gd)先等概率选通用池或章节池，再在池内等概率选取。[精英](PLAN.md#elite-curse-pool)无论随机携咒或危险强化，都从通用池中排除不休。

- 通用　[鲜血之业](../../resources/enemy_moves/curse_blood.tres)（[neutral_002](../../resources/cards/curse_industry_blood.tres)）、[跛行之业](../../resources/enemy_moves/curse_cripple.tres)（[neutral_004](../../resources/cards/curse_industry_cripple.tres)）、[凭依之业](../../resources/enemy_moves/curse_possession.tres)（[neutral_011](../../resources/cards/curse_industry_possession.tres)）、[不休之业](../../resources/enemy_moves/curse_unrest.tres)（[neutral_015](../../resources/cards/curse_industry_unrest.tres)）
- 第一章　[溺亡之业](../../resources/enemy_moves/curse_drowning.tres)（[neutral_019](../../resources/cards/curse_industry_drowning.tres)）、[孤绝之业](../../resources/enemy_moves/curse_isolation.tres)（[neutral_020](../../resources/cards/curse_industry_isolation.tres)）、[鳞化之业](../../resources/enemy_moves/curse_scale.tres)（[neutral_021](../../resources/cards/curse_industry_scale.tres)）
- 第二章　[殉道之业](../../resources/enemy_moves/curse_martyrdom.tres)（[neutral_022](../../resources/cards/curse_industry_martyrdom.tres)）、[施舍之业](../../resources/enemy_moves/curse_alms.tres)（[neutral_023](../../resources/cards/curse_industry_alms.tres)）、[升天之业](../../resources/enemy_moves/curse_ascension.tres)（[neutral_024](../../resources/cards/curse_industry_ascension.tres)）、[裁决之业](../../resources/enemy_moves/curse_judgment.tres)（[neutral_025](../../resources/cards/curse_industry_judgment.tres)）

**下表读法**　招式名链接到招式资源，编号链接到动作牌。AP 按步列出。起始驻足禁止开场走位，收尾驻足禁止收尾移动。隔一次声明表示刚声明过的招式下次常规选择权重为零。面板按 1 级、默认难度、危险 0、未受咒列出，箭头表示阶级加成前后。倍率前生命为基础生命加 3 倍力量，沉锚者在倍率后另补 1 点。[武器](../../scripts/enemies/enemy_state.gd)列为基础伤害与射程，未计属性。未定稿的数值和权重均为试行。

<a id="chapter-one"></a>

## 第一章

**战场上的风**　第一章随机战场在空地上散布 1～2 格不相邻的[风元素](../card_lists/PLAN.md#battle-elements)。角色可以站上风元素格，不阻挡视线。初始风元素被消耗后不再恢复。渊鳞的专属甲板保持固定布局。

**[水生](PLAN.md#abyss-rework)**　所有单位进入水格均无额外移动消耗。水中受到的火属性伤害减半，获得的治疗提高 50%。[初始水域](../card_lists/PLAN.md#battle-elements)消耗后不恢复，战斗中生成的水格持续 3 轮。只有渊鳞在场时才有深渊凝视。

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
| 精英 | [鱼人猎手](#drowned_hunter)、**[沉锚者](#sunken_anchor)** | `sunken_hunt_elite` |
| 首领 | **[大湖主祭](#high_priest)**、[鱼人冠军](#fish_champion)、[鱼人护卫](#fish_guard) | `high_priest_boss` |
| 首领 | **[渊鳞](#abyss_scale)** | `abyss_scale_boss` |

| 单位 | 生命 | 力／敏／智 | 武器伤害／射程 | 特点 |
| --- | --- | --- | --- | --- |
| [流寇刀手](#bandit_blade) | 28 | 3／7／2 | 3／1 | 贴近后追杀残血。 |
| [流寇弩手](#bandit_bow) | 23 | 2／8／2 | 3／4 | 协同射击，受压时退射。 |
| [饥饿鱼人](#hungry_fish) | 23 | 2／4／2 | 3／2 | 出场时获得1层坚韧。最终死亡后，在自身格及周围一圈生成水域。 |
| [鱼叉鱼人](#harpoon_fish) | 31 | 2／5／2 | 4／2 | 交替使用攻后潜伏和钩拽追击。 |
| [鱼人冠军](#fish_champion) | 46 → 62 | 4／6／2 | 4／2，长枪 2／3 | 大剑进入架势，换枪冲锋，可接终势。 |
| [鱼人祭司](#fish_priest) | 40 → 54 | 2／5／4 | 2／3 | 造水、治疗、赐福，利用水岸位置控场。 |
| [鱼人护卫](#fish_guard) | 52 → 70 | 3／3／2 | 4／3 | 逐人护卫，可经友军身边的水格驰援。 |
| [沉锚者](#sunken_anchor) | 70 → 106 | 6／3／5 | 4／1 | 投锚、呼唤、回收。破坏巨锚可打断配合。 |
| [鱼人猎手](#drowned_hunter) | 46 → 69 | 3／8／2 | 4／2，远投 4／4 | 捕网定身，投矛扎穿后拔矛牵引。 |
| [法拉克斯](#phalanx) | 156 → 234 | 6／3／0 | 6／1 | 四招循环，最多三处永久故障。 |
| [大湖主祭](#high_priest) | 88 → 140 | 3／5／4 | 2／4 | 兼爱链接三人，每第 4 个自身回合施放覆舟大潮。 |
| [渊鳞](#abyss_scale) | 182 → 291 | 5／11／3 | 4／1 | 先击沉甲板，水中目标进入斩杀线后转入血腥狂潮。 |

第一章[试行面板与伤害](PLAN.md#chapter-one-baseline)对应的冒险生命合计为弱怪 46～54、混合 74～100、强怪 116～132、沉湖猎团 175、法拉克斯 234、主祭三人组 272、渊鳞 291。

<a id="bandit_blade"></a>

### 流寇刀手 · `bandit_blade`

追斩对生命不高于 50%／25% 的目标分别加 10／20 权重，取最高档。目标在武器射程外时，突进连斩加 10。追击只认原目标，需另付 2 AP。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [逼命追斩](../../resources/enemy_moves/blade_pursuit.tres)<br>[enemy_046](../../resources/cards/monster_cards/pursuing_slash.tres) | 2 | — | 追斩生命不高于一半的目标时伤害 +2，不高于四分之一时改为 +4。 |
| [突进连斩](../../resources/enemy_moves/blade_charge.tres)<br>[enemy_019](../../scripts/cards/dynamic_card_factory.gd) → [enemy_043](../../resources/cards/monster_cards/strike_melee.tres) | 2＋2 | 驻足、隔一次声明、继承目标 | 朝范围 3 内的目标冲锋 3 格，打击撞到的敌人。若原目标仍在武器范围内，再对其打击一次。 |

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
| [扑食](../../resources/enemy_moves/fish_pounce.tres)<br>[enemy_001](../../resources/cards/monster_cards/approach_bite.tres) → [enemy_049](../../resources/cards/monster_cards/hungry_bite.tres) | 1＋2 | 隔一次声明、继承目标 | 逼近至多1格并啃咬，再对同一目标发动饥噬。目标在水格时，饥噬施加1层缓慢。 |

<a id="harpoon_fish"></a>

### 鱼叉鱼人 · `harpoon_fish`

初次选择时，在水格给钩拽追击加 10，在陆地给攻后潜伏加 10。之后两招交替。轮到的招式无法声明就疾跑贴近，保留下一招。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [攻后潜伏](../../resources/enemy_moves/harpoon_hide.tres)<br>[enemy_014](../../resources/cards/monster_cards/sewage_spit.tres) → [enemy_051](../../resources/cards/monster_cards/still_water_hide.tres) | 1＋1 | — | 污水喷吐后沿至多4步的路径移动到水格，获得3点护甲。 |
| [钩拽追击](../../resources/enemy_moves/harpoon_pursuit.tres)<br>[enemy_050](../../resources/cards/monster_cards/hook_thrust.tres) → [enemy_043](../../resources/cards/monster_cards/strike_melee.tres) | 2＋2 | 继承目标 | 钩叉造成伤害后拉近目标1格，再对同一目标进行近战打击。 |

<a id="fish_champion"></a>

### 鱼人冠军 · `fish_champion`

[三名强怪](PLAN.md#fish-strong-rework)在强怪战中两两搭配。[冠军](PLAN.md#fish-champion-rework)持大剑沉剑收身，获得 4 护甲并进入架势。破浪冲锋换长枪，朝点名者当前格贯穿 5 格并向两侧撞开角色。落点仍有架势且能另付 2 AP 时接半径 2 的回旋斩。长枪追击后获得借机攻击，断潮重劈换回大剑。

[沉剑收身](../../resources/enemy_moves/champion_parry.tres) 2 AP（[enemy_070](../../resources/cards/monster_cards/champion_parry.tres)） · [破浪冲锋](../../resources/enemy_moves/champion_charge.tres) 2（终势另付 2） AP（[enemy_072](../../resources/cards/monster_cards/champion_charge.tres) → [enemy_071](../../resources/cards/monster_cards/champion_thrust.tres)） · [长枪追击](../../resources/enemy_moves/champion_double.tres) 2 AP（[enemy_073](../../resources/cards/monster_cards/champion_double.tres)） · [断潮重劈](../../resources/enemy_moves/champion_cleave.tres) 3 AP（[enemy_069](../../resources/cards/monster_cards/champion_cleave.tres)）。

<a id="fish_priest"></a>

### 鱼人祭司 · `fish_priest`

[祭司](PLAN.md#fish-priest-rework)唤雨先铺水，再为范围内友军各恢复 5 生命。治疗时仍处于水格的友军通常恢复 7 生命。赐福可叠加武器攻击伤害和吸血次数，施术者死亡时移除。溺水咒定身水中敌人，将岸边敌人向水格牵引 1 格。

[唤雨祷歌](../../resources/enemy_moves/priest_tide.tres) 2 AP（[enemy_066](../../resources/cards/monster_cards/priest_tide.tres)） · [怒潮赐福](../../resources/enemy_moves/priest_heal.tres) 2 AP（[enemy_067](../../resources/cards/monster_cards/priest_heal.tres)） · [溺水咒](../../resources/enemy_moves/priest_strike.tres) 3 AP（[enemy_068](../../resources/cards/monster_cards/priest_strike.tres)）。

<a id="fish_guard"></a>

### 鱼人护卫 · `fish_guard`

[护卫](PLAN.md#fish-guard-rework)可转移到范围 4 内友军身边的空水格，代受后可反击。沉盾固守提供 6 护甲和一层临时护卫。长矛命中施加缓慢，喷涌用扇形水流击退敌人。

[守潮突刺](../../resources/enemy_moves/guard_stab.tres) 2 AP（[enemy_206](../../resources/cards/monster_cards/guard_stab.tres)） · [怒潮喷涌](../../resources/enemy_moves/guard_bash.tres) 3 AP（[enemy_065](../../resources/cards/monster_cards/guard_bash.tres)） · [潜流驰援](../../resources/enemy_moves/guard_cover.tres) 3 AP（[enemy_064](../../resources/cards/monster_cards/guard_cover.tres)） · [沉盾固守](../../resources/enemy_moves/guard_brace.tres) 2 AP（[enemy_207](../../resources/cards/monster_cards/guard_brace.tres)）。

<a id="sunken-hunt-intents"></a>

### 沉湖猎团

[双人循环](PLAN.md#sunken-hunt-rework)依次是投锚配捕网、呼唤配投矛、回收配拔矛或突刺。两人都结束行动才推进下一轮，按[各自的实际状态](../../scripts/enemies/sunken_hunt_coordination.gd)决定失锚、减员后的行动。

<a id="sunken_anchor"></a>

#### 沉锚者 · `sunken_anchor`

预判直击和震荡均无法命中时，两人先疾跑贴近，保留投锚轮次。朝点名者当前格直线投锚，最远 5 格。可挡锚，直击 9、震荡 3 点力量伤害。沉湖巨锚有 12 耐久。击破巨锚可打断呼唤，并使回收改为近身横扫。沉锚者落单后以自己为中心呼唤，与回收交替。

[沉锚轰落](../../resources/enemy_moves/anchor_throw.tres) 3 AP（[enemy_213](../../resources/cards/monster_cards/anchor_throw.tres)） · [深湖呼唤](../../resources/enemy_moves/anchor_call.tres) 3 AP（[enemy_214](../../resources/cards/monster_cards/anchor_call.tres)） · [绞索回收](../../resources/enemy_moves/anchor_recall.tres) 3 AP（[enemy_215](../../resources/cards/monster_cards/anchor_recall.tres)）。

<a id="drowned_hunter"></a>

#### 鱼人猎手 · `drowned_hunter`

捕网优先配合投锚。双人接敌和投网收尾时，猎手倾向离对手 3 格，投矛收尾时倾向 4 格。沉锚者已经点名但尚未投锚时，猎手尽量让开投掷路线。投矛实际造成生命损失才扎穿，下轮可拔矛并牵引 2 格。落单时优先拔矛，否则在投矛和近战突刺间轮换。

[定身捕网](../../resources/enemy_moves/hunter_net.tres) 2 AP（[enemy_209](../../resources/cards/monster_cards/hunter_net.tres)） · [远程投矛](../../resources/enemy_moves/hunter_spear.tres) 2 AP（[enemy_210](../../resources/cards/monster_cards/hunter_spear.tres)） · [拔矛](../../resources/enemy_moves/hunter_extract.tres) 2 AP（[enemy_211](../../resources/cards/monster_cards/hunter_extract.tres)） · [鱼叉突刺](../../resources/enemy_moves/hunter_stab.tres) 2 AP（[enemy_212](../../resources/cards/monster_cards/hunter_stab.tres)）。

<a id="phalanx"></a>

### 法拉克斯 · `phalanx`

按[四招循环](PLAN.md#phalanx-rework)出招，晕抗 4。第 2、4、6 个自身回合结束时，各随机一处尚未故障的部件永久失灵。状态先公开部位，轮到对应招式才揭示变化。招式被打断仍推进顺位，疾跑贴近保留顺位。

- [压舷](../../resources/enemy_moves/phalanx_press.tres) 2 AP（[enemy_060](../../resources/cards/monster_cards/phalanx_press.tres)） → [制动失灵](../../resources/enemy_moves/phalanx_brake.tres) 2 AP（[enemy_201](../../resources/cards/monster_cards/phalanx_brake.tres)）。两招均可任意角度瞄准。故障后改为宽 3、长 6 的【无视地形】【贯穿】【冲锋】，中线 11、侧翼 8 点力量伤害，穿越障碍后须合法落地。
- [铺轨重槌](../../resources/enemy_moves/phalanx_hammer.tres) 4 AP（[enemy_061](../../resources/cards/monster_cards/phalanx_hammer.tres)） → [槌头脱轨](../../resources/enemy_moves/phalanx_derail.tres) 4 AP（[enemy_202](../../resources/cards/monster_cards/phalanx_derail.tres)）。沿任意角度砸向目标当前格，最远 6 格。中心 16 伤、眩晕 4，外围一圈及槌臂 9 伤。故障后改为投掷，下个自身回合开始沿线收槌。
- [倾覆](../../resources/enemy_moves/phalanx_overturn.tres) 3 AP（[enemy_203](../../resources/cards/monster_cards/phalanx_overturn.tres)） → [彻底散架](../../resources/enemy_moves/phalanx_shatter.tres) 3 AP（[enemy_204](../../resources/cards/monster_cards/phalanx_shatter.tres)）。倾覆预告偏心圆。彻底散架改为相邻一圈 11 伤、眩晕 2，加上距离 2～5 格内随机 8 格各 5 伤。落点提前公开，随后全向暴露破绽。
- [沉钟回响](../../resources/enemy_moves/phalanx_echo.tres) 3 AP（[enemy_062](../../resources/cards/monster_cards/phalanx_echo.tres)） → [钟体破裂](../../resources/enemy_moves/phalanx_crack.tres) 3 AP（[enemy_205](../../resources/cards/monster_cards/phalanx_crack.tres)）。固定中心、半径 5 格，故障后近远伤害互换强弱，眩晕改为击退。

**送葬钟声**　受咒时，第 4 招鸣钟结清后再尝试以 0 AP 施咒。鸣钟未发动或施咒时目标已失效，保留机会至下次鸣钟。每场最多成功施咒一次。

<a id="high_priest"></a>

### 大湖主祭 · `high_priest`

**兼爱之业**　战斗开始固定链接主祭、冠军和护卫，后两人伤害 +1。护卫、减伤与护甲结算后，将实际生命损失尽量均分，余数优先留给受击者，每名同伴每段最多分摊 2 点，不再次分摊。三人俱在时 10 点分为 6＋2＋2。每名随从确认死亡时，主祭另失去 5 点生命，不再分摊。主祭先死则存活随从失去链接与增伤。压低同伴血线可诱使主祭消耗生命治疗，再转火主祭。

[主祭](PLAN.md#high-priest-review)借水中友军各释放一次半径 2 的潮汐。生命高于 12 才能献出 12 生命，给同伴恢复 12 并叠加伤害与减伤，主祭死亡时解除。涡流铺水并向中心牵引。每第 4 个自身回合固定施放宽 7 长 8 的覆舟大潮，依次造成伤害、击退和铺水，错过不补。

[共鸣潮声](../../resources/enemy_moves/lake_bless.tres) 2 AP（[enemy_075](../../resources/cards/monster_cards/lake_bless.tres)） · [舍身祈愿](../../resources/enemy_moves/lake_heal.tres) 2 AP（[enemy_076](../../resources/cards/monster_cards/lake_heal.tres)） · [涡流](../../resources/enemy_moves/lake_spring.tres) 2 AP（[enemy_077](../../resources/cards/monster_cards/lake_spring.tres)） · [覆舟大潮](../../resources/enemy_moves/lake_wave.tres) 4 AP（[enemy_078](../../resources/cards/monster_cards/lake_wave.tres)）。

<a id="abyss_scale"></a>

### 渊鳞 · `abyss_scale`

**深渊凝视和衰竭**　渊鳞在场时，水中敌人每回合打出的第一张非诅咒牌额外消耗 1 AP。离水或冻结脚下水面可避开。渊鳞每个自身回合结束失去 3 生命。

**[血腥狂潮](PLAN.md#abyss-rework)**　行动和死亡检查结清后，若有存活敌人站在水格且生命不高于 25%，立即进入第二阶段。饕餮之业点名替换下一意图。打击后仍在斩杀线则斩杀，发动后未击杀则反噬 15 生命。未发动不反噬、不自动重试。

**[冲锋与击沉](../../scripts/enemies/abyss_scale_rules.gd)**　首段瞄准点名者当前格，每段贯穿 6 格。后续从实际落点按预告的左右方向连续转 120°。第一阶段两段，狂潮后三段，各自支付 AP。撞礁承受 6 固定伤害并取消后续段。咬碎船体锁定甲板，第二阶段的深渊巨口在锁定区域内选第一仇恨。两招只打击中心目标，对半径 2 内敌人施加 2 层缓慢，击沉中心与相邻甲板。

[狂澜冲锋](../../resources/enemy_moves/abyss_charge.tres) 2＋1（狂潮时再付 1） AP（[enemy_079](../../resources/cards/monster_cards/abyss_charge.tres) → [enemy_138](../../resources/cards/monster_cards/abyss_return.tres)） · [咬碎船体](../../resources/enemy_moves/abyss_sink.tres) 2 AP（[enemy_080](../../resources/cards/monster_cards/abyss_sink.tres)） · [深渊巨口](../../resources/enemy_moves/abyss_maw.tres) 2 AP（[enemy_208](../../resources/cards/monster_cards/abyss_maw.tres)） · [暴食追袭](../../resources/enemy_moves/abyss_hunt.tres) 2＋1 AP（[enemy_081](../../resources/cards/monster_cards/abyss_hunt.tres) → [enemy_084](../../resources/cards/monster_cards/abyss_bite.tres)） · [潜渊](../../resources/enemy_moves/abyss_hide.tres) 2 AP（[enemy_082](../../resources/cards/monster_cards/abyss_hide.tres)） · [饕餮之业](../../resources/enemy_moves/abyss_gluttony.tres) 3 AP（[enemy_083](../../resources/cards/monster_cards/abyss_gluttony.tres)）。

<a id="abyss-battlefield"></a>

#### 船体与礁石

[深渊孤舟](../../resources/battle/templates/abyss_ship.tres)采用 12 列、9 行的六边格坐标，裁去外围 36 格，形成 **72 格**不规则战场。开场有 10 格甲板、56 格水域和 6 格永久礁石。66 格可站立，渊鳞从水格 **C9** 出场。

行从上到下为 A～I，列从左到右为 1～12。B、D、F、H 行向右错开半格。图中 `P` 为可部署甲板，`.` 为水域，`@` 为渊鳞起点，`#` 为礁石，`-` 为地图外。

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
- **礁石。** B7、C4、G9 各为一块小礁石。南侧 H4、H5、I5 三格连成一块三角形大礁石。四处礁石都阻挡通行和视线，与甲板之间至少隔一格水域。
- **击沉。** 甲板沉没后成为水格。临时铺水也能触发血腥狂潮，判断时看结算结束后的实际地表。

<a id="chapter-two"></a>

## 第二章 · 灰垒

**[灰垒战场](PLAN.md#bastion-battlefield)**　[普通战场](../../scripts/battle/bastion_field.gd)布置两片 4～7 格魔血焦土和 1～2 个军用炸药桶，强怪战为 2～3 片 5～9 格焦土和 2～3 个桶。焦土按土元素处理，消耗后不恢复。按泥坑规则施加缓慢，步入多耗 1 格移动距离。遇火爆燃，遇风形成沙暴，遇水形成毒沼。两翼[高台](../card_lists/PLAN.md#high-ground)影响移动、视线、射程与坠落。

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
| 强 | **[执旗官](#standard_bearer)**、[灰垒盾卫](#gray_shield_guard)、[圣枪兵](#holy_spearman) | `banner_spearhead` |
| 强 | **[刑罚骑士](#punishment_knight)**、[马丁弟兄](#field_priest)、[灰垒盾卫](#gray_shield_guard) | `penitent_wall` |
| 强 | **[灰垒盾卫](#gray_shield_guard)**、[灰垒盾卫](#gray_shield_guard)、[要塞弩手](#fortress_crossbow) ×2 | `crossbow_square` |
| 强 | **[刑罚骑士](#punishment_knight)**、[执旗官](#standard_bearer) | `punishment_banner` |
| 精英 | **[军士长](#holy_bastion_commander)**、[重锤兵](#siege_hammer)、[精英卫士](#siege_shield)、[爆破手](#siege_bomber) | `holy_bastion_commander_elite` |
| 精英 | **[鬼灵骑士](#spectral_knight)** | `spectral_knight_elite` |
| 首领 | **[灰垒圣骑](#gray_bastion_paladin)** | `gray_bastion_paladin_boss` |

| 单位 | 生命 | 力／敏／智 | 武器伤害／射程 | 特点 |
| --- | --- | --- | --- | --- |
| [灰垒盾卫](#gray_shield_guard) | 42 | 4／3／2 | 3／1 | 开战获得 4 护甲，有护甲时获得借机攻击。 |
| [要塞弩手](#fortress_crossbow) | 29 | 2／4／3 | 6／5 | 交替使用火、风两种箭，优先引爆可波及敌人的桶。 |
| [圣枪兵](#holy_spearman) | 62 | 4／5／2 | 4／2，花冠 6／3 | 第 3 个自身回合殉圣，血绽后持续失去生命。 |
| [马丁弟兄](#field_priest) | 32 | 2／4／5 | 3／3 | 一哄而散。每轮首次受到近战打击后远离攻击者至多2格，护甲完全吸收也触发。 |
| [刑罚骑士](#punishment_knight) | 88 → 118 | 6／5／2 | 6／1 | 晕抗 4。其他角色确认死亡后失控，爪牙和召唤物除外。 |
| [执旗官](#standard_bearer) | 65 → 87 | 4／8／4 | 3／2、6／1 | 晕抗 3。旗下 3 格内伤害 +2、移动距离 +1。插旗后额外减伤 2。 |
| [鬼灵骑士](#spectral_knight) | 182 → 273 | 4／9／4 | 4／1 | 开场双剑、双枪、双弩，声明时免费唤醒。 |
| [精英卫士](#siege_shield) | 44 → 66 | 4／6／3 | 3／1 | 每轮首次武器打击减伤 4，受令配合处决。 |
| [军士长](#holy_bastion_commander) | 67 → 100 | 6／7／4 | 4／2 | 亲自出招并号令一名随员，晕抗 4。 |
| [重锤兵](#siege_hammer) | 41 → 61 | 6／2／2 | 6／1 | 肩撞和重砸交替，受令时摧城碾压。 |
| [爆破手](#siege_bomber) | 26 → 39 | 2／5／4 | 3／5 | 投掷破片弹，贴身时可爆破脱身。晕抗 2。 |
| [灰垒圣骑](#gray_bastion_paladin) | 97 → 155 | 6／5／3 | 5／1 | 圣徽提供加护。首次破柱或生命降至半数时预告神谕，死亡后军神圣骸复起。 |
| [军神圣骸](#military_god_remains) | 127 → 203（上限 406） | 7／6／4 | 6／2 | 破碎的圣徽会使对应的奇迹扭曲。已经公开的奇迹不改变。 |

<a id="gray_shield_guard"></a>

### 灰垒盾卫 · `gray_shield_guard`

[据守](PLAN.md#gray-shield-guard-rework)随护甲有无即时切换，重新获得护甲不刷新本回合的借机攻击。两招按声明轮换。列阵推进依靠普通移动接敌，攻击后获得 4 护甲。盾墙压进打击 +3，自身及相邻友军各获得 4 护甲。

[列阵推进](../../resources/enemy_moves/wall_advance.tres) 2 AP（[enemy_085](../../resources/cards/monster_cards/wall_advance.tres)） · [盾墙压进](../../resources/enemy_moves/wall_watch.tres) 4 AP（[enemy_086](../../resources/cards/monster_cards/wall_watch.tres)）。

<a id="fortress_crossbow"></a>

### 要塞弩手 · `fortress_crossbow`

[盾弩方阵](PLAN.md#bastion-strong-encounters)中第一名弩手先用燃烧矢，第二名先用鼓风矢。各自在声明后切换弹种，独立索敌。

[引火者](PLAN.md#fortress-crossbow-rework)交替发射燃烧矢和鼓风矢，两招都须距离至少 2 格。打击后向目标格施火或风。弩手直接引爆的[军用炸药桶](../card_lists/PLAN.md#movable-objects)爆炸伤害 +4。

[燃烧矢](../../resources/enemy_moves/fortress_snipe.tres) 2 AP（[enemy_087](../../resources/cards/monster_cards/fortress_snipe.tres)） · [鼓风矢](../../resources/enemy_moves/fortress_load.tres) 2 AP（[enemy_088](../../resources/cards/monster_cards/fortress_load.tres)）。

<a id="holy_spearman"></a>

### 圣枪兵 · `holy_spearman`

[并肩突刺](PLAN.md#holy-spearman-rework)可搭配疾跑，打击后所有相邻且能攻击同一目标的近战友军各助攻一次。横扫按武器完整射程覆盖。殉圣失去 4 生命，直线穿刺后在末端绽放，再换猩红花冠。从下个自身回合结束起，每回合失去 3 生命。

[并肩突刺](../../resources/enemy_moves/holy_stab.tres) 2 AP（[enemy_089](../../resources/cards/monster_cards/holy_stab.tres)） · [横扫千军](../../resources/enemy_moves/holy_sweep.tres) 4 AP（[enemy_090](../../resources/cards/monster_cards/holy_sweep.tres)） · [殉圣](../../resources/enemy_moves/holy_bloom.tres) 4 AP（[enemy_091](../../resources/cards/monster_cards/holy_bloom.tres)）。

<a id="field_priest"></a>

### 马丁弟兄 · `field_priest`

三个马丁共用一个单位。[分头包扎](../../scripts/status/martin_companion.gd)向范围 3 内至多两名其他友军各派一人，分别恢复 4 生命。小马丁在宿主下次主动攻击前协攻一次，造成 4 点伤害后返回。没有触发时在宿主下次回合结束返回。至少一人留守。

[齐声祷告](../../scripts/cards/bastion_support_effect.gd)按实际发动时留守人数计算，优先攻击范围 3 内不同敌人，每人一次，计入智力后基础伤害为 4。各目标独立判断潜行。**一哄而散**每轮首次受到近战打击后远离攻击者至多 2 格，护甲全挡也触发。选招权重试行。

[分头包扎](../../resources/enemy_moves/martin_bandage.tres) 2 AP（[enemy_092](../../resources/cards/monster_cards/martin_bandage.tres)） · [齐声祷告](../../resources/enemy_moves/martin_pray.tres) 2 AP（[enemy_093](../../resources/cards/monster_cards/martin_pray.tres)）。

<a id="punishment_knight"></a>

### 刑罚骑士 · `punishment_knight`

**血刑失控**　在其他角色首次确认死亡后永久生效。马丁弟兄只看本体。坚韧救回、召唤物消散都不触发。当下已经公开的目标和预警保持不变，下次选招使用[失控权重](PLAN.md#penitent-rework)。

两阶段均可点名发动[血肉犁行](PLAN.md#penitent-plow)。其他角色可站到路线上拦截。被推行者撞到另一名角色时双方各受 4 点固定伤害，骑士停步。抓取招式只在投掷落地时触发地表与陷阱。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [拖刃进军](../../resources/enemy_moves/penitent_march.tres)<br>[enemy_094](../../resources/cards/monster_cards/penitent_march.tres) | 2 | 常态 | 获得6点护甲，向敌人移动至多2格，对前方范围2的120°扇形内所有敌人造成5点力量伤害。 |
| [刑罚宣告](../../resources/enemy_moves/penitent_verdict.tres)<br>[enemy_096](../../resources/cards/monster_cards/penitent_verdict.tres) | 3 | 常态、点名 | 抓取相邻的指定敌人，投至范围4内的空格，造成8点力量伤害。 |
| [血肉犁行](../../resources/enemy_moves/penitent_ride.tres)<br>[enemy_098](../../resources/cards/monster_cards/penitent_ride.tres) | 4 | 两阶段、点名、驻足 | 起手调整至多 2 格。朝点名目标【推行】【冲锋】6 格，对首名拦截者造成8点力量伤害并持续推动。失控时可推行友军。 |
| [血路](../../resources/enemy_moves/penitent_blood.tres)<br>[enemy_095](../../resources/cards/monster_cards/penitent_blood.tres) | 2 | 失控 | 移动至多3格，对实际路径（含起点和终点）周围1格的所有其他角色各造成7点力量伤害，每名角色限1次。 |
| [投掷处刑](../../resources/enemy_moves/penitent_sentence.tres)<br>[enemy_097](../../resources/cards/monster_cards/penitent_sentence.tres) | 4 | 失控、点名 | 抓取相邻的指定角色，投至范围5内的空格，造成12点力量伤害。对落点周围1格内的其他角色造成8点力量伤害。 |
| [无赦奔踏](../../resources/enemy_moves/penitent_stampede.tres)<br>[enemy_099](../../resources/cards/monster_cards/penitent_stampede.tres) | 4 | 失控、锁区、原地起手 | 【六向】【贯穿】【冲锋】4 格，宽 3。对中线和两侧的所有其他角色分别造成【13】和【8】点力量伤害，向两侧撞开中线上的角色 2 格。抵达后，对 1 名相邻敌人造成武器伤害。【收尾·驻足】 |

<a id="standard_bearer"></a>

### 执旗官 · `standard_bearer`

**圣垒战旗**　携旗时，执旗官在协同推进和收尾走位时优先让更多队友留在 3 格光环内。灰垒盾卫和圣枪兵在前压时也会考虑与执旗官的距离。插旗后执旗官恢复佩剑进攻走位。战旗有 16 点生命，插旗挡移动、允许视线通过，拾放保留剩余生命。战旗范围内有玩家、其他友军接敌或自身遇袭时[优先插旗](PLAN.md#standard-bearer-rework)。拾旗后至少使用一次携旗招式才能再次插旗。携旗阵亡会在原格留下战旗。毁旗后永久使用佩剑。

| 招式与行动 ID | AP | 限制与预警 | 效果 |
| --- | --- | --- | --- |
| [协同推进](../../resources/enemy_moves/banner_advance.tres)<br>[enemy_100](../../resources/cards/monster_cards/banner_advance.tres) | 2 | 携旗 | 向敌人移动至多3格。旗下友军获得9点护甲，移动距离+2，持续至各自下个回合结束。 |
| [圣旗所指](../../resources/enemy_moves/banner_signal.tres)<br>[enemy_101](../../resources/cards/monster_cards/banner_signal.tres) | 2 | 携旗、执行时索敌 | 【远程】对范围5内的1名敌人造成4点智力伤害，施加2层缓慢。其仇恨等级+2，持续1轮。 |
| [确立阵地](../../resources/enemy_moves/banner_plant.tres)<br>[enemy_102](../../resources/cards/monster_cards/banner_plant.tres) | 4 | 携旗 | 在相邻空格插旗并切换武器，向敌人移动至多3格，对目标造成【4】＋武器伤害，再对自身周围1格内的其他敌人造成6点敏捷伤害。 |
| [身先士卒](../../resources/enemy_moves/banner_lead.tres)<br>[enemy_316](../../resources/cards/monster_cards/banner_lead.tres) | 2 | 佩剑 | 【近战】向目标移动至多3格，途中可穿过友军。对目标造成武器伤害，若目标周围1格没有你的其他友军，伤害加值+4。 |
| [直刺咽喉](../../resources/enemy_moves/banner_surround.tres)<br>[enemy_103](../../resources/cards/monster_cards/banner_surround.tres) | 3 | 佩剑、高危区域 | 原地起手，执行时索敌。对长4、宽1直线上的敌人造成【3】＋武器伤害，命中【高危区域】内的敌人时改为【12】＋武器伤害。施加1层缓慢，仇恨等级+2，持续1轮。 |
| [执旗呐喊](../../resources/enemy_moves/banner_return.tres)<br>[enemy_104](../../resources/cards/monster_cards/banner_return.tres) | 4 | 佩剑、有旗 | 移动至多4格至战旗旁，拾旗。范围3内友军伤害+3、敌军伤害−3，持续至各自下个回合结束。若战旗被毁，原地呐喊，范围降为2，加减值均为1。 |

<a id="spectral_knight"></a>

### 鬼灵骑士 · `spectral_knight`

[四个意图](PLAN.md#spectral-knight-rework)按上一次声明与局势加权。护阵转移并加 8 护甲，命令两把残剑警戒。齐射投枪并在目标身后留下断枪，命令两把朽弩跟射。列阵转移至多三件近战遗兵，每个成功落点周围一圈分别造成 5 点法术伤害。骑士本体以蓝光追踪点名者，冲锋 5 格、宽 3，中线武器伤害 +4、两侧 +1，向两侧撞开角色。每把断枪的红线在声明时固定，骑士转向后仍可走出枪线。第一道命令让一把断枪立即跟进，第二道让其余断枪本轮最后行动。

[亡魂护阵](../../resources/enemy_moves/spectral_dance.tres) 2＋1＋1 AP（[enemy_105](../../resources/cards/monster_cards/spectral_dance.tres) → [enemy_108](../../resources/cards/monster_cards/spectral_order.tres) → [enemy_108](../../resources/cards/monster_cards/spectral_order.tres)） · [亡魂齐射](../../resources/enemy_moves/spectral_volley.tres) 2＋1＋1 AP（[enemy_107](../../resources/cards/monster_cards/spectral_volley.tres) → [enemy_108](../../resources/cards/monster_cards/spectral_order.tres) → [enemy_108](../../resources/cards/monster_cards/spectral_order.tres)） · [亡魂列阵](../../resources/enemy_moves/spectral_rank.tres) 3 AP（[enemy_106](../../resources/cards/monster_cards/spectral_rank.tres)） · [亡魂冲锋](../../resources/enemy_moves/spectral_charge.tres) 2＋1＋1 AP（[enemy_320](../../resources/cards/monster_cards/spectral_charge.tres) → [enemy_108](../../resources/cards/monster_cards/spectral_order.tres) → [enemy_108](../../resources/cards/monster_cards/spectral_order.tres)）。

<a id="relics"></a>

**[流动遗兵](../../scripts/enemies/spectral_relics.gd)**　开场残剑、断枪、朽弩各两件，断枪最多三件。沉睡时可与角色共格，被占位时在最近合法格唤醒。声明时免费唤醒，执行时每道命令花骑士 1 AP。醒来的遗兵有飞行、爪牙和固定 5 生命，各自触发协攻。完成一次攻击或被击破后在实际落点沉睡，未发动攻击可跨回合留场。骑士死亡则消散。受咒沿用被动强化，法典已退出战斗。

- 残剑　[亡者警戒](../../resources/enemy_moves/relic_sword.tres) 0 AP（[enemy_109](../../resources/cards/monster_cards/relic_sword.tres)）。获得 4 护甲，移动至多 3 格，警戒范围 2。
- 断枪　[亡者奔袭](../../resources/enemy_moves/relic_lance.tres) 0 AP（[enemy_110](../../resources/cards/monster_cards/relic_lance.tres)）。沿预告方向贯穿 6 格。
- 朽弩　[亡者狙击](../../resources/enemy_moves/relic_bolt.tres) 0 AP（[enemy_111](../../resources/cards/monster_cards/relic_bolt.tres)）。射程 6，紧随骑士射击同一目标。

<a id="sergeant"></a>

### 军士长小队

[四人组](PLAN.md#sergeant-rework)初始总生命 266。军士长每轮先选一条[军令](../../scripts/enemies/siege_strategy.gd)，受令者以专属招式替代常规行动，双方连续出手，各自付费。随员阵亡后保留原权重，只执行军士长自己的部分。中断一方不取消另一方能合法执行的动作。军士长阵亡后，存活随员下次起各用常规意图。减员不追加施咒。

<a id="siege_shield"></a>

#### 精英卫士 · `siege_shield`

[精英卫士](PLAN.md#sergeant-guard)每轮首次受到武器打击减伤 4。受令时以两次相差 60° 的袈裟斩配合处决。平时可连舞、架盾反击或冲锋追斩残血目标。

[袈裟连斩](../../resources/enemy_moves/siege_assist.tres) 2＋2 AP（[enemy_307](../../resources/cards/monster_cards/siege_left.tres) → [enemy_308](../../resources/cards/monster_cards/siege_right.tres)） · [剑盾连舞](../../resources/enemy_moves/siege_dance.tres) 2＋2 AP（[enemy_309](../../resources/cards/monster_cards/siege_shield.tres) → [enemy_310](../../resources/cards/monster_cards/siege_blade.tres)） · [铁壁还击](../../resources/enemy_moves/siege_defense.tres) 2 AP（[enemy_311](../../resources/cards/monster_cards/siege_defense.tres)） · [飞身追斩](../../resources/enemy_moves/siege_chase.tres) 4 AP（[enemy_312](../../resources/cards/monster_cards/siege_chase.tres)）。

<a id="holy_bastion_commander"></a>

#### 军士长 · `holy_bastion_commander`

- **摧城（40）**　破阵横扫将敌人定向击退至重锤兵的预告路线。
- **合围处决（25）**　无情铁手牵引点名者，卫士两次斩击后军士长重验原目标与距离，再接贯喉。
- **[焦土](PLAN.md#sergeant-scorched-earth)（35）**　撼地践踏朝点名者当前格在扇形内铺土，爆破手随后引火。

[破阵横扫](../../resources/enemy_moves/siege_breach.tres) 2 AP（[enemy_300](../../resources/cards/monster_cards/siege_breach.tres)） · [合围处决](../../resources/enemy_moves/siege_execution.tres) 2＋2 AP（[enemy_301](../../resources/cards/monster_cards/siege_hand.tres) → [enemy_302](../../resources/cards/monster_cards/siege_throat.tres)） · [撼地践踏](../../resources/enemy_moves/siege_earth.tres) 2 AP（[enemy_303](../../resources/cards/monster_cards/siege_earth.tres)）。

<a id="siege_hammer"></a>

#### 重锤兵 · `siege_hammer`

常规招式按肩撞、震地重砸交替。肩撞在碰到首名角色时停止，撞到敌人施加 2 层眩晕。受令时沿固定方向贯穿 7 格、宽 3，军士长未能推人也不改向。

[摧城碾压](../../resources/enemy_moves/siege_roll.tres) 4 AP（[enemy_304](../../resources/cards/monster_cards/siege_roll.tres)） · [肩撞](../../resources/enemy_moves/siege_shoulder.tres) 2 AP（[enemy_305](../../resources/cards/monster_cards/siege_shoulder.tres)） · [震地重砸](../../resources/enemy_moves/siege_slam.tres) 4 AP（[enemy_306](../../resources/cards/monster_cards/siege_slam.tres)）。

<a id="siege_bomber"></a>

#### 爆破手 · `siege_bomber`

常规投掷破片弹，贴身时可爆破脱身。受令时投出三枚火焰爆弹，一枚追踪点名者，两枚锁定地格，逐枚检查投掷距离。

[烈火齐投](../../resources/enemy_moves/siege_fire.tres) 4 AP（[enemy_313](../../resources/cards/monster_cards/siege_fire.tres)） · [破片弹](../../resources/enemy_moves/siege_fragment.tres) 2 AP（[enemy_314](../../resources/cards/monster_cards/siege_fragment.tres)） · [爆破脱身](../../resources/enemy_moves/siege_escape.tres) 2 AP（[enemy_315](../../resources/cards/monster_cards/siege_escape.tres)）。

<a id="boss-miracles"></a>

### 灰垒大教堂的两阶段

[灰垒大教堂](PLAN.md#gray-cathedral)使用[专用布局](../../scripts/enemies/cathedral_battle.gd)。祭台不可破坏，四根圣徽廊柱各有 8 耐久，三张长椅各有 4 耐久。破柱立即移除加护，并改变随后声明的对应奇迹。

| 廊柱 | 完好时加护 | 圣骸完整招式 | 破坏后扭曲招式 |
| --- | --- | --- | --- |
| 圣剑 | 每回合首次武器打击伤害 +3 | 万军之剑 | 天降审判 |
| 圣翼 | 飞行，基础移动距离 +2 | 圣翼降临 | 折翼坠击 |
| 圣盾 | 伤害减免 +2 | 不破圣盾 | 剥夺圣盾 |
| 圣杯 | 回合结束恢复 4 生命 | 生命圣餐 | 饥渴圣餐 |

<a id="oracle"></a>

**神谕**在首次破柱或圣骑降至半血时预告。优先取同批最早破坏的圣徽，无破柱时随机选一个。达到半血时选扭曲版，包括同批破柱和半血。下个自身回合开始以 0 AP 追加一次，接着执行原招。

**转阶段**发生在圣骑确认死亡后、判定胜利之前。圣骸在祭台格复起，将相邻角色击退 2 格。派生效果结清后，第一招按当时圣翼柱的状态固定为圣翼降临或折翼坠击，随后按组合间隔选择。场上剩余柱子保留，未发动的神谕与原回合不移交。

<a id="gray_bastion_paladin"></a>

#### 灰垒圣骑 · `gray_bastion_paladin`

[灰垒圣骑](PLAN.md#gray-paladin-rework)以[迫阵](PLAN.md#paladin-press)逼近第一仇恨目标，目标与相邻同伴均摊 30 点伤害。回身擒杀先贯穿 5 格，再从落点相邻且实际因此失血的目标中选一人过肩摔。驻剑提供 10 护甲和借机攻击，下一招固定裁决重剑，六向各长 6 格，也能击毁圣徽柱。

[迫阵](../../resources/enemy_moves/paladin_press.tres) 4 AP（[enemy_125](../../resources/cards/monster_cards/paladin_press.tres)） · [回身擒杀](../../resources/enemy_moves/paladin_double.tres) 2＋2 AP（[enemy_126](../../resources/cards/monster_cards/paladin_double.tres) → [enemy_340](../../resources/cards/monster_cards/paladin_throw.tres)） · [驻剑](../../resources/enemy_moves/paladin_guard.tres) 2 AP（[enemy_127](../../resources/cards/monster_cards/paladin_guard.tres)） · [裁决重剑](../../resources/enemy_moves/paladin_verdict.tres) 4 AP（[enemy_128](../../resources/cards/monster_cards/paladin_verdict.tres)） · [虔信之业](../../resources/enemy_moves/god_oracle.tres) 0 AP（[enemy_137](../../resources/cards/monster_cards/god_oracle.tres)）。

<a id="military_god_remains"></a>

#### 军神圣骸 · `military_god_remains`

[圣骸](PLAN.md#military-god-rework)在 C6 以 **203／406** 生命复起。先算出场生命并取整，再翻倍为上限。圣翼开场，此后在圣翼、圣盾接圣剑、圣杯三组间选择，间隔越长权重越高。圣盾与圣剑各占一回合，声明圣盾后即使被打断也接圣剑。已公开的版本保持不变。

- 圣剑　[万军之剑](../../resources/enemy_moves/god_blades.tres) 4 AP（[enemy_129](../../resources/cards/monster_cards/god_blades.tres)） ／ [天降审判](../../resources/enemy_moves/god_rain.tres) 4 AP（[enemy_133](../../resources/cards/monster_cards/god_rain.tres)）。完整时本体与存活廊柱发射剑气，每人最多命中一次。扭曲后断剑锁定各人的原格，可重叠命中。
- 圣翼　[圣翼降临](../../resources/enemy_moves/god_wing.tres) 4 AP（[enemy_130](../../resources/cards/monster_cards/god_wing.tres)） ／ [折翼坠击](../../resources/enemy_moves/god_fall.tres) 4 AP（[enemy_134](../../resources/cards/monster_cards/god_fall.tres)）。投枪命中并造成生命损失才追加砸地。扭曲后改为宽 3 长 8 的冲锋，撞墙自伤，落点再结算范围伤害。
- 圣盾　[不破圣盾](../../resources/enemy_moves/god_shield.tres) 2 AP（[enemy_131](../../resources/cards/monster_cards/god_shield.tres)） ／ [剥夺圣盾](../../resources/enemy_moves/god_strip.tres) 2 AP（[enemy_135](../../resources/cards/monster_cards/god_strip.tres)）。完整时获得 24 护甲、击退和借机攻击。扭曲后抽取每人至多 8 护甲并牵引。
- 圣杯　[生命圣餐](../../resources/enemy_moves/god_cup.tres) 3 AP（[enemy_132](../../resources/cards/monster_cards/god_cup.tres)） ／ [饥渴圣餐](../../resources/enemy_moves/god_thirst.tres) 3 AP（[enemy_136](../../resources/cards/monster_cards/god_thirst.tres)）。提前摆放三个小圣杯，踩碎者受到 10 伤害，每个留存的杯子恢复 20 生命。扭曲后改为全场吸血攻击。
