# 黄昏带 · 战场小人的动作

2026-12-26　[战斗原速](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/battle.webp) · [慢放](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/battle-slow.gif) · [敌人自动回合](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/enemy-turn.png) · [绘制记录](../../../art_source_archive/2026-12-26/unit-motion/绘制记录.md)

## 三位主角第二版 · 2026-12-28

[新旧对照](../../../mydeck-artifacts/screenshots/2026-12-28-heroes/compare.png) · [动作分解](../../../mydeck-artifacts/screenshots/2026-12-28-heroes/poses.png) · [近战慢放](../../../mydeck-artifacts/screenshots/2026-12-28-heroes/close.gif) · [十二段实机半速](../../../mydeck-artifacts/screenshots/2026-12-28-heroes/party.mp4) · [绘制记录](../../../art_source_archive/2026-12-28/heroes/绘制记录.md)

[等候时的形象](twilight-hero-reference.md)也用于布阵。轮到角色行动才切到预备姿势。防守、受击与回复各有一张画，主动移动在蹬地与跨步间交替。推拉不播跑步。普通攻击和另一种武器各有起手、接触、收势三个姿势，沿用当前出手时长。

- [阿兰](../../../mydeck-artifacts/screenshots/2026-12-28-heroes/alan.png)挥剑时把盾收向身后，盾撞时让剑锋留在后方。
- [莉娜](../../../mydeck-artifacts/screenshots/2026-12-28-heroes/lina.png)近战使刀，放箭时从弓把发箭，松弦后空手留在耳边，再垂弓。
- [米拉](../../../mydeck-artifacts/screenshots/2026-12-28-heroes/mira.png)双手持杖近战，远程从掌心发出微光。治疗和攻击各有独立手势。

[布阵](../../../mydeck-artifacts/screenshots/2026-12-28-heroes/deployment.png)、[开局全景](../../../mydeck-artifacts/screenshots/2026-12-28-heroes/formation.png)、[两队近景](../../../mydeck-artifacts/screenshots/2026-12-28-heroes/gate.png)与三个角色回合均取自灰垒关口正常开场。半速实机为固定站位分段录制，按每秒 48 帧采集、24 帧播放，段落首尾略停。并排动图为三次独立交锋。

[图集](../../assets/art/battle_units/party/party_poses.webp)为六行六列，每人两行。前六格为预备、守势、蹬地、跨步、受击、回复，后六格为两组出手。[姿势与发射位置](../../scripts/battle/ui/party_pose.gd)按脚点对齐，转身时水平翻转。点击范围跟随等候和预备姿势，瞬间挥出的武器不会抢走邻格的选取。减少动效时使用等候姿势。

## 灰垒关口与鬼灵骑士 · 2026-12-28

[四人组定稿](../enemies/PLAN.md#sergeant-rework) · [小队画稿](../../../mydeck-artifacts/screenshots/2026-12-28-vanguard/crew.png) · [32 个姿势](../../../mydeck-artifacts/screenshots/2026-12-28-vanguard/poses.png) · [战场全景](../../../mydeck-artifacts/screenshots/2026-12-28-vanguard/formation.png) · [战场近景](../../../mydeck-artifacts/screenshots/2026-12-28-vanguard/vanguard.png) · [实机选段](../../../mydeck-artifacts/screenshots/2026-12-28-vanguard/vanguard.mp4) · [原图与提示词](../../../art_source_archive/2026-12-28/vanguard/绘制记录.md)

### 军士长小队

每人八个姿势。军士长的战戟先交代方向，协攻者接手，最后看目标实际落点。16 种招式共用一张[动作图集](../../assets/art/battle_units/siege_poses.webp)。

- **摧城**。战戟横扫推人，重锤兵压肩、起步、平推，到落点后竖锤撑地。冲锋沿已经走过的格子播放，若被挡住就提前收势。常规肩撞和震地重砸见[重锤慢放](../../../mydeck-artifacts/screenshots/2026-12-28-vanguard/hammer.gif)。
- **[合围处决](../../../mydeck-artifacts/screenshots/2026-12-28-vanguard/execution.gif)**。军士长钩人，精英卫士先盾扫再剑扫，两个扇面相差 60°。贯喉出手前再次看原目标的距离。卫士单独防守时保持收盾姿势，反击随实际命中播放。
- **[焦土](../../../mydeck-artifacts/screenshots/2026-12-28-vanguard/scorched.gif)**。军士长踏地后铺土。爆破手投出三枚黑弹，前两枚飞向锁定格，第三枚按点名目标复核落点。每次落地才结算对应伤害与元素反应。

### 鬼灵骑士与遗兵

[三种遗兵慢放](../../../mydeck-artifacts/screenshots/2026-12-28-vanguard/relics.gif)沿用原画。青焰标出受令的武器，残剑回旋、断枪冲刺、朽弩射击。唤醒与意图同时出现。断枪被撞离出发格时留在原地待命，不再播出冲锋。骑士本人的四种招式使用原有骑乘姿势，另绘制武器轨迹与号令。

### 录制与复核

14 段选取固定站位在战斗场景内录制，每秒 24 帧，各段首尾稍停。慢放供核对武器与落点。[选姿势](../../scripts/battle/ui/siege_pose.gd)、[时间与路线](../../scripts/battle/ui/enemy_action_motion.gd)和[绘制](../../scripts/battle/ui/enemy_action_draw.gd)共用战斗时钟，触发反击不追加结算等待。[专项场景](../../tools/diagnostics/siege_motion_check.tscn)在即时、正常、双倍速度与减少动效下对照 18 种情况。另让小队按正常规则自行行动到第三轮，核对行动顺序、生命、护甲、行动点与随机状态。

## 灰垒大教堂 · 2026-12-28

[战斗全景](../../../mydeck-artifacts/screenshots/2026-12-28-cathedral/cathedral.png) · [实机选段](../../../mydeck-artifacts/screenshots/2026-12-28-cathedral/cathedral-actions.mp4) · [重剑慢放](../../../mydeck-artifacts/screenshots/2026-12-28-cathedral/oathblade.gif) · [复起慢放](../../../mydeck-artifacts/screenshots/2026-12-28-cathedral/awakening.gif) · [肖像](../../../mydeck-artifacts/screenshots/2026-12-28-cathedral/portraits.png) · [绘制记录](../../../art_source_archive/2026-12-28/cathedral/绘制记录.md)

战技与奇迹对应[首领定稿](../enemies/PLAN.md#gray-paladin-rework)。近景选段使用真实战斗场景和招式，以固定站位分别录制，每秒 24 帧，片头和片尾稍作停留。全景和[迫阵分摊](../../../mydeck-artifacts/screenshots/2026-12-28-cathedral/auto-enemy_125.png)取自正常开场，首领自行选择行动。

### 灰垒圣骑

[20 个姿势](../../../mydeck-artifacts/screenshots/2026-12-28-cathedral/paladin.png)按同一比例对齐脚点。以护手中央的金轮量到剑尖，横扫、高举、冲锋与回身投掷的剑刃投影约 76～84 像素。低身拖剑略长，驻剑和下劈允许剑尖没入地面。挥击的力度主要通过沉肩、跨步、翻转披风和剑光表现。出手只切换姿势，整个人物的绘制比例保持一致。

- **迫阵**沿实际脚步拖剑。靠近后横扫，火星从剑尖擦过地面，受击与分摊者的后退跟随剑弧。截停只播已经走过的路。
- **回身擒杀**冲锋和抓取分开。只有确认抓取时才伸手，扛肩、转身、投掷共用实际落点。护甲完全挡住贯穿时只演冲锋。
- **驻剑**将剑插入地面，持有借机攻击时保持守势，反击后可回到驻剑。**裁决重剑**高举后下劈，六路剑气对应声明时锁定的区域。
- **神谕**揭示时出现第二对金色手臂和对应圣徽，破裂的红色图形表示扭曲奇迹。预告不占用玩家操作时间。

### 军神圣骸

[16 个姿势](../../../mydeck-artifacts/screenshots/2026-12-28-cathedral/remains.png)沿用圣骑的十字面甲和白布红里。圣骑的衣摆会下坠，圣骸的残布沿着肩后向上反折，形成不自然的翼形。远看先读出展翼和断日轮，近看才看清四臂、肋骨、圣杯和圆盾。

圣骑死亡确认后约 1.98 秒内完成交接。[圣骑跪下行礼](../../../mydeck-artifacts/screenshots/2026-12-28-cathedral/salute.png)，[尚存的圣徽汇向祭台](../../../mydeck-artifacts/screenshots/2026-12-28-cathedral/crests.png)，[圣骸在 C6 复起](../../../mydeck-artifacts/screenshots/2026-12-28-cathedral/ascend.png)，展翼时冲击波推开身旁的人。

| 圣徽 | 完整奇迹 | 扭曲奇迹 |
| --- | --- | --- |
| 圣剑 | 万军之剑从本体和存活廊柱同时放射 | 天降审判的断剑落向原先锁定的格子 |
| 圣翼 | 光枪、转移与砸地分段播放，未破防时省略抓摔 | 单侧塌落，沿实际路线冲撞，在最终落点扩散冲击波 |
| 圣盾 | 举盾，蓝色波纹向外推开敌人 | 伸手剥取护甲，牵引目标靠近 |
| 圣杯 | 高举酒杯，小圣杯的光汇向本体 | 翻转酒杯，暗红光流从各目标回到圣骸 |

[图集](../../assets/art/battle_units/cathedral_poses.webp)为 6 × 6，单格 336 × 224，脚点 (168, 199)，站姿画布边长折合 172 像素。[动作选择](../../scripts/battle/ui/cathedral_pose.gd)、[时间与落点](../../scripts/battle/ui/cathedral_motion.gd)、[武器与圣徽](../../scripts/battle/ui/cathedral_draw.gd)共用战斗时钟。首领主动招式有专属时长，同一批目标共用一次出手，派生反击不追加等待。减少动效时略去专属演出。用[大教堂专项场景](../../tools/diagnostics/cathedral_motion_check.tscn)对比即时结算、正常时钟、加速时钟和减少动效的事件、落点与随机序列。

## 试玩修订 · 2026-12-27

- [x] **脚底对齐格心。** 双脚接地点、脚下阴影和阵营弧共用一个格心。头部、武器和衣摆可以探出本格。[布阵](../../../mydeck-artifacts/screenshots/2026-12-27-battle-relief/formation.png) · [礁岸站位](../../../mydeck-artifacts/screenshots/2026-12-27-battle-relief/reef.png)
- [x] **移动能看见迈步。** 从手牌实际选格，分别走了四格和一格。小人沿路径转向，血条跟着走，到站再展开标签。推拉仍按受力方向滑动。[选格](../../../mydeck-artifacts/screenshots/2026-12-27-battle-relief/move.png) · [迈步](../../../mydeck-artifacts/screenshots/2026-12-27-battle-relief/stride.png)
- [x] **合并移动与疾跑。** 普通移动距离用尽，最左侧的牌原位换成「疾跑」。单击按牌面费用支付，随后直接选格。基础费用 2 AP，每回合一次，沿用[费用修正](../card_lists/README.md#action-kinds)。取消选格仍保留增加的距离。独立按钮已移除。[疾跑牌](../../../mydeck-artifacts/screenshots/2026-12-27-battle-relief/sprint-card.png) · [继续选格](../../../mydeck-artifacts/screenshots/2026-12-27-battle-relief/resume.png)

[移动与疾跑原速](../../../mydeck-artifacts/screenshots/2026-12-27-battle-relief/sprint.webp) · [慢放](../../../mydeck-artifacts/screenshots/2026-12-27-battle-relief/sprint-demo.gif) · [敌方回合](../../../mydeck-artifacts/screenshots/2026-12-27-battle-relief/enemy-turn.png)。动图记录鼠标操作，圆点标出指针位置。下方 12 月 26 日的演示保留作动作对照。

## 战场与肖像

战场显示全身像，行动序和详情保留肖像。脚下的青弧和红弧标明敌我，金色菱形标出本回合行动者。头和躯干可以直接点中，贴图的透明边角留给地图选格。武器挥出的距离不改变攻击范围。移动跟随已经走过的格子和折点，推拉时沿受力方向滑动。

| 取景 | 动作 |
| --- | --- |
| [三位主角初版](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/party.png) | 阿兰剑斩与盾撞，莉娜放箭与近身使刀，米拉引术与挥杖。三人另有防守或祈愈、迈步的姿势。 |
| [礁岸与深湖](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/reef-actions.png) | 十二名敌人各有起手与出手。鱼人冠军用大剑横扫，破浪突刺换枪。 |
| [灰垒内外](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/bastion-actions.png) | 七名敌人各有起手与出手。圣枪兵血绽、刑罚骑士破封和执旗官拔剑三种变化另绘。 |
| [鬼灵骑士与遗兵](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/spectral.png) | 骑士连人带马向前扑出。残剑、断枪、朽弩复用原图，另有独立的唤醒和出手动作。法典留作旧稿。 |

小人使用各自的标志性武器。阿兰按打击类型切换，莉娜与米拉按本击的近战或远程类型切换。背包中每件武器没有单独的换装图。两章现役的 25 种敌人均已接入战场小人动作。

## 动作与结算

普通效果默认等待 0.25 秒，触发效果仍为 0 秒。一次常规出手的画面约 0.24 秒，触发时按 65% 播放。玩家可以立即继续操作。敌人移动时只等尚未播完的步幅，原地不等待。没有专属演出的敌人按普通时长出招，反击等派生效果仍不等待。近战在武器出手时显示受击，弓弩和法术给弹道留出时间。一次范围攻击只起手一次，每个目标分别反馈。减少动态效果时略去小人动作。

- [灰垒开局](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/formation.png)与[礁岸站位](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/reef.png)检查脚底、血量和意图，分辨率分别为 1920 × 1080 和 1280 × 720。[形态变化](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/states.png)检查圣枪兵、执旗官和刑罚骑士。
- 原速和慢放取自实机战斗界面，按演示顺序安排动作，段落间留有停顿。[敌方回合](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/enemy-turn.png)由鱼人冠军自行选择横扫，莉娜和米拉同时受击。
- [移动](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/walk.png) · [举盾](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/shield.png) · [盾撞](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/slam.png) · [连枷](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/flail.png) · [挥剑](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/sword.png) · [放箭](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/arrow.png) · [治疗](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/mend.png) · [枪刺](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/stab.png) · [弩击](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/crossbow.png)

## 补画与检查

[初版共用动作图集](../../assets/art/battle_units/unit_poses.webp)仍供普通敌人使用。共 8 行 8 列，单格 256 × 208。脚点在格内 (128, 200)，站姿画布边长对应图集中的 172 像素。每组动作的第一格是起手，第二格是出手。站姿从角色资源读取。

新增小人时在[图集对应表](../../scripts/battle/ui/battle_figure_art.gd)登记贴图、脚点、大小和动作。换形沿用单位当前贴图。检查[播放时机](../../scripts/battle/ui/battle_figure_motion.gd)、[实际取景](../../scripts/battle/ui/battle_figure_draw.gd)和[专项检查场景](../../tools/diagnostics/battle_figure_check.tscn)，同时试一次密集站位、移动选格和敌方自动回合。
