# 卡牌固定 ID 对照表

本表的 `card_id` 标识卡牌种类，同种牌的副本和双面牌的两个牌面共用。新增只追加，删除不复用。显示名和路径不参与规则判断。

**2026-12-16 确认，待实现。** 每张冒险永久牌从获得时起另有独立的[实例 ID](../superpowers/plans/2026-12-15-two-chapter-update.md#instance-identity)。例如 5 张险步突袭共用一个 `card_id`，各有自己的实例 ID。图鉴按种类查询，神启和永久删牌按具体实例处理。

```gdscript
var card := CardRegistry.get_card(CardIds.BATTLE_CHARGE)
if card == null:
    return # 内容错误，不收费/不领取
```

每次返回独立卡牌及可变子资源。已经选中的手牌继续使用原实体，不重新取牌。

当前登记 143 种（117 个静态资源、26 个动态定义）。跨职业牌和玩家诅咒使用 `neutral_`；`enemy_` 仅用于敌人专用定义。初次登记校正归属后退役的 `warrior_011`、`enemy_017` 永不复用。

存档版本升级至 10，不转换旧存档。玩家始终可以开始新冒险；进入主菜单不删档，取消覆盖保留原文件。确认开始后先验证新进度写入，再替换当前槽位的主档并清理旧备份/临时文件/旧槽位文件（包括不兼容或损坏文件），删除不可恢复；普通自动保存仍保护不兼容版本。

| ID | 常量 | 当前名称 | 定义来源 |
| --- | --- | --- | --- |
| `warrior_001` | `ARMED_AND_ARMORED` | 披坚执锐 | `res://resources/cards/armed_and_armored.tres` |
| `warrior_002` | `ATTACK_DEFENSE_DANCE` | 攻守轮舞 | `res://resources/cards/attack_defense_dance.tres` |
| `warrior_003` | `BARBARIC_BRAWL` | 野蛮斗殴 | `res://resources/cards/barbaric_brawl.tres` |
| `warrior_004` | `BATTLE_CHARGE` | 冲锋 | `res://resources/cards/battle_charge.tres` |
| `warrior_005` | `BATTLE_CRY` | 临阵怒喝 | `res://resources/cards/battle_cry.tres` |
| `warrior_006` | `BATTLE_SLAM` | 猛击 | `res://resources/cards/battle_slam.tres` |
| `warrior_007` | `BLOODIED_BATTLE` | 浴血奋战 | `res://resources/cards/bloodied_battle.tres` |
| `warrior_008` | `BREACHING_STRIKE` | 凿阵一击 | `res://resources/cards/breaching_strike.tres` |
| `neutral_001` | `CURSE_DISEASE` | 病症 | `res://resources/cards/curse_disease.tres` |
| `neutral_002` | `CURSE_INDUSTRY_BLOOD` | 鲜血之业 | `res://resources/cards/curse_industry_blood.tres` |
| `neutral_003` | `CURSE_INDUSTRY_COUNTERFEIT` | 赝作之业 | `res://resources/cards/curse_industry_counterfeit.tres` |
| `neutral_004` | `CURSE_INDUSTRY_CRIPPLE` | 跛行之业 | `res://resources/cards/curse_industry_cripple.tres` |
| `neutral_005` | `CURSE_INDUSTRY_DISEASE` | 痼病之业 | `res://resources/cards/curse_industry_disease.tres` |
| `neutral_006` | `CURSE_INDUSTRY_GLUTTONY` | 饕餮之业 | `res://resources/cards/curse_industry_gluttony.tres` |
| `neutral_007` | `CURSE_INDUSTRY_GOSPEL` | 福音之业 | `res://resources/cards/curse_industry_gospel.tres` |
| `neutral_008` | `CURSE_INDUSTRY_GREED` | 贪欲之业 | `res://resources/cards/curse_industry_greed.tres` |
| `neutral_009` | `CURSE_INDUSTRY_OFFSPRING` | 孽生之业 | `res://resources/cards/curse_industry_offspring.tres` |
| `neutral_010` | `CURSE_INDUSTRY_PASSING` | 遗逝之业 | `res://resources/cards/curse_industry_passing.tres` |
| `neutral_011` | `CURSE_INDUSTRY_POSSESSION` | 凭依之业 | `res://resources/cards/curse_industry_possession.tres` |
| `neutral_012` | `CURSE_INDUSTRY_PRESERVATION` | 守成之业 | `res://resources/cards/curse_industry_preservation.tres` |
| `neutral_013` | `CURSE_INDUSTRY_UNBOUND` | 无羁之业 | `res://resources/cards/curse_industry_unbound.tres` |
| `neutral_014` | `CURSE_INDUSTRY_UNIVERSAL_LOVE` | 兼爱之业 | `res://resources/cards/curse_industry_universal_love.tres` |
| `neutral_015` | `CURSE_INDUSTRY_UNREST` | 不休之业 | `res://resources/cards/curse_industry_unrest.tres` |
| `warrior_009` | `DEFENSIVE_STANCE` | 防御架势 | `res://resources/cards/defensive_stance.tres` |
| `druid_001` | `DRUID_BINDING_ENCHANTMENT` | 树灵结契 | `res://resources/cards/druid_binding_enchantment.tres` |
| `druid_002` | `DRUID_BLOODWOOD_COVENANT` | 根脉结契 | `res://resources/cards/druid_bloodwood_covenant.tres` |
| `druid_003` | `DRUID_CANOPY_CYCLE` | 蓄翠化形 | `res://resources/cards/druid_canopy_cycle.tres` |
| `druid_004` | `DRUID_CHANNELING_CLAWS` | 灵脉爪击 | `res://resources/cards/druid_channeling_claws.tres` |
| `druid_005` | `DRUID_CURSE_PRAYER` | 驱咒祷词 | `res://resources/cards/druid_curse_prayer.tres` |
| `druid_006` | `DRUID_ELEMENT_INVOCATION` | 引灵 | `res://resources/cards/druid_element_invocation.tres` |
| `druid_007` | `DRUID_FORCED_DRAIN` | 强制汲取 | `res://resources/cards/druid_forced_drain.tres` |
| `druid_008` | `DRUID_MANA_CLAW` | 灵击 | `res://resources/cards/druid_mana_claw.tres` |
| `druid_009` | `DRUID_MOONLIT_MEND` | 月光 | `res://resources/cards/druid_moonlit_mend.tres` |
| `druid_010` | `DRUID_OVERGROWTH_GRAFT` | 法脉寄生 | `res://resources/cards/druid_overgrowth_graft.tres` |
| `druid_011` | `DRUID_ROOT_GUARD` | 植根 | `res://resources/cards/druid_root_guard.tres` |
| `druid_012` | `DRUID_ROOT_OATH` | 群根盟誓 | `res://resources/cards/druid_root_oath.tres` |
| `druid_013` | `DRUID_ROOTED_INSIGHT` | 根系洞察 | `res://resources/cards/druid_rooted_insight.tres` |
| `druid_014` | `DRUID_SPIRIT_PACT` | 灵契 | `res://resources/cards/druid_spirit_pact.tres` |
| `druid_015` | `DRUID_SPIRIT_RESERVE` | 蓄灵 | `res://resources/cards/druid_spirit_reserve.tres` |
| `druid_016` | `DRUID_SPIRIT_WHISPER` | 万灵低语 | `res://resources/cards/druid_spirit_whisper.tres` |
| `druid_017` | `DRUID_VERDANT_STRIKE` | 野性觉醒 | `res://resources/cards/druid_verdant_strike.tres` |
| `druid_018` | `DRUID_WELLSPRING_RETURN` | 灵泉归流 | `res://resources/cards/druid_wellspring_return.tres` |
| `druid_019` | `DRUID_WILD_POUNCE` | 逐野 | `res://resources/cards/druid_wild_pounce.tres` |
| `druid_020` | `DRUID_WILD_SHAPE` | 野性变形 | `res://resources/cards/druid_wild_shape.tres` |
| `druid_021` | `DRUID_WILD_WANDER` | 随风入野 | `res://resources/cards/druid_wild_wander.tres` |
| `warrior_010` | `GATHER_MOMENTUM_WHIRLWIND` | 蓄势/回旋斩 | `res://resources/cards/gather_momentum_whirlwind.tres` |
| `neutral_017` | `HIDDEN_BLADE_AGAIN` | 藏锋再起 | `res://resources/cards/hidden_blade_again.tres` |
| `warrior_012` | `MERCILESS_SLAUGHTER` | 无情屠杀 | `res://resources/cards/merciless_slaughter.tres` |
| `enemy_001` | `MONSTER_APPROACH_BITE` | 逼近啃咬 | `res://resources/cards/monster_cards/approach_bite.tres` |
| `enemy_002` | `MONSTER_BLOOD_MOUTH` | 觅血口器 | `res://resources/cards/monster_cards/blood_mouth.tres` |
| `enemy_003` | `MONSTER_DRAG_TEAR` | 拖曳撕扯 | `res://resources/cards/monster_cards/drag_tear.tres` |
| `enemy_004` | `MONSTER_EMPTY_EYE` | 空目择食 | `res://resources/cards/monster_cards/empty_eye.tres` |
| `enemy_005` | `MONSTER_ENLIGHTENED_TUMOR` | 启明之瘤 | `res://resources/cards/monster_cards/enlightened_tumor.tres` |
| `enemy_006` | `MONSTER_EXTRA_LIMBS` | 增生附肢 | `res://resources/cards/monster_cards/extra_limbs.tres` |
| `enemy_007` | `MONSTER_GUARD_HISS` | 护群嘶鸣 | `res://resources/cards/monster_cards/guard_hiss.tres` |
| `enemy_008` | `MONSTER_HUNKER_HIDE` | 蜷缩硬皮 | `res://resources/cards/monster_cards/hunker_hide.tres` |
| `enemy_009` | `MONSTER_IRRADIATED_GLAND` | 辐照腺体 | `res://resources/cards/monster_cards/irradiated_gland.tres` |
| `enemy_010` | `MONSTER_LASHING_TENTACLE` | 鞭笞触腕 | `res://resources/cards/monster_cards/lashing_tentacle.tres` |
| `enemy_011` | `MONSTER_NIGHT_MEMBRANE` | 披夜薄膜 | `res://resources/cards/monster_cards/night_membrane.tres` |
| `enemy_012` | `MONSTER_PACK_HUNT` | 群猎 | `res://resources/cards/monster_cards/pack_hunt.tres` |
| `enemy_013` | `MONSTER_SCORCH_SAC` | 灼喉囊 | `res://resources/cards/monster_cards/scorch_sac.tres` |
| `enemy_014` | `MONSTER_SEWAGE_SPIT` | 污水喷吐 | `res://resources/cards/monster_cards/sewage_spit.tres` |
| `enemy_015` | `MONSTER_STAMPEDING_FEET` | 奔踏畸足 | `res://resources/cards/monster_cards/stampeding_feet.tres` |
| `enemy_016` | `MONSTER_SUBMERGE` | 潜泥 | `res://resources/cards/monster_cards/submerge.tres` |
| `neutral_018` | `MONSTER_TEMPORARY_JINX` | 辐照咒害 | `res://resources/cards/monster_cards/temporary_jinx.tres` |
| `ranger_001` | `RANGER_CROSS_HUNT_STEP` | 交错猎步 | `res://resources/cards/ranger_cross_hunt_step.tres` |
| `ranger_002` | `RANGER_CROSSBOW_TETHER` | 弩索牵引 | `res://resources/cards/ranger_crossbow_tether.tres` |
| `ranger_003` | `RANGER_DESPERATE_STRING` | 绝处续弦 | `res://resources/cards/ranger_desperate_string.tres` |
| `ranger_004` | `RANGER_DUAL_PHASE_HUNT` | 双相猎影 | `res://resources/cards/ranger_dual_phase_hunt.tres` |
| `ranger_005` | `RANGER_EXOTIC_BOTTLE` | 异域爆瓶 | `res://resources/cards/ranger_exotic_bottle.tres` |
| `ranger_006` | `RANGER_EXOTIC_SAMPLING` | 异域诱饵 | `res://resources/cards/ranger_exotic_sampling.tres` |
| `ranger_007` | `RANGER_FARTHEST_ARROW` | 尽程一矢 | `res://resources/cards/ranger_farthest_arrow.tres` |
| `ranger_008` | `RANGER_FINAL_HUNT_DECLARATION` | 终猎宣告 | `res://resources/cards/ranger_final_hunt_declaration.tres` |
| `ranger_009` | `RANGER_FULL_FLAVOR` | 百味齐备 | `res://resources/cards/ranger_full_flavor.tres` |
| `ranger_010` | `RANGER_HUNT_MOMENT` | 猎杀时刻 | `res://resources/cards/ranger_hunt_moment.tres` |
| `ranger_011` | `RANGER_HUNTER_THREE_ACTS` | 猎手三幕 | `res://resources/cards/ranger_hunter_three_acts.tres` |
| `ranger_012` | `RANGER_HUNTING_GROUND_LOCKDOWN` | 猎场封锁 | `res://resources/cards/ranger_hunting_ground_lockdown.tres` |
| `ranger_013` | `RANGER_NO_PLACE_TO_HUNT` | 无处不猎 | `res://resources/cards/ranger_no_place_to_hunt.tres` |
| `ranger_014` | `RANGER_OVERDRAWN_INSPIRATION` | 透支灵感 | `res://resources/cards/ranger_overdrawn_inspiration.tres` |
| `ranger_015` | `RANGER_PERILOUS_ASSAULT` | 险步突袭 | `res://resources/cards/ranger_perilous_assault.tres` |
| `ranger_024` | `RANGER_FOLLOWUP_SHOT` | 衔尾射击 | `res://resources/cards/ranger_followup_shot.tres` |
| `ranger_016` | `RANGER_RELENTLESS_BACKSLASH` | 回锋不止 | `res://resources/cards/ranger_relentless_backslash.tres` |
| `ranger_017` | `RANGER_SEAMLESS_PURSUIT` | 无缝追击 | `res://resources/cards/ranger_seamless_pursuit.tres` |
| `ranger_018` | `RANGER_SHADOW_PASSAGE` | 猎影穿行 | `res://resources/cards/ranger_shadow_passage.tres` |
| `ranger_019` | `RANGER_STEAL_PLAN` | 窃取预案 | `res://resources/cards/ranger_steal_plan.tres` |
| `ranger_020` | `RANGER_STEALTH_PREPARATION` | 潜踪整备 | `res://resources/cards/ranger_stealth_preparation.tres` |
| `ranger_021` | `RANGER_SURFACE_PURSUIT` | 踏境追刃 | `res://resources/cards/ranger_surface_pursuit.tres` |
| `ranger_022` | `RANGER_TRI_PHASE_DISSECTION` | 三相解剖 | `res://resources/cards/ranger_tri_phase_dissection.tres` |
| `ranger_023` | `RANGER_WAITING_PREY` | 守候猎物 | `res://resources/cards/ranger_waiting_prey.tres` |
| `warrior_013` | `REHEARSAL` | 预演 | `res://resources/cards/rehearsal.tres` |
| `warrior_014` | `RELENTLESS` | 百折不饶 | `res://resources/cards/relentless.tres` |
| `warrior_015` | `SENTINEL_STRIKE` | 哨卫打击 | `res://resources/cards/sentinel_strike.tres` |
| `warrior_016` | `STAND_FIRM` | 坚守 | `res://resources/cards/stand_firm.tres` |
| `warrior_017` | `STAND_IMMOVABLE` | 铁壁不移 | `res://resources/cards/stand_immovable.tres` |
| `warrior_018` | `WARRIOR_ADVANCE_RETREAT` | 进退有势 | `res://resources/cards/warrior_advance_retreat.tres` |
| `warrior_019` | `WARRIOR_DEFENSIVE_PURSUIT` | 护势追击 | `res://resources/cards/warrior_defensive_pursuit.tres` |
| `warrior_020` | `WARRIOR_FIELD_REFIT` | 临阵换装 | `res://resources/cards/warrior_field_refit.tres` |
| `warrior_021` | `WARRIOR_TURNING_SLASH` | 转锋斩 | `res://resources/cards/warrior_turning_slash.tres` |
| `warrior_022` | `WARRIOR_UNFINISHED_GUARD` | 守势未尽 | `res://resources/cards/warrior_unfinished_guard.tres` |
| `warrior_023` | `WOUND_FORGED_BULWARK` | 伤铸壁垒 | `res://resources/cards/wound_forged_bulwark.tres` |
| `enemy_018` | `ENEMY_CH1_SLAM` | 猛击 | `dynamic:chapter_one:slam` |
| `enemy_019` | `ENEMY_CH1_CHARGE` | 冲锋 | `dynamic:chapter_one:charge` |
| `enemy_020` | `ENEMY_CH1_DEFENSIVE_STANCE` | 防御架势 | `dynamic:chapter_one:defensive_stance` |
| `enemy_021` | `ENEMY_CH1_PERILOUS_ASSAULT` | 险步突袭 | `dynamic:chapter_one:perilous_assault` |
| `enemy_022` | `ENEMY_CH1_CROSSBOW_TETHER` | 弩索牵引 | `dynamic:chapter_one:crossbow_tether` |
| `enemy_023` | `ENEMY_CH1_VERDANT_STRIKE` | 苍翠打击 | `dynamic:chapter_one:verdant_strike` |
| `enemy_024` | `ENEMY_CH1_MOONLIGHT` | 月光 | `dynamic:chapter_one:moonlight` |
| `enemy_025` | `ENEMY_CH1_ROOTED_INSIGHT` | 根系洞察 | `dynamic:chapter_one:rooted_insight` |
| `enemy_026` | `ENEMY_CH1_CANOPY_SHAPE` | 蓄翠化形 | `dynamic:chapter_one:canopy_shape` |
| `enemy_027` | `ENEMY_CH1_WILD_SHAPE` | 野性变形 | `dynamic:chapter_one:wild_shape` |
| `enemy_028` | `ENEMY_CH2_AIMED_SHOT` | 裂片·瞄准射击 | `dynamic:chapter_two:AIMED_SHOT` |
| `enemy_029` | `ENEMY_CH2_ARCANE_WARD` | 裂片·秘法护盾 | `dynamic:chapter_two:ARCANE_WARD` |
| `enemy_030` | `ENEMY_CH2_ARC_BOLT` | 裂片·秘法弹 | `dynamic:chapter_two:ARC_BOLT` |
| `enemy_031` | `ENEMY_CH2_BLOOD_HEX` | 裂片·血咒 | `dynamic:chapter_two:BLOOD_HEX` |
| `enemy_032` | `ENEMY_CH2_COORDINATED_THRUST` | 协同突刺 | `dynamic:chapter_two:COORDINATED_THRUST` |
| `enemy_033` | `ENEMY_CH2_DARK_BARGAIN` | 裂片·黑暗交易 | `dynamic:chapter_two:DARK_BARGAIN` |
| `enemy_034` | `ENEMY_CH2_EVASIVE_STEP` | 裂片·闪避步 | `dynamic:chapter_two:EVASIVE_STEP` |
| `enemy_035` | `ENEMY_CH2_FORCED_MARCH` | 强行军 | `dynamic:chapter_two:FORCED_MARCH` |
| `enemy_036` | `ENEMY_CH2_FORMATION_ADVANCE` | 列阵推进 | `dynamic:chapter_two:FORMATION_ADVANCE` |
| `enemy_037` | `ENEMY_CH2_FORTRESS_VOLLEY` | 要塞齐射 | `dynamic:chapter_two:FORTRESS_VOLLEY` |
| `enemy_038` | `ENEMY_CH2_PUNITIVE_ORDER` | 刑罚令 | `dynamic:chapter_two:PUNITIVE_ORDER` |
| `enemy_039` | `ENEMY_CH2_RALLY_LINE` | 整队号令 | `dynamic:chapter_two:RALLY_LINE` |
| `enemy_040` | `ENEMY_CH2_SHIELD_WALL` | 盾墙 | `dynamic:chapter_two:SHIELD_WALL` |
| `enemy_041` | `ENEMY_CH2_WATCHFUL_STANCE` | 公开戒备 | `dynamic:chapter_two:WATCHFUL_STANCE` |
| `neutral_016` | `CORROSION_HARM` | 咒害·蛊蚀 | `dynamic:corrosion` |
| `enemy_042` | `ENEMY_CH2_GOSPEL` | 福音 | `dynamic:chapter_two:GOSPEL` |

## 2026-10-31 第一章敌人新增牌

| ID | 常量 | 当前名称 | 定义来源 |
| --- | --- | --- | --- |
| `enemy_043` | `ENEMY_STRIKE_MELEE` | 打击 | `res://resources/cards/monster_cards/strike_melee.tres` |
| `enemy_044` | `ENEMY_STRIKE_RANGED` | 打击 | `res://resources/cards/monster_cards/strike_ranged.tres` |
| `enemy_045` | `ENEMY_PARRY` | 招架 | `res://resources/cards/monster_cards/parry.tres` |
| `enemy_046` | `ENEMY_PURSUING_SLASH` | 追斩 | `res://resources/cards/monster_cards/pursuing_slash.tres` |
| `enemy_047` | `ENEMY_RETREAT_SHOT` | 退射 | `res://resources/cards/monster_cards/retreat_shot.tres` |
| `enemy_048` | `ENEMY_COVERING_SHOT` | 掩射 | `res://resources/cards/monster_cards/covering_shot.tres` |
| `enemy_049` | `ENEMY_HUNGRY_BITE` | 饥噬 | `res://resources/cards/monster_cards/hungry_bite.tres` |
| `enemy_050` | `ENEMY_HOOK_THRUST` | 钩叉 | `res://resources/cards/monster_cards/hook_thrust.tres` |
| `enemy_051` | `ENEMY_STILL_WATER_HIDE` | 静水潜伏 | `res://resources/cards/monster_cards/still_water_hide.tres` |
| `enemy_052` | `ENEMY_OMEN_MELEE` | 险恶预兆 | `res://resources/cards/monster_cards/omen_melee.tres` |
| `enemy_053` | `ENEMY_OMEN_RANGED` | 险恶预兆 | `res://resources/cards/monster_cards/omen_ranged.tres` |
| `enemy_054` | `ENEMY_HUNTER_PULL` | 钩索牵引 | `res://resources/cards/monster_cards/hunter_pull.tres` |
| `enemy_055` | `ENEMY_HUNTER_CUT` | 近战切割 | `res://resources/cards/monster_cards/hunter_cut.tres` |
| `enemy_056` | `ENEMY_ANCHOR_GUARD` | 锚定 | `res://resources/cards/monster_cards/anchor_guard.tres` |
| `enemy_057` | `ENEMY_ANCHOR_SLAM` | 沉锚轰落 | `res://resources/cards/monster_cards/anchor_slam.tres` |
| `enemy_058` | `ENEMY_KRAKEN_AREA` | 腕潮拍落 | `res://resources/cards/monster_cards/kraken_area.tres` |
| `enemy_059` | `ENEMY_KRAKEN_STRANGLE` | 绞杀 | `res://resources/cards/monster_cards/kraken_strangle.tres` |
