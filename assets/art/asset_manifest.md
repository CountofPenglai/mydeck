# Art Asset Manifest

## 高台、召唤物和货架 · 2026-12-30

[圣垒高台](../../../mydeck-artifacts/screenshots/2026-12-30-platform-summons/bastion-near.png) · [礁岸高台](../../../mydeck-artifacts/screenshots/2026-12-30-platform-summons/reef-final-near.png) · [主菜单](../../../mydeck-artifacts/screenshots/2026-12-30-platform-summons/goods-title.png) · [商店](../../../mydeck-artifacts/screenshots/2026-12-30-platform-summons/goods-market.png) · [黑市](../../../mydeck-artifacts/screenshots/2026-12-30-platform-summons/goods-deal.png)

[高台侧壁](environment_3d/hex_kit_v1/README.md)按章节选用风化岩层或错缝砌石，只在露出的边上拼接。台面与角色、地表、移动轮廓共用[高度投影](../../scripts/battle/ui/battle_relief.gd)。

[召唤物](battle_units/summons/)有 8 幅 320 × 320 透明图。黏菌守卫、友方活根、敌方活根与血肉衍生物复用人物的绘制与受击表现。沉湖巨锚、圣垒战旗和两种腕足按[物件脚点](../../scripts/battle/ui/battle_summon_art.gd)排列。原图与提示词见[绘制记录](../../../art_source_archive/2026-12-30/platform-summons/绘制记录.md)。

货架商品图缩至原尺寸的 94%，品名缩小 1 至 2 号。价签、点击范围和删牌页保持原尺寸。

## 行商与黑市 · 受咒交易和战场烟雾 · 2026-12-30

[标题页](../../../mydeck-artifacts/screenshots/2026-12-30-merchant/fonts-title.png) · [大地图](../../../mydeck-artifacts/screenshots/2026-12-30-merchant/fonts-map.png) · [图鉴](../../../mydeck-artifacts/screenshots/2026-12-30-merchant/fonts-catalog.png) · [战斗](../../../mydeck-artifacts/screenshots/2026-12-30-floating-haze/live-floating.png) · [补货后的整页商店](../../../mydeck-artifacts/screenshots/2026-12-30-merchant/shop-restocked-900.png) · [七件商品的黑市](../../../mydeck-artifacts/screenshots/2026-12-30-merchant/restock-active-900.png)

[共用字体](../../scripts/menu/menu_theme.gd)按用途选择系统字体。标题和品名使用加粗黑体、字距加 1 像素，正文和按钮使用同一字体家族的常规和中等字重，数字优先 Avenir Next，再尝试 Bahnschrift 和 Noto Sans。控件按当前字形量宽，适配不同系统的字宽。商店悬停显示附近的说明，右键固定阅读。金色价签用于原价交易，红眼价签和叠牌打开受咒选择。

[普通商店](../../../mydeck-artifacts/screenshots/2026-12-30-merchant/final-regular-1280.png) · [黑市](../../../mydeck-artifacts/screenshots/2026-12-30-merchant/final-curio-1280.png) · [业与报](../../../mydeck-artifacts/screenshots/2026-12-30-merchant/final-terms-1280.png) · [黑市叠牌动图](../../../mydeck-artifacts/screenshots/2026-12-30-merchant/cursed-deal.gif) · [战场云雾动图](../../../mydeck-artifacts/screenshots/2026-12-30-floating-haze/floating-haze.gif) · [首领对照](../../../mydeck-artifacts/screenshots/2026-12-30-merchant/boss-near.png) · [原画与绘制记录](../../../art_source_archive/2026-12-30/merchant/绘制记录.md)

[摊主横幅](ui/folio/market_traders.webp)（992 × 496）和[台面](ui/folio/market_counters.webp)（1152 × 576）均上半幅用于普通商店，下半幅用于黑市。[奇物图集](ui/folio/market_curios.webp)（880 × 880）含 25 件透明底奇物，每件 176 × 176，由奇物资源按格引用。[药瓶图集](ui/folio/market_elixirs.webp)（768 × 384）按配方对应 8 瓶药水，每件 192 × 192。装备沿用原图。[红眼诅咒牌](ui/folio/market_curse.webp)（192 × 256）由游戏填入当次牌名。五份新图共 765,282 字节。

[墨烟](../../scripts/folio/curse_smoke.gdshader)用于黑市受咒商品和受诅咒强化的非首领敌人。多重强化仍只画一组，首领与首领换形均无烟。

[风、蒸汽与沙暴](../../scripts/battle/ui/battle_air.gdshader)复用[云雾纹理算法](../../scripts/folio/ink_cloud.gdshaderinc)。薄雾在角色腰际跨格流动，绘制在棋子上方、意图与血条下方。地面小标记保留实际生效范围。相邻云团共享 36% 的不透明度上限，观察时再减淡，关闭动画时保留静态轮廓。

## 新月河岸 · 远征队、天赋树与共享背包 · 2026-12-30

[实机总览](../../../mydeck-artifacts/screenshots/2026-12-30-wayfarers-ui/overview.png) · [底栏前后对比](../../../mydeck-artifacts/screenshots/2026-12-30-wayfarers-ui/strip-comparison.png) · [天赋与重铸](../../../mydeck-artifacts/screenshots/2026-12-30-wayfarers-ui/extended-forge-1280.png) · [轮回仪式](../../../mydeck-artifacts/screenshots/2026-12-30-wayfarers-ui/extended-ritual-900.png) · [满背包](../../../mydeck-artifacts/screenshots/2026-12-30-wayfarers-ui/final-bag-1280.png) · [空栏与装入](../../../mydeck-artifacts/screenshots/2026-12-30-wayfarers-ui/extended-slots-1280.png) · [空背包](../../../mydeck-artifacts/screenshots/2026-12-30-wayfarers-ui/extended-empty-1280.png) · [原画与绘制记录](../../../art_source_archive/2026-12-30/wayfarers-ui/绘制记录.md)

三名角色共用[四枚徽章](ui/folio/travel_seals.webp)（384 × 384），天赋树旁的待选数量、血量和分支连线由游戏绘制。天赋页使用[三色树](ui/folio/talent_oak.webp)（768 × 320）和[四十枚天赋图标](ui/folio/talent_marks.svg)（8 列 × 5 行）。[装备栏图集](ui/folio/travel_slots.webp)（384 × 256）含空剑位、空瓶位、药水与包裹，[打开的行囊](ui/folio/empty_knapsack.webp)（672 × 448）用于空列表。顶栏共用[罗盘与归途](ui/folio/travel_commands.svg)。六份资源共 219,132 字节，均开启多级缩小纹理。

## 战士与游侠的十二张奖励牌 · 2026-12-30

[十二张定稿](../../../mydeck-artifacts/screenshots/2026-12-30-warrior-ranger/gallery.png) · [两职业图鉴总览](../../../mydeck-artifacts/screenshots/2026-12-30-warrior-ranger/catalog.png) · [常态、零行动力与重叠](../../../mydeck-artifacts/screenshots/2026-12-30-warrior-ranger/hands-1280.png) · [1920 手牌](../../../mydeck-artifacts/screenshots/2026-12-30-warrior-ranger/hands-1920.png) · [换图前后](../../../mydeck-artifacts/screenshots/2026-12-30-warrior-ranger/compare.png) · [《惊弦》弓弦对照](../../../mydeck-artifacts/screenshots/2026-12-30-warrior-ranger/recoil.png) · [遮名灰度对照](../../../mydeck-artifacts/screenshots/2026-12-30-warrior-ranger/readability.png) · [战斗详情](../../../mydeck-artifacts/screenshots/2026-12-30-warrior-ranger/details.png) · [战士卡组](../../../mydeck-artifacts/screenshots/2026-12-30-warrior-ranger/deck-alan-1280.png) · [游侠卡组](../../../mydeck-artifacts/screenshots/2026-12-30-warrior-ranger/deck-lina-1280.png) · [战士选牌](../../../mydeck-artifacts/screenshots/2026-12-30-warrior-ranger/pick-warrior_heavy_slash-1280.png) · [游侠选牌](../../../mydeck-artifacts/screenshots/2026-12-30-warrior-ranger/pick-ranger_recoil_shot-1280.png) · [原画与绘制记录](../../../art_source_archive/2026-12-30/warrior-ranger/绘制记录.md)

战士 7 张、游侠 5 张各用独立的 512 × 512 WebP，均开启多级缩小纹理。新图共 904,398 字节。五张旧草图和旧版《尽程一矢》PNG 及配套导入设置已移至[项目外归档](../../../art_source_archive/2026-12-30/warrior-ranger/retired/)，旧图共 2,653,487 字节。下节两张第一章敌牌旧图恢复后，游戏内插画合计净减 1,733,801 字节，未计导入设置与引擎缓存。

| 牌名 | 游戏插画 | 取景 |
|---|---|---|
| [耸肩](../../resources/cards/warrior_shrug.tres) | [warrior_shrug.webp](cards/tactical/warrior_shrug.webp) | 擦肩一笑 |
| [当关](../../resources/cards/warrior_hold_line.tres) | [warrior_hold_line.webp](cards/tactical/warrior_hold_line.webp) | 一夫当关 |
| [招架](../../resources/cards/warrior_parry.tres) | [warrior_parry.webp](cards/tactical/warrior_parry.webp) | 雨中错刃 |
| [英雄突击](../../resources/cards/warrior_heroic_assault.tres) | [warrior_heroic_assault.webp](cards/tactical/warrior_heroic_assault.webp) | 破阵水路 |
| [重斩](../../resources/cards/warrior_heavy_slash.tres) | [warrior_heavy_slash.webp](cards/tactical/warrior_heavy_slash.webp) | 斩开木盾 |
| [浴血连斩](../../resources/cards/warrior_blood_flurry.tres) | [warrior_blood_flurry.webp](cards/tactical/warrior_blood_flurry.webp) | 两道血弧 |
| [裂地斩](../../resources/cards/warrior_earthsplitter.tres) | [warrior_earthsplitter.webp](cards/tactical/warrior_earthsplitter.webp) | 地廊贯裂 |
| [预判](../../resources/cards/ranger_prediction.tres) | [ranger_prediction.webp](cards/tactical/ranger_prediction.webp) | 镜中举斧 |
| [唤风](../../resources/cards/ranger_call_wind.tres) | [ranger_call_wind.webp](cards/tactical/ranger_call_wind.webp) | 铜燕迎风 |
| [惊弦](../../resources/cards/ranger_recoil_shot.tres) | [ranger_recoil_shot.webp](cards/tactical/ranger_recoil_shot.webp) | 弦响离岸 |
| [连珠箭](../../resources/cards/ranger_arrow_volley.tres) | [ranger_arrow_volley.webp](cards/tactical/ranger_arrow_volley.webp) | 三箭掠月 |
| [分裂射击](../../resources/cards/ranger_split_shot.tres) | [ranger_split_shot.webp](cards/tactical/ranger_split_shot.webp) | 一箭分飞 |

[冲锋](cards/tactical/battle_charge.png)、[猛击](cards/tactical/battle_slam.png)和[衔尾射击](cards/tactical/ranger_followup_shot.webp)保留各自的原图。检查退役图片时也要核对[第一章动态敌牌](../../scripts/cards/dynamic_card_factory.gd)中的相对路径。

## 德鲁伊的双面牌 · 2026-12-30

[26 幅成图](../../../mydeck-artifacts/screenshots/2026-12-30-druid-murals/gallery.png) · [1280 正逆位手牌](../../../mydeck-artifacts/screenshots/2026-12-30-druid-murals/hands-1280.png) · [1920 正逆位手牌](../../../mydeck-artifacts/screenshots/2026-12-30-druid-murals/hands-1920.png) · [零行动力与重叠](../../../mydeck-artifacts/screenshots/2026-12-30-druid-murals/overlap-1280.png) · [取景前后](../../../mydeck-artifacts/screenshots/2026-12-30-druid-murals/reframe.png) · [遮名灰度对照](../../../mydeck-artifacts/screenshots/2026-12-30-druid-murals/readability.png) · [战斗详情](../../../mydeck-artifacts/screenshots/2026-12-30-druid-murals/details.png) · [冒险卡组](../../../mydeck-artifacts/screenshots/2026-12-30-druid-murals/deck-1280.png) · [奖励选牌](../../../mydeck-artifacts/screenshots/2026-12-30-druid-murals/pick-druid_rampart-1280.png) · [绘制记录](../../../art_source_archive/2026-12-30/druid-murals/绘制记录.md)

本批 26 张奖励牌各用一份 512 × 512 WebP，正逆位共用，全部开启多级缩小纹理。新插画共 2,304,440 字节。[旧图归档](../../../art_source_archive/2026-12-30/druid-murals/retired/)中有两张仍由第一章敌人使用，已恢复[蓄翠化形](cards/sketches/druid_canopy_cycle.webp)和[野性变形](cards/sketches/druid_wild_shape.webp)及导入设置。其余 15 张旧图共 130,148 字节。

| 牌名 | 游戏插画 | 取景 |
|---|---|---|
| [树灵结契／树灵法力](../../resources/cards/druid_binding_enchantment.tres) | [druid_binding_enchantment.webp](cards/tactical/druid_binding_enchantment.webp) | 额间翅果 |
| [根脉结契／群根怒袭](../../resources/cards/druid_bloodwood_covenant.tres) | [druid_bloodwood_covenant.webp](cards/tactical/druid_bloodwood_covenant.webp) | 赤根破土 |
| [植根／循根击](../../resources/cards/druid_root_guard.tres) | [druid_root_guard.webp](cards/tactical/druid_root_guard.webp) | 靴下生根 |
| [群根盟誓／荒野化身](../../resources/cards/druid_root_oath.tres) | [druid_root_oath.webp](cards/tactical/druid_root_oath.webp) | 根生鹿角 |
| [万灵低语／盘根守望](../../resources/cards/druid_spirit_whisper.tres) | [druid_spirit_whisper.webp](cards/tactical/druid_spirit_whisper.webp) | 鸮的耳语 |
| [森灵珍藏／冬眠甲壳](../../resources/cards/druid_canopy_cycle.tres) | [druid_canopy_cycle.webp](cards/tactical/druid_canopy_cycle.webp) | 两枚橡实 |
| [汲灵／汲生爪击](../../resources/cards/druid_channeling_claws.tres) | [druid_channeling_claws.webp](cards/tactical/druid_channeling_claws.webp) | 爪下红光 |
| [灵击／灌魔爪](../../resources/cards/druid_mana_claw.tres) | [druid_mana_claw.webp](cards/tactical/druid_mana_claw.webp) | 杖端化爪 |
| [法脉寄生／血潮连击](../../resources/cards/druid_overgrowth_graft.tres) | [druid_overgrowth_graft.webp](cards/tactical/druid_overgrowth_graft.webp) | 寄生红花 |
| [逐野／掠袭](../../resources/cards/druid_wild_pounce.tres) | [druid_wild_pounce.webp](cards/tactical/druid_wild_pounce.webp) | 蹚水追猎 |
| [野性变形／返生本能](../../resources/cards/druid_wild_shape.tres) | [druid_wild_shape.webp](cards/tactical/druid_wild_shape.webp) | 水下兽影 |
| [引灵／唤灵](../../resources/cards/druid_element_invocation.tres) | [druid_element_invocation.webp](cards/tactical/druid_element_invocation.webp) | 杖下四灵 |
| [强制汲取／根系汲取](../../resources/cards/druid_forced_drain.tres) | [druid_forced_drain.webp](cards/tactical/druid_forced_drain.webp) | 盔中红脉 |
| [灵契／协猎](../../resources/cards/druid_spirit_pact.tres) | [druid_spirit_pact.webp](cards/tactical/druid_spirit_pact.webp) | 并肩伏猎 |
| [蓄灵／唤流](../../resources/cards/druid_spirit_reserve.tres) | [druid_spirit_reserve.webp](cards/tactical/druid_spirit_reserve.webp) | 露珠藏树 |
| [灵泉归流／怒潮奔涌](../../resources/cards/druid_wellspring_return.tres) | [druid_wellspring_return.webp](cards/tactical/druid_wellspring_return.webp) | 鱼形涌泉 |
| [随风入野／万物为途](../../resources/cards/druid_wild_wander.tres) | [druid_wild_wander.webp](cards/tactical/druid_wild_wander.webp) | 越隘成风 |
| [石衣／岩爪](../../resources/cards/druid_stone_coat.tres) | [druid_stone_coat.webp](cards/tactical/druid_stone_coat.webp) | 岩甲前爪 |
| [荆衣／棘背](../../resources/cards/druid_thorns.tres) | [druid_thorns.webp](cards/tactical/druid_thorns.webp) | 棘刺折箭 |
| [林间庇护／巨兽守护](../../resources/cards/druid_rescue.tres) | [druid_rescue.webp](cards/tactical/druid_rescue.webp) | 林中护卫 |
| [根须庇护／共生甲胄](../../resources/cards/druid_root_shelter.tres) | [druid_root_shelter.webp](cards/tactical/druid_root_shelter.webp) | 根下躲雨 |
| [奔流／落石](../../resources/cards/druid_rockfall.tres) | [druid_rockfall.webp](cards/tactical/druid_rockfall.webp) | 峡谷激浪 |
| [暮歌／晨歌](../../resources/cards/druid_twilight_song.tres) | [druid_twilight_song.webp](cards/tactical/druid_twilight_song.webp) | 日月对歌 |
| [岩垒／撼山](../../resources/cards/druid_rampart.tres) | [druid_rampart.webp](cards/tactical/druid_rampart.webp) | 城下岩墙 |
| [丰饶之雨／灾厄之雨](../../resources/cards/druid_rain.tres) | [druid_rain.webp](cards/tactical/druid_rain.webp) | 一云两雨 |
| [生命之树／灰烬之树](../../resources/cards/druid_twin_trees.tres) | [druid_twin_trees.webp](cards/tactical/druid_twin_trees.webp) | 焦黑倒影 |

## 游侠的准备与灵感 · 2026-12-29

[四张定稿](../../../mydeck-artifacts/screenshots/2026-12-29-ranger-inspiration/four.png) · [战斗手牌](../../../mydeck-artifacts/screenshots/2026-12-29-ranger-inspiration/hand.png) · [潜行与免费连击](../../../mydeck-artifacts/screenshots/2026-12-29-ranger-inspiration/states.png) · [奖励选牌](../../../mydeck-artifacts/screenshots/2026-12-29-ranger-inspiration/pick-pair.png) · [原画与绘制记录](../../../art_source_archive/2026-12-29/ranger-inspiration/绘制记录.md)

四张奖励牌各用一份 512 × 512 WebP，均启用多级缩小纹理。新插图共 285,324 字节。三张不再使用的旧草图共 30,188 字节，已连同导入设置移至[项目外归档](../../../art_source_archive/2026-12-29/ranger-inspiration/retired/)。项目内插图净增 255,136 字节，未计导入设置与引擎缓存。

| 牌名 | 游戏插画 | 取景 |
|---|---|---|
| [终猎宣告](../../resources/cards/ranger_final_hunt_declaration.tres) | [ranger_final_hunt_declaration.webp](cards/tactical/ranger_final_hunt_declaration.webp) | 刃中灰垒 |
| [无处不猎](../../resources/cards/ranger_no_place_to_hunt.tres) | [ranger_no_place_to_hunt.webp](cards/tactical/ranger_no_place_to_hunt.webp) | 梁上猎手 |
| [透支灵感](../../resources/cards/ranger_overdrawn_inspiration.tres) | [ranger_overdrawn_inspiration.webp](cards/tactical/ranger_overdrawn_inspiration.webp) | 烛火四页 |
| [潜踪整备](../../resources/cards/ranger_stealth_preparation.tres) | [ranger_stealth_preparation.webp](cards/tactical/ranger_stealth_preparation.webp) | 灯下藏矢 |

《预判》和《唤风》已换用独立插画，[原《潜踪整备》草图](../../../art_source_archive/2026-12-30/warrior-ranger/retired/ranger_stealth_preparation.webp)已归档。

## 游侠的物件与猎场 · 2026-12-29

[五张定稿](../../../mydeck-artifacts/screenshots/2026-12-29-ranger-traps/five.png) · [棋盘机关与卡图](../../../mydeck-artifacts/screenshots/2026-12-29-ranger-traps/devices.png) · [战斗手牌](../../../mydeck-artifacts/screenshots/2026-12-29-ranger-traps/hand.png) · [奖励选牌](../../../mydeck-artifacts/screenshots/2026-12-29-ranger-traps/pick-pair.png) · [原画与绘制记录](../../../art_source_archive/2026-12-29/ranger-traps/绘制记录.md)

五张奖励牌各用一份 512 × 512 WebP，均启用多级缩小纹理。插图共 420,770 字节，替换的五张旧草图共 38,896 字节，已连同导入设置移至[项目外归档](../../../art_source_archive/2026-12-29/ranger-traps/retired/)。项目内插图净增 381,874 字节，未计导入设置与引擎缓存。

| 牌名 | 游戏插画 | 取景 |
|---|---|---|
| [异域爆瓶](../../resources/cards/ranger_exotic_bottle.tres) | [ranger_exotic_bottle.webp](cards/tactical/ranger_exotic_bottle.webp) | 水火破瓶 |
| [异域诱饵](../../resources/cards/ranger_exotic_sampling.tres) | [ranger_exotic_sampling.webp](cards/tactical/ranger_exotic_sampling.webp) | 浅湾金饵 |
| [百味齐备](../../resources/cards/ranger_full_flavor.tres) | [ranger_full_flavor.webp](cards/tactical/ranger_full_flavor.webp) | 第四瓶 |
| [猎场封锁](../../resources/cards/ranger_hunting_ground_lockdown.tres) | [ranger_hunting_ground_lockdown.webp](cards/tactical/ranger_hunting_ground_lockdown.webp) | 城门震荡 |
| [守候猎物](../../resources/cards/ranger_waiting_prey.tres) | [ranger_waiting_prey.webp](cards/tactical/ranger_waiting_prey.webp) | 绊索未动 |

三种机关分别沿用[战场模型](../../../mydeck-artifacts/screenshots/2026-12-29-ranger-traps/traps-3d.png)的方盘晶石、青蓝圆盘和双桩绊索。五张牌仅替换插画，卡牌效果与奖励范围不变。

## 游侠的目标与时机 · 2026-12-29

[五张定稿](../../../mydeck-artifacts/screenshots/2026-12-29-ranger-timing/five.png) · [战斗手牌](../../../mydeck-artifacts/screenshots/2026-12-29-ranger-timing/hand.png) · [奖励选牌](../../../mydeck-artifacts/screenshots/2026-12-29-ranger-timing/pick-pair.png) · [原画与绘制记录](../../../art_source_archive/2026-12-29/ranger-timing/绘制记录.md)

四张奖励牌和一张连击临时牌各用一份 512 × 512 WebP，均启用多级缩小纹理。插图共 380,178 字节，替换的五张旧草图共 47,260 字节，已连同导入设置移至[项目外归档](../../../art_source_archive/2026-12-29/ranger-timing/retired/)。项目内插图净增 332,918 字节，未计导入设置与引擎缓存。

| 牌名 | 游戏插画 | 取景 |
|---|---|---|
| [弩索牵引](../../resources/cards/ranger_crossbow_tether.tres) | [ranger_crossbow_tether.webp](cards/tactical/ranger_crossbow_tether.webp) | 离弦索钩 |
| [绝处续弦](../../resources/cards/ranger_desperate_string.tres) | [ranger_desperate_string.webp](cards/tactical/ranger_desperate_string.webp) | 拱门下续弦 |
| [猎杀时刻](../../resources/cards/ranger_hunt_moment.tres) | [ranger_hunt_moment.webp](cards/tactical/ranger_hunt_moment.webp) | 红日伏击 |
| [三相解剖](../../resources/cards/ranger_tri_phase_dissection.tres) | [ranger_tri_phase_dissection.webp](cards/tactical/ranger_tri_phase_dissection.webp) | 三刀断索 |
| [翻滚](../../resources/cards/ranger_roll.tres) | [ranger_roll.webp](cards/tactical/ranger_roll.webp) | 枪下翻滚 |

[两张《弩索牵引》](../../../mydeck-artifacts/screenshots/2026-12-29-ranger-timing/tether.png)共用一张图。游侠牌 `ranger_002` 和[流寇弩手牌](../../scripts/cards/dynamic_card_factory.gd) `enemy_022` 仍各自结算。《猎杀时刻》由连击满 10 生成。《翻滚》改用独立插画。

## 游侠的位移与追击 · 2026-12-29

[五张定稿](../../../mydeck-artifacts/screenshots/2026-12-29-ranger-pursuit/five.png) · [战斗手牌](../../../mydeck-artifacts/screenshots/2026-12-29-ranger-pursuit/hand.png) · [奖励选牌](../../../mydeck-artifacts/screenshots/2026-12-29-ranger-pursuit/pick-pair.png) · [原画与绘制记录](../../../art_source_archive/2026-12-29/ranger-pursuit/绘制记录.md)

五张游侠奖励牌各用一份 512 × 512 WebP，均启用多级缩小纹理。插图共 368,492 字节。四张旧草图共 29,298 字节，已连同导入设置移至[项目外归档](../../../art_source_archive/2026-12-29/ranger-pursuit/retired/)。[翻滚](../../resources/cards/ranger_roll.tres)当时沿用的[交错猎步旧稿](../../../art_source_archive/2026-12-29/ranger-timing/retired/ranger_cross_hunt_step.webp)已在下一组归档。项目内插图净增 339,194 字节，未计导入设置与引擎缓存。

| 牌名 | 游戏插画 | 取景 |
|---|---|---|
| [交错猎步](../../resources/cards/ranger_cross_hunt_step.tres) | [ranger_cross_hunt_step.webp](cards/tactical/ranger_cross_hunt_step.webp) | 栈桥错身 |
| [双相猎影](../../resources/cards/ranger_dual_phase_hunt.tres) | [ranger_dual_phase_hunt.webp](cards/tactical/ranger_dual_phase_hunt.webp) | 镜中刀箭 |
| [回锋不止](../../resources/cards/ranger_relentless_backslash.tres) | [ranger_relentless_backslash.webp](cards/tactical/ranger_relentless_backslash.webp) | 回转刀光 |
| [无缝追击](../../resources/cards/ranger_seamless_pursuit.tres) | [ranger_seamless_pursuit.webp](cards/tactical/ranger_seamless_pursuit.webp) | 一箭破箭 |
| [踏境追刃](../../resources/cards/ranger_surface_pursuit.tres) | [ranger_surface_pursuit.webp](cards/tactical/ranger_surface_pursuit.webp) | 冰面追刃 |

## 战士的准备与共用牌 · 2026-12-29

[五张定稿](../../../mydeck-artifacts/screenshots/2026-12-29-warrior-preparation/five.png) · [双职业手牌](../../../mydeck-artifacts/screenshots/2026-12-29-warrior-preparation/shared.png) · [奖励选牌](../../../mydeck-artifacts/screenshots/2026-12-29-warrior-preparation/pick-pair.png) · [原画与绘制记录](../../../art_source_archive/2026-12-29/warrior-preparation/绘制记录.md)

四张战士牌和一张双职业共用牌各使用一份 512 × 512 WebP，均启用多级缩小纹理。五张插画共 333,830 字节，原有五张草图共 37,032 字节，已连同导入设置移入[项目外归档](../../../art_source_archive/2026-12-29/warrior-preparation/retired/)。项目内插图净增 296,798 字节，未计导入设置与引擎缓存。

| 牌名 | 游戏插画 | 取景 |
|---|---|---|
| [披坚执锐](../../resources/cards/armed_and_armored.tres) | [armed_and_armored.webp](cards/tactical/armed_and_armored.webp) | 晨光里的剑甲 |
| [临阵怒喝](../../resources/cards/battle_cry.tres) | [battle_cry.webp](cards/tactical/battle_cry.webp) | 怒喝惊鸦 |
| [预演](../../resources/cards/rehearsal.tres) | [rehearsal.webp](cards/tactical/rehearsal.webp) | 帐中木兵 |
| [临阵换装](../../resources/cards/warrior_field_refit.tres) | [warrior_field_refit.webp](cards/tactical/warrior_field_refit.webp) | 架间取剑 |
| [藏锋再起](../../resources/cards/hidden_blade_again.tres) | [hidden_blade_again.webp](cards/tactical/hidden_blade_again.webp) | 落叶藏锋 |

《藏锋再起》沿用 `neutral_017`，在[战士和游侠的稀有牌图鉴](../../../mydeck-artifacts/screenshots/2026-12-29-warrior-preparation/shared-catalog.png)各出现一次。两处都读取 `hidden_blade_again.webp`。

## 战士的冲击与乱战 · 2026-12-29

[五张定稿](../../../mydeck-artifacts/screenshots/2026-12-29-warrior-melee/five.png) · [战斗手牌](../../../mydeck-artifacts/screenshots/2026-12-29-warrior-melee/hand.png) · [奖励选牌](../../../mydeck-artifacts/screenshots/2026-12-29-warrior-melee/pick-pair.png) · [原画与绘制记录](../../../art_source_archive/2026-12-29/warrior-melee/绘制记录.md)

五张战士奖励牌使用独立的 512 × 512 WebP，均启用多级缩小纹理。插图共 361,848 字节，四张旧草图已移入[项目外归档](../../../art_source_archive/2026-12-29/warrior-melee/retired/)。项目内的插图文件净增 332,162 字节，未计导入设置和引擎缓存。

| 牌名 | 游戏插画 | 取景 |
|---|---|---|
| [野蛮斗殴](../../resources/cards/barbaric_brawl.tres) | [barbaric_brawl.webp](cards/tactical/barbaric_brawl.webp) | 码头斗殴 |
| [浴血奋战](../../resources/cards/bloodied_battle.tres) | [bloodied_battle.webp](cards/tactical/bloodied_battle.webp) | 半轮落日 |
| [凿阵一击](../../resources/cards/breaching_strike.tres) | [breaching_strike.webp](cards/tactical/breaching_strike.webp) | 盾墙破口 |
| [无情屠杀](../../resources/cards/merciless_slaughter.tres) | [merciless_slaughter.webp](cards/tactical/merciless_slaughter.webp) | 月下回流 |
| [转锋斩](../../resources/cards/warrior_turning_slash.tres) | [warrior_turning_slash.webp](cards/tactical/warrior_turning_slash.webp) | 麦浪换刃 |

《浴血连斩》已换用独立插画，[原《浴血奋战》草图](../../../art_source_archive/2026-12-30/warrior-ranger/retired/bloodied_battle.webp)已归档。

## 战士的攻守变化 · 2026-12-29

[五张定稿](../../../mydeck-artifacts/screenshots/2026-12-29-warrior-exchange/five.png) · [战斗手牌](../../../mydeck-artifacts/screenshots/2026-12-29-warrior-exchange/hand.png) · [奖励选牌](../../../mydeck-artifacts/screenshots/2026-12-29-warrior-exchange/pick-pair.png) · [原画与绘制记录](../../../art_source_archive/2026-12-29/warrior-exchange/绘制记录.md)

本批五张战士奖励牌采用 512 × 512 WebP，开启多级缩小纹理。五张新插图合计 421,328 字节。原三张草图与旧版《蓄势/回旋斩》移入[美术归档](../../../art_source_archive/2026-12-29/warrior-exchange/retired/)后，项目中的插图文件减少 2,513,604 字节，未计导入设置与引擎缓存。

| 牌名 | 游戏插画 | 取景 |
|---|---|---|
| [攻守轮舞](../../resources/cards/attack_defense_dance.tres) | [attack_defense_dance.webp](cards/tactical/attack_defense_dance.webp) | 错身换刃 |
| [进退有势](../../resources/cards/warrior_advance_retreat.tres) | [warrior_advance_retreat.webp](cards/tactical/warrior_advance_retreat.webp) | 踏浪回防 |
| [护势追击](../../resources/cards/warrior_defensive_pursuit.tres) | [warrior_defensive_pursuit.webp](cards/tactical/warrior_defensive_pursuit.webp) | 卸甲出拳 |
| [穿心投掷](../../resources/cards/sentinel_strike.tres) | [sentinel_strike.webp](cards/tactical/sentinel_strike.webp) | 越墙飞斧 |
| [蓄势/回旋斩](../../resources/cards/gather_momentum_whirlwind.tres) | [gather_momentum_whirlwind.webp](cards/tactical/gather_momentum_whirlwind.webp) | 雨中旋斩 |

《穿心投掷》沿用原《哨卫打击》的资源名 `sentinel_strike` 与编号 `warrior_015`。《招架》已换用独立插画，[原《护势追击》草图](../../../art_source_archive/2026-12-30/warrior-ranger/retired/warrior_defensive_pursuit.webp)已归档。

## 战士的防守与坚韧 · 2026-12-29

[五幅成图](../../../mydeck-artifacts/screenshots/2026-12-29-warrior-guard/five.png) · [战斗手牌](../../../mydeck-artifacts/screenshots/2026-12-29-warrior-guard/hand.png) · [奖励选择](../../../mydeck-artifacts/screenshots/2026-12-29-warrior-guard/pick-pair.png) · [原画与绘制记录](../../../art_source_archive/2026-12-29/warrior-guard/绘制记录.md)

五张战士奖励牌改用独立壁画插图，均为 512 × 512 WebP，开启多级缩小纹理，共 337,512 字节，未计引擎导入缓存。卡图以阿兰服役过的要塞为取景参考，保留要塞名称与位置的留白。

| 牌名 | 游戏插画 | 取景 |
|---|---|---|
| [坚守](../../resources/cards/stand_firm.tres) | [stand_firm.webp](cards/tactical/stand_firm.webp) | 箭雨下的背影 |
| [铁壁不移](../../resources/cards/stand_immovable.tres) | [stand_immovable.webp](cards/tactical/stand_immovable.webp) | 紧闭的铁闸 |
| [守势未尽](../../resources/cards/warrior_unfinished_guard.tres) | [warrior_unfinished_guard.webp](cards/tactical/warrior_unfinished_guard.webp) | 重新举起的残旗 |
| [伤铸壁垒](../../resources/cards/wound_forged_bulwark.tres) | [wound_forged_bulwark.webp](cards/tactical/wound_forged_bulwark.webp) | 胸甲上的金痕 |
| [百折不饶](../../resources/cards/relentless.tres) | [relentless.webp](cards/tactical/relentless.webp) | 重合的断剑 |

《耸肩》和《当关》已换用独立插画。[原《坚守》草图](../../../art_source_archive/2026-12-30/warrior-ranger/retired/stand_firm.webp)和[原《守势未尽》草图](../../../art_source_archive/2026-12-30/warrior-ranger/retired/warrior_unfinished_guard.webp)随补绘归档。其余三张旧草图见[早前归档](../../../art_source_archive/2026-12-29/warrior-guard/retired-sketches/)。

## 三职业起始牌补绘 · 2026-12-29

[十二张插画](../../../mydeck-artifacts/screenshots/2026-12-29-starter-murals/collection.png) · [实机手牌](../../../mydeck-artifacts/screenshots/2026-12-29-starter-murals/hands.png) · [德鲁伊正逆位](../../../mydeck-artifacts/screenshots/2026-12-29-starter-murals/faces.png) · [原画与绘制记录](../../../art_source_archive/2026-12-29/starter-murals/绘制记录.md)

本批补齐五种起始牌。三人各有四种基础牌，共十二张独立插画。德鲁伊同一张牌的正逆位共用一幅画。五张 WebP 均为 512 × 512，启用多级缩小纹理，合计 313,672 字节，未计引擎导入缓存。

| 牌名 | 游戏插画 | 画面重点 |
|---|---|---|
| [格挡](../../resources/cards/warrior_block.tres) | [warrior_block.webp](cards/tactical/warrior_block.webp) | 只画斧刃咬住铜边的瞬间，和《防御架势》盾上露眼的构图区分。 |
| [尽程一矢](../../resources/cards/ranger_farthest_arrow.tres) | [ranger_farthest_arrow.webp](cards/tactical/ranger_farthest_arrow.webp) | 第三稿放大前景箭镞，远处屋脊只留弓手的剪影。 |
| [轻身](../../resources/cards/ranger_light_step.tres) | [ranger_light_step.webp](cards/tactical/ranger_light_step.webp) | 用明亮的天空衬出靴底和缆索的接点，与暗处的《猎影穿行》区分。 |
| [月光／暗月](../../resources/cards/druid_moonlit_mend.tres) | [druid_moonlit_mend_card.webp](cards/tactical/druid_moonlit_mend_card.webp) | 弯月与暗面合成一轮，双手围出法术范围。米拉的立绘保持独立。 |
| [树皮术／厚皮](../../resources/cards/druid_bark.tres) | [druid_bark.webp](cards/tactical/druid_bark.webp) | 前臂的树皮层层咬合，金色树液和新芽提示恢复。 |

《连珠箭》和《分裂射击》已有独立插画，[原版箭图](../../../art_source_archive/2026-12-30/warrior-ranger/retired/ranger_farthest_arrow.png)已归档。[旧月光卡图](cards/tactical/druid_moonlit_mend_card.png)仍供第一章敌人使用。[米拉立绘](portraits/druid_mira_moonlight.png)不变。

## 三位主角第二版 · 2026-12-28

[站姿与动作](../../../mydeck-artifacts/screenshots/2026-12-28-heroes/compare.png) · [实机选段](../../../mydeck-artifacts/screenshots/2026-12-28-heroes/party.mp4) · [原画与导出记录](../../../art_source_archive/2026-12-28/heroes/绘制记录.md) · [战斗接入](../../docs/art/twilight-unit-motion.md)

- 角色数据分别绑定[阿兰](battle_units/party/warrior_alan_battle.png)、[莉娜](battle_units/party/ranger_lina_battle.png)、[米拉](battle_units/party/druid_mira_battle.png)的 512 × 512 透明站姿，原肖像绑定不变。
- [主角图集](battle_units/party/party_poses.webp)共 36 格，1920 × 1296，单格 320 × 216，脚点 (160, 198)。三张站姿与一张图集共 777,983 字节，未计引擎导入缓存。
- 初版三张站姿保留在原目录。旧共用图集仍供普通敌人使用，其中 18 格主角动作已停用。

## 灰垒军士长小队 · 2026-12-28

[战场动作](../../docs/art/twilight-unit-motion.md) · [四人对照](../../../mydeck-artifacts/screenshots/2026-12-28-vanguard/crew.png) · [逐格预览](../../../mydeck-artifacts/screenshots/2026-12-28-vanguard/poses.png) · [原稿与导出记录](../../../art_source_archive/2026-12-28/vanguard/绘制记录.md)

| 小队 | 512 × 768 | 512 × 512 |
| --- | --- | --- |
| 军士长 | [肖像](portraits/chapter_two/mural/holy_bastion_commander_portrait.png) | [透明站姿](battle_units/chapter_two/mural/holy_bastion_commander_battle.png) |
| 重锤兵 | [肖像](portraits/chapter_two/mural/siege_hammer_portrait.png) | [透明站姿](battle_units/chapter_two/mural/siege_hammer_battle.png) |
| 精英卫士 | [肖像](portraits/chapter_two/mural/siege_shield_portrait.png) | [透明站姿](battle_units/chapter_two/mural/siege_shield_battle.png) |
| 爆破手 | [肖像](portraits/chapter_two/mural/siege_bomber_portrait.png) | [透明站姿](battle_units/chapter_two/mural/siege_bomber_battle.png) |

[四人动作图集](battle_units/siege_poses.webp)为 2688 × 864，按表格顺序由上至下排四行，每行八格。单格 336 × 216，脚点 (168, 194)，站姿画布折合 172 像素。上述九张图共 1,707,841 字节，未计引擎导入缓存。鬼灵骑士与遗兵复用现有贴图。战戟、锤击、盾扫、爆弹和遗兵的特效由战斗界面绘制。

## 灰垒大教堂 · 2026-12-28

[两阶段动作](../../docs/art/twilight-unit-motion.md) · [原稿与打包记录](../../../art_source_archive/2026-12-28/cathedral/绘制记录.md) · [战斗全景](../../../mydeck-artifacts/screenshots/2026-12-28-cathedral/cathedral.png) · [实机选段](../../../mydeck-artifacts/screenshots/2026-12-28-cathedral/cathedral-actions.mp4)

- [圣骑](portraits/chapter_two/gray_bastion_paladin_portrait.png)和[圣骸](portraits/chapter_two/military_god_remains_portrait.png)各一张 512 × 768 的肖像。两张 512 × 512 透明站姿保留[圣骑](battle_units/chapter_two/gray_bastion_paladin_battle.png)和[圣骸](battle_units/chapter_two/military_god_remains_battle.png)的原资源路径。
- [两阶段图集](battle_units/cathedral_poses.webp)为 2016 × 1344，含 20 个圣骑姿势和 16 个圣骸姿势。[大教堂背景](environment_3d/cathedral_nave.webp)为 1672 × 941，仅用于灰垒大教堂。剑光、圣徽、飞散的火星和冲击波由战斗界面绘制。
- 上述六个图像文件合计 1,328,931 字节，较被替换的四张图减少 5,064,580 字节。未计入引擎导入缓存。原画和演示留在项目外。

## 战斗场景与起始牌 · 2026-12-27

[场景规范](../../docs/art/hex-environment-3d-style.md) · [小人动作与疾跑](../../docs/art/twilight-unit-motion.md) · [绘制记录](../../../art_source_archive/2026-12-27/battle-relief/绘制记录.md) · [实机](../../../mydeck-artifacts/screenshots/2026-12-27-battle-relief/reef.png)

- [地形与物件](environment_3d/hex_kit_v1/manifest.json)共 36 个 GLB，15,725 个源三角形，合计 1,496,052 字节。顶点色配合一张 512 × 512 的[笔触纹理](environment_3d/brush.webp)。[模型陈列](../../../mydeck-artifacts/screenshots/2026-12-27-battle-relief/kit/catalog.png)
- [礁岸暮色](environment_3d/shore_dusk.webp)和[圣垒日蚀](environment_3d/bastion_dusk.webp)均为 1672 × 941。近处护岸、栈桥、城垛和船板由模型拼接。
- 512 × 512 的[险步突袭](cards/tactical/ranger_perilous_assault.webp)、[衔尾射击](cards/tactical/ranger_followup_shot.webp)和[根系洞察](cards/tactical/druid_rooted_insight.webp)接入手牌与详情。384 × 384 的[疾跑](cards/tactical/sprint.webp)供移动牌切换使用。以上新增 7 张 WebP 文件合计 820,956 字节。

## 战场全身小人 · 2026-12-26

[正式战斗动作与取景](../../docs/art/twilight-unit-motion.md) · [三位主角](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/party.png) · [礁岸与深湖](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/reef-actions.png) · [灰垒内外](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/bastion-actions.png)

[动作图集](battle_units/unit_poses.webp)共 64 格，2048 × 1664，含透明通道。每格 256 × 208。原图和导出说明见[绘制记录](../../../art_source_archive/2026-12-26/unit-motion/绘制记录.md)。[动作与贴图对应表](../../scripts/battle/ui/battle_figure_art.gd)只登记已经完成的透明小人。三种在场遗兵沿用原图，按号令唤醒和出手。

以下为三人的初版站姿。[阿兰](battle_units/warrior_alan_battle.png)持剑盾，[莉娜](battle_units/ranger_lina_battle.png)保留 88% 的原版轮廓，[米拉](battle_units/druid_mira_battle.png)采用风过披肩版。

## 深湖与灰垒 · 2026-12-26

[设定与取景](../../docs/art/twilight-bastion-enemies.md) · [九组肖像与战斗试排](../../../mydeck-artifacts/screenshots/2026-12-26-bastion/index.html) · [原画和选稿记录](../../../art_source_archive/2026-12-26/bastion/绘制记录.md)

| 敌人 | 半身像 · 512 × 768 | 全身 · 512 × 512 | 设定原画 |
|---|---|---|---|
| 大湖主祭 | [半身像](portraits/chapter_one/high_priest_portrait.png) | [透明小人](battle_units/chapter_one/high_priest_battle.png) | [设定](../../../art_source_archive/2026-12-26/bastion/high_priest/model.png) |
| 渊鳞 | [半身像](portraits/chapter_one/abyss_scale_portrait.png) | [透明小人](battle_units/chapter_one/abyss_scale_battle.png) | [设定](../../../art_source_archive/2026-12-26/bastion/abyss_scale/model.png) |
| 鬼灵骑士 | [半身像](portraits/chapter_two/spectral_knight_portrait.png) | [透明小人](battle_units/chapter_two/spectral_knight_battle.png) | [设定](../../../art_source_archive/2026-12-26/bastion/spectral_knight/model.png) |
| 灰垒盾卫 | [半身像](portraits/chapter_two/mural/gray_shield_guard_portrait.png) | [透明小人](battle_units/chapter_two/mural/gray_shield_guard_battle.png) | [设定](../../../art_source_archive/2026-12-26/bastion/gray_shield_guard/model.png) |
| 要塞弩手 | [半身像](portraits/chapter_two/fortress_crossbow_portrait.png) | [透明小人](battle_units/chapter_two/fortress_crossbow_battle.png) | [设定](../../../art_source_archive/2026-12-26/bastion/fortress_crossbow/model.png) |
| 圣枪兵 | [半身像](portraits/chapter_two/holy_spearman_portrait.png) | [透明小人](battle_units/chapter_two/holy_spearman_battle.png) | [设定](../../../art_source_archive/2026-12-26/bastion/holy_spearman/model.png) |
| 马丁弟兄 | [半身像](portraits/chapter_two/field_priest_portrait.png) | [透明小人](battle_units/chapter_two/field_priest_battle.png) | [设定](../../../art_source_archive/2026-12-26/bastion/field_priest/model.png) |
| 刑罚骑士 | [半身像](portraits/chapter_two/mural/punishment_knight_portrait.png) | [透明小人](battle_units/chapter_two/mural/punishment_knight_battle.png) | [设定](../../../art_source_archive/2026-12-26/bastion/punishment_knight/model.png) |
| 执旗官 | [半身像](portraits/chapter_two/standard_bearer_portrait.png) | [透明小人](battle_units/chapter_two/standard_bearer_battle.png) | [设定](../../../art_source_archive/2026-12-26/bastion/standard_bearer/model.png) |
| 圣枪兵 · 血绽 | [半身像](portraits/chapter_two/holy_spearman_bloom_portrait.png) | [透明小人](battle_units/chapter_two/holy_spearman_bloom_battle.png) | [临阵变化](../../../mydeck-artifacts/screenshots/2026-12-26-bastion/changes.png) |
| 刑罚骑士 · 失控 | [半身像](portraits/chapter_two/mural/punishment_knight_broken_portrait.png) | [透明小人](battle_units/chapter_two/mural/punishment_knight_broken_battle.png) | [临阵变化](../../../mydeck-artifacts/screenshots/2026-12-26-bastion/changes.png) |
| 执旗官 · 拔剑 | [半身像](portraits/chapter_two/standard_bearer_sword_portrait.png) | [透明小人](battle_units/chapter_two/standard_bearer_sword_battle.png) | [临阵变化](../../../mydeck-artifacts/screenshots/2026-12-26-bastion/changes.png) |

[第一章](../../scripts/enemies/chapter_one_enemy_catalog.gd)两位首领沿用原路径。[第二章](../../scripts/enemies/chapter_two_enemy_catalog.gd)的鬼灵骑士有了独立图。新版灰垒盾卫与刑罚骑士的图放在 `chapter_two/mural/`。军士长小队同样使用该目录，旧版架盾兵和攻城手不再随队出场。

[鬼灵骑士的三种在场遗兵](../../scripts/enemies/spectral_relic_behavior.gd)各自使用一张 192 × 192 透明小图。战场、详情和行动条共用。[残剑](battle_units/chapter_two/spectral_relic_sword.png) · [断枪](battle_units/chapter_two/spectral_relic_lance.png) · [朽弩](battle_units/chapter_two/spectral_relic_bolt.png) · [旧稿 · 法典](battle_units/chapter_two/spectral_relic_codex.png) · [缩图对照](../../../mydeck-artifacts/screenshots/2026-12-26-bastion/relics.png)

## 礁岸异闻 · 2026-12-26

[敌人设定与绘制要点](../../docs/art/twilight-reef-enemies.md) · [手册与战场试排](../../../mydeck-artifacts/screenshots/2026-12-26-shore-watch/index.html) · [绘制描述及旧图归档](../../../art_source_archive/2026-12-26/shore-watch/绘制记录.md)

| 敌人 | 半身像 · 512 × 768 | 全身 · 512 × 512 | 设定原画 |
| --- | --- | --- | --- |
| 流寇刀手 | [半身像](portraits/chapter_one/bandit_blade_portrait.png) | [透明小人](battle_units/chapter_one/bandit_blade_battle.png) | [设定](../../../art_source_archive/2026-12-26/shore-watch/bandit_blade/model.png) |
| 流寇弩手 | [半身像](portraits/chapter_one/bandit_bow_portrait.png) | [透明小人](battle_units/chapter_one/bandit_bow_battle.png) | [设定](../../../art_source_archive/2026-12-26/shore-watch/bandit_bow/model.png) |
| 鱼叉鱼人 | [半身像](portraits/chapter_one/harpoon_fish_portrait.png) | [透明小人](battle_units/chapter_one/harpoon_fish_battle.png) | [设定](../../../art_source_archive/2026-12-26/shore-watch/harpoon_fish/model.png) |
| 鱼人护卫 | [半身像](portraits/chapter_one/fish_guard_portrait.png) | [透明小人](battle_units/chapter_one/fish_guard_battle.png) | [设定](../../../art_source_archive/2026-12-26/shore-watch/fish_guard/model.png) |
| 鱼人祭司 | [半身像](portraits/chapter_one/fish_priest_portrait.png) | [透明小人](battle_units/chapter_one/fish_priest_battle.png) | [设定](../../../art_source_archive/2026-12-26/shore-watch/fish_priest/model.png) |
| 鱼人冠军 | [半身像](portraits/chapter_one/fish_champion_portrait.png) | [透明小人](battle_units/chapter_one/fish_champion_battle.png) | [设定](../../../art_source_archive/2026-12-26/shore-watch/fish_champion/model.png) |
| 鱼人猎手（现版持钩猎手） | [半身像](portraits/chapter_one/fish_hunter_portrait.png) | [透明小人](battle_units/chapter_one/fish_hunter_battle.png) | [设定](../../../art_source_archive/2026-12-26/shore-watch/fish_hunter/model.png) |
| 沉锚者 | [半身像](portraits/chapter_one/sunken_anchor_portrait.png) | [透明小人](battle_units/chapter_one/sunken_anchor_battle.png) | [设定](../../../art_source_archive/2026-12-26/shore-watch/sunken_anchor/model.png) |
| 法拉克斯 | [半身像](portraits/chapter_one/phalanx_portrait.png) | [透明小人](battle_units/chapter_one/phalanx_battle.png) | [设定](../../../art_source_archive/2026-12-26/shore-watch/phalanx/engine-model.png) |

[第一章目录](../../scripts/enemies/chapter_one_enemy_catalog.gd)分别绑定九套图。战场圆标、行动条与详情共用半身像。小人沿用战斗贴图字段，试排没有改变战场显示模式。

## Twilight Belt interface · 2026-12-17

| Surface | Game assets | Use |
| --- | --- | --- |
| Title and chapter scenery | [Departure](ui/folio/threshold.webp), [Crescent shore](ui/folio/crescent.webp), [Bastion](ui/folio/bastion.webp) | Three 16∶9 murals. The chapter crop above the party is reused for the journey panels and the battle backdrop. [Masters and briefs](../../../art_source_archive/2026-12-17/folio/) live outside the project. |
| Party register and tokens | [Alan](portraits/warrior_alan_portrait.png), [Lina](ui/folio/lina.webp), [Mira](ui/folio/mira.webp) | Lina and Mira use 520×780 derivatives of the [workshop portrait](../../../art_source_archive/2026-12-15/hero-color-study/lina-verdigris.png) and [earth portrait](../../../art_source_archive/2026-12-15/mira-earth-study/mira-earth-10.png). Mira's [Moonlight portrait](portraits/druid_mira_moonlight.png) and character resource binding are preserved. |
| Starting cards | [猎影穿行](cards/tactical/ranger_shadow_passage.webp), [野性觉醒](cards/tactical/druid_verdant_strike.webp) | Two 512×512 WebPs, selected indigo and wind compositions. The same artwork is used for both orientations of 野性觉醒. |
| Equipment | [Arms](ui/folio/relics_1.webp) and [relics](ui/folio/relics_2.webp) | Two 1536×1024 WebP atlases. 31 items use 32 regions, including a separate reverse image for the star bow. Rewards, stores, the shared pack and inspection pages all use the item texture. [Source sheets](../../../art_source_archive/2026-12-17/inspection/) are archived separately. |
| Potion cards | [掠空袭击](cards/sketches/sky_strike.webp) and [烈焰吐息](cards/sketches/flame_breath.webp) | Two 256×192 WebP sketches, about 19 KiB together. [Original sheet](../../../art_source_archive/2026-12-17/inspection/potion-cards.png). |
| Adventure map | [Map illustration and symbols](adventure/hex_tiles/README.md) | Reusable SVG layers and room icons. |

The [title theme and seven short cues](../audio/folio/) are mono WAVs. The four combat cues mark successful draws, armor gain, damage and healing. [Battle sound source](../../../art_source_archive/2026-12-17/inspection/battle_audio.py) and [interface close-ups](../../../mydeck-artifacts/screenshots/2026-12-17-inspection/index.html) are archived outside the game. [Composition source](../../../art_source_archive/2026-12-17/folio/compose.py) and [in-game gallery](../../../mydeck-artifacts/screenshots/2026-12-17-folio/index.html) are local review material.

## Alan · 2026-12-16

The [fortress portrait](portraits/warrior_alan_portrait.png) with a low steel gorget and the [long-sword figure](battle_units/warrior_alan_battle.png) replace the earlier pair below. The portrait is 512×768 and the transparent figure is 512×512. [Character data](../../resources/characters/sample_warrior_data.tres) and both import UIDs are unchanged. Godot verified the bindings, portrait tokens, turn order, bottom HUD and detail view at 1280×720 and 1920×1080. Full figures remain a separate composition preview. [Selected artwork and previous files](../../../art_source_archive/2026-12-16/hero-release/绘制记录.md) are kept outside the game.

## Twilight mural redraw — 2026-12-15

| Character | Portrait, 512×768 | Full figure, transparent 512×512 | Binding |
| --- | --- | --- | --- |
| 阿兰 | [Portrait](portraits/warrior_alan_portrait.png) | [Figure](battle_units/warrior_alan_battle.png) | [Character data](../../resources/characters/sample_warrior_data.tres) |
| 饥饿鱼人 | [Portrait](portraits/chapter_one/hungry_fish_portrait.png) | [Figure](battle_units/chapter_one/hungry_fish_battle.png) | [Chapter one catalog](../../scripts/enemies/chapter_one_enemy_catalog.gd) |

The four images replace previous files at the same paths. The battle map still displays cropped portraits. The full figures are bound as battle sprites and were compared on adjacent hexes in a separate Godot preview. Turn order, portrait tokens, the player HUD and the detail panels were checked at 1280×720 and 1920×1080. Original files, model sheets and prompts are in `../art_source_archive/2026-12-15/reef-pair/`. Captures are in `../mydeck-artifacts/screenshots/2026-12-15-reef-pair/`.

- [猛击 · warrior_006](cards/tactical/battle_slam.png) is a 512×512 opaque sRGB PNG. The original close-up is retained. Only the shield interior now shows the opposing guard’s pale gauntlet entering from the lower right. [Card binding](../../resources/cards/battle_slam.tres), import UID, rules and UI layers are unchanged. This supersedes the October illustration at the same path.
- [Redraw plan](../../docs/art/twilight-mural-redraw-plan.md) and [worklist](../../docs/art/twilight-mural-worklist.md) track the new series. The master, shield detail and production record are kept outside the game in `../art_source_archive/2026-12-15/battle-slam/v3/`. Local captures in `../mydeck-artifacts/screenshots/2026-12-15-slam-v3/` cover five copies in the eight-card starter deck and the inspection panel at 1280×720 and 1920×1080.

The next three opaque 512×512 sRGB PNGs reuse the original paths and import settings. Only the illustrations changed.

| Art | Binding | Read at hand size |
| --- | --- | --- |
| [冲锋](cards/tactical/battle_charge.png) | [warrior_004](../../resources/cards/battle_charge.tres) | The original low, head-on run against gold dust |
| [防御架势](cards/tactical/defensive_stance.png) | [warrior_009](../../resources/cards/defensive_stance.tres) | Eyes above the dark green circular shield |
| [移动](cards/tactical/movement.png) | [Movement action](../../scripts/battle/ui/movement_action_card.gd) | A traveler's raised heel and ripples around stepping stones |

The eight starter cards and the persistent movement action were checked together in the battle HUD at 1280×720 and 1920×1080. Local [production notes and originals](../../../art_source_archive/2026-12-15/starter-actions/绘制记录.md) and [Godot captures](../../../mydeck-artifacts/screenshots/2026-12-15-starter-actions/hand-strip-1920x1080.png) are stored outside the game.

## Hex 3D battle environment — 2026-10-31

- [Style and production reference](../../docs/art/hex-environment-3d-style.md): muted, worn stone volumes adapted to the existing dark painterly fantasy direction.
- [Hex kit v1](environment_3d/hex_kit_v1/README.md): 17 real GLB meshes for reef/bastion floors, irregular rock clusters, ruined walls, adjacency links, water/magma, exposed edges and all seven battle object kinds. Deterministic offline source is `tools/art/build_hex_terrain_kit.py`; no textures or external modeling dependency.
- Source models total 5,395 triangles / 666,048 bytes. Counts describe unique source files, not an instantiated battlefield or runtime performance.
- `tools/art/hex_terrain_preview.tscn` is an independent Godot art viewer with five views; captures/logs go to the shared project-external artifacts directory. Actual battles use `BattleTerrainRenderer3D` through `BattleMapView`; rules and collision remain on the existing hex grid. See [integration report](../../docs/reports/battle-3d-integration.md).

## Current cleanup and delivery state — 2026-10-04

- Project-external originals: `../art_source_archive/2026-10-04/` (relative to the project root). `generation_sources/` holds 35 generated `_raw` originals; `before_resize/` holds 28 enemy portrait originals and their import settings. This archive is outside Git and is not included in a push.
- Enemy detail portraits are now 512×768, downsampled deterministically from 1024×1536 with unchanged aspect ratio and PNG channel type. Battle sprites and player portraits are unchanged.
- 28 unused drafts/legacy assets (including one HTML preview) and their import files were deleted after runtime-path/UID checks. They remain recoverable from the source Git commit recorded in [the exact cleanup manifest](../../docs/art/archive-2026-10-04.json).
- **Moonlight original is exclusively the druid portrait:** `portraits/druid_mira_moonlight.png` remains byte-identical at 1254×1254. Its redundant former `cards/tactical/druid_moonlit_mend.png` copy was removed. The original separate card image remains in use for enemy Moonlight. The 2026-12-29 player card uses `cards/tactical/druid_moonlit_mend_card.webp`.
- Dynamic overworld symbols and all active assets remain. Earlier unused player portraits are retained under the previous explicit preservation instruction.
- The sections below preserve historical generation context; paths listed there may have been archived or removed. The cleanup manifest, current resource bindings, and this section take precedence.

Generated with Codex built-in image generation on 2026-06-01.

Character style: serious dark Western fantasy with hand-painted oil and ink. The 2026-10 tactical battle redesign pairs retained dark portraits with lightweight slate UI, fine borders and cream reading panels. Older ornate parchment/leather/metal assets listed below remain as legacy sources.

Current battle direction: `docs/superpowers/specs/2026-10-03-battle-ui-tactical-fantasy-design.md` and the personal `artifact-template-mydeck-tactical-fantasy` skill. Older all-dark UI guidance in `non_project_docs/art_style_guide.md` is superseded for battle UI.

## Tactical battle assets — 2026-10-03

Created with the built-in image generator. Exact prompts, edit inputs and original generated paths are retained in `docs/art/tactical-fantasy-prompts.md`. Initial illustrations are separate 1254×1254 PNGs without baked text, card frame or UI; the final independent Moonlight card is resized to 512×512 as requested. Original portrait and battlefield files are retained.

| Asset | Runtime use |
| --- | --- |
| `cards/tactical/battle_slam.png` | 猛击 — `resources/cards/battle_slam.tres` |
| `cards/tactical/defensive_stance.png` | 防御架势 — `resources/cards/defensive_stance.tres` |
| `cards/tactical/battle_charge.png` | 冲锋 — `resources/cards/battle_charge.tres` |
| [旧版 gather_momentum_whirlwind.png](../../../art_source_archive/2026-12-29/warrior-exchange/retired/gather_momentum_whirlwind.png) | 《蓄势/回旋斩》已在 2026-12-29 换成[俯视旋斩](cards/tactical/gather_momentum_whirlwind.webp) |
| `cards/tactical/ranger_farthest_arrow.webp` | 《尽程一矢》现用插图，[旧版 PNG](../../../art_source_archive/2026-12-30/warrior-ranger/retired/ranger_farthest_arrow.png)已归档 |
| `portraits/druid_mira_moonlight.png` | Original Moonlight illustration; exclusively the druid portrait, not card artwork |
| `cards/tactical/druid_moonlit_mend_card.png` | 旧版《月光／暗月》，现供第一章敌人的 `ENEMY_CH1_MOONLIGHT` 使用 |
| `cards/tactical/movement.png` | Persistent movement UI action; not a gameplay card or deck entry |
| `battlefields/ruined_keep_courtyard_tactical.png` | 1536×1024 edited keep battlefield: muted gray-green, quieter ground, preserved ruin composition; sample map and ruined-keep prototype |

The illustrations have opaque scene backgrounds by design. Portrait masks and UI frames are drawn independently at runtime. Asset creation does not change card rules, movement costs or battlefield collision data.

## Assets

- `enemies/chapter_two_monsters.svg`
  - 12-panel compact atlas for Chapter 2 military units, aberrations, bosses, and the Triumph Statue.
  - Each panel is `128x128`; `ChapterTwoEnemyCatalog` slices it with `AtlasTexture`.

- `battlefields/ruined_keep_courtyard.png`
  - Top-down-ish 2D no-grid ruined keep courtyard battlefield, open center, grim Western fantasy hand-painted style.
- `cards/scroll_card_background.png`
  - Blank ornate parchment scroll card face, leather and iron trim, no text.
- `portraits/warrior_alan_portrait.png`
  - 1024x1536 portrait of Alan, rugged human warrior in scratched steel armor and worn red cloak.
- `portraits/ranger_lina_portrait.png`
  - 1024x1536 portrait of Lina, hooded elven ranger in practical leather armor.
- `portraits/melee_marauder_portrait.png`
  - 1024x1536 portrait of a brutal melee marauder.
- `portraits/ranged_cultist_portrait.png`
  - 1024x1536 portrait of a sinister ranged cultist marksman.
- `battle_units/warrior_alan_battle.png`
  - 1024x1024 semi-top-down battle unit image of Alan.
- `battle_units/ranger_lina_battle.png`
  - 1024x1024 semi-top-down battle unit image of Lina.
- `battle_units/melee_marauder_battle.png`
  - 1024x1024 semi-top-down battle unit image of the melee marauder.
- `battle_units/ranged_cultist_battle.png`
  - 1024x1024 semi-top-down battle unit image of the ranged cultist; regenerated once to correct bowstring anatomy.
- `ui/discard_button.png`
  - 256x256 discard pile UI button matching the existing stone, leather, parchment, and brass-trim battle HUD style.
- `ui/ap_orb_full.png`
  - 128x128 transparent green AP orb used to mark available AP inside the existing empty AP slot frame.
- `ui/battle_hud/bottom_wood_panel.png`
  - Wide worn-oak, black-iron, and brass HUD backing used by the responsive battle bottom panel.
- `ui/battle_hud/panel_frame.png`
  - General dark leather and iron frame used for compact battle tools such as deployment.
- `ui/battle_hud/detail_frame.png`
  - Redrawn portrait parchment with an evenly lit low-contrast center, thin gunmetal edge and restrained brass hairline; used by the unified battle detail inspector with 24px NinePatch margins.
- `ui/battle_hud/turn_order_rail.png`
  - Wide iron, leather, and brass rail behind the locked-round action order.
- `ui/battle_hud/command_icons.png`
  - Transparent three-command strip for move, attack, and end-turn controls.
- `ui/battle_hud/current_unit_ring.png`
  - Transparent amber portrait ring for the current acting unit.
- `ui/battle_hud/turn_ally_frame.png`
  - Transparent emerald allied turn-order portrait frame.
- `ui/battle_hud/turn_enemy_frame.png`
  - Transparent crimson enemy turn-order portrait frame.
- `ui/battle_hud/*_raw.png`
  - Chroma-key generation sources retained for the command strip and portrait frames.
- `cards/monster_card_basic.svg`
  - Compact dark teal prototype artwork shared by the eight basic monster cards.
- `cards/monster_card_mutation.svg`
  - Crimson-violet prototype artwork shared by the eight mutation cards.
- `cards/temporary_jinx.svg`
  - Prototype curse artwork for temporary monster-generated jinx cards.
- `enemies/chapter_one_monsters.svg`
  - Ten-cell 128px badge atlas for the Chapter One monster roster; used by both battle tokens and the compact inspect panel.

Raw generated sources formerly kept beside final files with `_raw` suffix are now in the project-external `generation_sources/` archive described above.

## Source Location

Original generated files were left in the default Codex generated image directory:

`C:\Users\G5 GD\.codex\generated_images\019e71aa-b729-7b70-845d-f95144a6f0c9`

The 2026-07-31 battle HUD source generations are stored in:

`C:\Users\G5 GD\.codex\generated_images\019f3b55-7444-7040-b579-7d643adc524b`

2026-10-03 用户追加选择：月光插画作为德鲁伊米拉的角色大图，且“月光的立绘版本不改”。原 PNG 逐字节复制为独立 `portraits/druid_mira_moonlight.png`（1254×1254），`resources/characters/sample_druid_data.tres` 的 `portrait` 使用此文件。角色详情、行动序、底栏与地图头像保持同一身份；以后卡图调整不能修改这张立绘，旧 `portraits/druid_mira_portrait.png` 也保留。

卡图制作标准（用户最终确认）：突出关键动作，次要服装、背景和杂物可简化或适度虚化；保持自然手绘，不采用大色块风格要求。早期《月光》卡图采用双手与月牙构图，整图等比缩到 512×512，保存为 `cards/tactical/druid_moonlit_mend_card.png`，现由敌方《月光》引用；月光立绘原图不改。小卡与详情均完整等比显示插画，按 84×112 的动作辨识度验收。
