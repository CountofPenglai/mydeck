# 黄昏带 · 战场小人的动作

2026-12-26　[战斗原速](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/battle.webp) · [慢放](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/battle-slow.gif) · [敌人自动回合](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/enemy-turn.png) · [绘制记录](../../../art_source_archive/2026-12-26/unit-motion/绘制记录.md)

## 战场与肖像

战场显示全身像，行动序和详情保留肖像。脚下的青弧和红弧标明敌我，金色菱形标出本回合行动者。头和躯干可以直接点中，贴图的透明边角留给地图选格。武器挥出的距离不改变攻击范围。移动跟随已经走过的格子和折点，推拉时沿受力方向滑动。

| 取景 | 动作 |
| --- | --- |
| [三位主角](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/party.png) | 阿兰剑斩与盾撞，莉娜放箭与近身使刀，米拉引术与挥杖。三人另有防守或祈愈、迈步的姿势。 |
| [礁岸与深湖](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/reef-actions.png) | 十二名敌人各有起手与出手。鱼人冠军用大剑横扫，破浪突刺换枪。 |
| [灰垒内外](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/bastion-actions.png) | 七名敌人各有起手与出手。圣枪兵血绽、刑罚骑士破封和执旗官拔剑三种变化另绘。 |
| [鬼灵骑士与遗兵](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/spectral.png) | 骑士连人带马向前扑出。四种遗兵保留原图，共用位移和受击反馈。 |

小人使用各自的标志性武器。阿兰按打击类型切换，莉娜与米拉按本击的近战或远程类型切换。背包中每件武器没有单独的换装图。军士长、架盾兵、攻城手等还没有透明全身画稿的单位暂用圆形肖像。

## 动作与结算

普通效果默认等待 0.25 秒，触发效果仍为 0 秒。一次常规出手的画面约 0.24 秒，触发时按 65% 播放。动作不向结算栈追加等待。近战在武器出手时显示受击，弓弩和法术给弹道留出时间。一次范围攻击只起手一次，每个目标分别反馈。减少动态效果时略去小人动作。

- [灰垒开局](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/formation.png)与[礁岸站位](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/reef.png)检查脚底、血量和意图，分辨率分别为 1920 × 1080 和 1280 × 720。[形态变化](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/states.png)检查圣枪兵、执旗官和刑罚骑士。
- 原速和慢放取自实机战斗界面，按演示顺序安排动作，段落间留有停顿。[敌方回合](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/enemy-turn.png)由鱼人冠军自行选择横扫，莉娜和米拉同时受击。
- [移动](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/walk.png) · [举盾](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/shield.png) · [盾撞](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/slam.png) · [连枷](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/flail.png) · [挥剑](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/sword.png) · [放箭](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/arrow.png) · [治疗](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/mend.png) · [枪刺](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/stab.png) · [弩击](../../../mydeck-artifacts/screenshots/2026-12-26-unit-motion/crossbow.png)

## 补画与检查

[动作图集](../../assets/art/battle_units/unit_poses.webp)共 8 行 8 列，单格 256 × 208。脚点在格内 (128, 200)，站姿画布边长对应图集中的 172 像素。每组动作的第一格是起手，第二格是出手。站姿从角色资源读取。

新增小人时在[图集对应表](../../scripts/battle/ui/battle_figure_art.gd)登记贴图、脚点、大小和动作。换形沿用单位当前贴图。检查[播放时机](../../scripts/battle/ui/battle_figure_motion.gd)、[实际取景](../../scripts/battle/ui/battle_figure_draw.gd)和[专项检查场景](../../tools/diagnostics/battle_figure_check.tscn)，同时试一次密集站位、移动选格和敌方自动回合。
