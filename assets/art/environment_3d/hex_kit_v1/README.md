# 六边格 3D 地形资源 v1

黄昏带壁画风格的 3D 模块。礁岸使用冷灰湿石与木栈桥，圣垒使用灰白铺地与旗帜。船板随战况破损。所有模型共用[笔触](../brush.webp)，以顶点色确定石材、木材和金属的底色。

正式规范见 [3D 场景美术规范](../../../../docs/art/hex-environment-3d-style.md)。

## 资源

| GLB | 用法 |
| --- | --- |
| `hex_reef_ground` | 六边格礁岸地表，Y=0 |
| `hex_bastion_ground` | 六边格圣垒铺石，Y=0 |
| `hex_shallow_water` | 六边格浅水表面，Y=-0.06 |
| `reef_platform` | 礁岸高台，层岩、苔痕和磨损石沿 |
| `keep_platform` | 圣垒高台，错缝砌石、盖石和铜扣 |
| `ground_exposed_edge` | 地块外沿断面，只在暴露边放置 |
| `reef_shore_edge` | 陆地一侧的湿润岸线与小石 |
| `bastion_broken_pillar` | 独立残柱造型 |
| `bastion_rubble` | 独立碎石造型 |
| `reef_water_cistern` | 可破坏储水罐 |
| `reef_rock_cluster` | 不规则永久礁体 |
| `reef_rock_link` | 相邻礁体之间的岩脊 |
| `bastion_ruined_wall` | 永久断墙主体 |
| `bastion_ruin_link` | 相邻断墙之间的碎砌石 |
| `explosive_barrel` | 可破坏炸药桶 |
| `wind_totem` | 风蚀图腾 |
| `elemental_trap` | 元素陷阱 |
| `kraken_arm` | 旧版克拉肯腕足，实机已用 2D 图 |
| `hex_magma_fissure` | 熔岩裂隙地面 |
| `quay_edge` | 露在海面的护岸石 |
| `quay_landing` | 木栈桥和缆绳 |
| `quay_post` | 岸边系缆桩 |
| `tide_beacon` | 引航灯 |
| `quay_scree` | 外缘碎礁 |
| `keep_edge` | 圣垒地台断面 |
| `keep_stairs` | 外阶和两侧柱头 |
| `keep_spur` | 砌石垛口 |
| `keep_brazier` | 墙上火盆 |
| `keep_banner` | 城墙垂旗 |
| `wire_snare` | 绊索陷阱 |
| `coil_trap` | 震荡陷阱 |
| `hex_ship_deck` | 可失去的甲板格 |
| `ship_gunwale` | 暴露的船舷 |
| `ship_bitt` | 船上缆柱 |
| `sun_pillar` | 圣徽廊柱 |
| `reliquary` | 沉睡神骸 |
| `dormant_relic` | 沉睡遗兵 |
| `war_banner` | 旧版圣垒战旗，实机已用 2D 图 |

文件均位于 `models/`。[清单](manifest.json)列出每个模型的边界、三角形和字节数。38 个 GLB 共 16,290 个源三角形、1,566,056 字节，未计入导入缓存与战场上的重复实例。

## 打开预览

在 Godot 打开 `tools/art/hex_terrain_preview.tscn`，运行当前场景（F6）。需要真实图形渲染器。

- `1` 总览、`2` 礁岸、`3` 圣垒、`4` 资源陈列、`5` 相邻连接。
- 鼠标左键拖动旋转，滚轮缩放，`R` 恢复当前视角。
- `S` 截图保存到项目外 `../mydeck-artifacts/screenshots/hex-3d-art/`。
- 命令行运行场景并追加 `-- --main-menu-diagnostics --capture-hex-art`，会自动输出五张效果图后退出。

这组画面由 Godot 实际渲染。单独将 GLB 导入其他软件也会保留顶点色与标准 PBR 材质；程序色斑和水纹是 Godot 预览额外应用的共享 ShaderMaterial，不打包在 GLB 内。

## 重建与拼接

请在临时副本内执行三步。基础脚本只会生成原来的 17 个模型和基础清单。第二步需要项目外的[造型脚本](../../../../../art_source_archive/2026-12-27/battle-relief/masonry.cjs)，它更新其中 5 件，增加 19 件并重算清单。第三步使用项目内脚本补齐两种高台，也可在已有前两步产物时单独运行。以下路径假设项目与归档目录相邻。

```sh
python3 tools/art/build_hex_terrain_kit.py
cd assets/art/environment_3d/hex_kit_v1
node ../../../../../art_source_archive/2026-12-27/battle-relief/masonry.cjs
cd ../../../..
python3 -B tools/art/build_platform_edges.py
```


六边格半径为 1，Y 向上；逻辑二维坐标映射到 XZ。标准边法线朝 +X，绕 Y 轴旋转 `60° × direction`。轴向方向顺序为 `(1,0)`、`(1,-1)`、`(0,-1)`、`(-1,0)`、`(-1,1)`、`(0,1)`。相邻同类掩体之间只放一个连接件；地面只在暴露边放断面。礁体/残墙主体使用自由轮廓，不按六棱柱制作。实际集成见 `scripts/battle/battle_terrain_renderer_3d.gd`。

高台沿用地面顶面，向上抬高 0.52 个格子半径，仅在邻格较低或临空时拼接一段台壁。模型只承担显示，物件、缺口、浅水、甲板与岩浆的状态取自战斗数据。

## 实际战斗

正常运行游戏进入战斗即可使用这套渲染。单独试玩两章模板可运行 `tools/diagnostics/battle_template_visual_check.tscn` 并追加 `-- --main-menu-diagnostics --template-playtest`，按 `1` 切换章节模板；部署和战斗操作使用真实 UI。

实际战斗使用独立的 SubViewport、53° 正交相机和静态 MultiMesh。全身小人、选格提示和底栏保留 2D。预览中的自由旋转只用于查看模型。
