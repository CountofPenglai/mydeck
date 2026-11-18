# 游侠牌表

> 数据来源：`resources/cards/*.tres` 中的 `CardData` 资源。默认值按 `scripts/cards/card_data.gd` 解释。

> 2026-11-18 已确认下一版的 11 张卡牌与配套武器改动，尚待实现。下表为当前资源快照。[下一版卡牌正文、武器与裁定](ranger_combat_rework.md)

- 当前收录：25 张
- 当前游戏的初始卡组为险步突袭×3、衔尾射击×2、猎影穿行×2、透支灵感×1（共 8 张）。
- 下一版初始卡组为险步突袭×5、衔尾射击×2、猎影穿行×1（共 8 张，设计定稿、待实现）。
- “武器射程”表示实际射程还会受角色、装备、状态和地表效果影响。
- 卡面说明使用资源的有效显示文本：优先 `card_text`，旧资源缺失时回退 `description`；`resolution_rules` 可在详情中单独查看。
- [重做机制与卡牌设计记录](ranger_rework_mechanics.md)：本轮游侠卡牌重做、元素陷阱、仇恨等级、地表时点与卡牌文本分层均已实现。眩晕牌的层数再平衡仍是后续工作。

## 基础

| 名称 | 类型 | AP | 目标/射程 | 特殊 | 说明 | 资源 |
| --- | --- | ---: | --- | --- | --- | --- |
| 猎影穿行 | 技能 | 1 | 指定范围；范围 3 | 连击 | 连击：其他手牌不少于 6 张。选择范围 3 内、与至少 1 名敌人相邻的空格，特殊移动至该格并进入潜行。 | [ranger_shadow_passage.tres](../../resources/cards/ranger_shadow_passage.tres) |
| 透支灵感 | 技能 | 1 | 自身 | 连击 | 连击：无条件。抽 2 张牌。若以连击模式打出，抽牌后增加 2 点弃牌债务；本回合结束时，按手牌顺序弃置至多等同于累计债务的牌，然后清空债务。 | [ranger_overdrawn_inspiration.tres](../../resources/cards/ranger_overdrawn_inspiration.tres) |
| 险步突袭 | 攻击 | 2 | 单体；近战配件射程 | 连击 | 连击：选择并弃置 1 张其他手牌。使用近战配件进行1次武器打击。 | [ranger_perilous_assault.tres](../../resources/cards/ranger_perilous_assault.tres) |
| 衔尾射击 | 攻击 | 2 | 单体；远程配件射程 | 连击 | 连击：本回合你已使用近战配件进行过武器打击。使用远程配件进行1次武器打击，然后将目标击退1格。 | [ranger_followup_shot.tres](../../resources/cards/ranger_followup_shot.tres) |

## 普通

| 名称 | 类型 | AP | 目标/射程 | 特殊 | 说明 | 资源 |
| --- | --- | ---: | --- | --- | --- | --- |
| 守候猎物 | 技能 | 1 | 公开敌人意图 | — | 选择 1 个公开的敌人意图。使其 AP 预算 -1，然后获得实际减少的 AP。 | [ranger_waiting_prey.tres](../../resources/cards/ranger_waiting_prey.tres) |
| 弩索牵引 | 攻击 | 2 | 单体；远程配件射程 | — | 使用远程配件进行 1 次武器打击。目标存活时，将其朝你强制移动至多 1 格，然后采集目标最终所在格中的元素。 | [ranger_crossbow_tether.tres](../../resources/cards/ranger_crossbow_tether.tres) |
| 百味齐备 | 技能 | 1 | 自身 | — | 抽 2 张牌。若你的元素库存中有至少 2 种不同的基础元素，额外抽 1 张；若四种基础元素齐全，再额外抽 1 张。 | [ranger_full_flavor.tres](../../resources/cards/ranger_full_flavor.tres) |
| 尽程一矢 | 攻击 | 2 | 单体；远程配件射程 | 连击 | 连击：目标与你的距离等于远程配件对该目标的实际射程。使用远程配件进行1次获得+X伤害加值的武器打击，X等于你与目标的距离-1，最高为+3。 | [ranger_farthest_arrow.tres](../../resources/cards/ranger_farthest_arrow.tres) |
| 踏境追刃 | 攻击 | 2 | 单体；近战配件射程 | 连击 | 连击：你位于元素地表。使用近战配件进行1次武器打击，然后额外采集你所在格中的元素。 | [ranger_surface_pursuit.tres](../../resources/cards/ranger_surface_pursuit.tres) |
| 潜踪整备 | 技能 | 1 | 自身 | — | 选择并弃置至多2张其他手牌，然后抽等量牌。进入潜行。你的下回合开始时，获得1 AP。 | [ranger_stealth_preparation.tres](../../resources/cards/ranger_stealth_preparation.tres) |

## 稀有

| 名称 | 类型 | AP | 目标/射程 | 特殊 | 说明 | 资源 |
| --- | --- | ---: | --- | --- | --- | --- |
| 交错猎步 | 攻击 | 2 | 单体；武器射程 | — | 你选择近战或远程组件、1 名敌人和合法落点。使用远程组件时，打击后特殊移动至目标相邻空格，并使你本回合下一次由游侠武器牌结算的近战打击伤害 x1.5；使用近战组件时，打击后特殊移动至距目标 2 至 3 格的空格并进入潜行。 | [ranger_cross_hunt_step.tres](../../resources/cards/ranger_cross_hunt_step.tres) |
| 回锋不止 | 攻击 | 1 | 单体；武器射程 | 连击 | 连击：近战模式本回合伤害加值 -2（可叠加）。使用当前近战组件进行 1 次武器打击。本牌在弃牌堆时，你可以弃置 1 张手牌，将本牌移回手牌。 | [ranger_relentless_backslash.tres](../../resources/cards/ranger_relentless_backslash.tres) |
| 异域诱饵 | 技能 | 2 | 指定范围；范围 3 | — | 在范围 3 内的 1 个元素地表空格放置 1 个【元素陷阱】。<br><br>【元素陷阱】具有 1 耐久，仇恨等级为 1。其受到攻击后，在该攻击结算完成后【爆炸】。<br><br>【爆炸】：将所在格的元素地表扩散至所有相邻合法格，然后摧毁此陷阱。 | [ranger_exotic_sampling.tres](../../resources/cards/ranger_exotic_sampling.tres) |
| 无缝追击 | 攻击 | 1 | 单体；武器射程 | 连击 | 连击：选择并弃置 2 张其他手牌。选择近战或远程组件进行 1 次武器打击。若以连击模式打出，本回合下一张手牌可以忽略自身连击条件并作为连击牌打出。 | [ranger_seamless_pursuit.tres](../../resources/cards/ranger_seamless_pursuit.tres) |
| 猎场封锁 | 攻击 | 2 | 单体；武器配件射程 | — | 选择 1 个武器配件及其射程内敌人的攻击意图。使该意图 AP 预算 -1，并获得实际减少的 AP，然后使用所选配件进行 1 次武器打击。 | [ranger_hunting_ground_lockdown.tres](../../resources/cards/ranger_hunting_ground_lockdown.tres) |
| 窃取预案 | 攻击 | 2 | 单体；武器射程 | — | 武器打击并检视目标手牌。匕首复制 1 张可复制牌加入手牌，本回合费用 -1 且打出后或回合结束时放逐；弩弃置目标 1 张手牌，然后抽 1 张。 | [ranger_steal_plan.tres](../../resources/cards/ranger_steal_plan.tres) |
| 绝处续弦 | 攻击 | 1 | 单体；武器射程 | 连击 | 连击：本牌是唯一手牌。进行 1 次武器打击，然后抽 3 张牌；若抽牌后你有其他手牌，结算完成后选择并弃置 1 张。 | [ranger_desperate_string.tres](../../resources/cards/ranger_desperate_string.tres) |
| 藏锋再起 | 攻击 | 2 | 单体；武器射程 | 余势、连击、共享：战士/游侠 | 连击：弃置 1 张手牌。进行 1 次武器打击。余势：从弃牌堆放逐 1 张牌。该次武器打击获得 +2 伤害加值。 | [hidden_blade_again.tres](../../resources/cards/hidden_blade_again.tres) |

## 史诗

| 名称 | 类型 | AP | 目标/射程 | 特殊 | 说明 | 资源 |
| --- | --- | ---: | --- | --- | --- | --- |
| 三相解剖 | 攻击 | 2 | 单体；武器射程 | 连击 | 连击：本回合实际采集的元素至少 2 枚。对同一目标依次进行至多 3 次近战武器打击；每次打击将武器基础伤害改为 1，目标死亡后停止后续打击。每次造成正数生命伤害时，分别按通用规则采集目标格。 | [ranger_tri_phase_dissection.tres](../../resources/cards/ranger_tri_phase_dissection.tres) |
| 双相猎影 | 附魔 | 2 | 自身 | — | 进入潜行，分别获得一次进攻续接和一次防御续接：主动攻击破隐或敌方行动被潜行抵消后，可各重新进入潜行一次。两次耗尽或下回合结束时弃置。 | [ranger_dual_phase_hunt.tres](../../resources/cards/ranger_dual_phase_hunt.tres) |
| 异域爆瓶 | 攻击 | 2 | 指定范围；远程配件射程 | — | 采集你所在格及所有相邻格中的元素。选择本次采集的 1 至 2 种不同元素，将其投掷至远程配件范围内的 1 格。<br>对目标格造成基础伤害 8 加你的敏捷伤害加值，对所有相邻格造成基础伤害 4 加你的敏捷伤害加值。依次将所选元素施加于目标格，然后将目标格最终生成的元素地表扩散至所有相邻合法格。 | [ranger_exotic_bottle.tres](../../resources/cards/ranger_exotic_bottle.tres) |
| 无处不猎 | 攻击 | 1 | 单体；武器射程 | — | 武器打击。每场3次：本牌在弃牌堆且手牌变空，或在牌库且本回合打出第3张牌时，自动移回手牌。 | [ranger_no_place_to_hunt.tres](../../resources/cards/ranger_no_place_to_hunt.tres) |
| 猎手三幕 | 附魔 | 2 | 单体；武器射程 | — | 附魔：你预选 1 名敌人与 1 种武器模式，并将本牌移入你的附魔区。你此后打出的第 1 张其他牌令目标随机弃置 1 张手牌；第 2 张使你在目标仍存活且位于所选武器范围内时自动打击目标；第 3 张使你进入潜行，然后将本牌移入弃牌堆。本牌最晚在本回合结束时移入弃牌堆。 | [ranger_hunter_three_acts.tres](../../resources/cards/ranger_hunter_three_acts.tres) |
| 终猎宣告 | 攻击 | 3 | 单体；武器射程 | — | 仅潜行可用。匕首破隐伤害x3，未击杀则锁定匕首至下回合；弩破隐伤害x2，并复制本次消耗的弩特调载荷。 | [ranger_final_hunt_declaration.tres](../../resources/cards/ranger_final_hunt_declaration.tres) |

## 传说

| 名称 | 类型 | AP | 目标/射程 | 特殊 | 说明 | 资源 |
| --- | --- | ---: | --- | --- | --- | --- |
| 猎杀时刻 | 攻击 | 0 | 单体；武器射程 +2 | — | 你选择近战或远程组件进行 1 次武器打击。若目标在打击前的生命不高于生命上限的 50%，本次打击伤害 x2。近战组件击杀目标后，你进入潜行。使用远程组件时，本牌攻击范围 +2，并忽略远程攻击的地表伤害减免。 | [ranger_hunt_moment.tres](../../resources/cards/ranger_hunt_moment.tres) |
