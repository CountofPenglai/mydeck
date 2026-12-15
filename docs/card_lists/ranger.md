# 游侠牌表

> 数据来源：`resources/cards/*.tres` 中的 `CardData` 资源。默认值按 `scripts/cards/card_data.gd` 解释。

> 2026-11-20 已更新游侠的 11 张卡牌、配套武器和连击机制。[卡牌正文、武器与裁定](ranger_combat_rework.md)

- 原稿 25 张，正式图鉴 23 张。标有「废案」的牌已于 2026-12-15 [下架](pending_rulings.md)，保留原文。
- 初始卡组为险步突袭×5、衔尾射击×2、猎影穿行×1（共 8 张）。
- “武器射程”表示实际射程还会受角色、装备、状态和地表效果影响。
- 卡面说明使用资源的有效显示文本：优先 `card_text`，旧资源缺失时回退 `description`；`resolution_rules` 可在详情中单独查看。
- [重做机制与卡牌设计记录](ranger_rework_mechanics.md)：本轮游侠卡牌重做、元素陷阱、仇恨等级、地表时点与卡牌文本分层均已实现。眩晕牌的层数再平衡仍是后续工作。

## 基础

| 名称 | 类型 | AP | 目标/射程 | 特殊 | 说明 | 资源 |
| --- | --- | ---: | --- | --- | --- | --- |
| 猎影穿行 | 技能 | 1 | 指定范围；范围 3 | 转移 | 连击计数低于5时，转移至范围3内与敌人相邻的1个空格，本回合你的下一次武器攻击行动获得+2伤害加值。连击计数不低于5时，转移至范围3内的1个空格，进入潜行，抽1张牌。 | [ranger_shadow_passage.tres](../../resources/cards/ranger_shadow_passage.tres) |
| 险步突袭 | 攻击 | 2 | 单体；近战配件射程 | — | 近战。进行1次武器打击。若你的连击计数不低于5，本次打击获得+2伤害加值。若你的手牌不多于3张，本次打击再获得+2伤害加值。 | [ranger_perilous_assault.tres](../../resources/cards/ranger_perilous_assault.tres) |
| 衔尾射击 | 攻击 | 2 | 单体；远程配件射程 | 连击 | 连击：本回合你已使用近战配件进行过武器打击。使用远程配件进行1次武器打击，然后将目标击退1格。 | [ranger_followup_shot.tres](../../resources/cards/ranger_followup_shot.tres) |

## 普通

| 名称 | 类型 | AP | 目标/射程 | 特殊 | 说明 | 资源 |
| --- | --- | ---: | --- | --- | --- | --- |
| 守候猎物 | 技能 | 1 | 两个端点；范围 3，再选距第一点至多 2 格 | — | 选择范围3内的1个空格，再选择距该格至多2格的另一个空格，在两格之间放置1条【绊索陷阱】。 | [ranger_waiting_prey.tres](../../resources/cards/ranger_waiting_prey.tres) |
| 弩索牵引 | 攻击 | 2 | 单体；远程配件射程 | — | 远程。进行1次武器打击。若目标存活，将其向你牵引2格。若你的连击计数不低于3，本次牵引的碰撞伤害+3。 | [ranger_crossbow_tether.tres](../../resources/cards/ranger_crossbow_tether.tres) |
| 百味齐备 | 技能 | 2 | 自身 | 连击 | 连击：你本回合使用过消耗品。抽4张牌。 | [ranger_full_flavor.tres](../../resources/cards/ranger_full_flavor.tres) |
| 尽程一矢 | 攻击 | 2 | 单体；远程配件射程 | 连击 | 连击：目标与你的距离等于远程配件对该目标的实际射程。使用远程配件进行1次获得+X伤害加值的武器打击，X等于你与目标的距离-1，最高为+3。 | [ranger_farthest_arrow.tres](../../resources/cards/ranger_farthest_arrow.tres) |
| 踏境追刃 | 攻击 | 1 | 单体；近战配件射程 | 连击 | 连击：你位于元素地表。近战。进行1次武器打击。若你本回合进行过远程攻击，本次打击获得+2伤害加值。 | [ranger_surface_pursuit.tres](../../resources/cards/ranger_surface_pursuit.tres) |
| 潜踪整备 | 技能 | 1 | 自身 | — | 选择并弃置至多2张其他手牌，然后抽等量牌。进入潜行。你的下回合开始时，获得1 AP。 | [ranger_stealth_preparation.tres](../../resources/cards/ranger_stealth_preparation.tres) |

## 稀有

| 名称 | 类型 | AP | 目标/射程 | 特殊 | 说明 | 资源 |
| --- | --- | ---: | --- | --- | --- | --- |
| 交错猎步 | 攻击 | 2 | 单体；武器射程 | 转移 | 你选择近战或远程组件、1 名敌人和合法落点。使用远程组件时，打击后转移至目标相邻空格，并使你本回合下一次由游侠武器牌结算的近战打击伤害 x1.5；使用近战组件时，打击后转移至距目标 2 至 3 格的空格并进入潜行。 | [ranger_cross_hunt_step.tres](../../resources/cards/ranger_cross_hunt_step.tres) |
| 回锋不止 | 攻击 | 1 | 单体；武器射程 | 连击 | 连击：近战模式本回合伤害加值 -2（可叠加）。使用当前近战组件进行 1 次武器打击。本牌在弃牌堆时，你可以弃置 1 张手牌，将本牌移回手牌。 | [ranger_relentless_backslash.tres](../../resources/cards/ranger_relentless_backslash.tres) |
| 异域诱饵 | 技能 | 2 | 指定范围；范围 3 | — | 在范围 3 内的 1 个元素地表空格放置 1 个【元素陷阱】。<br><br>【元素陷阱】具有 1 耐久，仇恨等级为 1。其受到攻击后，在该攻击结算完成后【爆炸】。<br><br>【爆炸】：将所在格的元素地表扩散至所有相邻合法格，然后摧毁此陷阱。 | [ranger_exotic_sampling.tres](../../resources/cards/ranger_exotic_sampling.tres) |
| 无缝追击 | 攻击 | 1 | 单体；武器射程 | 连击 | 连击：选择并弃置 2 张其他手牌。选择近战或远程组件进行 1 次武器打击。若以连击模式打出，本回合下一张手牌可以忽略自身连击条件并作为连击牌打出。 | [ranger_seamless_pursuit.tres](../../resources/cards/ranger_seamless_pursuit.tres) |
| 猎场封锁 | 技能 | 2 | 指定空格；范围 3 | — | 在范围3内的1个空格放置1个【震荡陷阱】。 | [ranger_hunting_ground_lockdown.tres](../../resources/cards/ranger_hunting_ground_lockdown.tres) |
| 透支灵感 | 技能 | 1 | 自身 | 连击 | 连击：本回合结束时弃置2张牌。抽3张牌。 | [ranger_overdrawn_inspiration.tres](../../resources/cards/ranger_overdrawn_inspiration.tres) |
| 窃取预案（废案） | 攻击 | 2 | 单体；武器射程 | — | 武器打击并检视目标手牌。匕首复制 1 张可复制牌加入手牌，本回合费用 -1 且打出后或回合结束时放逐；弩弃置目标 1 张手牌，然后抽 1 张。 | [ranger_steal_plan.tres](../../resources/cards/ranger_steal_plan.tres) |
| 绝处续弦 | 攻击 | 1 | 单体；武器射程 | 连击 | 连击：本牌是唯一手牌。进行 1 次武器打击，然后抽 3 张牌；若抽牌后你有其他手牌，结算完成后选择并弃置 1 张。 | [ranger_desperate_string.tres](../../resources/cards/ranger_desperate_string.tres) |
| 藏锋再起 | 攻击 | 2 | 单体；武器射程 | 余势、连击、共享：战士/游侠 | 连击：弃置 1 张手牌。进行 1 次武器打击。余势：从弃牌堆放逐 1 张牌。该次武器打击获得 +2 伤害加值。 | [hidden_blade_again.tres](../../resources/cards/hidden_blade_again.tres) |

## 史诗

| 名称 | 类型 | AP | 目标/射程 | 特殊 | 说明 | 资源 |
| --- | --- | ---: | --- | --- | --- | --- |
| 三相解剖 | 攻击 | 2 | 单体；近战配件射程 | 连击 | 连击：你本回合进行过近战攻击和远程攻击。近战。对同一目标依次进行3次武器打击，每次打击的武器基础伤害视为1。每次打击后，使目标受到的伤害+1，持续至目标的回合结束，可叠加。 | [ranger_tri_phase_dissection.tres](../../resources/cards/ranger_tri_phase_dissection.tres) |
| 双相猎影 | 附魔 | 2 | 自身 | — | 进入潜行，分别获得一次进攻续接和一次防御续接：主动攻击破隐或敌方行动被潜行抵消后，可各重新进入潜行一次。两次耗尽或下回合结束时弃置。 | [ranger_dual_phase_hunt.tres](../../resources/cards/ranger_dual_phase_hunt.tres) |
| 异域爆瓶 | 攻击 | 2 | 指定范围；远程配件射程 | 投掷 | 投掷。选择远程配件射程内的1格。你可以消耗至多2种不同的库存基础元素，各1份。对中心格造成10加智力伤害加值的伤害，对相邻格造成6加智力伤害加值的伤害。每消耗1份元素，上述伤害均+2。若消耗了元素，依次向中心格施加这些元素，再将最终地表扩散至相邻格。 | [ranger_exotic_bottle.tres](../../resources/cards/ranger_exotic_bottle.tres) |
| 无处不猎 | 攻击 | 1 | 单体；武器射程 | — | 武器打击。每场3次：本牌在弃牌堆且手牌变空，或在牌库且本回合打出第3张牌时，自动移回手牌。 | [ranger_no_place_to_hunt.tres](../../resources/cards/ranger_no_place_to_hunt.tres) |
| 猎手三幕（废案） | 附魔 | 2 | 单体；武器射程 | — | 附魔：你预选 1 名敌人与 1 种武器模式，并将本牌移入你的附魔区。你此后打出的第 1 张其他牌令目标随机弃置 1 张手牌；第 2 张使你在目标仍存活且位于所选武器范围内时自动打击目标；第 3 张使你进入潜行，然后将本牌移入弃牌堆。本牌最晚在本回合结束时移入弃牌堆。 | [ranger_hunter_three_acts.tres](../../resources/cards/ranger_hunter_three_acts.tres) |
| 终猎宣告 | 攻击 | 3 | 单体；武器射程 | — | 仅潜行时可用。选择武器组件进行1次破隐打击。匕首的破隐伤害倍率至少为3，未击杀目标时锁定匕首至你的下回合开始。弩的破隐伤害倍率至少为2，击杀目标后重新进入潜行。 | [ranger_final_hunt_declaration.tres](../../resources/cards/ranger_final_hunt_declaration.tres) |

## 传说

| 名称 | 类型 | AP | 目标/射程 | 特殊 | 说明 | 资源 |
| --- | --- | ---: | --- | --- | --- | --- |
| 猎杀时刻 | 攻击 | 0 | 单体；武器射程 +2 | — | 你选择近战或远程组件进行 1 次武器打击。若目标在打击前的生命不高于生命上限的 50%，本次打击伤害 x2。近战组件击杀目标后，你进入潜行。使用远程组件时，本牌攻击范围 +2，并忽略远程攻击的地表伤害减免。 | [ranger_hunt_moment.tres](../../resources/cards/ranger_hunt_moment.tres) |
